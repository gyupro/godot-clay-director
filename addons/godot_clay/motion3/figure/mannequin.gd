extends RefCounted
## The mannequin looks (`man`, `woman`): the jointed wooden figure of a drawing class. Separate masses (egg head, neck post, ribcage, abdomen, pelvis, thigh,
## shin, foot, shoulder cap, arms, a ball for a hand), a gap at every joint with a thin dark core through it, an engraved centre line on the torso.
## A part is a stack of cross-sections along an axis: the tables give few sections with few corners, the drawn mesh rounds them off (`loft`).
## Ported from CozyClay 3.3.10 src/lowvis/looks/{loft,mannequin,mannequin-shapes}.js (AGPL-3.0-or-later).

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const J := preload("res://addons/godot_clay/motion3/figure/joints.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const POINTS := 12            # corners of a section in the tables; a drawn one has one more between every two
const DRAWN := 24
const LEDGE := 0.026          # two rows no further apart than this keep one straight wall
const STEP_EDGE := 0.013      # two rows no further apart than this are a step: the curves beside it do not bend into it
const STEP := 0.03            # between drawn rings where the rows are further apart
const BEVEL := 0.003
const CREASE := 0.5           # cos 60: facets that meet at less than 60 degrees are blended

# ------------------------------------------------------------------ the tables' own words
static func _r4(v: float) -> float: return JS.round_to(v, 4)
static func _egg(a: float, bf: float, bb: float, nf: float, nb := -1.0) -> Array:
	var out := []
	for k in POINTS:
		var c := cos(TAU * k / POINTS); var s := absf(sin(TAU * k / POINTS)); var b := bf if c >= 0 else bb; var n := nf if c >= 0 or nb < 0 else nb
		out.append(_r4(pow(pow(s / a, n) + pow(absf(c) / b, n), -1.0 / n)))
	return out
static func _block(a: float, bf: float, bb: float, c: float, cb := -1.0, ab := -1.0) -> Array:
	var K := 1.0 - sqrt(0.5); var q := c if cb < 0 else cb; var w := a if ab < 0 else ab; var half := [[bf, 0.0], [bf, a - c], [bf - c * K, a - c * K], [bf - c, a], [-bb + q, w], [-bb + q * K, w - q * K], [-bb, 0.0]]
	for i in [5, 4, 3, 2, 1]: half.append([half[i][0], -half[i][1]])
	return half.map(func(p: Array) -> Array: return [_r4(p[0]), _r4(p[1])])
static func _slab(y: float, a: float, zf: float, zb: float, c: float, cb := -1.0, ab := -1.0) -> Array: return [y, 0.0, (zf + zb) / 2, _block(a, (zf - zb) / 2, (zf - zb) / 2, c, cb, ab)]
static func _oval(y: float, a: float, zf: float, zb: float, nf: float, nb := -1.0) -> Array: return [y, 0.0, (zf + zb) / 2, _egg(a, (zf - zb) / 2, (zf - zb) / 2, nf, nb)]
static func _bust(row: Array, s: float, cleft: float) -> Array:
	var p: Array = row[3].duplicate(true); p[0][0] += s - cleft; p[1][0] += s; p[11][0] += s; p[2][0] += s * 0.5; p[10][0] += s * 0.5; return [row[0], row[1], row[2], p]
## [t, width, depth, offset side, offset front, corner]
static func _limb(rows: Array, k := 1.0) -> Array:
	return rows.map(func(r: Array) -> Array:
		var w: float = r[1] * k / 2; var d: float = r[2] * k / 2; var c: float = r[5] if r.size() > 5 else 0.0
		return [r[0], (r[3] if r.size() > 3 else 0.0) * k, r[4] if r.size() > 4 else 0.0, _block(w, d, d, c * k) if c else _egg(w, d, d, 2.3)])
static func _sole(rows: Array, kw := 1.0, kt := 1.0) -> Array: return rows.map(func(r: Array) -> Array: return [r[0] * kt, r[3] if r.size() > 3 else 0.0, r[2] * 0.42, _egg(r[1] * kw / 2, r[2] * 0.58, r[2] * 0.42, 3, 7)])
static func _ball(c: float, length: float, w: float, d: float, k := 1.0) -> Array:
	return [-78, -60, -40, -20, 0, 20, 40, 60, 78].map(func(deg: int) -> Array: var r := deg * PI / 180; var q := cos(r) * k / 2; return [(c + length / 2 * sin(r)) * k, 0.0, 0.0, _egg(w * q, d * q, d * q, 2)])
static func _sized(rows: Array, k: float) -> Array:
	return rows.map(func(r: Array) -> Array: return [1.67 + (r[0] - 1.67) * k, r[1] * k, -0.012 + (r[2] + 0.012) * k, r[3].map(func(v: Variant) -> Variant: return v.map(func(x: float) -> float: return x * k) if v is Array else v * k)])
static func _flat(rows: Array) -> Dictionary: return {"rows": rows, "start": "flat", "end": "flat"}
static func _cut(rows: Array) -> Dictionary: return {"rows": rows, "start": "cut", "end": "cut"}

const NECK := [[1.47, 0.062, 0.064, 0, -0.04], [1.53, 0.056, 0.058, 0, -0.03], [1.6, 0.056, 0.058, 0, -0.012]]
const COLLAR := [[1.494, 0.096, 0.086, 0, -0.035], [1.51, 0.09, 0.08, 0, -0.034]]
const SHIN := [[0.02, 0.082, 0.088], [0.036, 0.104, 0.114, 0, -0.003], [0.056, 0.116, 0.13, 0.001, -0.006], [0.12, 0.122, 0.14, 0.002, -0.01], [0.27, 0.08, 0.098, 0, -0.01], [0.36, 0.068, 0.082, 0, -0.007], [0.42, 0.068, 0.08, 0, -0.005]]
const FOOT := [[0, 0.062, 0.05], [0.022, 0.08, 0.08], [0.07, 0.088, 0.09], [0.11, 0.094, 0.078, 0.002], [0.225, 0.104, 0.04, 0.005], [0.262, 0.096, 0.03, 0.004]]
const CAP := [[-0.058, 0.05, 0.06, 0.008, 0.006], [-0.04, 0.092, 0.106, 0.01, 0.008], [-0.008, 0.116, 0.132, 0.012, 0.01], [0.05, 0.12, 0.136, 0.012, 0.01], [0.115, 0.114, 0.128, 0.01, 0.008], [0.135, 0.108, 0.12, 0.009, 0.008]]
const UPPER_ARM := [[0, 0.094, 0.1, 0.004], [0.1, 0.09, 0.096, 0.003], [0.252, 0.078, 0.082, 0, 0.001]]
const FORE_ARM := [[0.028, 0.09, 0.096], [0.062, 0.102, 0.11, 0.002], [0.272, 0.058, 0.068]]
const EAR := [[1.618, 0.01, 0.02, 0.0765, -0.016], [1.641, 0.013, 0.03, 0.0785, -0.02], [1.664, 0.01, 0.022, 0.0785, -0.023]]
const HEEL := 0.062
# a joint core is two dark pegs that meet in the joint, a half ball and a straight run into each limb; how far each runs into the child and the parent limb
const PEG := [[-0.97, 0.26], [-0.84, 0.55], [-0.6, 0.8], [-0.3, 0.955], [0, 1]]
const REACH := {"ForeArm": [0.042, 0.04], "Hand": [0.036, 0.04], "Leg": [0.036, 0.04], "Foot": [0, 0.04]}
const PARENT := {"ForeArm": "Arm", "Hand": "ForeArm", "Leg": "UpLeg", "Foot": "Leg"}

static func _head() -> Array: return [_oval(1.538, 0.028, 0.05, -0.004, 2.2), _oval(1.558, 0.054, 0.072, -0.034, 2.3), _oval(1.598, 0.07, 0.088, -0.076, 2.5, 2.1), _oval(1.648, 0.078, 0.095, -0.1, 2.6, 2.1), _oval(1.692, 0.08, 0.094, -0.106, 2.6, 2.1), _oval(1.732, 0.073, 0.081, -0.098, 2.4, 2.1), _oval(1.756, 0.056, 0.058, -0.076, 2.2), _oval(1.77, 0.03, 0.026, -0.042, 2), _oval(1.774, 0.012, 0.006, -0.018, 2)]

static func _man() -> Dictionary:
	return {"head": _flat(_head()), "ear": _flat(_limb(EAR)), "neck": _flat(_limb(NECK)), "collar": _flat(_limb(COLLAR)),
		"abdomen": _flat([_slab(1.035, 0.06, 0.05, -0.05, 0.03), _slab(1.06, 0.098, 0.082, -0.084, 0.04), _slab(1.09, 0.106, 0.09, -0.092, 0.042), _slab(1.14, 0.098, 0.07, -0.086, 0.04), _slab(1.185, 0.09, 0.046, -0.076, 0.034), _slab(1.215, 0.08, 0.04, -0.07, 0.03), _slab(1.24, 0.05, 0.02, -0.05, 0.024)]).merged({"line": [1.096, 1.182]}),
		"ribcage": {"rows": [_slab(1.185, 0.1, 0.056, -0.086, 0.03), _slab(1.335, 0.132, 0.118, -0.114, 0.04), _slab(1.46, 0.152, 0.096, -0.12, 0.042), _slab(1.48, 0.14, 0.086, -0.114, 0.044), _slab(1.5, 0.086, 0.036, -0.096, 0.04)], "hard": [1.335], "start": "cut", "end": "flat", "line": [1.2, 1.47]},
		"pelvis": {"rows": [_slab(0.9, 0.03, 0.098, -0.078, 0.02, 0.03, 0.078), _slab(1.04, 0.12, 0.1, -0.106, 0.042), _slab(1.064, 0.114, 0.098, -0.1, 0.042), _slab(1.068, 0.117, 0.101, -0.103, 0.045), _slab(1.09, 0.117, 0.101, -0.103, 0.045)], "hard": [1.04], "start": "flat", "end": "cut", "line": [0.915, 1.082]},
		"thigh": {"rows": _limb([[-0.056, 0.07, 0.08, 0.002], [-0.032, 0.112, 0.128, 0.003], [0, 0.136, 0.162, 0.004, -0.006, 0.05], [0.05, 0.148, 0.192, 0.006, -0.006, 0.045], [0.24, 0.121, 0.151, 0.003, -0.002, 0.038], [0.418, 0.094, 0.108, 0, 0.002, 0.03]]), "start": "flat", "end": "cut"},
		"shin": _cut(_limb(SHIN)), "foot": _flat(_sole(FOOT)), "cap": {"rows": _limb(CAP), "start": "flat", "end": "cut"}, "upperArm": {"rows": _limb(UPPER_ARM), "start": "flat", "end": "cut"}, "foreArm": _cut(_limb(FORE_ARM)), "hand": _flat(_ball(0.078, 0.115, 0.085, 0.1)), "cores": {"ForeArm": 0.037, "Hand": 0.017, "Leg": 0.024, "Foot": 0.02}}

static func _woman() -> Dictionary:
	return {"head": _flat(_sized(_head(), 0.96)), "ear": _flat(_sized(_limb(EAR), 0.96)), "neck": _flat(_limb(NECK, 0.88)), "collar": _flat(_limb(COLLAR, 0.88)),
		"abdomen": _flat([_slab(1.04, 0.056, 0.048, -0.05, 0.028), _slab(1.065, 0.094, 0.08, -0.084, 0.04), _slab(1.094, 0.104, 0.088, -0.09, 0.042), _slab(1.15, 0.086, 0.066, -0.08, 0.038), _slab(1.2, 0.076, 0.046, -0.066, 0.032), _slab(1.23, 0.066, 0.04, -0.06, 0.028), _slab(1.255, 0.042, 0.02, -0.044, 0.02)]).merged({"line": [1.1, 1.196]}),
		"ribcage": {"rows": [_slab(1.2, 0.086, 0.056, -0.076, 0.028), _bust(_slab(1.305, 0.109, 0.094, -0.098, 0.038), 0.004, 0), _bust(_slab(1.35, 0.116, 0.1, -0.106, 0.04), 0.03, 0.012), _slab(1.41, 0.125, 0.094, -0.112, 0.04), _slab(1.46, 0.13, 0.08, -0.114, 0.04), _slab(1.48, 0.12, 0.07, -0.108, 0.042), _slab(1.5, 0.076, 0.03, -0.092, 0.036)], "hard": [1.305], "start": "cut", "end": "flat", "line": [1.215, 1.47]},
		"pelvis": {"rows": [_slab(0.882, 0.03, 0.096, -0.082, 0.02, 0.032, 0.085), _slab(0.985, 0.158, 0.1, -0.118, 0.056), _slab(1.035, 0.142, 0.1, -0.112, 0.052), _slab(1.066, 0.112, 0.097, -0.099, 0.046), _slab(1.07, 0.115, 0.1, -0.102, 0.049), _slab(1.094, 0.115, 0.1, -0.102, 0.049)], "start": "flat", "end": "cut", "line": [0.897, 1.086]},
		"thigh": {"rows": _limb([[-0.056, 0.07, 0.08, 0.004], [-0.032, 0.114, 0.126, 0.008], [0, 0.142, 0.16, 0.012, -0.006, 0.055], [0.06, 0.166, 0.188, 0.02, -0.004, 0.055], [0.24, 0.128, 0.15, 0.012, 0.002, 0.042], [0.418, 0.092, 0.102, 0, 0.006, 0.03]]), "start": "flat", "end": "cut"},
		"shin": _cut(_limb(SHIN, 0.96)), "foot": _flat(_sole(FOOT, 0.96, 0.95)), "cap": {"rows": _limb(CAP, 0.86), "start": "flat", "end": "cut"}, "upperArm": {"rows": _limb(UPPER_ARM, 0.88), "start": "flat", "end": "cut"}, "foreArm": _cut(_limb(FORE_ARM, 0.92)), "hand": _flat(_ball(0.078, 0.115, 0.085, 0.1, 0.92)), "cores": {"ForeArm": 0.032, "Hand": 0.015, "Leg": 0.022, "Foot": 0.019}}

# ------------------------------------------------------------------ the loft
## Monotone cubic slopes through (xs, ys), and its value in span i.
static func _slopes(xs: Array, ys: Array) -> Array:
	var n := xs.size(); var h := []; var d := []; var m := []
	for i in n - 1: h.append(xs[i + 1] - xs[i]); d.append((ys[i + 1] - ys[i]) / h[i])
	for i in n: m.append(d[0] if i == 0 else d[n - 2] if i == n - 1 else 0.0 if d[i - 1] * d[i] <= 0 else (3 * (h[i - 1] + h[i])) / ((2 * h[i] + h[i - 1]) / d[i - 1] + (h[i] + 2 * h[i - 1]) / d[i]))
	return m
static func _curve(xs: Array, ys: Array, m: Array, i: int, x: float) -> float:
	var h: float = xs[i + 1] - xs[i]; var u: float = (x - xs[i]) / h; var u2 := u * u; var u3 := u2 * u; return ys[i] * (2 * u3 - 3 * u2 + 1) + h * m[i] * (u3 - 2 * u2 + u) + ys[i + 1] * (3 * u2 - 2 * u3) + h * m[i + 1] * (u3 - u2)

static func _pointed(r: Array) -> Array: return [float(r[0]), float(r[1]), float(r[2]), range(POINTS).map(func(k: int) -> Array: return r[3][k] if r[3][k] is Array else [r[3][k] * cos(TAU * k / POINTS), r[3][k] * sin(TAU * k / POINTS)])]

## A run of rows with rings added between rows that are more than LEDGE apart. Two rows are one straight wall.
static func _smooth(rows: Array) -> Array:
	if rows.size() < 3: return rows
	var ts := rows.map(func(r: Array) -> float: return r[0]); var lanes := [rows.map(func(r: Array) -> float: return r[1]), rows.map(func(r: Array) -> float: return r[2])]; var out := []
	for k in POINTS: for c in 2: lanes.append(rows.map(func(r: Array) -> float: return r[3][k][c]))
	var ms := lanes.map(func(l: Array) -> Array: return _slopes(ts, l))
	for i in rows.size() - 1:
		out.append(rows[i]); var gap: float = ts[i + 1] - ts[i]; var n := 1 if gap <= LEDGE else maxi(2, JS.round_i(gap / STEP))
		for j in range(1, n):
			var t: float = ts[i] + gap * j / n; var v := range(lanes.size()).map(func(l: int) -> float: return _curve(ts, lanes[l], ms[l], i, t)); out.append([t, v[0], v[1], range(POINTS).map(func(k: int) -> Array: return [v[2 + k * 2], v[3 + k * 2]])])
	out.append(rows[-1]); return out

## The drawn rows: smoothed run by run. A step ends a run, and so does a row at a `hard` t: that row closes one run and opens the next.
static func _dense(rows: Array, hard: Array) -> Array:
	var out := []; var from := 0; var shared := false
	for i in range(1, rows.size() + 1):
		var last := i == rows.size(); var step: bool = not last and rows[i][0] - rows[i - 1][0] <= STEP_EDGE; var crease: bool = not last and not step and i - 1 > from and hard.any(func(h: float) -> bool: return absf(h - rows[i - 1][0]) < 1e-9)
		if not last and not step and not crease: continue
		out.append_array(_smooth(rows.slice(from, i)).slice(1 if shared else 0)); from = i - 1 if crease else i; shared = crease
	return out

static func _mix(a: Array, b: Array, ta: float, tb: float, t: float) -> Array: return [(a[0] * (tb - t) + b[0] * (t - ta)) / (tb - ta), (a[1] * (tb - t) + b[1] * (t - ta)) / (tb - ta)]
static func _gap(a: Array, b: Array) -> float: return maxf(1e-6, sqrt(sqrt((b[0] - a[0]) * (b[0] - a[0]) + (b[1] - a[1]) * (b[1] - a[1]))))
## A section's outline: its corners and, between every two, the middle of the closed centripetal Catmull-Rom curve through them.
static func _outline(p: Array) -> Array:
	var out := []
	for k in POINTS:
		var a: Array = p[(k + POINTS - 1) % POINTS]; var b: Array = p[k]; var c: Array = p[(k + 1) % POINTS]; var d: Array = p[(k + 2) % POINTS]; var t1 := _gap(a, b); var t2 := t1 + _gap(b, c); var t3 := t2 + _gap(c, d); var t := (t1 + t2) / 2
		var a1 := _mix(a, b, 0, t1, t); var a2 := _mix(b, c, t1, t2, t); var a3 := _mix(c, d, t2, t3, t); out.append(b); out.append(_mix(_mix(a1, a2, 0, t2, t), _mix(a2, a3, t1, t3, t), t1, t2, t))
	return out

## Corner normals after one pass of the brush: the area-weighted mean of the facets that share a point and a group and lie within the crease angle.
static func _brush(g: G.Geo, group: PackedInt32Array, at64: Array, facets: Array) -> void:
	var at := {}; var keys := range(group.size()).map(func(v: int) -> Array: var p: Array = at64[v]; return [group[v], floori(p[0] * 1e5 + 0.5), floori(p[1] * 1e5 + 0.5), floori(p[2] * 1e5 + 0.5)])
	for v in group.size(): at.get_or_add(keys[v], []).append(facets[v / 3])
	for v in group.size():
		var m := [0.0, 0.0, 0.0]; var own: Array = facets[v / 3][0]
		for f: Array in at[keys[v]]: if V.dot(f[0], own) >= CREASE: m = V.add(m, V.scale(f[0], f[1]))
		g.nor[v] = V.to(V.unit(m))

static func _on(o: Array, a: Vector3, b: Vector3, x: float, y: float) -> Array: return [o[0] + a.x * x + b.x * y, o[1] + a.y * x + b.y * y, o[2] + a.z * x + b.z * y]

## part: {rows, hard?, start, end}; frame {origin, axis, side, front}. Answers {geo (col: a grey per facet, darker on the cut ends), front: [{p, n, t}]}.
static func loft(part: Dictionary, frame: Dictionary, end_tone := 0.8) -> Dictionary:
	var a: Vector3 = frame.axis.normalized(); var s: Vector3 = (frame.side - a * a.dot(frame.side)).normalized(); var f: Vector3 = frame.front - a * a.dot(frame.front); f = (f - s * f.dot(s)).normalized(); var hard: Array = part.get("hard", []); var cut0: bool = part.start == "cut"; var cut1: bool = part.end == "cut"
	var sec := _dense(part.rows.map(_pointed), hard).map(func(r: Array) -> Array: return [r[0], r[1], r[2], _outline(r[3])])
	var smaller := func(e: Array, b: float) -> Array: return [e[0], e[1], e[2], e[3].map(func(p: Array) -> Array: var k := 1.0 - b / sqrt(p[0] * p[0] + p[1] * p[1]); return [p[0] * k, p[1] * k])]
	var bevel := func(e: Array) -> float: return minf(BEVEL, e[3].map(func(p: Array) -> float: return sqrt(p[0] * p[0] + p[1] * p[1])).min() / 4.0)
	if cut0: var e: Array = sec.pop_front(); var b: float = bevel.call(e); sec.push_front([e[0] + b, e[1], e[2], e[3]]); sec.push_front(smaller.call(e, b))
	if cut1: var e: Array = sec.pop_back(); var b: float = bevel.call(e); sec.append([e[0] - b, e[1], e[2], e[3]]); sec.append(smaller.call(e, b))
	var at64 := []; var facets := []; var centres := sec.map(func(r: Array) -> Array: return _on(_on(V.of(frame.origin), a, s, r[0], r[1]), f, f, r[2], 0.0)); var rings := range(sec.size()).map(func(i: int) -> Array: return sec[i][3].map(func(p: Array) -> Array: return _on(centres[i], f, s, p[0], p[1])))
	var turned := s.cross(f).dot(a) > 0; var g := G.Geo.new(); var group := PackedInt32Array(); var last := rings.size() - 2
	var facet := func(points: Array, tone: float, gr: int) -> void:
		var o := points.duplicate(); var n := [0.0, 0.0, 0.0]
		if turned: o.reverse()
		for i in range(1, o.size() - 1): n = V.add(n, V.cross(V.sub(o[i], o[0]), V.sub(o[i + 1], o[0])))
		if V.ln(n) < 1e-12: return
		n = V.unit(n)
		for i in range(1, o.size() - 1):
			facets.append([n, V.ln(V.cross(V.sub(o[i], o[0]), V.sub(o[i + 1], o[0]))) / 2.0])
			for p: Array in [o[0], o[i], o[i + 1]]: at64.append(p); g.pos.append(V.to(p)); g.nor.append(V.to(n)); g.col.append(Color(tone, tone, tone)); group.append(gr)
	var wall := func(i: int) -> int: return 10 + hard.filter(func(h: float) -> bool: return sec[i][0] >= h - 1e-9).size()
	for i in last + 1: for k in DRAWN: var k1 := (k + 1) % DRAWN; facet.call([rings[i][k], rings[i][k1], rings[i + 1][k1], rings[i + 1][k]], 1.0, 1 if i == 0 and cut0 else 2 if i == last and cut1 else wall.call(i))
	for k in DRAWN: facet.call([centres[0], rings[0][(k + 1) % DRAWN], rings[0][k]], end_tone if cut0 else 1.0, 3 if cut0 else wall.call(0))
	for k in DRAWN: facet.call([centres[-1], rings[-1][k], rings[-1][(k + 1) % DRAWN]], end_tone if cut1 else 1.0, 4 if cut1 else wall.call(last))
	_brush(g, group, at64, facets); var line := rings.map(func(r: Array) -> Vector3: return V.to(r[0])); var front := []
	for i in line.size(): var n: Vector3 = (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).cross(s).normalized(); front.append({"p": line[i], "n": -n if n.dot(f) < 0 else n, "t": sec[i][0]})
	return {"geo": g, "front": front}

## The stretch of a front line between t0 and t1, its two ends interpolated.
static func _between(points: Array, t0: float, t1: float) -> Array:
	var out := []; var at := func(a: Dictionary, b: Dictionary, t: float) -> Dictionary: var k: float = (t - a.t) / (b.t - a.t); return {"p": a.p.lerp(b.p, k), "n": a.n.lerp(b.n, k), "t": t}
	for i in points.size() - 1:
		var a: Dictionary = points[i]; var b: Dictionary = points[i + 1]
		if b.t <= t0 or a.t >= t1: continue
		if out.is_empty(): out.append(at.call(a, b, t0) if a.t < t0 else a)
		out.append(at.call(a, b, t1) if b.t > t1 else b)
	return out

## A thin strip lying on a surface along a line: an engraved one.
static func _ribbon(line: Array, width: float, lift: float, tone: float) -> G.Geo:
	var g := G.Geo.new(); var edge := []
	for i in line.size(): var across: Vector3 = line[i].n.cross(line[mini(i + 1, line.size() - 1)].p - line[maxi(i - 1, 0)].p).normalized(); edge.append([-1, 1].map(func(k: int) -> Vector3: return line[i].p + line[i].n * lift + across * (k * width / 2)))
	for i in edge.size() - 1: for q: Array in [[i, 0], [i, 1], [i + 1, 1], [i, 0], [i + 1, 1], [i + 1, 0]]: g.pos.append(edge[q[0]][q[1]]); g.nor.append(line[q[0]].n.normalized()); g.col.append(Color(tone, tone, tone))
	return g

## The parts of "man" or "woman", as looks.gd lists them.
static func parts(who: String) -> Array:
	var S := _woman() if who == "woman" else _man(); var out := []; var column := {"origin": Vector3.ZERO, "axis": Vector3.UP, "side": Vector3.RIGHT, "front": Vector3.BACK}
	var put := func(joint: String, def: Dictionary, frame: Dictionary, dark := false) -> void:
		var l := loft(def, frame); out.append({"joint": joint, "geo": l.geo, "tone": "dark" if dark else "body", "hand": [], "ink": false})
		if def.has("line"): out.append({"joint": joint, "geo": _ribbon(_between(l.front, def.line[0], def.line[1]), 0.004, 0.0006, 0.6), "tone": "line", "hand": [], "ink": false, "double": true})
	put.call("Head", S.head, column)
	for k: int in [1, -1]: put.call("Head", S.ear.merged({"rows": S.ear.rows.map(func(r: Array) -> Array: return [r[0], r[1] * k, r[2], r[3]])}, true), column)
	put.call("Neck", S.neck, column); put.call("Spine2", S.collar, column, true); put.call("Spine2", S.ribcage, column); put.call("Spine", S.abdomen, column); put.call("Hips", S.pelvis, column)
	for side: String in ["Left", "Right"]:
		var x := Vector3.RIGHT * (1.0 if side == "Left" else -1.0); var r := func(n: String) -> Vector3: return J.rest(side + n)
		var limb := func(joint: String, to: Vector3, def: Dictionary, sideways: Vector3) -> void: put.call(side + joint, def, {"origin": r.call(joint), "axis": to - r.call(joint), "side": sideways, "front": Vector3.BACK})
		limb.call("UpLeg", r.call("Leg"), S.thigh, x); limb.call("Leg", r.call("Foot"), S.shin, x); var ankle: Vector3 = r.call("Foot"); put.call(side + "Foot", S.foot, {"origin": Vector3(ankle.x, 0, ankle.z - HEEL), "axis": Vector3.BACK, "side": x, "front": Vector3.UP})
		limb.call("Arm", r.call("ForeArm"), S.cap, Vector3.UP); limb.call("Arm", r.call("ForeArm"), S.upperArm, Vector3.UP); limb.call("ForeArm", r.call("Hand"), S.foreArm, Vector3.UP); limb.call("Hand", J.tip(side + "Hand"), S.hand, Vector3.UP)
		for joint: String in S.cores:
			var rad: float = S.cores[joint]; var arm := joint == "ForeArm" or joint == "Hand"; var child: Vector3 = J.tip(side + "Hand") if joint == "Hand" else r.call("Hand" if joint == "ForeArm" else "Foot")
			var peg := func(reach: float) -> Dictionary: return _flat((PEG + [[reach / rad, 1]]).map(func(p: Array) -> Array: var ring := []; ring.resize(POINTS); ring.fill(p[1] * rad); return [p[0] * rad, 0.0, 0.0, ring]))
			var frame := func(to: Vector3) -> Dictionary: return {"origin": r.call(joint), "axis": to - r.call(joint), "side": Vector3.UP if arm else x, "front": Vector3.BACK}
			if REACH[joint][0]: put.call(side + joint, peg.call(REACH[joint][0]), frame.call(child), true)
			put.call(side + PARENT[joint], peg.call(REACH[joint][1]), frame.call(r.call(PARENT[joint])), true)
	return out
