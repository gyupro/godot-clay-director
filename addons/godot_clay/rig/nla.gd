extends RefCounted
## Layers of movement, as Blender's NLA: tracks from the bottom up, on each of them strips that play an action. License: AGPL-3.0-or-later (godot_clay).
##
##   var tracks := [{"strips": [{"action": walk, "start": 1, "repeat": 4}]}, {"strips": [{"action": wave, "start": 20, "blend": "combine", "blend_in": 6, "blend_out": 6}]}]
##   Nla.pose_at(armature, tracks, 24.5).show(skeleton); player.get_animation_library("").add_animation("all", Nla.to_animation(armature, tracks, 1, 120, 24, "Skeleton3D"))
##
## A strip: action (rig/action.gd), start; from, to = the frames of the action it plays (all its keys); scale 2 = half as fast; repeat; reverse;
## blend: "replace", "combine" (on top of what is below, in the bone's own axes), "add", "subtract", "multiply" (channel by channel);
## blend_in, blend_out = frames over which it comes and goes; influence = a number or an FCurve over the frames of the scene (outside the strip as at its ends), which takes the place of blend_in and blend_out;
## extrapolation: "hold" = its first pose before it and its last one after it, "hold_forward" = only after it, "nothing"; mute, also on a track; solo on a track.
## Only the channels an action has curves for are touched.

const Action := preload("res://addons/godot_clay/rig/action.gd")
const Bind := preload("res://addons/godot_clay/rig/bind.gd")
const Euler := preload("res://addons/godot_clay/rig/euler.gd")
const Pose := preload("res://addons/godot_clay/rig/pose.gd")
const USUAL := {"start": 1.0, "from": null, "to": null, "scale": 1.0, "repeat": 1.0, "reverse": false, "blend": "replace", "blend_in": 0.0, "blend_out": 0.0, "influence": 1.0, "extrapolation": "hold", "mute": false}

const HAIR := 1e-4      # frames: so near past its end (rounding) a strip still plays

static func full(strip: Dictionary) -> Dictionary:
	var s := USUAL.duplicate(); s.merge(strip, true); var keyed := Action.reach(s.action)
	if s.from == null: s.from = keyed.x
	if s.to == null: s.to = keyed.y
	s.end = s.start + maxf(1e-6, s.to - s.from) * s.scale * s.repeat; return s

## [the frame of the action, the strip's share] of a full strip at a frame of the scene that lies within it (or at its ends).
static func inside(s: Dictionary, frame: float) -> Array:
	var f := clampf(frame, s.start, s.end); var l: float = maxf(1e-6, s.to - s.from) * s.scale; var d: float = f - s.start; var turn := fposmod(d, l)
	if turn < 1e-6 * l and d > 0.5 * l and f >= s.end - 1e-9: turn = l       # the last pass ends on its last frame, not on the first one again
	var at: float = s.to - turn / s.scale if s.reverse else s.from + turn / s.scale; var share: float = s.influence.value(f) if s.influence is Object else s.influence
	if s.influence is Object: return [at, clampf(share, 0.0, 1.0)]       # a curve says it all
	if s.blend_in > 0.0 and f < s.start + s.blend_in: share *= (f - s.start) / s.blend_in
	elif s.blend_out > 0.0 and f > s.end - s.blend_out: share *= (s.end - f) / s.blend_out
	return [at, clampf(share, 0.0, 1.0)]

## The strip of a track that speaks at a frame, or {}.
static func playing(strips: Array, frame: float) -> Dictionary:
	var before := {}; var after := {}
	for strip: Dictionary in strips:
		var s := full(strip)
		if s.mute: continue
		if frame >= s.start and frame <= s.end + HAIR and (before.is_empty() or s.start >= before.start): before = s
		elif frame > s.end + HAIR and (before.is_empty() or s.end > before.end): before = s
		elif frame < s.start and (after.is_empty() or s.start < after.start): after = s
	if before: return before if frame <= before.end + HAIR or before.extrapolation != "nothing" else {}
	return after if after and after.extrapolation == "hold" else {}

