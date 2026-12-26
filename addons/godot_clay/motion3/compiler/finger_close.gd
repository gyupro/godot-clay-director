extends RefCounted
## Fingers close on what the hand holds, phalanx by phalanx from the knuckle out, until each first touches; never past the fist.
## Ported from CozyClay 3.3.10 src/motion3/compiler/finger-close.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const PHALANX := 0.009
const TOUCH := 0.002
const STEPS := 8
const THUMB_FLEX := 70.0
const SPREAD_STEP := 5
const SPREAD_MAX := 15
const SELF_GAP := 0.014

static func _phalanx(sk: Sk) -> float: return PHALANX * sk.rig_scale("hand")

static func _depth(points: PackedVector3Array, entries: Array, r: float) -> float:
	var d := -INF
	for e: Dictionary in entries: d = maxf(d, Shapes.chain_depth(e, points, r))
	return d

## A point on the pivot stays exactly there: _clear_turn compares the depths before and after, which are the same when that point is the deepest.
static func _turned(points: PackedVector3Array, pivot: Vector3, axis: Vector3, deg: float) -> PackedVector3Array:
	var r := M.axis_rot(axis, deg); var out := PackedVector3Array()
	for p in points: out.append(pivot + r * (p - pivot))
	return out

## The turn (deg, 0..limit) at which the chain first touches: 0 when it already does, -1 when it never does.
static func _touch_turn(points: PackedVector3Array, pivot: Vector3, axis: Vector3, limit: float, entries: Array, r: float) -> float:
	if limit <= 0 or _depth(points, entries, r) >= -TOUCH: return 0.0
	if _depth(_turned(points, pivot, axis, limit), entries, r) < -TOUCH: return -1.0
	var lo := 0.0; var hi := limit
	for i in STEPS:
		var mid := (lo + hi) / 2.0
		if _depth(_turned(points, pivot, axis, mid), entries, r) >= -TOUCH: hi = mid
		else: lo = mid
	return hi

## The turn back that takes a chain inside the body just out of it (0 when it is out, or no opening leaves it shallower).
static func _clear_turn(points: PackedVector3Array, pivot: Vector3, axis: Vector3, limit: float, entries: Array, r: float) -> float:
	var here := _depth(points, entries, r)
	if here < -TOUCH: return 0.0
	var open := _depth(_turned(points, pivot, axis, -limit), entries, r)
	if open >= -TOUCH: return limit if open < here else 0.0
	var lo := 0.0; var hi := limit
	for i in STEPS:
		var mid := (lo + hi) / 2.0
		if _depth(_turned(points, pivot, axis, -mid), entries, r) < -TOUCH: hi = mid
		else: lo = mid
	return hi

