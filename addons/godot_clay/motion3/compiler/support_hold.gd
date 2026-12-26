extends RefCounted
## Support holds (grasp "support"): a box carried from below at its sides. Each hand's socket is placed frame by frame from the
## box's size, what it rests on and the arm, and the hand comes off it at the let-go.
## Ported from CozyClay 3.3.10 src/motion3/compiler/support-hold.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Sockets := preload("res://addons/godot_clay/motion3/sockets.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const SIDES := {"l": "Left", "r": "Right"}
const TILT := 30.0                 # the fingers' angle off straight down, deg
const EDGE := 0.012
const LETGO_OUT := 0.03
const LETGO_LIFT := 0.03
const LETGO_CLEAR := 0.01
const LETGO_FIRST := 0.5
const ROLL := 60.0
const ROLL_FROM := 0.05
const ROLL_SPAN := 0.2
const HANG0 := 0.5
const HANG := 2.0
const TIP := 0.014

## The palm point's height over the box's bottom with the hooked fingers turned under its edge.
static func _low(sk: Sk, side: String) -> float:
	var bone := func(f: String) -> float: return (sk.rest_world_pos[sk.index["%sHand%s2" % [side, f]]] - sk.rest_world_pos[sk.index["%sHand%s1" % [side, f]]]).length()
	return ((bone.call("Index") + bone.call("Middle")) / 2.0 - L.palm_point(sk, side, "support").x) * cos(deg_to_rad(TILT)) - EDGE

static func _gap(m: Motion, id: String, pose: Dictionary, bodies: Dictionary) -> Dictionary: return Sockets.gap_under(m.scene, [id] + Obj.parts_of(m.scene, id), Sockets.bottom_points(pose, m.scene.objects[id].half), bodies)

## How far body id's bottom stands above what is under it at frame f where the baked tracks have it, once per bake; -1 off the tracks.
static func track_clearance(m: Motion, id: String, f: int) -> float:
	if f < 0: return -1.0
	var bodies := Obj.objects_at(m, f); var p: Variant = bodies.get(id)
	if p == null: return -1.0
	# a body that does not move is measured once
	var kept: Dictionary = m.cache.get_or_add("still_gaps", {}) if is_same(p, m.scene.objects[id]) else p
	if not kept.has("gap_" + id): kept["gap_" + id] = _gap(m, id, p, bodies).gap
	return kept["gap_" + id]

## The first frame body id stands SUPPORT_SLIDE clear of what it rested on, or a frame past the end when it never does; per bake.
static func _lifted_at(m: Motion, id: String) -> int:
	var lifts: Dictionary = m.bake.get_or_add("lifts", {})
	if not lifts.has(id):
		var at := 1 << 30
		for f in m.frame_count: if track_clearance(m, id, f) >= Sockets.SUPPORT_SLIDE: at = f; break
		lifts[id] = at
	return lifts[id]

static func _smooth(x: float) -> float: var t := clampf(x, 0.0, 1.0); return t * t * (3.0 - 2.0 * t)

