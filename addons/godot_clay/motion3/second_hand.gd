extends RefCounted
## The second hand on a held object: a left hand anchored to the prop the right hand holds takes the mirrored grip, turned about the
## object's axis to the roll its arm holds most easily. Ported from CozyClay 3.3.10 src/motion3/second-hand.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Hold := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const Socket := preload("res://addons/godot_clay/motion3/compiler/socket_grip.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Own := preload("res://addons/godot_clay/motion3/second_hand.gd")
const ROLLS := 36
const TEMP := 0.05
const PULL := 0.3
const EASY := 3.0
const SLACK := 10.0
const POLES := 36
const CLEAR := 1.0
const DEEP := 100.0

static func _palm(sk: Sk, s: Sk.State, side: String) -> Dictionary:
	return {"pos": (s.P[sk.index[side + "HandIndex2"]] + s.P[sk.index[side + "HandMiddle2"]]) * 0.5, "R": L.palm_axes(sk, s, side)}

## The grip on carry `id` at one frame; `roll` radians about the axis. Rolls and elbows are priced in 64 bits: the plan over the frames
## (hold_plan.gd) reads slopes and bends of these costs over 0.03 rad.
class Grip extends RefCounted:
	var id: String; var weight: float; var pin: String; var at: Vector3; var sk: Sk; var s: Sk.State
	var _axis: Vector3; var _base: Basis; var _inv: PackedFloat64Array; var _palm: Array; var _wrist: Array; var _knuckle: Array; var _plane: Vector3; var _skin: Body.Body; var _torso := []; var _r := {}; var _arms := {}

	func _turn(r: float) -> PackedFloat64Array: return V.mul(V.mat(V.axis_quat(V.norm(V.of(_axis)), rad_to_deg(r))), V.rows(_base))
	func rolled(r: float) -> Basis: return M.axis_rot(_axis, rad_to_deg(r)) * _base
	func _hand(r: float) -> PackedFloat64Array: return V.mul(_turn(r), _inv)
	## The end of the hand that moves: the palm with the wrist pinned, the wrist with the palm pinned.
	func _point(r: float) -> Array: var p := V.apply(_hand(r), _palm); return V.add(_wrist, p) if pin == "wrist" else V.sub(V.of(at), p)
	func point(r: float) -> Vector3: return V.to(_point(r))

	## How deep segment a-b of a part goes into the body (m), on the fitted skin or the torso capsules.
	func _into(a: Array, b: Array, part: String, bone: int) -> float:
		if _skin: return Body.segment_depth64(_skin, sk, s, bone, a, b)
		var deep := 0.0
		for c: Array in _torso: deep = maxf(deep, _r[part] + c[2] - V.seg_seg(a, b, c[0], c[1]))
		return deep

	## {pv, elbow, cost} of arm a for the elbow th radians about the shoulder-wrist axis, the torso price in.
	func arm_at(a: Dictionary, th: float) -> Dictionary:
		var q: Dictionary = a.land.at(th); var e: Array = a.land.elbow64(th)
		q.cost += CLEAR * (AO.sq(100.0 * _into(V.of(s.P[sk.index.LeftArm]), e, "uarm_l", sk.index.LeftArm)) + AO.sq(100.0 * _into(e, a.w, "farm_l", sk.index.LeftForeArm))); return q

	## The left arm holding the grip at roll r: {land, w: the wrist, best: its cheapest elbow, pole, cost}.
	func arm(r: float) -> Dictionary:
		if _arms.has(r): return _arms[r]
		var w := _wrist if pin == "wrist" else _point(r); var turn := _hand(r); var a := {"w": w, "land": AO.Landscape.new(sk, s, "Left", turn, w, _plane, AO.ELBOW_REST)}
		# the torso price only adds, so the poles are read from the cheapest swivel up until no cheaper one can follow
		var order := []; var least := INF; var pick := 0
		for i in POLES: order.append([a.land.cost(TAU * i / POLES - PI), i])
		order.sort()
		for o: Array in order:
			if o[0] > least: break
			var v: float = arm_at(a, TAU * o[1] / POLES - PI).cost
			if v < least or (v == least and o[1] < pick): least = v; pick = o[1]
		a.best = TAU * pick / POLES - PI; a.pole = a.land.at(a.best).pv
		var k := V.add(w, V.apply(turn, _knuckle)); var deep := _into(w, k, "hand_l", sk.index.LeftHand); var past := maxf(0.0, deep - Checks.LIMITS.body)
		var over := maxf(0.0, 2.0 * _r.hand_l - V.seg_seg(w, k, V.of(s.P[sk.index.RightHand]), V.of(s.P[sk.index.RightHandMiddle3])) - Checks.LIMITS.hands)
		a.cost = least + CLEAR * (AO.sq(100.0 * deep) + AO.sq(100.0 * a.land.miss)) + DEEP * (AO.sq(100.0 * past) + AO.sq(100.0 * over))
		_arms[r] = a
		return a
	func cost(r: float) -> float: return arm(r).cost + PULL * (1.0 - cos(r))
	func softmin() -> float: return Socket.softmin(cost, ROLLS, TEMP)
	func measure(s2: Sk.State) -> Dictionary: return Own._palm(sk, s2, "Left")

