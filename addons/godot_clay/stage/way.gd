extends RefCounted
## The way a thing travels: a line of points on the floor (each with a height), dots on it that tilt what passes, and a curve of its speed.
## Ported from CozyClay 3.3.10: src/object-path.js and, of src/speed-envelope.js, what changes a speed curve (what reads one is in cam_math.gd).
## License: AGPL-3.0-or-later (godot_clay).
## A path is what a scene stores: {points: [{x, y, z}], marks: [{t, bank, pitch}], timing: {cuts, envelopes} | null, speed, faceTravel, loop, extend}.
## A take here is {frameCount, fps}: speed 0 fills it from its first frame to its last. Everything is a function of the frame alone.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const El := preload("res://addons/godot_clay/stage/elements.gd")
const Cam := preload("res://addons/godot_clay/cam_math.gd")
const MAX_POINTS := 64
const MAX_MARKS := 8
const MARK_GAP := 0.03
const MAX_LEAN := 90.0

static func _f(v: Variant, other := 0.0) -> float: return float(v) if JS.is_num(v) else other
static func _hyp(x: float, y: float, z: float) -> float: return sqrt(x * x + y * y + z * z)

# ------------------------------------------------------------- the record ---

static func _degrees(v: float) -> float: var r := JS.round_to(v, 4); return 0.0 if r == 0.0 else r
static func _mark(v: Variant) -> Dictionary:
	if v is Dictionary or v is Array:
		var d := JS.dict(v); return {"t": _f(d.get("t"), -1.0), "bank": _degrees(clampf(_f(d.get("bank")), -MAX_LEAN, MAX_LEAN)), "pitch": _degrees(clampf(_f(d.get("pitch")), -MAX_LEAN, MAX_LEAN))}
	return {"t": _f(v, -1.0), "bank": 0.0, "pitch": 0.0}
## The dots between the two ends, rising by `t`: {t: share of the length, bank: roll with the right side down, pitch: nose up}.
static func marks(v: Variant) -> Array:
	var out := []; var from := JS.list(v).map(_mark).filter(func(m: Dictionary) -> bool: return m.t > MARK_GAP and m.t < 1.0 - MARK_GAP)
	for m: Dictionary in JS.sorted_by(from, func(m: Dictionary) -> float: return m.t):
		if m.t - (out[-1].t if out.size() else 0.0) < MARK_GAP or 1.0 - m.t < MARK_GAP: continue
		if out.size() >= MAX_MARKS - 2: break
		out.append(m)
	return out
static func _timing(v: Variant) -> Variant:
	if not (v is Dictionary or v is Array): return null
	var d := JS.dict(v); var cuts := JS.list(d.get("cuts")).filter(func(c: Variant) -> bool: return c is Dictionary and JS.is_num(c.get("t")) and JS.is_num(c.get("d")))
	return Cam.create_timing({"cuts": cuts, "envelopes": JS.list(d.get("envelopes")).map(func(e: Variant) -> Variant: return e.map(func(x: Variant) -> float: return _f(x, 1.0)) if e is Array else null)})
static func timing_is_flat(t: Variant) -> bool:
	return t == null or (t.cuts.is_empty() and t.envelopes.all(func(e: Array) -> bool: return e.all(func(x: float) -> bool: return absf(x - 1.0) < 1e-6)))

## A stored or drawn path with every field and inside the world, or null for one that goes nowhere.
static func create(v: Variant) -> Variant:
	if not v is Dictionary: return null
	var points := []; var room: float = El.world.position; var top: float = El.world.pathHeight
	for raw: Variant in JS.list(v.get("points")):
		var d: Dictionary = raw if raw is Dictionary else {}
		var p := {"x": clampf(_f(d.get("x")), -room, room), "y": clampf(_f(d.get("y")), 0.0, top), "z": clampf(_f(d.get("z")), -room, room)}
		if points.size() and _hyp(p.x - points[-1].x, p.z - points[-1].z, p.y - points[-1].y) < 1e-4: continue
		points.append(p)
		if points.size() >= MAX_POINTS: break
	if points.size() < 2: return null
	var speed := _f(v.get("speed")); var timing: Variant = _timing(v.get("timing"))
	return {"points": points, "marks": marks(v.get("marks")), "timing": null if timing_is_flat(timing) else timing, "speed": clampf(speed, 0.01, 50.0) if speed > 0.0 else 0.0,
		"faceTravel": not (v.get("faceTravel") is bool and v.faceTravel == false), "loop": v.get("loop") is bool and v.loop, "extend": v.get("extend") is bool and v.extend}

