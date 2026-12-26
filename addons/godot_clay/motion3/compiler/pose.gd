extends RefCounted
## One frame of the body: channel values -> world-space bone state. Ported from CozyClay 3.3.10 src/motion3/compiler/pose.js
## (AGPL-3.0-or-later). Metres, +Y up, yaw 0 faces +Z, positive yaw turns toward +X, the character's left is +X at yaw 0.
## Body-frame vectors (poles, body-local targets) turn with the root yaw only.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Hold := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const FingerClose := preload("res://addons/godot_clay/motion3/compiler/finger_close.gd")
const WristClamp := preload("res://addons/godot_clay/motion3/compiler/wrist_clamp.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const SIDES := {"l": "Left", "r": "Right"}
const KNEE_REST := Vector3(0, 0, 1)
const ELBOW_REST := Vector3(0, 0, -1)
const LEG := ["UpLeg", "Leg", "Foot"]
const SOFT_KNEE := 0.99
const SOFT_MAX := 0.9995
const REACH_FIX_MAX := 0.05
const HANG_CLEAR := 0.095
const HANG_BACK := 2.0
const TILT_FROM := 60.0
const TILT_FULL := 120.0

## How much of an auto-fix elbow turn an arm at IK weight w takes.
static func turn_weight(w: float) -> float: var x := clampf(w, 0.0, 1.0); return x * x * (3.0 - 2.0 * x)

static func num(c: Dictionary, key: String, d := 0.0) -> float:
	var x: Variant = c.get(key); return float(x) if (x is float or x is int) and is_finite(x) else d

static func vec(c: Dictionary, key: String, d := Vector3.ZERO) -> Vector3:
	var x: Variant = c.get(key)
	return x if x is Vector3 else d if not x is Array else Vector3(x[0], x[1], x[2]) if x.size() > 2 else Vector3(NAN, NAN, NAN)

static func _turn(yaw: float, pitch: float, roll: float) -> Basis: return M.ry(yaw) * (M.rx(pitch) * M.rz(roll))

static func _spread(sk: Sk, s: Sk.State, bones: Array, yaw: float, pitch: float, roll: float, k: float) -> void:
	if yaw == 0.0 and pitch == 0.0 and roll == 0.0: return
	var r := _turn(yaw / k, pitch / k, roll / k)
	for n: String in bones: var b: int = sk.index[n]; sk.rotate_subtree(s, b, s.P[b], r)

## A wrist target up to REACH_FIX_MAX beyond the arm's reach is pulled onto the reach sphere through a soft knee.
static func _soft_reach(sk: Sk, s: Sk.State, a: int, fa: int, h: int, target: Vector3, diag: Dictionary, k: String) -> Vector3:
	var ab := L.lengths(sk, a, fa, h); var r := ab[0] + ab[1]; var v := target - s.P[a]; var d := v.length(); var k0 := SOFT_KNEE * r; var w := (SOFT_MAX - SOFT_KNEE) * r
	if d <= k0 or d - SOFT_MAX * r > REACH_FIX_MAX: return target
	diag["reach_over_" + k] = maxf(0.0, d - SOFT_MAX * r)
	return s.P[a] + v * ((k0 + w * (1.0 - exp(-(d - k0) / w))) / d)

## How far (deg) a free forearm turns back to plumb with the arms `down` degrees, stopped short of the thigh.
static func _hang_of(sk: Sk, down: float) -> float:
	var mine: Dictionary = sk.cache.get_or_add("hangs", {})
	if mine.has(down): return mine[down]
	var full := (90.0 - down) * clampf((down - 45.0) / 27.0, 0.0, 1.0); var wb: Variant = Body.wrist_body(sk); var hang := full; var h := 0.0
	while wb != null and full > 0 and h <= full:
		if not _hang_clear(sk, wb, down, h): hang = maxf(0.0, h - HANG_BACK); break
		h += 0.5
	mine[down] = hang
	return hang

static func _hang_clear(sk: Sk, wb: Dictionary, down: float, h: float) -> bool:
	var s := sk.rest_state()
	for side: String in ["Left", "Right"]:
		var sg := -1.0 if side == "Left" else 1.0; var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]; var hd: int = sk.index[side + "Hand"]
		sk.rotate_subtree(s, a, s.P[a], M.rz(sg * down)); sk.rotate_subtree(s, fa, s.P[fa], M.rz(sg * h))
		var fore := s.P[hd] - s.P[fa]
		# the original keeps the grid centres it read for the left arm while it turns the right one: so does this
		for p: Vector3 in [s.P[fa] + fore * 0.5, s.P[fa] + fore * 0.75, s.P[fa] + fore, s.P[sk.index[side + "HandMiddle1"]]]:
			if Body.body_distance(wb.body, s, p, wb.skip).x < HANG_CLEAR: return false
	return true

