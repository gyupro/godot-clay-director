extends RefCounted
## [x, y, z] arrays of 64-bit floats: keys, baked channels and the walk are computed in them, so round numbers an author wrote
## compare against thresholds as they do in the original. License: AGPL-3.0-or-later (godot_clay).

static func add(a: Array, b: Array) -> Array: return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
static func sub(a: Array, b: Array) -> Array: return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
static func scale(a: Array, k: float) -> Array: return [a[0] * k, a[1] * k, a[2] * k]
static func dot(a: Array, b: Array) -> float: return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
static func ln(a: Array) -> float: return sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
## Math.hypot of V8, to the last bit.
static func hyp(x: float, y: float) -> float:
	var a := absf(x); var b := absf(y); var most := maxf(a, b)
	if most == 0.0 or not is_finite(a + b): return a + b
	a /= most; b /= most; return sqrt(a * a + b * b) * most

## Math.atan2 of V8 (fdlibm), to the last bit. The C library behind Godot's own is off by one bit now and then, and a walk's heading is part of the text its
## rhythm is drawn from: one bit there is another walk.
static func at2(y: float, x: float) -> float:
	if y == 0.0 or x == 0.0 or not is_finite(x) or not is_finite(y): return atan2(y, x)
	var z := _atan(absf(y / x)); var c: PackedFloat64Array = _bits[2]
	if x > 0.0: return -z if y < 0.0 else z
	return (z - c[11]) - PI if y < 0.0 else PI - (z - c[11])
## [atan of 0.5, 1, 1.5 and infinity; what their last bits leave out; the polynomial, then what pi leaves out], from their bits: a number written with 17
## digits is not read exactly.
static var _bits: Array = [[4602023952714414927, 4605249457297304856, 4607027438436873883, 4609753056924675352], [4357843414468748770, 4359948597267291143, 4354989122426817469, 4364452196894661639],
	[4599676419421066509, -4626998257160492092, 4594314991288484863, -4630701217362536847, 4591215095208222830, -4633165035261879699, 4589464229703073105, -4634804155249132134, 4587333258118041067, -4637946461342241745, 4580351289466214929, 4368955796522032135]].map(func(row: Array) -> PackedFloat64Array: return PackedInt64Array(row).to_byte_array().to_float64_array())
static func _atan(v: float) -> float:
	if v < 7.450580596923828e-09: return v
	var id := -1; var x := v; var b: Array = _bits; var t: PackedFloat64Array = b[2]
	if v >= 2.4375: id = 3; x = -1.0 / v
	elif v >= 1.1875: id = 2; x = (v - 1.5) / (1.0 + 1.5 * v)
	elif v >= 0.6875: id = 1; x = (v - 1.0) / (v + 1.0)
	elif v >= 0.4375: id = 0; x = (2.0 * v - 1.0) / (2.0 + v)
	var z := x * x; var w := z * z; var s := z * (t[0] + w * (t[2] + w * (t[4] + w * (t[6] + w * (t[8] + w * t[10]))))) + w * (t[1] + w * (t[3] + w * (t[5] + w * (t[7] + w * t[9]))))
	return x - x * s if id < 0 else b[0][id] - ((x * s - b[1][id]) - x)
## Math.sin, Math.cos and Math.exp of V8 (fdlibm), to the last bit, for the same reason: where a skill leaves the feet is where the next walk starts.
static func sn(x: float) -> float:
	var r := _quarter(x)
	match r[0]:
		0: return _ks(r[1], r[2])
		1: return _kc(r[1], r[2])
		2: return -_ks(r[1], r[2])
		3: return -_kc(r[1], r[2])
	return sin(x)
static func cs(x: float) -> float:
	var r := _quarter(x)
	match r[0]:
		0: return _kc(r[1], r[2])
		1: return -_ks(r[1], r[2])
		2: return -_kc(r[1], r[2])
		3: return _ks(r[1], r[2])
	return cos(x)
