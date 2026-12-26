extends RefCounted
## One key of an object a take moves, written into (or taken out of) a copy of the take's spec. The caller compiles the copy.
##   carry  objects.<id>.keys [{f, pos, rot}] or [{f, pos, aim, roll?}]: where the middle of its underside (a group: its root) is in the world, only while
##          a hand has it (grab..release), sorted by f; with the last one gone `keys` goes too
##   hinge  spec.keys [{f, set: {<channel>: degrees}}]: `angle`, or how far `rot` (the drawn world rotation) turns about the hinge from the scene's pose
## An object a skill moves (exitCar's door) is keyed the same way. Frames are the spec's.
## Ported from CozyClay 3.3.10 src/motion3/key-edit.js (AGPL-3.0-or-later). What it throws is {"error": text} here.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")

static func _bad(text: String) -> Dictionary: return {"error": "MOTION_SPEC_INVALID: " + text}
static func _frames(list: Array) -> String: return ", ".join(PackedStringArray(list.map(func(k: Dictionary) -> String: return "f" + JS.num(k.f)))) if list.size() else "none"
static func _rounded(v: Array, d: int) -> Array: return v.map(func(x: Variant) -> float: return JS.round_to(x, d))

## Degrees the world rotation rot turns about axis from the rest rotation, -180..180.
static func hinge_angle(rot: Array, rest: PackedFloat64Array, axis: Array) -> float:
	var q := V.quat_of(V.mul(V.mat(rot), V.flip(rest))); var a := V.norm(axis); var sg := -1.0 if q[3] < 0 else 1.0
	var deg := 2.0 * V.at2(sg * (q[0] * a[0] + q[1] * a[1] + q[2] * a[2]), sg * q[3]) * 180.0 / PI
	return JS.round_to(deg - 360.0 if deg > 180 else deg, 2)

static func _carry(spec: Dictionary, id: String, o: Dictionary, args: Dictionary) -> Dictionary:
	var frame := int(args.frame); var lo: Variant = o.grab if o.get("grab") != null else 0; var hi: Variant = o.release if o.get("release") != null else spec.frames - 1; var had := JS.list(o.get("keys")); var keys := had.filter(func(k: Dictionary) -> bool: return k.f != frame)
	if frame < lo or frame > hi: return _bad("\"%s\" is in hand only f%s..f%s (grab..release); at f%d the take does not hold it, so drag it as a scene object, or change objects.%s.grab/release first" % [id, JS.num(lo), JS.num(hi), frame, id])
	var remove := JS.has_field(args, "remove")
	if remove:
		if keys.size() == had.size(): return _bad("\"%s\" has no key at f%d; its keys: %s" % [id, frame, _frames(had)])
	else:
		var pos: Variant = args.get("pos"); var rot: Variant = args.get("rot"); var aim: Variant = args.get("aim"); var roll: Variant = args.get("roll")
		if not pos is Array or (rot is Array) == (aim is Array): return _bad("keying \"%s\" (carried) needs pos [x, y, z] and rot [x, y, z, w] or aim [x, y, z] (+ roll), one of the two: the world pose of its base (a group: its root)" % id)
		# (JavaScript writes NaN here and refuses at the compile; a wrong length or a word is refused at once)
		if not JS.is_vec3(pos) or (rot is Array and not (rot.size() == 4 and rot.all(JS.is_num))) or (aim is Array and not JS.is_vec3(aim)): return _bad("keying \"%s\" (carried): pos and aim are three numbers, rot is four" % id)
		var k := {"f": frame, "pos": _rounded(pos, 4)}
		if rot is Array: k["rot"] = _rounded(rot, 5)
		else:
			k["aim"] = _rounded(aim, 5)
			if JS.is_num(roll) and roll != 0: k["roll"] = JS.round_to(roll, 2)
		keys.append(k)
	var rest := o.duplicate(true); rest.erase("keys"); keys = JS.sorted_by(keys, func(k: Dictionary) -> float: return k.f)
	if keys.size(): rest["keys"] = keys
	spec.objects[id] = rest
	var out := {"kind": "carry", "f": frame}
	if remove: out["removed"] = true
	out["keys"] = keys.map(func(k: Dictionary) -> int: return int(k.f)); return out

