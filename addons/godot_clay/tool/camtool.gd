extends Control
## addons/godot_clay/tool/camtool.gd — the interactive camera tool:  bash addons/godot_clay/bin/clay.sh tool --scene res://x.tscn --camera cam.json
## Opens a scene inside a SubViewport (through clay_stage.gd: the same hooks as the CLI), lets the user scrub, fly a
## free camera, drop keys / rail points, pick the move type and save the result as the "camera" blocks of the camera
## file (cam_rig.gd reads them). User guide: docs/reference.md.
## The camera model and the A -> B "dolly grip" workflow are CozyClay's (AGPL-3.0-or-later; see cam_math.gd).
## This file is AGPL-3.0-or-later.
## Args (after `--`): clay_scene=<res://...tscn> clay_camera=<file.json> [clay_size=WxH] [clay_win=WxH] [clay_out=<dir>]
##   [clay_audio=<wav>] [clay_anim=<name>] [clay_first=<f>] [clay_last=<f>] [clay_sidecar=<file>] [clay_offscreen=1] [clay_test=<scenario>]

const Pictures := preload("res://addons/godot_clay/cli/pictures.gd")
const M := preload("res://addons/godot_clay/cam_math.gd")
const F := preload("res://addons/godot_clay/cam_follow.gd")
const IO := preload("res://addons/godot_clay/cam_io.gd")
const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")
const ClayStage := preload("res://addons/godot_clay/clay_stage.gd")

const PANEL_W := 348.0
const TL_H := 118.0
var FPS := 24.0                  # the scene's frames per second (clay_stage.gd)
const COL_BG := Color(0.085, 0.09, 0.105)
const COL_PANEL := Color(0.13, 0.14, 0.165)
const COL_TEXT := Color(0.9, 0.91, 0.93)
const COL_DIM := Color(0.62, 0.65, 0.7)
const COL_ACC := Color(1.0, 0.72, 0.2)
const COL_MODE := {"keys": Color(0.3, 0.62, 1.0), "follow": Color(0.3, 0.82, 0.5), "rail": Color(1.0, 0.6, 0.25)}
const EASES := [["천천히 출발·도착", "inout"], ["일정한 속도", "linear"], ["천천히 출발", "in"], ["천천히 도착", "out"], ["부드럽게(스무스)", "smooth"]]
const INTERPS := [["달리 (대상 중심으로 돌며)", "dolly"], ["직선 이동", "linear"], ["흐름 (중간 키에서 안 멈춤)", "flow"]]
const MODES := [["키 (A→B 움직임)", "keys"], ["따라가기 (팔로우)", "follow"], ["레일 (달리 레일)", "rail"]]

var args := {}
var scene_id := "scene"          # the scene file's name: titles and file names
var vp: SubViewport
var stage: RefCounted = null     # clay_stage.gd: the host scene
var rig: RefCounted = null       # cam_rig.gd: the blocks
var sheet := {}                  # the camera file as parsed (for "shots")
var ok := false

var first := 0
var last := 0
var f := 0
var tl_a := 0                    # timeline view range [tl_a, tl_b]
var tl_b := 0
var zoomed := false
var cuts: Array = []             # shot starts (frames), from the cue sheet's "shots" or from jumps of the captured camera
var shot_names := {}
var cast_ids: Array = []

var view := "result"             # "result" = through the authored camera | "free" = the user's flying camera
var fcam := {}
var playing := false
var play_t0 := 0.0               # when the next film frame is due
var need_apply := true
var active_until := 0.0
var idle := false
var unsaved := false
var undo: Array = []
var guides_on := {"thirds": true, "safe": false, "vertical": false, "marks": true}
var drag := ""                   # "look" | "pan" | "orbit" | ""
var ui_lock := false
var busy := false
var sheet_path := ""
var light_on := false
var apply_ms := 0.0              # how long posing the scene takes (smoothed), shown while playing
var sidecar_path := ""

# nodes
var pic: TextureRect
var guides: Control
var tl: Control
var panel: PanelContainer
var bar: HBoxContainer
var lbl_frame: Label
var lbl_info: Label
var lbl_block: Label
var lbl_move: Label
var lbl_hint: Label
var lbl_toast: Label
var toast_until := 0.0
var btn_play: Button
var btn_result: Button
var btn_free: Button
var w := {}                      # named widgets
var sec := {}                    # mode sections
var review: TextureRect
var err_box: PanelContainer
var audio: AudioStreamPlayer = null
var audio_on := true


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv[0].begins_with("clay_"):
			args[kv[0].substr(5)] = kv[1] if kv.size() > 1 else "1"
	scene_id = str(args.get("scene", "scene")).get_file().get_basename()
	_setup_window()
	_build_ui()
	resized.connect(_layout)
	_layout()
	await get_tree().process_frame
	_boot()


func _setup_window() -> void:
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	win.unfocusable = false
	win.unresizable = false
	win.min_size = Vector2i(1100, 640)
	win.title = "카메라 툴 — %s" % scene_id
	var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var wsize := Vector2i(int(scr.size.x * 0.9), int(scr.size.y * 0.88))
	if args.has("win"):
		var q := str(args["win"]).split("x")
		wsize = Vector2i(int(q[0]), int(q[1]))
	win.mode = Window.MODE_WINDOWED
	win.size = wsize
	if not args.has("offscreen"):
		win.position = scr.position + (scr.size - wsize) / 2
		win.grab_focus()
	get_tree().set_auto_accept_quit(false)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Engine.max_fps = 60
	var th := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "맑은 고딕", "NanumGothic", "Noto Sans CJK KR", "sans-serif"])
	th.default_font = font
	th.default_font_size = 15
	theme = th