static func _wrap180(a: float) -> float: return a - 360.0 * floor(a / 360.0 + 0.5)

## The frame poles and feet are read in once the body turns well past upright: {yaw, R}, or null under TILT_FROM.
static func tilt_frame(yaw: float, pitch: float, roll: float) -> Variant:
	var p := _wrap180(pitch); var r := _wrap180(roll); var u := (maxf(absf(p), absf(r)) - TILT_FROM) / (TILT_FULL - TILT_FROM)
	if u <= 0: return null
	var w := 1.0 if u >= 1 else u * u * (3.0 - 2.0 * u)
	return {"yaw": yaw, "R": _turn(yaw, p * w, r * w)}

static func _ask(hooks: Dictionary, name: String, args: Array) -> Variant: return hooks[name].callv(args) if hooks.has(name) else null

## {s, diag}. hooks (all optional): hand_target(k, s, diag) -> Vector3|null, keep_out(k, s, target), push(k), sag(k, s, target),
## skin_push(k), swivel(k) -> deg, fk_arm(k) -> {out, bend}, finger_weights(k), hold(k, s), grip(k, s, diag), held_shapes(k, s),
## after_arm(k, s, diag), and the values soft_reach, fold_free, arm_order, exact ({channel: [x, y, z]}: root and foot_* in 64 bits), kept ({side}: the same
## body is posed again and again and only where arm `side` aims changes: what comes before that arm is done once and kept in here).
static func pose(sk: Sk, c: Dictionary, hooks := {}) -> Dictionary:
	var rig := L.rig_of(sk); var kept: Dictionary = hooks.get("kept", {}); var at: Dictionary; var order: Array = hooks.get("arm_order", ["r", "l"]); var i := 0
	if kept.has("at"): at = _copied(kept.at); i = order.find(kept.side)
	else: at = _trunk_by(rig, sk, c, hooks) if rig else _trunk(sk, c, hooks)
	while i < order.size():
		var k: String = order[i]; i += 1
		if k == kept.get("side") and not kept.has("at"): kept.at = _copied(at)
		_arm(sk, at.s, c, hooks, at.diag, k, at.body, at.bow[k], rig)
	return {"s": at.s, "diag": at.diag}

static func _copied(at: Dictionary) -> Dictionary: return {"s": at.s.copy(), "diag": at.diag.duplicate(true), "body": at.body, "bow": at.bow}

