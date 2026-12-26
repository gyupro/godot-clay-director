extends RefCounted
## Fingers posed by hand: each of a finger's three bones turns about one hinge, across the bone and in the plane of the palm, so a positive angle curls
## toward the palm. Angles count from the bind and stay within each joint's limits. A whole finger curls by one number, or its tip reaches for a point.
## Every finger bone is also a joint track of the IK layer ("leftIndex2"), so it is keyed and played like the head or the hips.
## Ported from CozyClay 3.3.10 src/motion/fingers.js (AGPL-3.0-or-later). Ours: the preset "rest", a loose hand.

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const NAMES := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
## Least and most bend per joint (degrees), from the knuckle out. The thumb folds across the palm, less far.
const LIMITS := {"Thumb": [[-20, 50], [-10, 60], [-10, 75]], "other": [[-15, 90], [0, 100], [0, 80]]}
## How far each finger curls, 0 straight, 1 closed.
const PRESETS := {"open": {"Thumb": 0.0, "Index": 0.0, "Middle": 0.0, "Ring": 0.0, "Pinky": 0.0}, "fist": {"Thumb": 0.7, "Index": 1.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0}, "point": {"Thumb": 0.7, "Index": 0.0, "Middle": 1.0, "Ring": 1.0, "Pinky": 1.0}, "rest": {"Thumb": 0.15, "Index": 0.18, "Middle": 0.24, "Ring": 0.28, "Pinky": 0.3}}

## The side of the knuckles the fingers curl to: the thumb's.
static func _palm(rig: PoseRig, hand: int, index: int, pinky: int, middle: int, thumb: int) -> Vector3:
	var n := (rig.at(middle) - rig.at(hand)).cross(rig.at(index) - rig.at(pinky)).normalized()
	return -n if thumb >= 0 and (rig.at(thumb) - (rig.at(index) + rig.at(pinky)) * 0.5).dot(n) < 0.0 else n

## "leftIndex" -> {id, side, name, rig, bones, tip (-1: none), axes (local), limits, tracks}; each bone is added to `joints` under its track. A hand
## without fingers, or a finger short of a bone, has no entry.
static func resolve(rig: PoseRig, joints: Dictionary) -> Dictionary:
	var out := {}
	for side: String in ["Left", "Right"]:
		var hand := rig.find(side + "Hand"); var knuckles := ["Index", "Pinky", "Middle"].map(func(n: String) -> int: return rig.find("%sHand%s1" % [side, n]))
		if hand < 0 or -1 in knuckles: continue
		var palm := _palm(rig, hand, knuckles[0], knuckles[1], knuckles[2], rig.find(side + "HandThumb2"))
		for n: String in NAMES:
			var bones := [1, 2, 3].map(func(k: int) -> int: return rig.find("%sHand%s%d" % [side, n, k])); var tip := rig.find("%sHand%s4" % [side, n])
			if -1 in bones: continue
			var axes := []
			for i in 3: axes.append(_hinge(rig, bones[i], bones[i + 1] if i < 2 else tip if tip >= 0 else rig.child(bones[2]), palm))
			if Vector3.ZERO in axes: continue
			var id := side.to_lower() + n; var f := {"id": id, "side": side, "name": n, "rig": rig, "bones": bones, "tip": tip, "axes": axes, "limits": LIMITS.get(n, LIMITS.other), "tracks": [1, 2, 3].map(func(k: int) -> String: return "%s%d" % [id, k])}; out[id] = f
			for i in 3: joints[f.tracks[i]] = {"id": f.tracks[i], "rig": rig, "bone": bones[i], "child": bones[i + 1] if i < 2 else tip, "bind": rig.bind_pos[bones[i]], "finger": f}
	return out