static func pose_at(armature: RefCounted, tracks: Array, frame: float) -> RefCounted:
	var below := {}; var solo := tracks.any(func(t: Dictionary) -> bool: return t.get("solo", false))
	for track: Dictionary in tracks:
		if track.get("mute", false) or (solo and not track.get("solo", false)): continue
		var s := playing(track.strips, frame)
		if s.is_empty(): continue
		var at := inside(s, frame)
		if at[1] > 0.0: _lay(below, s, at[0], at[1])
	var p := Pose.new(armature)
	for bone: String in below:
		var i: int = armature.at(bone); var c: Dictionary = below[bone]
		if i < 0: continue
		if c.has("loc"): p.loc[i] = Vector3(c.loc[0], c.loc[1], c.loc[2])
		if c.has("size"): p.size[i] = Vector3(c.size[0], c.size[1], c.size[2])
		if c.has("euler"): p.rot[i] = Euler.to(Vector3(c.euler[0], c.euler[1], c.euler[2]), c.get("order", "xyz"))
		elif c.has("quat"): p.rot[i] = _whole(c.quat)
	return p

static func _whole(q: Array) -> Quaternion: var r := Quaternion(q[1], q[2], q[3], q[0]); return r.normalized() if r.length_squared() > 1e-12 else Quaternion.IDENTITY

static func _lay(below: Dictionary, s: Dictionary, at: float, share: float) -> void:
	for bone: String in s.action.bones:
		var c: Dictionary = s.action.bones[bone]; var b: Dictionary = below.get_or_add(bone, {})
		if c.has("order"): b.order = c.order
		for ch: String in Action.REST:
			if not c.has(ch): continue
			var v := Action.values(c, ch, at); var u: Array = b.get(ch, Action.REST[ch]).duplicate()
			if ch == "quat" and s.blend == "combine":
				var q := _whole(v)
				if q.w < 0.0: q = -q
				var r := _whole(u) * Quaternion.IDENTITY.slerp(q, share); b.quat = [r.w, r.x, r.y, r.z]; continue
			for k in v.size():
				if k >= c[ch].size() or c[ch][k] == null: continue       # no curve: what is below stays
				match s.blend:
					"combine": u[k] = u[k] * pow(v[k], share) if ch == "size" else u[k] + v[k] * share
					"add": u[k] += v[k] * share
					"subtract": u[k] -= v[k] * share
					"multiply": u[k] = lerpf(u[k], u[k] * v[k] * (PI / 180.0 if ch == "euler" else 1.0), share)      # angles multiply as radians
					_: u[k] = lerpf(u[k], v[k], share)
			b[ch] = u

## Every frame from `from` to `to` as an Animation for an AnimationPlayer; `skeleton` is the path of the Skeleton3D from the player's root node.
static func to_animation(armature: RefCounted, tracks: Array, from: float, to: float, fps := 24.0, skeleton := "Skeleton3D") -> Animation:
	return animation_of(armature, func(f: float) -> RefCounted: return pose_at(armature, tracks, f), from, to, fps, skeleton)

## The same for any poses: `pose` gives the pose of a frame. Bones that never leave their rest place or size get no track for it.
static func animation_of(armature: RefCounted, pose: Callable, from: float, to: float, fps := 24.0, skeleton := "Skeleton3D") -> Animation:
	var a := Animation.new(); var n := int(roundf(to - from)) + 1; var poses: Array[RefCounted] = []; a.length = maxf(0.001, (n - 1) / fps); a.step = 1.0 / fps
	for k in n: poses.append(pose.call(from + k))
	for i: int in armature.size():
		var path := NodePath("%s:%s" % [skeleton, Bind.bone_name(armature.bones[i].name)]); var place := a.add_track(Animation.TYPE_POSITION_3D); var turn := a.add_track(Animation.TYPE_ROTATION_3D); var size := a.add_track(Animation.TYPE_SCALE_3D); var last := Quaternion.IDENTITY; var moves := false; var grows := false
		for t in [place, turn, size]: a.track_set_path(t, path)
		for k in n:
			var p := poses[k]; var m: Transform3D = p.rest[i] * p.own(i); var q: Quaternion = p.turn(i)
			if q.dot(last) < 0.0: q = -q
			last = q; moves = moves or not p.loc[i].is_zero_approx(); grows = grows or not p.size[i].is_equal_approx(Vector3.ONE)
			a.position_track_insert_key(place, k / fps, m.origin); a.rotation_track_insert_key(turn, k / fps, q); a.scale_track_insert_key(size, k / fps, p.size[i])
		if not grows: a.remove_track(size)
		if not moves: a.remove_track(place)
	return a
