extends RefCounted
## Holds one hand or foot on a place (in the world, or on a thing that moves) for a range of frames, over the motion that is there: a key on every frame,
## tagged with the pin's id, easing out over `blend` frames beyond the range. With reach "body" the hips lean along when the arm is too short, at most
## 1 cm more a frame and 10 cm up or down, and the feet stay planted. A pin is data, its keys can be made again.
## Ported from CozyClay 3.3.10 src/motion/range-pin.js (AGPL-3.0-or-later).
##
##   pin  {id, track (leftHand rightHand leftFoot rightFoot), startFrame, endFrame, blend (frames, 1..240), reach? ("body" or "limb"),
##         target: {space: "world", position: [x, y, z]} or {space: "object", objectId, local: [x, y, z]}}

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Ik := preload("res://addons/godot_clay/motion3/posing/ik.gd")
const Keys := preload("res://addons/godot_clay/motion3/posing/ik_keys.gd")
const TRACKS := ["leftHand", "rightHand", "leftFoot", "rightFoot"]
const LEGS := ["leftFoot", "rightFoot"]
const MARGIN := 0.005
const STEP := 0.01               # m a frame the hips may go beyond the take
const BAND := 0.1                # m up or down
const PASSES := 256

## The tracks a pin writes.
static func tracks_of(pin: Dictionary) -> Array:
	if pin.get("reach") != "body": return [pin.track]
	return [pin.track, "hips"] + LEGS.filter(func(l: String) -> bool: return l != pin.track)

static func _whole(v: Variant) -> bool: return (v is int or v is float) and is_finite(v) and v == floorf(v)
static func _place(v: Variant) -> bool: return v is Array and v.size() == 3 and v.all(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(x))

## A checked copy of a pin: {pin} or {code, error}. frames: how many the take has (0: not asked).
static func normalize(p: Variant, frames := 0) -> Dictionary:
	var no := func(code: String, why: String) -> Dictionary: return {"code": code, "error": why}
	if not p is Dictionary: return no.call("BAD_PIN", "A pin must be an object.")
	var a: Variant = p.get("startFrame"); var b: Variant = p.get("endFrame"); var t: Variant = p.get("target"); var to := {}
	if p.has("reach") and p.reach != "limb" and p.reach != "body": return no.call("BAD_PIN", 'reach must be "limb" or "body".')
	if not p.get("id") is String or p.id == "" or p.id.length() > 64: return no.call("BAD_PIN", "Pin id must be a string of 1-64 characters.")
	if not p.get("track") in TRACKS: return no.call("UNKNOWN_TRACK", 'Unknown pin track "%s" (expected %s).' % [p.get("track"), ", ".join(PackedStringArray(TRACKS))])
	if not _whole(a) or not _whole(b): return no.call("BAD_RANGE", "startFrame and endFrame must be integers.")
	if a > b: return no.call("BAD_RANGE", "startFrame %d is after endFrame %d." % [a, b])
	if a < 0: return no.call("OUT_OF_RANGE", "startFrame %d is before frame 0." % a)
	if frames > 0 and b > frames - 1: return no.call("OUT_OF_RANGE", "endFrame %d is past the last frame %d." % [b, frames - 1])
	if not _whole(p.get("blend")) or p.blend < 1 or p.blend > 240: return no.call("BAD_PIN", "blend must be an integer of 1-240 frames.")
	if not t is Dictionary: return no.call("BAD_TARGET", "A pin needs a target.")
	if t.get("space") == "world":
		if not _place(t.get("position")): return no.call("BAD_TARGET", "A world target needs position [x, y, z].")
		to = {"space": "world", "position": t.position.duplicate()}
	elif t.get("space") == "object":
		if not t.get("objectId") is String or t.objectId == "": return no.call("BAD_TARGET", "An object target needs objectId.")
		if not _place(t.get("local")): return no.call("BAD_TARGET", "An object target needs local [x, y, z].")
		to = {"space": "object", "objectId": t.objectId, "local": t.local.duplicate()}
	else: return no.call("BAD_TARGET", 'Unknown target space "%s".' % t.get("space"))
	var out := {"id": p.id, "track": p.track, "startFrame": int(a), "endFrame": int(b), "blend": int(p.blend), "target": to}
	if p.has("reach"): out.reach = p.reach
	return {"pin": out}