# ------------------------------------------------------------------ UI
func _mk_label(text: String, col: Color = COL_TEXT, size: int = 15) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _mk_btn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.pressed.connect(cb)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _row(parent: Control, items: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	for it in items:
		h.add_child(it)
	parent.add_child(h)
	return h


func _section(parent: Control, title: String) -> VBoxContainer:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	parent.add_child(sp)
	var l := _mk_label(title, COL_ACC, 14)
	parent.add_child(l)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	parent.add_child(v)
	return v


func _mk_slider(parent: Control, key: String, text: String, lo: float, hi: float, step: float, cb: Callable, fmt: String = "%.1f") -> void:
	var h := HBoxContainer.new()
	var l := _mk_label(text, COL_DIM, 14)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size = Vector2(96, 0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(120, 22)
	var v := _mk_label("", COL_TEXT, 14)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.custom_minimum_size = Vector2(54, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l)
	h.add_child(s)
	h.add_child(v)
	parent.add_child(h)
	w[key] = s
	w[key + "_v"] = v
	w[key + "_fmt"] = fmt
	s.drag_started.connect(func(): _push_undo())
	s.value_changed.connect(func(val: float):
		v.text = fmt % val
		if not ui_lock:
			cb.call(val))


func _set_slider(key: String, val: float) -> void:
	var s: HSlider = w[key]
	s.set_value_no_signal(val)
	(w[key + "_v"] as Label).text = str(w[key + "_fmt"]) % val


func _mk_opt(parent: Control, key: String, text: String, cb: Callable) -> OptionButton:
	var h := HBoxContainer.new()
	var l := _mk_label(text, COL_DIM, 14)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size = Vector2(96, 0)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.fit_to_longest_item = false
	o.clip_text = true
	h.add_child(l)
	h.add_child(o)
	parent.add_child(h)
	w[key] = o
	o.item_selected.connect(func(i: int):
		if not ui_lock:
			cb.call(o.get_item_metadata(i)))
	return o


func _fill_opt(key: String, items: Array) -> void:
	var o: OptionButton = w[key]
	o.clear()
	for it in items:
		o.add_item(str(it[0]))
		o.set_item_metadata(o.item_count - 1, it[1])


func _sel_opt(key: String, value: Variant) -> void:
	var o: OptionButton = w[key]
	for i in o.item_count:
		if typeof(o.get_item_metadata(i)) == typeof(value) and o.get_item_metadata(i) == value:
			o.select(i)
			return
	if o.item_count > 0:
		o.select(0)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	vp = SubViewport.new()
	vp.name = "Picture"
	vp.size = Vector2i(1920, 1080)
	if args.has("size"):
		var q := str(args["size"]).split("x")
		if q.size() == 2 and int(q[0]) > 0 and int(q[1]) > 0:
			vp.size = Vector2i(int(q[0]), int(q[1]))
	vp.msaa_3d = get_viewport().msaa_3d
	vp.screen_space_aa = get_viewport().screen_space_aa
	vp.use_taa = get_viewport().use_taa
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	vp.gui_disable_input = true
	add_child(vp)

	pic = TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.texture = vp.get_texture()
	pic.mouse_filter = Control.MOUSE_FILTER_STOP
	pic.gui_input.connect(_pic_input)
	add_child(pic)
	guides = Control.new()
	guides.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guides.draw.connect(_draw_guides)
	add_child(guides)
	lbl_info = _mk_label("", Color(1, 1, 1, 0.92), 14)
	lbl_info.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl_info.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	lbl_info.add_theme_constant_override("shadow_offset_x", 1)
	lbl_info.add_theme_constant_override("shadow_offset_y", 1)
	add_child(lbl_info)
	lbl_toast = _mk_label("", Color(0.08, 0.08, 0.08), 16)
	lbl_toast.autowrap_mode = TextServer.AUTOWRAP_OFF
	var tb := StyleBoxFlat.new()
	tb.bg_color = COL_ACC
	tb.set_corner_radius_all(6)
	tb.set_content_margin_all(8)
	lbl_toast.add_theme_stylebox_override("normal", tb)
	lbl_toast.visible = false
	add_child(lbl_toast)

	# ---- bottom: transport + timeline
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	btn_play = _mk_btn("▶ 재생", _toggle_play, "스페이스")
	lbl_frame = _mk_label("", COL_TEXT, 16)
	lbl_frame.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for b in [btn_play, _mk_btn("|◀ 이전 컷", func(): _goto_cut(-1), "PageUp"), _mk_btn("다음 컷 ▶|", func(): _goto_cut(1), "PageDown"),
			_mk_btn("◀ 1", func(): _step(-1), "←"), _mk_btn("1 ▶", func(): _step(1), "→"), _mk_btn("이 샷만 보기", _toggle_zoom, "Z: 타임라인을 지금 샷에 맞춰 확대 / 전체")]:
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.custom_minimum_size = Vector2(84, 30)
		bar.add_child(b)
	w["btn_zoom"] = bar.get_child(5)
	bar.add_child(lbl_frame)
	tl = Control.new()
	tl.mouse_filter = Control.MOUSE_FILTER_STOP
	tl.draw.connect(_draw_timeline)
	tl.gui_input.connect(_tl_input)
	add_child(tl)

	# ---- right: panel
	panel = PanelContainer.new()
	var pb := StyleBoxFlat.new()
	pb.bg_color = COL_PANEL
	pb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", pb)
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	scroll.add_child(col)

	var s0 := _section(col, "보기")
	btn_result = _mk_btn("결과 카메라", func(): _set_view("result"), "C: 저장될 카메라로 보기")
	btn_free = _mk_btn("자유 카메라", func(): _set_view("free"), "C: 손으로 움직이는 카메라")
	btn_result.toggle_mode = true
	btn_free.toggle_mode = true
	_row(s0, [btn_result, btn_free])

	var s1 := _section(col, "구간 (이 프레임의 카메라)")
	lbl_block = _mk_label("", COL_TEXT, 14)
	s1.add_child(lbl_block)
	_mk_opt(s1, "mode", "방식", _on_mode)
	_fill_opt("mode", MODES)
	_row(s1, [_mk_btn("시작=여기", func(): _set_range(true), "구간이 이 프레임에서 시작"), _mk_btn("끝=여기", func(): _set_range(false), "구간이 이 프레임까지"), _mk_btn("구간 삭제", _del_block, "이 구간을 지우고 원래 카메라로")])

	sec["keys"] = _section(col, "키 — 화면을 잡고 K")
	_row(sec["keys"], [_mk_btn("● 키 찍기 (K)", _key_action, "지금 화면을 이 프레임의 키로 기록"), _mk_btn("키 삭제 (X)", _del_key, "이 프레임(±3)의 키 삭제")])
	_row(sec["keys"], [_mk_btn("◀ 이전 키 (,)", func(): _goto_key(-1)), _mk_btn("다음 키 (.) ▶", func(): _goto_key(1))])
	_mk_opt(sec["keys"], "interp", "움직임", func(v): _set_block_field("interp", v, "dolly"))
	_fill_opt("interp", INTERPS)
	_mk_opt(sec["keys"], "ease", "속도", func(v): _set_block_field("ease", v, "inout"))
	_fill_opt("ease", EASES)
	_mk_opt(sec["keys"], "anchor", "중심 대상", func(v): _set_block_field("anchor", v, ""))
	_mk_opt(sec["keys"], "aim", "시선 고정", func(v): _set_block_field("aim", v, ""))
	lbl_move = _mk_label("", COL_ACC, 15)
	sec["keys"].add_child(lbl_move)

	sec["follow"] = _section(col, "따라가기")
	_mk_opt(sec["follow"], "who", "따라갈 사람", func(v): _set_block_field("who", v, ""))
	sec["follow"].add_child(_mk_btn("지금 화면으로 맞추기 (K)", _key_action, "자유 카메라로 잡은 거리·높이·방향을 따라가기 설정으로"))
	_mk_slider(sec["follow"], "distance", "거리 m", 0.5, 10.0, 0.05, func(v): _set_block_num("distance", v), "%.2f")
	_mk_slider(sec["follow"], "height", "높이 m", 0.2, 4.0, 0.05, func(v): _set_block_num("height", v), "%.2f")
	_mk_slider(sec["follow"], "orbit", "방향 °", -180.0, 180.0, 1.0, func(v): _set_block_num("orbit", v), "%.0f")
	_mk_slider(sec["follow"], "aim_height", "조준 높이 m", 0.3, 2.2, 0.05, func(v): _set_block_num("aim_height", v), "%.2f")
	_mk_slider(sec["follow"], "response", "묵직함 초", 0.1, 3.0, 0.05, func(v): _set_block_num("response", v), "%.2f")
	_mk_slider(sec["follow"], "lead", "앞서 보기 초", 0.0, 1.0, 0.05, func(v): _set_block_num("lead", v), "%.2f")
	sec["follow"].add_child(_mk_label("방향: 0=뒤에서, ±90=옆에서, 180=앞에서", COL_DIM, 13))

	sec["rail"] = _section(col, "레일 — 지점마다 P")
	w["rail_info"] = _mk_label("", COL_TEXT, 14)
	sec["rail"].add_child(w["rail_info"])
	_row(sec["rail"], [_mk_btn("레일 점 추가 (P)", _add_rail_point, "지금 카메라 위치를 레일의 다음 점으로"), _mk_btn("마지막 점 삭제", _del_rail_point)])
	_mk_opt(sec["rail"], "rail_aim", "바라볼 대상", func(v): _set_block_field("aim", v, ""))
	_mk_opt(sec["rail"], "rail_ease", "속도", func(v): _set_block_field("ease", v, "linear"))
	_fill_opt("rail_ease", [EASES[1], EASES[0], EASES[2], EASES[3], EASES[4]])
	_mk_slider(sec["rail"], "rail_response", "묵직함 초", 0.1, 3.0, 0.05, func(v): _set_block_num("response", v), "%.2f")

	var s4 := _section(col, "렌즈 · 기울기 · 흔들림")
	_mk_slider(s4, "mm", "렌즈 mm", 12.0, 200.0, 1.0, _on_mm, "%.0f")
	var presets := []
	for mm in [18, 24, 35, 50, 85, 135]:
		presets.append(_mk_btn(str(mm), func():
			_push_undo()
			_on_mm(float(mm))
			_refresh_ui()))
	_row(s4, presets)
	_mk_slider(s4, "roll", "더치 °", -45.0, 45.0, 0.5, _on_roll, "%.1f")
	_mk_slider(s4, "shake", "핸드헬드", 0.0, 2.0, 0.05, _on_shake, "%.2f")

	var s5 := _section(col, "가이드")
	var g_items := []
	for g in [["3분할", "thirds"], ["안전 영역", "safe"], ["9:16 쇼츠", "vertical"], ["키·레일 표시", "marks"]]:
		var cb := CheckBox.new()
		cb.text = g[0]
		cb.focus_mode = Control.FOCUS_NONE
		cb.button_pressed = guides_on[g[1]]
		var gk: String = g[1]
		cb.toggled.connect(func(on: bool):
			guides_on[gk] = on
			guides.queue_redraw())
		g_items.append(cb)
	_row(s5, [g_items[0], g_items[1]])
	_row(s5, [g_items[2], g_items[3]])

	var s6 := _section(col, "저장 · 확인")
	_row(s6, [_mk_btn("저장 (Ctrl+S)", _save, "카메라 파일에 저장 (이전 파일은 .bak)"), _mk_btn("스틸 3장 (R)", _stills, "구간의 처음·중간·끝을 그림 파일로")])
	_row(s6, [_mk_btn("되돌리기 (Ctrl+Z)", _undo), _mk_btn("소리 켬/끔 (M)", _toggle_audio)])
	var lc := CheckBox.new()
	lc.text = "빠른 미리보기 (무거운 효과 숨김)"
	lc.tooltip_text = "장면이 clay_preview() 를 제공하면, 계산이 무거운 효과를 미리보기에서만 끕니다. 스틸 3장에는 항상 나옵니다."
	lc.visible = false                      # shown when the scene has clay_preview()
	w["light"] = lc
	lc.focus_mode = Control.FOCUS_NONE
	lc.button_pressed = true
	lc.toggled.connect(func(on: bool):
		_set_light(on)
		_touch())
	s6.add_child(lc)
	lbl_hint = _mk_label("", COL_DIM, 13)
	col.add_child(lbl_hint)
	lbl_hint.text = "카메라 움직이기 (그림 위에서)\n· 오른쪽 버튼 드래그: 둘러보기\n· W A S D / Q E: 앞뒤좌우 / 아래위 (Shift 빠르게, Alt 천천히)\n· 휠: 렌즈 mm   · 가운데 버튼 드래그: 옆·위로 밀기\n· 왼쪽 버튼 드래그: 대상 주위로 돌기\n타임라인\n· ← → 1프레임 (Shift 10)   · Home / End 구간 처음 / 끝\n· 스페이스 재생   · Z 이 샷만 보기   · Tab 패널 숨김"

	review = TextureRect.new()
	review.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	review.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	review.visible = false
	review.mouse_filter = Control.MOUSE_FILTER_STOP
	review.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			review.visible = false)
	var rbg := ColorRect.new()
	rbg.color = Color(0.03, 0.03, 0.04, 0.96)
	rbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	rbg.show_behind_parent = true
	rbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	review.add_child(rbg)
	add_child(review)

	err_box = PanelContainer.new()
	var eb := StyleBoxFlat.new()
	eb.bg_color = Color(0.2, 0.06, 0.06, 0.97)
	eb.border_color = Color(1, 0.35, 0.3)
	eb.set_border_width_all(2)
	eb.set_content_margin_all(18)
	err_box.add_theme_stylebox_override("panel", eb)
	err_box.visible = false
	add_child(err_box)
	w["err"] = _mk_label("", Color(1, 0.9, 0.88), 15)
	err_box.add_child(w["err"])


func _layout() -> void:
	var sz := size
	var pw := PANEL_W if panel.visible else 0.0
	var area := Rect2(0, 0, sz.x - pw, sz.y - TL_H)
	var asp := float(vp.size.x) / float(maxi(vp.size.y, 1))
	var ph := minf(area.size.y - 8.0, (area.size.x - 8.0) / asp)
	var pwid := ph * asp
	pic.position = Vector2(area.position.x + (area.size.x - pwid) * 0.5, area.position.y + (area.size.y - ph) * 0.5).round()
	pic.size = Vector2(pwid, ph).round()
	guides.position = pic.position
	guides.size = pic.size
	lbl_info.position = pic.position + Vector2(10, 8)
	panel.position = Vector2(sz.x - PANEL_W, 0)
	panel.size = Vector2(PANEL_W, sz.y)
	bar.position = Vector2(8, sz.y - TL_H + 4)
	bar.size = Vector2(sz.x - pw - 16, 32)
	tl.position = Vector2(8, sz.y - TL_H + 40)
	tl.size = Vector2(sz.x - pw - 16, TL_H - 46)
	review.position = pic.position
	review.size = pic.size
	err_box.position = Vector2(40, 40)
	err_box.size = Vector2(sz.x - pw - 80, 0)
	guides.queue_redraw()
	tl.queue_redraw()


# ------------------------------------------------------------------ boot
func _fail(title: String, detail: String = "") -> void:
	var text := "장면을 열지 못했습니다: %s\n\n%s" % [scene_id, title]
	if detail != "":
		text += "\n\n" + detail
	text += "\n\n(창을 닫으면 끝납니다)"
	(w["err"] as Label).text = text
	err_box.visible = true
	lbl_block.text = "장면을 열지 못했습니다."
	print("[camtool] FAILED: ", title, " | ", detail.replace("\n", " / "))
	if args.has("test"):
		await get_tree().create_timer(0.5).timeout
		_shot("error")
		await get_tree().create_timer(0.3).timeout
		get_tree().quit(3)


func _abs(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	return p if p.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(p)


func _boot() -> void:
	if not args.has("scene"):
		_fail("장면이 지정되지 않았습니다.", "사용법: bash addons/godot_clay/bin/clay.sh tool --scene res://<장면>.tscn --camera <카메라>.json")
		return
	var scene: Variant = ClayStage.open_scene(str(args["scene"]))
	if scene == null:
		_fail("장면 파일을 열 수 없습니다: %s" % str(args["scene"]))
		return
	sheet_path = _abs(str(args.get("camera", str(args["scene"]).get_basename() + ".camera.json")))
	sidecar_path = _abs(str(args["sidecar"])) if args.has("sidecar") else ""
	var data: Variant = null
	if FileAccess.file_exists(sheet_path):
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(sheet_path)) != OK or not (j.data is Dictionary or j.data is Array):
			_fail("카메라 파일을 읽을 수 없습니다 (JSON 오류): %s" % sheet_path, "줄 %d: %s" % [j.get_error_line(), j.get_error_message()])
			return
		data = j.data
	vp.add_child(scene)                     # the scene's _ready runs here
	await get_tree().process_frame
	stage = ClayStage.new()
	var opts := {}
	for k in ["anim", "first", "last"]:
		if args.has(k):
			opts[k] = args[k]
	stage.setup(scene, opts)
	rig = ClayRig.new()
	if data != null:
		rig.load_data(data, sheet_path)
		if data is Dictionary:
			sheet = data
	stage.bind(rig)
	FPS = stage.fps
	if not stage.has_range:                 # the scene gives no range: the blocks' span, at least ten seconds
		var hi: int = int(stage.first) + int(FPS * 10.0)
		var lo: int = int(stage.first)
		for b in rig.blocks:
			if b is Dictionary and b.has("from") and b.has("to"):
				lo = mini(lo, int(b.from))
				hi = maxi(hi, int(b.to) - 1)
		stage.first = lo
		stage.last = hi
	first = stage.first
	last = stage.last
	f = first
	tl_a = first
	tl_b = last
	cast_ids = stage.subject_ids()
	_find_cuts()
	_fill_cast_options()
	_load_audio()
	stage.apply(f)
	fcam = M.from_camera(stage.cam)
	if stage.has_preview():
		(w["light"] as CheckBox).visible = true
		_set_light(true)
	ok = true
	if not rig.errors.is_empty():
		_toast(str(rig.errors[0]))
	_refresh_ui()
	need_apply = true
	print("[camtool] ready: scene %s frames %d..%d, %d camera block(s) from %s, %d cuts" % [scene_id, first, last, rig.blocks.size(), rig.source if rig.source != "" else "nothing", cuts.size()])
	if args.has("test"):
		w["test"] = load("res://addons/godot_clay/tool/test_drive.gd").new()      # keep a reference: the coroutine dies with the object
		w["test"].run(self)


## shot starts for the timeline: the scene's clay_cuts(), else the camera file's "shots": [{ "id", "from" }, ...]
func _find_cuts() -> void:
	cuts = [first]
	shot_names = {}
	var shots: Array = stage.cuts()
	if shots.is_empty() and sheet.get("shots") is Array:
		shots = sheet.shots
	for s in shots:
		var a := 0
		var nm := ""
		if s is Dictionary and s.has("from"):
			a = int(s.from)
			nm = str(s.get("id", ""))
		elif s is float or s is int:
			a = int(s)
		else:
			continue
		if a > first and a <= last and not cuts.has(a):
			cuts.append(a)
		if nm != "":
			shot_names[maxi(a, first)] = nm
	cuts.sort()
	for i in cuts.size():
		if not shot_names.has(cuts[i]):
			shot_names[cuts[i]] = str(i + 1)


func _fill_cast_options() -> void:
	var cast := []
	for id in cast_ids:
		cast.append([str(id), str(id)])
	_fill_opt("anchor", [["자동 (키가 보는 곳)", ""]] + cast)
	_fill_opt("aim", [["없음 (키 방향대로)", ""]] + cast)
	_fill_opt("who", cast)
	_fill_opt("rail_aim", [["레일 진행 방향", ""]] + cast)


func _load_audio() -> void:
	if not args.has("audio"):               # clay_audio=<wav>: its start is the first frame
		return
	var p := _abs(str(args["audio"]))
	if FileAccess.file_exists(p):
		var st: AudioStreamWAV = AudioStreamWAV.load_from_file(p)
		if st != null:
			audio = AudioStreamPlayer.new()
			audio.stream = st
			add_child(audio)


# ------------------------------------------------------------------ frame loop
func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(dt: float) -> void:
	if lbl_toast.visible and _now() > toast_until:
		lbl_toast.visible = false
	if not ok or busy:
		return
	_fly(dt)
	if playing:
		# film order, one frame at a time (never skips: a scene with history, e.g. simulated smoke, may re-simulate
		# seconds of it after any jump). On time when the PC keeps up; otherwise slower, and then without sound.
		if _now() >= play_t0:
			play_t0 += 1.0 / FPS
			if _now() - play_t0 > 0.25:              # cannot keep up
				play_t0 = _now()
				if audio != null and audio.playing:
					audio.stop()
			var nf := f + 1
			if nf > tl_b:
				nf = tl_a
				play_t0 = _now() + 1.0 / FPS
				_sync_audio(nf)
			f = nf
			need_apply = true
	if need_apply:
		need_apply = false
		_apply_now()
	var want_idle := not playing and _now() > active_until and drag == ""
	if want_idle != idle:
		idle = want_idle
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if idle else SubViewport.UPDATE_ALWAYS
		Engine.max_fps = 12 if idle else 60


func _apply_now() -> void:
	rig.override = fcam if view == "free" else null
	var t0 := Time.get_ticks_usec()
	_show(f)
	apply_ms = lerpf(apply_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.2)
	active_until = _now() + 0.5
	_sync_lens()
	_update_labels()
	guides.queue_redraw()
	tl.queue_redraw()


## pose the scene at a frame and put the camera on it: the free camera, else the blocks, else the scene's own
func _show(at: int) -> void:
	var fr: Variant = rig.override
	if fr == null:
		fr = rig.framing_at(at)             # before posing: it may walk the scene through the block to record subjects
	stage.apply(at)
	if fr != null:
		M.apply_to(stage.cam, fr)


func _touch() -> void:
	need_apply = true
	active_until = _now() + 0.5


func _goto(nf: int) -> void:
	nf = clampi(nf, first, last)
	if playing:
		_toggle_play()
	if nf != f:
		f = nf
		_touch()
		_refresh_ui()


func _step(d: int) -> void:
	_goto(f + d)


func _shot_range(at: int) -> Array:
	var a := first
	var b := last + 1
	for c in cuts:
		if int(c) <= at:
			a = int(c)
		elif int(c) < b:
			b = int(c)
	return [a, b]


func _goto_cut(dir: int) -> void:
	var r := _shot_range(f)
	if dir < 0:
		_goto(r[0] if f > r[0] else _shot_range(maxi(r[0] - 1, first))[0])
	else:
		_goto(mini(r[1], last))
	if zoomed:
		var r2 := _shot_range(f)
		tl_a = r2[0]
		tl_b = r2[1] - 1
		tl.queue_redraw()


func _toggle_zoom() -> void:
	zoomed = not zoomed
	if zoomed:
		var r := _shot_range(f)
		var i: int = rig.block_index_at(f)
		if i >= 0:
			r = [mini(r[0], int(rig.blocks[i].from)), maxi(r[1], int(rig.blocks[i].to))]
		tl_a = r[0]
		tl_b = maxi(r[1] - 1, r[0] + 1)
	else:
		tl_a = first
		tl_b = last
	(w["btn_zoom"] as Button).text = "전체 보기" if zoomed else "이 샷만 보기"
	tl.queue_redraw()


func _toggle_play() -> void:
	playing = not playing
	btn_play.text = "■ 멈춤" if playing else "▶ 재생"
	if playing:
		if view == "free":
			_set_view("result")
		if f >= tl_b or f < tl_a:
			f = tl_a
		play_t0 = _now() + 1.0 / FPS
		_sync_audio(f)
	else:
		if audio != null:
			audio.stop()
		_refresh_ui()
	_touch()


func _sync_audio(at: int) -> void:
	if audio == null:
		return
	audio.stop()
	if audio_on and playing:
		var t := float(at - first) / FPS
		if t >= 0.0 and t < audio.stream.get_length():
			audio.play(t)


func _toggle_audio() -> void:
	audio_on = not audio_on
	_toast("소리 켬" if audio_on else "소리 끔")
	_sync_audio(f)


# ------------------------------------------------------------------ the free camera
func _screen_framing() -> Dictionary:
	return (fcam as Dictionary).duplicate() if view == "free" else M.from_camera(stage.cam)


func _begin_free() -> void:
	if view != "free":
		if playing:
			_toggle_play()
		fcam = M.from_camera(stage.cam)
		view = "free"
		_refresh_ui()


func _set_view(v: String) -> void:
	if not ok:
		return
	if v == "free":
		_begin_free()
	else:
		view = "result"
	_touch()
	_refresh_ui()


func _fly(dt: float) -> void:
	if not get_window().has_focus() or Input.is_key_pressed(KEY_CTRL):       # Ctrl+S / Ctrl+Z are commands, not moves
		return
	var mv := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		mv.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		mv.z += 1.0
	if Input.is_key_pressed(KEY_A):
		mv.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		mv.x += 1.0
	if Input.is_key_pressed(KEY_E):
		mv.y += 1.0
	if Input.is_key_pressed(KEY_Q):
		mv.y -= 1.0
	if mv == Vector3.ZERO:
		return
	_begin_free()
	var speed := 1.6
	if Input.is_key_pressed(KEY_SHIFT):
		speed *= 4.0
	if Input.is_key_pressed(KEY_ALT):
		speed *= 0.25
	var bs := M.basis_of(fcam)
	var d := Vector3.ZERO
	if mv.x != 0.0 or mv.z != 0.0:
		d = (bs.x * mv.x + bs.z * mv.z).normalized() * (speed * dt)
	d.y += mv.y * speed * dt
	fcam.x = float(fcam.x) + d.x
	fcam.y = float(fcam.y) + d.y
	fcam.z = float(fcam.z) + d.z
	_touch()


func _orbit_pivot() -> Array:             # [x, y, z, distance]: the point the free camera turns around
	var dist := 3.0
	var i: int = rig.block_index_at(f)
	var g: Variant = null
	if i >= 0:
		var b: Dictionary = rig.blocks[i]
		for key in ["anchor", "who", "aim"]:
			if b.has(key) and g == null:
				g = rig.ground_at(b[key], f) if not (b[key] is Dictionary) else null
		if g == null and rig.prepared(i).ok and str(rig.prepared(i).mode) == "keys":
			g = rig.prepared(i).auto_anchor
	if g != null:
		var h := sqrt(pow(float(g[0]) - float(fcam.x), 2) + pow(float(g[1]) - float(fcam.z), 2))
		dist = clampf(h / maxf(cos(float(fcam.pitch)), 0.2), 0.3, 30.0)
	var fw := M.forward(fcam.yaw, fcam.pitch)
	return [float(fcam.x) + fw[0] * dist, float(fcam.y) + fw[1] * dist, float(fcam.z) + fw[2] * dist, dist]


func _pic_input(ev: InputEvent) -> void:
	if not ok or busy:
		return
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var k := 1.0 + (0.02 if mb.shift_pressed else 0.06)
			var cur := float(_screen_framing().mm)
			_push_undo_soft()
			_on_mm(clampf(cur * k if mb.button_index == MOUSE_BUTTON_WHEEL_UP else cur / k, 8.0, 400.0))
			_refresh_ui()
		elif mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_LEFT]:
			if mb.pressed:
				_begin_free()
				drag = {MOUSE_BUTTON_RIGHT: "look", MOUSE_BUTTON_MIDDLE: "pan", MOUSE_BUTTON_LEFT: "orbit"}[mb.button_index]
				w["pivot"] = _orbit_pivot()
			else:
				drag = ""
	elif ev is InputEventMouseMotion and drag != "":
		_drag_motion((ev as InputEventMouseMotion).relative)


