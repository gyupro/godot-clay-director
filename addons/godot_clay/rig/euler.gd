extends RefCounted
## Turns as three angles in degrees, about x, y and z, in the order they are written: "xyz" turns about x first, then y, then z, all about the axes of the
## space, as in Blender. License: AGPL-3.0-or-later (godot_clay).

const ORDERS := {"xyz": EULER_ORDER_ZYX, "xzy": EULER_ORDER_YZX, "yxz": EULER_ORDER_ZXY, "yzx": EULER_ORDER_XZY, "zxy": EULER_ORDER_YXZ, "zyx": EULER_ORDER_XYZ}

static func to(e: Vector3, order := "xyz") -> Quaternion:
	var q := Quaternion.IDENTITY
	for k in order: var a := "xyz".find(k); var v := Vector3.ZERO; v[a] = 1.0; q = Quaternion(v, deg_to_rad(e[a])) * q
	return q

## Of the two ways to say a turn the one with less in it; `near`: the one nearest to these angles, whole turns counted.
static func of(q: Quaternion, order := "xyz", near: Variant = null) -> Vector3:
	var e := Basis(q).get_euler(ORDERS[order]) * (180.0 / PI); var mid := "xyz".find(order[1]); var o := Vector3.ZERO
	for k in 3: o[k] = _less(180.0 - e[k] if k == mid else e[k] + 180.0)
	if near != null:
		for k in 3: e[k] += roundf((near[k] - e[k]) / 360.0) * 360.0; o[k] += roundf((near[k] - o[k]) / 360.0) * 360.0
		return o if (o - near).abs().dot(Vector3.ONE) < (e - near).abs().dot(Vector3.ONE) else e
	return o if o.abs().dot(Vector3.ONE) < e.abs().dot(Vector3.ONE) else e

static func _less(a: float) -> float: return a - 360.0 * ceilf((a - 180.0) / 360.0)