## Where a pin holds at a frame (Vector3), or null: its thing has no place then. where.call(object id, frame) -> Transform3D.
static func target_at(pin: Dictionary, frame: int, where := Callable()) -> Variant:
	var t: Dictionary = pin.target; var p: Array = t.position if t.space == "world" else t.local; var v := Vector3(p[0], p[1], p[2])
	if t.space == "world": return v
	var x: Variant = where.call(t.objectId, frame) if where.is_valid() else null; return x * v if x is Transform3D and (x as Transform3D).origin.is_finite() and (x as Transform3D).basis.is_finite() else null

## The target that keeps a track's hand or foot where it is at a frame, as pose.call(frame) puts the body: {target} or {code, error}.
static func capture(ik: Dictionary, track: String, frame: int, pose: Callable, object := "", where := Callable()) -> Dictionary:
	if not ik.chains.has(track): return {"code": "UNKNOWN_TRACK", "error": 'The rig has no "%s" chain.' % track}
	var c: Dictionary = ik.chains[track]; var rig: PoseRig = c.rig; var held := rig.hold(); pose.call(frame); var p := rig.at(c.bones[2]); rig.restore(held)
	if object == "": return {"target": {"space": "world", "position": [p.x, p.y, p.z]}}
	var x: Variant = where.call(object, frame) if where.is_valid() else null
	if not x is Transform3D: return _lost(object, frame)
	var l := (x as Transform3D).affine_inverse() * p; return {"target": {"space": "object", "objectId": object, "local": [l.x, l.y, l.z]}}
static func _lost(object: String, frame: int) -> Dictionary: return {"code": "OBJECT_UNAVAILABLE", "error": 'No world transform for object "%s" at frame %d.' % [object, frame]}

static func _take(layer: Dictionary, id: String) -> Array:
	var out := []
	for f: int in layer.keys.keys():
		for track: String in layer.keys[f].keys(): if layer.keys[f][track].get("pin") == id: out.append([f, track, layer.keys[f][track]]); layer.keys[f].erase(track)
		if layer.keys[f].is_empty(): layer.keys.erase(f)
	return out
## Takes a pin's keys out of a layer. Answers how many there were.
static func remove(layer: Dictionary, id: String) -> int: return _take(layer, id).size()

## A limb's reach about where its root stands: [the hips' offset that puts the root right under the target's middle, radius].
static func _ball(c: Dictionary, target: Vector3, margin: float) -> Array:
	var p: Array = c.bones.map(func(b: int) -> Vector3: return c.rig.at(b)); return [target - p[0], maxf(1e-6, (p[0] as Vector3).distance_to(p[1]) + (p[1] as Vector3).distance_to(p[2]) - margin)]

## The offset moved into a ball; up and down costs 16 times as much as sideways: a lean before a crouch.
static func _into(o: Vector3, center: Vector3, radius: float) -> Vector3:
	var d := o - center
	if d.length() <= radius: return o
	var lo := 0.0; var hi := 16.0 * d.length() / radius; var x := d.x; var y := d.y; var z := d.z
	for i in 32:
		var t := (lo + hi) / 2.0; var a := x / (1.0 + t); var b := y / (1.0 + t / 16.0); var c := z / (1.0 + t)
		if sqrt(a * a + b * b + c * c) > radius: lo = t
		else: hi = t
	return center + Vector3(x / (1.0 + hi), y / (1.0 + hi / 16.0), z / (1.0 + hi))

## How far the hips go beyond the layer on each frame of the range so that the limb and both legs reach; null: no need, or a String: the thing without a place.
static func _offsets(ik: Dictionary, pin: Dictionary, pose: Callable, where: Callable) -> Variant:
	var all := []; var offsets: Array[Vector3] = []; var need := false; var low := -BAND; var rig: PoseRig = ik.chains[pin.track].rig
	for f in range(pin.startFrame, pin.endFrame + 1):
		var to: Variant = target_at(pin, f, where)
		if to == null: return _lost(pin.target.objectId, f)
		pose.call(f); var limb := _ball(ik.chains[pin.track], to, MARGIN); var balls := [limb]; need = need or (limb[0] as Vector3).length() > limb[1]
		for id: String in LEGS: if id != pin.track: balls.append(_ball(ik.chains[id], rig.at(ik.chains[id].bones[2]), 1e-5))
		low = maxf(low, ik.chains[pin.track].heights.get("Hips", 0.01) - rig.at(ik.joints.hips.bone).y); all.append(balls); offsets.append(Vector3.ZERO)
	if not need: return null
	var high := maxf(low, BAND)
	for pass_i in PASSES:
		var change := 0.0
		for i in all.size():
			var o := offsets[i]
			for b: Array in all[i]: o = _into(o, b[0], b[1])
			o.y = clampf(o.y, low, high); change = maxf(change, o.distance_to(offsets[i])); offsets[i] = o
		for i in range(all.size() - 1, 0, -1): var d := offsets[i] - offsets[i - 1]; var fix := (d - _into(d, Vector3.ZERO, STEP)) * 0.5; offsets[i - 1] += fix; offsets[i] -= fix; change = maxf(change, fix.length())
		if change < 1e-7: break
	for i in all.size():
		offsets[i].y = clampf(offsets[i].y, low, high)
		if i > 0: offsets[i] = offsets[i - 1] + (offsets[i] - offsets[i - 1]).limit_length(STEP)
	return offsets

