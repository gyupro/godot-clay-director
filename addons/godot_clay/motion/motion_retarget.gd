extends RefCounted
## addons/godot_clay/motion/motion_retarget.gd — clips of one humanoid rig onto another.
## License: AGPL-3.0-or-later (godot_clay).
##
## The mapping is Godot's own: a BoneMap whose profile is SkeletonProfileHumanoid says which bone of a skeleton is
## "LeftUpperArm", "Hips", ... (bone_map() fills one in from the bone names: Mixamo, Rigify DEF-* = Quaternius UAL1,
## Unreal names = Quaternius UAL2). bake() then writes an ordinary Animation whose tracks drive the target skeleton,
## so AnimationPlayer / AnimationTree play it like any other clip.
##
## Why bake instead of Godot's two retarget paths: the import-time one (BoneMap + rest fixer) lives in the editor and
## only works on files inside res://, and it rewrites the target's rest pose, which the look's FK poses (clay_figure.gd,
## Euler triples on Mixamo's own rest) depend on. RetargetModifier3D needs both skeletons renamed to the profile.
## The rule itself is the same global one: both rigs rest in a T pose, so for a mapped bone
##     target global rotation(t) = source global rotation(t) * inverse(source global rest) * target global rest
## (all in model space, the source taken relative to its root bone). The hips also take the source's hip travel,
## scaled by leg length. The root bone's own travel (root-motion clips) is returned as a separate little Animation.

const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]

## profile bone -> the names it goes by (normalized: lower case, letters and digits only, rig prefixes dropped)
static func _aliases() -> Dictionary:
	var a := {
		"Root": ["root"],
		"Hips": ["hips", "pelvis"],
		"Spine": ["spine", "spine001", "spine01"],
		"Chest": ["spine1", "spine002", "spine02", "chest"],
		"UpperChest": ["spine2", "spine003", "spine03", "upperchest"],
		"Neck": ["neck", "neck01"],
		"Head": ["head"],
	}
	for side: String in ["Left", "Right"]:
		var m := side.to_lower()                 # mixamo: leftarm
		var s := "l" if side == "Left" else "r"   # rigify / unreal: upperarml
		a[side + "Shoulder"] = [m + "shoulder", "shoulder" + s, "clavicle" + s]
		a[side + "UpperArm"] = [m + "arm", "upperarm" + s]
		a[side + "LowerArm"] = [m + "forearm", "forearm" + s, "lowerarm" + s]
		a[side + "Hand"] = [m + "hand", "hand" + s]
		a[side + "UpperLeg"] = [m + "upleg", "thigh" + s]
		a[side + "LowerLeg"] = [m + "leg", "shin" + s, "calf" + s]
		a[side + "Foot"] = [m + "foot", "foot" + s]
		a[side + "Toes"] = [m + "toebase", "toe" + s, "ball" + s]
		for finger: String in FINGERS:
			var mf: String = "pinky" if finger == "Little" else finger.to_lower()
			var parts: Array = ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" else ["Proximal", "Intermediate", "Distal"]
			for i in 3:
				a[side + finger + parts[i]] = [m + "hand" + mf + str(i + 1), "f" + mf + "0" + str(i + 1) + s, mf + "0" + str(i + 1) + s]
	return a


static func normalize(bone: String) -> String:
	var out := ""
	for ch in bone.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	for prefix: String in ["mixamorig", "def"]:
		if out.begins_with(prefix):
			out = out.substr(prefix.length())
	return out


## A BoneMap (profile: SkeletonProfileHumanoid) for a skeleton, filled in from its bone names.
static func bone_map(sk: Skeleton3D) -> BoneMap:
	var map := BoneMap.new()
	map.profile = SkeletonProfileHumanoid.new()
	var by_name := {}
	for b in sk.get_bone_count():
		var n := normalize(sk.get_bone_name(b))
		if not by_name.has(n):
			by_name[n] = sk.get_bone_name(b)
	var aliases := _aliases()
	for pb: String in aliases:
		for cand: String in aliases[pb]:
			if by_name.has(cand):
				map.set_skeleton_bone_name(pb, by_name[cand])
				break
	return map


