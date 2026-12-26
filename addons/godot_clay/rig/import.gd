extends RefCounted
## Any character: a GLB or FBX file as armature, meshes with weights, and its movements. License: AGPL-3.0-or-later (godot_clay).
##
##   var c := Import.load_file("hero.glb"); var who := Humanoid.find(c.armature)                    # rig/humanoid.gd: which bone is which
##   var walk := Import.action(c, "Walk"); Action.pose_at(c.armature, walk, 12)
##
## Everything comes out in metres in the scene's space, standing as the file has it at rest. A bone's Y axis is laid along the bone, towards what hangs on
## it, as everywhere in this package (Unreal's bones, for one, run along X); `turn` keeps how the file's axes stand to that. Nothing in the file is run.

const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const FCurve := preload("res://addons/godot_clay/rig/fcurve.gd")
const Frames := preload("res://addons/godot_clay/rig/frames.gd")
const Pose := preload("res://addons/godot_clay/rig/pose.gd")
const RigMesh := preload("res://addons/godot_clay/rig/mesh.gd")
const Weights := preload("res://addons/godot_clay/rig/weights.gd")
const AXIS := 1.0        # degrees: so near to its bone a Y axis stays as the file has it

## {armature, parts: [{name, mesh (a Godot mesh at rest, materials and shapes kept), weights}], animations: {name: Animation}, turn: {bone: Basis}, error}
## Movement is read `fps` times a second, by itself 120: every frame of 24, 30 and 60 is one of them. It begins with the first key in the file.
static func load_file(path: String, fps := 120.0) -> Dictionary:
	if not FileAccess.file_exists(path): return {"error": "there is no %s" % path}
	var fbx := path.get_extension().to_lower() == "fbx"; var doc: GLTFDocument = FBXDocument.new() if fbx else GLTFDocument.new(); var state: GLTFState = FBXState.new() if fbx else GLTFState.new()
	if doc.append_from_file(path, state) != OK: return {"error": "cannot read %s" % path}
	var top := doc.generate_scene(state, fps, true)
	if top == null: return {"error": "nothing in %s" % path}
	var out := from_scene(top); top.free(); return out

static func from_scene(top: Node) -> Dictionary:
	var found := _find(top, "Skeleton3D")
	if found.is_empty(): return {"error": "it has no skeleton"}
	found.sort_custom(func(a: Skeleton3D, b: Skeleton3D) -> bool: return a.get_bone_count() > b.get_bone_count())
	var sk: Skeleton3D = found[0]; var at := _placed(sk, top); var skins := []
	for m: MeshInstance3D in _find(top, "MeshInstance3D"): if m.mesh: skins.append(m)
	var made := from_skeleton(sk, at, _ends(skins, sk, at)); var out := {"armature": made.armature, "turn": made.turn, "parts": [], "animations": {}, "error": "", "bones": [], "at": at}
	for i in sk.get_bone_count(): out.bones.append([sk.get_bone_parent(i), sk.get_bone_rest(i)])
	for m: MeshInstance3D in skins: out.parts.append(_part(m, top, sk, at, made.armature))
	for p: AnimationPlayer in _find(top, "AnimationPlayer"): for n in p.get_animation_list(): out.animations[String(n)] = p.get_animation(n)
	return out

static func _find(n: Node, type: String, out: Array = []) -> Array:
	if n.is_class(type): out.append(n)
	for c in n.get_children(): _find(c, type, out)
	return out

static func _placed(n: Node, top: Node) -> Transform3D:
	var t := Transform3D()
	while n != null:
		if n is Node3D: t = (n as Node3D).transform * t
		if n == top: break
		n = n.get_parent()
	return t

