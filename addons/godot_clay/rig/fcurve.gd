extends RefCounted
## One value over time from a few keys, as Blender's F-curves give it. License: AGPL-3.0-or-later (godot_clay).
##
##   var c := FCurve.new(); c.insert(0, 0.0); c.insert(12, 1.5); c.insert(24, 0.0); c.value(7.5)
##
## A key: {frame, value, interpolation, easing, left_type, right_type, lx, ly, rx, ry (the handles, from the key), back, amplitude, period}. The way from a
## key to the next is the first one's interpolation. All numbers are 64 bits, and a value hangs on the frame alone.
## Handles: "free" stays, "aligned" stays in line with the other one, "vector" points at the neighbour, "auto" follows the neighbours, "auto_clamped"
## does too but never goes past them. With `smoothing` the automatic ones are set so that the speed changes without a jump: the cubic spline through the
## keys, held within its limits.

const Modifier := preload("res://addons/godot_clay/rig/fmodifier.gd")
const INTERPOLATIONS := ["constant", "linear", "bezier", "sine", "quad", "cubic", "quart", "quint", "expo", "circ", "back", "bounce", "elastic"]
const EASINGS := ["auto", "ease_in", "ease_out", "ease_in_out"]
const HANDLES := ["free", "aligned", "vector", "auto", "auto_clamped"]
const KEY := {"interpolation": "bezier", "easing": "auto", "left_type": "auto_clamped", "right_type": "auto_clamped", "lx": -1.0, "ly": 0.0, "rx": 1.0, "ry": 0.0, "back": 1.70158, "amplitude": 0.8, "period": 4.1}
const SAME := 0.01        # keys nearer than this are one key (frames)
const REACH := 1.0 / 2.5614   # how far an automatic handle reaches to its neighbour without smoothing

var keys: Array[Dictionary] = []
var extrapolation := "constant"     # or "linear": on in the direction the curve has at its end
var smoothing := true
var modifiers: Array[Dictionary] = []

## From a JSON-like list of keys (and modifiers); handles as in KEY, or "left" and "right" as [frame, value] places.
static func from(list: Array, o := {}) -> RefCounted:
	var c: RefCounted = load("res://addons/godot_clay/rig/fcurve.gd").new(); c.extrapolation = o.get("extrapolation", "constant"); c.smoothing = o.get("smoothing", true)
	for k: Dictionary in list:
		var n := KEY.duplicate(); n.merge(k, true); n.frame = float(k.frame); n.value = float(k.value)
		if k.has("left"): n.lx = k.left[0] - n.frame; n.ly = k.left[1] - n.value; n.erase("left")
		if k.has("right"): n.rx = k.right[0] - n.frame; n.ry = k.right[1] - n.value; n.erase("right")
		c.keys.append(n)
	for m: Dictionary in o.get("modifiers", []): c.modifiers.append(Modifier.made(m))
	c.update(); return c

func copy() -> RefCounted: return from(keys, {"extrapolation": extrapolation, "smoothing": smoothing, "modifiers": modifiers})

## What is wrong with it, a line each.
func check() -> Array:
	var out := []
	for k in keys:
		for q: Array in [["interpolation", INTERPOLATIONS], ["easing", EASINGS], ["left_type", HANDLES], ["right_type", HANDLES]]:
			if not k[q[0]] in q[1]: out.append("key at %s: no %s called \"%s\"" % [k.frame, q[0], k[q[0]]])
		if not (is_finite(k.frame) and is_finite(k.value)): out.append("a key without a finite frame and value")
	if not extrapolation in ["constant", "linear"]: out.append("no extrapolation called \"%s\"" % extrapolation)
	for m in modifiers: out.append_array(Modifier.check(m, modifiers.find(m)))
	return out

# ---- keys -----------------------------------------------------------------------------------------------------------
## A key at a frame; one that is there already takes the value and keeps its shape. Returns its index.
func insert(frame: float, new_value: float, o := {}) -> int:
	var i := key_at(frame)
	if i >= 0: keys[i].value = new_value; keys[i].merge(o, true)
	else:
		var k := KEY.duplicate(); k.merge(o, true); k.frame = frame; k.value = new_value; keys.append(k)
	update(); return key_at(frame)

