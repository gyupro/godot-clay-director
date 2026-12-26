extends RefCounted
## Bones that reach for a goal: the constraint "ik" of rig/constraints.gd. License: AGPL-3.0-or-later (godot_clay).
##
##   Constraints.solve(armature, pose, [{"bone": "shin.L", "type": "ik", "chain": 2, "target": foot, "pole": knee, "pole_angle": -90.0}])
##
## The end of `bone` goes to the target, by the turns of the bone and the `chain` - 1 above it (0: all up to the root). Buss and Kim, "Selectively Damped
## Least Squares for Inverse Kinematics" (2005): many small steps, each of them kept small in the directions in which the chain can hardly go. How far one
## step goes and when it is enough (GOAL, STEP, ENOUGH, LEAST) was measured on Blender's results, so that free chains end where Blender's do, joint by joint.
## It starts from the pose that comes in and from nothing else: the same pose and goal give the same result.
##   pole          the chain is turned about the line to the goal until the X axis of its first bone, turned by pole_angle, looks at the pole
##   use_rotation  the bone itself takes the target's turn, the ones above it bring it there
##   use_tail      false: the head of the bone goes to the target
##   again         true: where limits keep the end from the goal it goes once more, from the middle of the limits, and takes that when it ends nearer. Good for a
##                 single pose; while a goal moves, a joint may jump from one way to the other
##   exact         two free bones by the law of cosines: to the goal exactly, straight when it is out of reach
## A bone of the armature may have "ik": {lock: [x, y, z], min: [x, y, z], max: [x, y, z] (degrees, null = none), stiffness: [0..1, ...], stretch: 0..1}:
## y is the twist about the bone, x and z how it leans from its rest.

const Frames := preload("res://addons/godot_clay/rig/frames.gd")
const Posed := preload("res://addons/godot_clay/rig/pose.gd")
const USUAL := {"chain": 0, "pole": null, "pole_angle": 0.0, "use_rotation": false, "use_tail": true, "stretch": true, "iterations": 500, "exact": false, "again": false}
const JOINT := {"lock": [false, false, false], "min": [null, null, null], "max": [null, null, null], "stiffness": [0.0, 0.0, 0.0], "stretch": 0.0}
const MOST := PI / 4.0      # no joint turns further in one step
const GOAL := 0.5           # the goal of one step is no further than this share of a mean bone
const STEP := 0.8           # and this share of it is gone
const ENOUGH := 1e-3        # done when no joint turned more than this (radians),
const LEAST := 11           # but not in the first steps
const CLEAR := 1e-3         # m: so much nearer the second way has to be

