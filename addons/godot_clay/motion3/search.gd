extends RefCounted
## Values for the open parameters of a spec (open_params.gd), deterministic: the midpoint first, a grid (one parameter) or a Halton set (several), then a
## shrinking pattern search around the best, at most spec.search.budget (default 32, at most 64) compiles, stopping at the first value with QA 0.
## Each trial compiles only the frames the parameters can change. Ported from CozyClay 3.3.10 src/motion3/search.js (AGPL-3.0-or-later).

const Own := preload("res://addons/godot_clay/motion3/search.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Open := preload("res://addons/godot_clay/motion3/open_params.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const QA := preload("res://addons/godot_clay/motion3/qa/index.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Flight := preload("res://addons/godot_clay/motion3/qa/flight_checks.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const PRIMES := [2, 3, 5, 7, 11, 13, 17, 19, 23, 29]
const ROOM := 8                    # frames a window keeps on each side of what changes
const REFUSED := 1e9               # the cost of values the validator refuses

var _spec: Dictionary; var _params: Array; var _ctx: Dictionary; var _prepare: Callable; var _seen := {}; var _window: Variant = null
var evals := 0; var budget := 32; var best: Array = []; var cost := INF; var error := ""

static func _snap(p: Dictionary, x: float) -> float: var v := clampf(x, p.lo, p.hi); return float(JS.round_i(v)) if p.int else JS.round_to(v, 4)

## Halton point i (1-based) in [0, 1]^k.
static func _halton(i: int, k: int) -> Array:
	var out := []
	for d in k:
		var f := 1.0; var r := 0.0; var n := i; var p: int = PRIMES[d % PRIMES.size()]
		while n > 0: f /= p; r += f * (n % p); n = n / p
		out.append(r)
	return out

## The expanded spec with these values, or null when it is refused (`error` says why).
func _expand(values: Array) -> Variant:
	var r: Dictionary = _prepare.call(Open.resolve(_spec, _params, values))
	if r.has("error"): error = r.error; return null
	return r.full

static func _parts(s: Dictionary) -> String: var o := s.duplicate(); o.erase("keys"); o.erase("generators"); return JS.json(o)
func _bake(s: Dictionary) -> Dictionary: return Ch.bake_channels(Walk.expand_generators(s, _ctx.sk), int(s.frames), Ch.flow_options(s.get("flow")))

## The first and last frame two baked channels differ at, or empty.
static func _differ(x: Variant, y: Variant, n: int) -> Array:
	if x == null or y == null: return [0, n - 1]
	var a := -1; var b := -1; var plain := x is PackedFloat64Array and y is PackedFloat64Array; var vec: bool = Ch.is_vec(x) and Ch.is_vec(y) and x.size() == y.size()
	for f in n:
		var same := false
		if plain: same = x[f] == y[f]
		elif vec: same = range(x.size()).all(func(i: int) -> bool: return x[i][f] == y[i][f])
		else: same = JS.same(Ch.at(x, f), Ch.at(y, f))
		if not same: a = f if a < 0 else a; b = f
	return [a, b] if a >= 0 else []

## Frames a parameter can change (baked channels differ between its ends), or null for all.
func _dirty(mid: Array) -> Variant:
	var base: Variant = _expand(mid)
	if base == null: return null
	var b0 := _bake(base); var said := _parts(base); var a := 1 << 30; var b := -1; var n := int(_spec.frames)
	for i in _params.size(): for end: float in [_params[i].lo, _params[i].hi]:
		var v := mid.duplicate(); v[i] = _snap(_params[i], end); var s: Variant = _expand(v)
		if s == null or _parts(s) != said: return null
		var b1 := _bake(s)
		for ch: String in b0.merged(b1): var d := _differ(b0.get(ch), b1.get(ch), n); if d.size(): a = mini(a, d[0]); b = maxi(b, d[1])
	return null if a > b else [maxi(0, a - ROOM), mini(n - 1, b + ROOM)]

## The window widened to hold, 8 frames past each end, every air run it reaches: a window that cuts a flight compiles another take.
func _hold_flights(window: Variant, mid: Array) -> Variant:
	var spec: Variant = _expand(mid) if error == "" else null
	if window == null or spec == null: return window
	var m := Compile.compile_motion({"fps": 24}.merged(spec, true), _ctx.sk, _ctx.scene, {"fixes": false})
	if m.error != "": error = m.error; return null
	var runs := Style.air_runs(m, JS.dict(spec.get("checks")).get("supports", [])).filter(func(r: Array) -> bool: return r[1] - r[0] + 1 >= Flight.MIN_FLIGHT); var a: int = window[0]; var b: int = window[1]; var grew := true
	while grew:
		grew = false
		for r: Array in runs:
			var na := maxi(0, mini(a, r[0] - ROOM)); var nb := mini(int(spec.frames) - 1, maxi(b, r[1] + ROOM))
			if r[0] <= b and r[1] >= a and (na != a or nb != b): a = na; b = nb; grew = true
	return [a, b]

func _evaluate(values: Array) -> void:
	var key := JS.json(values)
	if _seen.has(key) or evals >= budget: return
	evals += 1; _seen[key] = true; var full: Variant = _expand(values); var c := REFUSED
	if full != null:
		var m := Compile.compile_motion({"fps": 24}.merged(full, true), _ctx.sk, _ctx.scene, {"window": _window} if _window != null else {})
		if m.error == "":
			c = 0.0
			for g: Dictionary in QA.run_motion_qa(m, full, {"explain": false}).groups: c += Sev.weight_of(g)
	if best.is_empty() or c < cost: best = values; cost = c

func _done() -> bool: return cost == 0 or evals >= budget

func _run() -> void:
	var mid := _params.map(func(p: Dictionary) -> float: return _snap(p, (p.lo + p.hi) / 2.0)); var wide: Variant = _dirty(mid)
	_window = _hold_flights(wide, mid)
	if error != "": return
	_evaluate(mid); var k := _params.size()
	var coarse := [4, 3, 5, 2, 6, 1, 7, 0, 8].map(func(i: int) -> Array: return [i / 8.0]) if k == 1 else range(mini(budget >> 1, 8 * k)).map(func(i: int) -> Array: return _halton(i + 1, k))
	for u: Array in coarse:
		if _done(): break
		_evaluate(range(k).map(func(d: int) -> float: return _snap(_params[d], _params[d].lo + (_params[d].hi - _params[d].lo) * u[d])))
	# pattern search around the best, halving the step
	var step := _params.map(func(p: Dictionary) -> float: return (p.hi - p.lo) / 8.0)
	while not _done() and range(k).any(func(d: int) -> bool: return step[d] > (0.5 if _params[d].int else (_params[d].hi - _params[d].lo) * 1e-3)):
		var moved := false
		for d in k:
			if _done(): break
			for sg: float in [-1.0, 1.0]:
				var v := best.duplicate(); v[d] = _snap(_params[d], v[d] + sg * step[d]); var before := cost; _evaluate(v)
				if cost < before: moved = true
		if not moved: step = step.map(func(s: float) -> float: return s / 2.0)

## {spec: with the chosen values, search: {values: {path: value}, evals, cost (0 = clean), window, ms}} or {error}. prepare(spec) -> {full: the expanded
## and validated spec} or {error}; ctx: {sk, scene}.
static func search_params(spec: Dictionary, params: Array, ctx: Dictionary, prepare: Callable) -> Dictionary:
	var t0 := Time.get_ticks_msec(); var s := Own.new(); s._spec = spec; s._params = params; s._ctx = ctx; s._prepare = prepare; var asked: Variant = JS.field(spec.get("search"), "budget")
	s.budget = clampi(JS.round_i(asked), 1, 64) if JS.is_num(asked) else 32
	s._run()
	if s.best.is_empty(): return {"error": s.error}
	var values := {}
	for i in params.size(): values[Open.path_text(params[i].path)] = s.best[i]
	return {"spec": Open.resolve(spec, params, s.best), "search": {"values": values, "evals": s.evals, "cost": JS.round_to(s.cost, 2), "window": s._window, "ms": Time.get_ticks_msec() - t0}}
