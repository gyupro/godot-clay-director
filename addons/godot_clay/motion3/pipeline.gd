extends RefCounted
## One compile as it is meant to be asked for, from the sent spec to the answer: named poses and what was left to the compiler are filled in (poses.gd,
## auto_spec.gd), slips with one reading are corrected and walks fitted (correct.gd), walks with arrive get their cadence (walk_plan.gd), frames "auto"
## resolves, open parameters are searched (search.gd), skills expand, the spec is validated, the compiler bakes and fixes the frames, QA measures them
## against the sent spec, and the observations, the timeline and the probes read the result. Every correction is a line in `notes`.
## Ported from CozyClay 3.3.10 src/motion3/pipeline.js (AGPL-3.0-or-later).

const Own := preload("res://addons/godot_clay/motion3/pipeline.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Validate := preload("res://addons/godot_clay/motion3/compiler/validate.gd")
const VGoals := preload("res://addons/godot_clay/motion3/compiler/validate_goals.gd")
const Poses := preload("res://addons/godot_clay/motion3/poses.gd")
const AutoSpec := preload("res://addons/godot_clay/motion3/auto_spec.gd")
const Correct := preload("res://addons/godot_clay/motion3/correct.gd")
const Lenient := preload("res://addons/godot_clay/motion3/lenient.gd")
const Plan := preload("res://addons/godot_clay/motion3/walk_plan.gd")
const Open := preload("res://addons/godot_clay/motion3/open_params.gd")
const Search := preload("res://addons/godot_clay/motion3/search.gd")
const Skills := preload("res://addons/godot_clay/motion3/skills/index.gd")
const Frames := preload("res://addons/godot_clay/motion3/skills/frames_auto.gd")
const Names := preload("res://addons/godot_clay/motion3/qa/check_names.gd")
const QA := preload("res://addons/godot_clay/motion3/qa/index.gd")
const QaOf := preload("res://addons/godot_clay/motion3/fix/qa_of.gd")
const Verdict := preload("res://addons/godot_clay/motion3/qa/verdict.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const KeyChecks := preload("res://addons/godot_clay/motion3/qa/key_checks.gd")
const Near := preload("res://addons/godot_clay/motion3/qa/near.gd")
const Wrist := preload("res://addons/godot_clay/motion3/qa/wrist_obs.gd")
const Load := preload("res://addons/godot_clay/motion3/load.gd")
const Life := preload("res://addons/godot_clay/motion3/qa/motion_life.gd")
const Gait := preload("res://addons/godot_clay/motion3/qa/gait_observe.gd")
const SpringPivot := preload("res://addons/godot_clay/motion3/qa/spring_pivot.gd")
const Asked := preload("res://addons/godot_clay/motion3/qa/asked.gd")
const Timeline := preload("res://addons/godot_clay/motion3/timeline.gd")
const Probes := preload("res://addons/godot_clay/motion3/probes.gd")
const INVALID := "MOTION_SPEC_INVALID: "

var _sk: Object; var _scene: Dictionary; var _opts: Dictionary; var _notes := []; var _refusals := []; var _plans := []; var _checks: Variant = null

## spec.probes join the request's probes after them and leave the spec; bare goals[].moved ids get their object: prefix. {spec, probes}.
static func lift_request(spec: Variant, probes: Variant = null) -> Dictionary:
	if not spec is Dictionary: return {"spec": spec, "probes": probes}
	var goals: Variant = VGoals.canonical_goals(spec.get("goals")); var same: bool = not spec.has("goals") or is_same(goals, spec.goals)
	if not spec.has("probes") and same: return {"spec": spec, "probes": probes}
	var rest: Dictionary = spec.duplicate(); rest.erase("probes")
	if not same: rest.goals = goals
	if spec.has("probes"): probes = (probes + (spec.probes if spec.probes is Array else [spec.probes])) if probes is Array else spec.probes
	return {"spec": rest, "probes": probes}

## {full, used} of a spec with numbers for its open parameters, or {error}.
func _expand(spec: Variant) -> Dictionary:
	if not spec is Dictionary: return {"error": INVALID + "spec must be an object"}
	var r := Skills.expand_use(Names.name_checks(Plan.apply_walk_plans(spec, _plans)), {"sk": _sk, "scene": _scene, "lenient": _opts.get("lenient", false)})
	if r.has("error"): return r
	var full: Dictionary = r.spec.duplicate(true)
	if _checks != null: full.checks = _checks.duplicate(true)
	Lenient.relax_spec(full, _scene, _notes, _sk)
	var problem := Validate.validate_spec(full, {"sk": _sk, "scene": _scene, "lenient": _opts.get("lenient", false), "problems": _refusals, "notes": _notes})
	return {"full": full, "used": r.used} if problem == "" else {"error": problem}

func _compile(full: Dictionary) -> Motion: return Compile.compile_motion({"fps": 24}.merged(full, true), _sk, _scene)

## The QA groups of a walk's probe spec, or null when it does not compile.
func _trial(spec: Dictionary) -> Variant:
	var r := _expand(spec)
	if r.has("error"): return null
	var m := _compile(r.full); return QA.run_motion_qa(m, r.full, {"explain": false}).groups if m.error == "" else null

## QA of a take against the expanded spec, its frame ranges on the final timeline.
static func _measure(m: Motion, full: Dictionary, user: Dictionary) -> Dictionary:
	var spec := full if m.time_map == null else full.merged({"checks": QaOf.warped(m, full.get("checks", {}))}, true)
	return {"m": m, "measured": spec, "qa": QA.run_motion_qa(m, spec, {"user_spec": user})}

## fix.retime is kept only when QA is no worse with it; else the take compiles without it and fixed.retime says what it did.
func _kept_retime(m: Motion, full: Dictionary, user: Dictionary) -> Dictionary:
	var a := _measure(m, full, user)
	if not m.fixed.get("retime"): return a
	var fix := JS.dict(full.get("fix")).merged({"retime": false}, true); var b := _measure(_compile(full.merged({"fix": fix}, true)), full, user)
	if Verdict.no_worse(a.qa, b.qa): return a
	var v := Verdict.compare(a.qa, b.qa); var plain: Motion = b.m
	plain.fixed.retime = m.fixed.retime.merged({"kept": false, "how": "%s; not kept: QA was worse with it (summed severity %s -> %s, problems %d -> %d), so the take is compiled without it" % [m.fixed.retime.how, JS.num(v.sev[0]), JS.num(v.sev[1]), v.problems[0], v.problems[1]]}, true)
	return b

static func _observe(m: Motion, measured: Dictionary, resolved: Dictionary, used: Array, plans: Array, qa: Dictionary) -> Dictionary:
	var out := Style.observe_motion(m, measured.get("checks", {})); var add := func(name: String, value: Variant, units: String) -> void: out[name] = value; if units != "": out.units = "%s; %s" % [out.units, units]
	var held: Variant = KeyChecks.held_readings(m); var near: Variant = Near.observe_near(m); var wrist: Variant = Wrist.observe_wrist(m); var load_: Dictionary = Load.observe_load(m); var gait: Variant = Gait.observe_gait(m, m.keys); var pivots: Variant = SpringPivot.spring_pivots(m)
	if held != null: add.call("held", held, KeyChecks.HELD_UNITS)
	if near != null: add.call("near", near, Near.NEAR_UNITS)
	if wrist != null: add.call("wrist", wrist, Wrist.WRIST_UNITS)
	if load_.size(): add.call("load", load_, Load.LOAD_UNITS)
	add.call("life", Life.observe_life(m, JS.list(resolved.get("keys"))), Life.LIFE_UNITS)
	# a walk too short to read is its steps alone, which need no units
	if gait != null: add.call("gait", gait, Gait.GAIT_UNITS if gait.get("cadence") else "")
	var paced := []; var cut := []; var placed := []
	for u: Dictionary in used:
		if u.has("paced"): paced.append("%s paced %s to fit f%d..f%d" % [u.skill, JS.fixed(u.paced, 2), u.f0, u.end])
		if u.has("cut"): cut.append("%s: %s" % [u.skill, u.cut])
		if u.has("placed"): placed.append("%s f%d: %s: at [%s], heading %s" % [u.skill, u.f0, u.placed.why, ", ".join(PackedStringArray(u.placed.at.map(JS.text))), JS.text(u.placed.heading)])
	for row: Array in [["paced", paced], ["cut", cut], ["placed", placed], ["planned", plans.map(func(p: Dictionary) -> String: return p.note)]]: if row[1].size(): out[row[0]] = row[1]
	if pivots != null: out.spring = pivots
	var got: Variant = Asked.observe_asked(m, {"used": used, "use": JS.list(resolved.get("use")), "checks": measured.get("checks", {}), "goals": measured.get("goals", []), "results": qa.get("goals", [])})
	if got != null: out.asked = got
	return out

func _run(prepared: Variant) -> Dictionary:
	var t0 := Time.get_ticks_msec(); var asked := lift_request(prepared, _opts.get("probes")); var spec: Variant = asked.spec; var ctx := {"sk": _sk, "scene": _scene, "lenient": _opts.get("lenient", false)}
	if _opts.get("checks"): _checks = Names.name_checks({"checks": _opts.checks}).checks
	if not spec is Dictionary: return {"error": INVALID + "spec must be an object"}
	var impossible := Plan.timeline_problem(spec)
	if impossible != "": return {"error": INVALID + impossible}
	_plans = Plan.plan_walks(spec, ctx.merged({"trial": _trial})); var auto := JS.same(spec.get("frames"), "auto")
	var r := Frames.resolve_frames(Plan.apply_walk_plans(spec, _plans) if auto else spec, ctx)
	if r.has("error"): return r
	var framed: Dictionary = spec.merged({"frames": r.spec.frames}, true) if auto else spec; var bad := []; var params := Open.find_params(framed, bad); var resolved := framed; var search: Variant = null
	if bad.size(): return {"error": bad[0]}
	if params.size():
		var s := Search.search_params(framed, params, ctx, _expand)
		if s.has("error"): return s
		resolved = s.spec; search = s.search
	var t1 := Time.get_ticks_msec(); var e := _expand(resolved)
	if e.has("error"): return e
	var m := _compile(e.full)
	if m.error != "": return {"error": m.error}
	var k := _kept_retime(m, e.full, resolved); var t2 := Time.get_ticks_msec(); m = k.m
	var out := {"motion": m, "qa": k.qa, "observations": _observe(m, k.measured, resolved, e.used, _plans, k.qa), "spec": resolved, "frames_auto": auto, "expanded": e.full, "used": e.used, "fixed": m.fixed, "search": search, "timeline": Timeline.timeline_of(m, e.used, e.full)}
	if asked.probes != null:
		var p := Probes.run_probes(m, asked.probes, e.full, _notes)
		if p.has("error"): return p
		out.probes = p.probes
	if _notes.size(): out.notes = _notes
	out.ms = {"compile": t2 - t1, "qa": Time.get_ticks_msec() - t2, "total": Time.get_ticks_msec() - t0}
	return out

## sent spec -> {motion, qa, observations, spec (frames and open values filled in), frames_auto, expanded, used, fixed, search, timeline, probes?, notes?, ms}
## or {error, notes}. opts: lenient (a saved take compiled again: unknown fields pass, nothing is corrected), probes (with spec.probes), checks (replace
## every check of the spec and its skills, for measuring a take again). sk: compiler/skeleton.gd, scene: scene.gd's.
static func compile_spec(sent: Variant, sk: Object, scene: Dictionary, opts := {}) -> Dictionary:
	var p := Own.new(); p._sk = sk; p._scene = scene; p._opts = opts; var refused := []
	sent = AutoSpec.auto_spec(Poses.expand_poses(sent, sk, refused), sk)
	if refused.size(): return {"error": refused[0], "notes": []}
	var out := p._run(sent if opts.get("lenient") else Correct.prepare_spec(sent, {"sk": sk, "scene": scene}, p._notes, p._refusals))
	if not out.has("error"): return out
	var text: String = out.error
	# a walk that could not be fitted is listed with whatever refused the spec first, and a refusal says what was corrected before it, so the paths it names read right
	if text.begins_with(INVALID.strip_edges()):
		if p._refusals.size() and not p._refusals[0] in text: text = INVALID + "\n".join(PackedStringArray(p._refusals)) + "\n" + text.trim_prefix(INVALID)
		if p._notes.size(): text += "\n(adjusted before these checks: %s)" % "; ".join(PackedStringArray(p._notes))
	return {"error": text, "notes": p._notes}
