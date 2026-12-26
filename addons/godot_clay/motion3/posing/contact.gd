extends RefCounted
## How thick a body is at its joints and how far its skin hangs below them, measured once on the skin in the bind pose: what the floor, the collision
## capsules and the hips' lowest place go by. And the ground under a point: the highest top of a scene's boxes there, else the floor.
## Ported from CozyClay 3.3.10 src/motion/ik.js (measureContactRadii, measureContactHeights) and ground.js (AGPL-3.0-or-later).

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const JOINTS := ["LeftHand", "RightHand", "LeftFoot", "RightFoot", "LeftForeArm", "RightForeArm", "LeftLeg", "RightLeg", "Hips", "Head", "LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg", "Spine", "Neck"]
const LEAST := 0.01              # m: the smallest radius or height, and the one of a joint without skin
const MOST := 0.25
const SKIN := 0.4                # a vertex counts for the bone that carries more than this of it

## Which of the joints a bone's name stands for, "": none.
static func _joint(bone: String) -> String:
	var n := PoseRig.normal_name(bone)
	if n == "": return ""
	for j: String in JOINTS: if n.ends_with(PoseRig.normal_name(j)): return j
	return ""

## Per mesh: per vertex that one bone mostly carries, [joint, place in the bind].
static func _skin(rig: PoseRig) -> Array:
	var of := {}; var out := []
	for i in rig.names.size(): of[i] = _joint(rig.names[i])
	for m: Dictionary in rig.skin:
		var list := []; var per: int = m.per
		for v in m.pos.size():
			var bone := -1; var most := 0.0
			for k in per: if m.weights[v * per + k] > most: most = m.weights[v * per + k]; bone = m.bones[v * per + k]
			if most > SKIN and of[bone] != "": list.append([of[bone], rig.place * (m.pos[v] as Vector3)])
		out.append(list)
	return out

## Joint -> radius (m): nine tenths of the skin lie nearer to the bone's stretch; of several meshes the tightest, so that joint balls do not fatten it.
static func radii(rig: PoseRig) -> Dictionary:
	if rig.cache.has("radii"): return rig.cache.radii
	var ends := {}; var out := {}; var lists := []
	for j: String in JOINTS:
		var i := rig.find(j)
		if i < 0: continue
		var a := rig.bind_at(i); var c := -1 if j == "Hips" or j == "Head" else rig.child(i); ends[j] = [a, rig.bind_at(c) if c >= 0 else a]
	for mesh: Array in _skin(rig):
		var by := {}
		for v: Array in mesh:
			if ends.has(v[0]): by.get_or_add(v[0], []).append(_segment(v[1], ends[v[0]][0], ends[v[0]][1]))
		lists.append(by)
	for j: String in JOINTS:
		var r := LEAST
		for by: Dictionary in lists:
			if not by.has(j): continue
			var d: Array = by[j]; d.sort(); var most: float = d[mini(d.size() - 1, floori(d.size() * 0.9))]; r = most if r == LEAST else minf(r, most)
		out[j] = clampf(r, LEAST, MOST)
	rig.cache.radii = out; return out

static func _segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var d := b - a; var l := d.length_squared()
	return p.distance_to(a) if l < 1e-12 else p.distance_to(a + d * clampf((p - a).dot(d) / l, 0.0, 1.0))

## Joint -> how far its skin reaches below it (m): with the bone this far over the floor, the skin rests on it.
static func heights(rig: PoseRig) -> Dictionary:
	if rig.cache.has("heights"): return rig.cache.heights
	var low := {}; var out := {}; var from := {}
	for j: String in JOINTS: var i := rig.find(j); if i >= 0: from[j] = rig.bind_at(i).y
	for mesh: Array in _skin(rig): for v: Array in mesh: if from.has(v[0]): low[v[0]] = maxf(low.get(v[0], 0.0), from[v[0]] - v[1].y)
	for j: String in JOINTS: var h: float = low.get(j, 0.0); out[j] = clampf(h if h != 0.0 else LEAST, LEAST, MOST)
	rig.cache.heights = out; return out

## The ground of a scene (scene.gd records: {pos, size, rot, ...}): ground.call(x, z, highest) -> y. What is hidden, held or hung on something, a card, or
## without a size is no ground; a top higher than `highest` is not under the foot.
static func ground(records: Array, floor_y := 0.0) -> Callable:
	var tops := []
	for o: Dictionary in records:
		if o.get("hidden") == true or o.get("kind") == "cutout" or o.get("collide") == false or o.get("parent", o.get("parentId")) != null or o.get("attach") != null: continue
		var size: Variant = o.get("size")
		if not size is Array or size.size() != 3 or size[0] <= 1e-6 or size[1] <= 1e-6 or size[2] <= 1e-6: continue
		var at: Array = o.get("pos", [o.get("x", 0.0), o.get("y", 0.0), o.get("z", 0.0)]); var a := deg_to_rad(float(o.get("rot", 0.0))); var w: float = (absf(cos(a)) * size[0] + absf(sin(a)) * size[2]) / 2.0; var d: float = (absf(sin(a)) * size[0] + absf(cos(a)) * size[2]) / 2.0
		tops.append([at[0] - w, at[0] + w, at[2] - d, at[2] + d, at[1] + size[1]])
	return func(x: float, z: float, highest := INF) -> float:
		var best := floor_y
		for b: Array in tops: if x >= b[0] and x <= b[1] and z >= b[2] and z <= b[3] and b[4] <= highest and b[4] > best: best = b[4]
		return best
