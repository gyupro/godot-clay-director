extends RefCounted
## The walk's hips, heel rise and swings, fitted to the legs. Ported from CozyClay 3.3.10 src/motion3/compiler/walk-pelvis.js
## (AGPL-3.0-or-later). ground: per foot its spans {a, b, strike, heel?, ball?, yw?, flat?, free?}.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")
const KNEE_STRIKE := 18.0
const KNEE_LOAD := 22.0
const KNEE_MID := 7.0
const KNEE_TOEOFF := 45.0
const TRAIL_POW := 1.0
const LOAD_SPAN := 0.4
const PITCH_MAX := 50.0
const PITCH_RATE := 15.0
const SLOW := 13.0
const FAST := 9.0
const FAST_MORE := {"strike": 4.0, "load": 4.0, "mid": 3.0, "toe_off": 5.0}
const STROLL := {"strike": 2.0, "load": 14.0, "mid": 7.0, "toe_off": 48.0, "pow": 1.8}
const PACE := [1.0, 2.2]
const SOFT := 0.004
const EASE := 8.0
const BELOW_STAND := 0.008
const REACH_IN := 0.35
const MARGIN := 0.001
const XZ_BLUR := 2
const TROUGH_SPAN := 0.25
const PEAK := [0.25, 0.5]
const CURVE := 0.008
const SWING_DORSI := 3.0
const FOLLOW_IN := 0.35
const FOLLOW_OUT := 0.2
const BALL_CLEAR := 0.03
const HEEL_FREE := 0.04
const HEEL_LOW := 0.025
const HOVER := 0.001
const HIPS := ["root", "yaw", "roll"]

## Channels of the walk as bake_channels makes them: neither hips nor feet flow or step, so each is a curve through its own keys and no other is needed.
static func _baked(out: Array, n: int, read: Array) -> Dictionary:
	var keys := JS.sorted_by(out, func(k: Dictionary) -> float: return k.f); var baked := {}
	for ch: String in read:
		var by := {}
		for k: Dictionary in keys: var v: Variant = k.set.get(ch); if v != null: by[float(k.f)] = v
		if by.is_empty(): continue
		var x := PackedFloat64Array(by.keys()); var values := by.values()
		baked[ch] = range(3).map(func(i: int) -> PackedFloat64Array: return Ch.keyed(x, PackedFloat64Array(values.map(func(v: Array) -> float: return v[i] if i < v.size() and v[i] != null else NAN)), n)) if values[0] is Array else Ch.keyed(x, PackedFloat64Array(values), n)
	return baked
const NONE: PackedFloat64Array = []
static func _rows(ch: Dictionary, read: Array) -> Array:
	var out := []
	for name: String in read: out.append_array(ch[name] if ch.get(name) is Array else [ch.get(name, NONE)])
	return out

static func ease01(x: float) -> float: return JS.smoothstep01(clampf(x, 0.0, 1.0))
static func _smoother(t: float) -> float: return t * t * t * (t * (6.0 * t - 15.0) + 10.0)

## 0 at a stroll's pace, 1 at a brisk walk's, smooth between.
static func brisk(pace: float) -> float: return ease01((pace - PACE[0]) / (PACE[1] - PACE[0]))

## A foot pitched `deg` about a point p on the ground, heading yw: where the ankle goes.
static func pivot(p: Array, yw: float, deg: float, from: Array) -> Array: return V.add(p, V.ry(yw, V.rx(deg, V.ry(-yw, V.sub(from, p)))))

class Leg extends RefCounted:
	var a: float; var b: float; var hip_off: Dictionary; var strike: float; var load: float; var mid: float; var toe_off: float; var power: float
	func reach(deg: float) -> float: return sqrt(a * a + b * b + 2.0 * a * b * cos((deg * PI) / 180.0))
	func trail(u: float) -> float: return mid + (toe_off - mid) * pow(clampf(u, 0.0, 1.0), power)

	func flat() -> PackedFloat64Array: return PackedFloat64Array([a, b, strike, load, mid, toe_off, power])

static func _rest(sk: Sk, joint: String) -> Array: return sk.rest64[sk.index[joint]]

