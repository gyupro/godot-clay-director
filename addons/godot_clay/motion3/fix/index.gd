extends RefCounted
## The deterministic auto-fixes the compiler applies after the first solve (spec.fix; false turns all off). Each edits the baked channels or
## the per-frame arm offsets and solves only the frames it touched, so QA still measures the final frames; every fix reports what it did.
##   retime       speed spikes get more frames from the neighbouring keys; an air run that falls stays as keyed
##   slide        soles up onto the floor, planted heels and balls held, a turning foot pivots on them, a flat one keeps its heading
##   reach        wrists past the arm's reach go onto it softly; hips down for the ankles; the body leans to a pinned target
##   clear        swinging feet out of scene bodies
##   grasp        a holding hand's fingers close on what it holds, the second hand holds the other side
##   penetration  hands pushed out of scene boxes up to this many metres (true: 0.02)
##   self         arms out of the rest of the body: the elbow plan and pushes (self.gd), then the repair (self_repair.gd)
##   person       arms out of the other characters
##   ballistic, spin   a flight's centre of mass on the gravity parabola, its turn at constant angular momentum
##   stance       a standIdle stance slides out of a scene body (when the skills expand)
## Ported from CozyClay 3.3.10 src/motion3/fix/index.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Flight := preload("res://addons/godot_clay/motion3/qa/flight_checks.gd")
const Verdict := preload("res://addons/godot_clay/motion3/qa/verdict.gd")
const QaOf := preload("res://addons/godot_clay/motion3/fix/qa_of.gd")
const Retime := preload("res://addons/godot_clay/motion3/fix/retime.gd")
const Ground := preload("res://addons/godot_clay/motion3/fix/ground.gd")
const Reach := preload("res://addons/godot_clay/motion3/fix/reach.gd")
const ReachBody := preload("res://addons/godot_clay/motion3/fix/reach_body.gd")
const Turn := preload("res://addons/godot_clay/motion3/fix/turn.gd")
const Slide := preload("res://addons/godot_clay/motion3/fix/slide.gd")
const Clear := preload("res://addons/godot_clay/motion3/fix/clear.gd")
const OtherHand := preload("res://addons/godot_clay/motion3/fix/other_hand.gd")
const Push := preload("res://addons/godot_clay/motion3/fix/push.gd")
const SelfClear := preload("res://addons/godot_clay/motion3/fix/self.gd")
const SelfRepair := preload("res://addons/godot_clay/motion3/fix/self_repair.gd")
const Person := preload("res://addons/godot_clay/motion3/fix/person.gd")
const Ballistic := preload("res://addons/godot_clay/motion3/fix/ballistic.gd")
const Spin := preload("res://addons/godot_clay/motion3/fix/spin.gd")
const Gate := preload("res://addons/godot_clay/motion3/fix/flight_gate.gd")
const FIX_KEYS := ["reach", "slide", "clear", "penetration", "self", "retime", "stance", "grasp", "person", "ballistic", "spin"]
const MOVED := ["root", "foot_l", "foot_r"]      # the keyed channels a flight fix moves that QA KEY compares with the keys
const ARMS := ["push", "swivel", "skin_push", "fk_arm"]
const KEPT := ["keys", "baked", "bake", "auto", "busy", "idle", "time_map", "flight_runs", "flight_pops", "flight_moved", "self_keys"]

## Each fix on or off; penetration is the depth in metres (0..0.05) hands are pushed out of.
static func fix_options(fix: Variant) -> Dictionary:
	var out := {}; var off: bool = fix is bool and fix == false; var own: Dictionary = fix if fix is Dictionary else {}
	for k: String in FIX_KEYS: var v: Variant = own.get(k); out[k] = not off and not (v is bool and v == false)
	var pen: Variant = own.get("penetration")
	out.penetration = 0.02 if pen is bool and pen else clampf(pen, 0.0, 0.05) if pen is float or pen is int else 0.0
	if off: out.penetration = 0.0
	return out

static func _supports(m: Motion) -> Array: return m.spec.get("checks", {}).get("supports", [])
static func _falling(m: Motion) -> Array: return Flight.falling_runs(m, Style.air_runs(m, _supports(m)))
static func _length(r: Array) -> int: return r[1] - r[0] + 1
static func _spans(runs: Array) -> String: return ", ".join(runs.map(func(r: Array) -> String: return "f%d-f%d" % r))
static func _fast(fixed: Dictionary) -> int: return fixed.get("retime", {}).get("stillFast", 0)
## The flights of under MIN_RUN frames the arc moves.
static func _arcs(fixed: Dictionary) -> int:
	return fixed.get("ballistic", {}).get("at", []).filter(func(s: String) -> bool: var p := s.substr(1).split("-f"); return p[1].to_int() - p[0].to_int() + 1 < Flight.MIN_RUN).size()