# ---- the bones ------------------------------------------------------------------------------------------------------
## Each bone's frame at rest in the scene, without the size the file may have on the way.
static func _rests(sk: Skeleton3D, at: Transform3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in sk.get_bone_count(): var t := at * sk.get_bone_global_rest(i); out.append(Transform3D(Basis(Pose.turn_of(t.basis)), t.origin))
	return out

## {armature, turn}. `ends`: bone index -> where its skin reaches (own axes), for bones that nothing hangs on.
static func from_skeleton(sk: Skeleton3D, at := Transform3D(), ends := {}) -> Dictionary:
	var n := sk.get_bone_count(); var rest := _rests(sk, at); var turn := {}; var turned: Array[Basis] = []; var bones := []; var long := PackedFloat32Array(); turned.resize(n); bones.resize(n); long.resize(n)
	for i in down(sk):
		var way := Vector3.ZERO; var most := 0; var up := sk.get_bone_parent(i); var y := rest[i].basis.y; var c := Basis(); var l := 0.0
		for k in sk.get_bone_children(i):       # what carries most; of equals (fingers) the one nearest to where the axis points
			var d := rest[k].origin - rest[i].origin; var size := _count(sk, k)
			if d.length() > 1e-4 and (size > most or (size == most and y.angle_to(d) < y.angle_to(way))): most = size; way = d
		if most > 0:
			l = way.length()
			if y.angle_to(way) > deg_to_rad(AXIS): c = Basis(Frames.between(Vector3.UP, (rest[i].basis.transposed() * way).normalized(), Vector3.RIGHT))
		else:       # a last bone: along its skin, else on as the one before it
			var e: Vector3 = ends.get(i, Vector3.ZERO); var k := e.abs().max_axis_index(); l = e.length()
			if l > 1e-3: var axis := Vector3.ZERO; axis[k] = signf(e[k]); c = Basis(Frames.between(Vector3.UP, axis, Vector3.RIGHT))
			elif up >= 0: c = turned[up]; l = long[up] * 0.5
		turned[i] = c; long[i] = maxf(l, 2e-3); var own := rest[i].basis * c; var called := String(sk.get_bone_name(i))
		if not c.is_equal_approx(Basis()): turn[called] = c
		var flat := Armature.basis_of(own.y, 0.0).transposed() * own; bones[i] = {"name": called, "head": rest[i].origin, "tail": rest[i].origin + own.y * long[i], "roll": rad_to_deg(atan2(flat.z.x, flat.x.x)), "parent": String(sk.get_bone_name(up)) if up >= 0 else ""}
	return {"armature": Armature.from(bones), "turn": turn}

static func down(sk: Skeleton3D) -> PackedInt32Array:
	var out := PackedInt32Array(sk.get_parentless_bones()); var i := 0
	while i < out.size(): out.append_array(sk.get_bone_children(out[i])); i += 1
	return out

static func _count(sk: Skeleton3D, i: int) -> int:
	var n := 1
	for k in sk.get_bone_children(i): n += _count(sk, k)
	return n

# ---- the skin -------------------------------------------------------------------------------------------------------
## [bone, its inverse rest as the skin has it] per number a vertex may name.
static func _binds(m: MeshInstance3D, sk: Skeleton3D) -> Array:
	var out := []
	if m.skin == null: return out
	for i in m.skin.get_bind_count(): var n := m.skin.get_bind_name(i); out.append([sk.find_bone(n) if n != &"" else m.skin.get_bind_bone(i), m.skin.get_bind_pose(i)])
	return out

## How far the skin of the last bones goes from their heads, in their own axes.
static func _ends(skins: Array, sk: Skeleton3D, at: Transform3D) -> Dictionary:
	var out := {}; var rest := _rests(sk, at); var last := {}
	for i in rest.size(): if sk.get_bone_children(i).is_empty(): last[i] = AABB()
	for m: MeshInstance3D in skins:
		var binds := _binds(m, sk)
		for s in m.mesh.get_surface_count() if binds.size() else 0:
			var a := m.mesh.surface_get_arrays(s); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if a[Mesh.ARRAY_BONES] == null or v.is_empty(): continue
			var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]; var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var c := ids.size() / v.size()
			for i in ids.size():
				if w[i] < 0.5 or not last.has(binds[ids[i]][0]): continue
				var b: int = binds[ids[i]][0]; last[b] = (last[b] as AABB).expand(rest[b].affine_inverse() * (at * sk.get_bone_global_rest(b) * binds[ids[i]][1] * v[i / c]))
	for i: int in last:
		var box: AABB = last[i]; var e := Vector3.ZERO
		for k in 3: e[k] = box.end[k] if box.end[k] > -box.position[k] else box.position[k]
		var k := e.abs().max_axis_index(); var o := Vector3.ZERO; o[k] = e[k]; out[i] = o
	return out

