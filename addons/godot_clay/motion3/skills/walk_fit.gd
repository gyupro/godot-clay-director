extends RefCounted
## walkTo's fit: `to` with `steps` walks where the steps walk, so the steps are fitted to end at `to` in a natural gait for the rig, or the
## walk is refused with what it would do and needs. A `to` against a body ends the walk clear of it instead.
## Ported from CozyClay 3.3.10 src/motion3/skills/walk-fit.js (AGPL-3.0-or-later), which says how its bands were found.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Walk := preload("res://addons/godot_clay/motion3/compiler/walk.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Stance := preload("res://addons/godot_clay/motion3/skills/stance.gd")
## A step of STEP legs (hip to ankle), the first of a two-step walk FIRST of it, CADENCE steps a second, and the step over the cadence within
## RATIO of WALK_RATIO legs x s, a person's walk ratio.
const STEP := [0.3, 0.85]
const FIRST := [0.18, 0.85]
const CADENCE := [1.0, 1.8]
const WALK_RATIO := 0.47
const RATIO := [0.7, 1.4]
const CHANGE := 0.1
const HEADING_TOL := 20.0
const REACH_TOL := 0.1
## A walk stops CLEAR legs before a low body (top under LOW legs) its `to` lies against, and where the standing body clears a higher one by GAP.
const CLEAR := 0.5
const SUPPORT := 0.12
const HEAD := 1.7
const AHEAD := 0.5000000000000001     # cos(60 deg)
const LOW := 0.65
const GAP := 0.05

static func r2(v: float) -> float: return JS.round_to(v, 2)
static func xz_text(p: Array) -> String: return "[%s]" % ", ".join(PackedStringArray(p.map(func(v: float) -> String: return JS.num(r2(v)))))
static func _n(v: float) -> String: return JS.num(r2(v))

## The feet's midpoint [x, z] once the walk's keys have played out.
static func walk_end_at(keys: Array) -> Array: var st := Walk.state_at(keys, INF); return [(st.foot_l[0] + st.foot_r[0]) / 2.0, (st.foot_l[2] + st.foot_r[2]) / 2.0]

static func _leg_of(sk: Sk) -> float: var p := sk.rest64; var x := sk.index; return V.ln(V.sub(p[x.LeftLeg], p[x.LeftUpLeg])) + V.ln(V.sub(p[x.LeftFoot], p[x.LeftLeg]))
static func _other_uses(ctx: Dictionary) -> Array: var use: Array = ctx.get("use", []); return range(use.size()).filter(func(j: int) -> bool: return j != ctx.index and use[j] is Dictionary and JS.is_num(use[j].get("f0"))).map(func(j: int) -> Dictionary: return use[j])
static func _own_key(k: Dictionary) -> bool: return str(k.get("src", "")).begins_with("keys[")

## The bodies a walk may end against: what a hand carries during it, the seat a later sitInSeat sits on, its back, the car, and their groups' parts.
static func _passable(ctx: Dictionary, end: float) -> Dictionary:
	var ids := {}
	for u: Dictionary in _other_uses(ctx):
		if u.f0 < ctx.f0 or u.get("skill") != "sitInSeat" or not u.get("args") is Dictionary: continue
		for name: String in ["seat", "seatBack", "car"]:
			var id: Variant = u.args.get(name)
			if not id is String: continue
			var up: Array = ctx.scene.objects.get(id, {}).get("ancestors", [])
			for part: String in Obj.parts_of(ctx.scene, up[-1] if up.size() else id): ids[part] = true
	var own: Dictionary = ctx.get("objects", {})
	for id: String in own: if own[id] is Dictionary and JS.is_num(own[id].get("grab")) and own[id].grab <= end and not (JS.is_num(own[id].get("release")) and own[id].release < ctx.f0): for part: String in Obj.parts_of(ctx.scene, id): ids[part] = true
	return ids

## Ground point p to a body's footprint: [distance, the nearest point].
static func _footprint(o: Dictionary, p: Array) -> Array:
	var r := Scene.rot64(o); var at := Scene.pos64(o); var h := Scene.half64(o); var dx: float = p[0] - at[0]; var dz: float = p[1] - at[2]
	var qx := maxf(-h[0], minf(h[0], r[0] * dx + r[6] * dz)); var qz := maxf(-h[2], minf(h[2], r[2] * dx + r[8] * dz)); var q := [at[0] + r[0] * qx + r[2] * qz, at[2] + r[6] * qx + r[8] * qz]
	return [V.hyp(p[0] - q[0], p[1] - q[1]), q]

