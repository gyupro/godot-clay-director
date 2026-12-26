extends RefCounted
## Two-bone limb IK with joint stops, foot aim, wrist and finger posing on a world-space state.
## Ported from CozyClay 3.3.10 src/motion3/compiler/limbs.js (AGPL-3.0-or-later). Every edit turns a joint's subtree about that
## joint, so the result maps back to local rotations. Angles in degrees, lengths in metres.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")

## Elbow and knee flexion (0 straight): free to FOLD, eased onto STOP; a target nearer than that is left as a residual.
const ELBOW_FOLD := 145.0
const ELBOW_STOP := 150.0
const KNEE_FOLD := 150.0
const KNEE_STOP := 160.0
## Where the held thing sits in the hand, [d, l, n] on the palm axes from the finger middles (vocab.js).
const GRASP_POINTS := {"power": [0, 0, 0.02], "hook": [0, 0, 0.02], "pinch": [0.025, 0, 0.01], "palm": [-0.045, 0, 0.015],
	"spherical": [-0.015, 0, 0.035], "support": [-0.045, 0, 0.015]}
const FINGERS4 := ["Index", "Middle", "Ring", "Pinky"]
const FINGERS5 := ["Index", "Middle", "Ring", "Pinky", "Thumb"]
## Curl per phalanx, degrees; the thumb is [opposition, curl, curl]. "rest" is ours, not CozyClay's: a hand that hangs or lies, the thumb along the first finger.
const FINGER_PRESETS := {
	"rest": {"Index": [24, 34, 20], "Middle": [30, 38, 22], "Ring": [34, 40, 23], "Pinky": [38, 42, 24], "Thumb": [64, 14, 12]},
	"relaxed": {"Index": [12, 18, 10], "Middle": [15, 20, 12], "Ring": [18, 22, 12], "Pinky": [20, 24, 14], "Thumb": [15, 10, 8]},
	"fist": {"Index": [80, 95, 60], "Middle": [85, 95, 60], "Ring": [85, 95, 60], "Pinky": [85, 95, 60], "Thumb": [15, 10, 8]},
	"grip": {"Index": [55, 60, 35], "Middle": [60, 62, 35], "Ring": [62, 62, 35], "Pinky": [65, 62, 35], "Thumb": [15, 10, 8]},
	"cigarette": {"Index": [8, 10, 6], "Middle": [10, 12, 8], "Ring": [60, 75, 45], "Pinky": [65, 80, 45], "Thumb": [35, 25, 20]},
	"point": {"Index": [0, 0, 0], "Middle": [80, 95, 60], "Ring": [85, 95, 60], "Pinky": [85, 95, 60], "Thumb": [40, 30, 30]},
	"spherical": {"Index": [35, 40, 25], "Middle": [38, 42, 25], "Ring": [40, 42, 25], "Pinky": [42, 44, 25], "Thumb": [15, 10, 8]},
	"flat": {"Index": [3, 4, 2], "Middle": [3, 4, 2], "Ring": [3, 4, 2], "Pinky": [3, 4, 2], "Thumb": [55, 3, 2]},
	"hook": {"Index": [5, 85, 25], "Middle": [5, 88, 25], "Ring": [5, 88, 25], "Pinky": [5, 85, 25], "Thumb": [55, 5, 3]}}
## A ball's fingers fan out round it: degrees toward the thumb side, by preset weight.
const SPREAD := {"spherical": {"Index": 9, "Middle": 2, "Ring": -5, "Pinky": -12}}
## A closing hand's thumb after the relaxed one: turned in about the hand's long axis, across the palm, then its two joints.
const THUMB_WRAP := {"rest": [0, -31, 0, 0], "fist": [-70, -5, 5, 80], "grip": [-30, -30, 30, 10], "spherical": [-40, -20, 20, 10]}

## The compiled part's own copy of this skeleton (native/clay_rs/src/pose.rs), or null: then the scripts do the same. Its calls name a side by SIDE.
static func rig_of(sk: Sk) -> Object:
	var core := Native.core()
	if core == null: return null
	if not sk.cache.has("native_rig"): sk.cache.native_rig = core.rig(sk.index, sk.subtree, sk.rest_world_pos, sk.rest_world_rot, sk.rest64, sk.markers > 0, [FINGER_PRESETS, SPREAD, THUMB_WRAP])
	return sk.cache.native_rig