func _drag_motion(rel: Vector2) -> void:
	var slow := 0.35 if Input.is_key_pressed(KEY_ALT) else 1.0
	var lens := clampf(35.0 / float(fcam.mm), 0.2, 1.5)             # long lenses turn slower
	match drag:
		"look":
			fcam.yaw = float(fcam.yaw) - rel.x * 0.0032 * lens * slow
			fcam.pitch = clampf(float(fcam.pitch) - rel.y * 0.0032 * lens * slow, -1.5, 1.5)
		"pan":
			var bs := M.basis_of(fcam)
			var d: Vector3 = (bs.x * -rel.x + bs.y * rel.y) * (0.004 * lens * slow * maxf(float(w["pivot"][3]), 1.0))
			fcam.x = float(fcam.x) + d.x
			fcam.y = float(fcam.y) + d.y
			fcam.z = float(fcam.z) + d.z
		"orbit":
			var pv: Array = w["pivot"]
			fcam.yaw = float(fcam.yaw) - rel.x * 0.006 * slow
			fcam.pitch = clampf(float(fcam.pitch) - rel.y * 0.006 * slow, -1.5, 1.5)
			var fw := M.forward(fcam.yaw, fcam.pitch)
			fcam.x = float(pv[0]) - fw[0] * float(pv[3])
			fcam.y = float(pv[1]) - fw[1] * float(pv[3])
			fcam.z = float(pv[2]) - fw[2] * float(pv[3])
	_touch()


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and not ev.pressed and drag != "":
		drag = ""
	if not (ev is InputEventKey) or not ev.pressed or not ok or busy:
		return
	var k: InputEventKey = ev
	var handled := true
	if k.ctrl_pressed:
		match k.keycode:
			KEY_S:
				_save()
			KEY_Z:
				_undo()
			_:
				handled = false
	else:
		match k.keycode:
			KEY_SPACE:
				_toggle_play()
			KEY_LEFT:
				_step(-10 if k.shift_pressed else -1)
			KEY_RIGHT:
				_step(10 if k.shift_pressed else 1)
			KEY_HOME:
				var i: int = rig.block_index_at(f)
				_goto(int(rig.blocks[i].from) if i >= 0 else _shot_range(f)[0])
			KEY_END:
				var i2: int = rig.block_index_at(f)
				_goto(int(rig.blocks[i2].to) - 1 if i2 >= 0 else _shot_range(f)[1] - 1)
			KEY_PAGEUP:
				_goto_cut(-1)
			KEY_PAGEDOWN:
				_goto_cut(1)
			KEY_K:
				if not k.echo:
					_key_action()
			KEY_X, KEY_DELETE:
				if not k.echo:
					_del_key()
			KEY_COMMA:
				_goto_key(-1)
			KEY_PERIOD:
				_goto_key(1)
			KEY_C:
				if not k.echo:
					_set_view("result" if view == "free" else "free")
			KEY_P:
				if not k.echo:
					_add_rail_point()
			KEY_R:
				if not k.echo:
					_stills()
			KEY_Z:
				if not k.echo:
					_toggle_zoom()
			KEY_M:
				if not k.echo:
					_toggle_audio()
			KEY_G:
				if not k.echo:
					guides_on["thirds"] = not guides_on["thirds"]
					guides.queue_redraw()
			KEY_TAB:
				if not k.echo:
					panel.visible = not panel.visible
					_layout()
			KEY_ESCAPE:
				review.visible = false
			_:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ editing
