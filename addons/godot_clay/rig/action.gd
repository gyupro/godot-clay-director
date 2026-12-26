extends RefCounted
## Movement as curves on the channels of bones, as Blender's actions. License: AGPL-3.0-or-later (godot_clay).
##
##   var a := {"bones": {"arm.L": {"quat": [w, x, y, z], "loc": [x, y, z], "size": [x, y, z]}}}; Action.pose_at(armature, a, 12).show(skeleton)
##
## Each entry is an FCurve or null (then the channel stays at rest). Turns may be "quat" (w, x, y, z) or "euler" (degrees, with "order").

const Euler := preload("res://addons/godot_clay/rig/euler.gd")
const FCurve := preload("res://addons/godot_clay/rig/fcurve.gd")
const Posed := preload("res://addons/godot_clay/rig/pose.gd")
const REST := {"loc": [0.0, 0.0, 0.0], "quat": [1.0, 0.0, 0.0, 0.0], "euler": [0.0, 0.0, 0.0], "size": [1.0, 1.0, 1.0]}

static func values(c: Dictionary, channel: String, frame: float) -> Array:
	var out := []; var list: Array = c.get(channel, []); var rest: Array = REST[channel]
	for k in rest.size(): out.append(list[k].value(frame) if k < list.size() and list[k] != null else rest[k])
	return out

static func turn(c: Dictionary, frame: float) -> Quaternion:
	if c.has("euler"): var e := values(c, "euler", frame); return Euler.to(Vector3(e[0], e[1], e[2]), c.get("order", "xyz"))
	var q := values(c, "quat", frame); var r := Quaternion(q[1], q[2], q[3], q[0]); return r.normalized() if r.length_squared() > 1e-12 else Quaternion.IDENTITY

## A bone's own change at a frame.
static func own(action: Dictionary, bone: String, frame: float) -> Transform3D:
	var c: Dictionary = action.get("bones", {}).get(bone, {})
	if c.is_empty(): return Transform3D()
	var l := values(c, "loc", frame); var s := values(c, "size", frame); return Transform3D(Basis(turn(c, frame)) * Basis.from_scale(Vector3(s[0], s[1], s[2])), Vector3(l[0], l[1], l[2]))

## The pose at a frame; bones without curves stay as `base` has them, or at rest.
static func pose_at(armature: RefCounted, action: Dictionary, frame: float, base: RefCounted = null) -> RefCounted:
	var p: RefCounted = base.copy() if base else Posed.new(armature)
	for bone: String in action.get("bones", {}):
		var i: int = armature.at(bone); var c: Dictionary = action.bones[bone]
		if i < 0: continue
		if c.has("loc"): var l := values(c, "loc", frame); p.loc[i] = Vector3(l[0], l[1], l[2])
		if c.has("size"): var s := values(c, "size", frame); p.size[i] = Vector3(s[0], s[1], s[2])
		if c.has("quat") or c.has("euler"): p.rot[i] = turn(c, frame)
	return p

## The first and the last keyed frame.
static func reach(action: Dictionary) -> Vector2:
	var out := Vector2(INF, -INF)
	for bone: String in action.get("bones", {}):
		for ch: String in REST:
			for c: RefCounted in action.bones[bone].get(ch, []): if c and c.keys: out = Vector2(minf(out.x, c.first()), maxf(out.y, c.last()))
	return out if out.x <= out.y else Vector2.ZERO

## Keys the pose at a frame, all channels of the given bones (all when none are named). A turn is keyed on the side of the sphere the last key is on.
static func key(action: Dictionary, pose: RefCounted, frame: float, bones := PackedStringArray(), o := {}) -> void:
	var all: Dictionary = action.get_or_add("bones", {})
	for bone: String in (bones if bones.size() else pose.armature.names()):
		var i: int = pose.armature.at(bone); var c: Dictionary = all.get_or_add(bone, {})
		var q: Quaternion = pose.rot[i]; var put := {"loc": [pose.loc[i].x, pose.loc[i].y, pose.loc[i].z], "size": [pose.size[i].x, pose.size[i].y, pose.size[i].z]}
		if c.has("euler"): var was := values(c, "euler", frame - 0.5); var e := Euler.of(q, c.get("order", "xyz"), Vector3(was[0], was[1], was[2])); put.euler = [e.x, e.y, e.z]
		else:
			if c.has("quat"): var was := values(c, "quat", frame - 0.5); if was[1] * q.x + was[2] * q.y + was[3] * q.z + was[0] * q.w < 0.0: q = -q
			put.quat = [q.w, q.x, q.y, q.z]
		for ch: String in put:
			var list: Array = c.get_or_add(ch, [])
			for k: int in put[ch].size():
				if k >= list.size(): list.append(null)
				if list[k] == null: list[k] = FCurve.new()
				list[k].insert(frame, put[ch][k], o)
