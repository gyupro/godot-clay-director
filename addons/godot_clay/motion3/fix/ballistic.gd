extends RefCounted
## Off the ground nothing but gravity acts on the body: over each flight the whole body moves so that its centre of mass rides the
## parabola from the frame before takeoff to the frame after landing, at constant speed over the ground. The limbs keep their pose and the
## frames on the ground their keys. A flight that needs more than MAX_FIX, or whose arc the gate turns down, keeps its frames and is
## reported. Ported from CozyClay 3.3.10 src/motion3/fix/ballistic.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Arc := preload("res://addons/godot_clay/motion3/qa/ballistic.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Flight := preload("res://addons/godot_clay/motion3/qa/flight_checks.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const Gate := preload("res://addons/godot_clay/motion3/fix/flight_gate.gd")
const TOUCH := 0.02               # a sole point or hand bone this near a support's top touches it
const RIDERS := ["root", "foot_l", "foot_r", "hand_l", "hand_r"]     # the channels that are world points riding the body

## True for a flight the fixes leave to QA's FLOAT: long enough to read, and its hips do not fall.
static func floats(m: Motion, a: int, b: int) -> bool: return b - a + 1 >= Flight.MIN_RUN and Style.missing_fall(m, a, b) > Style.FLOAT_LIMIT

static func _touches(m: Motion, i: int) -> bool:
	for side: String in ["Left", "Right"]: var sp := Ground.ground_sole(m, i, side); if minf(sp.heel.y, minf(sp.ball.y, sp.tip.y)) < TOUCH: return true
	for j: String in m.sk.index: if j.begins_with("LeftHand") or j.begins_with("RightHand"): var p: Vector3 = m.frames[i].s.P[m.sk.index[j]]; if p.y - Ground.ground_y(m, i, p) < TOUCH: return true
	return false

## Why a flight under MIN_RUN frames has no takeoff or landing the arc may hang from, or "".
static func _not_anchored(m: Motion, a: int, b: int) -> String:
	if b - a + 1 >= Flight.MIN_RUN: return ""
	if not _touches(m, a - 1): return "f%d before it touches no support (a sole or hand point within %s m of its top): the body is in the air already" % [a - 1 + m.f0, JS.num(TOUCH)]
	if not _touches(m, b + 1): return "f%d after it touches no support (a sole or hand point within %s m of its top): the body is still in the air" % [b + 1 + m.f0, JS.num(TOUCH)]
	var on := range(a, b + 1).filter(func(f: int) -> bool: return _touches(m, f)).map(func(f: int) -> String: return "f%d" % (f + m.f0))
	return "a sole or hand point is within %s m of a support top on %s inside it" % [JS.num(TOUCH), ", ".join(on)] if on.size() else ""

static func _centres(m: Motion, a: int, b: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for f in range(a - 1, b + 2): out.append(Com.body_centre(m.sk, m.frames[f].s))
	return out

static func _g(m: Motion) -> float: return 9.81 / (m.fps * m.fps)

## The shift per frame a..b that puts the centre of mass on the parabola.
static func _arc_shift(m: Motion, c: PackedVector3Array) -> PackedVector3Array:
	var y := PackedFloat64Array(); var out := PackedVector3Array(); var last := c.size() - 1
	for p in c: y.append(p.y)
	var arc: Variant = Arc.arc(y, 1, last - 1, _g(m), INF)
	if arc != null: for i in range(1, last): var p := c[0].lerp(c[last], i / float(last)) - c[i]; out.append(Vector3(p.x, arc.delta[i - 1], p.z))
	return out

## Flight fixes keep and put back whole channels over the frames a..b.
static func keep(m: Motion, names: Array, a: int, b: int) -> Dictionary:
	var out := {}
	for ch: String in names: if m.baked.has(ch): var t: Variant = m.baked[ch]; out[ch] = t.map(func(c: PackedFloat64Array) -> PackedFloat64Array: return c.slice(a + m.f0, b + m.f0 + 1)) if Ch.is_vec(t) else t.slice(a + m.f0, b + m.f0 + 1)
	return out
static func put_back(m: Motion, kept: Dictionary, a: int) -> void:
	for ch: String in kept:
		var t: Variant = kept[ch]; var parts: Array = t if Ch.is_vec(t) else [t]
		for p in parts.size(): for i in parts[p].size():
			if Ch.is_vec(t): m.baked[ch][p][a + m.f0 + i] = parts[p][i]
			else: m.baked[ch][a + m.f0 + i] = parts[p][i]

## Puts each flight on its parabola: {runs, frames, max, at, skipped?, how}, or null. prev is the report of the pass before the spin fix.
static func ballistic_fix(m: Motion, runs: Array, gate: Gate, prev: Variant = null) -> Variant:
	var done: Array = prev.at if prev != null else []; var at := []; var skipped := []; var frames := 0; var most: float = prev.max if prev != null else 0.0
	for r: Array in runs:
		var a: int = r[0]; var b: int = r[1]; var label := "f%d-f%d" % [a + m.f0, b + m.f0]; var worst := 0.0
		if not floats(m, a, b):
			var c := _centres(m, a, b); var d := _arc_shift(m, c)
			for v in d: worst = maxf(worst, v.length())
			var why: Variant = null; var steps := b - a + 2
			if worst > Arc.MAX_FIX: why = {}
			elif worst >= 1e-4:
				var loose := _not_anchored(m, a, b)
				if loose != "": why = {"contact": loose}
				else:
					var was := keep(m, RIDERS, a, b); var own := range(a + m.f0, b + m.f0 + 1)
					for i in d.size(): for ch: String in RIDERS: if m.baked.has(ch): Ch.add_vec(m.baked, ch, a + m.f0 + i, d[i])
					Compile.solve(m, own); why = gate.hit(m, a, b)
					if why != null: put_back(m, was, a); Compile.solve(m, own); c = _centres(m, a, b)
			else: worst = 0.0
			if why != null:
				var top := -INF; for p in c: top = maxf(top, p.y)
				var h := top - c[0].y; var row := {"at": label, "off": Ease.round4(worst), "apex": Ease.round4(_g(m) * steps * steps / 8.0), "fits": JS.round_i(sqrt(8.0 * h / _g(m))) if h > 0 else 0}
				row.merge(why); skipped.append(row); worst = 0.0
		if worst == 0.0 and not label in done: continue
		at.append(label); frames += b - a + 1; most = maxf(most, worst)
	if at.is_empty() and skipped.is_empty(): return null
	var out := {"runs": at.size(), "frames": frames, "max": Ease.round4(most), "at": at}
	if skipped.size(): out.skipped = skipped
	out.how = "the centre of mass follows the gravity parabola between takeoff and landing at constant horizontal speed" + ("; runs past %s m, or whose arc enters what the keyed flight did not (into) or loses a goal it met (lost) or adds a POP over POP_HARD on its push-off or impact (pops), or a flight under 4 frames whose frame before or after touches no support or whose own frames touch one (contact), keep their frames and are reported (apex g N^2 / 8 for N frames; fits: the frames the keyed apex needs)" % JS.num(Arc.MAX_FIX) if skipped.size() else "")
	return out
