extends RefCounted
## Where a posed body runs through itself or through things: a capsule per body part (bone to child bone, as thick as the skin measured there: contact.gd),
## one per finger the rig has, and what stands in the way (boxes and capsules: blockers.gd). It only reports; nothing is moved.
## Two parts that meet at a joint are tested on their far portions. A pair that touches in the bind or in the standing pose is let off that much and 5 mm.
## Ported from CozyClay 3.3.10 src/motion/fix-collisions.js and far-box.js (AGPL-3.0-or-later).
##
##   var hits := Capsules.hits(body, Capsules.build(body), {"blockers": shapes})     # [{a, b, depth, normal, point_a, point_b}], deepest first
##   a shape: {id, kind: "capsule", a, b, radius} or {id, kind: "box", center, half, yaw (radians)}

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Contact := preload("res://addons/godot_clay/motion3/posing/contact.gd")
const FINGER := 0.011            # m: a finger's radius
const SLACK := 0.25              # of the thinner part: what flesh gives
const HINGE_SLACK := 0.65        # of both radii, for two parts that share a joint
const TRIM := 0.45               # of a part, cut off at the joint it shares
const TOLERANCE := 0.005         # m closer than in the bind or standing before it counts
const LEAST := 0.004             # m: anything less deep is not reported
const NEAR := 2                  # bones apart: neighbours
const STEPS := 48
const ROOTS := {"leftHand": "leftUpperArm", "rightHand": "rightUpperArm", "leftFoot": "leftThigh", "rightFoot": "rightThigh"}
## id: [from, to, radius joint, most (0: as measured), chain that moves it, its joint]
const PARTS := {"torso": ["Hips", "Spine1", "Spine", 0.17], "chest": ["Spine1", "Spine2", "Spine", 0.16], "head": ["Neck", "Head", "Head", 0.11],
	"leftUpperArm": ["LeftArm", "LeftForeArm", "LeftArm", 0.0, "leftHand", "mid"], "leftForeArm": ["LeftForeArm", "LeftHand", "LeftForeArm", 0.0, "leftHand", "effector"], "leftHand": ["LeftHand", "LeftHandMiddle1", "LeftHand", 0.06, "leftHand", "effector"],
	"rightUpperArm": ["RightArm", "RightForeArm", "RightArm", 0.0, "rightHand", "mid"], "rightForeArm": ["RightForeArm", "RightHand", "RightForeArm", 0.0, "rightHand", "effector"], "rightHand": ["RightHand", "RightHandMiddle1", "RightHand", 0.06, "rightHand", "effector"],
	"leftThigh": ["LeftUpLeg", "LeftLeg", "LeftUpLeg", 0.0, "leftFoot", "mid"], "leftShin": ["LeftLeg", "LeftFoot", "LeftLeg", 0.0, "leftFoot", "effector"], "leftFoot": ["LeftFoot", "LeftToeBase", "LeftFoot", 0.07, "leftFoot", "effector"],
	"rightThigh": ["RightUpLeg", "RightLeg", "RightUpLeg", 0.0, "rightFoot", "mid"], "rightShin": ["RightLeg", "RightFoot", "RightLeg", 0.0, "rightFoot", "effector"], "rightFoot": ["RightFoot", "RightToeBase", "RightFoot", 0.07, "rightFoot", "effector"]}

class Capsule:
	var id := ""; var bones := []; var a := Vector3.ZERO; var b := Vector3.ZERO; var radius := 0.0
	var chain := ""; var joint := ""     # what moves it, "": nothing
	var hand := ""; var fore := ""       # a finger's own hand and forearm
	var box := {}                        # a blocking box: {center, half, yaw}

## The parts of a rig: [{id, bones, radius, chain, joint, hand, fore}], measured once; empty when a bone it needs is missing.
static func _parts(rig: PoseRig, radii: Dictionary) -> Array:
	var out := []
	for id: String in PARTS:
		var d: Array = PARTS[id]; var c := Capsule.new(); var from := rig.find(d[0]); var to := rig.find(d[1])
		if from < 0 or (to < 0 and not id.ends_with("Hand")): return []
		c.id = id; c.bones = [from, to] if to >= 0 else [from]; c.radius = maxf(0.01, radii.get(d[2], 0.01))
		if d[3] > 0.0: c.radius = minf(c.radius, d[3])
		if d.size() > 4: c.chain = d[4]; c.joint = d[5]
		out.append(c)
	for side: String in ["Left", "Right"]: for finger: String in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
		var from := rig.find("%sHand%s1" % [side, finger]); var to := rig.find("%sHand%s4" % [side, finger]); var low := side.to_lower()
		if to < 0: to = rig.find("%sHand%s3" % [side, finger])
		if from < 0 or to < 0: continue
		var c := Capsule.new(); c.id = "%sHand%s" % [low, finger]; c.bones = [from, to]; c.radius = FINGER; c.chain = low + "Hand"; c.joint = "effector"; c.hand = low + "Hand"; c.fore = low + "ForeArm"; out.append(c)
	return out