## The body up to the arms: {s, diag, body: the frame the elbows' poles are read in, bow: the bend of either arm}.
static func _trunk(sk: Sk, c: Dictionary, hooks: Dictionary) -> Dictionary:
	var s := sk.rest_state(); var diag := {}
	var down := num(c, "arm_rest", 72.0); var hang := num(c, "arm_hang"); var fk := {}
	if hang != 0.0: hang *= _hang_of(sk, down)
	for k: String in SIDES:
		var side: String = SIDES[k]; var sg := -1.0 if k == "l" else 1.0; var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]
		var lever: Variant = _ask(hooks, "fk_arm", [k]); fk[k] = (lever as Dictionary).duplicate() if lever != null else {}
		var h := hang * (1.0 - clampf(num(c, "armw_" + k) + num(c, "hangoff_" + k), 0.0, 1.0))
		sk.rotate_subtree(s, a, s.P[a], M.rz(sg * (down - fk[k].get("out", 0.0))))
		if h != 0.0: sk.rotate_subtree(s, fa, s.P[fa], M.rz(sg * h))
		fk[k].hang = h
	for k: String in SIDES:
		var side: String = SIDES[k]; var bd: float = num(c, "abend_" + k) + fk[k].get("bend", 0.0); var sw := num(c, "aswing_" + k); var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]
		if bd != 0.0: sk.rotate_subtree(s, fa, s.P[fa], M.rx(-bd)); L.limit_fold(sk, s, side)
		if sw != 0.0: sk.rotate_subtree(s, a, s.P[a], M.rx(-sw))
	_spread(sk, s, ["Neck", "Head"], num(c, "head_yaw"), num(c, "head_pitch"), num(c, "head_roll"), 2.0)
	var sy := num(c, "spine_yaw"); var sp := num(c, "spine_pitch"); var sr := num(c, "spine_roll")
	_spread(sk, s, ["Spine", "Spine"] if sk.markers and sk.subtree[sk.index.Spine1].is_empty() else ["Spine", "Spine1"], sy, sp, sr, 3.0)
	_spread(sk, s, ["Spine2"], num(c, "chest_yaw", sy), num(c, "chest_pitch", sp), num(c, "chest_roll", sr), 3.0)
	# root: turn about the hips joint, then put the hips at `root`
	var hips: int = sk.index.Hips; var yaw := num(c, "yaw"); var at := s.P[hips]
	sk.rotate_subtree(s, hips, at, _turn(yaw, num(c, "pitch"), num(c, "roll")))
	s.P = Transform3D(Basis(), vec(c, "root", at) - at) * s.P
	var exact: Dictionary = hooks.get("exact", {}); var root64: Array = exact.root if exact.has("root") else V.of(s.P[hips])
	var tilt: Variant = tilt_frame(yaw, num(c, "pitch"), num(c, "roll")); var body: Basis = tilt.R if tilt != null else M.ry(yaw)
	for k: String in SIDES:
		if c.get("foot_" + k) == null: continue
		var side: String = SIDES[k]; var target := vec(c, "foot_" + k)
		var up: int = sk.index[side + "UpLeg"]; var hip := V.add(root64, V.ry(yaw, V.rx(num(c, "pitch"), V.rz(num(c, "roll"), V.sub(sk.rest64[up], sk.rest64[hips])))))
		diag["leg_miss_" + k] = L.two_bone(sk, s, up, sk.index[side + "Leg"], sk.index[side + "Foot"], target, body * vec(c, "knee_" + k, KNEE_REST), KNEE_REST, "knee", hip, exact.get("foot_" + k))
		var fold := L.asked_fold(sk, s, side, target, LEG)
		if fold > L.KNEE_FOLD: diag["leg_fold_" + k] = fold
		L.orient_foot(sk, s, side, num(c, "fyaw_" + k, yaw), num(c, "fpitch_" + k), tilt)
	var bow := {}
	for k: String in SIDES: bow[k] = _bow(sk, s, k, down - fk[k].get("out", 0.0), fk[k].hang, num(c, "abend_" + k) + fk[k].get("bend", 0.0))
	return {"s": s, "diag": diag, "body": body, "bow": bow}

