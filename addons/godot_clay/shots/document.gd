extends RefCounted
## The list of shots as a file keeps it, repaired when it is read; files of every older CozyClay (versions 1 to 7) come out as today's.
## Ported from CozyClay 3.3.10: src/shot-authoring.js, shotWithLens of src/shot-lens.js.   License: AGPL-3.0-or-later (godot_clay).
## {version, frameCount, waypoints: [{id, frame, x, z, heading}], shots (cuts.gd)}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Ids := preload("res://addons/godot_clay/shots/ids.gd")
const Block := preload("res://addons/godot_clay/shots/block.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Optics := preload("res://addons/godot_clay/shots/optics.gd")
const Review := preload("res://addons/godot_clay/shots/review.gd")
const Timeline := preload("res://addons/godot_clay/shots/timeline.gd")
const VERSION := 8
const FRAMES := 144          # of a film that does not say how long it is
const EASES := ["easeInOut", "linear", "easeIn", "easeOut"]
const MODELS := ["seedance-2.5", "kling-2", "veo-3", "minimax-h3-selfhosted"]
const BOUNDS := {"distance": [0.5, 15.0], "height": [0.2, INF], "response": [0.1, 3.0], "lead": [0.0, 1.0], "pitchOffsetDeg": [-170.0, 170.0], "orbitOffsetDeg": [-180.0, 180.0]}

# ------------------------------------------------------------ the old clock ---
static func _old(d: Dictionary, keys: Array) -> Dictionary:
	var out := d.duplicate()
	for k: String in keys: var v: Variant = d.get(k, Ids.NOTHING); out[k] = Timeline.from_old(v) if JS.is_num(v) else v
	return out
static func _fields(v: Array) -> Dictionary:
	var out := {}
	for i in v.size(): out[str(i)] = v[i]
	return out
static func _old_keys(v: Variant) -> Variant: return v.map(func(k: Variant) -> Variant: return _old(k if k is Dictionary else _fields(k), ["frame"]) if k is Dictionary or k is Array else k) if v is Array else v
static func _old_rail(v: Variant) -> Variant: return _old(v, ["startFrame", "endFrame"]) if v is Dictionary else v
## A document that counted 20 pictures a second, every frame of it times 24/20.
static func _retimed(d: Dictionary) -> Dictionary:
	var out := _old(d, ["frameCount"])
	for k: String in ["cameraKeys", "waypoints"]: if d.get(k) is Array: out[k] = _old_keys(d[k])
	if d.has("railFollow"): out["railFollow"] = _old_rail(d.railFollow)
	if d.get("shots") is Array: out["shots"] = d.shots.map(func(s: Variant) -> Variant:
		if not s is Dictionary: return s
		var n := _old(s, ["startFrame", "endFrame"])
		if s.get("cameraKeys") is Array: n["cameraKeys"] = _old_keys(s.cameraKeys)
		if s.get("camera") is Dictionary: n["camera"] = s.camera.merged({"railFollow": _old_rail(s.camera.get("railFollow", Ids.NOTHING))}, true)
		return n)
	return out

# ------------------------------------------------------------------ repair ---
static func _count(v: Variant) -> Variant: return clampi(JS.round_i(v), Timeline.FRAMES[0], Timeline.FRAMES[1]) if JS.is_num(v) else null
static func _keys(list: Variant, lo: int, hi: int, ids: Dictionary) -> Array:
	var by := {}
	for key: Dictionary in Ids.normalize(list, "camera-key", ids):
		var g: Variant = key.get("framing"); var p: Variant = JS.field(g, "pos")
		if not JS.is_num(key.get("frame")) or not p is Dictionary or not ["x", "y", "z"].all(func(k: String) -> bool: return JS.is_num(p.get(k))) or not ["yaw", "pitch", "fovDeg"].all(func(k: String) -> bool: return JS.is_num(g.get(k))): continue
		var f := maxi(maxi(lo, 0), mini(hi, JS.round_i(key.frame))); var out := {"id": key.id, "frame": f}
		if key.get("ease") is String and key.ease in EASES: out["ease"] = key.ease
		out["framing"] = {"pos": {"x": p.x, "y": p.y, "z": p.z}, "yaw": g.yaw, "pitch": g.pitch, "fovDeg": g.fovDeg}; var roll := Block.roll(g.get("rollDeg"))
		if roll: out.framing["rollDeg"] = roll
		by[f] = out
	return JS.sorted_by(by.values(), func(k: Dictionary) -> float: return k.frame)
static func _shots(list: Variant, count: int, camera: Variant, ids: Dictionary) -> Array:
	var from := []; var by := {}
	for e: Variant in JS.list(list): if e is Dictionary and JS.is_num(e.get("startFrame")): from.append([clampi(JS.round_i(e.startFrame), 0, count - 1), e])
	for row: Array in JS.sorted_by(from, func(r: Array) -> float: return r[0]): by[row[0]] = row[1]          # of two that begin on one frame the later stored
	var rows := Ids.normalize(by.keys().map(func(f: int) -> Dictionary: return by[f].merged({"startFrame": f}, true)), "shot", ids); var out := []
	for i in rows.size():
		var e: Dictionary = rows[i]; var a: int = e.startFrame; var next: int = rows[i + 1].startFrame if i + 1 < rows.size() else count; var b := maxi(a, mini(mini(count - 1, next - 1), JS.round_i(e.endFrame) if JS.is_num(e.get("endFrame")) else next - 1))
		var s := {"id": e.id, "name": Rec.trim(e.name) if e.get("name") is String and Rec.trim(e.name) != "" else "Shot %d" % (i + 1), "startFrame": a, "endFrame": b, "cameraKeys": _keys(e.get("cameraKeys"), a, b, ids), "camera": repair_camera(camera if camera != null else e.get("camera"))}
		var who := {}; var optics: Variant = Optics.repair(e.get("optics")); var review: Variant = Review.repair(e.get("review"), a, b)
		for id: Variant in JS.list(e.get("subjectIds")): if Ids.usable(id): who[id] = true
		if who.size(): s["subjectIds"] = who.keys()
		if e.get("targetModel") is String and e.targetModel in MODELS: s["targetModel"] = e.targetModel
		if optics != null: s["optics"] = optics
		if review != null: s["review"] = review
		out.append(s)
	return out
static func _waypoints(list: Variant, ids: Dictionary) -> Array:
	var by := {}
	for w: Dictionary in Ids.normalize(list, "waypoint", ids):
		if not JS.is_num(w.get("frame")) or w.frame < 0 or not JS.is_num(w.get("x")) or not JS.is_num(w.get("z")): continue
		var f := JS.round_i(w.frame); by[f] = {"id": w.id, "frame": f, "x": w.x, "z": w.z, "heading": w.heading if JS.is_num(w.get("heading")) else null}
	return JS.sorted_by(by.values(), func(w: Dictionary) -> float: return w.frame)
static func repair_camera(v: Variant) -> Dictionary:
	var d: Dictionary = v if v is Dictionary else {}; var f: Dictionary = d.followCam if d.get("followCam") is Dictionary else {}; var mode: String = d.mode if d.get("mode") is String and d.mode in Block.MODES else "keys"
	var follow := Block.FOLLOW.duplicate(); follow["railStartMode"] = "nearest" if f.get("railStartMode") is String and f.railStartMode == "nearest" else "head"
	for k: String in BOUNDS: if JS.is_num(f.get(k)): follow[k] = clampf(f[k], BOUNDS[k][0], BOUNDS[k][1])
	var rail: Variant = null; var points: Array = JS.list(d.get("cameraRail")).filter(func(p: Variant) -> bool: return p is Dictionary and JS.is_num(p.get("x")) and JS.is_num(p.get("z"))).slice(0, 512).map(func(p: Dictionary) -> Dictionary: return {"x": p.x, "z": p.z})
	if points.size() >= 2: rail = points
	if mode == "rail" and rail == null: mode = "follow"
	var r: Variant = d.get("railFollow"); var when: Variant = null
	if r is Dictionary and r.get("mode") is String:
		if r.mode == "off": when = {"mode": "off"}
		elif r.mode == "range" and JS.is_num(r.get("startFrame")) and JS.is_num(r.get("endFrame")):
			var a := maxi(0, JS.round_i(r.startFrame)); var b := maxi(0, JS.round_i(r.endFrame))
			if a <= b: when = {"mode": "range", "startFrame": a, "endFrame": b}
	var out := {"mode": mode, "followCam": follow, "cameraRail": rail, "railFollow": when, "craneHeight": Block.crane(d.get("craneHeight")) if rail != null else null, "dollyTiming": Block.timing(d.get("dollyTiming")) if rail != null else null}
	out.merge(Block.rail_fields(d, rail)); return out
## Versions 1 and 2 kept one camera for all shots.
static func _old_camera(d: Dictionary) -> Dictionary:
	var rail: Variant = repair_camera({"cameraRail": d.get("cameraRail")}).cameraRail; var on: Variant = JS.field(d.get("followCam"), "enabled")
	return repair_camera({"mode": ("rail" if rail != null else "follow") if on is bool and on else "keys", "followCam": d.get("followCam"), "cameraRail": rail, "railFollow": d.get("railFollow")})

# ----------------------------------------------------------- in and out ---
static func create(d := {}) -> Dictionary:
	var count: Variant = _count(d.get("frameCount")); var ids := {}
	return {"version": VERSION, "frameCount": count, "waypoints": _waypoints(d.get("waypoints"), ids), "shots": _shots(d.get("shots"), count if count != null else FRAMES, null, ids)}
## {status: "valid" | "migrated" | "corrupt" | "future", state: {frameCount, waypoints, shots} | null}
static func of(raw: Variant) -> Dictionary:
	if not raw is Dictionary: return {"status": "corrupt", "state": null}
	var version: Variant = raw.get("version", 1)
	if not JS.is_int(version) or version < 1: return {"status": "corrupt", "state": null}
	if version > VERSION: return {"status": "future", "state": null}
	var d := _retimed(raw) if version < 4 else (raw as Dictionary); var count: Variant = _count(d.get("frameCount")); var n: int = count if count != null else FRAMES; var ids := {}
	if version == 1:
		var keys := _keys(d.get("cameraKeys"), 0, n - 1, ids); var one := Cuts.create("Shot 1", 0, n - 1, keys, repair_camera(_old_camera(d)))
		return {"status": "migrated", "state": {"frameCount": count, "waypoints": _waypoints(d.get("waypoints"), ids), "shots": [one]}}
	if not d.get("shots") is Array: return {"status": "corrupt", "state": null}
	var ways := _waypoints(d.get("waypoints"), ids)
	return {"status": "migrated" if version < VERSION else "valid", "state": {"frameCount": count, "waypoints": ways, "shots": _shots(d.shots, n, _old_camera(d) if version == 2 else null, ids)}}
## The same from the text of a file ("" is "absent").
static func read(text: Variant) -> Dictionary:
	if text == null or not text is String or text == "": return {"status": "absent", "state": null}
	return of(JS.parse(text)) if Rec.is_json(text) else {"status": "corrupt", "state": null}
static func dump(state: Dictionary) -> String: return Rec.json(create(state))

## The shot with another lens: on the frame's own key when it has one, else on all of them, and on its rails.
static func with_lens(shot: Variant, frame: float, fov_deg: float, mm: float) -> Variant:
	if not shot is Dictionary: return shot
	var list: Array = JS.list(shot.get("cameraKeys")); var on := list.any(func(k: Dictionary) -> bool: return k.frame == frame)
	return shot.merged({"cameraKeys": list.map(func(k: Dictionary) -> Dictionary: return k if on and k.frame != frame else k.merged({"framing": k.framing.merged({"fovDeg": fov_deg}, true)}, true)),
		"camera": Block.update(shot.camera, {"focalMm": mm}) if JS.has_field(shot.get("camera"), "cameraRail") else shot.get("camera")}, true)
