extends RefCounted
## Turning, mixing and laying frames along a path: shared by the constraints, the layers and the posing tools. License: AGPL-3.0-or-later (godot_clay).

const Posed := preload("res://addons/godot_clay/rig/pose.gd")

static func whole(p: Vector3, q: Quaternion, z: Vector3) -> Transform3D: return Transform3D(Basis(q) * Basis.from_scale(z), p)

## An axis by its name, "-x" the other way.
static func side(b: Basis, axis: String) -> Vector3: var v := b["xyz".find(axis.right(1))]; return -v if axis.begins_with("-") else v

## Are its axes not square to each other?
static func slants(b: Basis) -> bool: var x := b.x.normalized(); var y := b.y.normalized(); var z := b.z.normalized(); return maxf(absf(x.dot(y)), maxf(absf(y.dot(z)), absf(z.dot(x)))) > 1e-4

## The shortest turn from a to b (length 1 both); straight back it goes about `about`, so that it does not jump from one side to another.
## (Godot's own Quaternion(from, to) turns nothing when the two are only some hundredths of a degree apart: 0.3 mm at the end of an arm.)
static func between(a: Vector3, b: Vector3, about: Vector3) -> Quaternion:
	if a.dot(b) < -0.9999999: return Quaternion((about - a * about.dot(a)).normalized(), PI)
	var c := a.cross(b); return Quaternion(c.x, c.y, c.z, 1.0 + a.dot(b)).normalized()

## A frame whose axis `track` looks along `way` and whose axis `up` leans to `above` as far as it can.
static func facing(way: Vector3, above: Vector3, track: String, up: String, was: Basis) -> Basis:
	var a := way.normalized(); var u := above - a * above.dot(a); var i := "xyz".find(track.right(1)); var j := "xyz".find(up.right(1))
	if u.length_squared() < 1e-12 * above.length_squared(): u = side(was, up); u -= a * u.dot(a)
	if j == i: j = (i + 1) % 3
	if u.length_squared() < 1e-14: u = a.cross(Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP)
	u = u.normalized() * (-1.0 if up.begins_with("-") else 1.0); a *= -1.0 if track.begins_with("-") else 1.0
	var b := Basis(); b[i] = a; b[j] = u; var k := 3 - i - j; b[k] = b[(k + 1) % 3].cross(b[(k + 2) % 3]); return b

# ---- partly ---------------------------------------------------------------------------------------------------------
## From a to b: the place straight, the turn along the shortest way, sizes and slants straight.
static func mixed(a: Transform3D, b: Transform3D, share: float) -> Transform3D:
	if share >= 1.0: return b
	if share <= 0.0: return a
	var p := polar(a.basis); var q := polar(b.basis); var form := Basis(); var turn := Basis(p[0].get_rotation_quaternion().slerp(q[0].get_rotation_quaternion(), share))
	for k in 3: form[k] = (p[1][k] as Vector3).lerp(q[1][k], share)
	return Transform3D(turn * form, a.origin.lerp(b.origin, share))

## [the turn nearest to a frame, what is left over: sizes and slants].
static func polar(b: Basis) -> Array:
	var u := b
	if absf(b.determinant()) < 1e-18: return [Basis(Posed.turn_of(b)), Basis.from_scale(Posed.size_of(b))]
	for step in 40:
		var other := u.inverse().transposed(); var g := pow(maxf(1e-30, _span(other) / _span(u)), 0.25) if step < 4 else 1.0; var next := Basis()
		for k in 3: next[k] = (u[k] * g + other[k] / g) * 0.5
		var off := (next.x - u.x).length() + (next.y - u.y).length() + (next.z - u.z).length(); u = next
		if off < 1e-7: break
	if u.determinant() < 0.0: for k in 3: u[k] = -u[k]
	return [u, u.transposed() * b]

static func _span(b: Basis) -> float: return b.x.length_squared() + b.y.length_squared() + b.z.length_squared()

# ---- paths ----------------------------------------------------------------------------------------------------------
## The point and the direction at a share of a path's length: [point, direction]. Beyond the ends it goes straight on.
static func along(path: PackedVector3Array, share: float) -> Array:
	var all := 0.0; for i in path.size() - 1: all += path[i].distance_to(path[i + 1])
	var left := share * all; var n := path.size()
	for i in n - 1:
		var l := path[i].distance_to(path[i + 1])
		if (left <= l or i == n - 2) and l > 0.0: var d := (path[i + 1] - path[i]) / l; return [path[i] + d * left, i, clampf(left / l, 0.0, 1.0)]
		left -= l
	return [path[-1], n - 2, 1.0]

## Directions at the points of a path, and frames carried along it by the shortest turn from point to point, starting with `above`.
static func path_frame(path: PackedVector3Array, share: float, forward: String, up: String, above: Vector3, follow: bool) -> Transform3D:
	var at := along(path, share)
	if not follow: return Transform3D(Basis(), at[0])
	var got: Array[Basis] = []; var before := Vector3.ZERO
	for i: int in at[1] + 2:
		var way := Vector3.ZERO
		if i > 0: way += (path[i] - path[i - 1]).normalized()
		if i < path.size() - 1: way += (path[i + 1] - path[i]).normalized()
		way = way.normalized(); got.append(facing(way, above, forward, up, Basis()) if i == 0 else Basis(between(before, way, got[-1].x)) * got[-1]); before = way
	return Transform3D(Basis(got[at[1]].get_rotation_quaternion().slerp(got[at[1] + 1].get_rotation_quaternion(), at[2])), at[0])
