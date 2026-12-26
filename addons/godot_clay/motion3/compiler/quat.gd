extends RefCounted
## Quaternion helpers for held-object keys and the hand-from-object solve. Ported from CozyClay 3.3.10
## src/motion3/compiler/quat.js (AGPL-3.0-or-later). A rotation vector is axis * radians; a product is Godot's own a * b.

static func qnorm(q: Quaternion) -> Quaternion:
	var l := q.length()
	return Quaternion(q.x / l, q.y / l, q.z / l, q.w / l) if l > 1e-12 else Quaternion()

static func qconj(q: Quaternion) -> Quaternion: return Quaternion(-q.x, -q.y, -q.z, q.w)

## Rotation vector of unit q, the short way round.
static func qlog(q: Quaternion) -> Vector3:
	var v := Vector3(q.x, q.y, q.z); var w: float = q.w
	if w < 0.0: v = -v; w = -w
	var s := v.length()
	return v * 2.0 if s < 1e-9 else v * (2.0 * atan2(s, w) / s)

static func qexp(v: Vector3) -> Quaternion:
	var a := v.length()
	if a < 1e-9: return qnorm(Quaternion(v.x / 2, v.y / 2, v.z / 2, 1))
	var s := sin(a / 2.0) / a
	return Quaternion(v.x * s, v.y * s, v.z * s, cos(a / 2.0))

static func qrot(q: Quaternion, v: Vector3) -> Vector3:
	var r := q * Quaternion(v.x, v.y, v.z, 0) * qconj(q)
	return Vector3(r.x, r.y, r.z)

## The shortest turn taking unit direction a onto unit direction b.
static func arc_quat(a: Vector3, b: Vector3) -> Quaternion:
	var w := 1.0 + a.dot(b)
	if w > 1e-6: var c := a.cross(b); return qnorm(Quaternion(c.x, c.y, c.z, w))
	var n := (Vector3(0, a.z, -a.y) if absf(a.x) < 0.9 else Vector3(-a.z, 0, a.x)).normalized()
	return Quaternion(n.x, n.y, n.z, 0)

static func axis_quat(u: Vector3, deg: float) -> Quaternion:
	var h := deg_to_rad(deg) / 2.0; var s := sin(h)
	return Quaternion(u.x * s, u.y * s, u.z * s, cos(h))

static func slerp_q(a: Quaternion, b: Quaternion, t: float) -> Quaternion: return a * qexp(qlog(qconj(a) * b) * t)