## A bone's hinge in its own space, measured once: a turn about it leaves it where it is. ZERO: the bone points into the palm.
static func _hinge(rig: PoseRig, bone: int, next: int, palm: Vector3) -> Vector3:
	var had: Dictionary = rig.cache.get_or_add("hinges", {})
	if had.has(bone): return had[bone]
	if next < 0: return Vector3.ZERO
	var axis := (rig.at(next) - rig.at(bone)).normalized().cross(palm)
	if axis.length_squared() < 1e-8: return Vector3.ZERO
	had[bone] = rig.rot(bone).inverse() * axis.normalized(); return had[bone]

## A joint's bend from the bind (radians), and that bend set anew: whatever else turned the bone (a spread toward a held ball) stays.
static func bend(f: Dictionary, i: int) -> float:
	var rig: PoseRig = f.rig; var b: int = f.bones[i]; var q := rig.bind_quat[b].inverse() * rig.quat[b]; var a: Vector3 = f.axes[i]; return 2.0 * atan2(q.x * a.x + q.y * a.y + q.z * a.z, q.w)
static func set_bend(f: Dictionary, i: int, angle: float) -> void:
	var rig: PoseRig = f.rig; var b: int = f.bones[i]; var a: Vector3 = f.axes[i]; var q := rig.bind_quat[b].inverse() * rig.quat[b]; var along := q.x * a.x + q.y * a.y + q.z * a.z; var twist := Quaternion(a.x * along, a.y * along, a.z * along, q.w)
	var to := clampf(angle, deg_to_rad(f.limits[i][0]), deg_to_rad(f.limits[i][1])); var rest := q if twist.length_squared() < 1e-12 else q * twist.normalized().inverse(); rig.turn(b, rig.bind_quat[b] * rest * Quaternion(a.normalized(), to))

## Where the fingertip is: its bone, or the last bone made as long again.
static func tip(f: Dictionary) -> Vector3:
	var rig: PoseRig = f.rig
	if f.tip >= 0: return rig.at(f.tip)
	var end := rig.at(f.bones[2]); return end + (end - rig.at(f.bones[1]))

static func _share(f: Dictionary, i: int) -> float: return maxf(0.0, bend(f, i)) / deg_to_rad(f.limits[i][1])
## How far a finger is curled, 0..1, and that set: one that is bent already keeps its shape, each joint going the same part of the way.
static func curl(f: Dictionary) -> float: return minf(1.0, (_share(f, 0) + _share(f, 1) + _share(f, 2)) / 3.0)
static func set_curl(f: Dictionary, amount: float) -> void:
	var t := clampf(amount, 0.0, 1.0); var now := curl(f); var to := []
	for i in 3: var s := _share(f, i); to.append(s * (t / now if now > 1e-6 else 0.0) if t <= now else s + (1.0 - s) * ((t - now) / (1.0 - now)))
	for i in 3: set_bend(f, i, to[i] * deg_to_rad(f.limits[i][1]))

