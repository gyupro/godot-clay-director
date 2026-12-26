extends RefCounted
## The hand a fit puts on a scene body takes a grip on it: the fingers stay on the forearm's line, the hand rolls to the body's long
## axis or to the comfortable thumb. Ported from CozyClay 3.3.10 src/motion3/compiler/grip.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Hold := preload("res://addons/godot_clay/motion3/compiler/hold.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Socket := preload("res://addons/godot_clay/motion3/compiler/socket_grip.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const NEAR := 0.06
const UPRIGHT := 0.8
const ALIGN := 0.3
const PREFER := 30.0
const ITER := 2

static func _flat(v: Vector3, n: Vector3) -> Vector3: return v - n * v.dot(n)

## The fit of side k whose weight is on most, {fit, w: its weight times the arm's IK weight}, or null.
static func _active_fit(spec: Dictionary, c: Dictionary, k: String) -> Variant:
	var best: Variant = null; var most := 0.0
	for fit: Dictionary in spec.get("fits", []):
		var w: float = c.get("w_%s_%s" % [fit.anchor, fit.side], 0.0); var turn: Variant = fit.get("orient")
		if fit.side == k and not (turn is bool and turn == false) and w > 1e-4 and w > most: best = fit; most = w
	return null if best == null else {"fit": best, "w": most * clampf(c.get("armw_" + k, 0.0), 0.0, 1.0)}

## The fit's effector point on pose s, or null for a prop the spec does not have.
static func effector_at(sk: Sk, spec: Dictionary, s: Sk.State, side: String, eff: Dictionary) -> Variant:
	if eff.get("prop"):
		var prop: Variant = spec.get("props", {}).get(eff.prop)
		if prop == null: return null
		var o := Carried.mean_of(s.P, sk, prop.origin); var p: Variant = prop.get("points", {}).get(eff.point) if eff.point != "origin" else null
		return o + L.palm_axes(sk, s, side) * M.v3(p) if p != null else o
	return Carried.mean_of(s.P, sk, eff.get("joints", [side + "HandIndex2", side + "HandMiddle2"]))

## The carry over body id (its own or a group's), {key, side}, or null.
static func _carry_of(m: Motion, id: String) -> Variant:
	var own: Dictionary = m.spec.get("objects", {})
	if own.is_empty(): return null
	for k: String in [id] + m.scene.objects.get(id, {}).get("ancestors", []): if own.get(k) is Dictionary and own[k].get("prop"): return {"key": k, "side": m.spec.get("props", {}).get(own[k].prop, {}).get("hand")}
	return null

## The frame to read a keyed carry's body at when hand k takes the grip on it although it carries it (up to its first key), or -1.
static func _own_grip(m: Motion, key: String, k: String, f: int) -> int:
	var o: Variant = m.spec.get("objects", {}).get(key); var e: Variant = m.scene.objects.get(key)
	if m.hold == null or not (o is Dictionary and o.get("prop") and o.get("keys")) or m.spec.get("props", {}).get(o.prop, {}).get("hand") != k or not o.has("grab") or o.has("at") or o.has("along") or (e != null and e.thin >= 0): return -1
	var grab := Obj.span_of(m, o)[0]
	return mini(f, grab - 1) if grab >= 1 and f <= maxi(grab, m.hold.first_key(m, key) - 1) else -1

## The body box the grip is on: the anchor's object (its nearest part) or the nearest body within NEAR m; null when none.
static func _body_at(m: Motion, f: int, k: String, p: Vector3, anchor: Variant, now: Dictionary) -> Variant:
	var named: bool = anchor is Dictionary and anchor.get("kind") == "object"; var best: Variant = null; var least := INF
	for id: String in Obj.parts_of(m.scene, anchor.object) if named else m.scene.objects.keys():
		var carry: Variant = _carry_of(m, id); var own := _own_grip(m, carry.key, k, f) if carry != null else -1
		var pose: Variant = Obj.object_pose_at(m, id, own, null) if own >= 0 else Obj.object_pose_at(m, id, f, now)
		if pose == null: pose = m.scene.objects[id]
		var box := {"pos": pose.pos, "R": pose.R, "half": m.scene.objects[id].half, "id": id}; var d := G.sd_box(p, box)
		if d < least: best = box; least = d
	if best == null: return null
	# a body this hand carries keeps the carry's own grip
	var carry: Variant = _carry_of(m, best.id)
	if carry != null and carry.side == k and _own_grip(m, carry.key, k, f) < 0: return null
	return best if named or least <= NEAR else null

## The hand's palm frame for the grip: fingers along d, the knuckle line on the body's axis or toward the comfortable thumb.
static func _grip_frame(side: String, d: Vector3, now: Vector3, yaw: float, axis: Variant) -> Basis:
	var medial := M.ry(yaw) * Vector3(1.0 if side == "Right" else -1.0, 0, 0); var vy := absf(d.y); var thumb := _flat(Vector3(0, 1.0 - vy, 0) + medial * vy, d)
	var want := M.norm(thumb if thumb.length() > 1e-3 else _flat(medial, d)); var across: Vector3 = _flat(axis, d) if axis != null else Vector3.ZERO
	if across.length() <= ALIGN: return Basis(d, want, d.cross(want))
	var turn := func(l: Vector3) -> float: return rad_to_deg(acos(clampf(l.dot(now), -1.0, 1.0))) - (PREFER if l.dot(want) > 0 else 0.0)
	var a := M.norm(across); var l := a if turn.call(a) <= turn.call(-a) else -a
	return Basis(d, l, d.cross(l))

