extends RefCounted
## addons/godot_clay/motion/motion_surface.gd — the solids a hand may lie on, as upright boxes.
## License: AGPL-3.0-or-later (godot_clay).
##
## After godot_cartoon project/acting/surface.gd (the author's own project): the same question, "what is the highest
## top under this point", asked of boxes. That file collects every mesh of a set; here the boxes are named in the cue
## sheet ("surfaces") or added from nodes with add_node(), and they do not move during a take (a pure function).
##   "surfaces": { "table": { "pos": [x, y, z] (centre of the box), "size": [w, h, d], "yaw": radians } }

var boxes: Array = []      # [inverse transform, half size, top y, name]


func add_box(name: String, centre: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), centre)
	boxes.append([xf.affine_inverse(), size * 0.5, centre.y + size.y * 0.5, name])


func add_sheet(surfaces: Dictionary) -> void:
	for name in surfaces:
		var q: Dictionary = surfaces[name]
		add_box(str(name), Vector3(q.pos[0], q.pos[1], q.pos[2]), Vector3(q.size[0], q.size[1], q.size[2]), float(q.get("yaw", 0.0)))


## A MeshInstance3D (or any node with one below it) standing upright: its bounding box, where it is now.
func add_node(node: Node3D, name: String = "") -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var bb: AABB = (node as MeshInstance3D).mesh.get_aabb()
		var gx := node.global_transform if node.is_inside_tree() else node.transform
		var sc := gx.basis.get_scale()
		add_box(name if name != "" else str(node.name), gx * bb.get_center(), bb.size * sc, gx.basis.get_euler().y)
	for c in node.get_children():
		if c is Node3D:
			add_node(c, name)


## the highest top at the point's XZ that lies in [p.y - down, p.y + up]; `margin` widens the boxes. null = nothing there
func top_at(p: Vector3, down: float = 0.08, up: float = 0.08, margin: float = 0.0) -> Variant:
	var best: Variant = null
	for e in boxes:
		if e[2] > p.y + up or e[2] < p.y - down:
			continue
		var l: Vector3 = e[0] * Vector3(p.x, e[2] - 0.0005, p.z)
		var h: Vector3 = e[1]
		if absf(l.x) <= h.x + margin and absf(l.z) <= h.z + margin and (best == null or e[2] > float(best)):
			best = e[2]
	return best


## the centre of a named box's top (a reach target: "surface:<name>")
func top_centre(name: String) -> Variant:
	for e in boxes:
		if e[3] == name:
			var xf: Transform3D = (e[0] as Transform3D).affine_inverse()
			return Vector3(xf.origin.x, e[2], xf.origin.z)
	return null