func _snapshot() -> Array:
	return (rig.blocks as Array).duplicate(true)


func _push_undo() -> void:
	if not ok:
		return
	undo.append(_snapshot())
	if undo.size() > 60:
		undo.pop_front()
	w["undo_t"] = _now()


func _push_undo_soft() -> void:           # wheel steps: one undo entry per burst
	if _now() - float(w.get("undo_t", 0.0)) > 0.8:
		_push_undo()
	w["undo_t"] = _now()


func _undo() -> void:
	if undo.is_empty():
		_toast("되돌릴 것이 없습니다")
		return
	var snap: Array = undo.pop_back()
	rig.blocks.clear()
	rig.blocks.append_array(snap)
	_changed()
	_toast("되돌렸습니다")


func _changed() -> void:
	rig.invalidate()
	unsaved = true
	_touch()
	_refresh_ui()


func _cur() -> int:
	return rig.block_index_at(f)


func _new_block(mode: String) -> int:
	var r := _shot_range(f)
	for b in rig.blocks:                     # do not overlap a block that is already inside this shot
		if int(b.to) <= f and int(b.to) > r[0]:
			r[0] = int(b.to)
		if int(b.from) > f and int(b.from) < r[1]:
			r[1] = int(b.from)
	var nb := {"from": r[0], "to": r[1], "mode": mode}
	if mode == "follow" and not cast_ids.is_empty():
		nb["who"] = str(cast_ids[0])
		nb["mm"] = snappedf(float(_screen_framing().mm), 0.01)
	rig.blocks.append(nb)
	rig.blocks.sort_custom(func(a, c): return int(a.from) < int(c.from))
	rig.invalidate()
	return rig.block_index_at(f)


