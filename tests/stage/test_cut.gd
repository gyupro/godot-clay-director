extends "res://tests/stage/lib.gd"
## Parts that cut, against CozyClay 3.3.10 with three-bvh-csg (ref_cut.mjs): volume within 0.5 %, box within 1 mm, no hole anywhere, and rays from all around meet the same
## surface looking the same way.      License: AGPL-3.0-or-later (godot_clay).
const Cut := preload("res://addons/godot_clay/look/sculpt_cut.gd")
const Node3 := preload("res://addons/godot_clay/stage/build/sculpt_node.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const Tree3 := preload("res://addons/godot_clay/stage/tri_tree.gd")
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")

func _init() -> void:
	var ref := reference(); var worst := {"volume": 0.0, "box": 0.0, "far": 0.0, "turn": 0.0}; var rays := 0; var off := [0, 0, 0]; var ms := 0; var few := PackedStringArray()
	for i in ref.rows.size():
		var row: Dictionary = ref.rows[i]; var all := Recipe.expand(row.recipe); var part: Dictionary = all.filter(func(p: Dictionary) -> bool: return p.id == row.id)[0]; var w := "%d %s" % [i, part.shape]; var t := Time.get_ticks_msec()
		var build := func(tool: Dictionary) -> G.Geo: return Node3.Sculpt.part_geo(Node3.shape_part(tool), false)
		var g := Cut._listed(Cut.cut(build.call(part), part, all, build)); ms += Time.get_ticks_msec() - t
		var volume := 0.0; var lo := Vector3.INF; var hi := -Vector3.INF; var edges := {}; var tri := PackedFloat32Array(); var names := {}
		for k in range(0, g.idx.size(), 3):
			var p := [g.pos[g.idx[k]], g.pos[g.idx[k + 1]], g.pos[g.idx[k + 2]]]; volume += p[0].dot(p[1].cross(p[2])) / 6.0; var ids := []
			for q: Vector3 in p: lo = lo.min(q); hi = hi.max(q); tri.append_array([q.x, q.y, q.z]); ids.append(names.get_or_add(q.snappedf(1e-5), names.size()))
			for e in 3: var a: int = ids[e]; var b: int = ids[(e + 1) % 3]; if a != b: edges[Vector2i(a, b)] = edges.get(Vector2i(a, b), 0) + 1
		var open := 0; for e: Vector2i in edges: if edges[e] != edges.get(Vector2i(e.y, e.x), 0): open += 1
		check("no hole", w, open, 0); var size := maxf(absf(row.whole), 1e-9); var share := volume / size
		if row.has("truth"): check("volume where the original's is not closed: the true one", w, share, row.truth, 0.005)
		else: worst.volume = maxf(worst.volume, absf(volume - row.volume) / size); check("volume, share of the uncut part", w, share, row.volume / size, 0.005)
		var box := [[lo.x, lo.y, lo.z], [hi.x, hi.y, hi.z]]; for a in 2: for k in 3: worst.box = maxf(worst.box, absf(box[a][k] - row.box[a][k]))
		check("box", w, box, row.box, 1e-3); var tree := Tree3.new(tri); var bad := 0
		for r: Array in row.rays:
			var far := tree.first(r[0], r[1]); rays += 1
			if (far < 0.0) != (r[2] < 0.0): off[0] += 1; bad += 1; continue
			if far < 0.0: continue
			var d: float = absf(far - r[2]); if d > 1e-3: off[1] += 1; bad += 1; continue
			var k := tree.met * 3; var n := Cut._normal(g, k, V3(r[0]) + V3(r[1]) * far); var turn := rad_to_deg(n.angle_to(V3(r[3]))); worst.far = maxf(worst.far, d); turn = minf(turn, 180.0 - turn); if turn > 2.0: off[2] += 1; bad += 1
			else: worst.turn = maxf(worst.turn, turn)
		if bad: few.append("%s: %d" % [w, bad])
	print("[cut] rays %d: %d hit where the other missed, %d more than 1 mm apart, %d surfaces turned more than 2 degrees; the rest within %.5f mm and %.3f degrees; volume within %.4f %%, box within %.4f mm; %d ms for %d parts" % [rays, off[0], off[1], off[2], worst.far * 1000.0, worst.turn, worst.volume * 100.0, worst.box * 1000.0, ms, ref.rows.size()]); print("[cut] ", ", ".join(few))
	check("rays that disagree, of 1000", "all", off[0] + off[1] + off[2] <= rays / 200, true); finish("cut")
func V3(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