## Whether a rig has every bone the capsules need (fingers are extra).
static func supports(rig: PoseRig) -> bool: return _parts(rig, {}).size() > 0

## The capsules of the pose as it is: {list: [Capsule], allow: {pair: m}}; empty for a rig that lacks a bone. radii: instead of the measured ones.
static func build(rig: PoseRig, radii := {}) -> Dictionary:
	var own := radii if radii.size() else Contact.radii(rig); var list := _place(_parts(rig, own), rig.at)
	return {"list": list, "allow": _allowances(rig, own)} if list.size() else {}
static func _place(parts: Array, at: Callable) -> Array:
	for c: Capsule in parts: c.a = at.call(c.bones[0]); c.b = at.call(c.bones[1]) if c.bones.size() > 1 else c.a
	return parts

static func pair(a: String, b: String) -> String: return a + "|" + b if a < b else b + "|" + a

## How far each pair already overlaps in the bind pose or standing (m).
static func _allowances(rig: PoseRig, radii: Dictionary) -> Dictionary:
	var seen: Dictionary = rig.cache.get_or_add("pairs", {}); var key := radii.hash()
	if seen.has(key): return seen[key]
	var out := {}
	for at: Callable in [rig.bind_at, rig.stand_at]:
		var list := _place(_parts(rig, radii), at)
		for i in list.size(): for j in range(i + 1, list.size()):
			var g := _segments(rig, list[i], list[j])
			if g.is_empty(): continue
			var n := closest(g[0], g[1], g[2], g[3]); var over: float = list[i].radius + list[j].radius - (n[0] as Vector3).distance_to(n[1])
			if over > 0.0: var k := pair(list[i].id, list[j].id); out[k] = maxf(out.get(k, 0.0), over)
	seen[key] = out; return out

## The nearest points of two stretches.
static func closest(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Array:
	var d1 := q1 - p1; var d2 := q2 - p2; var r := p1 - p2; var a := d1.dot(d1); var e := d2.dot(d2); var f := d2.dot(r); var s := 0.0; var t := 0.0
	if a <= 1e-12 and e <= 1e-12: return [p1, p2]
	if a <= 1e-12: t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 1e-12: s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2); var denom := a * e - b * b; s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom > 1e-12 else 0.0; t = (b * s + f) / e
			if t < 0.0: t = 0.0; s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0: t = 1.0; s = clampf((b - c) / a, 0.0, 1.0)
	return [p1 + d1 * s, p2 + d2 * t]

## Bones from one up to the other, whichever hangs on which; 99: neither does within `most`.
static func _hops(rig: PoseRig, a: int, b: int, most: int) -> int:
	for x: Array in [[a, b], [b, a]]:
		var k: int = x[0]; var n := 0
		while k >= 0 and n <= most:
			if k == x[1]: return n
			k = rig.parent[k]; n += 1
	return 99
static func _near(rig: PoseRig, a: Capsule, b: Capsule) -> bool: return a.bones.any(func(x: int) -> bool: return b.bones.any(func(y: int) -> bool: return _hops(rig, x, y, NEAR) <= NEAR))
static func _shared(a: Capsule, b: Capsule) -> int: return a.bones.filter(func(x: int) -> bool: return x in b.bones).size()

## A pair no pose of which can be judged: fingers among themselves and on their own hand, a hand on its own upper arm.
static func _never(a: Capsule, b: Capsule) -> bool:
	if a.hand != "" and b.hand != "": return true
	if a.hand != "" and (b.id == a.hand or b.id == a.fore) or b.hand != "" and (a.id == b.hand or a.id == b.fore): return true
	return a.chain != "" and a.chain == b.chain and _shared(a, b) == 0

## The part of `a` away from the joint it shares with b.
static func _trim(rig: PoseRig, a: Capsule, b: Capsule) -> Array:
	var hops := func(x: int) -> int: return b.bones.map(func(y: int) -> int: return _hops(rig, x, y, 8)).min()
	return [a.a.lerp(a.b, TRIM), a.b] if hops.call(a.bones[0]) <= hops.call(a.bones[-1]) else [a.a, a.b.lerp(a.a, TRIM)]

