extends RefCounted
## walkTo {to, arrive}: the engine picks the cadence. A use[i] walkTo with arrive (the frame the walk should end by, feet together) and none of steps, period,
## step, swing gets them planned before the skills expand: every step count and period whose walk ends by arrive, a person's walk ratio first, then using the
## time given; each candidate is compiled on a probe spec (what comes up to the walk, the walk, nothing after it) and the first with no POP, REACH, SLIDE,
## FLOAT, FLIP or KNEE issue in its frames wins. When no walk ends by arrive the earliest clean one is taken and the note says what the request needs.
## Ported from CozyClay 3.3.10 src/motion3/walk-plan.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Skills := preload("res://addons/godot_clay/motion3/skills/index.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Frames := preload("res://addons/godot_clay/motion3/skills/frames_auto.gd")
const UseShape := preload("res://addons/godot_clay/motion3/use_shape.gd")
const WALK_RATIO := 9.7
const STRIDE_MIN := 0.25
const STRIDE_MAX := 0.75
const SWING := 0.88
const SLOW := 0.5
const TRIALS := 22
const CARRY_TRIALS := 6             # a spec that carries an object: the probe leaves it out, so the issues past the best on-time walks say little
const LATE := 4
const FPS := 24.0
const FIRST_PERIOD := 9
const LAST_PERIOD := 24
const PLANNED := ["steps", "period", "step", "swing"]
const WALK_KINDS := ["POP", "REACH", "SLIDE", "FLOAT", "FLIP", "KNEE"]
const KEPT := 64

static func _r2(x: float) -> float: return JS.round_to(x, 2)

## An object the body carries: keyed along a path or gripped as a prop (a door on its pivot is not).
static func _carries(spec: Dictionary) -> bool: return JS.dict(spec.get("objects")).values().any(func(o: Variant) -> bool: return o is Dictionary and (JS.list(o.get("keys")).size() > 0 or bool(o.get("prop"))))

static func _plans(u: Variant) -> bool:
	if not u is Dictionary or not JS.same(u.get("skill"), "walkTo") or not u.get("args") is Dictionary: return false
	var a: Dictionary = u.args; return JS.is_int(a.get("arrive")) and a.get("to") is Array and a.to.size() >= 2 and a.to.all(JS.is_num) and JS.is_num(u.get("f0")) and not PLANNED.any(func(k: String) -> bool: return a.has(k)) and not a.values().any(func(v: Variant) -> bool: return v is Dictionary)

## The strides of an n-step walk over d m: [first, step], or empty when no stride fits.
static func _strides(d: float, n: int) -> Array:
	if n == 2: return [d, d] if d >= STRIDE_MIN and d <= STRIDE_MAX else []
	var first := minf(0.62, maxf(0.3, (0.8 * d) / (n - 2 + 0.8))); var step := (d - first) / (n - 2)
	return [first, step] if step >= STRIDE_MIN and step <= STRIDE_MAX else []

## Candidates for a walk of d m from f0, best first: [on time (ending by arrive) by their score, late ones by their end].
static func _candidates(d: float, f0: int, arrive: int) -> Array:
	var in_time := []; var late := []; var by := func(c: Dictionary) -> float: return c.score
	for period in range(FIRST_PERIOD, LAST_PERIOD + 1): for n in range(2, 41):
		var s := _strides(d, n)
		if s.is_empty(): continue
		var end := f0 + 16 + n * period + 18; var v: float = (s[1] * FPS) / period; var ratio := absf(log((s[1] * period) / WALK_RATIO)); var idle := maxf(0.0, arrive - end) / maxf(1.0, arrive - f0)
		var c := {"args": {"steps": n, "period": period, "swing": JS.round_i(SWING * period), "step": _r2(s[1]), "firstStep": _r2(s[0])}, "end": end, "v": v, "late": end > arrive, "score": ratio + 1.5 * idle + maxf(0.0, SLOW - v) * 4.0}
		(late if c.late else in_time).append(c)
	return [JS.sorted_by(in_time, by), JS.sorted_by(JS.sorted_by(late, by), func(c: Dictionary) -> float: return c.end)]