static func _leg_of(sk: Sk, period: float, pace: float) -> Leg:
	var o := Leg.new(); var q := clampf((SLOW - period) / (SLOW - FAST), 0.0, 1.0); var u := brisk(pace)
	o.a = V.ln(V.sub(_rest(sk, "LeftLeg"), _rest(sk, "LeftUpLeg"))); o.b = V.ln(V.sub(_rest(sk, "LeftFoot"), _rest(sk, "LeftLeg")))
	o.hip_off = {"l": V.sub(_rest(sk, "LeftUpLeg"), _rest(sk, "Hips")), "r": V.sub(_rest(sk, "RightUpLeg"), _rest(sk, "Hips"))}
	o.strike = STROLL.strike + (KNEE_STRIKE - STROLL.strike) * u + q * FAST_MORE.strike; o.load = STROLL.load + (KNEE_LOAD - STROLL.load) * u + q * FAST_MORE.load
	o.mid = STROLL.mid + (KNEE_MID - STROLL.mid) * u + q * FAST_MORE.mid; o.toe_off = STROLL.toe_off + (KNEE_TOEOFF - STROLL.toe_off) * u + q * FAST_MORE.toe_off; o.power = STROLL.pow + (TRAIL_POW - STROLL.pow) * u
	return o

static func _hip_at(ch: Dictionary, f: int, off: Array) -> Array: return V.add(Ch.vec64_at(ch, "root", f), V.ry(Ch.num_at(ch, "yaw", f), V.rz(Ch.num_at(ch, "roll", f), off)))

static func _knee(leg: Leg, g: Dictionary, f: int, period: float) -> float:
	if f < g.a: return leg.strike
	if g.has("heel") and f >= g.heel: return leg.trail((f - g.heel) / maxf(1.0, g.b - g.heel))
	var u: float = (f - g.a) / period / LOAD_SPAN; var base := leg.strike if u < 0.5 else leg.mid
	return base + (leg.load - base) * sin(PI * u) if g.strike and u < 1 else leg.mid

static func fit_pelvis(sk: Sk, out: Array, f0: int, end: int, period: float, pace: float, ground: Dictionary, start: String) -> void:
	var leg := _leg_of(sk, period, pace); var lead := maxi(2, JS.round_i(REACH_IN * period)); var ch := _baked(out, end + 1, HIPS + ["foot_l", "foot_r"]); var top: float = _rest(sk, "Hips")[1] - BELOW_STAND
	var core := Native.core(); var hips: Array = _native_pelvis(core, ch, leg, f0, end, period, top, ground) if core else []
	if hips.is_empty(): hips = _pelvis(ch, leg, lead, f0, end, period, top, ground)
	var xs: PackedFloat64Array = hips[0]; var y: PackedFloat64Array = hips[1]; var zs: PackedFloat64Array = hips[2]
	# each key names the step it falls in, so a cause still points at that step of the walk
	var steps := JS.sorted_by(out.filter(func(k: Dictionary) -> bool: return k.src is String and " step " in k.src), func(k: Dictionary) -> float: return k.f); var i := 0; var from := start
	for f in range(f0 + 1, end):
		while i < steps.size() and steps[i].f <= f: from = steps[i].src; i += 1
		out.append({"f": float(f), "set": {"root": [xs[f], y[f], zs[f]]}, "src": from})

static func _native_pelvis(core: Object, ch: Dictionary, leg: Leg, f0: int, end: int, period: float, top: float, ground: Dictionary) -> Array:
	var spans := PackedFloat64Array(); var all := []; var no := [NAN, 0.0, [0.0, 0.0, 0.0]]
	for k: String in ["l", "r"]:
		for g: Dictionary in ground[k]:
			var up := [g.heel, g.yw, g.flat] if g.has("heel") and g.has("flat") else no
			spans.append_array(PackedFloat64Array([0.0 if k == "l" else 1.0, g.a, g.b, 1.0 if g.strike else 0.0, up[0], up[1], up[2][0], up[2][1], up[2][2]])); all.append(g)
	var body := leg.flat(); body.append_array(PackedFloat64Array(leg.hip_off.l + leg.hip_off.r)); var out: Array = core.walk_pelvis(_rows(ch, HIPS + ["foot_l", "foot_r"]), spans, body, f0, end, period, top)
	if out.size(): for i in all.size(): if not is_nan(out[3][i]): all[i].free = int(out[3][i])
	return out

