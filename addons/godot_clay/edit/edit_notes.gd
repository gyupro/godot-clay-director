extends RefCounted
## addons/godot_clay/edit/edit_notes.gd — error spot marking and annotations linked to frame, joint, viewpoint, and target ID.
## Resolves 3D object/sculpt parts and humanoid rig joints under a 2D viewport circle and persists in `<scene>.clay_edit.json`.
## License: AGPL-3.0-or-later (godot_clay).

const Pick := preload("res://addons/godot_clay/edit/edit_pick.gd")
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")

## Shipped X-Bot T-pose bind joint positions in meters (`[name, bone_key, region, x, y, z]`).
const REST_JOINTS := [
	["Hips", "hips", "torso", 0.0, 1.043, 0.016],
	["Spine", "spine", "torso", 0.0, 1.145, 0.017],
	["Spine1", "chest", "torso", 0.0, 1.244, 0.002],
	["Neck", "neck", "head", 0.0, 1.503, -0.032],
	["Head", "head", "head", 0.0, 1.599, -0.015],
	["LeftShoulder", "leftShoulder", "left_arm", 0.046, 1.446, -0.033],
	["LeftArm", "leftShoulder", "left_arm", 0.152, 1.441, -0.055],
	["LeftForeArm", "leftElbow", "left_arm", 0.430, 1.441, -0.055],
	["LeftHand", "leftHand", "left_arm", 0.713, 1.441, -0.055],
	["RightShoulder", "rightShoulder", "right_arm", -0.046, 1.446, -0.033],
	["RightArm", "rightShoulder", "right_arm", -0.152, 1.441, -0.055],
	["RightForeArm", "rightElbow", "right_arm", -0.430, 1.441, -0.055],
	["RightHand", "rightHand", "right_arm", -0.713, 1.441, -0.055],
	["LeftUpLeg", "hips", "left_leg", 0.082, 0.975, 0.0],
	["LeftLeg", "leftKnee", "left_leg", 0.082, 0.532, 0.003],
	["LeftFoot", "leftFoot", "left_leg", 0.082, 0.087, -0.027],
	["RightUpLeg", "hips", "right_leg", -0.082, 0.975, 0.0],
	["RightLeg", "rightKnee", "right_leg", -0.082, 0.532, 0.003],
	["RightFoot", "rightFoot", "right_leg", -0.082, 0.087, -0.027],
]
const SIDES := ["back", "back-right", "right", "front-right", "front", "front-left", "left", "back-left"]


static func add_mark(session: RefCounted, center_uv: Vector2, radius_uv: float, note: String, cam: Dictionary, explicit_id: String = "") -> Dictionary:
	if session.watcher.opened.is_empty():
		return {"ok": false, "code": "NO_SCENE", "error": "no scene is open"}
	var rad := clampf(radius_uv, 0.015, 0.45)
	var eff_cam := cam if not cam.is_empty() else _default_cam(session)
	if explicit_id != "" and session.find_target(explicit_id).is_empty():
		return {"ok": false, "code": "STALE_TARGET", "error": "target '%s' is not in this scene" % explicit_id}

	var hit := _resolve_spot(session, center_uv, rad, eff_cam, explicit_id)
	var fps := maxf(float(session.watcher.opened.take.get("fps", 24.0)), 1.0)
	var entry := {
		"id": _next_id(session.annotations),
		"status": "open",
		"note": note.strip_edges() if note.strip_edges() != "" else "(marked spot)",
		"frame": int(session.frame),
		"time_sec": snappedf(float(session.frame) / fps, 0.001),
		"scene_revision": str(session.watcher.revision),
		"target_id": str(hit.target_id),
		"target_kind": str(hit.target_kind),
		"part": str(hit.part),
		"joint": hit.joint,
		"view": _describe_view(eff_cam, hit.anchor_world, float(hit.facing_yaw)),
		"mark": {
			"screen_uv": [snappedf(center_uv.x, 0.0001), snappedf(center_uv.y, 0.0001)],
			"radius_uv": snappedf(rad, 0.0001),
			"world_hit": _vec_arr(hit.anchor_world),
		},
	}
	session.annotations.append(entry)
	session.save_journal()
	return {"ok": true, "annotation": entry, "annotations_count": session.annotations.size()}