## The same way moved as a whole; only the walls of the world can bend it.
static func moved(path: Variant, dx: float, dy: float, dz: float) -> Variant:
	var s: Variant = create(path)
	if s == null or not (dx or dy or dz): return s
	return create(s.merged({"points": s.points.map(func(p: Dictionary) -> Dictionary: return {"x": p.x + dx, "y": p.y + dy, "z": p.z + dz})}, true))

# --------------------------------------------------------------- the curve ---

const SPACING := 0.05
const MAX_STEPS := 400

static func _lerp(a: Array, b: Array, ta: float, tb: float, at: float) -> Array:
	var w := 0.0 if tb - ta < 1e-12 else (at - ta) / (tb - ta); return [a[0] + (b[0] - a[0]) * w, a[1] + (b[1] - a[1]) * w, a[2] + (b[2] - a[2]) * w]
static func _span(a: Array, b: Array) -> float: return _hyp(b[0] - a[0], b[1] - a[1], b[2] - a[2])
## The centripetal Catmull-Rom curve between p[1] and p[2]; t: the three knots after the first.
static func _knots(p: Array) -> Array:
	var t1 := maxf(pow(_span(p[0], p[1]), 0.5), 1e-6); var t2 := t1 + maxf(pow(_span(p[1], p[2]), 0.5), 1e-6); return [t1, t2, t2 + maxf(pow(_span(p[2], p[3]), 0.5), 1e-6)]
static func _curve_at(p: Array, k: Array, t: float) -> Array:
	var at: float = k[0] + (k[1] - k[0]) * t; var a := _lerp(p[0], p[1], 0.0, k[0], at); var b := _lerp(p[1], p[2], k[0], k[1], at); var c := _lerp(p[2], p[3], k[1], k[2], at)
	return _lerp(_lerp(a, b, 0.0, k[1], at), _lerp(b, c, k[0], k[2], at), k[0], k[1], at)
static func _mirror(p: Array, q: Array) -> Array: return [2.0 * p[0] - q[0], 2.0 * p[1] - q[1], 2.0 * p[2] - q[2]]
static func _controls(list: Array, i: int) -> Array:
	return [list[i - 1] if i > 0 else _mirror(list[i], list[i + 1]), list[i], list[i + 1], list[i + 2] if i + 2 < list.size() else _mirror(list[i + 1], list[i])]
static func _xyz(p: Variant) -> Array: return [_f(p.get("x")), _f(p.get("y")), _f(p.get("z"))] if p is Dictionary else [0.0, 0.0, 0.0]
static func _point(p: Array) -> Dictionary: return {"x": p[0], "y": p[1], "z": p[2]}
## Yaw of the travel from a to b in degrees; NaN when it does not move on the floor.
static func _heading(a: Array, b: Array) -> float:
	var dx: float = b[0] - a[0]; var dz: float = b[2] - a[2]; return NAN if absf(dx) < 1e-9 and absf(dz) < 1e-9 else V64.at2(dx, dz) * 180.0 / PI

static var _curves := {}
## The line as it is travelled: {points: [[x, y, z]] a few centimetres apart, run: the length up to each, length, headings (NaN: none)}.
static func curve(path: Variant) -> Dictionary:
	var list := JS.list(JS.field(path, "points")).map(_xyz); var key := PackedFloat64Array()
	for p: Array in list: key.append_array(PackedFloat64Array(p))
	if _curves.has(key): return _curves[key]
	var dense := [list[0]] if list.size() else []
	for i in list.size() - 1:
		var c := _controls(list, i); var knots := _knots(c); var steps := clampi(ceili(_span(list[i], list[i + 1]) / SPACING), 2, MAX_STEPS)
		for s in range(1, steps + 1):
			var p: Array = list[i + 1] if s == steps else _curve_at(c, knots, float(s) / steps); dense.append([p[0], maxf(0.0, p[1]), p[2]])
	var run := PackedFloat64Array(); var headings := PackedFloat64Array()
	for i in dense.size(): run.append(run[i - 1] + _span(dense[i - 1], dense[i]) if i else 0.0); headings.append(_heading(dense[maxi(0, i - 1)], dense[mini(dense.size() - 1, i + 1)]))
	var out := {"points": dense, "run": run, "length": run[-1] if run.size() else 0.0, "headings": headings}
	if _curves.size() >= 64: _curves.erase(_curves.keys()[0])
	_curves[key] = out; return out