## [x, y, z] of the hips per frame; a planted foot's span gets `free`, the frame they pass over it.
static func _pelvis(ch: Dictionary, leg: Leg, lead: int, f0: int, end: int, period: float, top: float, ground: Dictionary) -> Array:
	var xs: PackedFloat64Array = ch.root[0]; var zs: PackedFloat64Array = ch.root[2]; var gauss := PackedFloat64Array()
	for d in range(-3 * XZ_BLUR, 3 * XZ_BLUR + 1): gauss.append(exp(-(d * d) / (2.0 * XZ_BLUR * XZ_BLUR)))
	var edge := func(f: int) -> float: return JS.smoothstep01(minf(1.0, minf((f - f0) / EASE, (end - f) / EASE)))
	for turn in 2:
		var nx := xs.duplicate(); var nz := zs.duplicate()
		for f in range(f0 + 1, end):
			var sx := 0.0; var sz := 0.0; var w := 0.0
			for i in gauss.size(): var g := clampi(f + i - 3 * XZ_BLUR, f0, end); sx += gauss[i] * xs[g]; sz += gauss[i] * zs[g]; w += gauss[i]
			var e: float = edge.call(f); nx[f] = xs[f] + (sx / w - xs[f]) * e; nz[f] = zs[f] + (sz / w - zs[f]) * e
		xs = nx; zs = nz
	# the frame the hips pass over each planted foot
	for k: String in ["l", "r"]:
		for g: Dictionary in ground[k]:
			if not g.has("heel") or not g.has("flat"): continue
			var fw := V.ry(g.yw, [0.0, 0.0, 1.0]); var f := maxi(f0 + 1, int(g.a))
			while f < g.heel and (xs[f] - g.flat[0]) * fw[0] + (zs[f] - g.flat[2]) * fw[2] < 0: f += 1
			g.free = f
	# the highest the hips may be at each frame, eased in from the pose before the walk and out into the stand after it
	var low := PackedFloat64Array(); low.resize(end + 1)
	for f in range(f0, end + 1):
		var ry0: float = ch.root[1][f]; var yaw := Ch.num_at(ch, "yaw", f); var roll := Ch.num_at(ch, "roll", f); var ys := []
		for k: String in ["l", "r"]:
			var g: Variant = null
			for x: Dictionary in ground[k]: if f >= x.a - (lead if x.strike else 0) and f <= x.b: g = x; break
			if g == null or (g.has("free") and f >= g.free): continue
			var ankle := Ch.vec64_at(ch, "foot_" + k, f); var off := V.ry(yaw, V.rz(roll, leg.hip_off[k])); var d := leg.reach(_knee(leg, g, f, period)); var dh := V.hyp(xs[f] + off[0] - ankle[0], zs[f] + off[2] - ankle[2])
			if dh < d: ys.append(ankle[1] + sqrt(d * d - dh * dh) - off[1])
		if ys.is_empty(): low[f] = top; continue
		var m: float = ys.min(); var sum := 0.0
		for y: float in ys: sum += exp(-(y - m) / SOFT)
		low[f] = ry0 + (minf(top, m - SOFT * log(sum)) - MARGIN - ry0) * edge.call(f)
	return [xs, _height(low, f0, end, period, ground), zs]

## The hips' height under the limit `low`: a spline through a trough over each strike's loading and a peak between.
static func _height(low: PackedFloat64Array, f0: int, end: int, period: float, ground: Dictionary) -> PackedFloat64Array:
	var load_span := maxi(2, JS.round_i(TROUGH_SPAN * period)); var strikes := {}; var knots := [[f0, low[f0]]]
	for k: String in ["l", "r"]: for g: Dictionary in ground[k]: if g.strike and g.a > f0 + 2 and g.a < end - 2: strikes[int(g.a)] = true
	var order := strikes.keys(); order.sort()
	for n in order.size():
		var t := maxi(knots[-1][0] + 2, order[n] - 2)
		for f in range(t, mini(end - 2, order[n] + load_span) + 1): if low[f] < low[t]: t = f
		if n > 0:
			var a: Array = knots[-1]; var by := low[t]; var span: int = t - a[0]; var best := []
			for c in range(ceili(a[0] + PEAK[0] * span), floori(a[0] + PEAK[1] * span) + 1):
				var top := low[c]
				for f in range(a[0] + 1, c): var w := _smoother((f - a[0]) / float(c - a[0])); if w > 1e-6: top = minf(top, a[1] + (low[f] - a[1]) / w)
				for f in range(c + 1, t): var w := _smoother((f - c) / float(t - c)); if w < 1 - 1e-6: top = minf(top, (low[f] - by * w) / (1.0 - w))
				if best.is_empty() or top > best[1]: best = [c, top]
			if best.size() and best[1] > maxf(a[1], by): knots.append(best)
		if t > knots[-1][0]: knots.append([t, low[t]])
	knots.append([end, low[end]])
	# no half-step bends the hips harder than CURVE
	for n in range(1, knots.size() - 1):
		var k: Array = knots[n]; var p: Array = knots[n - 1]; var q: Array = knots[n + 1]
		if k[1] > maxf(p[1], q[1]): k[1] = minf(k[1], minf(p[1] + (CURVE * (k[0] - p[0]) * (k[0] - p[0])) / 2.0, q[1] + (CURVE * (k[0] - q[0]) * (k[0] - q[0])) / 2.0))
	var y := PackedFloat64Array(); y.resize(end + 1)
	for tries in 30:
		var worst := 0.0; var s := Spline.new(knots.map(func(k: Array) -> float: return k[0]), knots.map(func(k: Array) -> float: return k[1]), 0, 0)
		for n in knots.size() - 1:
			var a: Array = knots[n]; var b: Array = knots[n + 1]; var ex := 0.0
			for f in range(a[0], b[0] + 1): y[f] = s.at(f); ex = maxf(ex, y[f] - low[f])
			if ex > 0.0003:
				var hi: Array = a if (a[1] > b[1] and n > 0) or b[0] == end else b
				if hi[0] != f0 and hi[0] != end: hi[1] -= ex; worst = maxf(worst, ex)
		if worst == 0: break
	for f in range(f0, end + 1): y[f] = minf(y[f], low[f])
	return y