static func _hinge(spec: Dictionary, scene: Dictionary, id: String, o: Dictionary, args: Dictionary) -> Dictionary:
	var ch: String = str(o.get("channel")); var frame := int(args.frame); var keys := JS.list(spec.get("keys")); var here := -1; var own := -1
	for i in keys.size():
		if not keys[i] is Dictionary or keys[i].f != frame or JS.has_field(keys[i], "src"): continue
		if own < 0: own = i
		if here < 0 and JS.dict(keys[i].get("set")).has(ch): here = i
	if JS.has_field(args, "remove"):
		if here < 0: return _bad("\"%s\" (hinge, channel \"%s\") has no key at f%d; %s is keyed at %s" % [id, ch, frame, ch, _frames(keys.filter(func(k: Variant) -> bool: return JS.dict(JS.field(k, "set")).has(ch)))])
		var k: Dictionary = keys[here].duplicate(true); k["set"].erase(ch); if JS.has_field(k, "step"): k["step"] = k.step.filter(func(c: Variant) -> bool: return not (c is String and c == ch))
		if k["set"].is_empty(): keys.remove_at(here)
		else: keys[here] = k
		spec["keys"] = keys; return {"kind": "hinge", "channel": ch, "f": frame, "removed": true}
	var rest: Variant = JS.dict(scene.get("objects")).get(id, JS.dict(scene.get("groups")).get(id)); var angle: Variant = args.get("angle"); var rot: Variant = args.get("rot"); var value: float
	if JS.is_num(angle): value = JS.round_to(angle, 2)
	elif rot is Array and rot.size() == 4 and rot.all(JS.is_num) and rest != null: value = hinge_angle(rot, Scene.rot64(rest), o.axis if o.get("axis") != null else [0.0, 1.0, 0.0])
	else: return _bad("keying \"%s\" (a hinge on channel \"%s\") needs angle (degrees) or rot [x, y, z, w] (its drawn world rotation; the turn about the hinge axis is kept)" % [id, ch])
	if own < 0: keys.append({"f": frame, "set": {ch: value}})
	else: keys[own] = keys[own].duplicate(true); keys[own]["set"] = JS.dict(keys[own].get("set")).merged({ch: value}, true)
	spec["keys"] = keys; return {"kind": "hinge", "channel": ch, "f": frame, "angle": value}

## {spec, keyed: {objectId, kind, f, ...}} or {error}. stored: a compiled spec (its `frames` a number); args: {objectId, frame, pos?, rot?, aim?, roll?, angle?,
## remove?}; skill_objects: the spec.objects entries its skills add (skills/index.gd expand_use).
static func key_object(stored: Dictionary, scene: Dictionary, args: Dictionary, skill_objects := {}) -> Dictionary:
	var spec := stored.duplicate(true); var id := str(args.get("objectId")); var frame: Variant = args.get("frame"); var own := JS.dict(spec.get("objects")); var all := skill_objects.merged(own, true)
	var o: Variant = own.get(id) if Carried.moves_record(own.get(id)) else skill_objects[id].duplicate(true) if Carried.moves_record(skill_objects.get(id)) else null
	if o == null:
		for k: String in [id] + JS.list(JS.dict(JS.dict(scene.get("objects")).get(id)).get("ancestors")): if Carried.moves_record(all.get(k)): return _bad("\"%s\" moves with \"%s\" (spec.objects.%s); key \"%s\" with its root pose" % [id, k, k, k])
		return _bad("\"%s\" is not in this take's spec.objects (%s): the take neither carries nor hinges it, so drag it as a scene object" % [id, ", ".join(PackedStringArray(all.keys())) if all.size() else "none"])
	if not (JS.is_int(frame) and JS.is_num(spec.get("frames")) and frame >= 0 and frame < spec.frames): return _bad("frame %s is outside the take (0..%s)" % [JS.said(args, "frame"), JS.num(spec.frames - 1) if JS.is_num(spec.get("frames")) else "NaN"])
	if Carried.is_follow(o): return _bad("\"%s\" follows %s (spec.objects.%s); it has no keys: change its follow, offset or aim" % [id, JS.text(o.follow), id])
	if Carried.is_carried(o): own[id] = o; spec["objects"] = own
	var keyed := _carry(spec, id, o, args) if Carried.is_carried(o) else _hinge(spec, scene, id, o, args)
	return keyed if keyed.has("error") else {"spec": spec, "keyed": {"objectId": id}.merged(keyed)}
