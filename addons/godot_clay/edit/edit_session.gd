extends RefCounted
## addons/godot_clay/edit/edit_session.gd — stateful editing session: selection, move/turn/resize, undo/redo, and recovery.
## License: AGPL-3.0-or-later (godot_clay).

const Watch := preload("res://addons/godot_clay/edit/edit_watch.gd")
const Pick := preload("res://addons/godot_clay/edit/edit_pick.gd")
const Journal := preload("res://addons/godot_clay/edit/edit_journal.gd")
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")

const MAX_UNDO := 40

var watcher := Watch.new()
var session_path := ""
var selected_id := ""
var selected_kind := ""
var tool_mode := "move"
var frame := 0
var undo_stack: Array = []
var redo_stack: Array = []
var annotations: Array = []
var pending_request := {}
var last_receipt := {}
var _drag_before_text := ""
var _drag_label := ""
var _drag_before_scene := {}


func open(scene_path: String, p_session_path: String = "", scene_name: String = "") -> Dictionary:
	var r := watcher.open(scene_path, scene_name)
	if r.has("error"): return r
	session_path = p_session_path if p_session_path != "" else Journal.default_path(scene_path)
	_recover_journal(); _validate_selection(); save_journal()
	return status()


func scene() -> Dictionary: return watcher.opened.get("scene", {})


func find_target(target_id: String) -> Dictionary:
	if target_id == "" or watcher.opened.is_empty(): return {}
	var s := scene()
	var obj: Variant = Rec.find(s.get("objects", []), target_id)
	if obj != null: return {"id": target_id, "kind": "object", "record": obj.duplicate(true)}
	for c: Variant in s.get("characters", []):
		if c is Dictionary and str(c.get("id", "")) == target_id:
			return {"id": target_id, "kind": "character", "record": c.duplicate(true)}
	return {}


func _validate_selection() -> void:
	var found := find_target(selected_id)
	selected_id = "" if found.is_empty() else selected_id
	selected_kind = "" if found.is_empty() else str(found.kind)


func select(target_id: String) -> Dictionary:
	if target_id == "":
		selected_id = ""; selected_kind = ""; save_journal()
		return {"ok": true, "selected_id": "", "selected_kind": ""}
	var found := find_target(target_id)
	if found.is_empty(): return {"ok": false, "code": "STALE_TARGET", "error": "target '%s' is not in this scene" % target_id}
	selected_id = target_id; selected_kind = str(found.kind); save_journal()
	return {"ok": true, "selected_id": selected_id, "selected_kind": selected_kind, "target": found.record}


func pick_at(uv: Vector2, cam: Dictionary) -> Dictionary:
	var hit := Pick.pick(scene(), watcher.opened.get("take", {}), float(frame), uv, cam)
	if hit.is_empty(): select(""); return {"ok": true, "hit": false, "selected_id": "", "selected_kind": ""}
	select(str(hit.id))
	return {"ok": true, "hit": true, "selected_id": selected_id, "selected_kind": selected_kind, "pick": hit}


## before_text: the file before the edit; the edit itself has been saved already.
func push_undo(label: String, before_text: String) -> void:
	var before := SceneFile.of_text(before_text, watcher.scene_path, watcher.scene_name)
	if before.has("error"): return
	var change := Journal.changes(before.scene, scene())
	if change.is_empty(): return
	undo_stack.append({"label": label, "from": change.from, "to": change.to, "selected_id": selected_id, "frame": frame})
	if undo_stack.size() > MAX_UNDO: undo_stack.pop_front()
	redo_stack.clear()


func begin_drag(label: String) -> void:
	_drag_before_text = FileAccess.get_file_as_string(watcher.scene_path); _drag_label = label
	_drag_before_scene = scene().duplicate(true)


## A click that moved nothing writes nothing.
func end_drag() -> Dictionary:
	if _drag_before_text == "": return {"ok": true, "saved": false}
	var before := _drag_before_text; var lbl := _drag_label; var was := _drag_before_scene
	_drag_before_text = ""; _drag_label = ""; _drag_before_scene = {}
	if Journal.changes(was, scene()).is_empty(): return {"ok": true, "saved": false}
	var saved_err := autosave()
	if saved_err != "": watcher.poll(true); _validate_selection(); return {"ok": false, "saved": false, "error": saved_err}
	push_undo(lbl, before); save_journal()
	return {"ok": true, "saved": true, "revision": watcher.revision, "undo_count": undo_stack.size()}


func autosave() -> String:
	var err := Journal.autosave_scene(watcher.scene_path, watcher.opened, true, watcher.revision, watcher.scene_name)
	if err == "": watcher.note_saved()
	return err