static func _blend(a: float, b: float, w: float) -> float:
	if is_nan(a): return b
	return a if is_nan(b) else a + (fmod(fmod(b - a, 360.0) + 540.0, 360.0) - 180.0) * w
## [place, heading] after `distance` of the curve; past its end the last direction goes on when `extend`.
static func _after(extend: bool, c: Dictionary, distance: float) -> Array:
	var p: Array = c.points; var run: PackedFloat64Array = c.run; var last := p.size() - 1
	if distance <= 0.0: return [p[0], c.headings[0]]
	if distance >= c.length:
		if not extend: return [p[last], c.headings[last]]
		var a: Array = p[last - 1]; var b: Array = p[last]; var over: float = distance - c.length; var step := _span(a, b); step = step if step > 0.0 else 1.0
		return [[b[0] + (b[0] - a[0]) / step * over, maxf(0.0, b[1] + (b[1] - a[1]) / step * over), b[2] + (b[2] - a[2]) / step * over], c.headings[last]]
	var lo := 0; var hi := last
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if run[mid] <= distance: lo = mid
		else: hi = mid
	var a: Array = p[lo]; var b: Array = p[hi]; var w := (distance - run[lo]) / (run[hi] - run[lo]) if run[hi] - run[lo] > 1e-9 else 0.0
	return [[a[0] + (b[0] - a[0]) * w, a[1] + (b[1] - a[1]) * w, a[2] + (b[2] - a[2]) * w], _blend(c.headings[lo], c.headings[hi], w)]

## How far along (m) the way has something at a frame.
static func _gone(path: Dictionary, c: Dictionary, frame: float, take: Dictionary) -> float:
	var frames := maxi(1, JS.round_i(_f(take.get("frameCount"), 1.0))); var fps := maxf(1.0, _f(take.get("fps"), 24.0)); var seconds := clampf(_f(frame), 0.0, maxf(0.0, frames - 1)) / fps
	var speed: float = path.speed if path.speed > 0.0 else c.length / maxf(1e-6, (frames - 1) / fps); var window: float = c.length / speed; var u := seconds / maxf(1e-6, window)
	if path.loop and c.length > 1e-9: return c.length * Cam.timing_progress(path.timing, u - floorf(u))
	if u >= 1.0: return c.length + (speed * (seconds - window) if path.extend else 0.0)
	return c.length * Cam.timing_progress(path.timing, u)

## Where a path has something at a frame: {x, y, z, yaw (degrees, null: it keeps its own), bank, pitch}; {} for a path that goes nowhere.
static func sample(path: Variant, frame: float, take := {}) -> Dictionary:
	var own: Variant = create(path); if own == null: return {}
	var c := curve(own); if c.length <= 1e-9: return {}
	var gone := _gone(own, c, frame, take); var at := _after(own.extend, c, gone); var tilt := lean(own, gone / c.length)
	return {"x": at[0][0], "y": at[0][1], "z": at[0][2], "yaw": at[1] if own.faceTravel and not is_nan(at[1]) else null, "bank": tilt.bank, "pitch": tilt.pitch}
## The share of the way done at a frame, 0..1; null for a path that goes nowhere.
static func progress(path: Variant, frame: float, take := {}) -> Variant:
	var own: Variant = create(path); if own == null: return null
	var c := curve(own); return null if c.length <= 1e-9 else clampf(_gone(own, c, frame, take) / c.length, 0.0, 1.0)

# --------------------------------------------------------- dots and places ---

static func mark_fractions(path: Variant) -> Array: return [0.0] + marks(JS.field(path, "marks")).map(func(m: Dictionary) -> float: return m.t) + [1.0]
## How something leans at a share of the way: exactly each dot's bank and pitch there, level at both ends, never more than two neighbours between them.
static func lean(path: Variant, t: float) -> Dictionary:
	var list := marks(JS.field(path, "marks"))
	if not list.any(func(m: Dictionary) -> bool: return m.bank != 0.0 or m.pitch != 0.0): return {"bank": 0.0, "pitch": 0.0}
	var at := clampf(_f(t), 0.0, 1.0); var out := {}
	for key: String in ["bank", "pitch"]: var v := Cam.monotone_cubic([[0.0, 0.0]] + list.map(func(m: Dictionary) -> Array: return [m.t, m[key]]) + [[1.0, 0.0]], at); out[key] = 0.0 if absf(v) < 1e-12 else v
	return out