static func list_notes(session: RefCounted, filter: Dictionary = {}) -> Dictionary:
	var want_target := str(filter.get("target_id", ""))
	var want_status := str(filter.get("status", ""))
	var want_joint := str(filter.get("joint", ""))
	var has_frame := filter.has("frame") and filter.get("frame") != null
	var want_frame := int(filter.get("frame", -1)) if has_frame else -1
	var out: Array = []
	for raw: Variant in session.annotations:
		if not (raw is Dictionary): continue
		var a: Dictionary = raw
		if want_target != "" and str(a.get("target_id", "")) != want_target: continue
		if want_status != "" and str(a.get("status", "")) != want_status: continue
		if has_frame and int(a.get("frame", -999)) != want_frame: continue
		if want_joint != "":
			var j: Variant = a.get("joint")
			if not (j is Dictionary) or str(j.get("name", "")) != want_joint: continue
		out.append(a)
	return {"ok": true, "count": out.size(), "total": session.annotations.size(), "annotations": out}


static func resolve_note(session: RefCounted, note_id: String, resolution: String = "") -> Dictionary:
	for i in session.annotations.size():
		if session.annotations[i] is Dictionary and str(session.annotations[i].get("id", "")) == note_id:
			var upd: Dictionary = (session.annotations[i] as Dictionary).duplicate(true)
			upd["status"] = "resolved"
			if resolution.strip_edges() != "": upd["resolution"] = resolution.strip_edges()
			session.annotations[i] = upd
			session.save_journal()
			return {"ok": true, "annotation": upd}
	return {"ok": false, "code": "NO_SUCH_NOTE", "error": "annotation '%s' not found" % note_id}


static func remove_note(session: RefCounted, note_id: String) -> Dictionary:
	for i in session.annotations.size():
		if session.annotations[i] is Dictionary and str(session.annotations[i].get("id", "")) == note_id:
			var gone: Dictionary = session.annotations[i]
			session.annotations.remove_at(i)
			session.save_journal()
			return {"ok": true, "removed": gone.get("id", note_id), "annotations_count": session.annotations.size()}
	return {"ok": false, "code": "NO_SUCH_NOTE", "error": "annotation '%s' not found" % note_id}


static func character_joints(c_rec: Dictionary, frame: int, cam: Dictionary) -> Array:
	var s := maxf(float(c_rec.get("body", c_rec.get("scale", 1.0))), 0.1)
	var pos := Vector3(float(c_rec.get("x", 0.0)), float(c_rec.get("y", 0.0)), float(c_rec.get("z", 0.0)))
	var yaw := deg_to_rad(float(c_rec.get("rot", c_rec.get("yaw", 0.0))))
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var posed := _posed_joints(c_rec, frame, xf, s)
	var out: Array = []
	for row: Array in REST_JOINTS:
		var jname := str(row[0])
		var wpt: Vector3 = posed.get(jname, xf * (Vector3(float(row[3]), float(row[4]), float(row[5])) * s))
		var pr := Pick.project_point(wpt, cam)
		out.append({"name": jname, "bone_key": str(row[1]), "region": str(row[2]), "world": wpt, "proj": pr})
	return out


static func _posed_joints(c_rec: Dictionary, frame: int, xf: Transform3D, s: float) -> Dictionary:
	var tk: Variant = c_rec.get("take")
	if not (tk is Dictionary) or not tk.has("rig") or int(tk.get("frameCount", 0)) <= 0:
		return {}
	var rigs: GDScript = load("res://addons/godot_clay/motion3/rigs/index.gd")
	var takes: GDScript = load("res://addons/godot_clay/motion3/take.gd")
	if not takes.is_take(tk): return {}
	var sk: Variant = rigs.skeleton_for(str(tk.rig))
	if sk == null: return {}
	var pose: Variant = takes.pose(tk, sk, clampi(frame, 0, int(tk.frameCount) - 1))
	var out := {}
	for row: Array in REST_JOINTS:
		var jname := str(row[0])
		if sk.index.has(jname):
			out[jname] = xf * (pose.P[int(sk.index[jname])] * s)
	return out


