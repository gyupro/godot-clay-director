extends RefCounted
## addons/godot_clay/edit/edit_guard.gd — links natural-language change requests strictly to the selected target ID.
## Verifies target existence, revision, before/after target state, and prevents any mutation of non-selected entities.
## License: AGPL-3.0-or-later (godot_clay).

const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")

const ALLOWED_COMMANDS := ["object.set", "object.update", "object.rename", "object.sculpt", "objects.arrange", "character.transform"]
const COLOR_WORDS := {
	"red": "#d94a4a", "빨간": "#d94a4a", "빨강": "#d94a4a",
	"blue": "#4a7bd9", "파란": "#4a7bd9", "파랑": "#4a7bd9",
	"green": "#4fa86a", "초록": "#4fa86a", "녹색": "#4fa86a",
	"yellow": "#e2c04a", "노란": "#e2c04a", "노랑": "#e2c04a",
	"white": "#f0f2f4", "하얀": "#f0f2f4", "흰색": "#f0f2f4",
	"black": "#22252a", "검은": "#22252a", "검정": "#22252a",
}


static func queue_prompt(session: RefCounted, prompt: String) -> Dictionary:
	if prompt.strip_edges() == "": return {"ok": false, "code": "EMPTY_PROMPT", "error": "prompt text is required"}
	if str(session.selected_id) == "": return {"ok": false, "code": "NO_SELECTION", "error": "select a target before sending a change request"}
	var found: Dictionary = session.find_target(session.selected_id)
	if found.is_empty(): return {"ok": false, "code": "STALE_TARGET", "error": "selected target '%s' is no longer in the scene" % session.selected_id}
	var req := {"request_id": "req-%d" % Time.get_ticks_usec(), "target_id": str(session.selected_id), "target_kind": str(found.kind),
		"prompt": prompt.strip_edges(), "frame": int(session.frame), "revision": str(session.watcher.revision), "before": found.record, "status": "pending"}
	session.pending_request = req; session.save_journal()
	return {"ok": true, "queued": req}


static func apply_prompt(session: RefCounted, prompt: String, expected_target_id: String = "", expected_rev: String = "") -> Dictionary:
	var tid := expected_target_id if expected_target_id != "" else str(session.selected_id)
	var pre := _check_target(session, tid, expected_rev)
	if not bool(pre.get("ok", false)): return pre
	var ops := resolve_intent(session.scene(), tid, str(pre.kind), prompt)
	if ops.has("error"): return {"ok": false, "code": "UNRESOLVED_PROMPT", "error": str(ops.error), "target_id": tid}
	return apply_commands(session, ops.commands, tid, expected_rev, prompt)


static func apply_commands(session: RefCounted, commands: Array, expected_target_id: String, expected_rev: String = "", note: String = "") -> Dictionary:
	var pre := _check_target(session, expected_target_id, expected_rev)
	if not bool(pre.get("ok", false)): return pre
	if commands.is_empty(): return {"ok": false, "code": "EMPTY_COMMANDS", "error": "at least one target command is required"}
	var tid := str(pre.target_id); var tkind := str(pre.kind)
	for i in commands.size():
		if not (commands[i] is Dictionary): return {"ok": false, "code": "INVALID_COMMAND", "error": "command %d must be an object" % (i + 1)}
		var scope_err := _verify_command_scope(commands[i], tid)
		if scope_err != "": return {"ok": false, "code": "FORBIDDEN_NON_TARGET_OP", "error": "command %d refused: %s" % [i + 1, scope_err]}

	var live_scene: Dictionary = session.scene(); var before_target: Dictionary = pre.record
	var candidate := live_scene.duplicate(true)
	for i in commands.size():
		var c2: Dictionary = commands[i]
		var cmd_name := str(c2.get("do", c2.get("name", c2.get("id", ""))))
		var cmd_args: Dictionary = (c2.get("args", {}) as Dictionary).duplicate(true) if c2.get("args") is Dictionary else {}
		if cmd_name == "character.transform":
			var cerr := _run_character_op(candidate, tid, cmd_args)
			if cerr != "": return {"ok": false, "code": "COMMAND_REFUSED", "error": cerr}
		else:
			var res := Commands.run(candidate, cmd_name, cmd_args, {"origin": "editor_nl"})
			if not bool(res.get("ok", false)): return {"ok": false, "code": str(res.get("code", "COMMAND_REFUSED")), "error": str(res.get("message", "command refused"))}

	var leaked := _detect_non_target_changes(live_scene, candidate, tid, tkind)
	if not leaked.is_empty():
		return {"ok": false, "code": "UNAUTHORIZED_OTHER_OBJECT_CHANGE",
			"error": "aborted: non-selected entities would change (%s)" % ", ".join(PackedStringArray(leaked)), "violating_ids": leaked}

	var after_target := _extract_target(candidate, tid, tkind)
	if after_target.is_empty(): return {"ok": false, "code": "TARGET_LOST", "error": "aborted: selected target '%s' disappeared after edit" % tid}
	var diff := _diff_records(before_target, after_target)
	var before_text := FileAccess.get_file_as_string(session.watcher.scene_path)
	session.watcher.opened.scene = candidate
	var save_err: String = session.autosave()
	if save_err != "": session.watcher.poll(true); return {"ok": false, "code": "SAVE_FAILED", "error": save_err}
	session.push_undo("nl:%s" % tid, before_text)
	var unchanged_count := int(candidate.get("objects", []).size()) + int(candidate.get("characters", []).size()) - 1
	var receipt := {"ok": true, "target_id": tid, "target_kind": tkind, "prompt": note, "before": before_target,
		"after": after_target, "changed_fields": diff, "verified_unchanged_count": maxi(unchanged_count, 0), "revision": str(session.watcher.revision)}
	if str(session.pending_request.get("target_id", "")) == tid: session.pending_request = {}
	session.last_receipt = receipt; session.save_journal()
	return receipt


