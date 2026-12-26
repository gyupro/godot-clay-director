extends RefCounted
## A body to pose by hand: its bones as plain numbers (parent, local position, local turn), the pose it was bound in, where it stands, and its skin.
## The solvers of this folder read and turn the bones here; `write` puts the pose on a Skeleton3D. Metres throughout (CozyClay's rigs are in centimetres
## under a group scaled by 0.01, so a hips position stored in one of its keys is a hundredth of itself here: ik_keys.gd from_json does that).
## Takes the place of the three.js bone tree in CozyClay 3.3.10 src/motion (AGPL-3.0-or-later): find-bone.js, rig-snapshot.js, the bind and rest
## positions of ik.js.
##
##   var body := PoseRig.of_figure(RigModel.build())        # or of_rig("x-bot-tpose", "cube"), or any character with a Skeleton3D and a skin
##   body.turn(body.find("Head"), Quaternion(Vector3.UP, 0.3)); body.write(skeleton)

const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
## The standing pose a character comes in: turns in front of the bind's own (radians, x y z order).
const STAND := {"LeftArm": Vector3(1.5632, 0.1164, -0.2889), "RightArm": Vector3(1.5632, -0.1164, 0.2889), "LeftForeArm": Vector3(-0.0076, 0.0003, -0.0874), "RightForeArm": Vector3(-0.0076, -0.0003, 0.0874)}

var names := PackedStringArray(); var parent := PackedInt32Array(); var pos: Array[Vector3] = []; var quat: Array[Quaternion] = []
var bind_pos: Array[Vector3] = []; var bind_quat: Array[Quaternion] = []
var place := Transform3D()       # where the body stands; one scale for all axes
var skin := []                   # one per mesh: {pos: PackedVector3Array (bind, body space), bones: PackedInt32Array, weights: PackedFloat32Array}, `per` bones a vertex
var cache := {}                  # what is measured once per body (contact.gd, capsules.gd, fingers.gd)
var _order := PackedInt32Array()

static func normal_name(n: Variant) -> String:
	var out := ""
	for c in str(n) if n != null else "": if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9"): out += c.to_lower()
	return out

func add(n: String, p: int, at: Vector3, q: Quaternion) -> void: names.append(n); parent.append(p); pos.append(at); quat.append(q); bind_pos.append(at); bind_quat.append(q)

## The bones in the order a walk down the tree meets them: a name that fits twice means the first.
func _walk() -> PackedInt32Array:
	if _order.size() == names.size(): return _order
	var kids := {}; _order = PackedInt32Array(); var open := []
	for i in names.size(): kids.get_or_add(parent[i], []).append(i)
	open = kids.get(-1, []).duplicate(); open.reverse()
	while open.size():
		var i: int = open.pop_back(); var under: Array = kids.get(i, []).duplicate(); under.reverse(); open.append_array(under); _order.append(i)
	return _order

## The bone whose name is, or ends in, `n` ("LeftHand" also finds "mixamorig:LeftHand"); -1: none.
func find(n: String) -> int:
	var seen: Dictionary = cache.get_or_add("find", {}); var had: Variant = seen.get(n)
	if had != null: return had
	var target := normal_name(n); var out := -1
	for i in _walk(): if normal_name(names[i]).ends_with(target): out = i; break
	seen[n] = out; return out

## The first bone hung on `i`, -1: none.
func child(i: int) -> int:
	for k in _walk(): if parent[k] == i: return k
	return -1

## A bone's place and turn in the world, from the pose as it is (or a list of local places and turns in its stead).
func at(i: int, p: Array[Vector3] = pos, q: Array[Quaternion] = quat) -> Vector3:
	var out := p[i]; var k := parent[i]
	while k >= 0: out = q[k] * out + p[k]; k = parent[k]
	return place * out
func rot(i: int) -> Quaternion:
	var out := quat[i]; var k := parent[i]
	while k >= 0: out = quat[k] * out; k = parent[k]
	return (turned() * out).normalized()
## The turn of what a bone hangs on.
func rot_over(i: int) -> Quaternion: return rot(parent[i]) if parent[i] >= 0 else turned()
func turned() -> Quaternion: return place.basis.get_rotation_quaternion()
func scale() -> float: return place.basis.get_scale().x
func turn(i: int, q: Quaternion) -> void: quat[i] = q.normalized()

## The same in 64 bits, for solvers that fold a limb flat on itself: [place, turn, the turn of what the bone hangs on], as numbers.
func fine(i: int) -> Array:
	var p := V.of(pos[i]); var q := V.quat(quat[i]); var over := [0.0, 0.0, 0.0, 1.0]; var k := parent[i]
	while k >= 0: var up := V.qnorm(V.quat(quat[k])); p = V.add(V.apply(V.mat(up), p), V.of(pos[k])); over = V.qmul(up, over); k = parent[k]
	over = V.qmul(V.qnorm(V.quat(turned())), over); var b := place.basis; return [[b.x.x * p[0] + b.y.x * p[1] + b.z.x * p[2] + place.origin.x, b.x.y * p[0] + b.y.y * p[1] + b.z.y * p[2] + place.origin.y, b.x.z * p[0] + b.y.z * p[1] + b.z.z * p[2] + place.origin.z], V.qmul(over, V.qnorm(q)), over]

## A bone's place in the world with the body in its bind pose, and in the pose a character stands in.
func bind_at(i: int) -> Vector3: return at(i, bind_pos, bind_quat)
func stand_at(i: int) -> Vector3: return at(i, bind_pos, stand())
func stand() -> Array[Quaternion]:
	if not cache.has("stand"):
		var out := bind_quat.duplicate()
		for n: String in STAND: var i := find(n); if i >= 0: out[i] = euler(STAND[n]) * bind_quat[i]
		cache.stand = out
	return cache.stand
