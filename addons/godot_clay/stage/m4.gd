extends RefCounted
## Turns and 4x4 matrices in 64-bit numbers, as three.js 0.187 (MIT) computes them: the records of a scene hold angles and places to nine decimals,
## which Godot's own 32-bit vectors do not keep. A matrix is 16 numbers, column after column; a quaternion [x, y, z, w]; angles of a record are degrees, order XYZ.
## Also the matrix arithmetic of src/sculpt-matrix.js (CozyClay 3.3.10).   License: AGPL-3.0-or-later (godot_clay).
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const DEG := PI / 180.0
const IDENTITY: Array = [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0]

# ------------------------------------------------------------ quaternions ---

## Quaternion.setFromEuler for angles in radians, order XYZ.
static func quat_euler(x: float, y: float, z: float) -> Array:
	var c1 := V64.cs(x / 2.0); var c2 := V64.cs(y / 2.0); var c3 := V64.cs(z / 2.0); var s1 := V64.sn(x / 2.0); var s2 := V64.sn(y / 2.0); var s3 := V64.sn(z / 2.0)
	return [s1 * c2 * c3 + c1 * s2 * s3, c1 * s2 * c3 - s1 * c2 * s3, c1 * c2 * s3 + s1 * s2 * c3, c1 * c2 * c3 - s1 * s2 * s3]
## The same for order YXZ: a yaw in the world, a pitch about the body's own side, a roll about its own front.
static func quat_yxz(x: float, y: float, z: float) -> Array:
	var c1 := V64.cs(x / 2.0); var c2 := V64.cs(y / 2.0); var c3 := V64.cs(z / 2.0); var s1 := V64.sn(x / 2.0); var s2 := V64.sn(y / 2.0); var s3 := V64.sn(z / 2.0)
	return [s1 * c2 * c3 + c1 * s2 * s3, c1 * s2 * c3 - s1 * c2 * s3, c1 * c2 * s3 - s1 * s2 * c3, c1 * c2 * c3 + s1 * s2 * s3]
static func quat_mul(a: Array, b: Array) -> Array:
	return [a[0] * b[3] + a[3] * b[0] + a[1] * b[2] - a[2] * b[1], a[1] * b[3] + a[3] * b[1] + a[2] * b[0] - a[0] * b[2], a[2] * b[3] + a[3] * b[2] + a[0] * b[1] - a[1] * b[0], a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2]]
static func quat_inv(q: Array) -> Array: return [-q[0], -q[1], -q[2], q[3]]
static func quat_unit(q: Array) -> Array:
	var l := sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
	return [0.0, 0.0, 0.0, 1.0] if l == 0.0 else [q[0] / l, q[1] / l, q[2] / l, q[3] / l]
## The turn by `angle` (radians) about a unit axis.
static func quat_axis(axis: Array, angle: float) -> Array: var s := V64.sn(angle / 2.0); return [axis[0] * s, axis[1] * s, axis[2] * s, V64.cs(angle / 2.0)]
## The least turn that takes one unit direction to another.
static func quat_between(a: Array, b: Array) -> Array:
	var r: float = V64.dot(a, b) + 1.0
	if r < 1e-8: return quat_unit([-a[1], a[0], 0.0, 0.0] if absf(a[0]) > absf(a[2]) else [0.0, -a[2], a[1], 0.0])
	return quat_unit([a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0], r])
static func quat_turn(q: Array, v: Array) -> Array:
	var tx: float = 2.0 * (q[1] * v[2] - q[2] * v[1]); var ty: float = 2.0 * (q[2] * v[0] - q[0] * v[2]); var tz: float = 2.0 * (q[0] * v[1] - q[1] * v[0])
	return [v[0] + q[3] * tx + q[1] * tz - q[2] * ty, v[1] + q[3] * ty + q[2] * tx - q[0] * tz, v[2] + q[3] * tz + q[0] * ty - q[1] * tx]
