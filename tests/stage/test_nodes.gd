extends "res://tests/stage/lib.gd"
## The nodes of things (stage/build/shapes.gd, thing_nodes.gd, sculpt_node.gd, assets.gd, stage/model_file.gd) against what CozyClay draws.
##   godot --headless --path . -s res://tests/stage/test_nodes.gd -- ref=out/stage/nodes.json      License: AGPL-3.0-or-later (godot_clay).
const Shapes := preload("res://addons/godot_clay/stage/build/shapes.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const SculptNode := preload("res://addons/godot_clay/stage/build/sculpt_node.gd")
const Assets := preload("res://addons/godot_clay/stage/build/assets.gd")
const Files := preload("res://addons/godot_clay/stage/model_file.gd")
const Recipe := preload("res://addons/godot_clay/stage/recipe.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const NEAR := 2e-6
const NORMAL := 1.2e-4            # Godot stores a normal in two 16-bit numbers: 0.007 degrees at most

func solid(group: String, what: String, got: Dictionary, want: Dictionary) -> void:
	check(group + ": corners", what, [got.pos, got.idx], [want.pos, want.idx], NEAR); check(group + ": normals", what, got.nor, want.nor, NORMAL)

func flat(list: PackedVector3Array, t: Transform3D, turn := false) -> Array:
	var out := []; for v in list: var p := t.basis * v if turn else t * v; out.append_array([p.x, p.y, p.z])
	return out
## Corners, normals and triangles of a mesh node; Godot's front faces go the other way round, so the last two corners of a triangle are swapped back.
func mesh_of(n: MeshInstance3D) -> Dictionary:
	var a := n.mesh.surface_get_arrays(0); var i: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var idx := []
	for k in range(0, i.size(), 3): idx.append_array([i[k], i[k + 2], i[k + 1]])
	return {"pos": flat(a[Mesh.ARRAY_VERTEX], n.transform), "nor": flat(a[Mesh.ARRAY_NORMAL], n.transform, true), "idx": idx}
## A node's place seen from `root`, neither of them in the tree.
func seen_from(root: Node3D, node: Node) -> Transform3D:
	var to := Transform3D.IDENTITY; var up := node
	while up is Node3D:
		to = (up as Node3D).transform * to
		if up == root: break
		up = up.get_parent()
	return to
func corners(root: Node3D) -> Array:
	var seen := {}
	for mi in Assets.meshes(root):
		var to := seen_from(root, mi); var bones := []; var sk: Node = mi.get_node_or_null(mi.skeleton) if mi.skin != null else null
		if sk is Skeleton3D:
			to = seen_from(root, sk)
			for b in mi.skin.get_bind_count():
				var j := mi.skin.get_bind_bone(b)
				if j < 0: j = sk.find_bone(mi.skin.get_bind_name(b))
				bones.append(sk.get_bone_global_pose(j) * mi.skin.get_bind_pose(b))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s); var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for v in pos.size():
				var p := pos[v]
				if bones.size():
					var n: int = a[Mesh.ARRAY_BONES].size() / pos.size(); p = Vector3.ZERO
					for k in n: p += bones[a[Mesh.ARRAY_BONES][v * n + k]] * pos[v] * a[Mesh.ARRAY_WEIGHTS][v * n + k]
				p = to * p; seen["%.5f %.5f %.5f" % [p.x + 0.0, p.y + 0.0, p.z + 0.0]] = p
	return seen.values()
## The hull lists the same faces in another order: its corner that is at this place and looks this way.
static func _like(pos: PackedVector3Array, nor: PackedVector3Array, row: Array) -> int:
	var best := 0; var least := INF
	for i in pos.size():
		var far := pos[i].distance_to(Vector3(row[1], row[2], row[3])) + nor[i].distance_to(Vector3(row[4], row[5], row[6]))
		if far < least: least = far; best = i
	return best
## The largest distance from a corner of one list to the nearest of the other, both ways.
func apart(a: Array, b: Array) -> float:
	var far := 0.0
	for pair: Array in [[a, b], [b, a]]:
		for p: Vector3 in pair[0]: far = maxf(far, pair[1].map(func(q: Vector3) -> float: return p.distance_to(q)).min())
	return far

func _initialize() -> void:
	var ref := reference()
	for kind: String in ref.shapes: solid("shapes", kind, mesh_of(Nodes.content({"renderer": kind, "color": "#c2c6c8"}) as MeshInstance3D), ref.shapes[kind])
	for i in ref.cards.size():
		var c: Array = ref.cards[i]; var got := mesh_of(Nodes.content(c[0]) as MeshInstance3D); got.idx = c[1].idx; solid("cards", "#%d" % i, got, c[1])
	var bytes := {}
	for f: Array in ref.files:
		bytes[f[0]] = Marshalls.base64_to_raw(f[1]); var got := Files.measure(bytes[f[0]], f[0])
		if not got.has("error"): got.id = Files.id_of(bytes[f[0]])
		check("model files", f[0], got, f[2], 1e-6, false)
	for m: Dictionary in ref.models:
		var node := Assets.stand(bytes[m.name], m.height)
		if node == null: check("models", m.name, "nothing", "a model"); continue
		var box: Dictionary = Files.box_of(node); check("models: how they stand", "%s %.1f m" % [m.name, m.height], [[box.min.x, box.min.y, box.min.z], [box.max.x, box.max.y, box.max.z]], m.box, 2e-5)
		var want := m.corners.map(func(t: String) -> Vector3: var p := t.split(" "); return Vector3(float(p[0]), float(p[1]), float(p[2]))) as Array; var got := corners(node); check("models: every corner", "%s %.1f m" % [m.name, m.height], apart(got, want) < 3e-5, true); node.free()
	for i in ref.sculpts.size():
		var s: Array = ref.sculpts[i]; var root := SculptNode.build(s[0]); check("sculpts: parts", "#%d" % i, root.get_children().map(func(n: Node) -> String: return n.get_meta("sculpt_part")), s[1].map(func(p: Dictionary) -> String: return p.id))
		for k in s[1].size():
			var p: Dictionary = s[1][k]; var n := root.get_child(k) as MeshInstance3D; var a := n.mesh.surface_get_arrays(0); var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var box := n.mesh.get_aabb(); var what := "#%d %s" % [i, p.id]
			check("sculpts: size", what, [pos.size(), a[Mesh.ARRAY_INDEX].size() / 3], [p.corners, p.triangles])
			if pos.size() != int(p.corners): continue
			check("sculpts: box", what, [[box.position.x, box.position.y, box.position.z], [box.end.x, box.end.y, box.end.z]], p.box, 1e-5); check("sculpts: place", what, M4.from_transform(n.transform), p.matrix, 1e-6); check("sculpts: shadow", what, n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, p.shadow)
			for row: Array in p.at:
				var v := int(row[0])
				if p.id.begins_with("convex"): v = _like(pos, nor, row)
				var q := pos[v]; var u := nor[v]; var got := [row[0], q.x, q.y, q.z, u.x, u.y, u.z]; check("sculpts: corners", "%s %d" % [what, v], got.slice(0, 4), row.slice(0, 4), 1e-5); check("sculpts: normals", "%s %d" % [what, v], got.slice(4), row.slice(4, 7), 2e-3)
				if row.size() > 7: var c: Color = a[Mesh.ARRAY_COLOR][v]; check("sculpts: colours", "%s %d" % [what, v], [c.r, c.g, c.b], row.slice(7), 5e-3)
		root.free()
	for i in ref.trees.size():
		var t: Array = ref.trees[i]; var root := Node3D.new(); var nodes := Nodes.build(root, t[0]); var frames := [0.0, 37.0, 95.0]
		for o: Dictionary in t[0]:
			var bodies := root.find_children("*", "GeometryInstance3D", true, false).filter(func(n: Node) -> bool: return nodes[o.id].is_ancestor_of(n))
			check("an empty, a light and an effect have no mesh", o.id, bodies.size() == 0, o.renderer in ["empty", "light", "effect"])
		for k: int in [2, 0, 1]:
			Nodes.place(nodes, t[0], frames[k], t[1])
			for row: Array in t[2][k]: check("the tree: seen", "#%d %s at %d" % [i, row[0], frames[k]], (nodes[row[0]] as Node3D).visible, row[1]); if row[1]: check("the tree: places", "#%d %s at %d" % [i, row[0], frames[k]], M4.from_transform((nodes[row[0]] as Node3D).transform), row[2], 1e-5)
		root.free()
	finish("nodes")
