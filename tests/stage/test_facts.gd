extends "res://tests/stage/lib.gd"
## Solid shapes and what is told from them, against CozyClay 3.3.10 (ref_facts.mjs).      License: AGPL-3.0-or-later (godot_clay).
## Twelve of the sixty sets, or from=.. to=.., or all=1 (about three seconds a set: every question works out where everything stands anew).
## Verdicts, names, codes and refusals exactly equal; lengths and shares to a millionth: a shape's corners are 32 bit numbers in both.
const Solid := preload("res://addons/godot_clay/stage/solid.gd")
const Facts := preload("res://addons/godot_clay/stage/facts.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const NEARLY := 1e-6

func value(v: Variant) -> Dictionary: return v if v is Dictionary and v.has("error") else {"value": v}
func _init() -> void:
	var ref := reference(); var models := {}; for name: String in ref.files: models[name] = Marshalls.base64_to_raw(ref.files[name])
	var from := int(arg("from")) if arg("from") != "" else 0; var to: int = int(arg("to")) if arg("to") != "" else ref.sets.size() if arg("all") != "" else 12; var asked := 0
	if from == 0:
		for i in ref.solids.size():
			var c: Array = ref.solids[i]; var o: Dictionary = c[0]; var box: Dictionary = c[1]; var s := Solid.of(o, models); check("a shape of its own", "%d %s" % [i, o.renderer], s != null, c[2] != null); if s == null or c[2] == null: continue
			for h: Array in c[2].hits: check("hides a point", "%d %s" % [i, o.renderer], s.hits(box, h[0], h[1]), h[2]); check("the same for motion", "%d %s" % [i, o.renderer], s.hides(_moving(box), V64.to(h[0]), V64.to(h[1])), h[2])
			for d: Array in c[2].depth: check("how deep inside", "%d %s" % [i, o.renderer], s.depth(box, d[0]), d[1], NEARLY)
			for t: Array in c[2].top: check("how high in a box", "%d %s" % [i, o.renderer], s.top(box, {"min": t[0], "max": t[1]}), t[2], NEARLY)
		for s: Array in ref.sides: check("side of the line", str(s.slice(0, 3)), Facts.side_of_axis(s[0], s[1], s[2]), s[3])
		for c: Array in ref.cuts: check("line through a box", str(c.slice(0, 3)), Facts.segment_meets_box(Facts.xyz(c[0]), Facts.xyz(c[1]), {"min": c[2].min, "max": c[2].max}), c[3])
	for i in range(from, mini(to, ref.sets.size())):
		var c: Dictionary = ref.sets[i]; var state: Dictionary = c.state; var said: Dictionary = c.said; var every: Array = state.characters + state.objects; var ids := every.map(func(e: Dictionary) -> String: return e.id); var bounds: Dictionary = c.bounds; var before := JS.json(state); var w := "set %d " % i; asked += 1
		var ports := {"bounds": func(e: Dictionary, _state: Dictionary) -> Variant: return bounds.get(e.id), "takes": c.takes, "models": models, "sample": func(f: float, st: Dictionary) -> Dictionary: return st.merged({"frame": f, "camera": st.camera.merged({"position": st.camera.position.merged({"x": st.camera.position.x + f * 0.03}, true)}, true)}, true)}
		check("names", w, state.characters.map(Facts.name_of), said.names)
		for k in every.size():
			var b: Variant = Facts.world_bounds(every[k], state, ports); check("boxes", w + ids[k], null if b == null else {"min": b.min, "max": b.max}, said.boxes[k])
			check("standing in something", w + ids[k], value(Facts.placement_checks([ids[k]], state, ports)), said.places[k], NEARLY)
		check("held up by", w, value(Facts.support_gaps(ids, state, ports)), said.gaps, NEARLY); check("one person's", w, value(Facts.placed_together(state.characters[0], state.objects[0], state, c.takes)), said.together)
		for k in state.characters.size(): check("hidden by", w + ids[k], value(Facts.occlusion_of(state.characters[k], state.camera.position, state, ports)), said.hides[k], NEARLY)
		check("framing", w, value(Facts.framing_checks(c.names, state, ports)), said.framing, NEARLY); check("who fails", w, value(Facts.subject_issues(c.names, state, ports)), said.issues, NEARLY); check("several frames", w, value(Facts.sampled_framing(c.names, state, ports, c.frames)), said.sampled, NEARLY)
		check("shots", w, value(Facts.shot_facts(state, ports)), said.shots, NEARLY); check("shots named", w, value(Facts.shot_facts(state, ports, null, ["shot1", "none"])), said.named, NEARLY)
		check("seen", w, value(Facts.in_view(state, ports)), said.view); check("rows", w, value(Facts.relations(state, ports)), said.rows, NEARLY)
		var blind := state.duplicate(); blind.camera = null; check("refused", w, value(Facts.framing_checks(["nobody"], state, ports)), said.gone); check("refused", w, value(Facts.framing_checks(c.names, blind, ports)), said.blind); check("rows without a camera", w, value(Facts.relations(blind, ports)), said.dark, NEARLY)
		check("the state left alone", w, JS.json(state), before)
	finish("facts", "%d sets, %d ms" % [asked, Time.get_ticks_msec()])
## A place as motion3/scene.gd has it.
func _moving(box: Dictionary) -> Dictionary: var r: Array = box.R; return {"pos": V64.to(box.pos), "R": Basis(Vector3(r[0][0], r[1][0], r[2][0]), Vector3(r[0][1], r[1][1], r[2][1]), Vector3(r[0][2], r[1][2], r[2][2])), "half": V64.to(box.half)}