## The sine's six, the cosine's six, 2 / pi, pi / 2 in three steps with what each leaves out, then where the cases part; and the same for exp.
static var _trig: PackedFloat64Array = PackedInt64Array([-4628199217061079735, 4575957461383575718, -4671919876304969259, 4523617212983017085, -4730215680275931925, 4460209850635244924, 4586165620538955084, -4659324094485802633, 4537941361668330896,
	-4714566979978243411, 4477121870137962948, -4780295122622859052, 4603909380684499075, 4609753056924401664, 4454258360616903473, 4454258360616747008, 4297306550709743731, 4297306550709518336, 4142048980368378305, 4605249460178518016, 4612488094979981312,
	4609753055510921216, 4609753059805888512, 4599075938611757056, 4605212098258010112]).to_byte_array().to_float64_array()
static var _exps: PackedFloat64Array = PackedInt64Array([4604418534311723008, 4461442080421002358, 4609176140021203710, 4595172819793696062, -4654820494858601069, 4544508515198557740, -4702957295668925455, 4496342204012209360]).to_byte_array().to_float64_array()
static func _ks(x: float, y: float) -> float:
	if absf(x) < 7.450580596923828e-09: return x
	var c := _trig; var z := x * x; var v := z * x; var r := c[1] + z * (c[2] + z * (c[3] + z * (c[4] + z * c[5])))
	return x + v * (c[0] + z * r) if y == 0.0 else x - ((z * (0.5 * y - v * r) - y) - v * c[0])
static func _kc(x: float, y: float) -> float:
	var a := absf(x); var c := _trig
	if a < 7.450580596923828e-09: return 1.0
	var z := x * x; var r := z * (c[6] + z * (c[7] + z * (c[8] + z * (c[9] + z * (c[10] + z * c[11])))))
	if a < c[23]: return 1.0 - (0.5 * z - (z * r - x * y))
	var q := 0.28125 if a >= c[24] else floorf(a * 2097152.0) / 8388608.0 if a >= 0.5 else floorf(a * 4194304.0) / 16777216.0; return (1.0 - q) - ((0.5 * z - q) - (z * r - x * y))
## Which quarter of the circle x lies in and what is left of it, in two parts; quarter -1: too far out for this.
static func _quarter(x: float) -> Array:
	var t := absf(x); var c := _trig
	if t < c[19]: return [0, x, 0.0]
	if not t < 823549.0: return [-1, 0.0, 0.0]
	var n := 1; var a: float; var w: float; var left: float
	if t < c[20]:
		left = t - c[13]; w = c[14]
		if t >= c[21] and t < c[22]: left -= c[15]; w = c[16]
		a = left - w
	else:
		n = int(t * c[12] + 0.5); left = t - n * c[13]; w = n * c[14]; a = left - w; var p := 1.0
		while p * 2.0 <= t: p *= 2.0
		if absf(a) < p / 65536.0:
			var was := left; w = n * c[15]; left = was - w; w = n * c[16] - ((was - left) - w); a = left - w
			if absf(a) < p / 562949953421312.0: was = left; w = n * c[17]; left = was - w; w = n * c[18] - ((was - left) - w); a = left - w
	var b := (left - a) - w; return [n & 3, a, b] if x > 0.0 else [-n & 3, -a, -b]
## Math.tan of V8 (fdlibm), to the last bit: focal lengths and distances are written out with all their digits.
static func tn(x: float) -> float:
	var r := _quarter(x)
	return tan(x) if r[0] < 0 else _kt(r[1], r[2], 1.0 if r[0] % 2 == 0 else -1.0)
static var _tans: PackedFloat64Array = PackedInt64Array([4599676419421066595, 4593971859893059194, 4587938466107703806, 4581960672245896759, 4576262931677611155, 4570429193025094440, 4564358403679355669, 4558562946408670465, 4553182066015801448, 4545397049192321702, 4544897349388904425, -4687273268743220365, 4538267711989316308, 4605249457297304856, 4359948597267291143]).to_byte_array().to_float64_array()
static func _high(v: float) -> float: var b := PackedFloat64Array([v]).to_byte_array(); b.encode_u32(0, 0); return b.decode_double(0)
static func _kt(x: float, y: float, way: float) -> float:
	var c := _tans; var wide := absf(x) >= 0.6743354797363281; var side := -1.0 if x < 0.0 else 1.0
	if absf(x) < 7.450580596923828e-09: return x if way > 0.0 else -1.0 / (x + y)
	if wide: x = (c[13] - x * side) + (c[14] - y * side); y = 0.0
	var z := x * x; var w := z * z; var r := c[1] + w * (c[3] + w * (c[5] + w * (c[7] + w * (c[9] + w * c[11])))); var v := z * (c[2] + w * (c[4] + w * (c[6] + w * (c[8] + w * (c[10] + w * c[12])))))
	var s := z * x; r = y + z * (s * (r + v) + y); r += c[0] * s; w = x + r
	if wide: return side * (way - 2.0 * (x - (w * w / (w + way) - r)))
	if way > 0.0: return w
	z = _high(w); v = r - (z - x); var a := -1.0 / w; var t := _high(a); return t + a * ((1.0 + t * z) + t * v)