## One more dot at a share of the way, leaning as the way does there already: {marks, index (the ends count)}, or {} when there is no room for it.
static func insert_mark(path: Variant, t: Variant) -> Dictionary:
	var list := marks(JS.field(path, "marks")); var at := _f(t, -1.0)
	if list.size() >= MAX_MARKS - 2 or not (at > MARK_GAP and at < 1.0 - MARK_GAP) or list.any(func(m: Dictionary) -> bool: return absf(m.t - at) < MARK_GAP): return {}
	var tilt := lean(path, at); var next := JS.sorted_by(list + [{"t": at, "bank": _degrees(tilt.bank), "pitch": _degrees(tilt.pitch)}], func(m: Dictionary) -> float: return m.t)
	return {"marks": next, "index": next.map(func(m: Dictionary) -> float: return m.t).find(at) + 1}
static func point_at(path: Variant, t: float) -> Variant: var c := curve(path); return null if c.points.is_empty() else _point(_after(false, c, clampf(_f(t), 0.0, 1.0) * c.length)[0])
## The point a share `t` along the curve between two neighbouring points: where a new one goes.
static func point_between(points: Variant, i: int, t: float) -> Variant:
	var list := JS.list(points).map(_xyz); if i < 0 or i + 1 >= list.size(): return null
	var c := _controls(list, i); var p := _curve_at(c, _knots(c), clampf(_f(t), 0.0, 1.0)); return {"x": p[0], "y": maxf(0.0, p[1]), "z": p[2]}
## Where the curve is nearest to (x, y) as project([x, y, z]) -> Vector2 or null shows it: {d, t, point}, or null.
static func nearest(path: Variant, project: Callable, x: float, y: float) -> Variant:
	var c := curve(path); if c.length <= 1e-9: return null
	var best: Variant = null; var before: Variant = null; var from := 0
	for i in c.points.size():
		var s: Variant = project.call(c.points[i])
		if s != null and before != null:
			var dx: float = s[0] - before[0]; var dy: float = s[1] - before[1]; var l := dx * dx + dy * dy; var w := 0.0 if l < 1e-12 else clampf(((x - before[0]) * dx + (y - before[1]) * dy) / l, 0.0, 1.0); var d: float = sqrt((before[0] + dx * w - x) ** 2 + (before[1] + dy * w - y) ** 2)
			if best == null or d < best.d: best = {"d": d, "t": (c.run[from] + (c.run[i] - c.run[from]) * w) / c.length}
		before = s; from = i
	if best != null: best.point = point_at(path, best.t)
	return best

## The points of a line drawn by hand that carry its shape (Ramer-Douglas-Peucker, src/camera-follow.js): places are {x, z}, epsilon in metres.
static func simplify(points: Array, epsilon := 0.12) -> Array:
	if points.size() <= 2: return points.duplicate()
	var keep := {0: true, points.size() - 1: true}; var stack := [[0, points.size() - 1]]
	while stack.size():
		var span: Array = stack.pop_back(); var a: Dictionary = points[span[0]]; var b: Dictionary = points[span[1]]; var dx: float = b.x - a.x; var dz: float = b.z - a.z; var l := maxf(V64.hyp(dx, dz), 1e-9); var worst := 0.0; var at := -1
		for i in range(span[0] + 1, span[1]):
			var d := absf((points[i].x - a.x) * dz - (points[i].z - a.z) * dx) / l
			if d > worst: worst = d; at = i
		if worst > epsilon and at > 0: keep[at] = true; stack.append([span[0], at]); stack.append([at, span[1]])
	return range(points.size()).filter(func(i: int) -> bool: return keep.has(i)).map(func(i: int) -> Dictionary: return points[i])
## A line drawn on the floor as the points of a way: {x, 0, z}, never more than `most`; a busier one is drawn coarser until it fits.
static func from_stroke(stroke: Variant, most := MAX_POINTS, epsilon := 0.12) -> Array:
	if not stroke is Array or stroke.size() < 2: return []
	var p := simplify(stroke, epsilon)
	for step in 12:
		if p.size() <= most: break
		epsilon *= 1.8; p = simplify(stroke, epsilon)
	if p.size() > most: var n := p.size() - 1; p = [p[0]] + range(1, most - 1).map(func(i: int) -> Dictionary: return p[JS.round_i(float(i * n) / (most - 1))]) + [p[n]]
	return p.map(func(q: Dictionary) -> Dictionary: return {"x": q.x, "y": 0.0, "z": q.z})

# --------------------------------------------- changing the curve of speed ---

