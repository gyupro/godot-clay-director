extends RefCounted
## Collision proxies: body capsules on the joints, scene objects as oriented boxes on their base pivot, the head as an ellipsoid,
## sole points on the skin. Ported from CozyClay 3.3.10 src/motion3/qa/geometry.js (AGPL-3.0-or-later).
## A scene entry is {pos: Vector3, R: Basis, half: Vector3, ...}.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
## [part, from joint, to joint, radius m], fitted to the X/Y Bot skin.
const CAPSULES := [["torso_lo", "Spine", "Spine2", 0.12], ["torso_hi", "Spine2", "Neck", 0.105], ["hips", "LeftUpLeg", "RightUpLeg", 0.095], ["neck", "Neck", "Head", 0.055],
	["thigh_l", "LeftUpLeg", "LeftLeg", 0.07], ["shin_l", "LeftLeg", "LeftFoot", 0.05], ["uarm_l", "LeftArm", "LeftForeArm", 0.042], ["farm_l", "LeftForeArm", "LeftHand", 0.033], ["hand_l", "LeftHand", "LeftHandMiddle3", 0.022],
	["thigh_r", "RightUpLeg", "RightLeg", 0.07], ["shin_r", "RightLeg", "RightFoot", 0.05], ["uarm_r", "RightArm", "RightForeArm", 0.042], ["farm_r", "RightForeArm", "RightHand", 0.033], ["hand_r", "RightHand", "RightHandMiddle3", 0.022]]
const PHALANX := 0.009
const TIP_PAST := 0.002
const FINGER_NAMES := ["Thumb", "Index", "Middle", "Ring", "Pinky"]

## CAPSULES with the radii times the rig's girth.
static func capsules_for(sk: Sk) -> Array:
	if not sk.cache.has("capsules"):
		var g := sk.rig_scale("girth")
		sk.cache.capsules = CAPSULES if g == 1.0 else CAPSULES.map(func(c: Array) -> Array: return [c[0], c[1], c[2], c[3] * g])
	return sk.cache.capsules

static func leg_gap(sk: Sk, subject: String) -> float: return (0.135 if subject == "thighs overlap" else 0.1) * sk.rig_scale("hips")

static func seg_points(a: Vector3, b: Vector3, n := 9) -> PackedVector3Array:
	var out := PackedVector3Array(); var d := b - a
	for i in n: out.append(a + d * (float(i) / (n - 1)))
	return out

## The fingers of a hand as capsules [part, a, b, radius]; [] for a rig without finger joints.
static func finger_capsules(sk: Sk, s: Sk.State, side: String) -> Array:
	var out := []; var part := "fingers_l" if side == "Left" else "fingers_r"; var k := sk.rig_scale("hand"); var r := PHALANX * k; var past := TIP_PAST * k
	for f: String in FINGER_NAMES:
		var j := [1, 2, 3, 4].map(func(i: int) -> int: return sk.at("%sHand%s%d" % [side, f, i]))
		if j.has(-1): return []
		for i in 3:
			var a := s.P[j[i]]; var tip := s.P[j[i + 1]]; var ab := tip - a; var l := ab.length()
			out.append([part, a, tip - ab * minf(0.9, (r - past) / l) if i == 2 and l > 1e-9 else tip, r])
	return out

## Signed distance from p to a box (negative inside).
static func sd_box(p: Vector3, box: Dictionary) -> float:
	var q: Vector3 = (p - box.pos) * (box.R as Basis); var h: Vector3 = box.half
	var d := Vector3(absf(q.x) - h.x, absf(q.y - h.y) - h.y, absf(q.z) - h.z)
	return Vector3(maxf(d.x, 0), maxf(d.y, 0), maxf(d.z, 0)).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0)

static func seg_dist(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var best := INF; var d2 := q2 - p2; var dd := d2.dot(d2)
	for a in seg_points(p1, q1):
		var u := 0.0 if dd < 1e-12 else clampf((a - p2).dot(d2) / dd, 0.0, 1.0)
		best = minf(best, (a - (p2 + d2 * u)).length())
	return best

## Depth (m) of point p inside the head ellipsoid, negative when outside.
static func head_depth(sk: Sk, s: Sk.State, p: Vector3) -> float:
	var h: int = sk.index.Head; var r: Vector3 = sk.landmarks.head_radii; var q := (p - Sk.bone_point(s, h, sk.landmarks.head_centre)) * s.R[h]
	return (1.0 - (q / r).length()) * minf(r.x, minf(r.y, r.z))

## The rig's standing ankle height (m), to the millimetre.
static func ankle_y(sk: Sk) -> float: return JS.round_to(sk.rest_world_pos[sk.index.LeftFoot].y, 3)

static func _below(sk: Sk, s: Sk.State, b: int, drop: float) -> Vector3:
	return Sk.bone_point(s, b, sk.rest_world_rot[b].transposed() * Vector3(0, -drop, 0)) if drop != 0.0 else s.P[b]

## Sole points carried by a foot, on the skin's sole: {heel, ball, tip}.
static func sole_points(sk: Sk, s: Sk.State, side: String) -> Dictionary:
	var foot: int = sk.index[side + "Foot"]; var toe: int = sk.index[side + "ToeBase"]; var end := sk.at(side + "Toe_End"); var p := sk.rest_world_pos[foot]
	var hl := sk.sole_heel(); var rest := Vector3(p.x, hl[1], p.z - hl[0])
	return {"heel": Sk.bone_point(s, foot, sk.rest_world_rot[foot].transposed() * (rest - p)), "ball": _below(sk, s, toe, sk.landmarks.sole.ball),
		"tip": _below(sk, s, end if end >= 0 else toe, sk.landmarks.sole.tip)}

## Outward unit normal of a box at p (the nearest face from inside, the closest direction from outside).
static func box_normal(p: Vector3, box: Dictionary) -> Vector3:
	var h: Vector3 = box.half; var q: Vector3 = (p - box.pos) * (box.R as Basis); q.y -= h.y
	var d := q.abs() - h; var n := Vector3.ZERO; var i := d.max_axis_index()
	if d[i] < 0: n[i] = 1.0 if q[i] == 0.0 else signf(q[i])
	else:
		for k in 3: if d[k] > 0: n[k] = signf(q[k]) * d[k]
	return (box.R as Basis) * (n / n.length() if n.length() > 1e-9 else Vector3.UP)
