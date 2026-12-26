extends "res://tests/motion3/lib.gd"
## Rig import against CozyClay's own (ref_rigs.mjs): made-up characters in every template's names, turned, scaled, in an A-pose, with bones missing or
## added: the adapted rig, its report, the refitted body, a take compiled on it, played back on the source's own bones; the glTF reader; broken files; the
## shipped rigs at other sizes.   License: AGPL-3.0-or-later (godot_clay).   only=name,name
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Adapt := preload("res://addons/godot_clay/motion3/rigs/adapt.gd")
const Read := preload("res://addons/godot_clay/motion3/rigs/read_skeleton.gd")
const Retarget := preload("res://addons/godot_clay/motion3/rigs/retarget.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const QA := preload("res://addons/godot_clay/motion3/qa/index.gd")

func same(group: String, name: String, got: Variant, want: Variant, tol: float) -> void:
	var d := differs(got, want, tol, name); seen(group, "v", 0.0 if d == "" else 1.0, 0.5, d.left(600))

## Quaternions compared as turns: the largest element of q -+ w.
static func quat_off(q: Array, w: Array) -> float:
	var a := 0.0; var b := 0.0
	for i in 4: a = maxf(a, absf(q[i] - w[i])); b = maxf(b, absf(q[i] + w[i]))
	return minf(a, b)

func check_body(c: Dictionary, sk: Sk) -> void:
	var body := Body.body_for(sk); var name: String = c.name
	if c.body == null: seen("body", "v", 0.0 if body == null else 1.0, 0.5, name + " has a body of its own"); return
	seen("body", "v", 0.0 if body != null and body.grids.size() == c.body.grids.size() else 1.0, 0.5, name + " grids")
	for i in c.body.grids.size():
		var g := body.grids[i]; var w: Dictionary = c.body.grids[i]; var sum := 0.0; var most := 0.0
		if sk.names[g.b] != w.bone or [g.nx, g.ny, g.nz] != w.dims.map(func(d: float) -> int: return int(d)): seen("body", "v", 1.0, 0.5, "%s %s dims %s want %s" % [name, w.bone, [g.nx, g.ny, g.nz], w.dims]); continue
		for v in g.data: sum += roundf(v * 1000.0)
		for k in w.some.size(): most = maxf(most, absf(roundf(g.data[k * 97] * 1000.0) - w.some[k]))
		for k in 3: seen("body", "p", absf(g.lo64[k] - w.min[k]), 1e-6, "%s %s min" % [name, w.bone])
		# a cell half way between two millimetres rounds either way
		seen("body", "v", most, 1.0, "%s %s cells" % [name, w.bone]); seen("body", "v", absf(sum - w.sum) / g.data.size(), 0.002, "%s %s sum %d want %d" % [name, w.bone, sum, w.sum])
	for bone: String in c.body.radii: same("body", "%s radii %s" % [name, bone], body.radii[sk.index[bone]], c.body.radii[bone], 1e-6)

func check_take(group: String, c: Dictionary, sk: Sk, raw: Variant, report: Variant) -> void:
	var m := Compile.compile_motion(c.spec, sk, Scene.from_json({"objects": {}})); var plan := Retarget.plan(raw, report, sk) if raw != null else {}
	if m.error != "" or plan.has("error"): seen(group, "v", 1.0, 0.5, "%s %s %s" % [c.name, m.error, plan.get("error", "")]); return
	for w: Dictionary in c.frames:
		var s: Sk.State = m.frames[int(w.f)].s
		for b in w.P.size(): seen(group, "p", (s.P[b] - Vector3(w.P[b][0], w.P[b][1], w.P[b][2])).length(), 1e-4, "%s f%d %s" % [c.name, w.f, sk.names[b]])
		if plan.is_empty(): continue
		var back := Retarget.pose_of(plan, s); seen(group, "v", 0.0 if back.hips.bone == int(w.back.hips.bone) else 1.0, 0.5, c.name + " hips bone"); var unit: float = plan.k
		for k in 3: seen(group, "p", absf(back.hips.position[k] - w.back.hips.position[k]) * unit, 1e-4, "%s f%d source hips" % [c.name, w.f])
		for b in w.back.quats.size():
			if (back.quats[b] == null) != (w.back.quats[b] == null): seen(group, "v", 1.0, 0.5, "%s bone %d driven" % [c.name, b]); continue
			if w.back.quats[b] != null: seen(group, "r", quat_off(back.quats[b], w.back.quats[b]), 1e-4, "%s f%d source bone %d" % [c.name, w.f, b])
	same(group, c.name + " issues", QA.run_motion_qa(m, c.spec, {"explain": false}).groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count, g.severity]), c.groups, 0.02)