## Solves a checked pin over a layer, without writing it: {entries: {frame: {track: key}}, residuals: [{frame, errorM, feetErrorM?}]} or {code, error}.
## raw.call(frame) poses the body by the take alone, pose.call(frame) by the take and the layer (the pin's own keys are held out meanwhile).
static func apply(ik: Dictionary, layer: Dictionary, pin: Dictionary, raw: Callable, pose: Callable, where := Callable()) -> Dictionary:
	if not ik.chains.has(pin.track): return {"code": "UNKNOWN_TRACK", "error": 'The rig has no "%s" chain.' % pin.track}
	var body: bool = pin.get("reach") == "body"
	if body and not ik.joints.has("hips"): return {"code": "UNKNOWN_TRACK", "error": "Body reach needs a hips joint."}
	var own := _take(layer, pin.id); var rig: PoseRig = ik.chains[pin.track].rig; var held := rig.hold(); var out := _solve(ik, pin, raw, pose, where, body); rig.restore(held)
	for x: Array in own: layer.keys.get_or_add(x[0], {})[x[1]] = x[2]
	return out
static func _solve(ik: Dictionary, pin: Dictionary, raw: Callable, pose: Callable, where: Callable, body: bool) -> Dictionary:
	var chain: Dictionary = ik.chains[pin.track]; var rig: PoseRig = chain.rig; var entries := {}; var left := []; var offsets: Variant = _offsets(ik, pin, pose, where) if body else null
	if offsets is Dictionary: return offsets
	var ids := tracks_of(pin) if offsets != null else [pin.track]
	for f in range(pin.startFrame, pin.endFrame + 1):
		var to: Variant = target_at(pin, f, where); var base := {}; var plants := {}
		if to == null: return _lost(pin.target.objectId, f)
		raw.call(f)
		for id: String in ids: if ik.chains.has(id): base[id] = ik.chains[id].bones.map(func(b: int) -> Quaternion: return rig.quat[b])
		var hips: Vector3 = rig.pos[ik.joints.hips.bone]; pose.call(f)
		if offsets != null:
			for id: String in LEGS: plants[id] = rig.at(ik.chains[id].bones[2])
			Ik.move_hips_over_floor(ik.joints.hips, offsets[f - pin.startFrame], rig.pos[ik.joints.hips.bone], chain.heights, chain.radii)
			for id: String in LEGS: Ik.solve(ik.chains[id], plants[id], {"exact": true})
		Ik.solve(chain, to, {"exact": true}); var r := {"frame": f, "errorM": rig.at(chain.bones[2]).distance_to(to)}
		if body: r.feetErrorM = 0.0; for id: String in plants: if id != pin.track: r.feetErrorM = maxf(r.feetErrorM, rig.at(ik.chains[id].bones[2]).distance_to(plants[id]))
		left.append(r); var l := Keys.layer(); Keys.bake(ik, l, f, ids, {"base_q": base, "base_pos": {"hips": hips}} if offsets != null else {"base_q": base})
		for k: Dictionary in l.keys[f].values(): k.blend = pin.blend; k.pin = pin.id
		entries[f] = l.keys[f]
	return {"entries": entries, "residuals": left}

## Writes a pin's solved keys into a layer, in place of the ones it had.
static func write(layer: Dictionary, pin: Dictionary, entries: Dictionary) -> void:
	remove(layer, pin.id)
	for f: int in entries: for track: String in entries[f]: layer.keys.get_or_add(f, {})[track] = entries[f][track]; Keys.touch(layer, track)
