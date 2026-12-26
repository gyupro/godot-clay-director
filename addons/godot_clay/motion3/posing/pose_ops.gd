extends RefCounted
## A whole pose at once: flip left and right, copy and paste (also onto another body), back to T-pose. Each turns the bones of a PoseRig (pose_rig.gd); keep
## rig.hold() before it to go back, and ik_keys.gd bake() stores what it made.
## Ported from CozyClay 3.3.10 src/poser/ui/pose-ops.js with the rest correction of src/poser/rig.js (AGPL-3.0-or-later). There these actions belong to Auto
## Pose and work on the skeleton of its AI model: 30 joints without fingers. On the joints both know the result is the same. What differs, and why:
## - Every bone takes part, not only those 30: fingers flip and are pasted too, and T-pose is the rest of the whole rig. There they stay as they are,
##   because the model has none: a flipped fist would remain on the wrong hand.
## - A bone moved off its place by a take (a stretched limb) stays so, on the other side after a flip; there it falls back to its rest length. So two flips give
##   the pose back.
## - A side bone without a twin (a holster on the left hip) keeps its own turn; there it would be flipped onto itself.
## - No character ids: pasting asks whether the body is the same one, by its bones, and then gives back what was copied to the last bit.
## - No model file: of its skeleton only the rest directions are here (REST).
##
##   var clip := PoseOps.copy(a); PoseOps.paste(b, clip, {"reversed": true}); PoseOps.flip(b); PoseOps.t_pose(b)
##   PoseOps.flip(b, PoseOps.unkeyed(ik))        # bones no key can store stay as they are, so that the pose on screen is the pose that is keyed

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
## The T-pose every body is measured against: joint -> [the joint it hangs on, the joint its bone points to, that bone from end to end (m)]. Bones of the
## arms, legs and trunk are counted from this direction, so a pose fits a body whose own rest is an A-pose. Feet, toes and the head count from their own rest.
const REST := {
	"Hips": ["", "Spine", Vector3(-0.000137, 0.050038, -0.000537)], "Spine": ["Hips", "Spine1", Vector3(0, 0.071253, -0.000299)], "Spine1": ["Spine", "Spine2", Vector3(0, 0.0755, -0.008159)],
	"Spine2": ["Spine1", "Neck", Vector3(-0.001817, 0.263113, -0.005534)], "Neck": ["Spine2", "", Vector3.ZERO], "Head": [],
	"LeftShoulder": ["Spine2", "LeftArm", Vector3(0.149199, 0, -0.055023)], "LeftArm": ["LeftShoulder", "LeftForeArm", Vector3(0.287393, 0, -0.000026)],
	"LeftForeArm": ["LeftArm", "LeftHand", Vector3(0.27094, 0, 0.000026)], "LeftHand": ["LeftForeArm", "", Vector3.ZERO],
	"RightShoulder": ["Spine2", "RightArm", Vector3(-0.150372, 0, -0.055456)], "RightArm": ["RightShoulder", "RightForeArm", Vector3(-0.287367, 0, -0.000026)],
	"RightForeArm": ["RightArm", "RightHand", Vector3(-0.271336, 0, 0.000026)], "RightHand": ["RightForeArm", "", Vector3.ZERO],
	"LeftUpLeg": ["Hips", "LeftLeg", Vector3(0, -0.432218, -0.00803)], "LeftLeg": ["LeftUpLeg", "LeftFoot", Vector3(0, -0.421551, -0.034815)], "LeftFoot": [], "LeftToeBase": [],
	"RightUpLeg": ["Hips", "RightLeg", Vector3(0, -0.433622, -0.008055)], "RightLeg": ["RightUpLeg", "RightFoot", Vector3(0, -0.421174, -0.034784)], "RightFoot": [], "RightToeBase": []}
const TRUNK := ["Hips", "Spine", "Spine1", "Spine2", "Neck"]
## The hips over the chest's top in that skeleton (m): what a trunk bone's length is compared with.
const TALL := 0.459904
const SKEW := 1.0                 # degrees a bone may be off the T-pose before it is corrected