## Where on the way from c0 (unit u) a walk toward a `to` at d stops clear of the bodies ahead: {t, at, near, gap}, or null.
static func _clear_stop(ctx: Dictionary, c0: Array, u: Array, d: float, skip: Dictionary, clear: float, h: float) -> Variant:
	var at := func(s: float) -> Array: return [c0[0] + u[0] * s, c0[1] + u[1] * s]
	var to: Array = at.call(d); var leg := _leg_of(ctx.sk); var ahead := []; var bodies: Dictionary = ctx.scene.objects
	for id: String in bodies:
		var o: Dictionary = bodies[id]; var top := Stance.top_of(o)
		if skip.has(id) or not Scene.pos64(o)[1] < HEAD or not top > SUPPORT: continue
		var fp := _footprint(o, to); var dist: float = fp[0]; var q: Array = fp[1]
		if dist < clear and (dist < 1e-6 or (q[0] - to[0]) * u[0] + (q[1] - to[1]) * u[1] >= AHEAD * dist): ahead.append({"id": id, "o": o, "dist": dist, "low": top < LOW * leg})
	if ahead.is_empty(): return null
	ahead = JS.sorted_by(ahead, func(b: Dictionary) -> float: return b.dist)
	var others := {}; var low := ahead.filter(func(b: Dictionary) -> bool: return b.low); var high := ahead.filter(func(b: Dictionary) -> bool: return not b.low)
	for id: String in bodies: if not high.any(func(b: Dictionary) -> bool: return b.id == id): others[id] = true
	var blocked := func(s: float) -> bool: return low.any(func(b: Dictionary) -> bool: return _footprint(b.o, at.call(s))[0] < clear) or (high.size() > 0 and Stance.stand_clearance(ctx.sk, ctx.scene, at.call(s), h, others) < GAP)
	if not blocked.call(d): return null
	var t := d
	while t > 0 and blocked.call(t): t -= 0.01
	return {"t": t, "at": at.call(t), "near": ahead[0].id, "gap": _footprint(ahead[0].o, at.call(t))[0]} if t > REACH_TOL else null

## The last frame a walk whose stepping ends at `from` may end at: the next skill's start, the next key of the spec or its objects, or the end.
static func _room_after(ctx: Dictionary, from: float) -> float:
	var out: float = ctx.fit.get("last", INF)
	for x: Dictionary in _other_uses(ctx): if x.f0 > ctx.f0: out = minf(out, x.f0)
	for k: Dictionary in ctx["keys"]: if k.f > from and _own_key(k): out = minf(out, k.f)
	for f: float in ctx.fit.get("busy", []): if f > from: out = minf(out, f)
	return out

static func _is(x: float, band: Array) -> bool: return x >= band[0] and x <= band[1]

## A walk with `to` and `steps` fitted in a natural gait when ctx.fit asks (correct.gd fit_walks): the stride, or the first step of a two-step
## walk, that ends the steps at `to`; else the step count nearest the walk ratio in the walk's own time, or later into frames nothing uses; else
## its own steps at their band's edge when they end within REACH_TOL; else a line in ctx.fit.refusals. -> {gen, adjust?}
static func fit_to(ctx: Dictionary, gen: Dictionary, c0: Array, d: float, bearing: float) -> Dictionary:
	var args: Dictionary = ctx.args; var steps: float = gen.steps; var h: Variant = args.heading[1] if args.get("heading") is Array else args.get("heading"); var off := 0.0
	if h != null: off = absf(fmod(fmod(h - bearing, 360.0) + 540.0, 360.0) - 180.0)
	if off > HEADING_TOL:
		ctx.fit.refusals.append("%s: heading %s points %d deg away from to %s (it lies at heading %d), so the walk would not go there; with to the walk turns toward it by itself: leave heading out, or give heading without to to walk that way" % [ctx.tag, JS.num(h), JS.round_i(off), xz_text(args.to), JS.round_i(bearing)])
		return {"gen": gen}
	var period: float = _or(gen, "period", 20.0)
	if args.get("steps") == null or args.get("arrive") != null or not steps >= 2: return {"gen": gen}
	var u := [V.sn(bearing * PI / 180.0), V.cs(bearing * PI / 180.0)]; var stop: Variant = null
	if not ctx.fit.get("no_stop", {}).has(ctx.index): stop = _clear_stop(ctx, c0, u, d, _passable(ctx, ctx.f0 + 16 + steps * period + 18), CLEAR * _leg_of(ctx.sk), bearing)
	var r: Dictionary = _fit_steps(ctx, gen, c0, u, stop.t, stop) if stop != null else {}
	if r.size() and not r.has("refuse"): ctx.fit.stopped[ctx.index] = true
	if r.is_empty() or r.has("refuse"): r = _fit_steps(ctx, gen, c0, u, d, null)
	if r.has("refuse"): ctx.fit.refusals.append(r.refuse)
	var out := {"gen": r.gen}
	if r.has("adjust"): out.adjust = r.adjust
	return out