## A mesh as it stands at rest in the scene, with its weights by the armature's bones. A mesh without weights goes with the bone it hangs on.
static func _part(m: MeshInstance3D, top: Node, sk: Skeleton3D, at: Transform3D, armature: RefCounted) -> Dictionary:
	var binds := _binds(m, sk); var move: Array[Transform3D] = []; var place := _placed(m, top); var out := ArrayMesh.new(); var source := m.mesh; var shapes: int = (source as ArrayMesh).get_blend_shape_count() if source is ArrayMesh else 0; var given := []
	for b: Array in binds: move.append(at * sk.get_bone_global_rest(b[0]) * b[1] if b[0] >= 0 else place)
	if shapes: out.blend_shape_mode = (source as ArrayMesh).blend_shape_mode; for k in shapes: out.add_blend_shape((source as ArrayMesh).get_blend_shape_name(k))
	for s in source.get_surface_count():
		var a := source.surface_get_arrays(s); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var skinned: bool = a[Mesh.ARRAY_BONES] != null and binds.size() > 0; var ids: PackedInt32Array = a[Mesh.ARRAY_BONES] if skinned else PackedInt32Array(); var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS] if skinned else PackedFloat32Array()
		var c := ids.size() / maxi(1, v.size()); var each: Array[Transform3D] = []; given.append([ids, w, c])
		for i in v.size():
			if not skinned: each.append(place); continue
			var t := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO); var all := 0.0
			for k in range(i * c, (i + 1) * c):
				if w[k] <= 0.0: continue
				var q := move[ids[k]]; all += w[k]; t.origin += q.origin * w[k]
				for x in 3: t.basis[x] += q.basis[x] * w[k]
			if all > 0.0: t.origin /= all; for x in 3: t.basis[x] /= all
			each.append(t if all > 0.0 else place)
		a = _moved(a, each, true); a[Mesh.ARRAY_BONES] = null; a[Mesh.ARRAY_WEIGHTS] = null; var bent: Array[Array] = []
		if shapes: for shape: Array in source.surface_get_blend_shape_arrays(s): bent.append(_moved(shape, each, out.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED))
		out.add_surface_from_arrays((source as ArrayMesh).surface_get_primitive_type(s) if source is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES, a, bent); out.surface_set_material(s, m.get_active_material(s))
	var mesh := RigMesh.from(out); var weights := Weights.empty(mesh, armature.names()); var hangs: int = sk.find_bone(m.get_parent().bone_name) if m.get_parent() is BoneAttachment3D else sk.get_parentless_bones()[0]
	for s in given.size():
		var g: Array = given[s]; var map: PackedInt32Array = mesh.maps[s]
		for i in map.size():
			if g[2] == 0: weights.w[hangs][map[i]] = 1.0; continue
			var sum := 0.0
			for k in range(i * g[2], (i + 1) * g[2]): sum += g[1][k]
			for k in range(i * g[2], (i + 1) * g[2]): if g[1][k] > 0.0 and binds[g[0][k]][0] >= 0: weights.w[binds[g[0][k]][0]][map[i]] = 0.0
			for k in range(i * g[2], (i + 1) * g[2]): if g[1][k] > 0.0 and binds[g[0][k]][0] >= 0: weights.w[binds[g[0][k]][0]][map[i]] += g[1][k] / sum
	return {"name": String(m.name), "mesh": out, "weights": weights}

## A mesh that hangs on no bone, as it stands in the scene.
static func still(m: MeshInstance3D, top: Node) -> ArrayMesh:
	var out := ArrayMesh.new(); var place := _placed(m, top)
	for s in m.mesh.get_surface_count():
		var a := m.mesh.surface_get_arrays(s); var each: Array[Transform3D] = []; each.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()); each.fill(place)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _moved(a, each, true)); out.surface_set_material(s, m.get_active_material(s))
	return out