## A quick walk's other shapes: a longer swing, with a longer first stride, a lower lift, or both.
static func _variants(c: Dictionary, d: float) -> Array:
	var a: Dictionary = c.args; var shapes := [{}]; var long := {"firstStep": 0.62, "step": _r2((d - 0.62) / (a.steps - 2))} if a.steps > 2 and a.firstStep < 0.62 else {}
	if long.size(): shapes.append(long)
	shapes.append({"lift": 0.06})
	if long.size(): shapes.append(long.merged({"lift": 0.06}))
	return shapes.map(func(x: Dictionary) -> Dictionary: return c.merged({"args": a.merged({"swing": JS.round_i(0.8 * a.period)}, true).merged(x, true)}, true)).filter(func(v: Dictionary) -> bool: return v.args.step >= STRIDE_MIN and v.args.step <= STRIDE_MAX)

## How many issues of the kinds a cadence causes a probe has in the walk's own frames. An arm's REACH is not one: the probe has no moving objects.
static func _issues(groups: Array, f0: int, end: int) -> int:
	var n := 0
	for g: Dictionary in groups: if g.kind in WALK_KINDS and not (g.kind == "REACH" and str(g.subject).begins_with("arm_")) and g.last >= f0 and g.first <= end: n += g.count
	return n

## The state the keys and skills before use[i] leave at its start and the frames those skills end at: {state, ends}, or null.
static func _start(spec: Dictionary, before: Array, f0: float, ctx: Dictionary) -> Variant:
	var r := Skills.expand_use(spec.merged({"frames": 20000, "use": before}, true), {"sk": ctx.sk, "scene": ctx.scene, "lenient": true})
	if r.has("error"): return null
	var st := Walk.state_at(JS.list(r.spec.get("keys")).filter(func(k: Variant) -> bool: return k is Dictionary and JS.is_num(k.get("f")) and k.get("set") is Dictionary), f0)
	return {"state": st, "ends": r.used.map(func(u: Dictionary) -> int: return u.end)} if JS.is_vec3(st.get("foot_l")) and JS.is_vec3(st.get("foot_r")) else null

## An impossible fixed timeline cannot benefit from cadence search. Open skill starts may still be resolved later.
## Only requests that would plan a walk are checked here; all other validation stays in the normal pipeline.
static func timeline_problem(spec: Dictionary) -> String:
	var uses := JS.list(spec.get("use"))
	if not uses.any(_plans): return ""
	var frames: Variant = spec.get("frames", "auto")
	var automatic: bool = frames is String and frames == "auto"
	if not automatic and (not JS.is_int(frames) or frames < 1 or frames > Frames.MAX_FRAMES):
		return "spec.frames must be an integer 1..%d or \"auto\", got %s" % [Frames.MAX_FRAMES, JS.got(spec, "frames")]
	var last := Frames.MAX_FRAMES - 1 if automatic else int(frames) - 1
	for i in uses.size():
		var start: Variant = JS.field(uses[i], "f0")
		if not (start is int or start is float): continue
		if not JS.is_int(start) or start < 0:
			return "use[%d].f0 must be an integer frame, 0 or more (the frame the skill starts at), got %s\n%s" % [i, JS.raw(uses[i], "f0"), UseShape.repair_line("use[%d].f0" % i, JS.field(uses[i], "skill"))]
		if start > last: return "use[%d].f0 must be an integer frame within 0..%d, got %s" % [i, last, JS.json(start)]
	return ""

## [{i, args, end, note}] for every walkTo with arrive. ctx: {sk, scene, trial: a spec -> the QA groups of its compile, or null when it does not compile}.
static func plan_walks(spec: Variant, ctx: Dictionary) -> Array:
	var plans := []; var uses := JS.list(JS.field(spec, "use"))
	if not uses.any(_plans) or timeline_problem(spec) != "": return plans
	var trials := CARRY_TRIALS if _carries(spec) else TRIALS; var cache: Dictionary = ctx.sk.cache.get_or_add("walk_plans", {})
	for i in uses.size():
		var u: Variant = uses[i]
		if not _plans(u): continue
		var key := JS.json([spec.get("keys"), uses.slice(0, i + 1), spec.get("anchors"), spec.get("props"), spec.get("fits"), spec.get("fix"), trials]) + str(hash(ctx.scene.get("objects")))
		if cache.has(key): plans.append(cache[key]); continue
		var plan := _plan(spec, uses, i, ctx, trials)
		if plan.is_empty(): continue
		if cache.size() >= KEPT: cache.erase(cache.keys()[0])
		cache[key] = plan; plans.append(plan)
	return plans