## Frame turned about its own d so the forearm's whole twist (from `twist` now) stays within the comfortable range.
static func _comfortable(frame: Basis, now: Vector3, twist: float) -> Basis:
	var d := frame.x; var want := rad_to_deg(atan2(now.cross(frame.y).dot(d), now.dot(frame.y))); var got := clampf(twist + want, AO.WRIST_COMFORT.twist[0], AO.WRIST_COMFORT.twist[1]) - twist
	if absf(got - want) < 1e-6: return frame
	var r := M.axis_rot(d, got) * now
	return Basis(d, r, d.cross(r))

## Turns the hand of a fit onto the body under its anchor; diag.grip_<k> says what the wrist needed.
static func grip_hand(m: Motion, s: Sk.State, side: String, k: String, c: Dictionary, f: int, diag: Dictionary) -> void:
	var sk := m.sk; var on: Variant = _active_fit(m.spec, c, k); var carry: Variant = Socket.socket_carry(m, k, f); var grasp: bool = on != null and on.w >= 1e-3 and Socket.grasp_anchor(m.spec, on.fit.anchor)
	# a wrist the spec turns on this frame is its own; a hand that takes a grasp yields only to the spec's own wrist keys
	if Socket.own_wrist(m.spec, k) if carry != null or grasp else absf(c.get("wtwist_" + k, 0.0)) > 1e-3 or absf(c.get("wflex_" + k, 0.0)) > 1e-3: return
	if carry != null and f > carry.grab:
		if not carry.keyed: Socket.keep_socket_turn(m, s, side, k, carry.grab)
		return
	if on == null or on.w < 1e-3: return
	var eff: Dictionary = on.fit.get("effector", {}); var effector := func(st: Sk.State) -> Variant: return effector_at(sk, m.spec, st, side, eff)
	if grasp: Socket.socket_hand(m, s, side, k, c, diag, on, effector, null, f); return
	# a hand that carries something on this frame holds that, whatever its fit's anchor
	var own: Dictionary = m.spec.get("objects", {})
	for id: String in own: if own[id] is Dictionary and own[id].get("prop") and Obj.hand_of(m, id, f) == k and _own_grip(m, id, k, f) < 0: return
	var anchor: Variant = m.spec.get("anchors", {}).get(on.fit.anchor)
	if anchor is Dictionary and anchor.get("kind") == "prop": return
	var p := Anchors.resolve_anchor(m, on.fit.anchor, s, diag, c, k) + Carried.opt_vec(on.fit, "offset")
	var box: Variant = _body_at(m, f, k, p, anchor, {"s": s, "diag": diag, "c": c}); var at: Variant = effector.call(s) if box != null else null
	if at == null: return
	var a: int = sk.index[side + "Arm"]; var fa: int = sk.index[side + "ForeArm"]; var h: int = sk.index[side + "Hand"]; var long: int = m.scene.objects[box.id].thin; var axis: Variant = null
	if long >= 0: axis = (box.R as Basis)[long]
	# an upright thin body that nothing carries is held from the side, as a power grasp holds it
	if axis != null and absf(axis.y) > UPRIGHT and _carry_of(m, box.id) == null:
		Socket.socket_hand(m, s, side, k, c, diag, on, effector, {"w": {"p": p, "axis": axis, "from": null, "thumb": null}, "type": "power"}, f); return
	var ax := L.palm_axes(sk, s, side); var roll := M.norm(_flat(ax.y, ax.x)); var neutral := s.R[fa] * (sk.rest_world_rot[fa].transposed() * sk.rest_world_rot[h])
	var twist: float = AO.wrist_need(neutral, s.R[h], M.norm(s.P[h] - s.P[fa]), neutral * (s.R[h].transposed() * ax.y)).twist
	var palm := {"pos": at, "R": _comfortable(_grip_frame(side, ax.x, roll, c.get("yaw", 0.0), axis), roll, twist)}
	var rig := L.rig_of(sk); var need := {}
	if rig: var got := Hold.taken(rig, s, side, palm, {"pos": at, "R": ax}, on.w, "palm", ITER, "plane"); diag["grip_" + k] = {"w": on.w, "twist": got[2], "flex": got[3], "dev": got[4]}; return
	var aim := Hold.Aim.new(sk, s, side, palm, {"pos": at, "R": ax}, on.w, "palm")
	for i in ITER:
		# the elbow keeps the plane the arm had, the fingers' point goes back where the fit put it
		L.two_bone(sk, s, a, fa, h, aim.wrist_at(s.R[h] if i else aim.goal), aim.plane, AO.ELBOW_REST, "elbow")
		need = Hold.orient(sk, s, side, h, fa, aim.goal)
	diag["grip_" + k] = {"w": on.w, "twist": need.twist, "flex": need.flex, "dev": need.dev}
