extends "res://tests/stage/lib.gd"
## Words in the set, against CozyClay 3.3.10 (ref_words.mjs): solid letters corner for corner; flat ones stand in their box, as high as asked, with every character drawn.      License: AGPL-3.0-or-later (godot_clay).
const Node3 := preload("res://addons/godot_clay/stage/build/words_node.gd")
const Words := preload("res://addons/godot_clay/stage/words.gd")

func _init() -> void:
	var above := RegEx.create_from_string("[À-ÖØ-Þ]")          # a capital with an accent stands out of the box: the original cuts it off at the edge of its card, here it stays whole
	var ref := reference(); var ms := Time.get_ticks_msec()
	for l: Array in ref.lines:
		var g := Node3.line_geo(l[0], l[1], l[2]); var pos := []; var nor := []
		for v in g.pos: pos.append_array([v.x, v.y, v.z])
		for v in g.nor: nor.append_array([v.x, v.y, v.z])
		check("corners", l[0], pos, l[3].pos, 1e-6); check("which way they look", l[0], nor, l[3].nor, 2e-3)
	ms = Time.get_ticks_msec() - ms
	for t: Array in ref.texts:
		var what := "%s %s %s" % [t[0].value.c_escape(), t[0].align, t[0].depth]; var solid := Words.is_solid(t[0]); check("solid or flat", what, solid, t[1]); check("the box", what, Words.layout(t[0]), t[2], 1e-12); if solid: continue
		var root := Node3.build({"text": t[0], "color": "#c2c6c8"}); var box: Dictionary = t[2]; var lo := Vector3.INF; var hi := -Vector3.INF; var rows: Array = box.rows.filter(func(r: Dictionary) -> bool: return r.text.strip_edges() != ""); check("lines drawn", what, root.get_child_count(), rows.size())
		for i in root.get_child_count():
			var n: MeshInstance3D = root.get_child(i); var b := n.transform * n.mesh.get_aabb(); lo = lo.min(b.position); hi = hi.max(b.end); var missing := 0
			for glyph: Dictionary in TextServerManager.get_primary_interface().shaped_text_get_glyphs(Node3._shaped(rows[i].text).get_rid()): if not glyph.font_rid.is_valid() or glyph.index == 0: missing += 1
			check("characters no font has", what, missing, 0)
		check("inside the box", what, lo.x >= -box.width / 2.0 - 0.02 * box.width and hi.x <= box.width / 2.0 + 0.02 * box.width and lo.y >= -0.02 * box.height and hi.y <= box.height * 1.02 + (0.4 * t[0].size if above.search(t[0].value) != null else 0.0), true); check("flat", what, hi.z - lo.z < 1e-4, true); root.free()
	finish("words", "%d ms for the letters; flat font %s" % [ms, Node3.font().get_font_name()])
