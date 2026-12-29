extends RefCounted
## addons/godot_clay/edit/edit_panel.gd — UI builder and status formatter for `live_editor.gd`.
## License: AGPL-3.0-or-later (godot_clay).

const PANEL_W := 348.0
const BAR_H := 42.0
const COL_BG := Color(0.085, 0.09, 0.105)
const COL_TEXT := Color(0.9, 0.91, 0.93)
const COL_DIM := Color(0.62, 0.65, 0.7)
const COL_ACC := Color(1.0, 0.72, 0.2)
const COL_OK := Color(0.36, 0.85, 0.54)
const COL_ERR := Color(0.95, 0.36, 0.34)


static func mk_label(text: String, col: Color, fsize: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", fsize)
	return l


static func build_chrome(host: Control, vp: SubViewport, on_mode: Callable, on_undo: Callable, on_redo: Callable, on_prompt: Callable) -> Dictionary:
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(bg)
	bg.move_to_front()

	var pic := TextureRect.new()
	pic.texture = vp.get_texture()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	host.add_child(pic)

	var top_bar := PanelContainer.new()
	host.add_child(top_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	top_bar.add_child(row)
	var lbl_status := mk_label("Watching scene...", COL_ACC, 14)
	var lbl_frame := mk_label("f 0", COL_TEXT, 14)
	var lbl_saved := mk_label("Auto-save ON", COL_OK, 13)
	var lbl_error := mk_label("", COL_ERR, 13)
	for n: Control in [lbl_status, lbl_frame, lbl_saved, lbl_error]:
		row.add_child(n)

	var side_panel := PanelContainer.new()
	host.add_child(side_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_panel.add_child(scroll)
	var side_box := VBoxContainer.new()
	side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_box.add_theme_constant_override("separation", 6)
	scroll.add_child(side_box)

	var modes := HBoxContainer.new()
	for pair: Array in [["Move (W)", "move"], ["Turn (E)", "turn"], ["Size (R)", "resize"], ["Mark (M)", "mark"]]:
		var b := Button.new()
		b.text = str(pair[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m := str(pair[1])
		b.pressed.connect(func() -> void: on_mode.call(m))
		modes.add_child(b)
	side_box.add_child(modes)

	var hist := HBoxContainer.new()
	var b_undo := Button.new()
	b_undo.text = "Undo (Ctrl+Z)"
	b_undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_undo.pressed.connect(on_undo)
	var b_redo := Button.new()
	b_redo.text = "Redo (Ctrl+Y)"
	b_redo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_redo.pressed.connect(on_redo)
	hist.add_child(b_undo)
	hist.add_child(b_redo)
	side_box.add_child(hist)

	var lbl_selected := mk_label("Selected: (none)", COL_TEXT, 13)
	lbl_selected.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_box.add_child(lbl_selected)

	var prompt_input := LineEdit.new()
	prompt_input.placeholder_text = "Select, then chat (e.g. make it bigger / 더 크게)"
	prompt_input.text_submitted.connect(on_prompt)
	side_box.add_child(prompt_input)

	var note_input := LineEdit.new()
	note_input.placeholder_text = "Mark note (circle in Mark mode)"
	side_box.add_child(note_input)

	var lbl_things := mk_label("No scene loaded.", COL_DIM, 13)
	lbl_things.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_box.add_child(lbl_things)

	return {
		"pic": pic,
		"top_bar": top_bar,
		"side_panel": side_panel,
		"lbl_status": lbl_status,
		"lbl_frame": lbl_frame,
		"lbl_saved": lbl_saved,
		"lbl_error": lbl_error,
		"lbl_selected": lbl_selected,
		"lbl_things": lbl_things,
		"prompt_input": prompt_input,
		"note_input": note_input,
	}


static func layout_chrome(sz: Vector2, ui: Dictionary, overlay: Control = null) -> void:
	if ui.is_empty():
		return
	var top_bar: Control = ui.top_bar
	var side_panel: Control = ui.side_panel
	var pic: Control = ui.pic
	top_bar.position = Vector2.ZERO
	top_bar.size = Vector2(sz.x, BAR_H)
	side_panel.position = Vector2(maxf(0.0, sz.x - PANEL_W), BAR_H)
	side_panel.size = Vector2(minf(PANEL_W, sz.x), maxf(0.0, sz.y - BAR_H))
	var available := Vector2(maxf(64.0, sz.x - PANEL_W), maxf(64.0, sz.y - BAR_H))
	var texture_size := Vector2((pic as TextureRect).texture.get_size())
	var scale_factor := minf(available.x / texture_size.x, available.y / texture_size.y)
	pic.size = texture_size * scale_factor
	pic.position = Vector2(0.0, BAR_H) + (available - pic.size) * 0.5
	if overlay != null:
		overlay.position = pic.position
		overlay.size = pic.size


static func format_inspector(session: RefCounted, ui: Dictionary) -> void:
	var s: Dictionary = session.status()
	(ui.lbl_status as Label).text = "LIVE %s  rev:%s  undo:%d" % [
		str(s.get("scene", "")), str(s.get("revision", "")).left(8), int(s.get("undo_count", 0))
	]
	(ui.lbl_error as Label).text = str(s.get("error", ""))
	var found: Dictionary = session.find_target(session.selected_id)
	if found.is_empty():
		(ui.lbl_selected as Label).text = "Selected: (none) — click an object or character"
	else:
		var rec: Dictionary = found.record
		(ui.lbl_selected as Label).text = "Selected: %s [%s]\npos [%.2f, %.2f, %.2f]  yaw %.1f°  scale %.2f" % [
			session.selected_id, session.selected_kind,
			float(rec.get("x", 0.0)), float(rec.get("y", 0.0)), float(rec.get("z", 0.0)),
			float(rec.get("rot", 0.0)), float(rec.get("scaleX", rec.get("body", 1.0))),
		]
	var rows := PackedStringArray()
	for t: Dictionary in s.get("things", []):
		var mark := "▶" if str(t.id) == session.selected_id else "•"
		rows.append("%s %s (%s) [%.1f, %.1f, %.1f]" % [mark, str(t.id), str(t.kind), float(t.at[0]), float(t.at[1]), float(t.at[2])])
	for c: Dictionary in s.get("characters", []):
		var mark_c := "▶" if str(c.id) == session.selected_id else "•"
		rows.append("%s [char] %s [%.1f, %.1f, %.1f]" % [mark_c, str(c.id), float(c.at[0]), float(c.at[1]), float(c.at[2])])
	for raw_a: Variant in session.annotations:
		if not (raw_a is Dictionary) or str(raw_a.get("status", "open")) != "open": continue
		var a: Dictionary = raw_a
		var j: Variant = a.get("joint")
		var spot := str(j.get("name", "")) if j is Dictionary else str(a.get("part", ""))
		rows.append("⚑ %s f%d %s:%s (%s) — %s" % [str(a.get("id", "")), int(a.get("frame", 0)),
			str(a.get("target_id", "")), spot, str((a.get("view", {}) as Dictionary).get("side", "")), str(a.get("note", ""))])
	(ui.lbl_things as Label).text = "\n".join(rows) if rows.size() > 0 else "(empty scene)"