## Runs the enabled fixes and returns their reports. opts: whole (false on a window: no retime), repair (false: no self repair).
## A falling run the final frames have that retime moved starts the fixes again from the keys, once, with that run's key interval kept as
## keyed; the take with such holds, and those of the first solve's 3-frame falls, stands only where QA is no worse than without them.
static func apply_fixes(m: Motion, fix: Dictionary, opts := {}) -> Dictionary:
	var keys := m.keys; var short: Array = _falling(m).filter(func(r: Array) -> bool: return _length(r) < Flight.MIN_RUN) if fix.retime and opts.get("whole", true) else []
	var note := {}; var first := _run_fixes(m, fix, opts, [], short, note); var missed := _retimed_air(m) if first.has("retime") else []
	if missed.is_empty() and short.is_empty(): return first
	var held := first; var air := []
	if missed.size():
		var prev := _snapshot(m); var same: bool = note.same; var again := _from_keys(m, fix, opts, keys, missed, short, note)
		if _fast(again) <= _fast(first):
			if again.has("retime"):
				var left := _retimed_air(m); again.retime.air = "kept the key intervals of %s as keyed: a later fix made an air run there%s" % [_spans(missed), "; %s still re-timed" % _spans(left) if left.size() else ""]
			held = again; air = missed
		else:
			_restore(m, prev); note.same = same
			held.retime.air = "re-timed %s, an air run a later fix made: keeping its key interval as keyed left %d frames too fast against %d" % [_spans(missed), _fast(again), _fast(first)]
		if air.is_empty() and short.is_empty(): return held
	# retime read the same windows and times without those holds: the take without them is this one
	if note.same: return held
	var runs := _spans(JS.sorted_by(short + air, func(r: Array) -> int: return r[0])); var was := _snapshot(m); var plain := _from_keys(m, fix, opts, keys, [], [], {})
	if not plain.has("retime") and not held.has("retime"): return plain
	var keep := func(why: String) -> Dictionary:
		_restore(m, was)
		if held.has("retime"): held.retime.held = "kept the key intervals of %s as keyed: %s" % [runs, why]
		return held
	if _arcs(plain) < _arcs(held): return keep.call("without them the arc moves %d flights of under %d frames against %d" % [_arcs(plain), Flight.MIN_RUN, _arcs(held)])
	var without := QaOf.qa_of(m); var mine := _snapshot(m); _restore(m, was); var with_hold := QaOf.qa_of(m)
	if Verdict.no_worse(with_hold, without): return keep.call("QA no worse than without (pipeline.js keptRetime's rule)")
	_restore(m, mine); var v := Verdict.compare(with_hold, without)
	if plain.has("retime"): plain.retime.air = "re-timed %s as well: holding their key intervals as keyed read worse on QA (summed severity %s -> %s, problems %d -> %d)" % [runs, JS.num(v.sev[1]), JS.num(v.sev[0]), v.problems[1], v.problems[0]]
	return plain

## What a fix pass leaves in the motion, for _restore: a later pass bakes new channels, so the kept ones stand untouched.
static func _snapshot(m: Motion) -> Dictionary:
	var out := {"frames": m.frames.duplicate(), "maps": {}, "own": {}}
	for name: String in KEPT: out.own[name] = m.get(name)
	for name: String in ARMS: out.maps[name] = {"l": m.get(name).l.duplicate(), "r": m.get(name).r.duplicate()}
	for name: String in ["sockets", "rims", "supports"]: out.maps[name] = m.get(name).duplicate()
	return out
static func _restore(m: Motion, s: Dictionary) -> void:
	for name: String in s.own: m.set(name, s.own[name])
	for name: String in s.maps: m.set(name, s.maps[name].duplicate(true) if name in ARMS else s.maps[name].duplicate())
	m.frames = s.frames.duplicate()

## The fixes again from `keys` on a fresh solve, retime keeping the key intervals of `air` and `short` too.
static func _from_keys(m: Motion, fix: Dictionary, opts: Dictionary, keys: Array, air: Array, short: Array, note: Dictionary) -> Dictionary:
	m.time_map = null; m.flight_pops = {}; m.flight_moved = {}; m.flight_runs = []; m.self_keys = []
	for name: String in ARMS: m.set(name, {"l": {}, "r": {}})
	Compile.rebake(m, keys); Compile.solve(m, Compile.all_frames(m))
	return _run_fixes(m, fix, opts, air, short, note)

## The take's falling air runs whose frames retime moved, as frames before the retime.
static func _retimed_air(m: Motion) -> Array:
	var n := m.frames.size(); var out := []
	if m.time_map == null: return out
	# the frame before the retime that frame g of the take shows (the map is increasing)
	var from := func(g: float) -> float:
		var lo := 0.0; var hi := n - 1.0
		for i in 40:
			var mid := (lo + hi) / 2.0
			if m.time_map.call(mid) < g: lo = mid
			else: hi = mid
		return lo
	for r: Array in _falling(m):
		if range(maxi(0, r[0] - 1), mini(n - 1, r[1] + 1) + 1).any(func(f: int) -> bool: return absf(m.time_map.call(float(f)) - f) > 1e-9): out.append([maxi(0, floori(from.call(float(r[0])))), mini(n - 1, ceili(from.call(float(r[1]))))])
	return out

