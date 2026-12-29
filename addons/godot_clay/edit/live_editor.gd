extends Control
## addons/godot_clay/edit/live_editor.gd — persistent live scene editor window (`clay.sh edit --scene FILE`).
## Supports live external reload, 3D click selection, drag move/turn/resize, atomic auto-save, and undo/redo.
## License: AGPL-3.0-or-later (godot_clay).

const Watch := preload("res://addons/godot_clay/edit/edit_watch.gd")
const Session := preload("res://addons/godot_clay/edit/edit_session.gd")
const Pick := preload("res://addons/godot_clay/edit/edit_pick.gd")
const PanelUI := preload("res://addons/godot_clay/edit/edit_panel.gd")
const Overlay := preload("res://addons/godot_clay/edit/edit_overlay.gd")
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")

const POLL_SEC := 0.15

var args := {}
var session := Session.new()
var vp: SubViewport
var world_root: Node3D
var cam: Camera3D
var built := {}
var ui := {}
var overlay: Control
var frame_last := 120
var fps := 24.0
var playing := false
var play_accum := 0.0
var watch_accum := 0.0
var free_cam := false
var orbit_target := Vector3(0.0, 0.8, 0.0)
var orbit_dist := 6.0
var orbit_yaw := 0.42
var orbit_pitch := -0.28
var orbit_fov := 35.0
var cam_drag := ""
var gizmo_drag := false
var drag_plane_pt := Vector3.ZERO
var drag_plane_n := Vector3.UP
var drag_start_hit := Vector3.ZERO
var drag_start_rec := {}
var mark_start_uv := Vector2(-1.0, -1.0)
var mark_cur_uv := Vector2(-1.0, -1.0)


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv[0].begins_with("edit_"): args[kv[0].substr(5)] = kv[1] if kv.size() > 1 else "1"
	_setup_window()
	_build_viewport()
	ui = PanelUI.build_chrome(self, vp, _set_mode, _do_undo, _do_redo, _on_prompt_submitted)
	overlay = Overlay.new(); add_child(overlay)
	resized.connect(_layout); _layout()
	await get_tree().process_frame
	_boot()


func _setup_window() -> void:
	var win := get_window(); win.min_size = Vector2i(1040, 640)
	win.title = "Clay Live Editor — %s" % str(args.get("scene", "scene")).get_file()
	if args.has("win"):
		var q := str(args["win"]).split("x")
		if q.size() == 2: win.size = Vector2i(maxi(640, int(q[0])), maxi(480, int(q[1])))
	set_anchors_preset(Control.PRESET_FULL_RECT); Engine.max_fps = 60
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_viewport() -> void:
	vp = SubViewport.new(); vp.size = _wanted_size(); vp.msaa_3d = Viewport.MSAA_4X
	vp.positional_shadow_atlas_size = 4096; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true; add_child(vp)
	world_root = Node3D.new(); world_root.name = "StageRoot"; vp.add_child(world_root)
	cam = Camera3D.new(); cam.near = 0.05; cam.far = 150.0; vp.add_child(cam); cam.make_current()


func _wanted_size() -> Vector2i:
	if args.has("size"):
		var q := str(args["size"]).split("x")
		if q.size() == 2 and int(q[0]) >= 64 and int(q[1]) >= 64: return Vector2i(int(q[0]), int(q[1]))
	return Vector2i(1280, 720)


func _layout() -> void: PanelUI.layout_chrome(size, ui, overlay)


func _boot() -> void:
	var path := str(args.get("scene", ""))
	if path == "": (ui.lbl_error as Label).text = "edit_scene=<file.json> is required"; return
	var res := session.open(path, str(args.get("session", "")), str(args.get("name", "")))
	if res.has("error") and not bool(res.get("ok", false)): (ui.lbl_error as Label).text = str(res.error); return
	if args.has("at"): session.frame = maxi(0, int(args["at"]))
	_reload_stage(true)


func camera_dict() -> Dictionary:
	var pic: Control = ui.pic
	var aspect := pic.size.x / maxf(pic.size.y, 1.0) if pic.size.y > 0.0 else 16.0 / 9.0
	return {"pos": [cam.position.x, cam.position.y, cam.position.z], "look_at": [orbit_target.x, orbit_target.y, orbit_target.z], "fov": cam.fov, "aspect": aspect}


func _reload_stage(fit_camera: bool) -> void:
	if session.watcher.opened.is_empty(): return
	built = Watch.rebuild_stage(world_root, session.watcher.opened, {"theme": str(args.get("theme", "dark")), "finish": str(args.get("finish", ""))})
	frame_last = maxi(int(session.watcher.opened.take.get("frameCount", 0)) - 1, 120)
	fps = float(session.watcher.opened.take.get("fps", 24.0))
	if fit_camera and not free_cam: _sync_scene_camera()
	_apply_frame(session.frame); _refresh_labels()