static func ex(x: float) -> float:
	var a := absf(x); var e := _exps; var k := 0; var hi := 0.0; var lo := 0.0
	if not a < 700.0: return exp(x)
	if a >= 0.3465735912322998:
		if a < 1.0397205352783203:
			if x == 1.0: return exp(1.0)
			k = -1 if x < 0.0 else 1; hi = x - k * e[0]; lo = k * e[1]
		else: k = int(e[2] * x + (-0.5 if x < 0.0 else 0.5)); hi = x - k * e[0]; lo = k * e[1]
		x = hi - lo
	elif a < 3.725290298461914e-09: return 1.0 + x
	var t := x * x; var c := x - t * (e[3] + t * (e[4] + t * (e[5] + t * (e[6] + t * e[7]))))
	return 1.0 - ((x * c) / (c - 2.0) - x) if k == 0 else (1.0 - ((lo - (x * c) / (2.0 - c)) - hi)) * pow(2.0, k)

## x to the power of y for x from 0 on, digit for digit what the original gets (V8's own, with its slip in the last step).
static var _pows: PackedFloat64Array = PackedInt64Array([4603579539098120963, 4601392076422097919, 4599676419357746765, 4598584653024936193, 4597478449480325989, 4596625081194860271, 4595172819793696062, -4654820494858601069, 4544508515198557740, -4702957295668925455, 4496342204012209360, 4606838314073325568, -4738297118486494731, 4606838314010018813, 4603444093224222720, 4489242115478376454, 4604418534330597376, 4604418534313441775, -4746692435354555335]).to_byte_array().to_float64_array()          # as bits: GDScript reads long numbers one step off
static func pw(x: float, y: float) -> float:
	if y == 0.0 or x == 1.0: return 1.0
	if x == 0.0 or y == 1.0: return x
	if y == 2.0: return x * x
	var c := _pows; var bits := PackedFloat64Array([x]).to_byte_array(); var hx := bits.decode_u32(4); var j := hx & 0xFFFFF; var n := (hx >> 20) - 0x3FF; var ix := j | 0x3FF00000; var k := 0
	if j >= 0xBB67A: n += 1; ix -= 0x100000
	elif j > 0x3988E: k = 1
	bits.encode_u32(4, ix); var ax := bits.decode_double(0); var bp := 1.5 if k else 1.0; var u := ax - bp; var v := 1.0 / (ax + bp); var ss := u * v; var sh := _high(ss); bits.encode_u32(0, 0); bits.encode_u32(4, ((ix >> 1) | 0x20000000) + 0x80000 + (k << 18))
	var th := bits.decode_double(0); var tl := ax - (th - bp); var sl := v * ((u - sh * th) - sh * tl); var s := ss * ss; var r := s * s * (c[0] + s * (c[1] + s * (c[2] + s * (c[3] + s * (c[4] + s * c[5])))))
	r += sl * (sh + ss); s = sh * sh; th = _high(3.0 + s + r); tl = r - ((th - 3.0) - s); u = sh * th; v = sl * th + tl * ss; var ph := _high(u + v); var pl := v - (ph - u); var dh := c[14] if k else 0.0
	var zh := c[11] * ph; var zl := c[12] * ph + pl * c[13] + (c[15] if k else 0.0); var t := float(n); var t1 := _high(((zh + zl) + dh) + t); var t2 := zl - (((t1 - t) - dh) - zh)
	var y1 := _high(y); pl = (y - y1) * t1 + y * t2; ph = y1 * t1; var whole := 0.0; var z := pl + ph
	if absf(z) >= 0.500000476837158203125: whole = signf(z) * floorf(absf(z) + 0.5); ph -= whole
	t = _high(pl + ph); u = t * c[16]; v = (pl - (t - ph)) * c[17] + t * c[18]; z = u + v; var w := v - (z - u); t = z * z
	t1 = z - t * (c[6] + t * (c[7] + t * (c[8] + t * (c[9] + t * c[10])))); r = (z * t1) / ((t1 - 2.0) - (w + z * w)); return (1.0 - (r - z)) * pow(2.0, whole)