func _r(v: float, step: float) -> float:
	return snappedf(v, step)


func _key_of(fr: Dictionary, at: int) -> Dictionary:
	var k := {"f": at, "pos": [_r(fr.x, 0.0001), _r(fr.y, 0.0001), _r(fr.z, 0.0001)], "yaw": _r(rad_to_deg(fr.yaw), 0.001), "pitch": _r(rad_to_deg(fr.pitch), 0.001), "mm": _r(fr.mm, 0.01)}
	if absf(float(fr.get("roll", 0.0))) > 0.0002:
		k["roll"] = _r(rad_to_deg(fr.roll), 0.01)
	return k


## K: record what is on screen. keys = a key at this frame, follow = fit the follow settings, rail = a rail point.
func _key_action() -> void:
	if not ok:
		return
	var i := _cur()
	var mode := "keys" if i < 0 else str(rig.blocks[i].get("mode", "keys"))
	if mode == "follow":
		_fit_follow()
		return
	if mode == "rail":
		_add_rail_point()
		return
	var fr := _screen_framing()
	_push_undo()
	if i < 0:
		i = _new_block("keys")
	var b: Dictionary = rig.blocks[i]
	if b.has("roll") and not (b.roll is Array):          # a block-level dutch is already in what is on screen
		fr.roll = float(fr.get("roll", 0.0)) - deg_to_rad(float(b.roll))
	var keys: Array = b.get("keys", [])
	var nk := _key_of(fr, f)
	var done := false
	for j in keys.size():
		if int(keys[j].f) == f:
			if keys[j].has("ease"):
				nk["ease"] = keys[j].ease
			keys[j] = nk
			done = true
	if not done:
		keys.append(nk)
	keys.sort_custom(func(a, c): return int(a.f) < int(c.f))
	b["keys"] = keys
	view = "result"
	_changed()
	var idx := 0
	for j in keys.size():
		if int(keys[j].f) == f:
			idx = j
	_toast("키 %s 기록 (프레임 %d) — 다른 프레임으로 가서 화면을 다시 잡고 K" % [char(65 + mini(idx, 25)), f] if keys.size() < 2 else "키 %s 기록 (프레임 %d)" % [char(65 + mini(idx, 25)), f])