static func _pts(s: Sk.State, joints: Array, from := 0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(from, joints.size()): out.append(s.P[joints[i]])
	return out

## Degrees each of joints 1..3 of finger f is flexed, each phalanx against the one before about the knuckle line.
static func _flexion(sk: Sk, s: Sk.State, side: String, f: String) -> Array[float]:
	var ax := L.palm_axes(sk, s, side); var axis := ax.y * (-1.0 if side == "Left" else 1.0); var dirs: Array[Vector3] = [ax.x]
	for i in [1, 2, 3]: dirs.append(M.norm(s.P[sk.index["%sHand%s%d" % [side, f, i + 1]]] - s.P[sk.index["%sHand%s%d" % [side, f, i]]]))
	var out: Array[float] = []
	for i in 4: dirs[i] = M.norm(dirs[i] - axis * dirs[i].dot(axis))
	for i in 3: out.append(rad_to_deg(atan2(dirs[i].cross(dirs[i + 1]).dot(axis), dirs[i].dot(dirs[i + 1]))))
	return out

static func _seg_gap(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1; var d2 := q2 - p2; var r := p1 - p2; var a := d1.dot(d1); var e := d2.dot(d2); var f := d2.dot(r); var c := d1.dot(r); var b := d1.dot(d2)
	var den := a * e - b * b; var t1 := clampf((b * f - c * e) / den, 0, 1) if den > 1e-12 else 0.0; var t2 := (b * t1 + f) / e if e > 1e-12 else 0.0
	if t2 < 0: t2 = 0.0; t1 = clampf(-c / a, 0, 1)
	elif t2 > 1: t2 = 1.0; t1 = clampf((b - c) / a, 0, 1)
	return ((p1 + d1 * t1) - (p2 + d2 * t2)).length()

static func _clear_of_neighbours(sk: Sk, s: Sk.State, side: String, f: String) -> bool:
	var gap := SELF_GAP * sk.rig_scale("hand"); var at := func(n: String, i: int) -> Vector3: return s.P[sk.index["%sHand%s%d" % [side, n, i]]]
	for g: String in L.FINGERS4:
		if g == f: continue
		for a in [1, 2, 3]: for b in [1, 2, 3]:
			if _seg_gap(at.call(f, a), at.call(f, a + 1), at.call(g, b), at.call(g, b + 1)) < gap: return false
	return true

## Turns joint k of the chain by the touching turn (or `limit` when it never touches and air is true), weighted; true when it touched.
static func _close_joint(sk: Sk, s: Sk.State, joints: Array, k: int, axis: Vector3, limit: float, entries: Array, weight: float, air: bool) -> bool:
	var j: int = joints[k]; var turn := _touch_turn(_pts(s, joints, k), s.P[j], axis, limit, entries, _phalanx(sk))
	var deg := turn if turn >= 0 else limit if air else 0.0
	if deg > 0: sk.rotate_subtree(s, j, s.P[j], M.axis_rot(axis, deg * weight))
	return turn >= 0

static func _close(sk: Sk, s: Sk.State, side: String, f: String, joints: Array, held: Array, entries: Array, weight: float, preset: Variant) -> bool:
	var tip := false; var sg := -1.0 if side == "Left" else 1.0; var pts := _pts(s, joints); var l0 := L.palm_axes(sk, s, side).y * sg; var straight := pts.duplicate()
	for k in 3:
		var r := M.axis_rot(l0, -L.finger_curl(preset, f, k))
		for i in range(k + 1, 4): straight[i] = straight[k] + r * (straight[i] - straight[k])
	# a finger the preset curled into the body straightens, joint by joint, when the straight finger is shallower
	var rad := _phalanx(sk); var here := _depth(pts, held, rad); var opens := here >= -TOUCH and _depth(straight, held, rad) < here
	for k in 3:
		var axis := L.palm_axes(sk, s, side).y * sg; var curl := L.finger_curl(preset, f, k); var open := curl if opens else 0.0
		if open > 0: sk.rotate_subtree(s, joints[k], s.P[joints[k]], M.axis_rot(axis, -open * weight))
		tip = _close_joint(sk, s, joints, k, axis, maxf(0.0, L.fist_curl(f, k) - curl + open), entries, weight, false)
	return tip

## The entries' shapes as the compiled part takes them: kind, r, h, half, pos and the turn's columns each.
static func _packed(entries: Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for e: Dictionary in entries:
		var q := Shapes.shape_of(e); var b: Basis = e.R; out.append_array([["box", "sphere", "cylinder"].find(q.kind), q.get("r", 0.0), q.get("h", 0.0)])
		for v: Vector3 in [e.half, e.pos, b.x, b.y, b.z]: out.append_array([v.x, v.y, v.z])
	return out

## The hand on pose s closes on grasp = {entries, stops?, weight 0..1, preset}; the fingers that reached it.
static func close_on_shape(sk: Sk, s: Sk.State, side: String, grasp: Dictionary) -> Array[String]:
	var touched: Array[String] = []; var held: Array = grasp.get("entries", []); var weight: float = grasp.weight; var preset: Variant = grasp.get("preset")
	if held.is_empty() or not weight > 0: return touched
	var entries: Array = held + (grasp.stops if grasp.get("stops") else []); var rig := L.rig_of(sk)
	if rig:
		var got: Array = rig.close(s.P, s.R, L.SIDE[side], _packed(entries), held.size(), weight, preset, sk.rig_scale("hand")); s.P = got[0]
		for i in 5: if got[1][i]: touched.append(L.FINGERS5[i])
		return touched
	var sg := -1.0 if side == "Left" else 1.0
	for f: String in L.FINGERS4:
		var joints := [1, 2, 3, 4].map(func(i: int) -> int: return sk.at("%sHand%s%d" % [side, f, i]))
		if joints.has(-1): continue
		var p0 := s.P.duplicate(); var r0 := s.R.duplicate(); var j0: int = joints[0]
		var tip := _close(sk, s, side, f, joints, held, entries, weight, preset)
		if not tip and f != "Middle":
			# a curl that passes beside what it holds turns toward it at the knuckle and closes again
			var p1 := s.P; var r1 := s.R.duplicate(); var ax := L.palm_axes(sk, s, side); var toward := signf((held[0].pos - p0[j0]).dot(ax.y)) * sg; var deg := SPREAD_STEP
			while deg <= SPREAD_MAX and not tip:
				s.P = p0.duplicate(); s.R = r0.duplicate()
				sk.rotate_subtree(s, j0, s.P[j0], M.axis_rot(ax.z, toward * sg * deg * weight))
				tip = _close(sk, s, side, f, joints, held, entries, weight, preset) and _clear_of_neighbours(sk, s, side, f); deg += SPREAD_STEP
			if not tip: s.P = p1; s.R = r1
		# one that still cannot reach it curls with the finger next in toward the middle
		if not tip and (f == "Ring" or f == "Pinky"):
			var axis := L.palm_axes(sk, s, side).y * sg; var inner := "Middle" if f == "Ring" else "Ring"
			for k in 3:
				var more := _flexion(sk, s, side, inner)[k] - _flexion(sk, s, side, f)[k]
				if more > 1: tip = _close_joint(sk, s, joints, k, axis, more, entries, weight, true)
		if tip: touched.append(f)
	var thumb := [1, 2, 3, 4].map(func(i: int) -> int: return sk.at("%sHandThumb%d" % [side, i]))
	if thumb.has(-1): return touched
	var n := L.palm_axes(sk, s, side).z; var reached := false
	for k: int in [1, 2]:
		var j: int = thumb[k]; var axis := M.norm(M.norm(s.P[thumb[k + 1]] - s.P[j]).cross(n)) * sg
		var out := _clear_turn(_pts(s, thumb, k), s.P[j], axis, THUMB_FLEX, entries, _phalanx(sk))
		if out > 0: sk.rotate_subtree(s, j, s.P[j], M.axis_rot(axis, -out * weight))
		reached = _close_joint(sk, s, thumb, k, axis, THUMB_FLEX, entries, weight, false)
	if reached: touched.append("Thumb")
	return touched