## The stretches to test of a pair: [a0, a1, b0, b1, whether they share a joint]; empty: not to be tested.
static func _segments(rig: PoseRig, a: Capsule, b: Capsule) -> Array:
	if _never(a, b): return []
	if not _near(rig, a, b): return [a.a, a.b, b.a, b.b, false]
	var n := _shared(a, b)
	if n >= 2 or (a.chain == "" and b.chain == ""): return []
	return _trim(rig, a, b) + _trim(rig, b, a) + [n == 1]

## A box from outside: [signed distance (inside: less than 0), nearest place on its surface, the way out there]. to: the way a limb that is inside should
## leave by (towards its own shoulder or hip), else by the nearest face.
static func box_distance(box: Dictionary, p: Vector3, to := Vector3.ZERO) -> Array: return _box_at(box, _in_box(box, p), to)
## A place in the box's own frame, in 64 bits: which way out a corner shows is in the last digits of a place near it.
static func _in_box(box: Dictionary, p: Vector3) -> PackedFloat64Array:
	var c: Vector3 = box.center; var x := float(p.x) - c.x; var z := float(p.z) - c.z; var co := cos(box.yaw); var si := sin(box.yaw); return PackedFloat64Array([co * x - si * z, float(p.y) - c.y, si * x + co * z])
static func _signed(x: float, y: float, z: float, h: Vector3) -> float:
	var a := absf(x) - h.x; var b := absf(y) - h.y; var c := absf(z) - h.z
	if a <= 0.0 and b <= 0.0 and c <= 0.0: return maxf(a, maxf(b, c))
	a = maxf(a, 0.0); b = maxf(b, 0.0); c = maxf(c, 0.0); return sqrt(a * a + b * b + c * c)
static func _box_at(box: Dictionary, l: PackedFloat64Array, to: Vector3) -> Array:
	var h: Vector3 = box.half; var co := cos(box.yaw); var si := sin(box.yaw); var center: Vector3 = box.center; var c := l.duplicate(); var n := PackedFloat64Array([0.0, 0.0, 0.0]); var d := _signed(l[0], l[1], l[2], h)
	var turned := func(v: PackedFloat64Array) -> Vector3: return Vector3(co * v[0] + si * v[2], v[1], co * v[2] - si * v[0])
	if range(3).any(func(k: int) -> bool: return absf(l[k]) > h[k]):
		for k in 3: c[k] = clampf(l[k], -h[k], h[k]); if d > 1e-9: n[k] = (l[k] - c[k]) / d
		if d <= 1e-9: var gap := range(3).map(func(k: int) -> float: return h[k] - absf(l[k])); var k := 0 if gap[0] <= gap[1] and gap[0] <= gap[2] else 1 if gap[1] <= gap[2] else 2; n[k] = -1.0 if l[k] < 0.0 else 1.0
	else:
		var axis := 0; var sign_ := 1.0; var least := INF; var towards := false
		for k in 3: for s: float in [-1.0, 1.0]:
			var exit := h[k] - s * l[k]; var face := PackedFloat64Array([0.0, 0.0, 0.0]); face[k] = s; var good := to != Vector3.ZERO and (turned.call(face) as Vector3).dot(to) > 0.0
			if (good and not towards) or (good == towards and exit < least): axis = k; sign_ = s; least = exit; towards = good
		c[axis] = sign_ * h[axis]; n[axis] = sign_; d = -least
	var at: Vector3 = turned.call(c); return [d, Vector3(at.x + center.x, at.y + center.y, at.z + center.z), (turned.call(n) as Vector3).normalized()]

## Where a stretch comes nearest to a box or lies deepest in it: [signed distance, place on the stretch, on the box, the way out].
static func segment_box(p: Vector3, q: Vector3, box: Dictionary, to := Vector3.ZERO) -> Array:
	var lo := 0.0; var hi := 1.0; var a := _in_box(box, p); var b := _in_box(box, q); var h: Vector3 = box.half; var x := b[0] - a[0]; var y := b[1] - a[1]; var z := b[2] - a[2]
	for i in STEPS:
		var third := (hi - lo) / 3.0; var m := lo + third; var n := hi - third
		if _signed(a[0] + x * m, a[1] + y * m, a[2] + z * m, h) < _signed(a[0] + x * n, a[1] + y * n, a[2] + z * n, h): hi = n
		else: lo = m
	var t := (lo + hi) / 2.0; var l := PackedFloat64Array([a[0] + x * t, a[1] + y * t, a[2] + z * t]); var d := _box_at(box, l, to if _signed(l[0], l[1], l[2], h) < 0.0 else Vector3.ZERO); return [d[0], p.lerp(q, t), d[1], d[2]]