static func _resolve_spot(session: RefCounted, center_uv: Vector2, rad: float, cam: Dictionary, explicit_id: String) -> Dictionary:
	var s: Dictionary = session.scene()
	var take: Dictionary = session.watcher.opened.get("take", {})
	var f := int(session.frame)
	var tid := explicit_id
	var tkind := ""
	var anchor := Vector3.ZERO
	var yaw := 0.0

	var best_joint := {}
	var best_jdist := INF
	var best_char := {}
	for c_raw: Variant in s.get("characters", []):
		if not (c_raw is Dictionary) or bool(c_raw.get("hidden", false)): continue
		var cid := str(c_raw.get("id", ""))
		if tid != "" and cid != tid: continue
		for j: Dictionary in character_joints(c_raw, f, cam):
			if not bool(j.proj.in_front): continue
			var d := (j.proj.uv as Vector2).distance_to(center_uv)
			if d < best_jdist:
				best_jdist = d; best_joint = j; best_char = c_raw

	if tid == "":
		var j_reach := maxf(rad * 1.4, 0.075)
		if not best_joint.is_empty() and best_jdist <= j_reach:
			tid = str(best_char.get("id", "")); tkind = "character"
		else:
			var picked := Pick.pick(s, take, float(f), center_uv, cam)
			if not picked.is_empty():
				tid = str(picked.id); tkind = str(picked.kind)
			elif session.selected_id != "" and not session.find_target(session.selected_id).is_empty():
				var found_sel: Dictionary = session.find_target(session.selected_id)
				tid = session.selected_id; tkind = str(found_sel.kind)
	else:
		tkind = str(session.find_target(tid).get("kind", ""))

	if tkind == "character":
		var crec: Dictionary = session.find_target(tid).get("record", best_char)
		yaw = float(crec.get("rot", crec.get("yaw", 0.0)))
		if best_joint.is_empty():
			for j2: Dictionary in character_joints(crec, f, cam):
				var d2 := (j2.proj.uv as Vector2).distance_to(center_uv)
				if d2 < best_jdist: best_jdist = d2; best_joint = j2
		var wj: Vector3 = best_joint.get("world", Vector3(float(crec.get("x", 0.0)), float(crec.get("y", 0.0)) + 1.0, float(crec.get("z", 0.0))))
		var j_uv: Vector2 = best_joint.proj.uv if best_joint.has("proj") else center_uv
		var joint_info := {
			"name": str(best_joint.get("name", "Hips")),
			"bone_key": str(best_joint.get("bone_key", "hips")),
			"world": _vec_arr(wj),
			"screen_uv": [snappedf(j_uv.x, 0.0001), snappedf(j_uv.y, 0.0001)],
			"dist_uv": snappedf(best_jdist if is_finite(best_jdist) else 0.0, 0.0001),
		}
		return {"target_id": tid, "target_kind": "character", "part": str(best_joint.get("region", "body")),
			"joint": joint_info, "anchor_world": wj, "facing_yaw": yaw}

	if tkind == "object":
		var o: Variant = Rec.find(s.get("objects", []), tid)
		if o is Dictionary:
			yaw = float(o.get("rot", 0.0))
			var sp := _nearest_object_part(s, take, o, f, center_uv, cam)
			var att_joint: Variant = null
			if o.get("attach") is Dictionary:
				att_joint = {"name": str(o.attach.get("bone", "hips")), "character_id": str(o.attach.get("characterId", ""))}
			return {"target_id": tid, "target_kind": "object", "part": str(sp.part), "joint": att_joint, "anchor_world": sp.world, "facing_yaw": yaw}

	var ray := Pick.ray_from_uv(center_uv, cam)
	var floor_hit: Variant = Pick.plane_hit(ray.origin, ray.dir, Vector3.ZERO, Vector3.UP)
	anchor = floor_hit if floor_hit is Vector3 else (ray.origin as Vector3) + (ray.dir as Vector3) * 4.0
	return {"target_id": "stage", "target_kind": "stage", "part": "background", "joint": null, "anchor_world": anchor, "facing_yaw": 0.0}


