extends RefCounted
## The hand follows a held object: the wrist target and the hand's rotation are solved so the grip lands on the pose the object's
## keys ask for. Ported from CozyClay 3.3.10 src/motion3/compiler/hold.js (AGPL-3.0-or-later). A palm frame is {pos, R}.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Q := preload("res://addons/godot_clay/motion3/compiler/quat.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Own := preload("res://addons/godot_clay/motion3/compiler/hold.gd")   # for the inner class
const ITERATIONS := 3
const REACH_PRICE := 1.0
const STRAIGHT := 0.005           # an elbow less than this off its shoulder-wrist midpoint has no bend plane of its own
const ROLL_MARGIN := 0.15
const BODY_PRICE := 4.0

## Turn the hand about the wrist to world rotation goal as far as the limits let it, the forearm taking its share of the twist.
static func orient(sk: Sk, s: Sk.State, side: String, h: int, fa: int, goal: Basis) -> Dictionary:
	var ax_t := (s.P[h] - s.P[fa]) / (s.P[h] - s.P[fa]).length(); var neutral := s.R[fa] * (sk.rest_world_rot[fa].transposed() * sk.rest_world_rot[h])
	var need := AO.wrist_need(neutral, goal, ax_t, neutral * (s.R[h].transposed() * L.palm_axes(sk, s, side).y)); var got := AO.clamped(need)
	var want := AO.turned(need, got, ax_t, neutral)
	sk.rotate_subtree(s, fa, s.P[fa], M.axis_rot(ax_t, AO.FOREARM_SHARE * got.twist))
	sk.rotate_subtree(s, h, s.P[h], want * s.R[h].transposed())
	return {"twist": need.twist, "flex": need.flex, "dev": need.dev}

## The elbow off the shoulder-wrist midpoint, or for a straight arm where its elbow would point if it bent.
static func bend_plane(sk: Sk, s: Sk.State, side: String) -> Vector3:
	var a: int = sk.index[side + "Arm"]; var bend := s.P[sk.index[side + "ForeArm"]] - (s.P[a] + s.P[sk.index[side + "Hand"]]) * 0.5
	return bend if bend.length() > STRAIGHT else L.carried(sk, s, a, AO.ELBOW_REST)

## What holding `palm` with weight w needs on pose s: the hand's goal rotation, the bend direction and wrist_at(R).
class Aim extends RefCounted:
	var goal: Basis; var plane: Vector3; var _from: Vector3; var _local: Vector3; var _palm: Dictionary; var _w: float; var _pin: String
	func _init(sk: Sk, s: Sk.State, side: String, palm: Dictionary, now: Dictionary, w: float, pin: String) -> void:
		var h: int = sk.index[side + "Hand"]; var inv := s.R[h].transposed(); var local_r: Basis = inv * now.R
		_local = inv * (now.pos - s.P[h]); _from = s.P[h]; _palm = palm; _w = w; _pin = pin
		goal = M.mat_from_quat(Q.slerp_q(M.quat_from_mat(s.R[h]), M.quat_from_mat(palm.R * local_r.transposed()), w)); plane = Own.bend_plane(sk, s, side)
	func wrist_at(r: Basis) -> Vector3:
		if _pin == "wrist": return _from
		var grip: Vector3 = _palm.pos - r * _local
		return grip if _pin == "palm" else _from + (grip - _from) * _w

## held = {w, palm, measure(s) -> palm frame, pole?, second?, pin?, comfort?}; k is "l" | "r" for diag.
static func hold_hand(sk: Sk, s: Sk.State, side: String, held: Dictionary, rest_bend: Vector3, diag: Dictionary, k: String) -> void:
	var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]; var h: int = sk.index[side + "Hand"]; var w: float = held.w; var miss := 0.0; var fold := 0.0; var need := {}; var swung := 0.0; var rig := L.rig_of(sk)
	if rig:
		var got := taken(rig, s, side, held.palm, held.measure.call(s), w, held.get("pin", "") if held.get("pin") else "", ITERATIONS, "ask", held.get("pole"), rest_bend, held.get("comfort", false)); miss = got[0]; fold = got[1]; need = {"twist": got[2], "flex": got[3], "dev": got[4]}; swung = got[5]
	else:
		var aim := Aim.new(sk, s, side, held.palm, held.measure.call(s), w, held.get("pin", "") if held.get("pin") else "")
		var arm := AO.swivel(sk, s, side, aim.goal, aim.wrist_at(aim.goal), aim.plane, rest_bend, {"toward": held.get("pole"), "w": w, "comfort": held.get("comfort", false)})
		for i in ITERATIONS:
			var at := aim.wrist_at(s.R[h] if i else aim.goal)
			fold = L.asked_fold(sk, s, side, at)
			miss = L.two_bone(sk, s, a, fa, h, at, arm.pole, rest_bend, "elbow")
			need = orient(sk, s, side, h, fa, aim.goal)
		swung = _swung(s, a, fa, h, aim.plane)
	var out := {"w": w, "miss": maxf(0.0, miss)}; out.merge(need); out.swivel = swung
	if fold > L.ELBOW_FOLD: out.fold = fold
	if held.get("second"): out.second = held.second
	diag["hold_" + k] = out
	diag["arm_miss_" + k] = float(diag.get("arm_miss_" + k, 0.0)) * (1.0 - w)

