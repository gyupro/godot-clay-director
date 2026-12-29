extends Control
## addons/godot_clay/edit/edit_overlay.gd — 2D HUD overlay drawing selection reticles and error spot annotations over the 3D SubViewport.
## License: AGPL-3.0-or-later (godot_clay).

const Pick := preload("res://addons/godot_clay/edit/edit_pick.gd")

const COL_SEL := Color(1.0, 0.75, 0.22, 0.92)
const COL_MARK_CUR := Color(0.98, 0.34, 0.32, 0.95)
const COL_MARK_OTHER := Color(0.98, 0.55, 0.32, 0.42)
const COL_DRAG := Color(1.0, 0.28, 0.52, 0.95)

var _sel_uv := Vector2(-1.0, -1.0)
var _sel_label := ""
var _marks: Array = []
var _drag_center := Vector2(-1.0, -1.0)
var _drag_rad := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func sync_view(session: RefCounted, cam: Dictionary, drag_start_uv: Vector2, drag_cur_uv: Vector2) -> void:
	_sel_uv = Vector2(-1.0, -1.0)
	_sel_label = ""
	var found: Dictionary = session.find_target(session.selected_id)
	if not found.is_empty():
		var rec: Dictionary = found.record
		var y_off := 0.9 * float(rec.get("body", 1.0)) if found.kind == "character" else float(rec.get("height", 0.4)) * 0.5
		var wpt := Vector3(float(rec.get("x", 0.0)), float(rec.get("y", 0.0)) + y_off, float(rec.get("z", 0.0)))
		var pr := Pick.project_point(wpt, cam)
		if bool(pr.in_front):
			_sel_uv = pr.uv
			_sel_label = "%s [%s]" % [session.selected_id, session.selected_kind]

	_marks.clear()
	for raw: Variant in session.annotations:
		if not (raw is Dictionary) or str(raw.get("status", "open")) != "open":
			continue
		var a: Dictionary = raw
		var m: Dictionary = a.get("mark", {}) if a.get("mark") is Dictionary else {}
		var uv_a: Array = m.get("screen_uv", [0.5, 0.5])
		var draw_uv := Vector2(float(uv_a[0]), float(uv_a[1]))
		if m.get("world_hit") is Array and (m.world_hit as Array).size() == 3:
			var wh: Array = m.world_hit
			var pr_m := Pick.project_point(Vector3(float(wh[0]), float(wh[1]), float(wh[2])), cam)
			if bool(pr_m.in_front):
				draw_uv = pr_m.uv
		var j: Variant = a.get("joint")
		var spot := str(j.get("name", "")) if j is Dictionary else str(a.get("part", ""))
		var badge := "%s f%d %s%s (%s)" % [
			str(a.get("id", "note")),
			int(a.get("frame", 0)),
			str(a.get("target_id", "stage")),
			(":" + spot) if spot != "" else "",
			str((a.get("view", {}) as Dictionary).get("side", "view")),
		]
		_marks.append({
			"uv": draw_uv,
			"rad": float(m.get("radius_uv", 0.05)),
			"current_frame": int(a.get("frame", -1)) == int(session.frame),
			"badge": badge,
			"note": str(a.get("note", "")),
		})

	if drag_start_uv.x >= 0.0 and drag_cur_uv.x >= 0.0:
		_drag_center = drag_start_uv
		_drag_rad = maxf(drag_start_uv.distance_to(drag_cur_uv), 0.025)
	else:
		_drag_center = Vector2(-1.0, -1.0)
		_drag_rad = 0.0
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var diag := minf(size.x, size.y)
	if _sel_uv.x >= 0.0:
		var sp := Vector2(_sel_uv.x * size.x, _sel_uv.y * size.y)
		draw_arc(sp, 18.0, 0.0, TAU, 32, COL_SEL, 2.0, true)
		if font != null:
			draw_string(font, sp + Vector2(22.0, 5.0), _sel_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, COL_SEL)

	for m: Dictionary in _marks:
		var mp := Vector2((m.uv as Vector2).x * size.x, (m.uv as Vector2).y * size.y)
		var r_px := clampf(float(m.rad) * diag, 14.0, 220.0)
		var col := COL_MARK_CUR if bool(m.current_frame) else COL_MARK_OTHER
		draw_arc(mp, r_px, 0.0, TAU, 40, col, 2.5 if bool(m.current_frame) else 1.5, true)
		if font != null:
			draw_string(font, mp + Vector2(r_px + 6.0, -4.0), str(m.badge), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
			if bool(m.current_frame) and str(m.note) != "":
				draw_string(font, mp + Vector2(r_px + 6.0, 12.0), str(m.note), HORIZONTAL_ALIGNMENT_LEFT, 260.0, 12, col)

	if _drag_center.x >= 0.0:
		var dp := Vector2(_drag_center.x * size.x, _drag_center.y * size.y)
		draw_arc(dp, clampf(_drag_rad * diag, 12.0, 260.0), 0.0, TAU, 40, COL_DRAG, 2.5, true)