const N := Cam.ENVELOPE_POINTS
const CUT_GAP := 0.02
static func _ones() -> Array: var o := []; o.resize(N); o.fill(1.0); return o
static func flat_timing() -> Dictionary: return {"cuts": [], "envelopes": [_ones()]}
static func _level(v: Array) -> Array:
	var clean := v.map(func(x: float) -> float: return maxf(0.0, _f(x))); var mean := Cam._trapezoid(clean) / (clean.size() - 1); return clean.map(func(x: float) -> float: return 1.0 if mean <= 1e-9 else x / mean)
## A stretch pulled to a speed at `at` (0..1): the rest gives or takes what keeps the distance the same.
static func envelope_drag(envelope: Array, at: float, target: float, radius := 0.18) -> Array:
	var n := envelope.size(); var goal := maxf(0.0, _f(target)); var mid := clampf(_f(at), 0.0, 1.0); var flat := radius / 3.0; var w := []; var next := []; var bump := 0.0; var rest := 0.0
	for i in n:
		var d := absf(float(i) / (n - 1) - mid); w.append(1.0 if d <= flat else 0.0 if d >= radius else 0.5 * (1.0 + cos((d - flat) / (radius - flat) * PI)))
		next.append(maxf(0.0, envelope[i] * (1.0 - w[i]) + goal * w[i])); var share: float = (0.5 if i == 0 or i == n - 1 else 1.0) * next[i]
		if w[i] > 1e-9: bump += share
		else: rest += share
	var area := float(n - 1)
	if rest > 1e-9:
		var k := maxf(0.0, (area - bump) / rest)
		for i in n:
			if w[i] <= 1e-9: next[i] *= k
			elif area - bump < 0.0: next[i] *= area / bump
	elif bump > 1e-9: next = next.map(func(x: float) -> float: return x * (area / bump))
	else: next.fill(1.0)
	return next
static func _slice(e: Array, x0: float, x1: float) -> Array: return range(N).map(func(i: int) -> float: return Cam._env_value(e, x0 + (x1 - x0) * (float(i) / (N - 1))))
## The motion pinned where it already is at time u (0..1); the same timing when a pin is too near or nothing moves there.
static func insert_cut(timing: Variant, u: Variant) -> Variant:
	var base: Dictionary = flat_timing() if timing == null else timing; var t := _f(u, NAN)
	if not (t > CUT_GAP and t < 1.0 - CUT_GAP) or base.cuts.any(func(c: Dictionary) -> bool: return absf(c.t - t) < CUT_GAP): return timing
	var d := Cam.timing_progress(base, t); if not (d > 1e-6 and d < 1.0 - 1e-6): return timing
	var s := 0
	while s < base.cuts.size() and t > base.cuts[s].t: s += 1
	var a: float = base.cuts[s - 1].t if s else 0.0; var b: float = base.cuts[s].t if s < base.cuts.size() else 1.0; var local := (t - a) / (b - a); var e: Array = base.envelopes[s]
	return {"cuts": base.cuts.slice(0, s) + [{"t": t, "d": d}] + base.cuts.slice(s), "envelopes": base.envelopes.slice(0, s) + [_level(_slice(e, 0.0, local)), _level(_slice(e, local, 1.0))] + base.envelopes.slice(s + 1)}
static func remove_cut(timing: Variant, i: int) -> Variant:
	if timing == null or i < 0 or i >= timing.cuts.size(): return timing
	var bounds: Array = [{"t": 0.0, "d": 0.0}] + timing.cuts + [{"t": 1.0, "d": 1.0}]; var a: Dictionary = bounds[i]; var c: Dictionary = bounds[i + 1]; var b: Dictionary = bounds[i + 2]
	var lt: float = (c.t - a.t) / (b.t - a.t); var ls: float = (c.d - a.d) / (b.d - a.d); var rt := 1.0 - lt; var out := []
	for k in N:
		var x := float(k) / (N - 1)
		out.append(Cam._env_value(timing.envelopes[i], x / lt if lt > 1e-9 else 0.0) * (ls / maxf(1e-9, lt)) if x <= lt else Cam._env_value(timing.envelopes[i + 1], (x - lt) / rt if rt > 1e-9 else 0.0) * ((1.0 - ls) / maxf(1e-9, rt)))
	return {"cuts": timing.cuts.slice(0, i) + timing.cuts.slice(i + 1), "envelopes": timing.envelopes.slice(0, i) + [_level(out)] + timing.envelopes.slice(i + 2)}