## The socket of support anchor a: the side face picked once per compile for the hand, the palm point on it. {p, from, down}.
static func support_at(m: Motion, name: String, a: Dictionary, now: Dictionary, side: String) -> Dictionary:
	var k := side; var s: Sk.State = now.s; var sk := m.sk; var i := sk.index; var f: int = now.diag.get("frame", -1); var id: String = a.object
	if k == "": k = "r"; for fit: Dictionary in m.spec.get("fits", []): if fit.anchor == name: k = fit.side; break
	var sd: String = SIDES[k]; var other: String = SIDES["r" if k == "l" else "l"]; var letgo := "letgo_%s_%s" % [name, k]; var g: float = now.c.get(letgo, 0.0)
	if g > 0 and f >= 0:
		# letting go: the hand leaves the box where it let go of it, at the frame the let-go starts
		var h0 := f - 1
		while h0 > 0 and Ch.num_at(m.baked, letgo, h0) > 0: h0 -= 1
		var then := {"s": s, "diag": now.diag.duplicate(), "c": now.c.duplicate()}; then.diag.frame = h0; then.c[letgo] = 0.0
		var pose0 := Anchors.object_frame(m, id, name, then, side); var held := support_at(m, name, a, then, side)
		held.p += _let_go_off(m, a, m.supports[name], pose0, held.p, s, k, h0, g, now.c)
		return held
	var half: Vector3 = m.scene.objects[id].half; var pose := Anchors.object_frame(m, id, name, now, side); var r: Basis = pose.R
	if not m.supports.has(name):
		var sh := s.P[i[sd + "Arm"]]; var pick := Sockets.support_face(half, (sh - s.P[i[other + "Arm"]]) * r, (sh - pose.pos) * r)
		pick.low = _low(sk, sd); pick.press = half.y; pick.reach = L.finger_reach(sk, sd, "support") + TIP; pick.hook = L.finger_reach(sk, sd, "support", Vocab.GRASP_FINGERS.support) + TIP
		m.supports[name] = pick
	var sup: Dictionary = m.supports[name]; var at: Vector3 = sup.at; var n := Vector3.ZERO; n[sup.axis] = sup.sign
	var gap: float = _gap(m, id, pose, Obj.objects_at(m, f) if f >= 0 else {}).gap; var unroll := 1.0
	var elbow := s.P[i[sd + "Arm"]].y - (sk.rest_world_pos[i[sd + "ForeArm"]] - sk.rest_world_pos[i[sd + "Arm"]]).length()
	if f >= 0 and f > _lifted_at(m, id):
		# setting it down: the palm rises by the fingers' depth still blocked, looking SUPPORT_LEAD frames ahead
		var ahead := gap
		for j in range(1, Sockets.SUPPORT_LEAD + 1): var c := track_clearance(m, id, f + j); if c >= 0: ahead = minf(ahead, c)
		at.y = sup.low + maxf(0.0, Sockets.SUPPORT_CLEAR - ahead); unroll = _smooth((ahead - 0.01) / 0.04)
	else: at.y = Sockets.support_height(sup.low, sup.press, gap)
	# the palm stands as high over what the box lands on as its hanging fingers reach, eased in before it lands
	var edge := at; edge[sup.axis] = sup.sign * half[sup.axis]; edge.y = 0.0
	var rolled := _smooth(((pose.pos + r * edge).y - elbow + ROLL_FROM) / ROLL_SPAN) * unroll
	var drop := maxf(sup.hook * (1.0 - rolled), sup.reach * clampf(HANG0 + HANG * (elbow - (pose.pos + r * at).y), 0.0, 1.0))
	if f >= 0: for j in Sockets.SUPPORT_LEAD + 1: var c := track_clearance(m, id, f + j) if j else gap; var e := 1.0 - float(j) / (Sockets.SUPPORT_LEAD + 1); if c >= 0: at.y = maxf(at.y, e * e * (3.0 - 2.0 * e) * (drop - c))
	# raised past the elbow the hold rolls round the bottom edge, the palm under it
	var roll := M.axis_rot(M.norm(Vector3.UP.cross(n)), ROLL * rolled)
	return {"p": pose.pos + r * (M.v3(a.local) if a.has("local") else edge + roll * (at - edge)), "from": M.norm(r * (roll * n)), "down": M.norm(r * (roll * Vector3.DOWN)), "axis": null, "thumb": null, "radius": null, "rim": null, "normal": null}

static func _level(v: Vector3) -> Vector3: return M.norm(Vector3(v.x, 0, v.z))

## Where the hold point p moves at let-go share g: out of the face and up first, then back past the edge the box rests on, or up.
static func _let_go_off(m: Motion, a: Dictionary, sup: Dictionary, pose: Dictionary, p: Vector3, s: Sk.State, k: String, f: int, g: float, c: Dictionary) -> Vector3:
	var i := m.sk.index; var sh := s.P[i[SIDES[k] + "Arm"]]; var other := s.P[i[SIDES["r" if k == "l" else "l"] + "Arm"]]; var n := Vector3.ZERO; n[sup.axis] = sup.sign
	var rest: Variant = c.get("arm_rest"); var hang := deg_to_rad(90.0 - (rest if rest is float else 72.0)); var reach := Anchors.arm_reach(m.sk, k)
	var fk := sh + _level(sh - other) * (reach * sin(hang)) + Vector3(0, -reach * cos(hang), 0)
	var back := Vector3(fk.x - p.x, 0, fk.z - p.z); var run := back.length(); back = back / run if run > 1e-6 else _level(sh - p)
	var bodies := Obj.objects_at(m, clampi(f, 0, m.frame_count - 1)); var on: Variant = _gap(m, a.object, pose, bodies).on; var dist := 0.0; var dir := back; var r: float = sup.reach + LETGO_CLEAR
	if on != null:
		var b: Dictionary = bodies[on]; var h: Vector3 = m.scene.objects[on].half; var top := Sockets.top_of(b, h)
		# a surface the hanging hand comes down to: the hand leaves its top, its footprint grown by the fingers' reach
		if top > fk.y - r:
			var q: Vector3 = (p - b.pos) * (b.R as Basis); var d: Vector3 = back * (b.R as Basis); var leave := INF
			for x: int in [0, 2]: if absf(d[x]) >= 1e-7: leave = minf(leave, (signf(d[x]) * (h[x] + r) - q[x]) / d[x])
			if absf(q.x) < h.x + r and absf(q.z) < h.z + r: dist = maxf(0.0, leave)
			var lam := dist / run if run > 1e-6 else INF
			var up := maxf(0.0, (top + r - lam * fk.y) / (1.0 - lam) - p.y - LETGO_LIFT) if dist > 0 and lam < 1 else INF
			if up < dist: dist = up; dir = Vector3.UP
	var first := _smooth(g / LETGO_FIRST)
	return _level(pose.R * n) * (LETGO_OUT * first) + Vector3(0, LETGO_LIFT * first, 0) + dir * (dist * g)