static var _side := RegEx.create_from_string("(?i)left|right")
static var _letter := RegEx.create_from_string("^(?:(.*[._\\- ])([lLrR])([._\\- ]?\\d*)|()([lLrR])([._\\- ].+))$")
static var _maker := RegEx.create_from_string("^mixamorig\\d*")

static func _short(n: String) -> String: return _maker.sub(PoseRig.normal_name(n.get_slice(":", n.get_slice_count(":") - 1)), "")
## The name of the bone on the other side, "" for a bone of the middle: LeftArm, arm_l, L.arm.
static func other(n: String) -> String:
	var m := _side.search(n)
	if m != null: var word := m.get_string(); var to := "right" if word.to_lower() == "left" else "left"; return n.left(m.get_start()) + (to.to_upper() if word == word.to_upper() else to.capitalize() if word[0] == word[0].to_upper() else to) + n.substr(m.get_end())
	m = _letter.search(n)
	if m == null: return ""
	var at := 2 if m.get_string(2) != "" else 5; var c := m.get_string(at); return m.get_string(at - 1) + {"l": "r", "r": "l", "L": "R", "R": "L"}[c] + m.get_string(at + 1)

static func _arc(a: Vector3, b: Vector3) -> Array:
	a = a.normalized(); b = b.normalized(); var k := a.cross(b); var angle := atan2(k.length(), a.dot(b))
	if k.length() < 1e-9: k = a.cross(Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP)
	return [Quaternion(k.normalized(), angle), rad_to_deg(angle)]

## The turn that stands the body up facing +z with its left along +x, for a skeleton that was made lying or looking elsewhere.
static func _upright(spot: Callable) -> Quaternion:
	var pick := Quaternion.IDENTITY
	for q: Quaternion in [Quaternion.IDENTITY, Quaternion(Vector3.RIGHT, PI), Quaternion(Vector3.RIGHT, -PI / 2), Quaternion(Vector3.RIGHT, PI / 2), Quaternion(Vector3.BACK, -PI / 2), Quaternion(Vector3.BACK, PI / 2)]:
		var y := ["Head", "Spine2", "Hips", "LeftFoot", "RightFoot"].map(func(n: String) -> float: var p: Variant = spot.call(n); return NAN if p == null else (q * p).y)
		if y[0] > y[1] and y[1] > y[2] and y[2] > maxf(y[3], y[4]): pick = q; break
	for pair: Array in [["LeftArm", "RightArm"], ["LeftUpLeg", "RightUpLeg"]]:
		var l: Variant = spot.call(pair[0]); var r: Variant = spot.call(pair[1]); if l == null or r == null: continue
		var over: Vector3 = pick * (l - r); var yaw := atan2(over.z, over.x); return Quaternion(Vector3.UP, yaw) * pick if absf(yaw) > deg_to_rad(SKEW) else pick
	return pick

## What a body is measured for once: {hips, up (into the frame of REST), rest: each bone's turn in the T-pose, twin: the bone on the other side (itself in the
## middle, -1: none), key: what each bone is called on any body, under: the bones below the hips, from the top, height (of the hips at rest)}.
static func _fit(rig: PoseRig) -> Dictionary:
	if rig.cache.has("pose_ops"): return rig.cache.pose_ops
	var bind: Array[Transform3D] = []; var n := rig.names.size(); var joint := {}; var key := []; var at := {}; var fix: Array[Quaternion] = []; var rest: Array[Quaternion] = []; var twin := PackedInt32Array(); var under := []; var known := {}
	for t in rig.unbind(): bind.append(t.affine_inverse())
	for name: String in REST: var i := rig.find(name); if i >= 0: joint[name] = i; known[i] = name
	var spot := func(name: String) -> Variant: return bind[joint[name]].origin if joint.has(name) else null
	var up := _upright(spot); var size: float = 1.0 if not (joint.has("Hips") and joint.has("Neck")) else TALL / maxf(1e-9, (spot.call("Neck") - spot.call("Hips")).length()); fix.resize(n); rest.resize(n)
	for i in rig._walk():
		var p := rig.parent[i]; fix[i] = fix[p] if p >= 0 else Quaternion.IDENTITY; key.append(""); at.get_or_add(_short(rig.names[i]), i)
		if known.has(i):
			var r: Array = REST[known[i]]
			if r.is_empty(): fix[i] = Quaternion.IDENTITY
			elif r[1] != "" and joint.has(r[1]):
				var way: Vector3 = bind[joint[r[1]]].origin - bind[i].origin
				if way.length() > 1e-8 * size and not (known[i] in TRUNK and way.length() * size < 0.5 * r[2].length()): var arc := _arc(way, up.inverse() * r[2]); fix[i] = arc[0] if arc[1] > SKEW else Quaternion.IDENTITY
		rest[i] = (fix[i] * bind[i].basis.get_rotation_quaternion()).normalized()
	var hips: int = joint.get("Hips", -1); var below := {hips: true}
	for i in rig._walk(): if hips >= 0 and below.has(rig.parent[i]): below[i] = true; under.append(i)
	for i in n:
		key[i] = str(known.get(i, _short(rig.names[i]))).to_lower(); var name := other(rig.names[i].get_slice(":", rig.names[i].get_slice_count(":") - 1)); var t: int = i if name == "" else at.get(_short(name), -1)
		twin.append(t if below.has(t) else -1)
	rig.cache.pose_ops = {"hips": hips, "up": up, "rest": rest, "twin": twin, "key": key, "under": under, "height": (up * bind[hips].origin).y if hips >= 0 else 0.0}; return rig.cache.pose_ops