func key_at(frame: float) -> int:
	for i in keys.size(): if absf(keys[i].frame - frame) < SAME: return i
	return -1

func remove(frame: float) -> bool:
	var i := key_at(frame)
	if i < 0: return false
	keys.remove_at(i); update(); return true

func first() -> float: return keys[0].frame if keys else 0.0
func last() -> float: return keys[-1].frame if keys else 0.0

## A new curve with a key on every frame from..to, modifiers worked in.
func bake(from_frame: int, to_frame: int) -> RefCounted:
	var out := []
	for f in range(from_frame, to_frame + 1): out.append({"frame": f, "value": value(f), "interpolation": "linear", "left_type": "vector", "right_type": "vector"})
	return from(out, {"smoothing": false})

## The keys in order, one per frame (the later one stays), and the handles as their types want them. To be called after keys were changed by hand.
func update() -> void:
	for i in keys.size(): keys[i]._n = i
	keys.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.frame < b.frame if a.frame != b.frame else a._n < b._n)
	for i in range(keys.size() - 1, 0, -1): if keys[i].frame - keys[i - 1].frame < 1e-6: keys.remove_at(i - 1)
	for k in keys: k.erase("_n")
	if keys.size() > 1:
		_handles()
		if smoothing: _relax()
	for k in keys: k.lx = minf(k.lx, -1e-3); k.rx = maxf(k.rx, 1e-3)      # a handle stays on its side

# ---- handles --------------------------------------------------------------------------------------------------------
static func _auto(t: String) -> bool: return t == "auto" or t == "auto_clamped"

## The curve goes round when a Cycles modifier repeats it both ways without end or condition: then its ends are neighbours.
func _round() -> bool: return modifiers.size() > 0 and keys.size() > 1 and Modifier.goes_round(modifiers[0])

func _handles() -> void:
	var n := keys.size(); var turns := _round()
	for i in n:
		var k := keys[i]; var lt: String = k.left_type; var rt: String = k.right_type; var ax := 1.0; var ay := 0.0; var bx := 1.0; var by := 0.0     # the way here from the last key, and on to the next
		if i > 0: ax = k.frame - keys[i - 1].frame; ay = k.value - keys[i - 1].value
		elif turns: ax = keys[n - 1].frame - keys[n - 2].frame; ay = keys[n - 1].value - keys[n - 2].value
		if i < n - 1: bx = keys[i + 1].frame - k.frame; by = keys[i + 1].value - k.value
		elif turns: bx = keys[1].frame - keys[0].frame; by = keys[1].value - keys[0].value
		elif n > 1: bx = ax; by = ay
		if i == 0 and n > 1 and not turns: ax = bx; ay = by
		var slope := (ay / ax + by / bx) * 0.5; var end := (i == 0 or i == n - 1) and not turns
		if _auto(lt): k.lx = -minf(ax, 5.0 * bx) * REACH; k.ly = k.lx * slope
		elif lt == "vector": k.lx = -ax / 3.0; k.ly = -ay / 3.0
		if _auto(rt): k.rx = minf(bx, 5.0 * ax) * REACH; k.ry = k.rx * slope
		elif rt == "vector": k.rx = bx / 3.0; k.ry = by / 3.0
		if end and extrapolation == "constant" and _auto(lt) and _auto(rt): k.ly = 0.0; k.ry = 0.0
		elif lt == "auto_clamped" or rt == "auto_clamped":
			if ay * by <= 0.0:       # a top or a bottom stays one
				if lt == "auto_clamped": k.ly = 0.0
				if rt == "auto_clamped": k.ry = 0.0
			else:
				var over_l: bool = lt == "auto_clamped" and absf(k.ly) > absf(ay); var over_r: bool = rt == "auto_clamped" and absf(k.ry) > absf(by)
				if over_l: k.ly = -ay
				if over_r: k.ry = by
				if over_l and not over_r and rt != "vector": k.ry = k.ly / k.lx * k.rx
				if over_r and not over_l and lt != "vector": k.ly = k.ry / k.rx * k.lx
		_align(k)