func transform_selected(mode: String, vals: Dictionary, commit_now: bool = true) -> Dictionary:
	_validate_selection()
	if selected_id == "": return {"ok": false, "code": "NO_SELECTION", "error": "select an object or character first"}
	var before_text := FileAccess.get_file_as_string(watcher.scene_path) if commit_now else ""
	var err := _apply_transform_in_memory(selected_id, selected_kind, mode, vals)
	if err != "": return {"ok": false, "code": "INVALID_TRANSFORM", "error": err}
	if not commit_now: return {"ok": true, "selected_id": selected_id, "target": find_target(selected_id).get("record", {})}
	var save_err := autosave()
	if save_err != "": watcher.poll(true); _validate_selection(); return {"ok": false, "code": "SAVE_FAILED", "error": save_err}
	push_undo("%s:%s" % [mode, selected_id], before_text); save_journal()
	return {"ok": true, "selected_id": selected_id, "selected_kind": selected_kind, "mode": mode,
		"target": find_target(selected_id).get("record", {}), "revision": watcher.revision, "undo_count": undo_stack.size()}


func _apply_transform_in_memory(id: String, kind: String, mode: String, vals: Dictionary) -> String:
	var s := scene()
	if kind == "object":
		var cur: Variant = Rec.find(s.get("objects", []), id)
		if cur == null: return "object '%s' not found" % id
		var patch := {}
		if mode == "move":
			patch = {"x": float(vals.get("x", float(cur.x) + float(vals.get("dx", 0.0)))),
				"y": float(vals.get("y", float(cur.y) + float(vals.get("dy", 0.0)))),
				"z": float(vals.get("z", float(cur.z) + float(vals.get("dz", 0.0))))}
		elif mode == "turn":
			patch = {"rot": float(vals.get("rot", float(cur.rot) + float(vals.get("d_rot", vals.get("dyaw", 0.0))))),
				"rotX": float(vals.get("rotX", float(cur.get("rotX", 0.0)) + float(vals.get("d_rotX", 0.0)))),
				"rotZ": float(vals.get("rotZ", float(cur.get("rotZ", 0.0)) + float(vals.get("d_rotZ", 0.0))))}
		elif mode == "resize":
			var f := float(vals.get("factor", 1.0))
			patch = {"scaleX": clampf(float(vals.get("scaleX", float(cur.get("scaleX", 1.0)) * f)), 0.05, 50.0),
				"scaleY": clampf(float(vals.get("scaleY", float(cur.get("scaleY", 1.0)) * f)), 0.05, 50.0),
				"scaleZ": clampf(float(vals.get("scaleZ", float(cur.get("scaleZ", 1.0)) * f)), 0.05, 50.0)}
		else: return "unknown transform mode '%s'" % mode
		var res := Commands.run(s, "object.update", {"id": id, "patch": patch}, {"origin": "editor"})
		return "" if bool(res.get("ok", false)) else str(res.get("message", "transform refused"))
	if kind == "character":
		var chars: Array = s.get("characters", [])
		for i in chars.size():
			if chars[i] is Dictionary and str(chars[i].get("id", "")) == id:
				var c: Dictionary = (chars[i] as Dictionary).duplicate(true)
				if mode == "move":
					c["x"] = float(vals.get("x", float(c.get("x", 0.0)) + float(vals.get("dx", 0.0))))
					c["y"] = float(vals.get("y", float(c.get("y", 0.0)) + float(vals.get("dy", 0.0))))
					c["z"] = float(vals.get("z", float(c.get("z", 0.0)) + float(vals.get("dz", 0.0))))
				elif mode == "turn": c["rot"] = float(vals.get("rot", float(c.get("rot", 0.0)) + float(vals.get("d_rot", vals.get("dyaw", 0.0)))))
				elif mode == "resize":
					var ns := clampf(float(vals.get("scale", vals.get("body", float(c.get("body", 1.0)) * float(vals.get("factor", 1.0))))), 0.2, 5.0)
					c["body"] = ns; c["scale"] = ns
				else: return "unknown transform mode '%s'" % mode
				chars[i] = c; s["characters"] = chars; s.get_or_add("stage", {})["characters"] = chars
				return ""
	return "target '%s' not found" % id


func undo() -> Dictionary:
	if undo_stack.is_empty(): return {"ok": false, "code": "NOTHING_TO_UNDO", "error": "undo history is empty"}
	return _replay(undo_stack, redo_stack, "to", "from", "undo")


func redo() -> Dictionary:
	if redo_stack.is_empty(): return {"ok": false, "code": "NOTHING_TO_REDO", "error": "redo history is empty"}
	return _replay(redo_stack, undo_stack, "from", "to", "redo")


