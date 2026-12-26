extends "res://tests/stage/lib.gd"
## A sculpt's report, its outline beside pictures and a part moved by hand, against CozyClay 3.3.10 (ref_shape.mjs).      License: AGPL-3.0-or-later (godot_clay).
const Compare := preload("res://addons/godot_clay/look/sculpt_compare.gd")
const Report := preload("res://addons/godot_clay/look/sculpt_report.gd")
const Edit := preload("res://addons/godot_clay/look/sculpt_part_edit.gd")

func image(d: Dictionary) -> Dictionary: return {"width": int(d.width), "height": int(d.height), "data": Marshalls.base64_to_raw(d.data)}
func told(r: Dictionary) -> Dictionary:
	if r.has("error"): return r
	var out := {"result": r.result.merged({"sheet": r.result.sheet.merged({"data": Marshalls.raw_to_base64(r.result.sheet.data)}, true)}, true)}
	if r.has("ranked"): out.ranked = r.ranked.map(func(x: Dictionary) -> Dictionary: return Compare.ranking_row(x, r.result)); out.refused = r.refused
	return out
func _init() -> void:
	var ref := reference(); var only := arg("only"); var asks := func(k: String) -> bool: return only == "" or only == k
	if asks.call("rest"):
		for i in ref.samples.size(): var s: Array = ref.samples[i]; check("points of a shape", "%d %s" % [i, s[0].shape], Compare.samples(s[0]), s[1], 1e-9); check("its opening", "%d %s" % [i, s[0].shape], Compare.hole(s[0]), s[2], 1e-9)
		for i in ref.reports.size(): var r: Array = ref.reports[i]; check("the report", str(i), [Report.line(r[0]), Report.line(r[0], 120), Report.line(r[0], 40)], r.slice(1))
		for i in ref.ears.size(): var e: Array = ref.ears[i]; check("cut into triangles", str(i), Compare.ear_clip(Compare.Recipe._packed(e[0])), e[1])
		for i in ref.weights.size(): var w: Array = ref.weights[i]; check("what a view counts", str(i), Compare.view_weights(w[0]), w[1]); check("which side", str(i), w[0].map(func(v: Dictionary) -> String: return Compare.view_of(v.yaw)), w[2])
		for i in ref.measures.size(): var m: Array = ref.measures[i]; check("a picture measured", str(i), Compare.measure(image(m[0]), int(m[1])), m[2], 1e-12)
		for i in ref.edits.size():
			var e: Dictionary = ref.edits[i]; var w := str(i); var f: Variant = Edit.frame(e.recipe, e.selected); check("the part's frame", w, f, e.frame, 1e-9); if f == null or e.frame == null: continue
			var at := Edit.world_matrix(e.world, f, e.local); check("in the world", w, [at, Edit.world_matrix(e.world, f)], [e.at, e.own], 1e-9); check("and back", w, Edit.local_from_world(e.world, f, e.at), e.back, 1e-7); check("one scale", w, Edit.uniform_scale(e.local.get("scale", [1.0, 2.0, 0.1])), e.even)
			check("the edit", w, Edit.edit(e.recipe, e.selected, e.local), e.edit); check("while dragged", w, Edit.preview(e.recipe, e.edit), e.preview, 1e-9)
	if asks.call("scores"):
		for i in ref.scores.size(): var s: Array = ref.scores[i]; var o: Dictionary = s[2]; check("a score", str(i), told(Compare.score(s[0], image(s[1]), o.get("yaw"), o.elevation, o.get("candidates"))), s[3])
		for i in ref.views.size(): var v: Array = ref.views[i]; check("several views", str(i), told(Compare.score_views(v[0], v[1].map(func(x: Dictionary) -> Dictionary: return x.merged({"image": image(x.image)}, true)), v[2].elevation, v[2].get("candidates"))), v[3])
	finish("shape", "%d ms" % Time.get_ticks_msec())
