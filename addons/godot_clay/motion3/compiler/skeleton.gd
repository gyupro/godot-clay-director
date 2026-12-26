extends RefCounted
## Rig skeleton of the motion3 compiler: bind data from motion3/rigs/<model>.json in METRES, rig root at the origin facing +Z,
## +X on the character's left. Ported from CozyClay 3.3.10 src/motion3/compiler/skeleton.js (AGPL-3.0-or-later).
## A joint a rig does not have is index -1 (the original: undefined). `cache` holds what the original keeps in WeakMaps.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const CM := 0.01

## World-space pose: position and rotation per joint (markers included).
class State extends RefCounted:
	var P: PackedVector3Array
	var R: Array[Basis]
	var centres := PackedVector3Array()   # body.gd's grid centres for this pose, empty until read
	func copy() -> State:
		var o := State.new(); o.P = P.duplicate(); o.R = R.duplicate(); return o

var model: String
var names: Array[String] = []
var index: Dictionary = {}
var parent := PackedInt32Array()
var children: Array[PackedInt32Array] = []
var subtree: Array[PackedInt32Array] = []       # itself and every descendant, parents first
var rest_local_pos := PackedVector3Array()
var rest_local_rot: Array[Basis] = []
var rest_world_pos := PackedVector3Array()
var rest_world_rot: Array[Basis] = []
var rest64: Array = []                          # rest_world_pos in 64 bits ([x, y, z]), for the generators' own arithmetic
var landmarks: Dictionary = {}
var markers := 0
var cache: Dictionary = {}

func _init(rig: Dictionary) -> void:
	model = rig.model
	var kids := []; var subs := []
	for b: Dictionary in rig.bones:
		index[b.name] = names.size(); names.append(b.name); parent.append(int(b.parent)); kids.append([])
		rest_local_pos.append(M.v3(b.localPos) * CM); rest_world_pos.append(M.v3(b.worldPos) * CM)
		rest64.append((b.worldPos as Array).map(func(v: float) -> float: return v * CM))
		rest_local_rot.append(M.mat_from_quat(_q(b.localQuat))); rest_world_rot.append(M.mat_from_quat(_q(b.worldQuat)))
	for i in names.size():
		if parent[i] >= 0: kids[parent[i]].append(i)
	for i in names.size(): subs.append(_walk(kids, i))
	if rig.get("tips"): _add_markers(rig.tips, kids, subs)
	for i in subs.size(): children.append(PackedInt32Array(kids[i])); subtree.append(PackedInt32Array(subs[i]))
	var l: Dictionary = rig.landmarks; var sole: Dictionary = l.get("sole", {})
	landmarks = {"mouth": _to_head(l.mouth), "head_centre": _to_head(l.headEllipsoid.centre), "head_radii": M.v3(l.headEllipsoid.radii) * CM,
		"sole": {"ball": float(sole.get("ball", 0)) * CM, "tip": float(sole.get("tip", 0)) * CM}}
	if sole.get("heel"): landmarks.sole.heel = [float(sole.heel[0]) * CM, float(sole.heel[1]) * CM]
	if l.get("scale"): landmarks.scale = (l.scale as Dictionary).duplicate()

static func _q(a: Array) -> Quaternion: return Quaternion(a[0], a[1], a[2], a[3])

static func _walk(kids: Array, i: int) -> Array:
	var out := [i]
	for k: int in kids[i]: out.append_array(_walk(kids, k))
	return out

## A landmark in the Head bone's rest frame, so it rides the head.
func _to_head(p: Array) -> Vector3:
	var h: int = index.Head
	return rest_world_rot[h].transposed() * (M.v3(p) * CM - rest_world_pos[h])