static func _src_at(out: Array) -> Dictionary:
	var m := {}
	for k: Dictionary in out: m[int(k.f)] = k.src
	return m

## The planted foot's heel rise, from the hips passing over it to lift-off, as far as the leg needs to reach.
static func fit_trail(sk: Sk, out: Array, end: int, period: float, pace: float, ground: Dictionary) -> void:
	var leg := _leg_of(sk, period, pace); var ch := _baked(out, end + 1, HIPS); var from := _src_at(out)
	for k: String in ["l", "r"]:
		for g: Dictionary in ground[k]:
			if not g.has("free") or not is_finite(g.b) or g.b > end: continue
			var core := Native.core()
			if core:
				var body := leg.flat(); body.append_array(PackedFloat64Array(leg.hip_off[k])); var rows: PackedFloat64Array = core.walk_trail(_rows(ch, HIPS), PackedFloat64Array([g.free, g.b, g.heel, g.yw] + g.ball + g.flat), body)
				for i in rows.size() / 4: var f: int = g.free + i; out.append({"f": float(f), "set": {"foot_" + k: Array(rows.slice(4 * i, 4 * i + 3)), "fpitch_" + k: rows[4 * i + 3], "fyaw_" + k: g.yw}, "src": from.get(f)})
				if rows.size(): continue
			var need := []; var frames := []; var prev := 0.0
			for f in range(g.free, int(g.b) + 1):
				var hip := _hip_at(ch, f, leg.hip_off[k]); var want := leg.reach(leg.trail((f - g.heel) / maxf(1.0, g.b - g.heel)))
				var far := func(p: float) -> float: return V.ln(V.sub(hip, pivot(g.ball, g.yw, p, g.flat))) - want
				var lo := prev; var hi := PITCH_MAX
				if far.call(lo) <= 0: hi = lo
				elif far.call(hi) <= 0:
					for n in 24:
						var m := (lo + hi) / 2.0
						if far.call(m) > 0: lo = m
						else: hi = m
				prev = hi; need.append(hi); frames.append([f, hip, want])
			var pitch := []; var c := need.size()
			for i in c:
				var p := -INF
				for j in range(i, c): p = maxf(p, need[j] - (j - i) * PITCH_RATE)
				pitch.append(p)
			for turn in 2:
				var next := []
				for i in c: next.append(maxf(need[i], ((pitch[i - 1] if i > 0 else 0.0) + pitch[i] + (pitch[i + 1] if i + 1 < c else pitch[i])) / 3.0))
				pitch = next
			for i in c:
				var hip: Array = frames[i][1]; var ankle := pivot(g.ball, g.yw, pitch[i], g.flat); var d := V.ln(V.sub(hip, ankle)); var gap: float = d - frames[i][2]
				if gap > 0: ankle = V.add(ankle, V.scale(V.sub(hip, ankle), gap / d))
				out.append({"f": float(frames[i][0]), "set": {"foot_" + k: ankle, "fpitch_" + k: pitch[i], "fyaw_" + k: g.yw}, "src": from.get(frames[i][0])})