static func _or(d: Dictionary, key: String, other: float) -> float: return d[key] if d.get(key) != null else other

## The stride, step count and cadence of a walk ending d along u from c0 (stop: the clear point it ends at): {gen, adjust?} or {gen, refuse}.
static func _fit_steps(ctx: Dictionary, gen: Dictionary, c0: Array, u: Array, d: float, stop: Variant) -> Dictionary:
	var args: Dictionary = ctx.args; var tag: String = ctx.tag; var sk: Sk = ctx.sk; var steps := int(gen.steps); var period := _or(gen, "period", 20.0); var swing := _or(gen, "swing", 14.0); var was := _or(gen, "step", 0.5); var first := _or(gen, "firstStep", 0.4)
	var to := xz_text(args.to); var target := "%s, %s m before %s (to %s is against it)" % [xz_text(stop.at), _n(stop.gap), stop.near, to] if stop != null else "to %s" % to
	var reach := func(g: Dictionary) -> Array: var e := walk_end_at(Walk.walk(g, ctx["keys"], sk, tag)); return [e, (e[0] - c0[0]) * u[0] + (e[1] - c0[1]) * u[1]]
	var been: Array = reach.call(gen); var end: Array = been[0]; var along: float = been[1]
	if absf(d - along) <= REACH_TOL: return {"gen": gen}
	var fps: float = ctx.get("fps", 24.0); var leg := _leg_of(sk); var nat := WALK_RATIO * leg; var span := steps * period
	var band := func(n: int) -> Array: return (STEP if n >= 3 else FIRST).map(func(x: float) -> float: return r2(x * leg))
	var p_lo := ceilf(fps / CADENCE[1]); var p_hi := floorf(fps / CADENCE[0])
	var stretch: bool = ctx.fit.get("stretch", false) and not _other_uses(ctx).any(func(x: Dictionary) -> bool: return x.f0 > ctx.f0) and not ctx["keys"].any(func(k: Dictionary) -> bool: return k.f > ctx.f0 and _own_key(k))
	# n steps: the period (its own, or the one that keeps the stepping time) and the stride that ends them at `to`; from 3 steps on the first
	# keeps its share of the stride unless args give it
	var rest := along - first - (steps - 2) * was; var share := first / was if args.get("firstStep") == null else 0.0
	var at := func(n: int, p_at: Variant = null) -> Dictionary:
		var p: float = p_at if p_at != null else period if stretch or n == steps else minf(maxf(p_hi, period), floorf(span / n)); var many := n >= 3
		var value := (d - rest - (0.0 if share else first)) / (share + n - 2) if many else d - rest; var lead := share * value if many and share else first
		return {"n": n, "p": p, "name": "step" if many else "firstStep", "value": value, "ratio": value * p / fps / nat, "ok": _is(value, band.call(n)) and _is(lead, band.call(2)) and (p == period or _is(p, [p_lo, p_hi]))}
	var own: Dictionary = at.call(steps); var most := mini(60, ceili(d / band.call(3)[0]) + 2); var pick: Variant = own if own.ok and _is(own.ratio, RATIO) else null; var short: Variant = null
	# nearest the walk ratio, a step count further from the one asked costing CHANGE of it a step
	var cost := func(c: Dictionary) -> float: return absf(log(c.ratio)) + CHANGE * absf(c.n - steps)
	var nearest := func(list: Array) -> Variant:
		var ok := JS.sorted_by(list.filter(func(c: Dictionary) -> bool: return c.ok), cost); return ok[0] if ok.size() else null
	if pick == null: pick = nearest.call(range(2, most + 1).map(func(n: int) -> Dictionary: return at.call(n)))
	if pick == null and not stretch:
		# more steps, ending later into frames nothing uses: the walk's own period, or the slowest natural one that ends in time
		var room := _room_after(ctx, ctx.f0 + 16 + span)
		pick = nearest.call(range(maxi(2, steps + 1), most + 1).map(func(n: int) -> Dictionary: return at.call(n, minf(period, floorf((room - ctx.f0 - 34) / n)))).filter(func(c: Dictionary) -> bool: return c.p >= p_lo and c.n * c.p > span))
	if pick == null:
		# the walk's own steps at their band's edge, when they end within REACH_TOL of `to`
		var b: Array = band.call(steps); var value := minf(b[1], maxf(b[0], own.value)); var ratio := value * period / fps / nat; var lead := share * value if steps >= 3 and share else first
		var g := gen.duplicate(); g[own.name] = r2(value)
		if steps >= 3 and share: g.firstStep = r2(lead)
		var left: float = d - reach.call(g)[1] if _is(ratio, RATIO) and _is(lead, band.call(2)) else INF
		if absf(left) <= REACH_TOL: pick = own.merged({"value": r2(value), "ratio": ratio}, true); short = left
	var sb: Array = band.call(3); var gait := "a natural gait (step %s..%s m, %s..%s steps a second: period %d..%d at %s fps" % [JS.num(sb[0]), JS.num(sb[1]), JS.num(CADENCE[0]), JS.num(CADENCE[1]), int(p_lo), int(p_hi), JS.num(fps)]
	var miss := "%s m %s %s (%s m away)" % [_n(absf(d - along)), "short of" if along < d else "past", "the point %s clear of %s before to %s" % [xz_text(stop.at), stop.near, to] if stop != null else "to %s" % to, _n(d)]
	if pick == null:
		# short: the fewest steps at the longest natural step, at the quickest natural cadence
		var n := 2 + ceili((d - rest - first) / sb[1] - 1e-9)
		var way := "in %s) that takes %d steps and %d frames of stepping or more (the walk would end at f%d or later, not f%s): leave steps%s out (walkTo picks the count), or give steps: %d and room for the walk before what follows" % [gait, n, int(n * p_lo), int(ctx.f0 + 16 + n * p_lo + 18), JS.num(ctx.f0 + 16 + span + 18), "" if args.get("step") == null else " and step", n] if along < d \
			else "no natural step count ends there: leave steps out (walkTo picks the count)"
		return {"gen": gen, "refuse": "%s: steps %d at period %s (%s frames of stepping) walk %s m and end at %s, %s; %s" % [tag, steps, JS.num(period), JS.num(span), _n(along), xz_text(end), miss, way]}
	var timed := {} if pick.p == period else {"period": pick.p, "swing": maxf(2.0, minf(pick.p - 1, JS.round_i(swing * pick.p / period)))}
	var lead_too: bool = pick.n >= 3 and share > 0
	var strides := func(v: float) -> Dictionary: return {pick.name: r2(v), "firstStep": r2(share * v)} if lead_too else {pick.name: r2(v)}
	var fitted := gen.merged({"steps": pick.n}, true).merged(timed, true).merged(strides.call(pick.value), true)
	if short == null: var left: float = d - reach.call(fitted)[1]; if absf(left) > 0.02: fitted.merge(strides.call(pick.value + left / (share + pick.n - 2 if pick.n >= 3 else 1.0)), true)
	var v: float = fitted[pick.name]; var dflt := was if pick.name == "step" else first; var e0: float = ctx.f0 + 16 + span + 18; var e1: float = ctx.f0 + 16 + pick.n * pick.p + 18; var changes := []
	if pick.n != steps: changes.append("steps %d -> %d" % [steps, pick.n])
	if timed.size(): changes.append("period %s -> %s (swing %s -> %s)" % [JS.num(period), JS.num(timed.period), JS.num(swing), JS.num(timed.swing)])
	changes.append("%s %s -> %s m" % [pick.name, JS.num(dflt), JS.num(v)])
	if lead_too and fitted.firstStep != first: changes.append("firstStep %s -> %s m" % [JS.num(first), JS.num(fitted.firstStep)])
	var when := "" if e1 == e0 else "; it ends f%s, not f%s (%s)" % [JS.num(e1), JS.num(e0), "nothing follows it" if stretch else "nothing uses f%s-f%s" % [JS.num(e0 + 1), JS.num(e1)] if e1 > e0 else "the pose holds to f%s" % JS.num(e0)]
	var needs := "steps %d would need a %s of %s m at %s steps a second" % [steps, own.name, _n(own.value), _n(fps / period)]
	var why := " (%s; %s)" % [gait, needs] if short != null else " (at %s %s they walk %s of %s m)" % [pick.name, JS.num(dflt), _n(along), _n(d)] if pick.n == steps and timed.is_empty() else " in %s; %s)%s" % [gait, needs, when]
	var ends := "end at %s" % target if short == null else "end %s m %s %s, the %s natural step" % [_n(absf(short)), "short of" if short > 0 else "past", target, "longest" if short > 0 else "shortest"]
	var changed := {}
	if pick.n != steps: changed.steps = pick.n
	changed.merge(timed); changed[pick.name] = v
	if lead_too and fitted.firstStep != first: changed.firstStep = fitted.firstStep
	return {"gen": fitted, "adjust": {"args": changed, "note": "%s: %s, so steps %d %s%s" % [tag, ", ".join(PackedStringArray(changes)), pick.n, ends, why]}}