## profile bone name -> bone index of sk (only the bones the map names)
static func indices(sk: Skeleton3D, map: BoneMap) -> Dictionary:
	var out := {}
	var prof := map.profile
	for i in prof.bone_size:
		var pb := prof.get_bone_name(i)
		var bn := map.get_skeleton_bone_name(pb)
		if bn != &"":
			var b := sk.find_bone(bn)
			if b >= 0:
				out[String(pb)] = b
	return out


static func _leg_length(sk: Skeleton3D, idx: Dictionary) -> float:
	if not (idx.has("LeftUpperLeg") and idx.has("LeftLowerLeg") and idx.has("LeftFoot")):
		return 1.0
	var a := sk.get_bone_global_rest(idx["LeftUpperLeg"]).origin
	var b := sk.get_bone_global_rest(idx["LeftLowerLeg"]).origin
	var c := sk.get_bone_global_rest(idx["LeftFoot"]).origin
	return a.distance_to(b) + b.distance_to(c)


## The clip's own skeleton at time t of `anim`, in model space: one Transform3D per bone. Worked out here from the
## tracks and the rests (a Skeleton3D only updates its global poses inside the scene tree; the source never enters it).
static func pose_source(sk: Skeleton3D, anim: Animation, t: float, track_bone: PackedInt32Array, out: Array[Transform3D]) -> void:
	var n := sk.get_bone_count()
	var rot: Array[Quaternion] = []
	var pos := PackedVector3Array()
	rot.resize(n)
	pos.resize(n)
	for b in n:
		var r := sk.get_bone_rest(b)
		rot[b] = r.basis.get_rotation_quaternion()
		pos[b] = r.origin
	for ti in anim.get_track_count():
		var b := track_bone[ti]
		if b < 0:
			continue
		match anim.track_get_type(ti):
			Animation.TYPE_ROTATION_3D:
				rot[b] = anim.rotation_track_interpolate(ti, t)
			Animation.TYPE_POSITION_3D:
				pos[b] = anim.position_track_interpolate(ti, t)
	out.resize(n)
	for b in n:                                   # parents come before their children in an imported skeleton
		var local := Transform3D(Basis(rot[b]), pos[b])
		var parent := sk.get_bone_parent(b)
		out[b] = out[parent] * local if parent >= 0 and parent < b else local