static func _moved(a: Array, each: Array[Transform3D], points: bool) -> Array:
	var out := a.duplicate(); var v: PackedVector3Array = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for i in v.size(): v[i] = each[i] * v[i] if points else each[i].basis * v[i]
	out[Mesh.ARRAY_VERTEX] = v; out[Mesh.ARRAY_TANGENT] = null
	if a[Mesh.ARRAY_NORMAL] != null:
		var n: PackedVector3Array = (a[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		for i in n.size(): n[i] = (each[i].basis.inverse().transposed() * n[i]).normalized() if points else each[i].basis * n[i]
		out[Mesh.ARRAY_NORMAL] = n
	return out

# ---- movement -------------------------------------------------------------------------------------------------------
## One of the file's animations as an action, a key on every frame (frame 1 is its first moment). Channels that stand still get one key.
static func action(c: Dictionary, called: String, fps := 24.0) -> Dictionary:
	var a: Animation = c.animations[called]; var n := int(roundf(a.length * fps)) + 1; var poses: Array[RefCounted] = []
	for f in n: poses.append(pose_at(c, a, minf(f / fps, a.length)))
	return from_poses(c.armature, poses)

## A key per pose, from frame `first` on, with straight lines between them.
static func from_poses(armature: RefCounted, poses: Array[RefCounted], first := 1.0) -> Dictionary:
	var bones := {}
	for i: int in armature.size():
		var ch := {"loc": [[], [], []], "quat": [[], [], [], []], "size": [[], [], []]}; var last := Quaternion.IDENTITY
		for p in poses:
			var q: Quaternion = p.rot[i] if p.rot[i].dot(last) >= 0.0 else -p.rot[i]; last = q; var v := [q.w, q.x, q.y, q.z]
			for k in 3: ch.loc[k].append(p.loc[i][k]); ch.size[k].append(p.size[i][k])
			for k in 4: ch.quat[k].append(v[k])
		var out := {}
		for name: String in ch:
			var still := true; var curves := []
			for row: Array in ch[name]:
				var flat: bool = row.min() + 1e-7 >= row.max(); var keys := []
				for f in 1 if flat else row.size(): keys.append({"frame": first + f, "value": row[f], "interpolation": "linear"})
				still = still and flat and absf(row[0] - (1.0 if name == "size" or (name == "quat" and curves.is_empty()) else 0.0)) < 1e-7; curves.append(FCurve.from(keys))
			if not still: out[name] = curves
		if out: bones[armature.bones[i].name] = out
	return {"bones": bones}

static func pose_at(c: Dictionary, a: Animation, t: float) -> RefCounted:
	var n: int = c.bones.size(); var own: Array[Transform3D] = []; var home: Array[Transform3D] = []; var now: Array[Transform3D] = []; home.resize(n); now.resize(n); var at: Transform3D = c.at; var by := {}
	for i in n: own.append(c.bones[i][1])
	for k in a.get_track_count():
		var i: int = c.armature.at(String(a.track_get_path(k).get_concatenated_subnames()))
		if i >= 0 and a.track_is_enabled(k): by.get_or_add(i, []).append(k)
	for i: int in by:
		var m := own[i]; var p := m.origin; var q := Pose.turn_of(m.basis); var z := Pose.size_of(m.basis)
		for k: int in by[i]:
			match a.track_get_type(k):
				Animation.TYPE_POSITION_3D: p = a.position_track_interpolate(k, t)
				Animation.TYPE_ROTATION_3D: q = a.rotation_track_interpolate(k, t)
				Animation.TYPE_SCALE_3D: z = a.scale_track_interpolate(k, t)
		own[i] = Transform3D(Basis(q) * Basis.from_scale(z), p)
	var out: Array[Transform3D] = []; out.resize(n)
	for i: int in c.armature.order():
		var up: int = c.bones[i][0]; home[i] = (home[up] if up >= 0 else Transform3D()) * c.bones[i][1]; now[i] = (now[up] if up >= 0 else Transform3D()) * own[i]
		out[i] = at * now[i] * home[i].affine_inverse() * at.affine_inverse() * c.armature.rest_at(i)       # how the skin moves is all that counts
	return Pose.from_frames(c.armature, out)
