extends RefCounted
## The hand of a fit whose anchor takes a grasp holds the object by its socket: the palm frame comes from the socket, the roll and
## tilt from what the arm holds most easily. Ported from CozyClay 3.3.10 src/motion3/compiler/socket-grip.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Hold := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Sockets := preload("res://addons/godot_clay/motion3/sockets.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const ITER := 3
const ROLLS := 12
const TEMP := 0.05
const PULL := 0.3
const TILT := 40.0
const SLANT := 1.0
const STEADY := 0.3

## The Boltzmann-weighted mean of [value, cost] pairs: it moves smoothly between them.
static func _mean(all: Array) -> float:
	var low := INF; var sum := 0.0; var w := 0.0
	for x: Array in all: low = minf(low, x[1])
	for x: Array in all: var e := exp(-(x[1] - low) / STEADY); sum += x[0] * e; w += e
	return sum / w

## The Boltzmann-weighted circular mean of n angles under cost(th).
static func softmin(cost: Callable, n: int, temp: float) -> float:
	var all := PackedFloat64Array(); var low := INF; var x := 0.0; var y := 0.0
	for i in n: all.append(cost.call(TAU * i / n - PI)); low = minf(low, all[i])
	for i in n: var e := exp(-(all[i] - low) / temp); x += e * cos(TAU * i / n - PI); y += e * sin(TAU * i / n - PI)
	return atan2(y, x)

## True when anchor `name` takes a grasp.
static func grasp_anchor(spec: Dictionary, name: String) -> bool:
	var a: Variant = spec.get("anchors", {}).get(name); return a is Dictionary and a.get("kind") == "object" and (not not a.get("grasp"))

## True when the spec's own keys (not a skill's or a walk's) turn hand k's wrist.
static func own_wrist(spec: Dictionary, k: String) -> bool:
	for key: Dictionary in spec.get("keys", []):
		if (not key.get("src") or key.src.begins_with("keys[")) and (key.get("set", {}).has("wtwist_" + k) or key.get("set", {}).has("wflex_" + k)): return true
	return false

## True when a grasp fit of hand k is anchored on id, a part of it or a group holding it.
static func grasped_by(spec: Dictionary, scene: Dictionary, id: String, k: String) -> bool:
	var parts := Obj.parts_of(scene, id)
	for fit: Dictionary in spec.get("fits", []):
		if fit.side != k or not grasp_anchor(spec, fit.anchor): continue
		var at: String = spec.anchors[fit.anchor].object
		if at == id or at in parts or Obj.parts_of(scene, at).any(func(p: String) -> bool: return p in parts): return true
	return false

## The carry hand k holds at frame f by a socket, {id, grab, keyed}, or null.
static func socket_carry(m: Motion, k: String, f: int) -> Variant:
	var spec := m.spec
	if not spec.get("fits", []).any(func(fit: Dictionary) -> bool: return fit.side == k and grasp_anchor(spec, fit.anchor)): return null
	var own: Dictionary = spec.get("objects", {})
	for id: String in own: if own[id] is Dictionary and own[id].get("prop") and Obj.hand_of(m, id, f) == k and grasped_by(spec, m.scene, id, k): return {"id": id, "grab": Obj.span_of(m, own[id])[0], "keyed": (not not own[id].get("keys"))}
	return null

