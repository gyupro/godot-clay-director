extends RefCounted
## Parts that cut: a window in a wall, a hollow in a bowl (subtract), a half dome (intersect). A cutter is never drawn; it takes from the part it hangs on, in the order of the recipe.
## Ported from CozyClay 3.3.10: src/sculpt-csg.js, which cuts with three-bvh-csg. Here Godot's own CSG (Manifold) does it. That one keeps neither normals nor colours, so every
## triangle takes its number along as its place in a picture, and each corner of the result reads its normal from the triangle it lies on.      License: AGPL-3.0-or-later (godot_clay).
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")

static func has_cutter(part: Dictionary, all: Array) -> bool: return all.any(func(p: Dictionary) -> bool: return p.has("op") and p.get("parent") == part.id)
## geo: the mesh of `part` in its own frame. all: every part of the recipe as Recipe.expand gives them. build: func(cutter) -> G.Geo. A cut that leaves nothing is left out and told.
static func cut(geo: G.Geo, part: Dictionary, all: Array, build: Callable) -> G.Geo:
	var back := []
	for tool: Dictionary in all:
		if not tool.has("op") or tool.get("parent") != part.id: continue
		if back.is_empty(): back = M4.inverse(part.matrix)
		var next := _evaluate(geo, _moved(build.call(tool), M4.mul(back, tool.matrix)), tool.op)
		if next == null: push_warning("sculpt: skipped %s \"%s\" on \"%s\" (it leaves nothing); the part is drawn without that cut" % [tool.op, tool.id, part.id])
		else: geo = next
	return geo
static func _moved(g: G.Geo, m: Array) -> G.Geo:
	var out := G.Geo.new(); out.idx = g.idx
	for p in g.pos: out.pos.append(V64.to(M4.at(m, V64.of(p))))
	for n in g.nor: out.nor.append(V64.to(M4.along(m, V64.of(n))).normalized())
	return out
static func _listed(g: G.Geo) -> G.Geo:
	if g.idx.size(): return g
	var out := g.copy(); out.idx = PackedInt32Array(range(g.pos.size())); return out
static func _numbered(g: G.Geo, m: Material) -> ArrayMesh:
	var p := PackedVector3Array(); var uv := PackedVector2Array(); var a := []; a.resize(Mesh.ARRAY_MAX)
	for i in range(0, g.idx.size(), 3):
		for k: int in [0, 2, 1]: p.append(g.pos[g.idx[i + k]]); uv.append(Vector2(i / 3, 0.0))
	a[Mesh.ARRAY_VERTEX] = p; a[Mesh.ARRAY_TEX_UV] = uv; var out := ArrayMesh.new(); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); out.surface_set_material(0, m); return out
static func _evaluate(a: G.Geo, b: G.Geo, op: String) -> G.Geo:
	a = _listed(a); b = _listed(b)
	var both := CSGCombiner3D.new(); var own := StandardMaterial3D.new(); var other := StandardMaterial3D.new()
	for row: Array in [[a, own, CSGShape3D.OPERATION_UNION], [b, other, CSGShape3D.OPERATION_SUBTRACTION if op == "subtract" else CSGShape3D.OPERATION_INTERSECTION]]: var n := CSGMesh3D.new(); n.mesh = _numbered(row[0], row[1]); n.operation = row[2]; both.add_child(n)
	both.call("_update_shape"); var made := both.bake_static_mesh(); both.free(); if made == null: return null
	var out := G.Geo.new()
	for s in made.get_surface_count():
		var mine := made.surface_get_material(s) == own; var from := a if mine else b; var turned := -1.0 if not mine and op == "subtract" else 1.0; var arrays := made.surface_get_arrays(s); var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in range(0, pos.size(), 3):
			for k: int in [0, 2, 1]: out.idx.append(out.pos.size()); out.pos.append(pos[i + k]); out.nor.append(_normal(from, roundi(uv[i + k].x) * 3, pos[i + k]) * turned)
	return out if out.pos.size() else null
## The normal of a triangle's corners at a point on it.
static func _normal(g: G.Geo, i: int, p: Vector3) -> Vector3:
	var a := g.pos[g.idx[i]]; var u := g.pos[g.idx[i + 1]] - a; var v := g.pos[g.idx[i + 2]] - a; var w := p - a; var n := u.cross(v); var l := n.length_squared(); if l == 0.0: return g.nor[g.idx[i]]
	var y := clampf(w.cross(v).dot(n) / l, 0.0, 1.0); var z := clampf(u.cross(w).dot(n) / l, 0.0, 1.0 - y); return (g.nor[g.idx[i]] * (1.0 - y - z) + g.nor[g.idx[i + 1]] * y + g.nor[g.idx[i + 2]] * z).normalized()