func _sync_scene_camera() -> void:
	var v := SceneFile.view(session.watcher.opened, float(session.frame))
	var p := Vector3(float(v.pos[0]), float(v.pos[1]), float(v.pos[2]))
	orbit_target = Vector3(float(v.look_at[0]), float(v.look_at[1]), float(v.look_at[2]))
	var delta := p - orbit_target; orbit_dist = maxf(delta.length(), 0.4)
	orbit_yaw = atan2(delta.x, delta.z); orbit_pitch = -asin(clampf(delta.y / orbit_dist, -0.98, 0.98))
	orbit_fov = float(v.fov); _update_camera_transform()


func _update_camera_transform() -> void:
	var cp := cos(orbit_pitch)
	cam.position = orbit_target + Vector3(sin(orbit_yaw) * cp, -sin(orbit_pitch), cos(orbit_yaw) * cp) * orbit_dist
	cam.fov = clampf(orbit_fov, 10.0, 110.0)
	var dir := orbit_target - cam.position
	if dir.length() > 1e-5: cam.look_at(orbit_target, Vector3.UP if absf(dir.normalized().y) < 0.999 else Vector3.FORWARD)
	_redraw_overlay()


func _apply_frame(f_next: int) -> void:
	session.frame = clampi(f_next, 0, maxi(frame_last, 0))
	Watch.place_frame(built, session.watcher.opened, session.frame)
	if not free_cam: _sync_scene_camera()
	(ui.lbl_frame as Label).text = "f %d / %d  [%s]" % [session.frame, frame_last, session.tool_mode.to_upper()]
	_redraw_overlay()


func _set_mode(m: String) -> void: session.tool_mode = m; session.save_journal(); _apply_frame(session.frame); _refresh_labels()


func _do_undo() -> void:
	var r := session.undo(); _reload_stage(false)
	if bool(r.get("ok", false)): (ui.lbl_saved as Label).text = "Undid %s" % str(r.get("label", ""))
	else: (ui.lbl_error as Label).text = str(r.get("error", ""))


func _do_redo() -> void:
	var r := session.redo(); _reload_stage(false)
	if bool(r.get("ok", false)): (ui.lbl_saved as Label).text = "Redid %s" % str(r.get("label", ""))
	else: (ui.lbl_error as Label).text = str(r.get("error", ""))


func _on_prompt_submitted(text: String) -> void:
	var clean := text.strip_edges()
	if clean == "": return
	var r: Dictionary = (load("res://addons/godot_clay/edit/edit_guard.gd") as GDScript).apply_prompt(session, clean, session.selected_id)
	if bool(r.get("ok", false)):
		(ui.prompt_input as LineEdit).text = ""; (ui.lbl_saved as Label).text = "Updated %s" % session.selected_id; _reload_stage(false)
	else: (ui.lbl_error as Label).text = str(r.get("error", "request refused"))


func _refresh_labels() -> void: PanelUI.format_inspector(session, ui); _redraw_overlay()


func _redraw_overlay() -> void:
	if overlay != null and overlay.has_method("sync_view"): overlay.call("sync_view", session, camera_dict(), mark_start_uv, mark_cur_uv)


func _process(dt: float) -> void:
	watch_accum += dt
	if watch_accum >= POLL_SEC and not gizmo_drag:
		watch_accum = 0.0
		if bool(session.poll_external().get("changed", false)): _reload_stage(false)
	if playing:
		play_accum += dt * fps
		if play_accum >= 1.0: var st := int(play_accum); play_accum -= float(st); _apply_frame((session.frame + st) % (frame_last + 1))