## Every bone's turn in the body's own space, and what a bone hangs in there.
static func _turns(rig: PoseRig) -> Array[Quaternion]:
	var out: Array[Quaternion] = []; out.resize(rig.names.size())
	for i in rig._walk(): out[i] = rig.quat[i] if rig.parent[i] < 0 else (out[rig.parent[i]] * rig.quat[i]).normalized()
	return out
static func _over(rig: PoseRig, i: int) -> Transform3D:
	var out := Transform3D(); var k := rig.parent[i]
	while k >= 0: out = Transform3D(Basis(rig.quat[k]), rig.pos[k]) * out; k = rig.parent[k]
	return out
## Turns the bones so that each of `want` {bone: turn in the body's space} has it. A bone of `hold` keeps its own local turn and place; what hangs on it still gets what it wants.
static func _put(rig: PoseRig, want: Dictionary, hold: Array) -> void:
	var now: Array[Quaternion] = []; now.resize(rig.names.size())
	for i in rig._walk():
		var up := now[rig.parent[i]] if rig.parent[i] >= 0 else Quaternion.IDENTITY
		if want.has(i) and not i in hold: rig.turn(i, up.inverse() * (want[i] as Quaternion))
		now[i] = (up * rig.quat[i]).normalized()

## The bones no key of this ik (ik.gd resolve) stores: the upper chest, the toes, the ends. A pose that is keyed plays with them as the take or the still pose has them.
static func unkeyed(ik: Dictionary) -> Array:
	var kept := {}; var rig: PoseRig = ik.chains.values()[0].rig
	for c: Dictionary in ik.chains.values(): for b: int in c.bones: kept[b] = true
	for j: Dictionary in ik.joints.values(): kept[j.bone] = true
	return range(rig.names.size()).filter(func(i: int) -> bool: return not kept.has(i))

## Left becomes right across the body's own middle, the plane the hips stand in: they stay where and as they are. hold: bones that keep their own turn.
## false (and nothing done) for a body without hips.
static func flip(rig: PoseRig, hold := []) -> bool:
	var fit := _fit(rig); if fit.hips < 0: return false
	var now := _turns(rig); var up: Quaternion = fit.up; var rest: Array[Quaternion] = fit.rest; var want := {}; var was := rig.pos.duplicate(); var m := Quaternion(Vector3.RIGHT, PI)
	var turn := func(i: int) -> Quaternion: return up * now[i] * rest[i].inverse() * up.inverse()
	var s := Quaternion((turn.call(fit.hips) * Vector3.RIGHT).normalized(), PI)
	for i: int in fit.under:
		var t: int = fit.twin[i]; if t < 0: continue
		want[i] = up.inverse() * (s * turn.call(t) * m) * up * rest[i]; if i in hold: continue
		var off: Vector3 = was[t] - rig.bind_pos[t]; if off != Vector3.ZERO: off = up * (rest[rig.parent[t]] * off); off.x = -off.x; off = rest[rig.parent[i]].inverse() * (up.inverse() * off)
		rig.pos[i] = rig.bind_pos[i] + off
	_put(rig, want, hold); return true