static func _put(fixed: Dictionary, name: String, report: Variant) -> void: if report != null: fixed[name] = report

static func _run_fixes(m: Motion, fix: Dictionary, opts: Dictionary, air: Array, short: Array, note: Dictionary) -> Dictionary:
	var fixed := {}
	if fix.retime and opts.get("whole", true):
		var long := _falling(m).filter(func(r: Array) -> bool: return _length(r) >= Flight.MIN_RUN); var own := short + air
		_put(fixed, "retime", Retime.retime(m, long + own, own, long if own.size() else null, note))
	if fix.slide: _put(fixed, "ground", Ground.lift_soles(m))
	if fix.reach: _put(fixed, "reachLegs", Reach.lower_hips(m)); _put(fixed, "reachBody", ReachBody.reach_body(m))
	if fix.slide:
		var turns: Variant = Turn.hold_turns(m); var slide: Variant = Slide.lock_feet(m)
		if turns != null: slide = slide if slide != null else {"frames": 0, "how": "planted heel/ball held in place"}; slide.turns = turns; slide.how += "; a flat planted foot keeps its heading until it lifts"
		_put(fixed, "slide", slide)
	if fix.clear: _put(fixed, "clear", Clear.clear_feet(m))
	# a pivot can hold a foot past the leg's reach: the hips go down for those frames too
	if fix.reach and fixed.get("slide", {}).get("pivots", 0):
		var more: Variant = Reach.lower_hips(m); var had: Variant = fixed.get("reachLegs")
		if more != null and had != null: for k: String in ["frames", "eased", "max"]: had[k] = maxf(had[k], more[k]) if k == "max" else maxi(had[k], more[k])
		else: _put(fixed, "reachLegs", more)
	if fix.grasp: _put(fixed, "otherHand", OtherHand.other_hand_hold(m))
	if fix.penetration > 0: _put(fixed, "penetration", Push.push_out(m, fix.penetration))
	if fix.self:
		var clear: Variant = SelfClear.self_clear(m); var repair: Variant = SelfRepair.self_repair(m) if opts.get("repair", true) else null
		if clear != null and repair != null: repair.how = "%s; then %s" % [clear.how, repair.how]; clear.merge(repair, true)
		_put(fixed, "self", clear if clear != null else repair)
	if fix.person: _put(fixed, "person", Person.person_out(m))
	if fix.reach: _put(fixed, "reachArms", Reach.arm_reach(m))
	# the flight last, on the frames QA reads: the arc, the spin, and the arc again (a spin turns the body about its hips)
	if fix.ballistic or fix.spin: fixed.merge(_flight_fixes(m, fix, Flight.flights(m, Style.air_runs(m, _supports(m)))), true)
	return fixed

## The arc and the spin over `runs`, and what QA reads them by: m.flight_moved, m.flight_runs and m.flight_pops.
static func _flight_fixes(m: Motion, fix: Dictionary, runs: Array) -> Dictionary:
	var fixed := {}; var before := {}
	if runs.is_empty(): return fixed
	for ch: String in MOVED: if m.baked.has(ch): before[ch] = Ch.copy(m.baked[ch])
	m.flight_pops = Flight.pops_of(m); var gate := Gate.make(m, runs, m.flight_pops)
	if fix.ballistic: _put(fixed, "ballistic", Ballistic.ballistic_fix(m, runs, gate))
	if fix.spin: _put(fixed, "spin", Spin.spin_fix(m, runs, gate))
	if fix.ballistic and fixed.has("spin"):
		var arc: Variant = Ballistic.ballistic_fix(m, runs, gate, fixed.get("ballistic")); fixed.erase("ballistic"); _put(fixed, "ballistic", arc)
	m.flight_moved = {}
	for ch: String in before:
		var by := {}
		for f in m.frame_count: var a := Ch.vec64_at(before, ch, f); var b := Ch.vec64_at(m.baked, ch, f); if a != b: by[f] = Vector3(b[0] - a[0], b[1] - a[1], b[2] - a[2])
		m.flight_moved[ch] = by
	var root: Dictionary = m.flight_moved.get("root", {}); var spun: Array = fixed.get("spin", {}).get("at", [])
	m.flight_runs = runs.filter(func(r: Array) -> bool: return "f%d-f%d" % [r[0] + m.f0, r[1] + m.f0] in spun or range(r[0] + m.f0, r[1] + m.f0 + 1).any(func(f: int) -> bool: return root.has(f)))
	return fixed