## A rig without toe, finger, head-top or Spine1 joints still has those places: each becomes a MARKER, a point fixed to the
## joint that carries it, with an index after the joints and an empty subtree, so nothing turns it.
func _add_markers(tips: Dictionary, kids: Array, subs: Array) -> void:
	var n0 := rest_world_pos.size()
	var put := func(joint: String, bone: String, world: Variant) -> void:
		if index.has(joint) or not index.has(bone) or world == null: return
		var j := rest_world_pos.size(); var b: int = index[bone]; var w: Vector3 = world
		index[joint] = j; parent.append(b); kids.append([]); subs.append([])
		rest_world_pos.append(w); rest64.append([float(w.x), float(w.y), float(w.z)]); rest_world_rot.append(rest_world_rot[b])
		rest_local_pos.append(rest_world_rot[b].transposed() * (w - rest_world_pos[b])); rest_local_rot.append(Basis())
		var a := b
		while a >= 0: subs[a].append(j); a = parent[a]
	var at := func(joint: String) -> Variant: return rest_world_pos[index[joint]] if index.has(joint) else null
	var tip_of := func(k: String) -> Variant: return M.v3(tips[k]) * CM if tips.get(k) else null
	put.call("HeadTop_End", "Head", tip_of.call("Head"))
	if index.has("Spine") and index.has("Spine2"): put.call("Spine1", "Spine", (at.call("Spine") + at.call("Spine2")) * 0.5)
	for side: String in ["Left", "Right"]:
		var foot: Variant = at.call(side + "Foot"); var hand: Variant = at.call(side + "Hand")
		var toe: Variant = tip_of.call(side + "Foot"); var tip: Variant = tip_of.call(side + "Hand")
		if foot != null and toe != null:
			put.call(side + "ToeBase", side + "Foot", Vector3(foot.x + 0.54 * (toe.x - foot.x), toe.y, foot.z + 0.54 * (toe.z - foot.z)))
			put.call(side + "Toe_End", side + "Foot", toe)
		if hand != null and tip != null:
			var h: Vector3 = hand; var along: Vector3 = tip - h; var w := along.length()
			var shares := [0.5, 0.69, 0.85, 1.0]
			for i in 4: put.call("%sHandMiddle%d" % [side, i + 1], side + "Hand", h + along * shares[i])
			put.call(side + "HandIndex1", side + "Hand", h + along * 0.47 + Vector3(0, 0, 0.12 * w))
			put.call(side + "HandIndex2", side + "Hand", h + along * 0.67 + Vector3(0, 0, 0.12 * w))
			put.call(side + "HandPinky1", side + "Hand", h + along * 0.42 + Vector3(0, 0, -0.2 * w))
	markers = rest_world_pos.size() - n0

## The joint's index, -1 when the rig has none of that name.
func at(joint: String) -> int: return index.get(joint, -1)

## This rig's size over the X Bot's for a body part (foot, hand, arm, hips, girth).
func rig_scale(part: String) -> float: return landmarks.get("scale", {}).get(part, 1.0)

## [back, up] of the heel point from the ankle at bind (m).
func sole_heel() -> Array: return landmarks.sole.get("heel", [0.045, 0.005])

func rest_state() -> State:
	var s := State.new(); s.P = rest_world_pos.duplicate(); s.R = rest_world_rot.duplicate(); return s

## Rigidly rotate joint b's subtree by world rotation r about world point pivot.
func rotate_subtree(s: State, b: int, pivot: Vector3, r: Basis) -> void:
	var p := s.P; var rot := s.R
	for j in subtree[b]:
		p[j] = pivot + r * (p[j] - pivot); rot[j] = r * rot[j]
	s.P = p

## World state -> per-joint LOCAL quaternions and the hips position (m).
func to_local(s: State) -> Dictionary:
	var quats: Array[Quaternion] = []
	for j in names.size():
		var p := parent[j]
		quats.append(M.quat_from_mat(s.R[j] if p < 0 else s.R[p].transposed() * s.R[j]))
	return {"quats": quats, "hips": s.P[index.Hips]}

## Forward kinematics from local quaternions and the hips position back to a world state.
func fk(quats: Array[Quaternion], hips: Vector3) -> State:
	var s := rest_state()
	for j in subtree[index.Hips]:
		var p := parent[j]; var lr := M.mat_from_quat(quats[j]) if j < quats.size() else Basis()
		if p < 0: s.R[j] = lr; s.P[j] = hips
		else: s.R[j] = s.R[p] * lr; s.P[j] = s.P[p] + s.R[p] * rest_local_pos[j]
	return s

static func bone_point(s: State, b: int, local: Vector3) -> Vector3: return s.P[b] + s.R[b] * local
