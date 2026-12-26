extends RefCounted
## A pose: what each bone does away from its rest, as Blender's channels: a place, a turn and a size in the bone's own axes. License: AGPL-3.0-or-later.
##
##   var p := Pose.new(armature); p.rot[armature.at("arm.L")] = Quaternion(Vector3.RIGHT, 0.5); var frames := p.frames(); p.show(skeleton)

var armature: RefCounted
var loc := PackedVector3Array()
var rot: Array[Quaternion] = []
var size := PackedVector3Array()
var rest: Array[Transform3D] = []       # of the armature, as it was when the pose was made: each bone in its parent
var parent := PackedInt32Array()
var order: PackedInt32Array
var slanted := {}                       # bone index -> its own change where place, turn and size cannot say it (constraints under uneven sizes); its channels are then only near

func _init(p_armature: RefCounted) -> void:
	armature = p_armature; order = armature.order()
	for i: int in armature.size(): rest.append(armature.rest_local(i)); parent.append(armature.parent_of(i))
	for i: int in armature.size(): loc.append(Vector3.ZERO); rot.append(Quaternion.IDENTITY); size.append(Vector3.ONE)

func copy() -> RefCounted:
	var p: RefCounted = get_script().new(armature); p.loc = loc.duplicate(); p.rot = rot.duplicate(); p.size = size.duplicate(); p.slanted = slanted.duplicate(); return p

## The bone's own change, before its rest and its parent.
func own(i: int) -> Transform3D: return slanted[i] if slanted.has(i) else Transform3D(Basis(rot[i]) * Basis.from_scale(size[i]), loc[i])

## Every bone's frame in the armature's space.
func frames() -> Array[Transform3D]:
	var out: Array[Transform3D] = []; out.resize(rot.size())
	for i in order: out[i] = (rest[i] if parent[i] < 0 else out[parent[i]] * rest[i]) * own(i)
	return out

## The pose that gives these frames.
static func from_frames(p_armature: RefCounted, all: Array[Transform3D]) -> RefCounted:
	var o: RefCounted = load("res://addons/godot_clay/rig/pose.gd").new(p_armature)
	for i in all.size(): o.take(i, all[i], all)
	return o

## Bone i's channels so that it stands at `frame` while its parent stands where `all` has it.
func take(i: int, frame: Transform3D, all: Array[Transform3D]) -> void:
	var m := (rest[i] if parent[i] < 0 else all[parent[i]] * rest[i]).affine_inverse() * frame
	loc[i] = m.origin; rot[i] = turn_of(m.basis); size[i] = size_of(m.basis); slanted.erase(i); var b := Basis(rot[i]) * Basis.from_scale(size[i])
	if maxf((b.x - m.basis.x).length(), maxf((b.y - m.basis.y).length(), (b.z - m.basis.z).length())) > 2e-6 * maxf(1.0, size[i].length()): slanted[i] = m

static func size_of(b: Basis) -> Vector3:
	var s := Vector3(b.x.length(), b.y.length(), b.z.length()); return -s if b.determinant() < 0.0 else s

static func turn_of(b: Basis) -> Quaternion:
	var s := size_of(b); return Basis(b.x / s.x, b.y / s.y, b.z / s.z).orthonormalized().get_rotation_quaternion() if absf(s.x * s.y * s.z) > 1e-20 else Quaternion.IDENTITY

## A bone's turn as Godot keeps it, its rest with it; its size is `size[i]`, also a mirrored one (less than 0).
func turn(i: int) -> Quaternion: return (Quaternion(rest[i].basis.orthonormalized()) * rot[i]).normalized()

func show(skeleton: Skeleton3D) -> void:
	for i in rot.size(): skeleton.set_bone_pose_position(i, (rest[i] * own(i)).origin); skeleton.set_bone_pose_rotation(i, turn(i)); skeleton.set_bone_pose_scale(i, size[i])