static func _check_target(session: RefCounted, expected_id: String, expected_rev: String) -> Dictionary:
	var active := str(session.selected_id)
	if active == "": return {"ok": false, "code": "NO_SELECTION", "error": "no target is selected"}
	if expected_id != "" and expected_id != active:
		return {"ok": false, "code": "SELECTION_MISMATCH", "error": "expected selected target '%s', but active selection is '%s'" % [expected_id, active]}
	if expected_rev != "" and expected_rev != str(session.watcher.revision):
		return {"ok": false, "code": "STALE_REVISION", "error": "scene revision changed (%s -> %s)" % [expected_rev, str(session.watcher.revision)]}
	var found: Dictionary = session.find_target(active)
	if found.is_empty(): return {"ok": false, "code": "STALE_TARGET", "error": "selected target '%s' is not in this scene" % active}
	return {"ok": true, "target_id": active, "kind": str(found.kind), "record": found.record}


static func _verify_command_scope(cmd: Dictionary, target_id: String) -> String:
	var name := str(cmd.get("do", cmd.get("name", cmd.get("id", ""))))
	if not (name in ALLOWED_COMMANDS): return "command '%s' is not allowed on a single-target selection edit" % name
	var a: Dictionary = cmd.get("args", {}) if cmd.get("args") is Dictionary else {}
	if name == "object.set":
		if a.has("ops"):
			for op: Variant in (a.ops as Array if a.ops is Array else []):
				if not (op is Dictionary) or str(op.get("id", "")) != target_id: return "object.set ops may only address '%s'" % target_id
				if op.get("set") is Dictionary and bool(op.set.get("remove", false)): return "object.set remove is forbidden"
			return ""
		if str(a.get("id", "")) != target_id: return "command targets '%s' instead of selected '%s'" % [str(a.get("id", "")), target_id]
		if a.get("set") is Dictionary and bool(a.set.get("remove", false)): return "removing the target is forbidden"
		return ""
	if name in ["object.update", "object.rename", "object.sculpt", "character.transform"]:
		return "" if str(a.get("id", "")) == target_id else "%s targets '%s' instead of selected '%s'" % [name, str(a.get("id", "")), target_id]
	if name == "objects.arrange":
		var ops: Variant = a.get("ops")
		if not (ops is Array) or (ops as Array).is_empty(): return "objects.arrange requires non-empty ops"
		for op2: Variant in ops:
			if not (op2 is Dictionary) or str(op2.get("op", "")) != "update" or str(op2.get("id", "")) != target_id:
				return "objects.arrange may only move selected target '%s'" % target_id
		return ""
	return "unsupported command"