const SIDE := {"Left": 0, "Right": 1}

## Direction fixed to joint b that points along rest_dir in the rest pose.
static func carried(sk: Sk, s: Sk.State, b: int, rest_dir: Vector3) -> Vector3:
	return s.R[b] * (sk.rest_world_rot[b].transposed() * rest_dir)

## Flexion (deg) that puts the end d from the root of a limb with bones a, b.
static func flexion_at(a: float, b: float, d: float) -> float:
	return rad_to_deg(acos(clampf((d * d - a * a - b * b) / (2.0 * a * b), -1.0, 1.0)))

static func reach_at(a: float, b: float, deg: float) -> float:
	return sqrt(a * a + b * b + 2.0 * a * b * cos(deg_to_rad(deg)))

## The root-end distance a limb takes for a target d away: d while it folds `fold` or less, then eased onto the stop.
static func arm_reach(a: float, b: float, d: float, fold := ELBOW_FOLD, stop := ELBOW_STOP) -> float:
	var k := reach_at(a, b, fold)
	if d >= k: return d
	var w := k - reach_at(a, b, stop)
	return d + ((k - d) * (k - d)) / (4.0 * w) if d > k - 2.0 * w else k - w

## The point a limb reaches for target t: t while it folds `fold` or less, else on the ray from the fold centre (straight
## behind the shoulder, or above the hip) through t.
static func fold_point(root: Vector3, t: Vector3, a: float, b: float, back: Vector3, fold := ELBOW_FOLD, stop := ELBOW_STOP) -> Vector3:
	var d := (t - root).length()
	if d >= reach_at(a, b, fold): return t
	var r := arm_reach(a, b, d, fold, stop); var m := back * reach_at(a, b, stop); var c := root + m; var e := t - c
	var u := M.norm(e) if e.length() > M.EPS else -back
	var em := u.dot(m)
	return c + u * (-em + sqrt(maxf(0.0, em * em - m.dot(m) + r * r)))

## fold_point in 64 bits, for the costs a search compares ([x, y, z] in and out).
static func fold_point64(root: Array, t: Array, a: float, b: float, back: Vector3, fold := ELBOW_FOLD, stop := ELBOW_STOP) -> Array:
	var d := V.ln(V.sub(t, root))
	if d >= reach_at(a, b, fold): return t
	var r := arm_reach(a, b, d, fold, stop); var m := V.scale(V.of(back), reach_at(a, b, stop)); var c := V.add(root, m); var e := V.sub(t, c)
	var u := V.norm(e) if V.ln(e) > 1e-9 else V.of(-back); var em := V.dot(u, m)
	return V.add(c, V.scale(u, -em + sqrt(maxf(0.0, em * em - V.dot(m, m) + r * r))))

static func back_of(sk: Sk, s: Sk.State) -> Vector3: return carried(sk, s, sk.index.get("Spine2", sk.index.Hips), Vector3(0, 0, -1))
static func up_of(sk: Sk, s: Sk.State) -> Vector3: return carried(sk, s, sk.index.Hips, Vector3.UP)

## The flexion a limb takes when `deg` is asked (arm_reach as an angle).
static func elbow_fold(a: float, b: float, deg: float) -> float: return flexion_at(a, b, arm_reach(a, b, reach_at(a, b, deg)))

## The flexion (deg) a target asks of the limb of `side`; a leg passes ["UpLeg", "Leg", "Foot"].
static func asked_fold(sk: Sk, s: Sk.State, side: String, target: Vector3, limb := ["Arm", "ForeArm", "Hand"]) -> float:
	var r := s.P[sk.index[side + limb[0]]]; var e := s.P[sk.index[side + limb[1]]]; var w := s.P[sk.index[side + limb[2]]]
	return flexion_at((e - r).length(), (w - e).length(), (target - r).length())