static func quat_of(m: Array) -> Array:
	var a: float = m[0]; var b: float = m[5]; var c: float = m[10]; var t := a + b + c
	if t > 0.0: var s := 0.5 / sqrt(t + 1.0); return [(m[6] - m[9]) * s, (m[8] - m[2]) * s, (m[1] - m[4]) * s, 0.25 / s]
	if a > b and a > c: var s := 2.0 * sqrt(1.0 + a - b - c); return [0.25 * s, (m[4] + m[1]) / s, (m[8] + m[2]) / s, (m[6] - m[9]) / s]
	if b > c: var s := 2.0 * sqrt(1.0 + b - a - c); return [(m[4] + m[1]) / s, 0.25 * s, (m[9] + m[6]) / s, (m[8] - m[2]) / s]
	var s := 2.0 * sqrt(1.0 + c - a - b); return [(m[8] + m[2]) / s, (m[9] + m[6]) / s, 0.25 * s, (m[1] - m[4]) / s]
## Euler.setFromRotationMatrix, order XYZ, radians.
static func euler_of(m: Array) -> Array:
	var s: float = m[8]; var y := asin(clampf(s, -1.0, 1.0))
	return [V64.at2(-m[9], m[10]), y, V64.at2(-m[4], m[0])] if absf(s) < 0.9999999 else [V64.at2(m[6], m[5]), y, 0.0]
static func euler_quat(q: Array) -> Array: return euler_of(compose([0.0, 0.0, 0.0], q, [1.0, 1.0, 1.0]))

# --------------------------------------------------------------- matrices ---

static func compose(p: Array, q: Array, s: Array) -> Array:
	var x: float = q[0]; var y: float = q[1]; var z: float = q[2]; var w: float = q[3]; var x2 := x + x; var y2 := y + y; var z2 := z + z
	var xx := x * x2; var xy := x * y2; var xz := x * z2; var yy := y * y2; var yz := y * z2; var zz := z * z2; var wx := w * x2; var wy := w * y2; var wz := w * z2
	return [(1.0 - (yy + zz)) * s[0], (xy + wz) * s[0], (xz - wy) * s[0], 0.0, (xy - wz) * s[1], (1.0 - (xx + zz)) * s[1], (yz + wx) * s[1], 0.0,
		(xz + wy) * s[2], (yz - wx) * s[2], (1.0 - (xx + yy)) * s[2], 0.0, float(p[0]), float(p[1]), float(p[2]), 1.0]
## [place, turn, size] of a matrix; one size is negative where it mirrors.
static func decompose(m: Array) -> Array:
	var p := [m[12], m[13], m[14]]; var d := det(m)
	if d == 0.0: return [p, [0.0, 0.0, 0.0, 1.0], [1.0, 1.0, 1.0]]
	var sx: float = V64.ln([m[0], m[1], m[2]]); var sy: float = V64.ln([m[4], m[5], m[6]]); var sz: float = V64.ln([m[8], m[9], m[10]])
	if d < 0.0: sx = -sx
	var r: Array = m.duplicate(); var ix := 1.0 / sx; var iy := 1.0 / sy; var iz := 1.0 / sz
	for k in 3: r[k] *= ix; r[4 + k] *= iy; r[8 + k] *= iz
	return [p, quat_of(r), [sx, sy, sz]]
static func det(m: Array) -> float: return m[0] * (m[5] * m[10] - m[9] * m[6]) - m[4] * (m[1] * m[10] - m[9] * m[2]) + m[8] * (m[1] * m[6] - m[5] * m[2])
static func mul(m: Array, n: Array) -> Array:
	var out := []; out.resize(16)
	for c in 4:
		var a: float = n[c * 4]; var b: float = n[c * 4 + 1]; var g: float = n[c * 4 + 2]; var h: float = n[c * 4 + 3]
		for r in 4: out[c * 4 + r] = m[r] * a + m[4 + r] * b + m[8 + r] * g + m[12 + r] * h
	return out