## The same by the compiled part, in one call.
static func _trunk_by(rig: Object, sk: Sk, c: Dictionary, hooks: Dictionary) -> Dictionary:
	var s := Sk.State.new(); var diag := {}; var down := num(c, "arm_rest", 72.0); var hang := num(c, "arm_hang"); var given := PackedFloat64Array([down, hang * _hang_of(sk, down) if hang != 0.0 else 0.0])
	for k: String in SIDES: var lever: Variant = _ask(hooks, "fk_arm", [k]); for part: String in ["out", "bend"]: given.append(lever.get(part, 0.0) if lever != null else 0.0)
	var got: Array = rig.body(c, hooks.get("exact", {}), given, sk.cache.get("steep_feet", false)); s.P = got[0]; s.R = got[1]
	for i in 2:
		var k: String = ["l", "r"][i]
		if c.get("foot_" + k) == null: continue
		diag["leg_miss_" + k] = got[2][2 * i]
		if got[2][2 * i + 1] > L.KNEE_FOLD: diag["leg_fold_" + k] = got[2][2 * i + 1]
	return {"s": s, "diag": diag, "body": got[3], "bow": {"l": got[4], "r": got[5]}}

## Where the FK arm's elbow lies from the middle of shoulder and wrist: the bend direction the IK blends from. A rest arm is straight to
## a tenth of a micron and that remainder still points somewhere, so it is worked out in 64 bits from the arm's own turns: `out` about
## the front axis, `hang` and `bend` at the elbow. An elbow stopped short of its bend is read off the pose.
static func _bow(sk: Sk, s: Sk.State, k: String, out: float, hang: float, bend: float) -> Vector3:
	var a: int = sk.index[SIDES[k] + "Arm"]; var fa: int = sk.index[SIDES[k] + "ForeArm"]; var h: int = sk.index[SIDES[k] + "Hand"]; var sg := -1.0 if k == "l" else 1.0
	var up := V.rz(sg * out, V.sub(sk.rest64[fa], sk.rest64[a])); var low := V.rx(-bend, V.rz(sg * hang, V.rz(sg * out, V.sub(sk.rest64[h], sk.rest64[fa]))))
	var turn := s.R[a] * sk.rest_world_rot[a].transposed() * M.rz(-sg * out); var bow := turn * V.to(V.scale(V.sub(up, low), 0.5)); var seen := s.P[fa] - (s.P[a] + s.P[h]) * 0.5
	return bow if (bow - seen).length() < 5e-6 else seen

## Not in the original (sk.cache.easy_arms, set by act.gd): the solver turns both bones of the arm about themselves as the elbow's plane asks, a hanging arm has them turned as they hang, and the first frame of a reach
## jumped from one to the other (46 degrees at the wrist). Here `part` of that turn, all of it as the reach begins and nothing when the hand is there, is taken back; elbow and wrist stay where they are.
static func _untwisted(sk: Sk, s: Sk.State, a: int, fa: int, h: int, hung: Array, part: float) -> void:
	var way := [s.P[fa] - s.P[a], s.P[h] - s.P[fa]]; var own := [_twist(hung[2], way[0], hung[0], s.R[a]), _twist(hung[3], way[1], hung[1], s.R[fa])]
	s.R[a] = M.axis_rot(way[0], -own[0] * part) * s.R[a]; sk.rotate_subtree(s, fa, s.P[fa], M.axis_rot(way[1], -own[1] * part))

## How far (deg) a bone that went from pointing along `from` with turn A to `to` with turn B was turned about itself beyond the shortest way there.
static func _twist(from: Vector3, to: Vector3, A: Basis, B: Basis) -> float:
	var x := to.normalized(); var plain := Basis(Quaternion(from.normalized(), x)) * A; var d := (B * plain.transposed()).orthonormalized().get_rotation_quaternion(); return rad_to_deg(wrapf(2.0 * atan2(Vector3(d.x, d.y, d.z).dot(x), d.w), -PI, PI))

