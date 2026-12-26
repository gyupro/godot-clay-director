extends "res://tests/motion3/lib.gd"
## A sent spec up to the compiler against CozyClay's own (ref_spec.mjs): named poses, what is left to the compiler, corrections, walks planned, the length,
## open values at their middle, skills, relaxed keys and the validator: the spec the compiler gets, the notes in order, the id, or the refusal word for word.
## License: AGPL-3.0-or-later (godot_clay).   only=<words in the case's name>  show=3
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Poses := preload("res://addons/godot_clay/motion3/poses.gd")
const AutoSpec := preload("res://addons/godot_clay/motion3/auto_spec.gd")
const Correct := preload("res://addons/godot_clay/motion3/correct.gd")
const Lenient := preload("res://addons/godot_clay/motion3/lenient.gd")
const Validate := preload("res://addons/godot_clay/motion3/compiler/validate.gd")
const Plan := preload("res://addons/godot_clay/motion3/walk_plan.gd")
const Open := preload("res://addons/godot_clay/motion3/open_params.gd")
const Skills := preload("res://addons/godot_clay/motion3/skills/index.gd")
const Frames := preload("res://addons/godot_clay/motion3/skills/frames_auto.gd")
const Names := preload("res://addons/godot_clay/motion3/qa/check_names.gd")
const Store := preload("res://addons/godot_clay/motion3/spec_store.gd")
const TOL := 1e-9          # of each number, a share for those over 1
var rigs := {}; var refs := []; var results := []

func expand(sent: Variant, sk: Sk, scene: Dictionary) -> Dictionary:
	var notes := []; var refusals := []; var refused := []; var ctx := {"sk": sk, "scene": scene, "problems": refusals, "notes": notes}
	sent = AutoSpec.auto_spec(Poses.expand_poses(sent, sk, refused), sk)
	if refused.size(): return {"error": refused[0], "notes": notes, "refusals": refusals}
	var lifted := Pipe.lift_request(Correct.prepare_spec(sent, {"sk": sk, "scene": scene}, notes, refusals)); var spec: Variant = lifted.spec; var no := func(e: String) -> Dictionary: return {"error": e, "notes": notes, "refusals": refusals}
	if not spec is Dictionary: return no.call(Validate.validate_spec(spec, ctx))
	var plans := Plan.plan_walks(spec, ctx.merged({"trial": func(_s: Dictionary) -> Variant: return null})); var auto := JS.same(spec.get("frames"), "auto"); var framed: Dictionary = spec
	var r := Frames.resolve_frames(Plan.apply_walk_plans(spec, plans) if auto else spec, ctx)
	if r.has("error"): return no.call(r.error)
	if auto: framed = spec.merged({"frames": r.spec.frames}, true)
	var bad := []; var params := Open.find_params(framed, bad)
	if bad.size(): return no.call(bad[0])
	var resolved := Open.resolve(framed, params, params.map(func(p: Dictionary) -> float: var x: float = (p.lo + p.hi) / 2.0; return float(JS.round_i(x)) if p.int else JS.round_to(x, 4))) if params.size() else framed
	var x := Skills.expand_use(Names.name_checks(Plan.apply_walk_plans(resolved, plans)), ctx)
	if x.has("error"): return no.call(x.error)
	var full: Dictionary = x.spec.duplicate(true); Lenient.relax_spec(full, scene, notes, sk); var problem := Validate.validate_spec(full, ctx)
	if problem != "": return no.call(problem)
	return {"spec": resolved, "id": Store.spec_id(resolved), "expanded": full, "used": x.used, "notes": notes, "plans": plans, "probes": lifted.probes, "authored": AutoSpec.authored_of(resolved)}

## A list sent as a spec: the original refuses it too, but in the words of what every JavaScript list has (it calls the list's own `fill` and `keys` wrong
## fields of the spec). Here it is told what it is.
const LIST := "MOTION_SPEC_INVALID: spec must be an object"

func task(i: int) -> void:
	var c: Dictionary = refs[i]; var got := expand(JS.parse(c.sent), Sk.new(rigs[c.rig]), Scene.from_json(JS.parse(c.scene))); var bad := ""; var kind := "taken"
	if c.has("crash"): results[i] = ["crash", "" if got.has("error") else "taken, and the original breaks on it: %s" % c.crash]; return
	if c.sent.begins_with("[") and got.has("error"): results[i] = ["refused", "" if got.error == LIST else got.error]; return
	if c.has("error"):
		kind = "refused"; bad = "taken, want: " + c.error if not got.has("error") else "" if got.error == c.error else first_line(got.error, c.error)
		if bad == "": bad = differs(got.notes, c.notes, TOL, "notes")
		if bad == "": bad = differs(got.refusals, c.refusals, TOL, "refusals")
	elif got.has("error"): bad = "refused: " + got.error
	else: for k: String in ["notes", "plans", "spec", "expanded", "used", "authored", "probes", "id"]: if bad == "": bad = differs(got.get(k), c.get(k), TOL, k)
	results[i] = [kind, bad]

func first_line(a: String, b: String) -> String:
	var x := a.split("\n"); var y := b.split("\n")
	for i in maxi(x.size(), y.size()): if i >= x.size() or i >= y.size() or x[i] != y[i]: return "line %d of %d/%d\n       got  %s\n       want %s" % [i, x.size(), y.size(), x[i] if i < x.size() else "-", y[i] if i < y.size() else "-"]
	return "the same"

func _init() -> void:
	for n: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[n] = load_json("res://addons/godot_clay/motion3/rigs/%s.json" % n)
	for c: Dictionary in load_json(arg("ref")): if arg("only") == "" or arg("only") in c.name: refs.append(c)
	refs = share(refs); results.resize(refs.size()); var t0 := Time.get_ticks_msec(); var bad := 0; var show := int(arg("show")) if arg("show") != "" else 4
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, refs.size(), threads(), true))
	for i in refs.size():
		var r: Array = results[i] if results[i] is Array else ["broken", "a script error"]; seen(r[0], "v", 1.0 if r[1] != "" else 0.0, 0.5, "%s %s" % [refs[i].name, refs[i].rig[0]])
		if r[1] != "": bad += 1; if bad <= show: print("[m3 spec] %s %s: %s" % [refs[i].name, refs[i].rig[0], r[1].left(1200)])
	print("[m3 spec] %d specs, %d differ, %d ms" % [refs.size(), bad, Time.get_ticks_msec() - t0]); done("m3 spec")