## One edit taken back or made again in the file as it is now, so that what an AI or a person wrote into it meanwhile stays.
func _replay(source: Array, target: Array, from: String, to: String, action: String) -> Dictionary:
	var entry: Dictionary = source[-1]; var label := str(entry.get("label", "edit"))
	var done := Journal.replay(FileAccess.get_file_as_string(watcher.scene_path), watcher.scene_path, watcher.scene_name, entry[from], entry[to])
	if done.has("error"): return {"ok": false, "code": "SCENE_UNREADABLE", "error": "cannot %s now: %s" % [action, done.error]}
	if not done.changed:
		source.pop_back(); save_journal()
		return {"ok": false, "code": "CHANGED_ELSEWHERE", "error": "cannot %s %s: the file was changed there since; that step is dropped" % [action, label]}
	var failed := Journal.replace_file(watcher.scene_path, done.text)
	if failed != "": return {"ok": false, "code": "SAVE_FAILED", "error": failed}
	target.append(source.pop_back()); watcher.poll(true)
	selected_id = str(entry.get("selected_id", selected_id)); _validate_selection(); save_journal()
	return {"ok": true, "action": action, "label": label, "selected_id": selected_id,
		"revision": watcher.revision, "undo_count": undo_stack.size(), "redo_count": redo_stack.size()}


func save_journal() -> bool:
	return Journal.write_journal(session_path, {"scene_file": watcher.scene_path, "revision": watcher.revision,
		"selected_id": selected_id, "selected_kind": selected_kind, "tool_mode": tool_mode, "frame": frame,
		"undo_stack": undo_stack, "redo_stack": redo_stack, "annotations": annotations,
		"pending_request": pending_request, "last_receipt": last_receipt})


func _recover_journal() -> void:
	var j := Journal.read_journal(session_path)
	if j.is_empty(): return
	selected_id = str(j.get("selected_id", "")); selected_kind = str(j.get("selected_kind", ""))
	tool_mode = str(j.get("tool_mode", "move")); frame = maxi(0, int(j.get("frame", 0)))
	undo_stack = _steps(j.get("undo_stack"))
	redo_stack = _steps(j.get("redo_stack"))
	annotations = (j.get("annotations") as Array).duplicate(true) if j.get("annotations") is Array else []
	pending_request = (j.get("pending_request") as Dictionary).duplicate(true) if j.get("pending_request") is Dictionary else {}
	last_receipt = (j.get("last_receipt") as Dictionary).duplicate(true) if j.get("last_receipt") is Dictionary else {}


static func _steps(v: Variant) -> Array:
	if not v is Array: return []
	return (v as Array).filter(func(e: Variant) -> bool: return e is Dictionary and e.get("from") is Dictionary and e.get("to") is Dictionary).duplicate(true)


func poll_external() -> Dictionary:
	var r := watcher.poll(false)
	if bool(r.get("changed", false)): _recover_journal(); _validate_selection()
	return r


func status() -> Dictionary:
	var base := watcher.summary()
	return base.merged({"session_file": session_path, "selected_id": selected_id, "selected_kind": selected_kind,
		"tool_mode": tool_mode, "frame": frame, "undo_count": undo_stack.size(), "redo_count": redo_stack.size(),
		"annotations_count": annotations.size(), "pending_request": pending_request}, true)


static func cli_run(args: Dictionary) -> Dictionary:
	var s := new()
	var opened := s.open(str(args.get("edit_scene", "")), str(args.get("edit_session", "")), str(args.get("edit_name", "")))
	if opened.has("error") and not bool(opened.get("ok", false)): return {"ok": false, "error": str(opened.error)}
	if args.has("edit_at"): s.frame = maxi(0, int(args.edit_at))
	var req := {"op": str(args.get("edit_op", "status"))}
	if args.has("edit_op_file"):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(args.edit_op_file)))
		if not (raw is Dictionary): return {"ok": false, "error": "invalid JSON op file: %s" % str(args.edit_op_file)}
		req = raw
	var op := str(req.get("op", "status"))
	if op == "status": return s.status()
	if op == "select": return s.select(str(req.get("id", "")))
	if op in ["move", "turn", "resize"]:
		if req.has("id"):
			var sel := s.select(str(req.id))
			if not bool(sel.get("ok", false)): return sel
		return s.transform_selected(op, req)
	if op == "undo": return s.undo()
	if op == "redo": return s.redo()
	return _dispatch_extension(s, op, req)


static func _dispatch_extension(s: RefCounted, op: String, req: Dictionary) -> Dictionary:
	if op in ["queue_prompt", "ask", "apply_selected"]:
		return (load("res://addons/godot_clay/edit/edit_guard.gd") as GDScript).cli_dispatch(s, req)
	if op in ["annotate", "notes", "resolve_note", "remove_note"]:
		return (load("res://addons/godot_clay/edit/edit_notes.gd") as GDScript).cli_dispatch(s, req)
	return {"ok": false, "error": "unknown edit op '%s'" % op}