## An aligned handle keeps its length and takes the line of the other one; of two aligned ones the right follows the left.
static func _align(k: Dictionary) -> void:
	var l := sqrt(k.lx * k.lx + k.ly * k.ly); var r := sqrt(k.rx * k.rx + k.ry * k.ry)
	if k.right_type == "aligned" and k.left_type != "free" and l > 0.0: k.rx = -k.lx / l * r; k.ry = -k.ly / l * r
	elif k.left_type == "aligned" and not k.right_type in ["free", "aligned"] and r > 0.0: k.lx = -k.rx / r * l; k.ly = -k.ry / r * l

## The slopes of the automatic keys so that the acceleration on both sides of a key is the same (none at a loose end), each within what "clamped" allows.
## Handles are a third of the way long: then frame and curve parameter run together and the piece is a plain cubic of the frame. A handle beside them that
## is fixed is taken as it is. Every equation leans on its own slope at least twice as much as on its neighbours', so going round and setting one after
## the other into its limits ends in the one solution.
func _relax() -> void:
	var n := keys.size(); var turns := _round() and _auto(keys[0].left_type) and _auto(keys[0].right_type) and _auto(keys[-1].left_type) and _auto(keys[-1].right_type)
	var left := PackedInt32Array(); var right := PackedInt32Array(); left.resize(n); right.resize(n); left.fill(-1); right.fill(-1); var diag := PackedFloat64Array(); var sum := PackedFloat64Array(); var low := PackedFloat64Array(); var high := PackedFloat64Array(); var links := []
	for i in n:
		var k := keys[i]; var lt: String = k.left_type; var rt: String = k.right_type; var whole := _auto(lt) and _auto(rt); var sl: float = _slope(i - 1) if i > 0 else NAN; var sr: float = _slope(i) if i < n - 1 else NAN
		if turns and i == 0: sl = _slope(n - 2)
		if turns and i == n - 1: left[i] = left[0]; right[i] = left[0]; continue
		var made := []       # [is it the left one, is it the right one]
		if whole: made.append([true, true])
		else:
			if i > 0 and (lt == "vector" or (i == n - 1 and _auto(lt))): made.append([true, false])
			if i < n - 1 and (rt == "vector" or (i == 0 and _auto(rt))): made.append([false, true])
			if _auto(lt): var s: float = _span(maxi(i - 1, 0)) / 3.0 / -k.lx; k.lx *= s; k.ly *= s
			if _auto(rt): var s: float = _span(mini(i, n - 2)) / 3.0 / k.rx; k.rx *= s; k.ry *= s
		for m: Array in made:
			var at := diag.size(); diag.append(0.0); sum.append(0.0); links.append([]); var lo := -INF; var hi := INF
			if m[0]: left[i] = at
			if m[1]: right[i] = at
			if whole and extrapolation == "constant" and (i == 0 or i == n - 1) and not turns: lo = 0.0; hi = 0.0
			elif (whole and ("auto_clamped" in [lt, rt] or (turns and i == 0 and "auto_clamped" in [keys[-1].left_type, keys[-1].right_type]))) or (not whole and (lt if m[0] else rt) == "auto_clamped"):
				var a := sl if not is_nan(sl) else sr; var b := sr if not is_nan(sr) else sl
				if a * b <= 0.0: lo = 0.0; hi = 0.0
				else:
					var most := 3.0 * (minf(absf(a), absf(b)) if whole else absf(a if m[0] else b)); lo = 0.0 if a > 0.0 else -most; hi = most if a > 0.0 else 0.0
			low.append(lo); high.append(hi)
	for i in n:
		if left[i] >= 0 and i > 0: _lean(left[i], i, -1, left, right, diag, sum, links)
		if right[i] >= 0 and i < n - 1: _lean(right[i], i, 1, left, right, diag, sum, links)
	var m := PackedFloat64Array(); m.resize(diag.size())
	for round_ in 400:
		var most := 0.0; var size := 1e-300
		for u in m.size():
			var s := sum[u]
			for l: Array in links[u]: s -= l[1] * m[l[0]]
			var v := clampf(s / diag[u], low[u], high[u]); most = maxf(most, absf(v - m[u])); size = maxf(size, absf(v)); m[u] = v
		if most <= 1e-15 * size: break
	for i in n:
		var k := keys[i]; var a := _span(maxi(i - 1, 0)); var b := _span(mini(i, n - 2))
		if left[i] >= 0: k.lx = -a / 3.0; k.ly = -a / 3.0 * m[left[i]]
		if right[i] >= 0: k.rx = b / 3.0; k.ry = b / 3.0 * m[right[i]]
		if i == 0 and left[i] < 0 and right[i] >= 0 and k.left_type != "free" and k.left_type != "aligned": k.lx = -k.rx; k.ly = -k.ry      # the outer handle goes on in the same line
		if i == n - 1 and right[i] < 0 and left[i] >= 0 and k.right_type != "free" and k.right_type != "aligned": k.rx = -k.lx; k.ry = -k.ly
		_align(k)