func _del_key() -> void:
	var i := _cur()
	if i < 0 or str(rig.blocks[i].get("mode", "keys")) != "keys":
		return
	var keys: Array = rig.blocks[i].get("keys", [])
	var best := -1
	for j in keys.size():
		if absi(int(keys[j].f) - f) <= 3 and (best < 0 or absi(int(keys[j].f) - f) < absi(int(keys[best].f) - f)):
			best = j
	if best < 0:
		_toast("이 프레임 근처에 키가 없습니다 ( , . 로 키로 이동)")
		return
	_push_undo()
	keys.remove_at(best)
	if keys.is_empty():
		rig.blocks.remove_at(i)
		_toast("마지막 키 삭제 — 구간도 지웠습니다 (원래 카메라)")
	else:
		_toast("키 삭제")
	_changed()


func _goto_key(dir: int) -> void:
	var i := _cur()
	if i < 0:
		return
	var best := -1
	for k in rig.blocks[i].get("keys", []):
		var kf := int(k.f)
		if dir > 0 and kf > f and (best < 0 or kf < best):
			best = kf
		if dir < 0 and kf < f and (best < 0 or kf > best):
			best = kf
	if best >= 0:
		_goto(best)
		if view == "free":
			_set_view("result")


func _del_block() -> void:
	var i := _cur()
	if i < 0:
		return
	_push_undo()
	rig.blocks.remove_at(i)
	view = "result"
	_changed()
	_toast("구간 삭제 — 원래 카메라")


func _set_range(start: bool) -> void:
	var i := _cur()
	if i < 0:
		_toast("먼저 K 로 키를 찍어 구간을 만드세요")
		return
	_push_undo()
	var b: Dictionary = rig.blocks[i]
	if start:
		b["from"] = f
	else:
		b["to"] = f + 1
	if int(b.to) - int(b.from) < 2:
		b["to"] = int(b.from) + 2
	_changed()


func _on_mode(mode: Variant) -> void:
	_push_undo()
	var i := _cur()
	if i < 0:
		i = _new_block(str(mode))
	var b: Dictionary = rig.blocks[i]
	b["mode"] = str(mode)
	if mode == "follow":
		if not b.has("who") and not cast_ids.is_empty():
			b["who"] = str(cast_ids[0])
		if not b.has("mm"):
			b["mm"] = snappedf(float(_screen_framing().mm), 0.01)
	elif mode == "rail":
		if not b.has("mm"):
			b["mm"] = snappedf(float(_screen_framing().mm), 0.01)
		if b.get("aim") is String and b.aim == "":
			b.erase("aim")
	view = "result"
	_changed()
	if mode == "rail" and (b.get("path", []) as Array).size() < 2:
		_toast("레일: 카메라를 옮겨 가며 P 로 점을 2개 이상 찍으세요")
	elif mode == "follow":
		_toast("따라가기: 자유 카메라로 구도를 잡고 K (지금 화면으로 맞추기)")


func _set_block_field(key: String, v: Variant, def: Variant) -> void:
	var i := _cur()
	if i < 0:
		_toast("먼저 K 로 구간을 만드세요")
		_refresh_ui()
		return
	_push_undo()
	var b: Dictionary = rig.blocks[i]
	if (v is String and v == "") or (typeof(v) == typeof(def) and v == def):
		b.erase(key)
	else:
		b[key] = v
	_changed()


func _set_block_num(key: String, v: float) -> void:
	var i := _cur()
	if i < 0:
		return
	rig.blocks[i][key] = _r(v, 0.001)
	_changed()


func _on_mm(v: float) -> void:
	if not ok:
		return
	var i := _cur()
	if i >= 0 and str(rig.blocks[i].get("mode", "keys")) != "keys" and view != "free":
		rig.blocks[i]["mm"] = _r(v, 0.01)
		_changed()
	else:
		_begin_free()
		fcam.mm = v
		_touch()


func _on_roll(v: float) -> void:
	if not ok:
		return
	var i := _cur()
	if i >= 0 and str(rig.blocks[i].get("mode", "keys")) != "keys" and view != "free":
		if absf(v) < 0.01:
			rig.blocks[i].erase("roll")
		else:
			rig.blocks[i]["roll"] = _r(v, 0.01)
		_changed()
	else:
		_begin_free()
		fcam.roll = deg_to_rad(v)
		_touch()


func _on_shake(v: float) -> void:
	var i := _cur()
	if i < 0:
		_toast("먼저 K 로 구간을 만드세요")
		_refresh_ui()
		return
	if v < 0.01:
		rig.blocks[i].erase("shake")
	else:
		rig.blocks[i]["shake"] = _r(v, 0.01)
	_changed()


func _fit_follow() -> void:
	var i := _cur()
	if i < 0:
		return
	var b: Dictionary = rig.blocks[i]
	var c: Variant = rig.cast_at(str(b.get("who", "")), f)
	if c == null:
		_toast("따라갈 사람을 먼저 고르세요")
		return
	_push_undo()
	var fr := _screen_framing()
	var dir: Variant = [sin(float(c.yaw)), cos(float(c.yaw))]
	var p: Dictionary = rig.prepared(i)
	if p.ok and p.has("path"):
		var c0: Dictionary = rig.cast_at(str(b.who), int(b.from))
		var dirs := F.travel_directions(p.path[0], p.path[2], FPS, [sin(float(c0.yaw)), cos(float(c0.yaw))], 0.05)
		var k := clampi(f - int(b.from), 0, dirs[0].size() - 1)
		dir = [dirs[0][k], dirs[1][k]]
	var ah := float(b.get("aim_height", 1.35))
	var ff := F.follow_framing_from_camera(fr.x, fr.y, fr.z, fr.pitch, c.x, c.z, ah, dir)
	b["distance"] = ff.distance
	b["height"] = ff.height
	b["orbit"] = ff.orbitOffsetDeg
	b["pitch_offset"] = ff.pitchOffsetDeg
	b["mm"] = _r(fr.mm, 0.01)
	if absf(float(fr.get("roll", 0.0))) > 0.0002:
		b["roll"] = _r(rad_to_deg(fr.roll), 0.01)
	view = "result"
	_changed()
	_toast("따라가기: 거리 %.2f m, 높이 %.2f m, 방향 %.0f°" % [ff.distance, ff.height, ff.orbitOffsetDeg])


func _add_rail_point() -> void:
	var i := _cur()
	if i < 0 or str(rig.blocks[i].get("mode", "keys")) != "rail":
		_toast("레일 방식에서만 됩니다 (방식 → 레일)")
		return
	_push_undo()
	var fr := _screen_framing()
	var b: Dictionary = rig.blocks[i]
	var path: Array = b.get("path", [])
	path.append([_r(fr.x, 0.001), _r(fr.y, 0.001), _r(fr.z, 0.001)])
	b["path"] = path
	if path.size() >= 2:
		view = "result"
	_changed()
	_toast("레일 점 %d개" % path.size() if path.size() >= 2 else "레일 점 1개 — 카메라를 옮겨서 P 를 한 번 더")


func _del_rail_point() -> void:
	var i := _cur()
	if i < 0 or not (rig.blocks[i].get("path") is Array) or rig.blocks[i].path.is_empty():
		return
	_push_undo()
	rig.blocks[i].path.pop_back()
	_changed()


# ------------------------------------------------------------------ save / stills
func _save() -> void:
	if not ok:
		return
	var res: Dictionary = IO.save(sheet_path, rig.blocks, sidecar_path)
	if res.ok:
		unsaved = false
	_toast(str(res.msg), 4.0)
	print("[camtool] save: ", res.msg, " -> ", sheet_path)
	_update_labels()