static func _detect_non_target_changes(before_s: Dictionary, after_s: Dictionary, tid: String, tkind: String) -> Array:
	var bad := []
	var b_objs := Rec.by_id(before_s.get("objects", [])); var a_objs := Rec.by_id(after_s.get("objects", []))
	for k: Variant in b_objs:
		if str(k) != tid and (not a_objs.has(k) or not Rec.same(b_objs[k], a_objs[k])): bad.append(str(k))
	for k2: Variant in a_objs:
		if str(k2) != tid and not b_objs.has(k2): bad.append(str(k2))
	var b_chars := _chars_by_id(before_s.get("characters", [])); var a_chars := _chars_by_id(after_s.get("characters", []))
	for ck: String in b_chars:
		if ck != tid and (not a_chars.has(ck) or not Rec.same(b_chars[ck], a_chars[ck])): bad.append("character:" + ck)
	for ck2: String in a_chars:
		if ck2 != tid and not b_chars.has(ck2): bad.append("character:" + ck2)
	var b_stage: Dictionary = (before_s.get("stage", {}) as Dictionary).duplicate(true)
	var a_stage: Dictionary = (after_s.get("stage", {}) as Dictionary).duplicate(true)
	if tkind == "character": b_stage.erase("characters"); a_stage.erase("characters")
	if not Rec.same(b_stage, a_stage): bad.append("stage")
	return bad


static func _chars_by_id(rows: Array) -> Dictionary:
	var out := {}
	for r: Variant in rows:
		if r is Dictionary and str(r.get("id", "")) != "": out[str(r.id)] = r
	return out


static func _extract_target(s: Dictionary, tid: String, tkind: String) -> Dictionary:
	if tkind == "object":
		var o: Variant = Rec.find(s.get("objects", []), tid)
		return (o as Dictionary).duplicate(true) if o is Dictionary else {}
	var cmap := _chars_by_id(s.get("characters", []))
	return (cmap[tid] as Dictionary).duplicate(true) if cmap.has(tid) else {}


