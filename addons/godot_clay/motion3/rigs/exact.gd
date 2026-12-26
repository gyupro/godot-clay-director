extends "res://addons/godot_clay/motion3/v64.gd"
## v64.gd to the last bit of what JavaScript gives (V8): the length of a vector (its Math.hypot adds up scaled squares with a correction), sine, cosine and
## arc cosine (fdlibm, Sun Microsystems 1993, freely usable with this notice). A rig import turns bones that already lie right by the arc cosine of almost 1:
## there one last bit is an angle of 1e-8, and whether a body grid gets one more cell hangs on it. Checked in Node against Math itself on millions of numbers.
## Slower than v64.gd: for what is computed once per rig.   License: AGPL-3.0-or-later (godot_clay).

static func _sum(squares: Array) -> float:
	var most := 0.0; var sum := 0.0; var c := 0.0
	for x: float in squares: most = maxf(most, absf(x))
	if most == 0.0 or not is_finite(most): return most
	for x: float in squares: var n := absf(x) / most; var s := n * n - c; var p := sum + s; c = p - sum - s; sum = p
	return sqrt(sum) * most
static func ln(a: Array) -> float: return _sum(a)
static func hyp(x: float, y: float) -> float: return _sum([x, y])
static func dist(a: Array, b: Array) -> float: return ln(sub(a, b))
static func unit(a: Array) -> Array: var l := ln(a); return [a[0] / l, a[1] / l, a[2] / l] if l > 1e-12 else [0.0, 0.0, 0.0]
static func qunit(q: Array) -> Array: var l := _sum(q); return q.map(func(v: float) -> float: return v / l) if l > 0.0 else q

static func _hi(x: float) -> int: var b := PackedByteArray(); b.resize(8); b.encode_double(0, x); return b.decode_u32(4)
static func _from(high: int) -> float: var b := PackedByteArray(); b.resize(8); b.encode_u32(4, high); return b.decode_double(0)
static func _high(x: float) -> float: return _from(_hi(x))

static func _ksin(x: float, y: float, two: bool) -> float:
	if absf(x) < 7.450580596923828e-9: return x
	var z := x * x; var v := z * x; var r := 8.33333333332248946124e-03 + z * (-1.98412698298579493134e-04 + z * (2.75573137070700676789e-06 + z * (-2.50507602534068634195e-08 + z * 1.58969099521155010221e-10)))
	return x - ((z * (0.5 * y - v * r) - y) - v * -1.66666666666666324348e-01) if two else x + v * (-1.66666666666666324348e-01 + z * r)
static func _kcos(x: float, y: float) -> float:
	var ix := _hi(x) & 0x7fffffff
	if ix < 0x3e400000: return 1.0
	var z := x * x; var r := z * (4.16666666666666019037e-02 + z * (-1.38888888888741095749e-03 + z * (2.48015872894767294178e-05 + z * (-2.75573143513906633035e-07 + z * (2.08757232129817482790e-09 + z * -1.13596475577881948265e-11)))))
	if ix < 0x3FD33333: return 1.0 - (0.5 * z - (z * r - x * y))
	var q := 0.28125 if ix > 0x3fe90000 else _from(ix - 0x00200000); var h := 0.5 * z - q; var a := 1.0 - q; return a - (h - (z * r - x * y))

## x as quarter turns and what is left of them, in two parts: [quarters, y0, y1].
static func _quarters(x: float) -> Array:
	var ix := _hi(x) & 0x7fffffff; var t := absf(x); var n := 0
	if ix <= 0x3fe921fb: return [0, x, 0.0]
	if ix < 0x4002d97c:
		var s := 1.0 if x > 0 else -1.0; var z := x - s * 1.57079632673412561417e+00; var tail := 6.07710050650619224932e-11
		if ix == 0x3ff921fb: z -= s * 6.07710050630396597660e-11; tail = 2.02226624879595063154e-21
		var a := z - s * tail; return [int(s), a, (z - a) - s * tail]
	n = int(t * 6.36619772367581382433e-01 + 0.5); var r := t - n * 1.57079632673412561417e+00; var w := n * 6.07710050650619224932e-11; var y := r - w
	if (ix >> 20) - ((_hi(y) >> 20) & 0x7ff) > 16: var u := r; w = n * 6.07710050630396597660e-11; r = u - w; w = n * 2.02226624879595063154e-21 - ((u - r) - w); y = r - w
	var rest := (r - y) - w; return [n, y, rest] if x >= 0 else [-n, -y, -rest]