## The left hand's grip on carry id at this frame, or null when it is not anchored to its prop. s: the pose with the holding hand done.
static func second_grip(sk: Sk, spec: Dictionary, id: String, s: Sk.State, c: Dictionary, axis: Vector3) -> Grip:
	var prop: String = spec.objects[id].prop; var anchors: Dictionary = spec.get("anchors", {}); var weight := 0.0
	if spec.props[prop].hand != "r": return null
	for name: String in anchors: if anchors[name].get("kind") == "prop" and anchors[name].prop == prop: weight += maxf(0.0, c.get("w_%s_l" % name, 0.0))
	if not weight > 1e-4: return null
	# the mirror of the holding palm frame across the plane of the axis and the holding fingers
	var r: Basis = _palm(sk, s, "Right").R; var p := M.norm(axis.cross(r.x - axis * r.x.dot(axis))); var mirror := func(v: Vector3) -> Vector3: return v - p * (2.0 * v.dot(p))
	var g := Grip.new(); var left := _palm(sk, s, "Left"); var h: int = sk.index.LeftHand; var inv := s.R[h].transposed()
	g.id = id; g.weight = weight; g.sk = sk; g.s = s; g._axis = axis; g._base = Basis(mirror.call(r.x), mirror.call(r.y), -mirror.call(r.z)); g.at = left.pos; g._wrist = V.of(s.P[h])
	g._inv = V.rows((inv * left.R).transposed()); g._palm = V.of(inv * (left.pos - s.P[h])); g._knuckle = V.of(inv * (s.P[sk.index.LeftHandMiddle3] - s.P[h])); g._plane = Hold.bend_plane(sk, s, "Left"); g.pin = "wrist"
	# with a fit the palm stays where the fit put it, else the wrist stays on the anchor
	for x: Dictionary in spec.get("fits", []): if x.side == "l" and anchors.get(x.anchor, {}).get("kind") == "prop" and anchors[x.anchor].prop == prop and c.get("w_%s_l" % x.anchor, 0.0) > 1e-4: g.pin = "palm"
	var fix: Variant = spec.get("fix"); var self_on: Variant = fix.get("self") if fix is Dictionary else null
	g._skin = null if (fix is bool and fix == false) or (self_on is bool and self_on == false) else Body.body_for(sk)
	for cap: Array in G.capsules_for(sk):
		g._r[cap[0]] = cap[3]
		if cap[0].begins_with("torso"): g._torso.append([V.of(s.P[sk.index[cap[1]]]), V.of(s.P[sk.index[cap[2]]]), cap[3]])
	return g

## How much of a grip at `roll` the arm can take: 1 while its cost is under EASY, fading by SLACK past it.
static func grip_gate(grip: Grip, roll: float) -> float: return exp(-maxf(0.0, grip.cost(roll) - EASY) / SLACK)

## The hold (hold.gd) of a grip at `roll` with the elbow toward `pole`, w the keys' lead weight.
## The lambda keeps the grip alive: a Callable of its method would not.
static func second_hold(grip: Grip, w: float, roll: float, gate: float, pole: Vector3) -> Dictionary:
	return {"w": w * minf(1.0, grip.weight) * gate, "second": grip.id, "pin": grip.pin, "pole": pole, "palm": {"pos": grip.at, "R": grip.rolled(roll)}, "measure": func(s2: Sk.State) -> Dictionary: return grip.measure(s2)}