## Turns the hand of fit on = {fit, w} into its anchor's socket grasp; effector(s) is the fit's point on a pose, implicit {w, type} the
## socket and grasp of a fit without one.
static func socket_hand(m: Motion, s: Sk.State, side: String, k: String, c: Dictionary, diag: Dictionary, on: Dictionary, effector: Callable, implicit: Variant, f: int) -> void:
	var sk := m.sk; var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]; var h: int = sk.index[side + "Hand"]; var plain := s.R[fa]; var name: String = on.fit.anchor; var yaw: float = c.get("yaw", 0.0)
	var w: Dictionary = implicit.w if implicit != null else Anchors.anchor_socket(m, name, s, diag, c, k); var point: Vector3 = effector.call(s); var fwd := M.norm(s.P[h] - s.P[fa])
	# a support hold's arm is placed as a flat palm's; its fingers turn down the face after
	var type: String = implicit.type if implicit != null else m.spec.anchors[name].grasp; var base := Sockets.socket_palm(side, w, "palm" if type == "support" else type, fwd, yaw)
	var measure := func(st: Sk.State) -> Dictionary: return {"pos": effector.call(st), "R": L.palm_axes(sk, st, side)}
	var now: Dictionary = measure.call(s); var rig := L.rig_of(sk)
	var tilts: bool = w.axis != null and type != "palm"; var planned := _planned_grasp(m, name, k, f, func() -> Dictionary: return easiest(sk, s, side, point, now, base, tilts and w.from == null, tilts)); var r: Basis = planned.R; var need := {"twist": 0.0, "flex": 0.0, "dev": 0.0}
	if rig and type != "support": var got := Hold.taken(rig, s, side, {"pos": point, "R": r}, now, on.w, "palm", ITER, "ask"); _told(diag, k, on, {"twist": got[2], "flex": got[3], "dev": got[4]}, planned, plain, s.R[h]); return
	var aim := Hold.Aim.new(sk, s, side, {"pos": point, "R": r}, now, on.w, "palm")
	var arm := AO.swivel(sk, s, side, aim.goal, aim.wrist_at(aim.goal), aim.plane, AO.ELBOW_REST, {"w": on.w})
	if type == "support":
		L.two_bone(sk, s, a, fa, h, aim.wrist_at(aim.goal), arm.pole, AO.ELBOW_REST, "elbow")
		r = _toward_down(sk, s, side, Sockets.socket_palm(side, w, type, fwd, yaw), point, measure)
		aim = Hold.Aim.new(sk, s, side, {"pos": point, "R": r}, measure.call(s), on.w, "palm")
	for i in ITER:
		L.two_bone(sk, s, a, fa, h, aim.wrist_at(s.R[h] if i else aim.goal), arm.pole, AO.ELBOW_REST, "elbow")
		need = Hold.orient(sk, s, side, h, fa, aim.goal)
	_told(diag, k, on, need, planned, plain, s.R[h])

## The palm frame {R, roll, tilt} about `base` with the grasp at `point`: free to roll about its axis, the roll the arm holds most easily, pulled toward the
## fingers on the forearm's line; then an oblique tilt.
static func easiest(sk: Sk, s: Sk.State, side: String, point: Vector3, now: Dictionary, base: Basis, rolls: bool, tilts: bool) -> Dictionary:
	var rig := L.rig_of(sk)
	if rig: var got: Array = rig.pick(s.P, s.R, L.SIDE[side], point, now.pos, now.R, base, rolls, tilts); return {"R": got[0], "roll": got[1], "tilt": got[2]}
	var strain := func(r: Basis) -> float: var t := Hold.Aim.new(sk, s, side, {"pos": point, "R": r}, now, 1.0, "palm"); return AO.swivel(sk, s, side, t.goal, t.wrist_at(t.goal), t.plane, AO.ELBOW_REST).cost
	var turned := func(th: float) -> Basis: return M.axis_rot(base.y, rad_to_deg(th)) * base
	var roll := softmin(func(th: float) -> float: return strain.call(turned.call(th)) + PULL * (1.0 - cos(th)), ROLLS, TEMP) if rolls else 0.0; var rolled: Basis = turned.call(roll); var tilt := 0.0
	if tilts: tilt = _mean([-TILT, -TILT / 2.0, 0.0, TILT / 2.0, TILT].map(func(x: float) -> Array: return [x, strain.call(M.axis_rot(rolled.z, x) * rolled) + SLANT * (x / TILT) * (x / TILT)]))
	return {"R": M.axis_rot(rolled.z, tilt) * rolled, "roll": roll, "tilt": tilt}

static func _told(diag: Dictionary, k: String, on: Dictionary, need: Dictionary, planned: Dictionary, plain: Basis, hand: Basis) -> void:
	diag["grip_" + k] = {"w": on.w, "socket": true, "twist": need.twist, "flex": need.flex, "dev": need.dev, "roll": rad_to_deg(planned.roll), "tilt": planned.tilt}
	diag["socket_" + k] = {"rel": plain.transposed() * hand}

