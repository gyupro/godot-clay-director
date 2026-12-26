extends RefCounted
## From armature, mesh and weights to Godot's nodes: a Skeleton3D and a skinned MeshInstance3D under it. License: AGPL-3.0-or-later (godot_clay).
##
##   var r := Bind.bind(mesh, armature, weights); add_child(r.skeleton)

const RigMesh := preload("res://addons/godot_clay/rig/mesh.gd")

## Godot's bone names have no ":" and no "/".
static func bone_name(n: String) -> String: return n.replace(":", "_").replace("/", "_")

static func skeleton_of(armature: RefCounted) -> Skeleton3D:
	var sk := Skeleton3D.new(); sk.name = "Skeleton"
	for i: int in armature.size(): sk.add_bone(bone_name(armature.bones[i].name))
	for i: int in armature.size():
		if armature.parent_of(i) >= 0: sk.set_bone_parent(i, armature.parent_of(i))
		sk.set_bone_rest(i, armature.rest_local(i))
	sk.reset_bone_poses(); return sk

static func skin_of(armature: RefCounted) -> Skin:
	var skin := Skin.new()
	for i: int in armature.size(): skin.add_named_bind(bone_name(armature.bones[i].name), armature.rest_at(i).affine_inverse())
	return skin

## mesh: a Godot mesh in the armature's space, whose materials and shapes are kept, or a rig/mesh.gd. weights: of that mesh (made on RigMesh.from(mesh)).
## o: {count: 4 or 8 bones per vertex; without it 8 where a vertex needs them}. Returns {skeleton, mesh_instance}, or {} when the armature is none; `weights.report` has the reasons.
static func bind(mesh: Variant, armature: RefCounted, weights: RefCounted, o := {}) -> Dictionary:
	if not armature.check().is_empty() or not weights.ok: return {}
	var count: int = o.get("count", 8 if weights.most() > 4 else 4); var t: Dictionary = weights.table(count); var out := ArrayMesh.new(); var source: Mesh = mesh if mesh is Mesh else null
	if source == null: source = mesh.to_godot()
	var whole := PackedInt32Array(range(weights.mesh.verts.size())); var shapes := source is ArrayMesh and (source as ArrayMesh).get_blend_shape_count() > 0
	if shapes:
		out.blend_shape_mode = (source as ArrayMesh).blend_shape_mode
		for k in (source as ArrayMesh).get_blend_shape_count(): out.add_blend_shape((source as ArrayMesh).get_blend_shape_name(k))
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s); var map: PackedInt32Array = weights.mesh.maps[s] if weights.mesh.maps.size() > s else whole; var ids := PackedInt32Array(); var vals := PackedFloat32Array()
		for i in map: ids.append_array(t.bones.slice(i * count, (i + 1) * count)); vals.append_array(t.weights.slice(i * count, (i + 1) * count))
		arrays[Mesh.ARRAY_BONES] = ids; arrays[Mesh.ARRAY_WEIGHTS] = vals; var kind := Mesh.PRIMITIVE_TRIANGLES; var bent: Array[Array] = []
		if shapes: bent = source.surface_get_blend_shape_arrays(s)
		if source is ArrayMesh: kind = (source as ArrayMesh).surface_get_primitive_type(s)
		out.add_surface_from_arrays(kind, arrays, bent, {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if count > 4 else 0)
		out.surface_set_material(s, source.surface_get_material(s))
	var sk := skeleton_of(armature); var mi := MeshInstance3D.new(); mi.name = "Mesh"; mi.mesh = out; mi.skin = skin_of(armature); sk.add_child(mi); mi.skeleton = NodePath("..")
	sk.transform = armature.object; return {"skeleton": sk, "mesh_instance": mi}

## Where the weights and these frames (armature space) put the places: what the graphics card does, for measuring. Each place by its `count` largest weights.
static func deform(weights: RefCounted, armature: RefCounted, frames: Array[Transform3D], count := 4) -> PackedVector3Array:
	var t: Dictionary = weights.table(count); var move: Array[Transform3D] = []; var out := PackedVector3Array(); var verts: PackedVector3Array = weights.mesh.verts
	for i in frames.size(): move.append(frames[i] * armature.rest_at(i).affine_inverse())
	for i in verts.size():
		var p := Vector3.ZERO
		for k in range(i * count, (i + 1) * count): if t.weights[k] > 0.0: p += move[t.bones[k]] * verts[i] * t.weights[k]
		out.append(p)
	return out
