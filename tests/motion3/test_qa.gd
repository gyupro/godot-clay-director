extends "res://tests/motion3/lib.gd"
## The QA of whole specs against CozyClay's own (ref_qa.mjs): every issue, the groups, goals, warnings, blocking and observations.
## License: AGPL-3.0-or-later. Specs run side by side on threads.   only=name,name  times=1
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Load := preload("res://addons/godot_clay/motion3/load.gd")
const Names := preload("res://addons/godot_clay/motion3/qa/check_names.gd")
const QA := preload("res://addons/godot_clay/motion3/qa/index.gd")
const Explain := preload("res://addons/godot_clay/motion3/qa/explain.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Blocking := preload("res://addons/godot_clay/motion3/qa/blocking.gd")
const KeyChecks := preload("res://addons/godot_clay/motion3/qa/key_checks.gd")
const Near := preload("res://addons/godot_clay/motion3/qa/near.gd")
const Wrist := preload("res://addons/godot_clay/motion3/qa/wrist_obs.gd")
const Gait := preload("res://addons/godot_clay/motion3/qa/gait_observe.gd")
const Life := preload("res://addons/godot_clay/motion3/qa/motion_life.gd")
const Pivot := preload("res://addons/godot_clay/motion3/qa/spring_pivot.gd")
const Asked := preload("res://addons/godot_clay/motion3/qa/asked.gd")
const JsonPatch := preload("res://addons/godot_clay/motion3/json_patch.gd")
var cases := []; var results := []; var rigs := {}

func plain(v: Variant) -> Variant: return v.replace("+", "") if v is String else v

func task(i: int) -> void:
	var c: Dictionary = cases[i]; var sk := Sk.new(rigs[c.rig]); var spec := Names.name_checks(c.spec); var opts := {"fixes": false}
	if c.get("window") != null: opts.window = [int(c.window[0]), int(c.window[1])]
	var t0 := Time.get_ticks_usec(); var m := Compile.compile_motion(spec, sk, Scene.from_json(c.scene), opts); var t1 := Time.get_ticks_usec(); var out := {"bad": [], "n": 0, "v": 0.0, "edge": 0, "hints": 0, "error": m.error, "ms": (t1 - t0) / 1000.0}; results[i] = out
	if m.error != "": return
	for x: Array in c.spec.get("patch", []): m.frames[x[0]].s.P[sk.index[x[1]]] += Vector3(x[2][0], x[2][1], x[2][2])
	var qa := QA.run_motion_qa(m, spec, {"issues": true, "explain": false}); out.qa_ms = (Time.get_ticks_usec() - t1) / 1000.0; var bad: Array = out.bad; var checks: Dictionary = spec.get("checks", {})
	# issue by issue: the same kind and subject at the same frame, its value within the tolerance; one only one side has must sit on its limit
	var want := {}; var got := {}; var shaky := {}
	for x: Array in c.issues: var f: int = x[2] - (m.f0 if x[0] == "LOAD" else 0); want.get_or_add("%s|%d" % [Sev.group_key(x[0], x[1]), f], []).append(x)
	for x: Dictionary in qa.issues: got.get_or_add("%s|%d" % [Sev.group_key(x.kind, x.msg), x.frame], []).append([x.kind, x.msg, x.frame, x.value, x.limit])
	for side: Array in [[want, got, "missing"], [got, want, "extra"]]:
		for k: String in side[0]:
			var a: Array = side[0][k]; var b: Array = side[1].get(k, []); var name := k.get_slice("|", 0)
			for j in a.size():
				var x: Array = a[j]; var tol := tol_of(x[0])
				if j >= b.size():
					if absf(x[3] - x[4]) <= tol or k in c.shaky: out.edge += 1; shaky[name] = true
					else: bad.append("%s %s f%d %s (limit %s)" % [side[2], x[0] + " " + x[1], x[2], x[3], x[4]])
				elif side[2] == "missing":
					var y: Array = b[j]; out.n += 1; var off := absf(y[3] - x[3]); out.v = maxf(out.v, off / tol * 2.5e-4)
					if off > tol or not is_equal_approx(x[4], y[4]) or not same_text(x[1], y[1]): bad.append("%s f%d: %s %s of %s, want %s %s of %s" % [x[0], x[2], y[1], y[3], y[4], x[1], x[3], x[4]])
	# the groups, in the same order unless two are as bad as each other
	var keys := []; for g: Dictionary in qa.groups: keys.append(Sev.key_of(g))
	for j in c.qa.groups.size():
		var g: Dictionary = c.qa.groups[j]; var k := Sev.key_of(g); var at := keys.find(k)
		if at < 0: if not shaky.has(k): bad.append("no group %s" % k)
		if at < 0 or shaky.has(k): continue
		var h: Dictionary = qa.groups[at]; var slack := tol_of(g.kind)
		if h.count != g.count or h.first != g.first or h.last != g.last or absf(h.worst - g.worst) > slack or absf(h.severity - g.severity) > 0.02 + g.count * slack / maxf(absf(g.limit), 0.01): bad.append("group %s: %s, want %s" % [k, h, g])
		if h.worstFrame != g.worstFrame and not got.get("%s|%d" % [k, g.worstFrame], []).any(func(x: Array) -> bool: return absf(x[3] - h.worst) <= slack): bad.append("group %s: worst at f%d, want f%d" % [k, h.worstFrame, g.worstFrame])
		if at != j and shaky.is_empty() and j < qa.groups.size() and absf(qa.groups[j].severity - g.severity) > 0.05: bad.append("group %s is %d., want %d." % [k, at, j])
	# what each group says to do, and the patch for it
	var told: Array = qa.groups.duplicate(true); Explain.explain_groups(m, spec, told, c.spec); var said := {}; for g: Dictionary in told: said[Sev.key_of(g)] = g
	for w: Array in c.hints:
		var g: Variant = said.get(w[0])
		if g == null or shaky.has(w[0]) or w[0] in c.waver: out.edge += 1; continue
		out.hints += 1
		# (the original also sends a patch that changes nothing: a root held through a straight lift moves by -0 and 0, which it takes for a change)
		var ops: Variant = w[3]
		if ops is Array and not g.has("patch"): var made := JsonPatch.apply_patch(c.spec, ops); if made.error == "" and JsonPatch.same(made.doc, c.spec): ops = null
		for x: String in [differs(plain(g.get("cause")), plain(w[1]), 0, "cause"), differs(plain(g.get("hint")), plain(w[2]), 0, "hint"), differs(g.get("patch"), ops, 2.1e-4, "patch"), differs(g.get("candidates"), w[4], 2.1e-4, "candidates")]: if x != "": bad.append("%s: %s" % [w[0], x])
	if shaky.is_empty():
		if qa.total != c.qa.total or qa.problems != c.qa.problems or qa.ok != c.qa.ok: bad.append("totals %s %s, want %s %s" % [qa.total, qa.problems, c.qa.total, c.qa.problems])
		var on := Blocking.mark_blocking(qa.groups, m).map(func(g: Dictionary) -> bool: return g.blocking); if on != c.marked: bad.append("blocking %d, want %d" % [on.count(true), c.marked.count(true)])
	var runs := Style.air_runs(m, checks.get("supports", [])); var used := []; var use := []
	for g: Dictionary in c.spec.get("generators", []): used.append({"skill": "walkTo", "f0": g.f0, "end": g.f0 + g.steps * g.period}); use.append({"skill": "walkTo", "args": {"to": [2.2, 2.2], "heading": [0.0, 100.0], "steps": 10.0}})
	var load_obs := Load.observe_load(m); var obs := {"motion": Style.observe_motion(m, checks), "held": KeyChecks.held_readings(m), "near": Near.observe_near(m), "wrist": Wrist.observe_wrist(m), "gait": Gait.observe_gait(m, m.keys), "life": Life.observe_life(m, c.spec.keys), "spring": Pivot.spring_pivots(m),
		"load": load_obs if load_obs.size() else null, "excess": Array(Style.speed_excess(m, checks.get("limits", {}), Checks.limits_of(checks))), "asked": Asked.observe_asked(m, {"used": used, "use": use, "checks": checks, "goals": spec.get("goals", []), "results": qa.get("goals", [])})}
	for x: String in [differs(qa.get("goals"), c.get("goals"), 0.0011, "goals", c.loose), differs(qa.get("warnings"), c.qa.get("warnings"), 0, "warnings"), differs(runs, c.runs, 0, "air")]: if x != "": bad.append(x)
	for k: String in c.obs: var x := differs(obs[k], c.obs[k], 0.011, k, c.loose); if x != "": bad.append(x)

func _init() -> void:
	for n: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[n] = load_json("res://addons/godot_clay/motion3/rigs/%s.json" % n)
	var only := arg("only").split(",", false); cases = load_json(arg("ref")).filter(func(c: Dictionary) -> bool: return only.is_empty() or c.name in only); results.resize(cases.size())
	cases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms + a.qaMs > b.ms + b.qaMs); cases = share(cases); results.resize(cases.size())
	var t0 := Time.get_ticks_msec(); var n := threads(); var ms := 0.0; var qa_ms := 0.0; var ref_ms := 0.0; var issues := 0; var edge := 0; var hints := 0; var shown := int(arg("show")) if arg("show") != "" else 3
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, cases.size(), n, true))
	for i in cases.size():
		var c: Dictionary = cases[i]; var x: Dictionary = results[i]; var g: String = c.name; ms += x.ms; qa_ms += x.get("qa_ms", 0.0); ref_ms += c.qaMs; issues += x.n; edge += x.edge; hints += x.hints
		seen(g, "v", x.v, 1.0, ""); worst[g].n += c.issues.size()
		if x.error != "": worst[g].bad.append(x.error)
		if x.bad.size(): worst[g].bad.append("%s: %d differences" % [c.rig[0], x.bad.size()]); for b: String in x.bad.slice(0, shown): worst[g].bad.append("\n      " + b.left(420))
		if arg("times") != "": print("[time] %s %s compile %d ms (original %d), QA %d ms (original %d)" % [c.name, c.rig[0], x.ms, c.ms, x.get("qa_ms", 0.0), c.qaMs])
	print("[m3 qa] %d specs, %d issues, %d on their limit, %d hints; thread time %.1f s compiling, %.1f s of QA (original %.1f s), %.1f s on %d threads" % [cases.size(), issues, edge, hints, ms / 1000.0, qa_ms / 1000.0, ref_ms / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0, n])
	done("m3 qa")