static func at(m: Array, p: Array) -> Array: return [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13], m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]]
## A direction through the matrix, neither moved nor made a unit.
static func along(m: Array, v: Array) -> Array: return [m[0] * v[0] + m[4] * v[1] + m[8] * v[2], m[1] * v[0] + m[5] * v[1] + m[9] * v[2], m[2] * v[0] + m[6] * v[1] + m[10] * v[2]]
## The inverse of a matrix whose last row is 0 0 0 1; all zeros where it has none, as three answers. The sums are in three's order: a half turn then reads as
## 180 or -180 as it does there.
static func inverse(m: Array) -> Array:
	var a1: float = m[0] * m[5] - m[1] * m[4]; var a2: float = m[0] * m[6] - m[2] * m[4]; var a4: float = m[1] * m[6] - m[2] * m[5]
	var b1: float = m[8] * m[13] - m[9] * m[12]; var b2: float = m[8] * m[14] - m[10] * m[12]; var b4: float = m[9] * m[14] - m[10] * m[13]
	var d: float = a1 * m[10] - a2 * m[9] + a4 * m[8]
	if d == 0.0: var none := []; none.resize(16); none.fill(0.0); return none
	var k := 1.0 / d
	return [(m[5] * m[10] - m[6] * m[9]) * k, (m[2] * m[9] - m[1] * m[10]) * k, a4 * k, 0.0, (m[6] * m[8] - m[4] * m[10]) * k, (m[0] * m[10] - m[2] * m[8]) * k, -a2 * k, 0.0, (m[4] * m[9] - m[5] * m[8]) * k, (m[1] * m[8] - m[0] * m[9]) * k, a1 * k, 0.0,
		(m[5] * b2 - m[4] * b4 - m[6] * b1) * k, (m[0] * b4 - m[1] * b2 + m[2] * b1) * k, (m[13] * a2 - m[12] * a4 - m[14] * a1) * k, 1.0]

## The matrix of a Godot transform and back.
static func from_transform(t: Transform3D) -> Array:
	var b := t.basis; return [b.x.x, b.x.y, b.x.z, 0.0, b.y.x, b.y.y, b.y.z, 0.0, b.z.x, b.z.y, b.z.z, 0.0, t.origin.x, t.origin.y, t.origin.z, 1.0]
static func to_transform(m: Array) -> Transform3D: return Transform3D(Vector3(m[0], m[1], m[2]), Vector3(m[4], m[5], m[6]), Vector3(m[8], m[9], m[10]), Vector3(m[12], m[13], m[14]))

# ---------------------------------------------------- src/sculpt-matrix.js ---

## Place x turn (degrees, XYZ) x one size.
static func place(position: Array, rotation_deg: Array, size := 1.0) -> Array:
	var x: float = rotation_deg[0] * DEG; var y: float = rotation_deg[1] * DEG; var z: float = rotation_deg[2] * DEG
	var a := V64.cs(x); var b := V64.sn(x); var c := V64.cs(y); var d := V64.sn(y); var e := V64.cs(z); var f := V64.sn(z); var ae := a * e; var af := a * f; var be := b * e; var bf := b * f; var s := size
	return [s * c * e, s * (af + be * d), s * (bf - ae * d), 0.0, s * -c * f, s * (ae - bf * d), s * (be + af * d), 0.0, s * d, s * -b * c, s * a * c, 0.0, float(position[0]), float(position[1]), float(position[2]), 1.0]
static func invert_rigid(m: Array) -> Array:
	var out := [m[0], m[4], m[8], 0.0, m[1], m[5], m[9], 0.0, m[2], m[6], m[10], 0.0, 0.0, 0.0, 0.0, 1.0]
	for k in 3: out[12 + k] = -(out[k] * m[12] + out[4 + k] * m[13] + out[8 + k] * m[14])
	return out
## What a transform becomes on the other side of the plane x = 0.
static func reflect_x(m: Array) -> Array:
	var out := m.duplicate()
	for i: int in [1, 2, 3, 4, 8, 12]: out[i] = -out[i]
	return out
