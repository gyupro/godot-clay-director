extends RefCounted
## A motion3 take on any character: its turns on the character's bones, its feet and hands where the take has them. License: AGPL-3.0-or-later (godot_clay).
##
##   var fit := Take.fit(c.armature, Humanoid.find(c.armature), sk); fit.notes                       # sk: the motion3 skeleton the take was compiled on
##   var walk := Take.animation(fit, motion.frames, 24.0)                                            # for an AnimationPlayer; or one frame:
##   var pose := Take.pose(fit, motion.frames[i].s)                                                  # c.armature.object places the character: it faces the way the take does
##
## The character may be of another size, stand in another rest pose (arms down, feet turned out) and face another way. Every bone turns in the world as
## motion3's does away from its T; first the character's limbs are laid along that T in thought. Lengths are its own: the take's places are taken by the
## share its legs are longer or shorter (`scale`), then ankles and wrists are brought there by two bones each; where a leg is too short for
## that the hips come down, where an arm is, it is stretched towards it.

const Frames := preload("res://addons/godot_clay/rig/frames.gd")
const Humanoid := preload("res://addons/godot_clay/rig/humanoid.gd")
const Nla := preload("res://addons/godot_clay/rig/nla.gd")
const Pose := preload("res://addons/godot_clay/rig/pose.gd")
const LIMBS := [["UpLeg", "Leg", "Foot"], ["Arm", "ForeArm", "Hand"]]
const ALONG := {"Arm": "ForeArm", "ForeArm": "Hand", "Hand": "HandMiddle1", "UpLeg": "Leg", "Leg": "Foot"}       # laid along the T by where the next one is

## What of a character does not change from frame to frame. o: {parts: its meshes as rig/import.gd gives them (then the floor is under its soles, else under its lowest bone), scale: metres of the character per metre of the take, usual its legs' share; hands, feet: false = turns alone}
static func fit(armature: RefCounted, who: Dictionary, sk: Object, o := {}) -> Dictionary:
	var b: Dictionary = who.bones; var out := {"armature": armature, "sk": sk, "pairs": [], "by": {}, "limbs": [], "notes": who.notes.duplicate(), "hands": o.get("hands", true), "feet": o.get("feet", true)}; var face := Basis(Vector3.UP, -deg_to_rad(who.facing)); var lay := {}
	if not b.has("Hips"): out.notes.append("no hips: nothing can be played on it"); return out
	var at := func(k: String) -> Vector3: return face * (armature.bone(b[k]).head as Vector3)
	var there := func(k: String) -> Vector3: return sk.rest_world_pos[sk.index[k]]
	for i: int in armature.order():
		var k: Variant = b.find_key(armature.bones[i].name)
		if k == null or not sk.index.has(k): continue
		var turn := _laid(armature, b, sk, k, at, there, lay); lay[k] = turn; out.by[i] = out.pairs.size(); out.pairs.append([i, sk.index[k], sk.rest_world_rot[sk.index[k]].transposed(), turn * face * armature.rest_at(i).basis])
	var long := [0.0, 0.0]; var low := INF
	for side: String in Humanoid.SIDES:
		if not (b.has(side + "UpLeg") and b.has(side + "Leg") and b.has(side + "Foot")): continue
		for pair: Array in [["UpLeg", "Leg"], ["Leg", "Foot"]]: long[0] += at.call(side + pair[0]).distance_to(at.call(side + pair[1])); long[1] += there.call(side + pair[0]).distance_to(there.call(side + pair[1]))
	for part: Dictionary in o.get("parts", []): for v: Vector3 in part.weights.mesh.verts: low = minf(low, v.y)
	if low == INF: for bone: Dictionary in armature.bones: low = minf(low, minf(bone.head.y, bone.tail.y))
	out.floor = o.get("floor", low); out.scale = o.get("scale", long[0] / long[1] if long[1] > 0.0 else 1.0); out.ankle = {}
	for side: String in Humanoid.SIDES:
		for limb: Array in LIMBS:
			var want := limb.map(func(n: String) -> String: return side + n)
			if not want.all(func(n: String) -> bool: return b.has(n)): continue
			var leg: bool = limb[0] == "UpLeg"; var lift: float = at.call(want[2]).y - out.floor - there.call(want[2]).y * out.scale if leg else 0.0       # the sole keeps its distance from the ankle
			out.limbs.append({"leg": leg, "bones": want.map(func(n: String) -> int: return armature.at(b[n])), "to": sk.index[want[2]], "lift": lift, "from": sk.index[want[0]]})
	var hips: Vector3 = at.call("Hips"); out.rise = hips.y - out.floor - there.call("Hips").y * out.scale; out.hips = armature.at(b.Hips); out.face = face
	armature.object = Transform3D(face, Vector3(0, -out.floor, 0) - Vector3(hips.x, 0, hips.z)); return out

## The turn that lays a bone at rest as motion3's T has it, on top of the one of the bone before it.
static func _laid(armature: RefCounted, b: Dictionary, sk: Object, k: String, at: Callable, there: Callable, lay: Dictionary) -> Basis:
	var side: String = "Left" if k.begins_with("Left") else "Right" if k.begins_with("Right") else ""; var part := k.trim_prefix(side)
	if side == "": return Basis()
	if part in ["Foot", "ToeBase"]:       # a foot stands flat in both: it is turned about the upright only
		if not b.has(side + "Foot") or not b.has(side + "ToeBase"): return Basis()
		var f: Vector3 = at.call(side + "ToeBase") - at.call(side + "Foot"); var g: Vector3 = there.call(side + "ToeBase") - there.call(side + "Foot"); return Basis(Vector3.UP, Vector2(f.z, f.x).angle_to(Vector2(g.z, g.x)))
	var up := Basis(); var up_ := armature.parent_of(armature.at(b[k])) as int
	while up_ >= 0:
		var q: Variant = b.find_key(armature.bones[up_].name)
		if q != null: up = lay.get(q, Basis()) if part != "Shoulder" else Basis(); break
		up_ = armature.parent_of(up_)
	var next: String = side + ALONG.get(part, "")
	if part.begins_with("Hand") and part != "Hand": next = side + part.left(-1) + str(part.right(1).to_int() + 1)
	if next == side or not b.has(next) or not sk.index.has(next): return up
	var way: Vector3 = (up * (at.call(next) - at.call(k))).normalized(); var goal: Vector3 = (there.call(next) - there.call(k)).normalized()
	return Basis(Frames.between(way, goal, Vector3.UP)) * up