static func sine(x: float) -> float:
	var q := _quarters(x)
	match posmod(q[0], 4):
		0: return _ksin(q[1], q[2], q[0] != 0)
		1: return _kcos(q[1], q[2])
		2: return -_ksin(q[1], q[2], true)
	return -_kcos(q[1], q[2])
static func cosine(x: float) -> float:
	var q := _quarters(x)
	match posmod(q[0], 4):
		0: return _kcos(q[1], q[2])
		1: return -_ksin(q[1], q[2], true)
		2: return -_kcos(q[1], q[2])
	return _ksin(q[1], q[2], true)

static func _ratio(z: float) -> float: return (z * (1.66666666666666657415e-01 + z * (-3.25565818622400915405e-01 + z * (2.01212532134862925881e-01 + z * (-4.00555345006794114027e-02 + z * (7.91534994289814532176e-04 + z * 3.47933107596021167570e-05)))))) / (1.0 + z * (-2.40339491173441421878e+00 + z * (2.02094576023350569471e+00 + z * (-6.88283971605453293030e-01 + z * 7.70381505559019352791e-02))))
static func arc_cosine(x: float) -> float:
	var t := absf(x)
	if t >= 1.0: return 0.0 if x > 0 else PI
	if t < 0.5: return 1.57079632679489655800e+00 - (x - (6.12323399573676603587e-17 - x * _ratio(x * x))) if t > 6.938893903907228e-18 else 1.57079632679489655800e+00 + 6.12323399573676603587e-17
	if x < 0: var z := (1.0 + x) * 0.5; var s := sqrt(z); var w := _ratio(z) * s - 6.12323399573676603587e-17; return PI - 2.0 * (s + w)
	var z := (1.0 - x) * 0.5; var s := sqrt(z); var df := _high(s); var c := (z - df * df) / (s + df); var w := _ratio(z) * s + c; return 2.0 * (df + w)

static func angle(a: Array, b: Array) -> float: return arc_cosine(clampf(dot(unit(a), unit(b)), -1.0, 1.0)) * 180.0 / PI
static func axis_mat(ax: Array, d: float) -> PackedFloat64Array:
	var n := unit(ax); var x: float = n[0]; var y: float = n[1]; var z: float = n[2]; var t := d * PI / 180.0; var c := cosine(t); var s := sine(t); var k := 1.0 - c
	return PackedFloat64Array([c + x * x * k, x * y * k - z * s, x * z * k + y * s, y * x * k + z * s, c + y * y * k, y * z * k - x * s, z * x * k - y * s, z * y * k + x * s, c + z * z * k])
static func frame(d: Array, p: Array) -> PackedFloat64Array:
	var a := unit(d); var b := sub(p, scale(a, dot(p, a)))
	if ln(b) < 1e-9: b = sub([0.0, 1.0, 0.0], scale(a, a[1])); if ln(b) < 1e-9: b = sub([1.0, 0.0, 0.0], scale(a, a[0]))
	b = unit(b); var c := cross(a, b); return PackedFloat64Array([a[0], b[0], c[0], a[1], b[1], c[1], a[2], b[2], c[2]])
static func align(d0: Array, p0: Array, d1: Array, p1: Array) -> PackedFloat64Array: return mul(frame(d1, p1), flip(frame(d0, p0)))
## The unit quaternion of a rotation, in the original's order of sums.
static func quat_of(m: PackedFloat64Array) -> Array:
	var a := m[0]; var b := m[4]; var c := m[8]; var q: Array
	if a + b + c > 0: var s := 0.5 / sqrt(a + b + c + 1.0); q = [(m[7] - m[5]) * s, (m[2] - m[6]) * s, (m[3] - m[1]) * s, 0.25 / s]
	elif a > b and a > c: var s := 2.0 * sqrt(1.0 + a - b - c); q = [0.25 * s, (m[1] + m[3]) / s, (m[2] + m[6]) / s, (m[7] - m[5]) / s]
	elif b > c: var s := 2.0 * sqrt(1.0 + b - a - c); q = [(m[1] + m[3]) / s, 0.25 * s, (m[5] + m[7]) / s, (m[2] - m[6]) / s]
	else: var s := 2.0 * sqrt(1.0 + c - a - b); q = [(m[2] + m[6]) / s, (m[5] + m[7]) / s, 0.25 * s, (m[3] - m[1]) / s]
	return qunit(q)