## The fingertip to a point as near as the three hinges allow: each joint in turn, from the tip in, points the tip at it. A point that lies on the finger
## itself is a balance on a needle (every joint points right at it or right away from it), which 32 bits do not hold for twenty rounds: so in 64.
static func reach(f: Dictionary, target: Vector3, times := 20) -> void:
	var rig: PoseRig = f.rig; var root: int = rig.parent[f.bones[0]]; var size := rig.scale(); var goal := V.of((rig.rot(root).inverse() * (target - rig.at(root))) / size if root >= 0 else rig.place.affine_inverse() * target)
	var pre := []; var turn := []; var bind := []; var axes: Array = f.axes.map(func(a: Vector3) -> Array: return V.unit(V.of(a))); var least: Array = f.limits.map(func(l: Array) -> float: return V.rad(l[0])); var most: Array = f.limits.map(func(l: Array) -> float: return V.rad(l[1]))
	for i in 3: var b: int = f.bones[i]; pre.append(_from(rig, b, f.bones[i - 1] if i else root)); turn.append(V.qnorm(V.quat(rig.quat[b]))); bind.append(V.qnorm(V.quat(rig.bind_quat[b])))
	var end: Array = _from(rig, f.tip, f.bones[2])[0] if f.tip >= 0 else []
	var s := _stand(pre, turn, end)
	for k in times:
		for i: int in [2, 1, 0]:
			var own: Array = axes[i]; var axis := V.unit(V.apply(V.mat(s[1][i]), own)); var a := V.sub(s[2], s[0][i]); var c := V.sub(goal, s[0][i]); a = V.sub(a, V.scale(axis, V.dot(a, axis))); c = V.sub(c, V.scale(axis, V.dot(c, axis)))
			if V.dot(a, a) * size * size < 1e-12 or V.dot(c, c) * size * size < 1e-12: continue
			var rel := V.qmul(_back(bind[i]), turn[i]); var along: float = rel[0] * own[0] + rel[1] * own[1] + rel[2] * own[2]; var half := clampf(2.0 * V.at2(along, rel[3]) + V.at2(V.dot(V.cross(a, c), axis), V.dot(a, c)), least[i], most[i]) / 2.0
			var twist := V.scale(own, along) + [rel[3]]; var rest := rel if V.qdot(twist, twist) < 1e-12 else V.qmul(rel, _back(V.qnorm(twist)))
			turn[i] = V.qmul(V.qmul(bind[i], rest), V.scale(own, V.sn(half)) + [V.cs(half)]); s = _stand(pre, turn, end)
		if V.dist(s[2], goal) * size < 1e-4: break
	for i in 3: rig.turn(f.bones[i], Quaternion(turn[i][0], turn[i][1], turn[i][2], turn[i][3]))
## Where the three bones and the tip stand with these turns: [places, turns, tip], all in the space of the hand.
static func _stand(pre: Array, turn: Array, end: Array) -> Array:
	var at := []; var rot := []; var p := [0.0, 0.0, 0.0]; var q := [0.0, 0.0, 0.0, 1.0]
	for n in 3: p = V.add(p, V.apply(V.mat(q), pre[n][0])); q = V.qmul(V.qmul(q, pre[n][1]), turn[n]); at.append(p); rot.append(q)
	return [at, rot, V.add(p, V.apply(V.mat(q), end)) if end.size() else V.sub(V.scale(p, 2.0), at[1])]
static func _back(q: Array) -> Array: return [-q[0], -q[1], -q[2], q[3]]
## [the place of bone b, the turn of its parent] in the space of a bone above it (-1: of the body), over the bones between.
static func _from(rig: PoseRig, b: int, above: int) -> Array:
	var p := V.of(rig.pos[b]); var q := [0.0, 0.0, 0.0, 1.0]; var k := rig.parent[b]
	while k >= 0 and k != above: var r := V.qnorm(V.quat(rig.quat[k])); p = V.add(V.apply(V.mat(r), p), V.of(rig.pos[k])); q = V.qmul(r, q); k = rig.parent[k]
	return [p, q]

## One move of a finger: a number curls it, a point is what its tip reaches for. Answers the tracks to key.
static func gesture(f: Dictionary, to: Variant) -> Array:
	if to is Vector3: reach(f, to)
	else: set_curl(f, float(to))
	return f.tracks

## A hand shaped at once: "open", "fist", "point", "rest", or {finger name: curl}. side: "left" or "right". Answers the tracks to key, none for a name it
## does not know.
static func shape(fingers: Dictionary, side: String, how: Variant) -> Array:
	var by: Variant = how if how is Dictionary else PRESETS.get(how); var out := []
	if by == null: push_warning("fingers: no shape named '%s' (%s)" % [how, ", ".join(PackedStringArray(PRESETS.keys()))]); return out
	for n: String in by: if fingers.has(side + n): out.append_array(gesture(fingers[side + n], by[n]))
	return out

## Every finger straight, as it was bound: a pose that names no finger leaves none curled.
static func straighten(fingers: Dictionary) -> void: for f: Dictionary in fingers.values(): for b: int in f.bones: (f.rig as PoseRig).quat[b] = (f.rig as PoseRig).bind_quat[b]