## The pose as it is, to be pasted later on this body or another one; {} for a body without hips.
static func copy(rig: PoseRig) -> Dictionary:
	var fit := _fit(rig); if fit.hips < 0: return {}
	var now := _turns(rig); var turns := {}; var up: Quaternion = fit.up
	for i: int in [fit.hips] + fit.under: turns.get_or_add(fit.key[i], (up * now[i] * fit.rest[i].inverse() * up.inverse()).normalized())
	return {"turns": turns, "hips": up * (_over(rig, fit.hips) * rig.pos[fit.hips]), "height": fit.height, "names": rig.names.duplicate(), "bind": [rig.bind_pos.duplicate(), rig.bind_quat.duplicate()], "pose": rig.hold()}

## Puts a copied pose on a body. From another body the hips' height goes with the ratio of the two at rest, the bones keep their own lengths, and bones the
## other has not (fingers, a tail) stay as they are.
## o: reversed (false): flipped. stay_in_place (true): where the hips are now, seen from above. face_as_now (false): turned to where the body faces now.
## hold: bones that keep their own turn (unkeyed). false when there is nothing to paste or nowhere to paste it.
static func paste(rig: PoseRig, clip: Dictionary, o := {}) -> bool:
	var fit := _fit(rig); if fit.hips < 0 or not clip.has("turns"): return false
	var hold: Array = o.get("hold", []); var up: Quaternion = fit.up; var hips: int = fit.hips; var over := _over(rig, hips); var here: Vector3 = up * (over * rig.pos[hips]); var same: bool = clip.names == rig.names and clip.bind == [rig.bind_pos, rig.bind_quat]
	var spot: Vector3 = clip.hips * (1.0 if same or clip.height <= 0.0 or fit.height <= 0.0 else fit.height / clip.height); var turn := Quaternion.IDENTITY; var want := {}; var below := {}
	if o.get("stay_in_place", true): spot.x = here.x; spot.z = here.z
	if o.get("face_as_now", false):
		var ahead := func(q: Quaternion) -> float: var z := q * Vector3.BACK; return atan2(z.x, z.z)
		turn = Quaternion(Vector3.UP, ahead.call(up * _turns(rig)[hips] * fit.rest[hips].inverse() * up.inverse()) - ahead.call(clip.turns[fit.key[hips]]))
	for i: int in [hips] + fit.under: if clip.turns.has(fit.key[i]): want[i] = up.inverse() * (turn * clip.turns[fit.key[i]]) * up * fit.rest[i]
	for i: int in want: var k := rig.parent[i]; while k >= 0 and k != hips: below[k] = true; k = rig.parent[k]
	for i: int in fit.under:
		if i in hold: continue
		if same: rig.pos[i] = clip.pose[0][i]; rig.quat[i] = clip.pose[1][i]
		elif want.has(i) or below.has(i): rig.pos[i] = rig.bind_pos[i]; rig.quat[i] = rig.bind_quat[i]
	if not hips in hold: rig.pos[hips] = over.affine_inverse() * (up.inverse() * spot)
	# on the same body the turns above are the copied ones to the last bit: only the hips are left, unless something is held or the body turns
	if not same or hold.size(): _put(rig, want, hold)
	elif turn == Quaternion.IDENTITY and rig.parent[hips] < 0: rig.quat[hips] = clip.pose[1][hips]
	else: rig.turn(hips, over.basis.get_rotation_quaternion().inverse() * (want[hips] as Quaternion))
	return flip(rig, hold) if o.get("reversed", false) else true

## Back to T-pose: the rig's own rest, every bone's turn and place. hold: bones that stay as they are.
static func t_pose(rig: PoseRig, hold := []) -> void:
	for i in rig.names.size(): if not i in hold: rig.pos[i] = rig.bind_pos[i]; rig.quat[i] = rig.bind_quat[i]
