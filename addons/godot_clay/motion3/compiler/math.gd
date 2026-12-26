extends RefCounted
## Vector and rotation helpers of the motion3 compiler. Ported from CozyClay 3.3.10 src/motion3/compiler/math.js
## (AGPL-3.0-or-later). The original's row-major matrices acting on column vectors are Basis here: R v = basis * v.
## Vector3 is 32 bit, so what cancels to 1e-17 there leaves about 1e-8 here: EPS replaces the original's 1e-12 and 1e-9.

const EPS := 1e-7

static func norm(a: Vector3) -> Vector3:
	var l := a.length()
	return a / l if l > EPS else Vector3.ZERO

static func rx(d: float) -> Basis:
	var c := cos(deg_to_rad(d)); var s := sin(deg_to_rad(d))
	return Basis(Vector3(1, 0, 0), Vector3(0, c, s), Vector3(0, -s, c))

static func ry(d: float) -> Basis:
	var c := cos(deg_to_rad(d)); var s := sin(deg_to_rad(d))
	return Basis(Vector3(c, 0, -s), Vector3(0, 1, 0), Vector3(s, 0, c))

static func rz(d: float) -> Basis:
	var c := cos(deg_to_rad(d)); var s := sin(deg_to_rad(d))
	return Basis(Vector3(c, s, 0), Vector3(-s, c, 0), Vector3(0, 0, 1))

## Rotation by d degrees about axis ax (Rodrigues); a zero axis gives cos(d) on the diagonal, as the original does.
static func axis_rot(ax: Vector3, d: float) -> Basis:
	var n := norm(ax); var x := n.x; var y := n.y; var z := n.z
	var c := cos(deg_to_rad(d)); var s := sin(deg_to_rad(d)); var k := 1.0 - c
	return Basis(Vector3(c + x * x * k, y * x * k + z * s, z * x * k - y * s),
		Vector3(x * y * k - z * s, c + y * y * k, z * y * k + x * s),
		Vector3(x * z * k + y * s, y * z * k - x * s, c + z * z * k))

## The unit part of v across unit direction u, ZERO when v runs along u. What is left of a parallel v is rounding (1e-17 in
## the original, about 1e-7 here), so less than 2e-6 of v counts as none.
static func across(v: Vector3, u: Vector3) -> Vector3:
	var b := v - u * v.dot(u); var l := b.length()
	return b / l if l > 2e-6 * v.length() and l > EPS else Vector3.ZERO

## Orthonormal frame whose first column is d and second lies toward p.
static func frame(d: Vector3, p: Vector3) -> Basis:
	var a := norm(d); var b := across(p, a)
	if b == Vector3.ZERO: b = across(Vector3.UP, a)
	if b == Vector3.ZERO: b = across(Vector3.RIGHT, a)
	return Basis(a, b, a.cross(b))

## Rotation taking frame (d0, p0) onto frame (d1, p1).
static func align(d0: Vector3, p0: Vector3, d1: Vector3, p1: Vector3) -> Basis:
	return frame(d1, p1) * frame(d0, p0).transposed()

static func quat_from_mat(r: Basis) -> Quaternion:
	var m00: float = r.x.x; var m11: float = r.y.y; var m22: float = r.z.z; var tr := m00 + m11 + m22
	var x: float; var y: float; var z: float; var w: float; var s: float
	if tr > 0.0:
		s = 0.5 / sqrt(tr + 1.0); w = 0.25 / s; x = (r.y.z - r.z.y) * s; y = (r.z.x - r.x.z) * s; z = (r.x.y - r.y.x) * s
	elif m00 > m11 and m00 > m22:
		s = 2.0 * sqrt(1.0 + m00 - m11 - m22); w = (r.y.z - r.z.y) / s; x = 0.25 * s; y = (r.y.x + r.x.y) / s; z = (r.z.x + r.x.z) / s
	elif m11 > m22:
		s = 2.0 * sqrt(1.0 + m11 - m00 - m22); w = (r.z.x - r.x.z) / s; x = (r.y.x + r.x.y) / s; y = 0.25 * s; z = (r.z.y + r.y.z) / s
	else:
		s = 2.0 * sqrt(1.0 + m22 - m00 - m11); w = (r.x.y - r.y.x) / s; x = (r.z.x + r.x.z) / s; y = (r.z.y + r.y.z) / s; z = 0.25 * s
	var l := sqrt(x * x + y * y + z * z + w * w)
	return Quaternion(x / l, y / l, z / l, w / l)

static func mat_from_quat(q: Quaternion) -> Basis:
	var x: float = q.x; var y: float = q.y; var z: float = q.z; var w: float = q.w
	return Basis(Vector3(1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w)),
		Vector3(2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w)),
		Vector3(2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y)))

## Angle in degrees between two directions, 90 when one is zero (by atan2: acos loses 0.02 deg near 0 and 180 in 32 bits).
static func angle(a: Vector3, b: Vector3) -> float:
	var p := norm(a); var q := norm(b)
	return 90.0 if p == Vector3.ZERO or q == Vector3.ZERO else rad_to_deg(atan2(p.cross(q).length(), p.dot(q)))

static func v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