## Ease an elbow folded past ELBOW_FOLD back as the IK would.
static func limit_fold(sk: Sk, s: Sk.State, side: String) -> void:
	var fa: int = sk.index[side + "ForeArm"]; var up := s.P[fa] - s.P[sk.index[side + "Arm"]]; var down := s.P[sk.index[side + "Hand"]] - s.P[fa]
	var deg := M.angle(up, down); var n := up.cross(down)
	if deg > ELBOW_FOLD and n.length() > 1e-9:
		sk.rotate_subtree(s, fa, s.P[fa], M.axis_rot(n, elbow_fold(up.length(), down.length(), deg) - deg))

## The two bone lengths of a limb, from the rest pose in 64 bits.
static func lengths(sk: Sk, root: int, mid: int, end: int) -> PackedFloat64Array:
	var key := Vector3i(root, mid, end)
	if not sk.cache.has(key): sk.cache[key] = PackedFloat64Array([V.ln(V.sub(sk.rest64[mid], sk.rest64[root])), V.ln(V.sub(sk.rest64[end], sk.rest64[mid]))])
	return sk.cache[key]

## Solve root-mid-end so `end` lands on target, bending toward pole. stop: "" | "elbow" | "knee". Returns the miss (m). A straight limb
## makes 30 times an error in its length or its target out of it at the bend, which the speed fixes read, so the triangle is solved in
## 64 bits; rt64 and t64 are the root joint and the target in 64 bits where the caller has them.
static func two_bone(sk: Sk, s: Sk.State, root: int, mid: int, end: int, target: Vector3, pole: Vector3, rest_bend: Vector3, stop := "", rt64: Variant = null, t64: Variant = null) -> float:
	var rt: Array = rt64 if rt64 != null else V.of(s.P[root]); var goal: Array = t64 if t64 != null else V.of(target)
	var ab := lengths(sk, root, mid, end); var a := ab[0]; var b := ab[1]
	var w := goal
	if stop == "elbow": w = fold_point64(rt, goal, a, b, back_of(sk, s), ELBOW_FOLD, ELBOW_STOP)
	elif stop == "knee": w = fold_point64(rt, goal, a, b, up_of(sk, s), KNEE_FOLD, KNEE_STOP)
	var inside := V.ln(V.sub(w, goal))
	var v := V.sub(w, rt); var d := V.ln(v); var u := V.scale(v, 1.0 / maxf(d, 1e-9))
	var dc := clampf(d, absf(a - b) + 1e-4, (a + b) * 0.9995)
	var l := (a * a - b * b + dc * dc) / (2.0 * dc); var h := sqrt(maxf(a * a - l * l, 0.0))
	var pv := M.across(pole, V.to(u)); var knee := V.add(V.scale(u, l), V.scale(V.of(pv), h))
	sk.rotate_subtree(s, root, s.P[root], M.align(s.P[mid] - s.P[root], carried(sk, s, root, rest_bend), V.to(knee), pv))
	# a pole of no length turns the limb nowhere: the end is aimed from where the joint then is
	var from := knee if pv != Vector3.ZERO else V.sub(V.of(s.P[mid]), rt)
	sk.rotate_subtree(s, mid, s.P[mid], M.align(s.P[end] - s.P[mid], carried(sk, s, mid, rest_bend), V.to(V.sub(V.scale(u, dc), from)), pv))
	return inside if inside != 0.0 else d - dc