## The bones that take part, the last one first.
static func chain(pose: RefCounted, i: int, o: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array(); var k := i
	if not o.get("use_tail", true) and pose.parent[i] >= 0: k = pose.parent[i]
	while k >= 0 and (o.chain <= 0 or out.size() < o.chain): out.append(k); k = pose.parent[k]
	return out

static func apply(s: Variant, o: Dictionary) -> void:
	var ids: PackedInt32Array = o._chain.duplicate(); ids.reverse(); var n := ids.size(); var last := ids[n - 1]; var home: Transform3D = s.armature.object.affine_inverse(); var p := PackedVector3Array(); var r: Array[Basis] = []; var joints: Array[Dictionary] = []
	for i in ids: p.append(s.all[i].origin); r.append(Basis(Posed.turn_of(s.all[i].basis))); joints.append(joint(s, i, r))
	p.append(s.all[last] * Vector3(0, s.armature.length(s.armature.bones[last].name), 0) if o.use_tail or last == s.armature.at(o.bone) else (s.all[last] * s.pose.rest[s.armature.at(o.bone)] * s.pose.own(s.armature.at(o.bone))).origin)
	var t: Transform3D = home * s.world(o.target, o.head_tail); var partly: bool = o.influence < 1.0 and (o.pole != null or o.use_rotation); var goal: Vector3 = t.origin if partly else p[n].lerp(t.origin, o.influence); var was: Array[Basis] = r.duplicate(); var from := p.duplicate()
	if o.pole != null: _to_pole(p, r, goal, (home * s.world(o.pole)).origin, deg_to_rad(o.pole_angle))
	if o.use_rotation:       # the last bone is set, the ones before it carry its head
		var end := Basis(Posed.turn_of(t.basis)); var arm := end * r[n - 1].transposed() * (p[n] - p[n - 1])
		if n > 1: var q := p.slice(0, n); var f: Array[Basis] = r.slice(0, n - 1); _reach(q, f, joints, goal - arm, o); for k in n - 1: r[k] = f[k]; p[k + 1] = q[k + 1]
		r[n - 1] = end; p[n] = p[n - 1] + arm; if joints[n - 1].bound: _moved(p, r, joints, PackedFloat64Array())
		if p[n].distance_to(goal) > 1e-4: _reach(p, r, joints, goal, o)       # the place before the turn
	else: _reach(p, r, joints, goal, o)
	if o.stretch and joints.any(func(j: Dictionary) -> bool: return j.stretch > 0.0):
		for step in 12:
			if p[n].distance_to(goal) < 1e-5: break
			_stretched(p, r, joints, goal, from); _reach(p, r, joints, goal, o)
	if partly: _part_of(p, r, was, from, o.influence)
	for k in n: s.all[ids[k]] = Transform3D(r[k] * was[k].transposed() * s.all[ids[k]].basis, p[k])
	if o.stretch:
		for k in n: var l := from[k].distance_to(from[k + 1]); if l > 1e-9 and joints[k].stretch > 0.0: s.all[ids[k]].basis.y *= p[k].distance_to(p[k + 1]) / l

## Partly on the way with a pole or a turn: each bone's own turn part of its way, the first bone's in the space all of them stand in. Without them the goal is nearer instead.
static func _part_of(p: PackedVector3Array, r: Array[Basis], was: Array[Basis], from: PackedVector3Array, share: float) -> void:
	var up := Basis(); var a := Basis(); var b := Basis(); var long := PackedFloat64Array()
	for k in r.size(): long.append(lerpf(from[k + 1].distance_to(from[k]), p[k + 1].distance_to(p[k]), share))
	for k in r.size():
		var own := Basis((a.transposed() * was[k]).get_rotation_quaternion().slerp((b.transposed() * r[k]).get_rotation_quaternion(), share)); a = was[k]; b = r[k]; up = up * own; r[k] = up
		p[k + 1] = p[k] + (up * was[k].transposed() * (from[k + 1] - from[k])).normalized() * long[k]

## What a joint may do: rest = its rest in the bone before it, held = the pose's own angles.
static func joint(s: Variant, i: int, r: Array[Basis]) -> Dictionary:
	var j := JOINT.duplicate(); j.merge(s.armature.bones[i].get("ik", {}), true); var up := Basis(Posed.turn_of(s.parent(i).basis)); var bound := false
	for k in 3:
		if j.lock[k] or j.min[k] != null or j.max[k] != null: bound = true
	j.up = up; j.rest = Basis(Posed.turn_of(s.pose.rest[i].basis)); j.bound = bound; j.held = angles((up * j.rest).transposed() * r[-1]); return j

# ---- the steps ------------------------------------------------------------------------------------------------------
## p: the joints and the end, r: the frames of the bones (turns only); both are moved.
static func _reach(p: PackedVector3Array, r: Array[Basis], joints: Array[Dictionary], goal: Vector3, o: Dictionary) -> void:
	var p0 := p.duplicate(); var r0: Array[Basis] = r.duplicate(); _steps(p, r, joints, goal, o); var best := p[-1].distance_to(goal) - CLEAR
	if not o.again or best <= 0.0 or not joints.any(func(j: Dictionary) -> bool: return j.bound): return
	var q := p0.duplicate(); var f: Array[Basis] = r0.duplicate()
	for k in r.size():
		var w := joints[k]; var home: Basis = (f[k - 1] if k > 0 else w.up) * w.rest; var v := angles((r0[k - 1] * w.rest if k > 0 else home).transposed() * r0[k])
		for c in 3: if not w.lock[c] and w.min[c] != null and w.max[c] != null: v[c] = (w.min[c] + w.max[c]) * 0.5
		f[k] = home * turned(v); q[k + 1] = q[k] + f[k] * r0[k].transposed() * (p0[k + 1] - p0[k])
	_steps(q, f, joints, goal, o)
	if q[-1].distance_to(goal) < best: for k in r.size(): r[k] = f[k]; p[k + 1] = q[k + 1]

static func _steps(p: PackedVector3Array, r: Array[Basis], joints: Array[Dictionary], goal: Vector3, o: Dictionary) -> void:
	var n := r.size(); var total := 0.0; var bound := false
	for k in n: total += p[k].distance_to(p[k + 1]); bound = bound or joints[k].bound
	if total < 1e-9: return
	if o.exact and n == 2 and not bound: _cosines(p, r, goal); return
	var j := PackedInt32Array(); var a := PackedInt32Array(); var weight := PackedFloat64Array()
	for k in n: for c in 3: if not joints[k].lock[c] and joints[k].stiffness[c] < 1.0: j.append(k); a.append(c); weight.append(sqrt(1.0 - joints[k].stiffness[c]))
	if j.is_empty(): return
	if bound: _moved(p, r, joints, PackedFloat64Array())
	for step: int in o.iterations:
		var e := goal - p[n]; var far := e.length(); var most := GOAL * total / n
		if far > most: e *= most / far
		var cols := PackedVector3Array(); var q := PackedFloat64Array(); q.resize(j.size()); var stuck := PackedByteArray(); stuck.resize(j.size())
		for c in j.size(): cols.append(r[j[c]][a[c]].cross(p[n] - p[j[c]]) * weight[c])
		for again in j.size() + 1:
			var d := _step(cols, stuck, e); var hit := -1; var past := 0.0
			for c in j.size():
				if stuck[c]: continue
				var w: Dictionary = joints[j[c]]; var to := rad_to_deg(d[c] * weight[c])
				if w.min[a[c]] != null and to < 0.0 and w.now[a[c]] + to < w.min[a[c]] and w.min[a[c]] - w.now[a[c]] - to > past: past = w.min[a[c]] - w.now[a[c]] - to; hit = c
				if w.max[a[c]] != null and to > 0.0 and w.now[a[c]] + to > w.max[a[c]] and w.now[a[c]] + to - w.max[a[c]] > past: past = w.now[a[c]] + to - w.max[a[c]]; hit = c
			if hit < 0:
				for c in j.size(): if not stuck[c]: q[c] = d[c]
				break
			# the joint that goes furthest past its limit stops there, and the others do the rest
			stuck[hit] = 1; var w: Dictionary = joints[j[hit]]; q[hit] = deg_to_rad((w.min[a[hit]] if d[hit] < 0.0 else w.max[a[hit]]) - w.now[a[hit]]) / weight[hit]; e -= cols[hit] * (q[hit] / STEP)
		var biggest := 0.0; var turn := PackedFloat64Array(); turn.resize(n * 3)
		for c in j.size(): biggest = maxf(biggest, absf(q[c])); turn[j[c] * 3 + a[c]] = q[c] * weight[c]
		_moved(p, r, joints, turn)
		if biggest < ENOUGH and step >= LEAST: break

## One step of the paper: the turns of the free axes that bring the end by e, each direction of the end by itself and not further than is good for it.
static func _step(cols: PackedVector3Array, stuck: PackedByteArray, e: Vector3) -> PackedFloat64Array:
	var n := cols.size(); var q := PackedFloat64Array(); q.resize(n); var m := PackedFloat64Array(); m.resize(9)
	for c in n:
		if stuck[c]: continue
		var v := cols[c]
		for x in 3: for y in 3: m[x * 3 + y] += float(v[x]) * float(v[y])
	var axes := _axes(m)
	for i in 3:
		var s := sqrt(maxf(m[i * 4], 0.0))
		if s < 1e-7: continue
		var ux := axes[i]; var uy := axes[3 + i]; var uz := axes[6 + i]; var v := PackedFloat64Array(); v.resize(n); var need := 0.0; var top := 0.0
		for c in n: if not stuck[c]: var w := cols[c]; v[c] = (w.x * ux + w.y * uy + w.z * uz) / s; need += absf(v[c]) * w.length(); top = maxf(top, absf(v[c]))
		var f := (e.x * ux + e.y * uy + e.z * uz) / s; var most := minf(1.0, s / maxf(need, 1e-12)) * MOST; var big := absf(f) * top
		if big > most: f *= most / big
		for c in n: q[c] += f * v[c]
	var all := 0.0
	for x in q: all = maxf(all, absf(x))
	for c in n: q[c] *= STEP * (MOST / all if all > MOST else 1.0)
	return q

## Jacobi's way to the own directions of a symmetric 3 x 3 matrix: m ends with the values on its diagonal, the columns of what comes back are the directions.
static func _axes(m: PackedFloat64Array) -> PackedFloat64Array:
	var v := PackedFloat64Array([1, 0, 0, 0, 1, 0, 0, 0, 1])
	for sweep in 30:
		if absf(m[1]) + absf(m[2]) + absf(m[5]) <= 1e-17 * (m[0] + m[4] + m[8]): break
		for pair: Array in [[0, 1], [0, 2], [1, 2]]:
			var x: int = pair[0]; var y: int = pair[1]; var b := m[x * 3 + y]
			if b == 0.0: continue
			var h := (m[y * 4] - m[x * 4]) / (2.0 * b); var t := (1.0 if h >= 0.0 else -1.0) / (absf(h) + sqrt(h * h + 1.0)); var c := 1.0 / sqrt(t * t + 1.0); var s := t * c
			for k in 3: var f := m[k * 3 + x]; var g := m[k * 3 + y]; m[k * 3 + x] = c * f - s * g; m[k * 3 + y] = s * f + c * g
			for k in 3: var f := m[x * 3 + k]; var g := m[y * 3 + k]; m[x * 3 + k] = c * f - s * g; m[y * 3 + k] = s * f + c * g
			for k in 3: var f := v[k * 3 + x]; var g := v[k * 3 + y]; v[k * 3 + x] = c * f - s * g; v[k * 3 + y] = s * f + c * g
	return v

## Turns every bone about its own axes by `turn` (radians, three a bone; empty: none), keeps it within what its joint allows and takes the rest along.
static func _moved(p: PackedVector3Array, r: Array[Basis], joints: Array[Dictionary], turn: PackedFloat64Array) -> void:
	var before: Array[Basis] = r.duplicate(); var old := p.duplicate()
	for k in r.size():
		var w := joints[k]; var own := before[k]; var v := Vector3(turn[k * 3], turn[k * 3 + 1], turn[k * 3 + 2]) if turn.size() else Vector3.ZERO; var l := v.length()
		if l > 1e-15: own = own * Basis(v / l, l)
		var up: Basis = r[k - 1] if k > 0 else w.up; var was: Basis = before[k - 1] if k > 0 else w.up; r[k] = (up * was.transposed() * own).orthonormalized()
		if w.bound: var home: Basis = up * w.rest; r[k] = home * _allowed(home.transposed() * r[k], w)
		p[k + 1] = p[k] + r[k] * before[k].transposed() * (old[k + 1] - old[k])

## Degrees of a turn away from rest: how it leans about x and z, and the twist about y.
static func angles(b: Basis) -> Vector3:
	var q := b.get_rotation_quaternion(); var t := Quaternion(0, q.y, 0, q.w); t = t.normalized() if t.length_squared() > 1e-12 else Quaternion.IDENTITY; var s := q * t.inverse()
	if s.w < 0.0: s = -s
	var l := sqrt(s.x * s.x + s.z * s.z); var f := rad_to_deg(2.0 * atan2(l, s.w)) / l if l > 1e-9 else 2.0 * 180.0 / PI
	return Vector3(s.x * f, wrapf(rad_to_deg(2.0 * atan2(t.y, t.w)), -180.0, 180.0), s.z * f)

static func turned(v: Vector3) -> Basis:
	var lean := Vector3(v.x, 0, v.z) * (PI / 180.0); var l := lean.length(); return (Basis(lean / l, l) if l > 1e-9 else Basis()) * Basis(Vector3.UP, deg_to_rad(v.y))

static func _allowed(b: Basis, w: Dictionary) -> Basis:
	var v := angles(b)
	for c in 3: v[c] = w.held[c] if w.lock[c] else _between(v[c], w, c)
	w.now = v; return turned(v)

static func _between(v: float, w: Dictionary, c: int) -> float:
	if w.min[c] != null: v = maxf(v, w.min[c])
	return minf(v, w.max[c]) if w.max[c] != null else v

# ---- the pole, two bones, stretching ------------------------------------------------------------------------------------
static func _look(way: Vector3, up: Vector3) -> Basis:
	var d := way.normalized(); var s := d.cross(up)
	if s.length_squared() < 1e-14 * up.length_squared(): return Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	s = s.normalized(); return Basis(s, s.cross(d), -d)

## Turns the chain as it is so that its end looks to the goal and the X axis of its first bone (turned by `angle`) to the pole.
static func _to_pole(p: PackedVector3Array, r: Array[Basis], goal: Vector3, pole: Vector3, angle: float) -> void:
	var n := r.size(); var a := _look(p[n] - p[0], r[0].x * cos(angle) + r[0].z * sin(angle)); var b := _look(goal - p[0], pole - p[0])
	if a.x == Vector3.ZERO or b.x == Vector3.ZERO or goal.distance_to(p[0]) < 1e-9: return       # the pole lies on the line to the goal: it says nothing
	var t := b * a.transposed()
	for k in n: r[k] = t * r[k]
	for k in range(1, n + 1): p[k] = p[0] + t * (p[k] - p[0])

static func _cosines(p: PackedVector3Array, r: Array[Basis], goal: Vector3) -> void:
	var a := p[1] - p[0]; var b := p[2] - p[1]; var la := a.length(); var lb := b.length(); var d := clampf(goal.distance_to(p[0]), absf(la - lb), la + lb); var n := a.cross(b)
	if n.length() < 1e-6 * la * lb: n = r[1].x - a * r[1].x.dot(a) / (la * la)       # straight: it bends about the second bone's X axis
	n = n.normalized(); var now := atan2(a.cross(b).dot(n), a.dot(b)); var bend := Basis(n, acos(clampf((d * d - la * la - lb * lb) / (2.0 * la * lb), -1.0, 1.0)) - now); r[1] = bend * r[1]; p[2] = p[1] + bend * b
	if goal.distance_to(p[0]) < 1e-9 or p[2].distance_to(p[0]) < 1e-9: return
	var f := (p[2] - p[0]).normalized(); var g := (goal - p[0]).normalized(); var turn := Basis(Frames.between(f, g, n))
	for k in 2: r[k] = turn * r[k]
	for k in [1, 2]: p[k] = p[0] + turn * (p[k] - p[0])

## Bones with "stretch" grow along themselves, by as much of what is missing as they are willing to.
static func _stretched(p: PackedVector3Array, r: Array[Basis], joints: Array[Dictionary], goal: Vector3, from: PackedVector3Array) -> void:
	var n := r.size(); var miss := goal - p[n]
	if miss.length() < 1e-5: return
	var sum := 0.0
	for k in n: if joints[k].stretch > 0.0: sum += maxf(0.0, (p[k + 1] - p[k]).normalized().dot(miss.normalized())) * joints[k].stretch * from[k].distance_to(from[k + 1])
	if sum <= 1e-9: return
	var moved := Vector3.ZERO
	for k in n:
		var way := p[k + 1] - p[k]; var l := way.length(); var f: float = maxf(0.0, way.normalized().dot(miss.normalized())) * joints[k].stretch * l / sum if joints[k].stretch > 0.0 else 0.0
		moved += way / l * f * miss.length(); p[k + 1] += moved