func _screen_uv(pos: Vector2) -> Vector2:
	var pic: Control = ui.pic
	return Vector2(clampf((pos.x - pic.position.x) / maxf(pic.size.x, 1.0), 0.0, 1.0), clampf((pos.y - pic.position.y) / maxf(pic.size.y, 1.0), 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.ctrl_pressed and event.keycode == KEY_Z:
			if event.shift_pressed: _do_redo()
			else: _do_undo()
			return
		if event.ctrl_pressed and event.keycode == KEY_Y: _do_redo(); return
		match event.keycode:
			KEY_SPACE: playing = not playing
			KEY_LEFT: playing = false; _apply_frame(session.frame - (10 if event.shift_pressed else 1))
			KEY_RIGHT: playing = false; _apply_frame(session.frame + (10 if event.shift_pressed else 1))
			KEY_W, KEY_1: _set_mode("move")
			KEY_E, KEY_2: _set_mode("turn")
			KEY_R, KEY_3: _set_mode("resize")
			KEY_M, KEY_4: _set_mode("mark")
			KEY_C:
				free_cam = not free_cam
				if not free_cam: _sync_scene_camera()
	elif event is InputEventMouseButton:
		var pic: Control = ui.pic; var inside := Rect2(pic.position, pic.size).has_point(event.position)
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and inside: _on_left_press(_screen_uv(event.position), event.shift_pressed)
			elif not event.pressed: _on_left_release(_screen_uv(event.position))
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			cam_drag = "orbit" if (event.pressed and inside) else ""
			if event.pressed and inside: free_cam = true
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			cam_drag = "pan" if (event.pressed and inside) else ""
			if event.pressed and inside: free_cam = true
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed and inside:
			free_cam = true; orbit_dist = clampf(orbit_dist * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.4, 120.0)
			_update_camera_transform()
	elif event is InputEventMouseMotion:
		if gizmo_drag: _on_left_drag(_screen_uv(event.position))
		elif mark_start_uv.x >= 0.0: mark_cur_uv = _screen_uv(event.position); _redraw_overlay()
		elif cam_drag == "orbit":
			orbit_yaw -= event.relative.x * 0.007; orbit_pitch = clampf(orbit_pitch - event.relative.y * 0.007, -1.45, 1.45)
			_update_camera_transform()
		elif cam_drag == "pan":
			var shift: Vector3 = (-cam.global_transform.basis.x * event.relative.x + cam.global_transform.basis.y * event.relative.y)
			orbit_target += shift * (orbit_dist * 0.0015); _update_camera_transform()


func _on_left_press(uv: Vector2, vertical_move: bool) -> void:
	if session.tool_mode == "mark": mark_start_uv = uv; mark_cur_uv = uv; _redraw_overlay(); return
	var picked := session.pick_at(uv, camera_dict()); _refresh_labels()
	if not bool(picked.get("hit", false)): return
	var found := session.find_target(session.selected_id)
	if found.is_empty(): return
	drag_start_rec = found.record
	drag_plane_pt = Vector3(float(drag_start_rec.get("x", 0.0)), float(drag_start_rec.get("y", 0.0)), float(drag_start_rec.get("z", 0.0)))
	drag_plane_n = -cam.global_transform.basis.z.slide(Vector3.UP).normalized() if vertical_move else Vector3.UP
	if drag_plane_n.length() < 1e-4: drag_plane_n = Vector3.UP
	var ray := Pick.ray_from_uv(uv, camera_dict())
	var hit: Variant = Pick.plane_hit(ray.origin, ray.dir, drag_plane_pt, drag_plane_n)
	if hit is Vector3: drag_start_hit = hit; gizmo_drag = true; session.begin_drag("%s:%s" % [session.tool_mode, session.selected_id])


func _on_left_drag(uv: Vector2) -> void:
	var ray := Pick.ray_from_uv(uv, camera_dict())
	var hit: Variant = Pick.plane_hit(ray.origin, ray.dir, drag_plane_pt, drag_plane_n)
	if not (hit is Vector3): return
	var h: Vector3 = hit; var d := h - drag_start_hit
	if session.tool_mode == "move":
		var nx := float(drag_start_rec.get("x", 0.0)) + (0.0 if drag_plane_n != Vector3.UP else d.x)
		var ny := maxf(0.0, float(drag_start_rec.get("y", 0.0)) + (d.y if drag_plane_n != Vector3.UP else 0.0))
		var nz := float(drag_start_rec.get("z", 0.0)) + (0.0 if drag_plane_n != Vector3.UP else d.z)
		session.transform_selected("move", {"x": nx, "y": ny, "z": nz}, false)
	elif session.tool_mode == "turn":
		session.transform_selected("turn", {"rot": float(drag_start_rec.get("rot", 0.0)) + Pick.yaw_delta_deg(drag_plane_pt, drag_start_hit, h)}, false)
	elif session.tool_mode == "resize":
		var r := Pick.scale_ratio(drag_plane_pt, drag_start_hit, h)
		var sx := float(drag_start_rec.get("scaleX", 1.0)) * r
		var sy := float(drag_start_rec.get("scaleY", 1.0)) * r
		var sz := float(drag_start_rec.get("scaleZ", 1.0)) * r
		session.transform_selected("resize", {"scaleX": sx, "scaleY": sy, "scaleZ": sz, "scale": float(drag_start_rec.get("body", 1.0)) * r}, false)
	_apply_frame(session.frame); _refresh_labels()     # only placed anew: building the whole stage for every step of the mouse is slow


func _on_left_release(uv: Vector2) -> void:
	if mark_start_uv.x >= 0.0:
		var c_uv := mark_start_uv; var rad := maxf(c_uv.distance_to(uv), 0.03)
		mark_start_uv = Vector2(-1.0, -1.0); mark_cur_uv = Vector2(-1.0, -1.0)
		var note := (ui.note_input as LineEdit).text.strip_edges()
		var mr: Dictionary = (load("res://addons/godot_clay/edit/edit_notes.gd") as GDScript).add_mark(session, c_uv, rad, note, camera_dict())
		if bool(mr.get("ok", false)):
			var a: Dictionary = mr.annotation; (ui.note_input as LineEdit).text = ""
			(ui.lbl_saved as Label).text = "Marked %s → %s" % [str(a.get("id", "")), str(a.get("target_id", ""))]
		_refresh_labels()
	if gizmo_drag:
		gizmo_drag = false; var r := session.end_drag()
		if bool(r.get("saved", false)): (ui.lbl_saved as Label).text = "Auto-saved (%d undo)" % int(r.get("undo_count", 0))
		if bool(r.get("saved", false)) or r.has("error"): _reload_stage(false)
		else: _refresh_labels()
		if r.has("error"): (ui.lbl_error as Label).text = "Not saved: %s" % str(r.error)
