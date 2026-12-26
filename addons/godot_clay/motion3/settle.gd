extends RefCounted
## How a falling object comes to rest: through the air on a parabola at its spin, onto its lowest point, then rolling over its
## edges onto a stable face. Ported from CozyClay 3.3.10 src/motion3/settle.js (AGPL-3.0-or-later). Closed form.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Flight := preload("res://addons/godot_clay/motion3/flight.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const G := 9.8
const TIP := 0.3                  # the share of the drop height a landing spends tipping over an edge
const LOWER := 0.2
const FLAT := 0.5
const PRECARIOUS := 15.0
const MIN_SPIN := 1.0
const MAX_SPIN := 6.0 * PI
const MAX_STEPS := 3
const TIE := 1e-6                 # costs this close are equal (the original's 1e-9 in 64 bits)
const AXES: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]

static func corners(box: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array(); var h: Vector3 = box.half; var r: Basis = box.R
	for x in [-1, 1]: for y in [0, 2]: for z in [-1, 1]: out.append(box.pos + r * Vector3(x * h.x, y * h.y, z * h.z))
	return out

## The box around the parts in their root's frame and its volume-weighted centre.
class Shape extends RefCounted:
	var com: Vector3; var lo: Vector3; var hi: Vector3
	func corner_points() -> PackedVector3Array:
		var out := PackedVector3Array()
		for i in 8: out.append(Vector3(hi.x if i & 1 else lo.x, hi.y if i & 2 else lo.y, hi.z if i & 4 else lo.z))
		return out
	func world(pose: Dictionary, p: Vector3) -> Vector3: return pose.pos + pose.R * p
	func lowest(pose: Dictionary) -> float:
		var y := INF
		for p in corner_points(): y = minf(y, world(pose, p).y)
		return y
	## The pose moved up or down so its lowest corner sits on the support.
	func snap(pose: Dictionary, top: float) -> Dictionary: return {"pos": pose.pos + Vector3(0, top - lowest(pose), 0), "R": pose.R}
	func face(k: int) -> float: return hi[k >> 1] if AXES[k][k >> 1] > 0 else lo[k >> 1]
	func height_on(k: int) -> float: return absf(face(k) - com[k >> 1])

## Of part boxes {pos, R, half} given in the root frame; null without volume.
static func shape_of(boxes: Array) -> Shape:
	var vol := 0.0; var c := Vector3.ZERO; var out: Shape = null
	for b: Dictionary in boxes:
		var v: float = b.half.x * b.half.y * b.half.z
		if v <= 1e-12: continue
		if out == null: out = Shape.new(); out.lo = Vector3.INF; out.hi = -Vector3.INF
		vol += v; c += (b.pos + b.R * Vector3(0, b.half.y, 0)) * v
		for p in corners(b): out.lo = out.lo.min(p); out.hi = out.hi.max(p)
	if out: out.com = c / vol
	return out

static func _about(pose: Dictionary, pivot: Vector3, q: Basis) -> Dictionary: return {"pos": pivot + q * (pose.pos - pivot), "R": q * pose.R}

## The spin (rad/s about a world axis) that takes rotation a to b in one frame.
static func spin_of(a: Basis, b: Basis, fps: float) -> Vector3:
	var d := b * a.transposed(); var turn := acos(clampf((d.x.x + d.y.y + d.z.z - 1.0) / 2.0, -1.0, 1.0))
	if turn * fps < MIN_SPIN: return Vector3.ZERO
	return M.norm(Vector3(d.y.z - d.z.y, d.z.x - d.x.z, d.x.y - d.y.x)) * minf(MAX_SPIN, turn * fps)

## The fall through the air onto the support top: tl seconds, at(t).
class Air extends RefCounted:
	var s: Shape; var spin: Vector3; var v0: Vector3; var r0: Basis; var com0: Vector3; var tl := 0.0
	func at(t: float) -> Dictionary:
		var r := M.axis_rot(spin, rad_to_deg(spin.length() * t)) * r0 if spin.length() > 0 else r0
		return {"pos": com0 + Vector3(v0.x * t, v0.y * t - 0.5 * G * t * t, v0.z * t) - r * s.com, "R": r}

static func air_path(s: Shape, start: Dictionary, spin: Vector3, top: float, fps: float, v0 := Vector3.ZERO) -> Air:
	var air := Air.new(); air.s = s; air.spin = spin; air.v0 = v0; air.r0 = start.R; air.com0 = s.world(start, s.com)
	var h := maxf(0.0, s.lowest(start) - top)
	if spin.length() == 0: air.tl = Flight.flight_time(h, v0.y, G); return air
	# spinning: the first sub-frame step whose lowest corner reaches the top, then halved down to the touch
	var dt := 1.0 / (fps * 8.0); var cap := Flight.flight_time(h + (s.hi - s.lo).length(), v0.y, G) + dt; var a := 0.0; var b := dt
	while b < cap and s.lowest(air.at(b)) > top: a = b; b += dt
	for i in 24:
		if b - a <= 1e-7: break
		var mid := (a + b) / 2.0
		if s.lowest(air.at(mid)) > top: a = mid
		else: b = mid
	air.tl = b
	return air

static func _deg(x: float, y: float) -> float: return rad_to_deg(atan2(x, y))
static func _tilt(pose: Dictionary, k: int) -> float: return rad_to_deg(acos(clampf(-(pose.R * AXES[k]).y, -1.0, 1.0)))

static func _push(s: Shape, path: Dictionary, top: float, pivot: Vector3, axis: Vector3, angle: float) -> void:
	var height := s.world(path.rest, s.com).y - top; var t := 0.12 + 0.9 * sqrt(maxf(height, 1e-4) / G) * sqrt(angle / 90.0)
	path.steps.append({"from": path.rest, "pivot": pivot, "axis": axis, "angle": angle, "time": t})
	path.rest = s.snap(_about(path.rest, pivot, M.axis_rot(axis, angle)), top); path.time += t

static func _mean(points: Array) -> Vector3:
	var c := Vector3.ZERO
	for p: Vector3 in points: c += p
	return c / points.size()

## From the pose it lands in, how it rolls to rest with `energy` (m of drop) to tip over edges: {steps, rest, time}.
static func settle_path(s: Shape, impact: Dictionary, top: float, energy: float, lean := Vector3.ZERO) -> Dictionary:
	var path := {"steps": [], "rest": s.snap(impact, top), "time": 0.0}; var k := 0
	for j in 6: if -(path.rest.R * AXES[j]).y > -(path.rest.R * AXES[k]).y: k = j
	var tilt := _tilt(path.rest, k)
	var on := func() -> Array: return Array(s.corner_points()).map(func(p: Vector3) -> Vector3: return s.world(path.rest, p)).filter(func(p: Vector3) -> bool: return p.y <= top + 1e-4)
	if tilt > FLAT:
		var side := 2 if k < 2 else 0
		for j in 6: if j >> 1 != k >> 1 and _tilt(path.rest, j) < _tilt(path.rest, side): side = j
		if tilt > _deg(s.height_on(side), s.height_on(k)): k = side
		_push(s, path, top, _mean(on.call()), M.norm((path.rest.R * AXES[k]).cross(Vector3.DOWN)), _tilt(path.rest, k))
	var left := energy if tilt > FLAT or lean.length() > 0 else 0.0
	for i in MAX_STEPS:
		var com := s.world(path.rest, s.com); var ck := com.y - top; var best := {}
		for j in 6:
			if j >> 1 == k >> 1: continue
			var out: Vector3 = path.rest.R * AXES[j]; var e := s.com; e[k >> 1] = s.face(k); e[j >> 1] = s.face(j)
			var edge := s.world(path.rest, e); var w := -(com - edge).dot(out)
			if not (w < 0 or s.height_on(j) < ck * (1.0 - LOWER)): continue
			var cost := 0.0 if w < 0 or _deg(w, ck) < PRECARIOUS else sqrt(ck * ck + w * w) - ck; var side := out.dot(lean)
			if best.is_empty() or cost < best.cost - TIE or (absf(cost - best.cost) <= TIE and side > best.side): best = {"j": j, "out": out, "edge": edge, "cost": cost, "side": side}
		if best.is_empty() or best.cost > left: break
		left -= best.cost
		var touching: Array = on.call().filter(func(p: Vector3) -> bool: return (p - best.edge).dot(best.out) >= -1e-4)
		_push(s, path, top, _mean(touching) if touching.size() else Vector3(best.edge.x, top, best.edge.z), M.norm(best.out.cross(Vector3.DOWN)), 90.0)
		k = best.j
	return path

## The pose u seconds after it landed: each step rolls about its pivot, accelerating like a fall.
static func settled_at(path: Dictionary, u: float) -> Dictionary:
	for st: Dictionary in path.steps:
		if u < st.time: var x: float = u / st.time; return _about(st.from, st.pivot, M.axis_rot(st.axis, st.angle * x * x))
		u -= st.time
	return path.rest

## The energy (m of drop) a spin adds.
static func spin_energy(s: Shape, spin: Vector3) -> float: return spin.length_squared() * (s.hi - s.lo).length_squared() / (24.0 * G)
