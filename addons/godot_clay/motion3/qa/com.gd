extends RefCounted
## Balance on one frame's pose: the mass-weighted centre of mass and the support polygon of the feet on the ground.
## Ported from CozyClay 3.3.10 src/motion3/qa/com.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
## Segment mass fractions of the body (Dempster 1955, as tabulated by Winter): [id, from joint, to joint, share].
const SEGMENTS := [["pelvis", "Hips", "Spine1", 0.142], ["torso", "Spine1", "Neck", 0.355], ["head", "Neck", "Head", 0.081],
	["leftUpperArm", "LeftArm", "LeftForeArm", 0.028], ["leftForeArmHand", "LeftForeArm", "LeftHand", 0.022], ["rightUpperArm", "RightArm", "RightForeArm", 0.028], ["rightForeArmHand", "RightForeArm", "RightHand", 0.022],
	["leftThigh", "LeftUpLeg", "LeftLeg", 0.1], ["leftShankFoot", "LeftLeg", "LeftFoot", 0.061], ["rightThigh", "RightUpLeg", "RightLeg", 0.1], ["rightShankFoot", "RightLeg", "RightFoot", 0.061]]
const TRUNK := ["Hips", "Spine1", "Spine2", "Head"]

## The centre of mass; on a skeleton missing a segment bone the average of the hips, the spine and the head.
static func body_centre(sk: Sk, s: Sk.State) -> Vector3:
	var c := Vector3.ZERO; var total := 0.0
	if not sk.cache.has("com_joints"): sk.cache.com_joints = PackedInt32Array(SEGMENTS.map(func(g: Array) -> int: return sk.at(g[1])) + SEGMENTS.map(func(g: Array) -> int: return sk.at(g[2])))
	var ends: PackedInt32Array = sk.cache.com_joints; var n := SEGMENTS.size()
	if not ends.has(-1):
		var p := s.P
		for i in n: var share: float = SEGMENTS[i][3]; c += (p[ends[i]] + p[ends[n + i]]) * (share / 2.0); total += share
		return c / total
	for j: String in TRUNK: if sk.index.has(j): c += s.P[sk.index[j]]; total += 1
	return c / total

static func _cross(o: Vector2, a: Vector2, b: Vector2) -> float: return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)

## Convex hull of points (x, z), counter-clockwise, collinear points dropped.
static func convex_hull(points: Array) -> Array:
	var p := points.duplicate(); p.sort()
	if p.size() < 3: return p
	var half := func(list: Array) -> Array:
		var h := []
		for q: Vector2 in list:
			while h.size() >= 2 and _cross(h[-2], h[-1], q) <= 1e-12: h.pop_back()
			h.append(q)
		h.pop_back(); return h
	var back := p.duplicate(); back.reverse()
	return half.call(p) + half.call(back)

## Where c sits against the convex polygon of points: {margin (> 0 inside), near: its boundary's nearest point}.
static func support_margin(c: Vector2, points: Array) -> Dictionary:
	var h := convex_hull(points); var n := h.size(); var near: Vector2 = h[0]; var best := INF; var inside := n >= 3
	for i in n:
		var a: Vector2 = h[i]; var b: Vector2 = h[(i + 1) % n]; var d := b - a; var l2 := d.dot(d); var q := a + d * (clampf((c - a).dot(d) / l2, 0.0, 1.0) if l2 > 0 else 0.0)
		if (q - c).length() < best: best = (q - c).length(); near = q
		inside = inside and _cross(a, b, c) >= 0
	return {"margin": best if inside else -best, "near": near}

## null with no foot on the ground, else {margin, com, near, feet, ground, facing}. While the hips travel every foot counts.
static func balance_at(m: Motion, i: int) -> Variant:
	var s: Sk.State = m.frames[i].s; var x := m.sk.index; var moving := false; var feet := []; var ground := []
	if i > 0 and i < m.frames.size() - 1: var d: Vector3 = m.frames[i + 1].s.P[x.Hips] - m.frames[i - 1].s.P[x.Hips]; moving = Vector2(d.x, d.z).length() / 2.0 > 0.006
	for side: String in ["Left", "Right"]:
		var sp := Ground.ground_sole(m, i, side)
		if not moving and minf(sp.heel.y, sp.ball.y) >= 0.02: continue
		for key: String in ["heel", "ball", "tip"]: feet.append(Vector2(sp[key].x, sp[key].z)); ground.append(sp.ground[key])
	if feet.is_empty(): return null
	var com := body_centre(m.sk, s); var at := support_margin(Vector2(com.x, com.z), feet); var hip: Vector3 = s.P[x.LeftUpLeg] - s.P[x.RightUpLeg]; var l := Vector2(hip.x, hip.z).length()
	return {"margin": at.margin, "com": com, "near": at.near, "feet": feet, "ground": ground, "facing": Vector2(-hip.z, hip.x) / (l if l > 0 else 1.0)}

## "0.12 m ahead of the feet (toward +Z)", for a balance outside its polygon.
static func offset_words(b: Dictionary) -> String:
	var o: Vector2 = Vector2(b.com.x, b.com.z) - b.near; var f: Vector2 = b.facing; var ahead := o.dot(f); var left := o.x * f.y - o.y * f.x
	var side := ("ahead of" if ahead >= 0 else "behind") if absf(ahead) >= absf(left) else ("left of" if left >= 0 else "right of")
	return "%.2f m %s the feet (toward %s)" % [-b.margin, side, ("+X" if o.x >= 0 else "-X") if absf(o.x) >= absf(o.y) else ("+Z" if o.y >= 0 else "-Z")]
