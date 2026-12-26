extends RefCounted
## Posing by hand: the solvers behind a dragged handle. A hand or a foot goes to a point and the limb folds behind it on the side it is bent to already
## (two bones, exact); an elbow or a knee goes to a point and the rest of the limb follows; the hips move and the planted feet stay; the trunk, head and
## shoulders swing about their own joint; a body stays on the floor. Only what is dragged moves. Keys are in ik_keys.gd, fingers in fingers.gd.
## Ported from CozyClay 3.3.10 src/motion/ik.js (AGPL-3.0-or-later).
##
##   var ik := Ik.resolve(body)                              # posing/pose_rig.gd; null when a limb is short of a bone
##   Ik.solve(ik.chains.leftHand, Vector3(0.3, 1.2, 0.5), {"exact": true}); body.write(skeleton)

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Contact := preload("res://addons/godot_clay/motion3/posing/contact.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Fingers := preload("res://addons/godot_clay/motion3/posing/fingers.gd")
const TRACKS := {"leftHand": ["LeftArm", "LeftForeArm", "LeftHand"], "rightHand": ["RightArm", "RightForeArm", "RightHand"], "leftFoot": ["LeftUpLeg", "LeftLeg", "LeftFoot"], "rightFoot": ["RightUpLeg", "RightLeg", "RightFoot"]}
## An elbow or knee handle and the limb it bends.
const MID := {"leftElbow": "leftHand", "rightElbow": "rightHand", "leftKnee": "leftFoot", "rightKnee": "rightFoot"}
## The joints that swing: [bone, the bone that shows where it points ("": its own up)].
const SWING := {"hips": ["Hips", "Spine"], "spine": ["Spine", "Spine1"], "chest": ["Spine1", "Spine2"], "neck": ["Neck", "Head"], "head": ["Head", ""], "leftShoulder": ["LeftShoulder", "LeftArm"], "rightShoulder": ["RightShoulder", "RightArm"]}
const LEGS := ["leftFoot", "rightFoot"]
const SOFT := 0.01               # m over which a capped reach eases to its cap

## {chains: track -> {id, rig, bones, lengths, bind, pole, radii, heights}, joints: track -> {id, rig, bone, child, bind, finger?}, fingers}, or null.
static func resolve(rig: PoseRig) -> Variant:
	if rig == null: return null
	var forward := rig.turned() * Vector3.BACK; var back := rig.turned().inverse(); var chains := {}; var joints := {}
	for side: String in ["Left", "Right"]:
		var foot := rig.find(side + "Foot"); var toe := rig.find(side + "ToeBase")
		if foot >= 0 and toe >= 0 and rig.at(foot).distance_to(rig.at(toe)) > 1e-6: forward = (rig.at(toe) - rig.at(foot)).normalized(); break
	var arm_pole := back * (Vector3(0, -0.5, 0) - forward).normalized(); var leg_pole := back * (forward + Vector3(0, -0.2, 0)).normalized()
	for id: String in TRACKS:
		var bones: Array = TRACKS[id].map(func(n: String) -> int: return rig.find(n)); var lengths := []
		if -1 in bones: return null
		for i in 2: lengths.append(rig.at(bones[i]).distance_to(rig.at(bones[i + 1])))
		if lengths.min() < 1e-6: return null
		chains[id] = {"id": id, "rig": rig, "bones": bones, "lengths": lengths, "bind": bones.map(func(i: int) -> Vector3: return rig.bind_pos[i]), "pole": arm_pole if id.ends_with("Hand") else leg_pole, "radii": Contact.radii(rig), "heights": Contact.heights(rig)}
	for id: String in SWING:
		var bone := rig.find(SWING[id][0])
		if bone < 0: return null
		joints[id] = {"id": id, "rig": rig, "bone": bone, "child": rig.find(SWING[id][1]) if SWING[id][1] != "" else -1, "bind": rig.bind_pos[bone]}
	return {"chains": chains, "joints": joints, "fingers": Fingers.resolve(rig, joints)}

## The turn that takes one unit direction to another, in 64 bits: a limb folded flat on itself turns by nearly half a circle, and which way is in the last digits.
static func between(a: Array, b: Array) -> Array:
	var r := V.dot(a, b) + 1.0
	if r < 1e-8: return V.qnorm([-a[1], a[0], 0.0, 0.0] if absf(a[0]) > absf(a[2]) else [0.0, -a[2], a[1], 0.0])
	var c := V.cross(a, b); return V.qnorm([c[0], c[1], c[2], r])

## Turns the limb's two bones so that its joints point through the three places. The hand or foot keeps its own local turn.
static func _aim(chain: Dictionary, points: Array) -> void:
	var rig: PoseRig = chain.rig
	for i in 2:
		var here: Array = rig.fine(chain.bones[i]); var now := V.sub(rig.fine(chain.bones[i + 1])[0], here[0]); var to := V.sub(points[i + 1], points[i])
		if V.dot(now, now) < 1e-10 or V.dot(to, to) < 1e-10: continue
		var over: Array = here[2]; var q := V.qmul([-over[0], -over[1], -over[2], over[3]], V.qmul(between(V.unit(now), V.unit(to)), here[1])); rig.turn(chain.bones[i], Quaternion(q[0], q[1], q[2], q[3]))

## The hand or foot of a chain to a place in the world: always there when it is in reach, else stretched toward it.
## o: exact (true: from a bent limb it lands there in one go; the plain way, which CozyClay's planted feet use, comes nearer with each call),
## most (m the limb may stretch to, eased over `soft`): a planted foot does not straighten the leg further than the pose had it.
static func solve(chain: Dictionary, target: Vector3, o := {}) -> void:
	var rig: PoseRig = chain.rig; var p := (chain.bones as Array).map(func(i: int) -> Array: return rig.fine(i)[0]); var l0 := V.dist(p[0], p[1]); var l1 := V.dist(p[1], p[2]); var dir := V.sub(V.of(target), p[0]); var d := V.ln(dir)
	if d * d < 1e-12:
		dir = V.sub(p[2], p[0])
		if V.dot(dir, dir) < 1e-12: dir = [0.0, -1.0, 0.0]
	dir = V.unit(dir); var most := l0 + l1 - 1e-6; var least := absf(l0 - l1) + 1e-6; d = clampf(d, least, most); var cap: Variant = o.get("most")
	if cap != null and is_finite(cap) and cap > 0:
		var c := minf(most, cap); var soft: float = o.get("soft", SOFT)
		if c - soft < least: d = minf(d, c)
		elif d > c - soft: d = c - soft + soft * (1.0 - exp(-maxf(d - c + soft, 0.0) / soft))
	# the law of cosines: the elbow lies `along` the line to the target and `off` it
	var along := l0 * clampf((l0 * l0 + d * d - l1 * l1) / (2.0 * l0 * d), -1.0, 1.0); var off := sqrt(maxf(0.0, l0 * l0 - along * along)); var on := V.add(p[0], V.scale(dir, along)); var a := V.unit(V.sub(p[1], p[0])); var b := V.unit(V.sub(p[2], p[1])); var bend := [0.0, 0.0, 0.0]
	if V.dot(a, b) < 0.999: bend = V.cross(dir, V.unit(V.cross(a, b))) if o.get("exact") else V.sub(p[1], on)
	if V.dot(bend, bend) < 1e-8:
		# a straight limb has no side to keep: elbows go back and down, knees forward
		for pole: Vector3 in [rig.turned() * (chain.pole as Vector3), Vector3.UP, Vector3.BACK]:
			bend = V.sub(V.of(pole), V.scale(dir, V.dot(V.of(pole), dir)))
			if V.dot(bend, bend) >= 1e-8: break
	_aim(chain, [p[0], V.add(on, V.scale(V.unit(bend), off)), V.add(p[0], V.scale(dir, d))])

## The elbow or knee of a chain to a place: as far off the shoulder as the bone is long; the forearm keeps its direction and the hand comes along.
## Answers where the joint went.
static func solve_mid(chain: Dictionary, target: Vector3) -> Vector3:
	var rig: PoseRig = chain.rig; var p := (chain.bones as Array).map(func(i: int) -> Array: return rig.fine(i)[0]); var dir := V.sub(V.of(target), p[0])
	if V.dot(dir, dir) < 1e-12: dir = V.sub(p[1], p[0])
	dir = V.unit(dir); var to := V.add(p[0], V.scale(dir, V.dist(p[0], p[1]))); var fore := V.sub(p[2], p[1])
	if V.dot(fore, fore) < 1e-12: fore = dir
	_aim(chain, [p[0], to, V.add(to, V.scale(V.unit(fore), V.dist(p[1], p[2])))]); return V.to(to)

## A dragged target no lower than the skin of its joint allows. track: a hand, foot, elbow or knee.
static func over_floor(track: String, target: Vector3, heights: Dictionary, floor_y := 0.0) -> Vector3:
	if not is_finite(target.y): return target
	var side := "Left" if track.begins_with("left") else "Right"; var key := ""
	if track.ends_with("Hand") or track.ends_with("Foot"): key = side + track.right(4)
	elif track.ends_with("Elbow"): key = side + "ForeArm"
	elif track.ends_with("Knee"): key = side + "Leg"
	return Vector3(target.x, maxf(target.y, floor_y + heights[key]), target.z) if heights.has(key) else target

## The hips moved by `delta` (world, m) from where the drag began (`from`, local). The whole body follows.
static func move_hips(joint: Dictionary, delta: Vector3, from: Vector3) -> void:
	var rig: PoseRig = joint.rig; rig.pos[joint.bone] = from + rig.rot_over(joint.bone).inverse() * delta / _unit(rig)
static func _unit(rig: PoseRig) -> float: var s := rig.scale(); return s if s != 0.0 else 1.0

## The same with the pelvis, the shoulders and the hip joints held over the floor by what the body is thick there: one lying on its side rests on a shoulder.
static func move_hips_over_floor(joint: Dictionary, delta: Vector3, from: Vector3, heights: Dictionary, radii := {}, floor_y := 0.0) -> void:
	move_hips(joint, delta, from); var rig: PoseRig = joint.rig; var lift := 0.0
	if not heights.has("Hips"): return
	for row: Array in [["Hips", heights.Hips]] + ["LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg"].map(func(n: String) -> Array: return [n, radii.get(n)]):
		var i := rig.find(row[0]); if i >= 0 and row[1] != null: lift = maxf(lift, floor_y + row[1] - rig.at(i).y)
	if lift > 0.0: rig.pos[joint.bone] += rig.rot_over(joint.bone).inverse() * Vector3(0, lift, 0) / _unit(rig)

## A joint turned about a world axis by an angle (radians) from how it stood when the drag began: `start` its local turn, `over` rig.rot_over(bone).
## The same call with a larger angle goes on from there; nothing adds up.
static func swing(joint: Dictionary, axis: Vector3, angle: float, start: Quaternion, over: Quaternion) -> void:
	if not is_finite(angle) or absf(angle) < 1e-9: return
	var rig: PoseRig = joint.rig
	if joint.id != "hips": rig.pos[joint.bone] = joint.bind
	_swing(rig, joint.bone, axis, angle, start, over)
## The hand or foot of a chain turned about its own wrist or ankle, the limb staying as it is.
static func swing_end(chain: Dictionary, axis: Vector3, angle: float, start: Quaternion, over: Quaternion) -> void: if is_finite(angle) and absf(angle) >= 1e-9: _swing(chain.rig, chain.bones[2], axis, angle, start, over)
static func _swing(rig: PoseRig, bone: int, axis: Vector3, angle: float, start: Quaternion, over: Quaternion) -> void: rig.turn(bone, over.inverse() * Quaternion(axis.normalized(), angle) * over * start)

## Where the feet stand before the hips are moved: only a foot under the body is planted, on the floor (its ankle at most `highest` up) or half a leg
## below its hip. Give the answer to keep_feet after every move.
static func plant_feet(chains: Dictionary, highest := 0.35) -> Dictionary:
	var out := {}
	for id: String in LEGS:
		if not chains.has(id): continue
		var c: Dictionary = chains[id]; var rig: PoseRig = c.rig; var hip := rig.at(c.bones[0]); var knee := rig.at(c.bones[1]); var ankle := rig.at(c.bones[2]); if ankle.y <= highest or hip.y - ankle.y >= (hip.distance_to(knee) + knee.distance_to(ankle)) / 2.0: out[id] = ankle
	return out
static func keep_feet(chains: Dictionary, plants: Dictionary) -> void: for id: String in LEGS: if plants.has(id) and chains.has(id): solve(chains[id], plants[id])

## Hands, feet, elbows and knees that went through the floor back onto it. Answers whether anything moved.
static func keep_over_floor(chains: Dictionary, floor_y := 0.0, skip_feet := false) -> bool:
	var ends := ["leftHand", "rightHand"] if skip_feet else ["leftHand", "rightHand", "leftFoot", "rightFoot"]; var moved := false
	for id: String in ends: moved = _lift(chains.get(id, {}), floor_y) or moved
	for id: String in ends:
		if not chains.has(id): continue
		var c: Dictionary = chains[id]; var rig: PoseRig = c.rig; var p := rig.at(c.bones[1]); var h: float = c.heights.get(TRACKS[id][1], Contact.LEAST)
		if p.y < floor_y + h - 1e-7: solve_mid(c, Vector3(p.x, floor_y + h, p.z)); moved = true
	for id: String in ends: moved = _lift(chains.get(id, {}), floor_y) or moved
	return moved
static func _lift(chain: Dictionary, floor_y: float) -> bool:
	if chain.is_empty(): return false
	var rig: PoseRig = chain.rig; var h: float = chain.heights.get(TRACKS[chain.id][2], Contact.LEAST); var moved := false
	for pass_i in 3:
		var p := rig.at(chain.bones[2]); var deep := floor_y + h - p.y
		if deep <= 1e-7: break
		solve(chain, p + Vector3(0, deep, 0)); moved = true
	return moved

## Whether a handle is near enough to the first surface the camera meets on the way to it to be taken; `depth`: how far behind it may lie (m).
static func exposed(distance: float, blocker: float, depth: float) -> bool: return is_finite(distance) and distance > 0.0 and (not is_finite(blocker) or distance - blocker <= depth)