static func rad(d: float) -> float: return d * PI / 180.0
static func rx(d: float, v: Array) -> Array: var c := cs(rad(d)); var s := sn(rad(d)); return [v[0], c * v[1] - s * v[2], s * v[1] + c * v[2]]
static func ry(d: float, v: Array) -> Array: var c := cs(rad(d)); var s := sn(rad(d)); return [c * v[0] + s * v[2], v[1], c * v[2] - s * v[0]]
static func rz(d: float, v: Array) -> Array: var c := cs(rad(d)); var s := sn(rad(d)); return [c * v[0] - s * v[1], s * v[0] + c * v[1], v[2]]
static func of(v: Vector3) -> Array: return [v.x, v.y, v.z]
static func to(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
static func cross(a: Array, b: Array) -> Array: return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
static func norm(a: Array) -> Array: var l := ln(a); return [a[0] / l, a[1] / l, a[2] / l] if l > 1e-9 else [0.0, 0.0, 0.0]

## Quaternions as [x, y, z, w].
static func quat(q: Quaternion) -> Array: return [q.x, q.y, q.z, q.w]
static func qmul(a: Array, b: Array) -> Array:
	return [a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1], a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0], a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3], a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2]]
static func qdot(a: Array, b: Array) -> float: return a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
static func qnorm(q: Array) -> Array: var l := sqrt(qdot(q, q)); return [q[0] / l, q[1] / l, q[2] / l, q[3] / l] if l > 1e-12 else [0.0, 0.0, 0.0, 1.0]
static func axis_quat(u: Array, deg: float) -> Array: var h := rad(deg) / 2.0; var s := sn(h); return [u[0] * s, u[1] * s, u[2] * s, cs(h)]
## The shortest turn taking unit direction a onto unit direction b.
static func arc_quat(a: Array, b: Array) -> Array:
	var w := 1.0 + dot(a, b)
	if w > 1e-9: var c := cross(a, b); return qnorm([c[0], c[1], c[2], w])
	var n := norm([0.0, a[2], -a[1]] if absf(a[0]) < 0.9 else [-a[2], 0.0, a[0]]); return [n[0], n[1], n[2], 0.0]

## 3x3 matrices as nine numbers, row by row.
static func rows(r: Basis) -> PackedFloat64Array: return PackedFloat64Array([r.x.x, r.y.x, r.z.x, r.x.y, r.y.y, r.z.y, r.x.z, r.y.z, r.z.z])
static func mat(q: Array) -> PackedFloat64Array:
	var x: float = q[0]; var y: float = q[1]; var z: float = q[2]; var w: float = q[3]
	return PackedFloat64Array([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)])
static func mul(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[0] * b[0] + a[1] * b[3] + a[2] * b[6], a[0] * b[1] + a[1] * b[4] + a[2] * b[7], a[0] * b[2] + a[1] * b[5] + a[2] * b[8],
		a[3] * b[0] + a[4] * b[3] + a[5] * b[6], a[3] * b[1] + a[4] * b[4] + a[5] * b[7], a[3] * b[2] + a[4] * b[5] + a[5] * b[8],
		a[6] * b[0] + a[7] * b[3] + a[8] * b[6], a[6] * b[1] + a[7] * b[4] + a[8] * b[7], a[6] * b[2] + a[7] * b[5] + a[8] * b[8]])
static func apply(m: PackedFloat64Array, v: Array) -> Array: return [m[0] * v[0] + m[1] * v[1] + m[2] * v[2], m[3] * v[0] + m[4] * v[1] + m[5] * v[2], m[6] * v[0] + m[7] * v[1] + m[8] * v[2]]
## The world direction q turns +Y to.
static func up_of(q: Array) -> Array: return [2 * (q[0] * q[1] - q[2] * q[3]), 1 - 2 * (q[0] * q[0] + q[2] * q[2]), 2 * (q[1] * q[2] + q[0] * q[3])]