static func _blocker(s: Variant) -> Capsule:
	if not s is Dictionary or not s.get("id") is String: return null
	var c := Capsule.new(); c.id = s.id; var ok := func(v: Variant) -> bool: return v is Vector3 and (v as Vector3).is_finite()
	if s.get("kind") == "capsule":
		if not ok.call(s.get("a")) or not ok.call(s.get("b")) or not (s.get("radius") is float or s.get("radius") is int) or not is_finite(s.radius) or s.radius < 0: return null
		c.a = s.a; c.b = s.b; c.radius = s.radius; return c
	if s.get("kind") != "box" or not ok.call(s.get("center")) or not ok.call(s.get("half")): return null
	var yaw: Variant = s.get("yaw"); c.box = {"center": s.center, "half": (s.half as Vector3).abs(), "yaw": float(yaw) if (yaw is float or yaw is int) and is_finite(yaw) else 0.0}; return c

static func _perpendicular(c: Capsule) -> Vector3: var n := Vector3.BACK.cross(c.b - c.a); return n.normalized() if n.length_squared() >= 1e-12 else Vector3.UP

## Everything that runs into something: [{a, b (ids), chain, joint (what moves a), depth (m past what is let off), normal (from b to a), point_a, point_b}],
## deepest first. o: offset 0.002, slack 0.25, allow (pair -> m, instead of what `build` measured), blockers.
static func hits(rig: PoseRig, caps: Dictionary, o := {}) -> Array:
	var out := []
	if caps.is_empty(): return out
	var list: Array = caps.list; var allow: Dictionary = o.get("allow", caps.allow); var offset: float = o.get("offset", 0.002); var slack: float = o.get("slack", SLACK); var by := {}
	for c: Capsule in list: by[c.id] = c
	for i in list.size(): for j in range(i + 1, list.size()):
		var a: Capsule = list[i]; var b: Capsule = list[j]; var g := _segments(rig, a, b)
		if g.is_empty(): continue
		var n := closest(g[0], g[1], g[2], g[3]); var way: Vector3 = n[0] - n[1]; var over := a.radius + b.radius + offset - way.length(); var rest: float = allow.get(pair(a.id, b.id), 0.0)
		var depth := over - maxf(HINGE_SLACK * (a.radius + b.radius) if g[4] else slack * minf(a.radius, b.radius), rest + TOLERANCE if rest > 0.0 else 0.0)
		if depth >= LEAST: out.append(_hit(a, b, depth, way.normalized() if way.length_squared() >= 1e-12 else _perpendicular(a), n[0], n[1]))
	for s: Variant in o.get("blockers", []):
		var b := _blocker(s)
		if b == null: continue
		for a: Capsule in list:
			if a.chain == "": continue
			var gap := 0.0; var way := Vector3.ZERO; var on_a := Vector3.ZERO; var on_b := Vector3.ZERO
			if b.box.size():
				var most := maxf(0.0, a.radius * (1.0 - slack) + offset - LEAST); var near: Vector3 = closest(a.a, a.b, b.box.center, b.box.center)[0]
				if near.distance_to(b.box.center) > (b.box.half as Vector3).length() + most + 1e-6: continue
				var root: Variant = by.get(ROOTS[a.chain]); var to: Vector3 = root.a - a.a.lerp(a.b, 0.5) if root != null else Vector3.ZERO
				var x := segment_box(a.a, a.b, b.box, to.normalized() if to.length_squared() > 1e-12 else Vector3.ZERO); gap = x[0]; on_a = x[1]; on_b = x[2]; way = x[3]
			else:
				var n := closest(a.a, a.b, b.a, b.b); on_a = n[0]; on_b = n[1]; way = on_a - on_b; gap = way.length() - b.radius; way = way.normalized() if way.length_squared() >= 1e-12 else _perpendicular(a); on_b += way * b.radius
			var depth := a.radius + offset - gap - slack * (a.radius if b.box.size() else minf(a.radius, b.radius))
			if depth >= LEAST: out.append(_hit(a, b, depth, way, on_a, on_b))
	var order := range(out.size()); order.sort_custom(func(x: int, y: int) -> bool: return out[x].depth > out[y].depth if out[x].depth != out[y].depth else x < y); return order.map(func(i: int) -> Dictionary: return out[i])
static func _hit(a: Capsule, b: Capsule, depth: float, normal: Vector3, pa: Vector3, pb: Vector3) -> Dictionary: return {"a": a.id, "b": b.id, "chain": a.chain, "joint": a.joint, "depth": depth, "normal": normal, "point_a": pa, "point_b": pb}