## A support hold's palm frame r with its fingers turned from the forearm's line toward straight down as far as the wrist turns comfortably.
static func _toward_down(sk: Sk, s: Sk.State, side: String, r: Basis, point: Vector3, measure: Callable) -> Basis:
	var h: int = sk.index[side + "Hand"]; var fa: int = sk.index[side + "ForeArm"]; var n := r.z; var ax_t := M.norm(s.P[h] - s.P[fa]); var fv := ax_t - n * ax_t.dot(n)
	if fv.length() < 1e-6 or fv.cross(r.x).length() < 1e-6: return r
	var fp := M.norm(fv); var full := M.angle(fp, r.x); var axis := M.norm(fv.cross(r.x)); var now: Dictionary = measure.call(s)
	var frame := func(deg: float) -> Basis: var d := M.norm(M.axis_rot(axis, deg) * fp); return Basis(d, n.cross(d), n)
	var neutral := s.R[fa] * (sk.rest_world_rot[fa].transposed() * sk.rest_world_rot[h]); var l := neutral * (s.R[h].transposed() * L.palm_axes(sk, s, side).y)
	var ok := func(deg: float) -> bool:
		var need := AO.wrist_need(neutral, Hold.Aim.new(sk, s, side, {"pos": point, "R": frame.call(deg)}, now, 1.0, "palm").goal, ax_t, l)
		return need.dev >= AO.WRIST_COMFORT.dev[0] and need.dev <= AO.WRIST_COMFORT.dev[1] and need.flex >= AO.WRIST_LIMITS.flex[0] and need.flex <= AO.WRIST_LIMITS.flex[1] and need.twist >= AO.WRIST_LIMITS.twist[0] and need.twist <= AO.WRIST_LIMITS.twist[1]
	if ok.call(full): return r
	var lo := 0.0; var hi := full
	for i in 10:
		var mid := (lo + hi) / 2.0
		if ok.call(mid): lo = mid
		else: hi = mid
	return frame.call(lo)

## The grasp a reach turns the hand into, chosen once on the reach's first full-weight frame and kept on the approach to it (per bake).
static func _planned_grasp(m: Motion, name: String, k: String, f: int, pick: Callable) -> Dictionary:
	var ch := "w_%s_%s" % [name, k]; var a := f; var plans: Dictionary = m.bake.get_or_add("grasp_plans", {})
	while a > 0 and Ch.num_at(m.baked, ch, a - 1) > 1e-3: a -= 1
	var g := a; var key := "%s:%d" % [ch, a]
	while g < m.frame_count - 1 and Ch.num_at(m.baked, ch, g) < 0.999 and Ch.num_at(m.baked, ch, g + 1) > 1e-3: g += 1
	# from the grasp on, the hand follows what it holds
	if f >= g:
		var plan: Dictionary = pick.call()
		if f == g: plans[key] = plan
		return plan
	if not plans.has(key): plans[key] = null; plain_or_solved(m, g)
	return plans[key] if plans[key] != null else pick.call()

## Frame f without the object keys when some carry has them, else as solved.
static func plain_or_solved(m: Motion, f: int) -> Dictionary: return m.hold.plain_frame(m, f) if m.hold else Obj.frame_at(m, f)

## The hand of a socket carry after its grab keeps the grab frame's wrist turn against the forearm, read once per bake.
static func keep_socket_turn(m: Motion, s: Sk.State, side: String, k: String, grab: int) -> void:
	var turns: Dictionary = m.bake.get_or_add("socket_turns", {}); var key := "%s:%d" % [k, grab]
	if not turns.has(key):
		turns[key] = null
		var at: Variant = plain_or_solved(m, grab).diag.get("socket_" + k); turns[key] = at.rel if at != null else null
	if turns[key] == null: return
	var fa: int = m.sk.index[side + "ForeArm"]
	Hold.orient(m.sk, s, side, m.sk.index[side + "Hand"], fa, s.R[fa] * turns[key])