## The distance between segments p1-q1 and p2-q2, both clamped to their ends.
static func seg_seg(p1: Array, q1: Array, p2: Array, q2: Array) -> float:
	var d1 := sub(q1, p1); var d2 := sub(q2, p2); var r := sub(p1, p2); var a := dot(d1, d1); var e := dot(d2, d2); var f := dot(d2, r)
	if a < 1e-12 or e < 1e-12: return ln(r)
	var c := dot(d1, r); var b := dot(d1, d2); var den := a * e - b * b
	var t := clampf((b * f - c * e) / den, 0.0, 1.0) if den > 1e-12 else 0.0; var u := (b * t + f) / e
	if u < 0.0: u = 0.0; t = clampf(-c / a, 0.0, 1.0)
	elif u > 1.0: u = 1.0; t = clampf((b - c) / a, 0.0, 1.0)
	return ln(sub(add(p1, scale(d1, t)), add(p2, scale(d2, u))))

## The unit quaternion [x, y, z, w] of a row-major rotation.
static func quat_of(m: PackedFloat64Array) -> Array:
	var a := m[0]; var b := m[4]; var c := m[8]; var q: Array
	if a + b + c > 0: var s := 0.5 / sqrt(a + b + c + 1.0); q = [(m[7] - m[5]) * s, (m[2] - m[6]) * s, (m[3] - m[1]) * s, 0.25 / s]
	elif a > b and a > c: var s := 2.0 * sqrt(1.0 + a - b - c); q = [0.25 * s, (m[1] + m[3]) / s, (m[2] + m[6]) / s, (m[7] - m[5]) / s]
	elif b > c: var s := 2.0 * sqrt(1.0 + b - a - c); q = [(m[1] + m[3]) / s, 0.25 * s, (m[5] + m[7]) / s, (m[2] - m[6]) / s]
	else: var s := 2.0 * sqrt(1.0 + c - a - b); q = [(m[2] + m[6]) / s, (m[5] + m[7]) / s, 0.25 * s, (m[3] - m[1]) / s]
	return qnorm(q)
static func flip(m: PackedFloat64Array) -> PackedFloat64Array: return PackedFloat64Array([m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8]])
static func eye() -> PackedFloat64Array: return PackedFloat64Array([1, 0, 0, 0, 1, 0, 0, 0, 1])
static func dist(a: Array, b: Array) -> float: return ln(sub(a, b))
## The unit vector along a down to 1e-12, as the original's norm.
static func unit(a: Array) -> Array: var l := ln(a); return [a[0] / l, a[1] / l, a[2] / l] if l > 1e-12 else [0.0, 0.0, 0.0]
static func angle(a: Array, b: Array) -> float: return acos(clampf(dot(unit(a), unit(b)), -1.0, 1.0)) * 180.0 / PI
## Rotation by d degrees about axis ax, and the one taking frame (d0, p0) onto frame (d1, p1) (first column d, second toward p).
static func axis_mat(ax: Array, d: float) -> PackedFloat64Array:
	var n := unit(ax); var x: float = n[0]; var y: float = n[1]; var z: float = n[2]; var c := cs(rad(d)); var s := sn(rad(d)); var k := 1.0 - c
	return PackedFloat64Array([c + x * x * k, x * y * k - z * s, x * z * k + y * s, y * x * k + z * s, c + y * y * k, y * z * k - x * s, z * x * k - y * s, z * y * k + x * s, c + z * z * k])
static func frame(d: Array, p: Array) -> PackedFloat64Array:
	var a := unit(d); var b := sub(p, scale(a, dot(p, a)))
	if ln(b) < 1e-9: b = sub([0.0, 1.0, 0.0], scale(a, a[1]))
	if ln(b) < 1e-9: b = sub([1.0, 0.0, 0.0], scale(a, a[0]))
	b = unit(b); var c := cross(a, b); return PackedFloat64Array([a[0], b[0], c[0], a[1], b[1], c[1], a[2], b[2], c[2]])
static func align(d0: Array, p0: Array, d1: Array, p1: Array) -> PackedFloat64Array: return mul(frame(d1, p1), flip(frame(d0, p0)))
