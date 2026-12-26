extends RefCounted
## Takes the tremble out of a measured take: what lies within a millimetre (or a tenth of a degree) of the smooth course goes, what is larger stays as it was. Nothing is cut off:
## a value x at distance d from its smoothed self s becomes s + (x - s) * d^2 / (d^2 + least^2): at five times the least size 96 of 100 parts stay, so a real move keeps its size, shape and moment.   AGPL-3.0-or-later
##   Calm.run(sk, out, n)   out = {hips: PackedVector3Array, quats: PackedFloat32Array (x y z w, joints in a row), P}: P is worked out anew
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")

## least_mm and least_deg: the size that is halved; wide: the smoothing's sigma in frames
static func run(sk: Sk, out: Dictionary, n: int, scale := 1.0, least_mm := 1.5, least_deg := 0.22, wide := 3.0) -> void:
	if n < 5: return
	var r := int(ceilf(wide * 2.5)); var g := PackedFloat64Array()
	for i in r + 1: g.append(exp(-0.5 * i * i / (wide * wide)))
	var nj := sk.names.size(); var hips: PackedVector3Array = out.hips.duplicate(); var least := least_mm * 0.001 / scale
	for i in n:
		var s := Vector3.ZERO; var w := 0.0; var a := mini(r, mini(i, n - 1 - i))          # as far to one side as to the other: a steady move stays where it is
		for k in range(-a, a + 1): s += out.hips[i + k] * g[absi(k)]; w += g[absi(k)]
		s /= w; var d: Vector3 = out.hips[i] - s; hips[i] = s + d * (d.length_squared() / (d.length_squared() + least * least))
	var q: PackedFloat32Array = out.quats; var made := q.duplicate(); var lim := deg_to_rad(least_deg)
	for j in nj:
		for i in n:
			var o := (i * nj + j) * 4; var x := Vector4(q[o], q[o + 1], q[o + 2], q[o + 3]); var s := Vector4.ZERO; var a := mini(r, mini(i, n - 1 - i))
			for k in range(-a, a + 1): var p := ((i + k) * nj + j) * 4; var y := Vector4(q[p], q[p + 1], q[p + 2], q[p + 3]); s += y * (g[absi(k)] * (1.0 if y.dot(x) >= 0.0 else -1.0))
			var qs := Quaternion(s.x, s.y, s.z, s.w).normalized(); var qx := Quaternion(x.x, x.y, x.z, x.w).normalized(); var d := qs.angle_to(qx); var m := qs.slerp(qx, d * d / (d * d + lim * lim))
			made[o] = m.x; made[o + 1] = m.y; made[o + 2] = m.z; made[o + 3] = m.w
	out.hips = hips; out.quats = made; var P := PackedVector3Array()
	for i in n:
		var l: Array[Quaternion] = []
		for j in nj: var o := (i * nj + j) * 4; l.append(Quaternion(made[o], made[o + 1], made[o + 2], made[o + 3]).normalized())
		P.append_array(sk.fk(l, hips[i]).P)
	out.P = P