## Writes `anim` (tracks on src) as an Animation for tgt. tgt_path: the track prefix ("Skeleton3D" -> "Skeleton3D:<bone>").
## Returns { anim, root (Animation with one position + one rotation track at path "root", or null when the root bone
## does not travel), feet: { L, R: PackedVector3Array per key, model space }, step, keys, length, loop, travel }.
static func bake(src: Skeleton3D, src_map: BoneMap, anim: Animation, tgt: Skeleton3D, tgt_map: BoneMap, tgt_path: String, fps: float = 30.0) -> Dictionary:
	var si := indices(src, src_map)
	var ti := indices(tgt, tgt_map)
	# tracks of the clip -> bones of its skeleton
	var track_bone := PackedInt32Array()
	track_bone.resize(anim.get_track_count())
	for k in anim.get_track_count():
		var p := anim.track_get_path(k)
		track_bone[k] = src.find_bone(p.get_concatenated_subnames()) if p.get_subname_count() > 0 else -1
	# per target bone: the source bone that drives it and the constant between the two rests
	var nb := tgt.get_bone_count()
	var drive := PackedInt32Array()
	drive.resize(nb)
	drive.fill(-1)
	var fix: Array[Quaternion] = []
	fix.resize(nb)
	var rest_rot: Array[Quaternion] = []
	rest_rot.resize(nb)
	for b in nb:
		rest_rot[b] = tgt.get_bone_rest(b).basis.get_rotation_quaternion()
	for pb: String in ti:
		if pb == "Root" or not si.has(pb):
			continue
		var b: int = ti[pb]
		drive[b] = si[pb]
		fix[b] = src.get_bone_global_rest(si[pb]).basis.get_rotation_quaternion().inverse() * tgt.get_bone_global_rest(b).basis.get_rotation_quaternion()
	var s_root: int = si.get("Root", -1)
	var s_root_rest_inv := src.get_bone_global_rest(s_root).affine_inverse() if s_root >= 0 else Transform3D.IDENTITY
	var s_hips: int = si.get("Hips", -1)
	var t_hips: int = ti.get("Hips", -1)
	var k_len := _leg_length(tgt, ti) / maxf(_leg_length(src, si), 1e-6)
	var s_hips_rest := src.get_bone_global_rest(s_hips).origin if s_hips >= 0 else Vector3.ZERO
	var t_hips_rest := tgt.get_bone_global_rest(t_hips).origin if t_hips >= 0 else Vector3.ZERO
	var feet_b := [ti.get("LeftFoot", -1), ti.get("RightFoot", -1)]

	var out := Animation.new()
	out.length = anim.length
	out.loop_mode = anim.loop_mode
	var n := maxi(1, int(round(anim.length * fps)))
	out.step = anim.length / n
	var rot_track := PackedInt32Array()
	rot_track.resize(nb)
	rot_track.fill(-1)
	for b in nb:
		if drive[b] >= 0:
			var tr := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(tr, NodePath(tgt_path + ":" + tgt.get_bone_name(b)))
			out.track_set_interpolation_type(tr, Animation.INTERPOLATION_LINEAR)
			rot_track[b] = tr
	var pos_track := -1
	if t_hips >= 0 and s_hips >= 0:
		pos_track = out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(pos_track, NodePath(tgt_path + ":" + tgt.get_bone_name(t_hips)))
		out.track_set_interpolation_type(pos_track, Animation.INTERPOLATION_LINEAR)
	var root := Animation.new()
	root.length = anim.length
	root.loop_mode = anim.loop_mode
	root.step = out.step
	var rp := root.add_track(Animation.TYPE_POSITION_3D)
	var rr := root.add_track(Animation.TYPE_ROTATION_3D)
	root.track_set_path(rp, NodePath("root"))
	root.track_set_path(rr, NodePath("root"))
	var travel := 0.0
	var feet := {"L": PackedVector3Array(), "R": PackedVector3Array()}
	var g_rot: Array[Quaternion] = []
	g_rot.resize(nb)
	var g_pos := PackedVector3Array()
	g_pos.resize(nb)
	var prev: Array[Quaternion] = []
	prev.resize(nb)
	var sg_all: Array[Transform3D] = []
	for k in n + 1:
		var t := minf(out.step * k, anim.length)
		pose_source(src, anim, t, track_bone, sg_all)
		var traj := sg_all[s_root] * s_root_rest_inv if s_root >= 0 else Transform3D.IDENTITY
		var traj_inv := traj.affine_inverse()
		var traj_rot_inv := traj_inv.basis.get_rotation_quaternion()
		root.position_track_insert_key(rp, t, traj.origin * k_len)
		root.rotation_track_insert_key(rr, t, traj.basis.get_rotation_quaternion())
		travel = maxf(travel, Vector2(traj.origin.x, traj.origin.z).length() * k_len)
		for b in nb:
			var parent := tgt.get_bone_parent(b)
			var pq := g_rot[parent] if parent >= 0 else Quaternion.IDENTITY
			var pp := g_pos[parent] if parent >= 0 else Vector3.ZERO
			var local := tgt.get_bone_rest(b).origin
			if drive[b] >= 0:
				var sg := sg_all[drive[b]]
				var q := (traj_rot_inv * sg.basis.get_rotation_quaternion() * fix[b]).normalized()
				var lq := (pq.inverse() * q).normalized()
				if k > 0 and lq.dot(prev[b]) < 0.0:          # keep neighbouring keys on the same side: no long way round
					lq = -lq
				prev[b] = lq
				out.rotation_track_insert_key(rot_track[b], t, lq)
				g_rot[b] = pq * lq
				if b == t_hips:
					var gp: Vector3 = t_hips_rest + (traj_inv * sg.origin - s_hips_rest) * k_len
					local = pq.inverse() * (gp - pp)
					out.position_track_insert_key(pos_track, t, local)
			else:
				g_rot[b] = pq * rest_rot[b]
			g_pos[b] = pp + pq * local
		for i in 2:
			feet["L" if i == 0 else "R"].append(g_pos[feet_b[i]] if feet_b[i] >= 0 else Vector3.ZERO)
	return {"anim": out, "root": root if travel > 0.02 else null, "feet": feet, "step": out.step, "keys": n + 1,
		"length": anim.length, "loop": anim.loop_mode != Animation.LOOP_NONE, "travel": travel}