## A clamped cubic spline with end slopes d0, dn: C2 inside.
class Spline extends RefCounted:
	var x: PackedFloat64Array; var y: PackedFloat64Array; var m := PackedFloat64Array()
	func _init(xs: Array, ys: Array, d0: float, dn: float) -> void:
		x = PackedFloat64Array(xs); y = PackedFloat64Array(ys); var n := x.size() - 1; var b := PackedFloat64Array(); var c := PackedFloat64Array(); var r := PackedFloat64Array(); m.resize(n + 1)
		for i in n + 1:
			var h0 := x[i] - x[i - 1] if i > 0 else 0.0; var h1 := x[i + 1] - x[i] if i < n else 0.0
			b.append(2.0 * (h0 + h1)); c.append(h1); r.append(6.0 * ((dn if i == n else (y[i + 1] - y[i]) / h1) - (d0 if i == 0 else (y[i] - y[i - 1]) / h0)))
			if i > 0: var k := h0 / b[i - 1]; b[i] -= k * c[i - 1]; r[i] -= k * r[i - 1]
		m[n] = r[n] / b[n]
		for i in range(n - 1, -1, -1): m[i] = (r[i] - c[i] * m[i + 1]) / b[i]
	func at(q: float) -> float:
		var i := 0; var n := x.size() - 1
		while i < n - 1 and q > x[i + 1]: i += 1
		var h := x[i + 1] - x[i]; var a := (x[i + 1] - q) / h; var b := (q - x[i]) / h
		return a * y[i] + b * y[i + 1] + ((a * a * a - a) * m[i] + (b * b * b - b) * m[i + 1]) * h * h / 6.0

## The shank's tilt (deg, + with the ankle behind the knee) of a leg from hip to ankle, knee forward fw.
static func _shank_tilt(hip: Array, ankle: Array, fw: Array, a: float, b: float) -> float:
	var d := V.sub(ankle, hip); var l := minf(a + b - 1e-6, maxf(absf(a - b) + 1e-6, V.ln(d))); var u := V.scale(d, 1.0 / V.ln(d)); var v := V.sub(fw, V.scale(u, V.dot(fw, u))); var lv := V.ln(v)
	v = V.scale(v, 1.0 / (lv if lv != 0.0 else 1.0))
	var c := (a * a + l * l - b * b) / (2.0 * a * l); var sh := V.sub(ankle, V.add(hip, V.add(V.scale(u, a * c), V.scale(v, a * sqrt(maxf(0.0, 1.0 - c * c))))))
	return (V.at2(-V.dot(sh, fw), -sh[1]) * 180.0) / PI

## Each swing on a clamped cubic spline from the lift-off through the walk's swing keys into the strike; with sk (the last pass)
## the foot's pitch follows the shank too.
static func fit_swing(out: Array, end: int, ground: Dictionary, sk: Sk = null) -> void:
	var ch := _baked(out, end + 2, HIPS + ["fyaw_l", "fyaw_r", "fpitch_l", "fpitch_r", "foot_l", "foot_r"] if sk else ["foot_l", "foot_r"]); var from := _src_at(out); var a := 0.0; var b := 0.0
	if sk: a = V.ln(V.sub(_rest(sk, "LeftLeg"), _rest(sk, "LeftUpLeg"))); b = V.ln(V.sub(_rest(sk, "LeftFoot"), _rest(sk, "LeftLeg")))
	for k: String in ["l", "r"]:
		var spans: Array = ground[k]; var foot := "foot_" + k
		for n in spans.size() - 1:
			var g: Dictionary = spans[n]; var h: Dictionary = spans[n + 1]
			if not is_finite(g.b) or not h.strike or h.a > end or h.a - g.b < 3: continue
			var via := {}; var f0 := int(g.b); var f1 := int(h.a)
			for x: Dictionary in out: if not x.has("swung") and x.f > f0 and x.f < f1 and x.set.has(foot): via[x.f] = true
			var xs := via.keys(); xs.sort(); xs.push_front(float(f0)); xs.append(float(f1)); var axes := []; var core := Native.core()
			if core:
				var rows: PackedFloat64Array = core.walk_swing(_rows(ch, HIPS + ["fyaw_" + k, "fpitch_" + k, foot]) if sk else [NONE, NONE, NONE, NONE, NONE, NONE, NONE] + ch[foot], PackedFloat64Array(xs), Follow.new(sk, ch, k, f0, f1, a, b).flat() if sk else NONE); var w := 4 if sk else 3
				for i in rows.size() / w:
					var set := {foot: Array(rows.slice(w * i, w * i + 3))}; if sk: set["fpitch_" + k] = rows[w * i + 3]
					out.append({"f": float(f0 + 1 + i), "set": set, "src": from.get(f0 + 1 + i), "swung": true})
				if rows.size(): continue
			for i in 3:
				var t: PackedFloat64Array = ch[foot][i]; var last := t.size() - 1; var at := func(f: float) -> float: return t[clampi(int(f), 0, last)]
				axes.append(Spline.new(xs, xs.map(at), at.call(f0) - at.call(f0 - 1), at.call(f1 + 1) - at.call(f1)))
			var fit := Follow.new(sk, ch, k, f0, f1, a, b) if sk else null
			for f in range(f0 + 1, f1):
				var p := [axes[0].at(f), axes[1].at(f), axes[2].at(f)]; var set := {foot: p}
				if fit: set["fpitch_" + k] = fit.pitch(f, p)
				out.append({"f": float(f), "set": set, "src": from.get(f), "swung": true})