## Aim a foot along yaw/pitch of its rest direction, sole level; tilt = {yaw, R} of a body turned well past upright, or null.
static func orient_foot(sk: Sk, s: Sk.State, side: String, yaw: float, pitch: float, tilt: Variant = null) -> void:
	var foot: int = sk.index[side + "Foot"]; var toe: int = sk.index[side + "ToeBase"]
	var rest := sk.rest_world_pos[toe] - sk.rest_world_pos[foot]
	var want: Vector3; var up := Vector3.UP; var tipped := M.rx(pitch) * rest
	# held to the world's up, as CozyClay does it, a foot turns round by 180 degrees when the line from ankle to toes passes the vertical (at about 50 degrees of heel, which its own walks never reach).
	# Filmed and written people push off harder: for them (sk.cache.steep_feet, set by filmed.gd and act.gd) the foot keeps its own up from there on
	var steep: bool = tipped.z < 0.02 * rest.length() and sk.cache.get("steep_feet", false)
	if steep: up = M.ry(yaw) * (M.rx(pitch) * Vector3.UP)
	if tilt != null: want = tilt.R * (M.ry(yaw - tilt.yaw) * (M.rx(pitch) * rest)); up = tilt.R * (Vector3.UP if not steep else M.ry(yaw - tilt.yaw) * (M.rx(pitch) * Vector3.UP))
	else: want = M.ry(yaw) * (M.rx(pitch) * rest)
	sk.rotate_subtree(s, foot, s.P[foot], M.align(s.P[toe] - s.P[foot], carried(sk, s, foot, Vector3.UP), want, up))
	# toe-off: the toes stay flat on the ground while the heel rises
	var tip := sk.at(side + "Toe_End")
	if tilt == null and pitch > 0.0 and tip >= 0:
		var seg := s.P[tip] - s.P[toe]; var flat := Vector3(seg.x, 0, seg.z)
		if flat.length() > 1e-6: sk.rotate_subtree(s, toe, s.P[toe], M.align(seg, Vector3.UP, flat, Vector3.UP))

## Palm axes as a Basis: x = d (along the hand), y = l (toward the index), z = n (d x l).
static func palm_axes(sk: Sk, s: Sk.State, side: String) -> Basis:
	var d := M.norm(s.P[sk.index[side + "HandMiddle1"]] - s.P[sk.index[side + "Hand"]])
	var l := s.P[sk.index[side + "HandIndex1"]] - s.P[sk.index[side + "HandPinky1"]]
	l = M.norm(l - d * l.dot(d))
	return Basis(d, l, d.cross(l))

## The palm's own point for a grasp that presses a face, (d, l, n) on the palm axes from the index and middle knuckles.
static func palm_point(sk: Sk, side: String, grasp: String) -> Vector3:
	var key := "palm_point:%s:%s" % [side, grasp]
	if not sk.cache.has(key):
		var s := sk.rest_state(); var p := func(j: String) -> Vector3: return s.P[sk.index[side + "Hand" + j]]
		fingers(sk, s, side, {"flat": 1.0})
		var ax := palm_axes(sk, s, side); var g: Vector3 = M.v3(GRASP_POINTS.get(grasp, [0, 0, 0])) * sk.rig_scale("hand")
		if side == "Right": g.z = -g.z
		var v: Vector3 = (p.call("Index2") + p.call("Middle2")) * 0.5 + ax * g - (p.call("Index1") + p.call("Middle1")) * 0.5
		sk.cache[key] = Vector3(v.dot(ax.x), v.dot(ax.y), v.dot(ax.z))
	return sk.cache[key]

## How far the fingers reach past a grasp's palm point, m (flat: along the hand; curled: the whole distance).
static func finger_reach(sk: Sk, side: String, grasp: String, preset := "flat") -> float:
	var key := "finger_reach:%s:%s:%s" % [side, grasp, preset]
	if not sk.cache.has(key):
		var s := sk.rest_state(); var p := func(j: String) -> Vector3: return s.P[sk.index[side + "Hand" + j]]
		var pp := palm_point(sk, side, grasp)
		fingers(sk, s, side, {preset: 1.0})
		var ax := palm_axes(sk, s, side); var at: Vector3 = (p.call("Index1") + p.call("Middle1")) * 0.5 + ax * pp
		var best := -INF
		for f: String in FINGERS4:
			var v: Vector3 = p.call(f + "4") - at
			best = maxf(best, v.dot(ax.x) if preset == "flat" else v.length())
		sk.cache[key] = best
	return sk.cache[key]

## Turn the elbow `deg` about the shoulder-wrist line: the hand keeps its place and its world turn.
static func swivel_elbow(sk: Sk, s: Sk.State, side: String, deg: float) -> void:
	var a: int = sk.index[side + "Arm"]; var h: int = sk.index[side + "Hand"]; var r := M.axis_rot(s.P[h] - s.P[a], deg)
	sk.rotate_subtree(s, a, s.P[a], r)
	sk.rotate_subtree(s, h, s.P[h], r.transposed())