static func _diff_records(before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {}; var keys := {}
	for k: Variant in before.keys() + after.keys(): keys[str(k)] = true
	for k2: String in keys:
		if not Rec.same(before.get(k2), after.get(k2)): out[k2] = {"before": before.get(k2), "after": after.get(k2)}
	return out


static func _run_character_op(s: Dictionary, tid: String, patch: Dictionary) -> String:
	var chars: Array = s.get("characters", [])
	for i in chars.size():
		if chars[i] is Dictionary and str(chars[i].get("id", "")) == tid:
			var c: Dictionary = (chars[i] as Dictionary).duplicate(true)
			for k: String in ["x", "y", "z", "rot", "body", "scale", "hidden", "name"]:
				if patch.has(k): c[k] = patch[k]
			chars[i] = c; s["characters"] = chars; s.get_or_add("stage", {})["characters"] = chars
			return ""
	return "character '%s' not found" % tid


static func resolve_intent(s: Dictionary, tid: String, tkind: String, prompt: String) -> Dictionary:
	var cur := _extract_target(s, tid, tkind)
	if cur.is_empty(): return {"error": "target '%s' not found" % tid}
	var low := prompt.to_lower().strip_edges()
	var num_m := RegEx.create_from_string("(-?\\d+(?:\\.\\d+)?)").search(low)
	var val := float(num_m.get_string(1)) if num_m != null else NAN
	var patch := {}

	if "bigger" in low or "larger" in low or "더 크게" in low or "크게" in low or "키워" in low:
		var f := val if (not is_nan(val) and val > 0.1 and val <= 10.0) else 1.35
		if tkind == "character":
			var nb := clampf(float(cur.get("body", 1.0)) * f, 0.2, 5.0)
			return {"commands": [{"do": "character.transform", "args": {"id": tid, "body": nb, "scale": nb}}]}
		patch = {"scaleX": float(cur.get("scaleX", 1.0)) * f, "scaleY": float(cur.get("scaleY", 1.0)) * f, "scaleZ": float(cur.get("scaleZ", 1.0)) * f}
	elif "smaller" in low or "더 작게" in low or "작게" in low or "줄여" in low:
		var f2 := val if (not is_nan(val) and val > 0.05 and val < 1.0) else 0.72
		if tkind == "character":
			var nb2 := clampf(float(cur.get("body", 1.0)) * f2, 0.2, 5.0)
			return {"commands": [{"do": "character.transform", "args": {"id": tid, "body": nb2, "scale": nb2}}]}
		patch = {"scaleX": float(cur.get("scaleX", 1.0)) * f2, "scaleY": float(cur.get("scaleY", 1.0)) * f2, "scaleZ": float(cur.get("scaleZ", 1.0)) * f2}
	elif "turn" in low or "rotate" in low or "돌려" in low or "회전" in low:
		var nr := float(cur.get("rot", 0.0)) + (val if not is_nan(val) else 45.0)
		return {"commands": [{"do": "character.transform" if tkind == "character" else "object.update",
			"args": {"id": tid, "rot": nr} if tkind == "character" else {"id": tid, "patch": {"rot": nr}}}]}
	else:
		var ref_obj := _find_referenced_other(s, tid, low)
		if not ref_obj.is_empty() and tkind == "object":
			if "on " in low or "onto " in low or "위로" in low or "위에" in low:
				return {"commands": [{"do": "objects.arrange", "args": {"ops": [{"op": "update", "id": tid, "position": {"onObject": str(ref_obj.id)}}]}}]}
			var side := "left" if ("left" in low or "왼쪽" in low) else ("front" if ("front" in low or "앞" in low) else "right")
			if "behind" in low or "back" in low or "뒤" in low: side = "behind"
			var gap := val if (not is_nan(val) and val >= 0.0 and val <= 20.0) else 0.25
			var pos := {"relativeTo": str(ref_obj.id), "basis": "world", "side": side, "gapM": gap, "support": "floor"}
			return {"commands": [{"do": "objects.arrange", "args": {"ops": [{"op": "update", "id": tid, "position": pos}]}}]}
		var step := val if not is_nan(val) else 1.0
		if "left" in low or "왼쪽" in low: patch["x"] = float(cur.get("x", 0.0)) - absf(step)
		elif "right" in low or "오른쪽" in low: patch["x"] = float(cur.get("x", 0.0)) + absf(step)
		elif "up" in low or "위로" in low: patch["y"] = maxf(0.0, float(cur.get("y", 0.0)) + absf(step))
		elif "down" in low or "아래" in low or "바닥" in low: patch["y"] = 0.0 if ("floor" in low or "바닥" in low) else maxf(0.0, float(cur.get("y", 0.0)) - absf(step))
		elif "forward" in low or "앞으로" in low: patch["z"] = float(cur.get("z", 0.0)) + absf(step)
		elif "back" in low or "뒤로" in low: patch["z"] = float(cur.get("z", 0.0)) - absf(step)

	var hex_m := RegEx.create_from_string("(#[0-9a-f]{6})").search(low)
	if hex_m != null and tkind == "object": patch["color"] = hex_m.get_string(1)
	elif tkind == "object":
		for cw: String in COLOR_WORDS:
			if cw in low: patch["color"] = COLOR_WORDS[cw]; break
	if patch.is_empty(): return {"error": "could not resolve prompt locally; queue it or supply target-scoped stage commands"}
	if tkind == "character": return {"commands": [{"do": "character.transform", "args": patch.merged({"id": tid}, true)}]}
	return {"commands": [{"do": "object.update", "args": {"id": tid, "patch": patch}}]}


static func _find_referenced_other(s: Dictionary, tid: String, low: String) -> Dictionary:
	for o: Dictionary in s.get("objects", []):
		if str(o.id) == tid: continue
		var oid := str(o.id).to_lower(); var oname := str(o.get("name", "")).to_lower()
		if (oid != "" and oid in low) or (oname != "" and oname in low): return o
	return {}


static func cli_dispatch(session: RefCounted, req: Dictionary) -> Dictionary:
	var op := str(req.get("op", ""))
	if op == "queue_prompt": return queue_prompt(session, str(req.get("prompt", "")))
	if op == "ask": return apply_prompt(session, str(req.get("prompt", "")), str(req.get("target_id", "")), str(req.get("revision", "")))
	if op == "apply_selected":
		var cmds: Array = req.get("commands", []) if req.get("commands") is Array else []
		return apply_commands(session, cmds, str(req.get("target_id", "")), str(req.get("revision", "")), str(req.get("prompt", "")))
	return {"ok": false, "error": "unknown guard op '%s'" % op}