## The arm: the FK hand blended toward the hook's target, wrist and fingers, what it holds, the auto-fix elbow turn.
static func _arm(sk: Sk, s: Sk.State, c: Dictionary, hooks: Dictionary, diag: Dictionary, k: String, body: Basis, bow: Vector3, rig: Object = null) -> void:
	var side: String = SIDES[k]; var w := num(c, "armw_" + k); var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]; var h: int = sk.index[side + "Hand"]
	diag["arm_miss_" + k] = 0.0; var reaches: bool = w > 1e-4 and hooks.has("hand_target"); var pole_ik := Vector3.ZERO; var target := Vector3.ZERO; var free: bool = hooks.get("fold_free", false); var easy: bool = reaches and w < 1.0 and sk.cache.get("easy_arms", false)
	if reaches:
		pole_ik = M.norm(body * vec(c, "elbow_" + k, Vector3(0, -1, -0.3))); var fk_hand := s.P[h]
		var goal: Variant = hooks.hand_target.call(k, s, diag); target = fk_hand + ((goal if goal != null else fk_hand) - fk_hand) * w
		if hooks.has("keep_out"): target = hooks.keep_out.call(k, s, target)
		var push: Variant = _ask(hooks, "push", [k])
		if push != null: target += push
		var sag: Variant = _ask(hooks, "sag", [k, s, target])
		if sag != null: target += sag
		var skin: Variant = _ask(hooks, "skin_push", [k])
		if skin != null: target += skin * turn_weight(w)
	var hung := [s.R[a], s.R[fa], s.P[fa] - s.P[a], s.P[h] - s.P[fa]] if easy else []; var weights: Variant = _ask(hooks, "finger_weights", [k]); if weights == null: weights = c.get("fingers_" + k)
	if rig:
		var how := PackedFloat64Array([w, reaches, not not hooks.get("soft_reach"), not free, num(c, "wtwist_" + k), num(c, "wflex_" + k), not easy]); var i: int = L.SIDE[side]
		var got: Array = rig.arm(s.P, s.R, i, target, bow, pole_ik, how, weights); var out: PackedFloat64Array = got[1]; s.P = got[0]
		if easy: _untwisted(sk, s, a, fa, h, hung, 1.0 - turn_weight(w)); out[3] = L.asked_fold(sk, s, side, target); how[1] = 0.0; how[6] = 1.0; s.P = rig.arm(s.P, s.R, i, target, bow, pole_ik, how, weights)[0]
		if out[1]: diag["reach_over_" + k] = out[2]
		diag["arm_miss_" + k] = out[0]; Body.forget_centres(s)
		if out[3] > L.ELBOW_FOLD and not free: diag["arm_fold_" + k] = out[3]
	else:
		if reaches:
			if hooks.get("soft_reach"): target = _soft_reach(sk, s, a, fa, h, target, diag, k)
			diag["arm_miss_" + k] = L.two_bone(sk, s, a, fa, h, target, M.norm(bow) * (1.0 - w) + pole_ik * w, ELBOW_REST, "" if free else "elbow")
			if easy: _untwisted(sk, s, a, fa, h, hung, 1.0 - turn_weight(w))
			Body.forget_centres(s)
			var fold := L.asked_fold(sk, s, side, target)
			if fold > L.ELBOW_FOLD and not free: diag["arm_fold_" + k] = fold
		L.wrist(sk, s, side, num(c, "wtwist_" + k), num(c, "wflex_" + k))
		L.fingers(sk, s, side, weights)
	var held: Variant = _ask(hooks, "hold", [k, s])
	if held == null or held.w < 1: _ask(hooks, "grip", [k, s, diag])
	if held != null: Hold.hold_hand(sk, s, side, held, ELBOW_REST, diag, k)
	var turn: Variant = _ask(hooks, "swivel", [k])
	if turn != null and turn != 0.0 and rig: s.P = rig.turn(s.P, s.R, L.SIDE[side], turn * turn_weight(w), held == null)
	elif turn != null and turn != 0.0:
		L.swivel_elbow(sk, s, side, turn * turn_weight(w))
		if held == null: WristClamp.clamp_wrist(sk, s, side)
	var grasped: Variant = _ask(hooks, "held_shapes", [k, s])
	if grasped != null: diag["closed_" + k] = FingerClose.close_on_shape(sk, s, side, grasped)
	_ask(hooks, "after_arm", [k, s, diag])
	Body.forget_centres(s)