static func _plan(spec: Dictionary, uses: Array, i: int, ctx: Dictionary, trials: int) -> Dictionary:
	var u: Dictionary = uses[i]; var f0 := int(u.f0); var arrive := int(u.args.arrive); var before := uses.slice(0, i).filter(func(x: Variant) -> bool: return x is Dictionary and JS.is_num(x.get("f0")) and x.f0 < f0); var from: Variant = _start(spec, before, f0, ctx)
	if from == null: return {}
	var l: Array = from.state.foot_l; var r: Array = from.state.foot_r; var to: Array = u.args.to; var gx: float = to[0] - (l[0] + r[0]) / 2.0; var gz: float = to[-1] - (l[2] + r[2]) / 2.0; var d := sqrt(gx * gx + gz * gz)
	var all := _candidates(d, f0, arrive); var on_time: Array = all[0]; var late: Array = all[1]; var order := on_time.slice(0, 6)
	for c: Dictionary in on_time.slice(0, 3): order.append_array(_variants(c, d))
	order = order.slice(0, TRIALS - LATE); order.append_array(late.slice(0, TRIALS - order.size()))
	var chosen: Variant = null; var best: Variant = null; var least := INF; var tried := 0; var on_tried := 0
	for c: Dictionary in order.slice(0, trials):
		var last: int = c.end
		for e: int in from.ends: last = maxi(last, e)
		var probe := {"schema": spec.get("schema"), "fps": spec.get("fps", FPS), "frames": last + 1, "keys": JS.list(spec.get("keys")).filter(func(k: Variant) -> bool: return JS.is_num(JS.field(k, "f")) and k.f <= last), "use": before + [u.merged({"args": u.args.merged(c.args, true)}, true)]}
		for part: String in ["anchors", "props", "fits", "fix"]: if spec.has(part): probe[part] = spec[part]
		var groups: Variant = ctx.trial.call(probe); var n: float = INF if groups == null else float(_issues(groups, f0, c.end)); tried += 1; on_tried += 0 if c.late else 1
		if best == null or n < least: best = c; least = n
		if n == 0: chosen = c; break
	if chosen == null: chosen = best if least < INF else on_time[0] if on_time.size() else late[0] if late.size() else null
	if chosen == null: return {}
	var a: Dictionary = chosen.args; var note := "use[%d] walkTo arrive f%d: steps %d, period %d, swing %d, step %s m, firstStep %s m%s (%s m/s), ends f%d" % [i, arrive, a.steps, a.period, a.swing, JS.num(a.step), JS.num(a.firstStep), ", lift %s m" % JS.num(a.lift) if a.has("lift") else "", JS.num(_r2(chosen.v)), chosen.end]
	if chosen.late:
		var why := "the %d walks tried that end by f%d pop or miss a foot" % [on_tried, arrive] if on_time.size() else "even the quickest walk over %s m (a step every %d frames, strides up to %s m, 34 frames to start and stop) ends f%d" % [JS.num(_r2(d)), FIRST_PERIOD, JS.num(STRIDE_MAX), late[0].end]
		note += "; f%d is too soon: %s; give arrive >= f%d or a shorter distance" % [arrive, why, chosen.end]
	if is_same(best, chosen) and least > 0: note += "; no candidate walked clean (%s issues in its frames)" % ("Infinity" if least == INF else JS.num(least))
	return {"i": i, "args": a, "end": chosen.end, "note": "%s (%d checked)" % [note, tried]}

## The spec with every planned walk's args filled in; the spec itself when there is none.
static func apply_walk_plans(spec: Variant, plans: Array) -> Variant:
	if plans.is_empty(): return spec
	var use: Array = spec.use.duplicate()
	for p: Dictionary in plans: use[p.i] = use[p.i].merged({"args": use[p.i].args.merged(p.args, true)}, true)
	return spec.merged({"use": use}, true)