## The pose of one frame. `state`: a compiled frame's joints (P, R), in the take's metres.
static func pose(f: Dictionary, state: Object) -> RefCounted:
	var a: RefCounted = f.armature; var p := Pose.new(a); var all: Array[Transform3D] = []; all.resize(p.rot.size()); var out: Transform3D = a.object
	for i in p.order: var q: int = f.by.get(i, -1); all[i] = _stood(f, state, p, all, i, q)
	var drop := 0.0
	for limb: Dictionary in f.limbs if f.feet else []:       # legs that are too short for a step: the body comes down
		if not limb.leg: continue
		var ids: Array = limb.bones; var top := all[ids[0]].origin; var way: Vector3 = state.P[limb.to] * f.scale + Vector3(0, limb.lift, 0) - top; var l := (top.distance_to(all[ids[1]].origin) + all[ids[1]].origin.distance_to(all[ids[2]].origin)) * 0.9999; var flat := way.x * way.x + way.z * way.z
		if flat < l * l: drop = maxf(drop, -way.y - sqrt(l * l - flat))
	if drop > 0.0: for i in all.size(): all[i].origin.y -= drop
	for limb: Dictionary in f.limbs:
		if not (f.feet if limb.leg else f.hands): continue
		var goal: Vector3 = state.P[limb.to] * f.scale + Vector3(0, limb.lift, 0); var ids: Array = limb.bones; var r := _bend(all[ids[0]].origin, all[ids[1]].origin, all[ids[2]].origin, goal, all[ids[0]].origin + state.R[limb.from] * f.sk.rest_world_rot[limb.from].transposed() * (Vector3.BACK if limb.leg else Vector3.FORWARD))
		var keep: Basis = all[ids[2]].basis; _turned(p, all, ids[0], Transform3D(r[0], all[ids[0]].origin - r[0] * all[ids[0]].origin)); _turned(p, all, ids[1], Transform3D(r[1], all[ids[1]].origin - r[1] * all[ids[1]].origin))
		var end := all[ids[2]]; var back := keep * end.basis.inverse(); _turned(p, all, ids[2], Transform3D(back, end.origin - back * end.origin))
	var home := out.affine_inverse()
	for i in all.size(): all[i] = home * all[i]
	return Pose.from_frames(a, all)

## All frames of a take as an Animation; `skeleton` is the path of the Skeleton3D from the player's root node.
static func animation(f: Dictionary, frames: Array, fps := 24.0, skeleton := "Skeleton3D") -> Animation:
	return Nla.animation_of(f.armature, func(k: float) -> RefCounted: return pose(f, frames[int(k)].s), 0, frames.size() - 1, fps, skeleton)

## A bone in the world: as motion3's stands there, or going along with the one before it.
static func _stood(f: Dictionary, state: Object, p: RefCounted, all: Array[Transform3D], i: int, q: int) -> Transform3D:
	var a: RefCounted = f.armature; var up: Transform3D = a.object if p.parent[i] < 0 else all[p.parent[i]]; var m: Transform3D = up * p.rest[i]
	if q < 0: return m
	var pair: Array = f.pairs[q]; m.basis = (state.R[pair[1]] * pair[2] * pair[3]).orthonormalized()
	if i == f.hips: m.origin = state.P[pair[1]] * f.scale + Vector3(0, f.rise, 0)
	return m

static func _turned(p: RefCounted, all: Array[Transform3D], i: int, by: Transform3D) -> void:
	all[i] = by * all[i]
	for k in all.size(): if p.parent[k] == i: _turned(p, all, k, by)

## The two turns that bring the end c of a, b, c to the goal: [of the first bone, of the second after it]. A straight limb bends towards `hint`: knees to the front, elbows to the back.
static func _bend(a: Vector3, b: Vector3, c: Vector3, goal: Vector3, hint: Vector3) -> Array:
	var u := b - a; var v := c - b; var la := u.length(); var lb := v.length(); var d := clampf(goal.distance_to(a), absf(la - lb) + 1e-6, la + lb - 1e-6); var n := u.cross(v)
	if n.length() < 1e-3 * la * lb: var side := hint - a - u * ((hint - a).dot(u) / (la * la)); if side.length() > 1e-5: n = side.cross(u)
	if n.length() < 1e-9: n = u.cross(Vector3.RIGHT if absf(u.x) < 0.8 * la else Vector3.UP)
	n = n.normalized(); var now := atan2(u.cross(v).dot(n), u.dot(v)); var bend := Basis(n, acos(clampf((d * d - la * la - lb * lb) / (2.0 * la * lb), -1.0, 1.0)) - now); var end := b + bend * v; var way := (goal - a).normalized(); var from := (end - a).normalized()
	var turn := Basis() if goal.distance_to(a) < 1e-9 else Basis(Frames.between(from, way, n)); return [turn, turn * bend * turn.transposed()]