## The swing foot's pitch: the ankle near neutral, the ball and the heel clear of the floor.
class Follow extends RefCounted:
	const Own := preload("res://addons/godot_clay/motion3/compiler/walk_pelvis.gd")
	const Vv := preload("res://addons/godot_clay/motion3/v64.gd")
	const C := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
	var ch: Dictionary; var k: String; var f0: int; var f1: int; var a: float; var b: float; var hip_off: Array; var ball: Array; var ball_y: float; var heel: Array; var off0: float; var off1: float; var prev: float; var heel_prev := INF
	func _init(sk: Sk, channels: Dictionary, foot: String, from: int, to: int, thigh: float, shank: float) -> void:
		ch = channels; k = foot; f0 = from; f1 = to; a = thigh; b = shank; var side := "Left" if k == "l" else "Right"; var ankle: Array = Own._rest(sk, side + "Foot"); var sole := sk.sole_heel()
		hip_off = Vv.sub(Own._rest(sk, side + "UpLeg"), Own._rest(sk, "Hips")); ball = Vv.sub(Own._rest(sk, side + "ToeBase"), ankle); ball_y = Own._rest(sk, side + "ToeBase")[1]; heel = [0.0, sole[1] - ankle[1], -sole[0]]
		off0 = keyed(f0) - follow(f0, C.vec64_at(ch, "foot_" + k, f0)); off1 = keyed(f1) - follow(f1, C.vec64_at(ch, "foot_" + k, f1)); prev = keyed(f0)
	func flat() -> PackedFloat64Array: return PackedFloat64Array([a, b] + hip_off + ball + [ball_y] + heel)
	func keyed(f: int) -> float: return C.num_at(ch, "fpitch_" + k, f)
	func follow(f: int, p: Array) -> float: return Own._shank_tilt(Own._hip_at(ch, f, hip_off), p, Vv.ry(C.num_at(ch, "fyaw_" + k, f), [0.0, 0.0, 1.0]), a, b) - SWING_DORSI
	func y_at(p: Array, off: Array, d: float) -> float: return p[1] + Vv.rx(d, off)[1]
	func pitch(f: int, p: Array) -> float:
		var span := float(f1 - f0); var d: float = minf(PITCH_MAX, follow(f, p) + off0 * (1.0 - Own.ease01((f - f0) / (FOLLOW_IN * span))) + off1 * (1.0 - Own.ease01((f1 - f) / (FOLLOW_OUT * span))))
		var floor_y: float = ball_y + BALL_CLEAR * Own.ease01(mini(f - f0, f1 - f) / 3.0)
		if y_at(p, ball, d) < floor_y:
			var lo := -30.0; var hi := d
			for i in 20:
				var m := (lo + hi) / 2.0
				if y_at(p, ball, m) < floor_y: hi = m
				else: lo = m
			d = lo
		# toes up lowers the heel: it never skims the floor and lands when the keys had it land
		var was := keyed(f); var low := minf(HEEL_FREE, maxf(y_at(p, heel, was), HEEL_LOW))
		if d < was and y_at(p, heel, d) < low:
			var lo := d; var hi := was
			for i in 20:
				var m := (lo + hi) / 2.0
				if y_at(p, heel, m) < low: lo = m
				else: hi = m
			d = hi
		if f > f1 - 3 and y_at(p, heel, d) < HEEL_LOW and heel_prev - y_at(p, heel, d) < HOVER: var pa := keyed(f1); d = minf(maxf(d, minf(prev, pa)), maxf(prev, pa))
		prev = d; heel_prev = y_at(p, heel, d)
		return d