func _slope(i: int) -> float: return (keys[i + 1].value - keys[i].value) / _span(i)

func _span(i: int) -> float: return keys[i + 1].frame - keys[i].frame

## Adds the piece from key i to its neighbour i + d to the equation of slope u.
func _lean(u: int, i: int, d: int, left: PackedInt32Array, right: PackedInt32Array, diag: PackedFloat64Array, sum: PackedFloat64Array, links: Array) -> void:
	var j := i + d; var s: float = absf(keys[j].frame - keys[i].frame); var w := 3.0 / (s * s); var dy: float = (keys[j].value - keys[i].value) * d; var other := left[j] if d > 0 else right[j]
	if other >= 0:
		diag[u] += w * s * 2.0 / 3.0; sum[u] += w * dy
		if other == u: diag[u] += w * s / 3.0
		else: links[u].append([other, w * s / 3.0])
		return
	var hx: float = absf(keys[j].lx if d > 0 else keys[j].rx); var hy: float = keys[j].ly if d > 0 else keys[j].ry; var f := minf(1.0, s / (s / 3.0 + hx))
	diag[u] += w * (s - hx * f); sum[u] += w * (dy + d * hy * f)

# ---- values ---------------------------------------------------------------------------------------------------------
func value(frame: float) -> float:
	if modifiers.is_empty(): return plain(frame)
	return Modifier.applied(self, frame)

## Without the modifiers.
func plain(frame: float) -> float:
	var n := keys.size()
	if n == 0: return 0.0
	if frame <= keys[0].frame: return _beyond(0, 1, frame) if frame < keys[0].frame else keys[0].value
	if frame >= keys[n - 1].frame: return _beyond(n - 1, n - 2, frame) if frame > keys[n - 1].frame else keys[n - 1].value
	var lo := 0; var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if keys[mid].frame <= frame: lo = mid
		else: hi = mid
	return between(keys[lo], keys[hi], frame)

func _beyond(i: int, inner: int, frame: float) -> float:
	var k := keys[i]
	if extrapolation != "linear" or k.interpolation == "constant" or (k.interpolation == "linear" and keys.size() < 2): return k.value
	if k.interpolation == "linear": return k.value + (keys[inner].value - k.value) / (keys[inner].frame - k.frame) * (frame - k.frame)
	var x: float = -k.lx if i == 0 and frame < k.frame else k.rx; var y: float = -k.ly if i == 0 and frame < k.frame else k.ry
	return k.value + y / maxf(x, 1e-3) * (frame - k.frame)

static func between(a: Dictionary, b: Dictionary, frame: float) -> float:
	var span: float = b.frame - a.frame; var rise: float = b.value - a.value; var t := frame - float(a.frame)
	match a.interpolation:
		"constant": return a.value
		"linear": return a.value + rise * t / span
		"bezier": return _bezier(a, b, t, span)
	return a.value + eased(a, t, span, rise)