## The turn of three angles, x first (three.js' "XYZ").
static func euler(v: Vector3) -> Quaternion: return Quaternion(Vector3.RIGHT, v.x) * Quaternion(Vector3.UP, v.y) * Quaternion(Vector3.BACK, v.z)

## The pose as it is, and back to it.
func hold() -> Array: return [pos.duplicate(), quat.duplicate()]
func restore(held: Array) -> void: pos.assign(held[0]); quat.assign(held[1])
func rest() -> void: pos.assign(bind_pos); quat.assign(bind_quat)

## Every bone's transform in the world, as the skin needs them.
func world() -> Array[Transform3D]:
	var out: Array[Transform3D] = []; out.resize(names.size())
	for i in _walk(): var here := Transform3D(Basis(quat[i]), pos[i]); out[i] = (place if parent[i] < 0 else out[parent[i]]) * here
	return out
## What takes a vertex from the bind to a bone's own space.
func unbind() -> Array[Transform3D]:
	if not cache.has("unbind"):
		var held := hold(); var stood := place; rest(); place = Transform3D(); var out := world(); place = stood; restore(held)
		for i in out.size(): out[i] = out[i].affine_inverse()
		cache.unbind = out
	return cache.unbind

static func of_skeleton(sk: Sk) -> RefCounted:
	var out := new()
	for i in sk.names.size() - sk.markers:
		var p := sk.parent[i]; var here := Transform3D(sk.rest_world_rot[i], sk.rest_world_pos[i]); var own := here if p < 0 else Transform3D(sk.rest_world_rot[p], sk.rest_world_pos[p]).affine_inverse() * here
		out.add(sk.names[i], p, own.origin, own.basis.get_rotation_quaternion())
	return out

## The rig of a name with the skin of a look; no node is made.
static func of_rig(model := "x-bot-tpose", look := "cube", size := 1.0) -> RefCounted:
	var sk := Rigs.skeleton_at(model, size)
	if sk == null: return null
	var out := of_skeleton(sk); var body := {"pos": PackedVector3Array(), "bones": PackedInt32Array(), "weights": PackedFloat32Array(), "per": 1}; var dark := body.duplicate(true)
	for p: Dictionary in RigModel.parts_on(sk, look, sk.rig_scale("hips")):
		if p.hand.size() and p.hand[1] == "fist": continue
		var to: Dictionary = body if p.tone == "body" else dark
		for i in p.geo.pos.size(): to.pos.append(p.geo.pos[i]); to.bones.append(p.bones[i / 3]); to.weights.append(1.0)
	out.skin = [body] + ([dark] if dark.pos.size() else []); return out

## A character node's skeleton and the skins it shows (rig_model.gd build, or an imported model). null without a skeleton.
static func of_figure(node: Node) -> RefCounted:
	var bones: Skeleton3D = node if node is Skeleton3D else null
	if bones == null: var all := node.find_children("*", "Skeleton3D", true, false); bones = all[0] if all.size() else null
	if bones == null: return null
	var out := new()
	for i in bones.get_bone_count(): var r := bones.get_bone_rest(i); out.add(bones.get_bone_name(i), bones.get_bone_parent(i), r.origin, r.basis.get_rotation_quaternion())
	var top: Node = bones; var t := Transform3D()
	while top is Node3D: t = (top as Node3D).transform * t; top = top.get_parent()
	out.place = t; var rests: Array[Transform3D] = []
	for i in bones.get_bone_count(): rests.append(bones.get_bone_global_rest(i))
	for m: MeshInstance3D in bones.find_children("*", "MeshInstance3D", true, false):
		if not m.visible or m.mesh == null or m.skin == null: continue
		var to := {"pos": PackedVector3Array(), "bones": PackedInt32Array(), "weights": PackedFloat32Array(), "per": 4}; var binds := []
		for k in m.skin.get_bind_count():
			var b := m.skin.get_bind_bone(k)
			if b < 0: b = bones.find_bone(m.skin.get_bind_name(k))
			binds.append([maxi(b, 0), rests[maxi(b, 0)] * m.skin.get_bind_pose(k)])
		for s in m.mesh.get_surface_count():
			if m.mesh is ArrayMesh and (m.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES: continue
			var a := m.mesh.surface_get_arrays(s)
			if a[Mesh.ARRAY_BONES] == null or a[Mesh.ARRAY_WEIGHTS] == null: continue
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ids: PackedInt32Array = PackedInt32Array(a[Mesh.ARRAY_BONES]); var w: PackedFloat32Array = PackedFloat32Array(a[Mesh.ARRAY_WEIGHTS]); var per := ids.size() / v.size(); to.per = per
			for i in v.size():
				var p := Vector3.ZERO; var sum := 0.0
				for k in per: var x := w[i * per + k]; if x > 0.0: p += (binds[ids[i * per + k]][1] as Transform3D) * v[i] * x; sum += x
				to.pos.append(p / sum if sum > 0.0 else v[i])
				for k in per: to.bones.append(binds[ids[i * per + k]][0]); to.weights.append(w[i * per + k])
		if to.pos.size(): out.skin.append(to)
	out.read(bones); return out

## Takes the pose a Skeleton3D is in, or gives it this one.
func read(bones: Skeleton3D) -> void:
	for i in names.size(): pos[i] = bones.get_bone_pose_position(i); quat[i] = bones.get_bone_pose_rotation(i).normalized()
func write(bones: Skeleton3D) -> void:
	for i in names.size(): bones.set_bone_pose_position(i, pos[i]); bones.set_bone_pose_rotation(i, quat[i])