## Tool-only: a scene with expensive effects may offer clay_preview(light) to drop them while scrubbing.
## Stills (R) are always taken at full quality.
func _set_light(on: bool) -> void:
	if on == light_on:
		return
	light_on = on
	stage.preview(on)


func _still_frames() -> Array:
	var i := _cur()
	var a: int = _shot_range(f)[0]
	var b: int = _shot_range(f)[1] - 1
	if i >= 0:
		a = int(rig.blocks[i].from)
		b = int(rig.blocks[i].to) - 1
	a = clampi(a, first, last)
	b = clampi(b, first, last)
	return [a, (a + b) / 2, b]


func _grab(at: int) -> Image:
	rig.override = null
	_show(at)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for k in 3:
		await RenderingServer.frame_post_draw
	return vp.get_texture().get_image()


func _out_dir() -> String:
	var base := ProjectSettings.globalize_path("res://").path_join("out")
	var d := base.path_join("godot_clay").path_join(scene_id)
	if args.has("out"):
		d = str(args["out"])
	DirAccess.make_dir_recursive_absolute(d)
	if not args.has("out") and not FileAccess.file_exists(base.path_join(".gdignore")):      # keep Godot from importing the stills
		var fg := FileAccess.open(base.path_join(".gdignore"), FileAccess.WRITE)
		if fg != null:
			fg.close()
	return d


func _stills() -> void:
	if not ok or busy:
		return
	if playing:
		_toggle_play()
	busy = true
	idle = false
	Engine.max_fps = 60
	var frames := _still_frames()
	var dir := _out_dir()
	var was_light := light_on
	_set_light(false)                       # stills are always full quality
	var sheet := Image.create_empty(640 * 3, 360, false, Image.FORMAT_RGB8)
	for n in frames.size():
		var img: Image = await _grab(int(frames[n]))
		Pictures.write(img, "%s/%s_cam_f%04d.%s" % [dir, scene_id, int(frames[n]), Pictures.ending()])
		var small: Image = img.duplicate()
		small.convert(Image.FORMAT_RGB8)
		small.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(0, 0, 640, 360), Vector2i(640 * n, 0))
	Pictures.write(sheet, "%s/%s_cam_sheet.%s" % [dir, scene_id, Pictures.ending()])
	review.texture = ImageTexture.create_from_image(sheet)
	review.visible = true
	_set_light(was_light)
	busy = false
	_touch()
	_toast("스틸 3장 (프레임 %d, %d, %d) → %s   (그림을 누르면 닫힘)" % [frames[0], frames[1], frames[2], dir], 5.0)
	print("[camtool] stills: ", dir, " frames ", frames)


func _shot(tag: String) -> void:            # test mode: a picture of the whole tool window
	var img := get_viewport().get_texture().get_image()
	Pictures.write(img, "%s/tool_%s.%s" % [_out_dir(), tag, Pictures.ending()])


# ------------------------------------------------------------------ labels / widgets
func _toast(text: String, secs: float = 2.6) -> void:
	lbl_toast.text = text
	lbl_toast.visible = true
	lbl_toast.reset_size()
	lbl_toast.position = pic.position + Vector2(12, pic.size.y - 52)
	toast_until = _now() + secs


func _update_labels() -> void:
	var r := _shot_range(f)
	var fr := _screen_framing()
	lbl_frame.text = "프레임 %d   (%.2f초)   샷 %s  %d–%d%s" % [f, (f - first) / FPS, shot_names.get(r[0], "?"), r[0], r[1] - 1, ("   · 저장 안 됨" if unsaved else "") + ("   · 계산 %.0f ms/프레임" % apply_ms if playing and apply_ms > 30.0 else "")]
	lbl_info.text = "%s   %.0f mm   높이 %.2f m   기울기 %.1f°" % ["자유 카메라" if view == "free" else "결과 카메라", float(fr.mm), float(fr.y), rad_to_deg(float(fr.get("roll", 0.0)))]
	get_window().title = "카메라 툴 — %s%s" % [scene_id, " *" if unsaved else ""]


func _move_name(i: int) -> String:
	var p: Dictionary = rig.prepared(i)
	if not p.ok or str(p.mode) != "keys" or (p.keys as Array).size() < 2:
		return ""
	var seg: Array = rig.segment_at(p, f)
	var b: Dictionary = rig.blocks[i]
	var an: Array = rig.anchor_at(b, p, f)
	var mv := M.classify_move(seg[0].fr, seg[1].fr, {"x": an[0], "z": an[1], "rot": 0.0}, maxf(float(int(seg[1].f) - int(seg[0].f)) / FPS, 0.1))
	var names := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	var ia := (p.keys as Array).find(seg[0])
	return "%s→%s  %s\n%s %.0fmm → %s %.0fmm" % [names[mini(ia, 25)], names[mini(ia + 1, 25)], mv.ko, mv.from.size_ko, float(seg[0].fr.mm), mv.to.size_ko, float(seg[1].fr.mm)]


func _refresh_ui() -> void:
	if not ok:
		return
	ui_lock = true
	btn_result.set_pressed_no_signal(view == "result")
	btn_free.set_pressed_no_signal(view == "free")
	var i := _cur()
	var mode := "keys"
	if i < 0:
		lbl_block.text = "이 프레임은 장면의 원래 카메라입니다.\n화면을 잡고 K 를 누르면 이 샷에 새 구간이 생깁니다."
		lbl_move.text = ""
		_set_slider("shake", 0.0)
	else:
		var b: Dictionary = rig.blocks[i]
		mode = str(b.get("mode", "keys"))
		var p: Dictionary = rig.prepared(i)
		var txt := "구간 %d–%d  (%d프레임, %.1f초)" % [int(b.from), int(b.to) - 1, int(b.to) - int(b.from), (int(b.to) - int(b.from)) / FPS]
		if mode == "keys":
			txt += "\n키 %d개" % (b.get("keys", []) as Array).size()
			if (b.get("keys", []) as Array).size() == 1:
				txt += " — 고정 화면. 다른 프레임에서 K 를 한 번 더 찍으면 움직입니다."
		if not p.ok:
			txt += "\n⚠ " + _ko_error(mode, b)
		lbl_block.text = txt
		_sel_opt("interp", str(b.get("interp", "dolly")))
		_sel_opt("ease", str(b.get("ease", "inout")))
		_sel_opt("anchor", b.get("anchor", "") if b.get("anchor", "") is String else "")
		_sel_opt("aim", b.get("aim", "") if b.get("aim", "") is String else "")
		_sel_opt("rail_aim", b.get("aim", "") if b.get("aim", "") is String else "")
		_sel_opt("rail_ease", str(b.get("ease", "linear")))
		_sel_opt("who", str(b.get("who", "")))
		_set_slider("distance", float(b.get("distance", 3.0)))
		_set_slider("height", float(b.get("height", 1.6)))
		_set_slider("orbit", float(b.get("orbit", 0.0)))
		_set_slider("aim_height", float(b.get("aim_height", 1.35)))
		_set_slider("response", float(b.get("response", 0.7)))
		_set_slider("rail_response", float(b.get("response", 0.7)))
		_set_slider("lead", float(b.get("lead", 0.25)))
		_set_slider("shake", float(b.shake) if (b.get("shake") is float or b.get("shake") is int) else 0.0)
		(w["rail_info"] as Label).text = "레일 점 %d개%s" % [(b.get("path", []) as Array).size(), "" if (b.get("path", []) as Array).size() >= 2 else " — 2개 이상 필요"]
		lbl_move.text = _move_name(i) if mode == "keys" else ""
	_sel_opt("mode", mode)
	for m in sec:
		(sec[m] as Control).visible = m == mode
		(sec[m] as Control).get_parent().get_child((sec[m] as Control).get_index() - 1).visible = m == mode
	ui_lock = false
	_sync_lens()
	_update_labels()
	tl.queue_redraw()
	guides.queue_redraw()