static func _bezier(a: Dictionary, b: Dictionary, t: float, span: float) -> float:
	# a handle never reaches past the other key
	var x1 := maxf(a.rx, 0.0); var y1: float = a.ry; var x2 := maxf(-b.lx, 0.0); var y2: float = b.ly
	if x1 > span: y1 *= span / x1; x1 = span
	if x2 > span: y2 *= span / x2; x2 = span
	x2 = span - x2; var c := 3.0 * x1; var q := 3.0 * (x2 - 2.0 * x1); var k := span - c - q; var lo := 0.0; var hi := 1.0; var u := t / span      # t = c u + q u² + k u³, rising from 0 to span
	for step in 80:
		var off := ((k * u + q) * u + c) * u - t
		if absf(off) < 1e-13 * span: break
		if off > 0.0: hi = u
		else: lo = u
		var speed := (3.0 * k * u + 2.0 * q) * u + c; var next := u - off / speed if speed > 1e-12 * span else -1.0; u = next if next > lo and next < hi else (lo + hi) * 0.5
		if hi - lo < 1e-15: break
	var v := 1.0 - u; var yb: float = b.value - a.value; return a.value + 3.0 * v * v * u * y1 + 3.0 * v * u * u * (yb + y2) + u * u * u * yb

## How far along `rise` an easing is after t of `span` frames (Penner's easing equations).
static func eased(k: Dictionary, t: float, span: float, rise: float) -> float:
	var kind: String = k.interpolation; var way: String = k.easing; var u := t / span
	if way == "auto": way = "ease_out" if kind in ["back", "bounce", "elastic"] else "ease_in"
	if kind == "elastic": return _elastic(way, t, span, rise, k.amplitude, k.period)
	match way:
		"ease_in": return rise * _into(kind, u, k.back)
		"ease_out": return rise * (1.0 - _into(kind, 1.0 - u, k.back))
	var back: float = k.back * 1.525
	return rise * 0.5 * _into(kind, 2.0 * u, back) if u < 0.5 else rise * (1.0 - 0.5 * _into(kind, 2.0 - 2.0 * u, back))

static func _into(kind: String, u: float, back: float) -> float:
	match kind:
		"sine": return 1.0 - cos(u * PI * 0.5)
		"quad": return u * u
		"cubic": return u * u * u
		"quart": return u * u * u * u
		"quint": return u * u * u * u * u
		"expo": return (pow(2.0, 10.0 * (u - 1.0)) - 0.0009765625) / 0.9990234375
		"circ": return 1.0 - sqrt(maxf(0.0, 1.0 - u * u))
		"back": return u * u * ((back + 1.0) * u - back)
	var t := 1.0 - u       # bounce
	for hop: Array in [[1.0 / 2.75, 0.0, 0.0], [2.0 / 2.75, 1.5 / 2.75, 0.75], [2.5 / 2.75, 2.25 / 2.75, 0.9375], [INF, 2.625 / 2.75, 0.984375]]:
		if t < hop[0]: return 1.0 - (7.5625 * (t - hop[1]) * (t - hop[1]) + hop[2])
	return 0.0

## A spring that comes to rest. An amplitude smaller than the rise only takes hold a quarter period after the start, so that there is no jump.
static func _elastic(way: String, t: float, span: float, rise: float, amplitude: float, period: float) -> float:
	if way == "ease_in": return rise - _elastic("ease_out", span - t, span, rise, amplitude, period)
	if way == "ease_in_out":
		if period == 0.0: period = 0.45 * span
		var half := span * 0.5; return 0.5 * (rise - _elastic("ease_out", (half - t) * 2.0, span, rise, amplitude, period)) if t < half else 0.5 * (rise + _elastic("ease_out", (t - half) * 2.0, span, rise, amplitude, period))
	if rise == 0.0 or t <= 0.0: return 0.0
	if t >= span: return rise
	if period == 0.0: period = 0.3 * span
	var high := absf(rise); var phase := PI * 0.5 * signf(rise); var less := 1.0
	if amplitude >= high: phase = asin(rise / amplitude); high = amplitude
	else: less = lerpf(1.0, amplitude / high, minf(1.0, t / (period * 0.25)))
	return rise - high * less * pow(2.0, -10.0 * t / span) * sin(TAU * t / period + phase)