## Wrist twist (about the forearm) and flex (about the knuckle line), degrees, clamped.
static func wrist(sk: Sk, s: Sk.State, side: String, twist: float, flex: float) -> void:
	if twist == 0.0 and flex == 0.0: return
	var h: int = sk.index[side + "Hand"]; var ax_t := M.norm(s.P[h] - s.P[sk.index[side + "ForeArm"]])
	var l := palm_axes(sk, s, side).y; var ax_f := M.norm(l - ax_t * l.dot(ax_t))
	sk.rotate_subtree(s, h, s.P[h], M.axis_rot(ax_f, clampf(flex, -70, 70)))
	sk.rotate_subtree(s, h, s.P[h], M.axis_rot(ax_t, clampf(twist, -85, 85)))

## Past a sum of 1 the presets share their weight, so a blend never curls further than its strongest one.
static func shares(weights: Variant) -> Dictionary:
	if weights == null: return {}
	var sum := 0.0
	for p: String in weights: if p != "relaxed": sum += float(weights[p])
	if sum <= 1.0: return weights
	var out := {}
	for p: String in weights: out[p] = float(weights[p]) if p == "relaxed" else float(weights[p]) / sum
	return out

## Degrees phalanx k (0..2) of finger f curls at preset weights (blended over relaxed).
static func finger_curl(weights: Variant, f: String, k: int) -> float:
	var base: float = FINGER_PRESETS.relaxed[f][k]; var out := base; var sh := shares(weights)
	for p: String in sh:
		var to: float = FINGER_PRESETS[p][f][k] if FINGER_PRESETS.has(p) else base
		out += float(sh[p]) * (to - base)
	return out

static func fist_curl(f: String, k: int) -> float: return FINGER_PRESETS.fist[f][k]

static func _blend(weights: Dictionary, table: Dictionary, key: Variant) -> float:
	var out := 0.0
	for p: String in weights: if table.has(p): out += float(weights[p]) * float(table[p][key])
	return out

## Blend presets by weight over `relaxed` and curl every finger toward the palm.
static func fingers(sk: Sk, s: Sk.State, side: String, given: Variant) -> void:
	var weights := shares(given); var sg := -1.0 if side == "Left" else 1.0
	for f: String in FINGERS4:
		var spread := _blend(weights, SPREAD, f); var j := sk.at("%sHand%s1" % [side, f])
		if spread != 0.0 and j >= 0: sk.rotate_subtree(s, j, s.P[j], M.axis_rot(palm_axes(sk, s, side).z, spread))
	for f: String in FINGERS5:
		for k in 3:
			var j := sk.at("%sHand%s%d" % [side, f, k + 1])
			if j < 0: continue
			var ax := palm_axes(sk, s, side)
			sk.rotate_subtree(s, j, s.P[j], M.axis_rot(ax.x if f == "Thumb" and k == 0 else ax.y, sg * finger_curl(weights, f, k)))
	var wrap: Array[float] = []
	for i in 4: wrap.append(_blend(weights, THUMB_WRAP, i))
	if wrap.any(func(w: float) -> bool: return w != 0.0): _wrap_thumb(sk, s, side, wrap)

static func _wrap_thumb(sk: Sk, s: Sk.State, side: String, wrap: Array[float]) -> void:
	var sg := -1.0 if side == "Left" else 1.0; var j1 := sk.at(side + "HandThumb1")
	if j1 < 0: return
	var ax := palm_axes(sk, s, side)
	sk.rotate_subtree(s, j1, s.P[j1], M.axis_rot(ax.x, sg * wrap[0]))
	sk.rotate_subtree(s, j1, s.P[j1], M.axis_rot(ax.z, wrap[1]))
	for k in [2, 3]:
		var j: int = sk.index["%sHandThumb%d" % [side, k]]; var next: int = sk.index["%sHandThumb%d" % [side, k + 1]]
		var bend := M.norm(M.norm(s.P[next] - s.P[j]).cross(ax.z))
		sk.rotate_subtree(s, j, s.P[j], M.axis_rot(bend, sg * wrap[k]))