## the lens and dutch sliders show what is on screen (keys / free camera) or the block's own value (follow / rail)
func _sync_lens() -> void:
	var fr := _screen_framing()
	var mm := float(fr.mm)
	var roll := rad_to_deg(float(fr.get("roll", 0.0)))
	var i := _cur()
	if i >= 0 and str(rig.blocks[i].get("mode", "keys")) != "keys" and view != "free":
		var b: Dictionary = rig.blocks[i]
		if b.get("mm") is float or b.get("mm") is int:
			mm = float(b.mm)
		roll = float(b.roll) if (b.get("roll") is float or b.get("roll") is int) else 0.0
	_set_slider("mm", clampf(mm, 12.0, 200.0))
	_set_slider("roll", clampf(roll, -45.0, 45.0))


func _ko_error(mode: String, b: Dictionary) -> String:
	match mode:
		"rail":
			if (b.get("path", []) as Array).size() < 2:
				return "레일 점이 2개 이상 필요합니다 (P). 지금은 원래 카메라가 보입니다."
		"follow":
			if not rig.is_cast(b.get("who"), f):
				return "따라갈 사람을 고르세요."
		"keys":
			if (b.get("keys", []) as Array).is_empty():
				return "키가 없습니다 (K)."
	return str(rig.prepared(_cur()).get("error", "설정 오류"))


# ------------------------------------------------------------------ drawing
func _draw_guides() -> void:
	if not ok:
		return
	var s := guides.size
	var line := Color(1, 1, 1, 0.32)
	if guides_on["thirds"]:
		for k in [1.0 / 3.0, 2.0 / 3.0]:
			guides.draw_line(Vector2(s.x * k, 0), Vector2(s.x * k, s.y), line, 1.0)
			guides.draw_line(Vector2(0, s.y * k), Vector2(s.x, s.y * k), line, 1.0)
	if guides_on["safe"]:
		for k in [0.9, 0.8]:
			var r := Rect2(s * (1.0 - k) * 0.5, s * k)
			guides.draw_rect(r, Color(0.4, 1.0, 0.6, 0.5) if k == 0.9 else Color(1.0, 0.85, 0.3, 0.5), false, 1.0)
	if guides_on["vertical"]:
		var vw := s.y * 9.0 / 16.0
		guides.draw_rect(Rect2((s.x - vw) * 0.5, 0, vw, s.y), Color(1.0, 0.4, 0.8, 0.7), false, 1.5)
		guides.draw_rect(Rect2(0, 0, (s.x - vw) * 0.5, s.y), Color(0, 0, 0, 0.35), true)
		guides.draw_rect(Rect2((s.x + vw) * 0.5, 0, (s.x - vw) * 0.5, s.y), Color(0, 0, 0, 0.35), true)
	guides.draw_rect(Rect2(Vector2.ZERO, s), COL_MODE["keys"] if view == "free" else Color(1, 1, 1, 0.25), false, 2.0 if view == "free" else 1.0)
	if not guides_on["marks"] or view != "free":
		return
	var i := _cur()
	if i < 0:
		return
	var b: Dictionary = rig.blocks[i]
	var p: Dictionary = rig.prepared(i)
	var font := get_theme_default_font()
	var k2 := s.x / float(vp.size.x)
	var pts := []
	if str(b.get("mode", "keys")) == "keys" and p.ok:
		for key in p.keys:
			pts.append(Vector3(key.fr.x, key.fr.y, key.fr.z))
	elif b.get("path") is Array:
		for q in b.path:
			if q is Array and q.size() >= 3:
				pts.append(Vector3(q[0], q[1], q[2]))
			elif q is Array and q.size() == 2:
				pts.append(Vector3(q[0], float(b.get("height", 1.6)), q[1]))
	var prev: Variant = null
	for n in pts.size():
		var wp: Vector3 = pts[n]
		if stage.cam.is_position_behind(wp):
			prev = null
			continue
		var sp: Vector2 = stage.cam.unproject_position(wp) * k2
		guides.draw_circle(sp, 6.0, COL_MODE[str(b.get("mode", "keys"))])
		guides.draw_string(font, sp + Vector2(9, 5), "ABCDEFGHIJKLMNOPQRSTUVWXYZ"[mini(n, 25)], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		if prev != null:
			guides.draw_line(prev, sp, Color(1, 1, 1, 0.5), 1.5)
		prev = sp


func _tl_x(fr: float) -> float:
	return 6.0 + (fr - tl_a) / maxf(float(tl_b - tl_a), 1.0) * (tl.size.x - 12.0)


func _draw_timeline() -> void:
	var s := tl.size
	tl.draw_rect(Rect2(Vector2.ZERO, s), Color(0.06, 0.065, 0.075))
	if not ok:
		return
	var font := get_theme_default_font()
	# shots
	for n in cuts.size():
		var a := int(cuts[n])
		var b := int(cuts[n + 1]) if n + 1 < cuts.size() else last + 1
		if b < tl_a or a > tl_b:
			continue
		var xa := clampf(_tl_x(a), 0, s.x)
		var xb := clampf(_tl_x(b), 0, s.x)
		tl.draw_rect(Rect2(xa + 1, 2, xb - xa - 2, 18), Color(0.17, 0.18, 0.21) if n % 2 == 0 else Color(0.14, 0.15, 0.18))
		tl.draw_line(Vector2(xa, 0), Vector2(xa, s.y), Color(1, 1, 1, 0.22), 1.0)
		if xb - xa > 26:
			tl.draw_string(font, Vector2(xa + 4, 16), str(shot_names.get(a, "")), HORIZONTAL_ALIGNMENT_LEFT, xb - xa - 6, 12, COL_DIM)
	# camera blocks
	for bi in rig.blocks.size():
		var bl: Variant = rig.blocks[bi]
		if not (bl is Dictionary) or not bl.has("from") or not bl.has("to"):
			continue
		var col: Color = COL_MODE.get(str(bl.get("mode", "keys")), Color.GRAY)
		var xa2 := _tl_x(int(bl.from))
		var xb2 := _tl_x(int(bl.to))
		tl.draw_rect(Rect2(xa2, 28, maxf(xb2 - xa2, 2.0), 20), Color(col, 0.38 if rig.prepared(bi).ok else 0.15))
		tl.draw_rect(Rect2(xa2, 28, maxf(xb2 - xa2, 2.0), 20), col, false, 1.0)
		var kn := 0
		for k in bl.get("keys", []):
			var kx := _tl_x(int(k.f))
			tl.draw_colored_polygon(PackedVector2Array([Vector2(kx, 30), Vector2(kx + 6, 38), Vector2(kx, 46), Vector2(kx - 6, 38)]), Color.WHITE if int(k.f) == f else col.lightened(0.45))
			if xb2 - xa2 > 60:
				tl.draw_string(font, Vector2(kx + 8, 43), "ABCDEFGHIJKLMNOPQRSTUVWXYZ"[mini(kn, 25)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
			kn += 1
	# ruler
	var span := tl_b - tl_a
	var step := 1
	for cand in [1, 2, 5, 10, 24, 48, 120, 240, 480]:
		step = cand
		if float(span) / cand * 48.0 < s.x:
			break
	var t0 := int(ceil(float(tl_a) / step)) * step
	for fr in range(t0, tl_b + 1, step):
		var x := _tl_x(fr)
		tl.draw_line(Vector2(x, s.y - 14), Vector2(x, s.y - 9), Color(1, 1, 1, 0.3), 1.0)
		tl.draw_string(font, Vector2(x + 2, s.y - 2), str(fr), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.45))
	var px := _tl_x(f)
	tl.draw_line(Vector2(px, 0), Vector2(px, s.y), Color(1, 0.3, 0.25), 2.0)
	tl.draw_colored_polygon(PackedVector2Array([Vector2(px - 6, 0), Vector2(px + 6, 0), Vector2(px, 9)]), Color(1, 0.3, 0.25))


func _tl_input(ev: InputEvent) -> void:
	if not ok or busy:
		return
	if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0):
		var x: float = ev.position.x
		_goto(tl_a + int(round((x - 6.0) / maxf(tl.size.x - 12.0, 1.0) * (tl_b - tl_a))))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if unsaved and ok and not args.has("test") and not w.has("close_warned"):
			w["close_warned"] = true
			_toast("저장 안 된 변경이 있습니다. Ctrl+S 로 저장하거나, 창을 한 번 더 닫으면 버리고 끝냅니다.", 6.0)
			return
		get_tree().quit()
