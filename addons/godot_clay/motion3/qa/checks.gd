extends RefCounted
## General motion checks of every take: scene collisions, the ground, IK reach, planted feet that slide, bone length, one-frame pops,
## knees and elbows, self contact and the head. Ported from CozyClay 3.3.10 src/motion3/qa/checks.js (AGPL-3.0-or-later).

const Native := preload("res://addons/godot_clay/native/native.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const Foot := preload("res://addons/godot_clay/motion3/qa/foot_checks.gd")
const Finger := preload("res://addons/godot_clay/motion3/qa/finger_collide.gd")
const Contact := preload("res://addons/godot_clay/motion3/qa/contact_checks.gd")
const Body := preload("res://addons/godot_clay/motion3/qa/body_checks.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const LIMITS := {"allow": 0.005, "groundAllow": 0.01, "reach": 0.01, "slide": 0.0015, "plantH": 0.012, "speedCore": 0.04, "speedLimb": 0.16, "accCore": 0.015, "accLimb": 0.05,
	"flip": 60.0, "knee": 150.0, "headAllow": 0.003, "self": 0.0, "body": 0.005, "skin": 0.015, "hands": 0.01, "object": 0.005, "grab": 0.03, "balance": 0.08}
const FLIP_BEND := 20.0           # a bend plane is read only this far from straight and from folded flat
const SWEEP_BEFORE := 4
const STOP_TOL := 0.01
const KNEE_BACK := -0.5
const SWING_MIN := -0.9

## LIMITS with the spec's own (checks.limits) over them.
static func limits_of(checks: Variant) -> Dictionary:
	var out := LIMITS.duplicate()
	if checks is Dictionary: out.merge(checks.get("limits", {}), true)
	return out

## The front of leg `side`'s knee (unit, across `toward`): the pelvis's forward swung with the leg from its rest direction to `toward`.
## ZERO for a leg close to straight up the pelvis.
static func knee_front(sk: Sk, s: Sk.State, side: String, toward: Vector3) -> Vector3:
	var x := sk.index; var u := M.norm(L.carried(sk, s, x.Hips, M.norm(sk.rest_world_pos[x[side + "Leg"]] - sk.rest_world_pos[x[side + "UpLeg"]]))); var v := M.norm(toward); var c := u.dot(v)
	if c < SWING_MIN: return Vector3.ZERO
	var fw := L.carried(sk, s, x.Hips, Vector3(0, 0, 1)); var w := u.cross(v); var front := fw * c + w.cross(fw) + w * (w.dot(fw) / (1.0 + c))
	return M.norm(front - v * front.dot(v))

## KNEE (bends backward): the hinge points to the pelvis's right and the bend is more than 120 degrees from the knee's front.
static func _knee_back(sk: Sk, s: Sk.State, side: String, bend: float) -> bool:
	var x := sk.index; var th := s.P[x[side + "UpLeg"]]; var kn := s.P[x[side + "Leg"]]; var an := s.P[x[side + "Foot"]]; var thigh := kn - th
	if bend <= 3 or M.norm(thigh.cross(an - kn)).dot(L.carried(sk, s, x.Hips, Vector3.RIGHT)) >= KNEE_BACK: return false
	var front := knee_front(sk, s, side, thigh); var mid := kn - (th + an) * 0.5; var v := M.norm(thigh)
	return front == Vector3.ZERO or M.norm(mid - v * mid.dot(v)).dot(front) < KNEE_BACK

## The depth checks.allow lets `part` go into `obj`, or null.
static func allowance(allow: Variant, part: String, obj: String) -> Variant:
	if allow is Array: for a: Dictionary in allow:
		var on: String = a.get("object", "")
		if part.begins_with(a.part) and (on == obj or (on.ends_with("*") and obj.begins_with(on.left(-1)))): return float(a.depth)
	return null

## What the world says of the body at index f: COLLIDE, GROUND and REACH. spheres: ground.gd's bodies there.
static func world_checks(sk: Sk, frame: Dictionary, f: int, spheres: Array, limits: Dictionary, allow: Variant, push: Callable, packed := PackedVector3Array()) -> void:
	var core := Native.core() if spheres.size() else null; if core and packed.is_empty(): packed = Ground.pack(spheres)
	var s: Sk.State = frame.s; var x := sk.index; var allowed := func(part: String, id: String) -> Variant: return allowance(allow, part, id)
	if core:
		var caps := G.capsules_for(sk); var flat := G.flat_capsules(sk); var least: float = limits.allow
		if allow is Array: for a: Dictionary in allow: least = minf(least, a.depth)
		var rows: PackedFloat64Array = core.capsules_in(s.P, flat[0], flat[1], packed, least)
		for at in range(0, rows.size(), 4):
			var c: Array = caps[int(rows[at])]; var id: String = spheres[int(rows[at + 1])].id; var own: Variant = allowance(allow, c[0], id); var most: float = own if own != null else limits.allow
			if rows[at + 2] > most and c[3] - rows[at + 3] > most: push.call("COLLIDE", "%s x %s" % [c[0], id], f, c[3] - rows[at + 3], most)
	elif spheres.size(): for c: Array in G.capsules_for(sk):
		var a := s.P[x[c[1]]]; var b := s.P[x[c[2]]]; var mid := (a + b) * 0.5; var reach: float = c[3] + (b - a).length() / 2.0
		for o: Dictionary in spheres:
			var own: Variant = allowance(allow, c[0], o.id); var most: float = own if own != null else limits.allow
			if reach - ((mid - o.c).length() - o.r) <= most: continue
			var near := INF
			for p in G.seg_points(a, b): near = minf(near, G.sd_box(p, o.box))
			if c[3] - near > most: push.call("COLLIDE", "%s x %s" % [c[0], o.id], f, c[3] - near, most)
	Foot.foot_checks(sk, s, f, spheres, limits, allowed, push, packed)
	Finger.finger_collide(sk, s, f, spheres, limits, allowed, push, packed)
	for side: String in ["Left", "Right"]:
		var sp := G.sole_points(sk, s, side); var low := minf(sp.heel.y, minf(sp.ball.y, sp.tip.y))
		if low < -limits.groundAllow: push.call("GROUND", side + " sole below floor", f, -low, limits.groundAllow)
	for at: Array in Floor.floor_parts(sk, s, limits.groundAllow): push.call("GROUND", at[0] + " below floor", f, at[1], limits.groundAllow)
	for k: String in frame.diag: if (k.ends_with("miss_l") or k.ends_with("miss_r")) and frame.diag[k] > limits.reach: push.call("REACH", k, f, frame.diag[k], limits.reach)

## The issues of every general check; frames are indexes of m.frames.
static func general_checks(m: Motion, checks := {}) -> Array:
	var sk := m.sk; var x := sk.index; var n := m.frames.size(); var limits := limits_of(checks); var issues := []; var push := Sev.pusher(issues); var allow: Variant = checks.get("allow"); var mouth: Array = checks.get("mouthPoints", [])
	var LEGS := ["LeftLeg", "LeftFoot", "RightLeg", "RightFoot", "LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg"]; var near := G.seg_dists(sk, m.frames, LEGS); var folds := G.bends(sk, m.frames, ["LeftUpLeg", "LeftLeg", "LeftFoot", "LeftArm", "LeftForeArm", "LeftHand", "RightUpLeg", "RightLeg", "RightFoot", "RightArm", "RightForeArm", "RightHand"])
	var shins := G.leg_gap(sk, "shins touch"); var thighs := G.leg_gap(sk, "thighs overlap")
	for f in n:
		var s: Sk.State = m.frames[f].s; var p := s.P
		world_checks(sk, m.frames[f], f, Ground.spheres(m, f), limits, allow, push, Ground.packed(m, f))
		# hands and held props stay out of the head
		for side: String in ["Left", "Right"]: for in_head in G.head_depths(sk, s, p[x[side + "Hand"]], p[x[side + "HandMiddle3"]], 5):
			var d := in_head + 0.022; if d > limits.headAllow: push.call("FACE", ("hand_l" if side == "Left" else "hand_r") + " into head", f, d, limits.headAllow)
		for q: Array in Contact.prop_points(m.frames[f].diag):
			var d := G.head_depth(sk, s, q[2]) + 0.004; if d > limits.headAllow and not "%s.%s" % [q[0], q[1]] in mouth: push.call("FACE", "prop_%s into head" % q[0], f, d, limits.headAllow)
		if near[f * 2] < shins + limits.self: push.call("SELF", "shins touch", f, shins, shins)
		if near[f * 2 + 1] < thighs + limits.self: push.call("SELF", "thighs overlap", f, thighs, thighs)
		for i in 2:
			var side: String = ["Left", "Right"][i]; var bend := folds[f * 4 + i * 2]; var fold := folds[f * 4 + i * 2 + 1]
			if _knee_back(sk, s, side, bend): push.call("KNEE", side + " knee bends backward", f, bend, 0.0)
			# past its stop a limb is in itself; the solver sits on the stop to rounding
			if bend > L.KNEE_STOP + STOP_TOL: push.call("KNEE", "%s knee folds %.0fdeg" % [side, bend], f, bend, L.KNEE_STOP)
			if fold > L.ELBOW_STOP + STOP_TOL: push.call("ELBOW", "%s elbow folds %.0fdeg" % [side, fold], f, fold, L.ELBOW_STOP)
	var allowed := func(part: String, into: String) -> Variant: return allowance(allow, part, into)
	Contact.contact_checks(m, limits, push, allowed)
	Body.body_checks(m, limits, push, allowed)
	for side: String in ["Left", "Right"]:
		var a: Dictionary
		for f in n:
			var b := Ground.ground_sole(m, f, side)
			if f: for key: String in ["heel", "ball"]:
				var d: Vector3 = b[key] - a[key]; var move := Vector2(d.x, d.z).length()
				if b[key].y < limits.plantH and a[key].y < limits.plantH and absf(d.y) < 0.0005 and move > limits.slide: push.call("SLIDE", "%s %s slides" % [side, key], f, move, limits.slide)
			a = b
	var core := Native.core(); var drifts := PackedFloat64Array()
	if core: drifts = core.stretch(G.places(m.frames), sk.parent.slice(0, sk.names.size()), sk.rest_world_pos)
	for j in sk.names.size():
		var up := sk.parent[j]; var drift := drifts[j] if drifts.size() else 0.0
		if up < 0: continue
		var rest := (sk.rest_world_pos[j] - sk.rest_world_pos[up]).length()
		if drifts.is_empty(): for fr: Dictionary in m.frames: drift = maxf(drift, absf((fr.s.P[j] - fr.s.P[up]).length() - rest))
		if drift > 0.001: push.call("LENGTH", "%s-%s" % [sk.names[up], sk.names[j]], 0, drift, 0.001)
	Style.pop_checks(m, limits, push)
	_flip_checks(m, limits, push)
	return issues

## A throw's hand sweeps round the shoulder at its release: that arm's FLIP limit is twice the sweep there, [{bone, from, to, limit}].
static func _throw_sweeps(m: Motion) -> Array:
	var out := []; var own: Dictionary = m.spec.get("objects", {}); var fps: float = m.spec.get("fps", 24)
	for o: Dictionary in own.values():
		var v: Variant = o.get("fall").get("v") if o.get("fall") is Dictionary else null; var hand: Variant = m.spec.get("props", {}).get(o.get("prop", ""), {}).get("hand"); var rel: Variant = o.get("release")
		if not v is Array or not hand in ["l", "r"] or not JS.is_num(rel) or m.own_frame(int(rel)) == null: continue
		var side := "Left" if hand == "l" else "Right"; var p: PackedVector3Array = m.own_frame(int(rel)).s.P; var r := (p[m.sk.index[side + "Hand"]] - p[m.sk.index[side + "Arm"]]).length()
		if r > 0.05: out.append({"bone": side + "ForeArm", "from": rel - SWEEP_BEFORE, "to": rel + 1, "limit": rad_to_deg(2.0 * M.v3(v).length() / (fps * r))})
	return out

## FLIP: a knee's or elbow's bend plane turns more than the limit a frame, shared out over the frames the limb is too straight to read it.
static func _flip_checks(m: Motion, limits: Dictionary, push: Callable) -> void:
	var x := m.sk.index; var bent := sin(deg_to_rad(FLIP_BEND)); var sweeps := _throw_sweeps(m)
	for side: String in ["Left", "Right"]: for limb: Array in [["UpLeg", "Leg", "Foot"], ["Arm", "ForeArm", "Hand"]]:
		var prev := Vector3.ZERO; var at := 0
		for f in m.frames.size():
			var p: PackedVector3Array = m.frames[f].s.P; var mid := p[x[side + limb[1]]]; var up := mid - p[x[side + limb[0]]]; var down := p[x[side + limb[2]]] - mid; var nv := up.cross(down)
			if nv.length() < bent * up.length() * down.length(): continue
			var u := M.norm(nv); var turn := M.angle(u, prev) if prev != Vector3.ZERO else 0.0; var gap := f - at; var most: float = limits.flip
			for w: Dictionary in sweeps: if w.bone == side + limb[1] and f + m.f0 >= w.from and f + m.f0 <= w.to: most = maxf(most, w.limit)
			if gap > 0 and turn / gap > most: push.call("FLIP", "%s bend plane jumps %.0fdeg%s" % [side + limb[1], turn, " over %d frames" % gap if gap > 1 else ""], f, turn / gap, most)
			prev = u; at = f