static func _nearest_object_part(s: Dictionary, take: Dictionary, o: Dictionary, frame: int, center_uv: Vector2, cam: Dictionary) -> Dictionary:
	var tmap := Travel.by_id(s.get("objects", []))
	var m := Travel.matrix_at(tmap, o.id, float(frame), take)
	var xf := M4.to_transform(m if not m.is_empty() else Travel.authored(o))
	var best_part := str(o.get("renderer", "object"))
	var best_world := xf.origin + Vector3(0.0, float(o.get("height", 0.4)) * 0.5, 0.0)
	if str(o.get("renderer", "")) == "sculpt" and o.get("recipe") is Dictionary and o.recipe.get("parts") is Array:
		var best_d := INF
		var recipe_mod: GDScript = load("res://addons/godot_clay/stage/recipe.gd")
		for p: Dictionary in recipe_mod.expand(o.recipe):
			if p.has("op"): continue
			var wp := xf * M4.to_transform(p.matrix).origin
			var pr := Pick.project_point(wp, cam)
			var d := (pr.uv as Vector2).distance_to(center_uv) if bool(pr.in_front) else INF
			if d < best_d:
				best_d = d; best_part = str(p.get("id", p.get("shape", "sculpt_part"))); best_world = wp
	return {"part": best_part, "world": best_world}


static func _describe_view(cam: Dictionary, target_pt: Vector3, facing_yaw_deg: float) -> Dictionary:
	var p_arr: Array = cam.get("pos", [0.0, 1.6, 5.0])
	var l_arr: Array = cam.get("look_at", [0.0, 0.8, 0.0])
	var cpos := Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
	var delta := cpos - target_pt
	var dist := maxf(delta.length(), 1e-4)
	var pitch_deg := rad_to_deg(asin(clampf(delta.y / dist, -1.0, 1.0)))
	var yaw_deg := rad_to_deg(atan2(delta.x, delta.z))
	var fy := deg_to_rad(facing_yaw_deg)
	var fwd := Vector3(sin(fy), 0.0, cos(fy))
	var left_v := Vector3(cos(fy), 0.0, -sin(fy))
	var flat := Vector3(delta.x, 0.0, delta.z)
	var side := "top" if flat.length() < 0.05 and delta.y >= 0.0 else "front"
	if flat.length() >= 0.05:
		var rel := rad_to_deg(atan2(flat.dot(left_v), flat.dot(fwd)))
		var idx := clampi(int(floor((rel + 180.0 + 22.5) / 45.0)) % 8, 0, 7)
		side = SIDES[idx]
	return {
		"pos": _vec_arr(cpos),
		"look_at": [snappedf(float(l_arr[0]), 0.001), snappedf(float(l_arr[1]), 0.001), snappedf(float(l_arr[2]), 0.001)],
		"fov": snappedf(float(cam.get("fov", 35.0)), 0.01),
		"distance": snappedf(dist, 0.001),
		"yaw_deg": snappedf(yaw_deg, 0.1),
		"pitch_deg": snappedf(pitch_deg, 0.1),
		"side": side,
	}


static func _default_cam(session: RefCounted) -> Dictionary:
	var v := SceneFile.view(session.watcher.opened, float(session.frame))
	return {"pos": v.pos, "look_at": v.look_at, "fov": v.fov, "aspect": 16.0 / 9.0}


static func _next_id(existing: Array) -> String:
	var hi := 0
	for a: Variant in existing:
		if a is Dictionary and str(a.get("id", "")).begins_with("note-"):
			hi = maxi(hi, int(str(a.id).substr(5)))
	return "note-%d" % (hi + 1)


static func _vec_arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


static func cli_dispatch(session: RefCounted, req: Dictionary) -> Dictionary:
	var op := str(req.get("op", "notes"))
	if op == "annotate":
		var uv_a: Array = req.get("uv", [0.5, 0.5]) if req.get("uv") is Array else [0.5, 0.5]
		var cam_d: Dictionary = req.get("cam", {}) if req.get("cam") is Dictionary else {}
		return add_mark(session, Vector2(float(uv_a[0]), float(uv_a[1])), float(req.get("radius_uv", 0.06)),
			str(req.get("note", "")), cam_d, str(req.get("target_id", "")))
	if op == "notes": return list_notes(session, req.get("filter", {}) if req.get("filter") is Dictionary else req)
	if op == "resolve_note": return resolve_note(session, str(req.get("id", "")), str(req.get("resolution", "")))
	if op == "remove_note": return remove_note(session, str(req.get("id", "")))
	return {"ok": false, "error": "unknown annotation op '%s'" % op}