## The compiled part of a hand that takes palm frame `palm` from `now`: Aim, the elbow (kept in its plane, asked from the search, or to `pole`), then two_bone and
## orient `rounds` times. [miss, fold, twist, flex, dev, the elbow's swing]
static func taken(rig: Object, s: Sk.State, side: String, palm: Dictionary, now: Dictionary, w: float, pin: String, rounds: int, elbow: String, pole: Variant = null, rest_bend := AO.ELBOW_REST, comfort := false) -> PackedFloat64Array:
	var got: Array = rig.hold(s.P, s.R, L.SIDE[side], palm.pos, palm.R, now.pos, now.R, PackedFloat64Array([w, ["", "palm", "wrist"].find(pin), comfort, rounds, ["plane", "ask", "pole"].find(elbow)]), pole, rest_bend); s.P = got[0]; return got[1]

static func hold_landscape(sk: Sk, s: Sk.State, side: String, held: Dictionary) -> AO.Landscape:
	var aim := Aim.new(sk, s, side, held.palm, held.measure.call(s), held.w, "")
	return AO.Landscape.new(sk, s, side, aim.goal, aim.wrist_at(aim.goal), aim.plane, AO.ELBOW_REST, 0.0, held.get("comfort", false))

## The arm's cost of holding the palm frame on pose s (now: its palm frame there).
static func hold_cost(sk: Sk, s: Sk.State, side: String, palm: Dictionary, now: Dictionary, shoulder := false) -> float:
	var aim := Aim.new(sk, s, side, palm, now, 1.0, ""); return _cost_at(sk, s, side, V.rows(aim.goal), V.of(aim.wrist_at(aim.goal)), aim.plane, shoulder)

## The same for a hand that holds an object by `grip` (the object in the palm frame) and has it at `at` turned by q, both in 64 bits: a
## search over q compares costs that differ by a millionth near its best.
static func carry_cost(sk: Sk, s: Sk.State, side: String, grip: Dictionary, at: Array, q: Array, now: Dictionary, shoulder := false) -> float:
	var h: int = sk.index[side + "Hand"]; var inv := s.R[h].transposed(); var back: Basis = grip.R.transposed(); var c: Basis = back * (inv * now.R).transposed()
	var r := V.mat(q); return _cost_at(sk, s, side, V.mul(r, V.rows(c)), V.sub(at, V.apply(r, V.of(back * grip.pos + c * (inv * (now.pos - s.P[h]))))), bend_plane(sk, s, side), shoulder)

static func _cost_at(sk: Sk, s: Sk.State, side: String, goal: PackedFloat64Array, w: Array, plane: Vector3, shoulder: bool) -> float:
	var arm := AO.swivel(sk, s, side, goal, w, plane, AO.ELBOW_REST, {"margin": ROLL_MARGIN})
	var root := s.P[sk.index[side + "Arm"]]; var e := s.P[sk.index[side + "ForeArm"]]
	var fold := maxf(0.0, L.reach_at((e - root).length(), (s.P[sk.index[side + "Hand"]] - e).length(), L.ELBOW_FOLD) - V.ln(V.sub(w, V.of(root))))
	var cost: float = arm.cost
	if shoulder:
		var easy := AO.swivel(sk, s, side, goal, w, plane, AO.ELBOW_REST, {"comfort": true})
		cost = AO.comfort_price(easy.need) + AO.lift_price(easy.down) + _into_body(sk, s, side, V.of(root), easy.elbow64, w)
	return cost + REACH_PRICE * (AO.sq(arm.miss * 100.0) + AO.sq(fold * 100.0))

static func _into_body(sk: Sk, s: Sk.State, side: String, root: Array, e: Array, w: Array) -> float:
	var body := Body.body_for(sk)
	if body == null: return 0.0
	return BODY_PRICE * AO.sq(maxf(Body.segment_depth64(body, sk, s, sk.index[side + "Arm"], root, e), Body.segment_depth64(body, sk, s, sk.index[side + "ForeArm"], e, w)) * 100.0)

static func _swung(s: Sk.State, a: int, fa: int, h: int, plane: Vector3) -> float:
	var u := M.norm(s.P[h] - s.P[a]); var e := s.P[fa] - s.P[a]
	return M.angle(e - u * e.dot(u), plane - u * plane.dot(u))
