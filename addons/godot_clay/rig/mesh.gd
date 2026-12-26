extends RefCounted
## A mesh as places and triangles, each place once: what weights are worked out on. License: AGPL-3.0-or-later (godot_clay).
## A Godot mesh holds a place again for every seam of its normals and texture; `maps` leads from those vertices to the places here.
## Triangles run as Godot draws them: clockwise seen from outside.

var verts := PackedVector3Array()
var tris := PackedInt32Array()
var maps: Array[PackedInt32Array] = []      # per surface of the Godot mesh: its vertex -> the place here

static func of(p_verts: PackedVector3Array, p_tris: PackedInt32Array) -> RefCounted:
	var m: RefCounted = load("res://addons/godot_clay/rig/mesh.gd").new(); m.verts = p_verts; m.tris = p_tris; return m

## A Godot mesh (triangle surfaces only), placed by `at`.
static func from(mesh: Mesh, at := Transform3D()) -> RefCounted:
	var m: RefCounted = load("res://addons/godot_clay/rig/mesh.gd").new(); var known := {}; var places := PackedVector3Array(); var all := PackedInt32Array()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s); var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]; var map := PackedInt32Array(); map.resize(v.size())
		for i in v.size():
			var key := v[i].snappedf(1e-5); var k: int = known.get(key, -1)
			if k < 0: k = places.size(); known[key] = k; places.append(at * v[i])
			map[i] = k
		m.maps.append(map)
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES: continue
		var idx := PackedInt32Array(range(v.size()))
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and arrays[Mesh.ARRAY_INDEX].size(): idx = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size() - 2, 3):
			var a := map[idx[t]]; var b := map[idx[t + 1]]; var c := map[idx[t + 2]]
			if a != b and b != c and c != a: all.append_array([a, b, c])
	m.verts = places; m.tris = all; return m

## Neighbours along the edges, per place.
func neighbours() -> Array[PackedInt32Array]:
	var sets := []; sets.resize(verts.size()); var out: Array[PackedInt32Array] = []
	for i in verts.size(): sets[i] = {}
	for t in range(0, tris.size(), 3):
		for k in 3: var a := tris[t + k]; var b := tris[t + (k + 1) % 3]; sets[a][b] = true; sets[b][a] = true
	for i in verts.size(): out.append(PackedInt32Array(sets[i].keys()))
	return out

## Which loose piece each place belongs to: {of: per place, count}.
func pieces() -> Dictionary:
	var up := PackedInt32Array(range(verts.size()))
	for t in range(0, tris.size(), 3):
		for k in 2:
			var a := tris[t]; var b := tris[t + k + 1]
			while up[a] != a: up[a] = up[up[a]]; a = up[a]
			while up[b] != b: up[b] = up[up[b]]; b = up[b]
			if a != b: up[maxi(a, b)] = mini(a, b)
	var label := {}; var out := PackedInt32Array(); out.resize(verts.size())
	for i in verts.size():
		var a := i
		while up[a] != a: a = up[a]
		out[i] = label.get_or_add(a, label.size())
	return {"of": out, "count": label.size()}

## The outward direction of each triangle (length 1, or zero for one without area).
func face_normals() -> PackedVector3Array:
	var out := PackedVector3Array()
	for t in range(0, tris.size(), 3):
		var a := verts[tris[t]]; out.append(_unit((verts[tris[t + 2]] - a).cross(verts[tris[t + 1]] - a)))
	return out

## Vector3.normalized() gives up on small ones: a triangle of millimetres still has a direction.
static func _unit(v: Vector3) -> Vector3:
	var l := sqrt(float(v.x) * v.x + float(v.y) * v.y + float(v.z) * v.z)
	return Vector3(v.x / l, v.y / l, v.z / l) if l > 1e-18 else Vector3.ZERO

## The outward direction of each place: the plain sum of its triangles' directions, or weighted by their corners' angles as Blender draws it.
func normals(by_angle := false) -> PackedVector3Array:
	var out := PackedVector3Array(); out.resize(verts.size()); var f := face_normals()
	for t in f.size():
		for k in 3:
			var a := tris[t * 3 + k]; var w := 1.0
			if by_angle: w = _unit(verts[tris[t * 3 + (k + 1) % 3]] - verts[a]).angle_to(_unit(verts[tris[t * 3 + (k + 2) % 3]] - verts[a]))
			out[a] += f[t] * w
	for i in out.size(): out[i] = _unit(out[i])
	return out

## What the mesh holds, in m³ (closed meshes).
func volume(places := verts) -> float:
	var sum := 0.0
	for t in range(0, tris.size(), 3): sum += places[tris[t]].dot(places[tris[t + 2]].cross(places[tris[t + 1]])) / 6.0
	return sum

## How far its places lie apart, over the longest way through the box around them.
func reach() -> float:
	var box := AABB(verts[0], Vector3.ZERO) if verts else AABB()
	for v in verts: box = box.expand(v)
	return box.size.length()

## A Godot mesh with rounded shading, one surface.
func to_godot() -> ArrayMesh:
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = normals(true); arrays[Mesh.ARRAY_INDEX] = tris
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays); return m