func check(c: Dictionary) -> void:
	var name: String = c.name
	match c.kind:
		"adapt":
			var raw: Variant = JS.parse(c.raw); var r := Adapt.adapt_rig(raw)      # to the last bit: a bind that lies right already is turned by the arc cosine of almost 1
			if r.has("error"): seen("adapt", "v", 1.0, 0.5, name + ": " + r.error); return
			same("adapt", name + " report", r.report, c.report, 2e-6); same("adapt", name + " rig", r.rig, c.rig, 2e-6)
			var id := "test-" + name; var bad := Rigs.register_rig(id, r.rig); seen("adapt", "v", 0.0 if bad == "" else 1.0, 0.5, bad); var sk := Rigs.new_skeleton(id)
			check_body(c, sk); check_take("take", c, sk, raw, r.report)
		"forced":
			var r := Adapt.adapt_rig(c.raw, c.template)
			if c.has("error"): same("forced", name, r.get("error"), c.error, 0.0)
			else: same("forced", name, r.get("report", r.get("error")), c.report, 2e-6)
		"gltf":
			var r := Read.read_gltf(c.file); var w: Dictionary = c.read
			if r.has("error"): seen("gltf", "v", 1.0, 0.5, name + ": " + r.error); return
			same("gltf", name, [r.raw, r.units_detected, r.extent, r.template if r.template != "" else null, r.sources, r.scaled], [w.raw, w.unitsDetected, w.extent, w.template, w.sources, w.scaled], 2e-6)
			var again := Adapt.adapt_rig(r.raw); same("gltf", name + " adapted", again.report.detected if not again.has("error") else {"error": again.error}, c.again, 1e-6)
		"bad":
			var r := Adapt.adapt_rig(c.raw); same("bad", name, r.get("error"), c.error, 0.0)
		"sized":
			var s: Dictionary = Rigs.sized_rig(c.model, c.size); same("sized", name + " id", s.id, name, 0.0); same("sized", name, s.rig, c.rig, 1e-6); Rigs.ensure_rig(s.id, s.rig); var sk := Rigs.new_skeleton(s.id)
			if c.has("body"): check_body(c, sk)
			check_take("sized", c, sk, null, null)
			var held: WeakRef = weakref(sk); sk = null; seen("sized", "v", 0.0 if held.get_ref() == null else 1.0, 0.5, name + ": a skeleton let go is freed")

func _init() -> void:
	var only := arg("only").split(",", false); var t0 := Time.get_ticks_msec(); var n := 0
	for c: Dictionary in load_json(arg("ref")): if only.is_empty() or c.name in only: check(c); n += 1
	# what a person does wrong with the registry
	seen("registry", "v", 0.0 if "shipped rig" in Rigs.register_rig("x-bot-tpose", {}) and "needs bones" in Rigs.register_rig("a", {}) and "non-empty" in Rigs.register_rig("", {}) and Rigs.new_skeleton("nobody") == null and Rigs.model_at("nobody", 2.0) == "" and Rigs.skeleton_at("x-bot-tpose", 1.0) == Rigs.skeleton_for("x-bot-tpose") else 1.0, 0.5, "registry answers")
	print("[m3 rigs] %d cases, %d ms" % [n, Time.get_ticks_msec() - t0]); done("m3 rigs")
