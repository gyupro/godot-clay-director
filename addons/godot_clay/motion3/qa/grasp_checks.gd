extends RefCounted
## Does the hand hold what it carries: FINGER_PEN, THUMB_OFF, FINGER_GAP, PALM_OFF, PALM_GAP (a bar is held across the palm), TIPS_OFF
## (a support hold's fingertips under the box) and SUPPORT (nothing holds its centre up). Judged on every seated carry and every fit on an
## object anchor. Ported from CozyClay 3.3.10 src/motion3/qa/grasp-checks.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Sockets := preload("res://addons/godot_clay/motion3/sockets.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const PHALANX := 0.009
const PALM := 0.022
const PEN := 0.004
const GAP := 0.008
const HELD := 0.995
const SUPPORT_TOL := 0.01
const OPPOSE := 120.0
const ENCLOSE := 150.0
const BELOW := -0.3
const ARRIVED := 0.03
const TIP_BELOW := 0.025
const TIP_IN := 0.006
const PALM_REACH := 0.04          # how far a hand's palm centre may be from the bar it grips
const BAR_LONG := 0.15
const BAR_THICK := 0.045
const HAND_FIT := 0.1             # a fit with no grasp is a hand on its anchor when its effector is this near the palm centre
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
const SIDE := {"l": "Left", "r": "Right"}

## The grasp a held object takes when the spec names none.
static func _default_grasp(scene: Dictionary, id: String) -> String:
	var parts := Obj.parts_of(scene, id); var kind: String = Shapes.shape_of(scene.objects[parts[0]]).kind if parts.size() == 1 else "box"
	return "spherical" if kind == "sphere" else "power" if kind == "cylinder" else ""

## The held carries and grasp fits: {id, k (hand), grasp, from, to (timeline frames)}; a fit has held (Callable(f)), rests and palm_only.
static func held_spans(m: Motion) -> Array:
	var spans := []; var spec := m.spec; var fix: Variant = spec.get("fix"); var own: Dictionary = spec.get("objects", {})
	# with fix.grasp false: the carries grasp physics would seat
	if fix is Dictionary and fix.get("grasp") is bool and not fix.grasp: spec = spec.duplicate(); spec.fix = fix.duplicate(); spec.fix.grasp = true
	for id: String in own:
		var o: Dictionary = own[id]
		if not Carried.is_carried(o) or not Seat.seats_in_hand(spec, o, m.scene, id): continue
		var k: String = spec.get("props", {}).get(o.prop, {}).get("hand", ""); var span := Obj.span_of(m, o); var grasp: Variant = o.get("grasp")
		# judged once the object has settled into the hand: the grab itself is the transition
		if k != "": spans.append({"id": id, "k": k, "grasp": grasp if grasp else _default_grasp(m.scene, id), "from": span[0] + Seat.SETTLE + 1, "to": span[1], "held": Callable(), "rests": false, "palm_only": false})
	for fit: Dictionary in spec.get("fits", []):
		var a: Variant = spec.get("anchors", {}).get(fit.anchor); var sock: Variant = m.sockets.get(fit.anchor)
		# a rim socket (a steering wheel) keeps its rim grip
		if a == null or a.get("kind") != "object" or (sock != null and sock.get("rim")): continue
		var ch := "w_%s_%s" % [fit.anchor, fit.side]; var grasp: String = a.grasp if a.get("grasp") else ""
		var on := func(f: int) -> bool: return Ch.num_at(m.baked, ch, f) >= HELD if m.baked.has(ch) else false
		var held := (func(f: int) -> bool: return on.call(f) and _grip(m, fit.side, f) >= HELD) if grasp != "" else (func(f: int) -> bool: return on.call(f) and _on_hand(m, fit, f))
		spans.append({"id": a.object, "k": fit.side, "grasp": grasp, "from": m.f0, "to": m.f0 + m.frames.size() - 1, "held": held, "rests": true, "palm_only": grasp == ""})
	return spans

static func _grip(m: Motion, side: String, f: int) -> float:
	var sum := 0.0
	if m.baked.has("fingers_" + side): var at: Dictionary = m.baked["fingers_" + side][f]; for p: String in at: if p != "relaxed": sum += at[p]
	return sum

static func _palm_centre(sk: Sk, s: Sk.State, k: String) -> Vector3: return (s.P[sk.index[SIDE[k] + "Hand"]] + s.P[sk.index[SIDE[k] + "HandMiddle1"]]) * 0.5

## Whether fit's effector is within HAND_FIT of its hand's palm centre at timeline frame f.
static func _on_hand(m: Motion, fit: Dictionary, f: int) -> bool:
	var fr: Variant = m.own_frame(f); var e: Dictionary = fit.get("effector", {}); var at: Variant = null
	if fr == null: return false
	if e.has("prop"): at = fr.diag.get("props", {}).get(e.prop, {}).get(e.get("point", ""))
	elif e.get("joints") is Array:
		var sum := Vector3.ZERO; var n := 0
		for j: String in e.joints: if m.sk.index.has(j): sum += fr.s.P[m.sk.index[j]]; n += 1
		if n: at = sum / n
	return at is Vector3 and (at - _palm_centre(m.sk, fr.s, fit.side)).length() <= HAND_FIT

static func _entries_at(m: Motion, id: String, f: int) -> Array:
	return Obj.parts_of(m.scene, id).map(func(p: String) -> Dictionary: var e: Dictionary = m.scene.objects[p].duplicate(); e.merge(Obj.object_pose_at(m, p, f), true); return e)

static func _is_bar(e: Dictionary) -> bool:
	if e.get("half") == null: return false
	var h := [e.half.x, e.half.y, e.half.z]; h.sort()
	return h[1] < BAR_THICK and 2.0 * h[2] >= BAR_LONG

## The palm centre of hand k from the nearest bar of entries (0 inside), or null without a bar.
static func _palm_gap(sk: Sk, s: Sk.State, k: String, entries: Array) -> Variant:
	var gap := INF; var c := _palm_centre(sk, s, k)
	for e: Dictionary in entries: if _is_bar(e): gap = minf(gap, Shapes.signed_distance(e, c))
	return maxf(0.0, gap) if gap < INF else null

static func palm_gap_at(m: Motion, k: String, id: String, f: int) -> Variant:
	var fr: Variant = m.own_frame(f)
	return _palm_gap(m.sk, fr.s, k, _entries_at(m, id, f)) if fr != null else null

## Hand k's palm and phalanx capsules against entries: [{bone, finger, tip, depth, at, normal}].
static func _contacts(sk: Sk, s: Sk.State, k: String, entries: Array) -> Array:
	var side: String = SIDE[k]; var h := sk.rig_scale("hand"); var p := func(j: String) -> Vector3: return s.P[sk.index[side + "Hand" + j]]
	var caps := [[side + "Hand", "palm", false, p.call(""), p.call("Middle1"), PALM * h]]
	for f: String in FINGERS + ["Thumb"]: for i in range(1, 4): caps.append(["%sHand%s%d" % [side, f, i], f, i == 3, p.call("%s%d" % [f, i]), p.call("%s%d" % [f, i + 1]), PHALANX * h])
	return caps.map(func(c: Array) -> Dictionary:
		var depth := -INF; var on: Variant = null; var mid: Vector3 = (c[3] + c[4]) * 0.5
		for e: Dictionary in entries: var d := Shapes.capsule_depth(e, c[3], c[4], c[5]); if d > depth: depth = d; on = e
		return {"bone": c[0], "finger": c[1], "tip": c[2], "depth": depth, "at": Shapes.closest_point(on, mid) if on != null else null, "normal": Shapes.normal_at(on, mid) if on != null else null})

## How far p is across the ground from the hull of points; 0 inside.
static func _hull_distance(p: Vector3, points: Array) -> float:
	return INF if points.is_empty() else maxf(0.0, -Com.support_margin(Vector2(p.x, p.z), points.map(func(v: Vector3) -> Vector2: return Vector2(v.x, v.z))).margin)

## How far held object id stands above what is under it at timeline frame f: {gap (m), on (the body, or null for the ground)}.
static func clearance_at(m: Motion, id: String, f: int, entries := []) -> Dictionary:
	var pts := PackedVector3Array()
	for e: Dictionary in (entries if entries.size() else _entries_at(m, id, f)): pts.append_array(Sockets.bottom_points(e, e.half))
	return Sockets.gap_under(m.scene, [id] + Obj.parts_of(m.scene, id), pts, Obj.objects_at(m, f))

## True when p is under the bottom face of one of entries, inside its footprint.
static func _tip_under(p: Vector3, entries: Array) -> bool:
	return entries.any(func(e: Dictionary) -> bool: var q: Vector3 = (p - e.pos) * (e.R as Basis); return q.y > -TIP_BELOW and q.y < TIP_IN and absf(q.x) < e.half.x and absf(q.z) < e.half.z)

static func _mean_normal(on: Array, fingers: Array) -> Vector3:
	var sum := Vector3.ZERO
	for c: Dictionary in on: if c.finger in fingers: sum += c.normal
	return M.norm(sum)

static func _frame_issues(sk: Sk, s: Sk.State, h: Dictionary, entries: Array, push: Callable, f: int, clear: Callable) -> void:
	var side: String = SIDE[h.k].to_lower(); var gap: Variant = _palm_gap(sk, s, h.k, entries) if h.rests else null
	if gap != null and gap > PALM_REACH: push.call("PALM_GAP", "%s palm centre off %s" % [side, h.id], f, gap, PALM_REACH)
	if h.palm_only: return
	var touch := _contacts(sk, s, h.k, entries)
	if h.grasp in Vocab.PALM_GRASPS and touch[0].depth < -GAP: push.call("PALM_OFF", "%s palm off %s" % [side, h.id], f, -touch[0].depth, GAP)
	# a reach whose hand never got there is REACH's and CONTACT's to report, not the fingers'
	if h.rests and touch[0].depth < -ARRIVED: return
	for c: Dictionary in touch: if c.finger != "palm" and c.depth > PEN: push.call("FINGER_PEN", "%s into %s" % [c.bone, h.id], f, c.depth, PEN)
	var tip_on := func(finger: String) -> bool: return touch.any(func(c: Dictionary) -> bool: return c.finger == finger and c.tip and c.depth >= -GAP)
	var fingers_on := FINGERS.filter(tip_on).size(); var thumb: bool = tip_on.call("Thumb")
	var gripped: bool = thumb and tip_on.call("Index") if h.grasp == "pinch" else fingers_on >= 3 or (thumb and fingers_on >= 2)
	if not gripped: push.call("FINGER_GAP", "%s fingers off %s" % [side, h.id], f, float(fingers_on + (1 if thumb else 0)), 2.0 if h.grasp == "pinch" else 3.0)
	elif not thumb and h.grasp in ["power", "spherical"]: push.call("THUMB_OFF", "%s thumb off %s" % [side, h.id], f, -touch.filter(func(c: Dictionary) -> bool: return c.finger == "Thumb" and c.tip)[0].depth, GAP)
	# a support hold carries the box on its fingertips once there is room under it
	if h.grasp == "support" and clear.call():
		var tips := FINGERS.map(func(x: String) -> int: return sk.at("%sHand%s4" % [SIDE[h.k], x])); var n := tips.filter(func(j: int) -> bool: return j >= 0 and _tip_under(s.P[j], entries)).size()
		if not tips.has(-1) and n < 3: push.call("TIPS_OFF", "%s fingertips not under %s" % [side, h.id], f, 4.0 - n, 1.0)
	if h.rests: return
	var on := touch.filter(func(c: Dictionary) -> bool: return c.depth >= -GAP and c.normal != null); var c0 := Vector3.ZERO
	for e: Dictionary in entries: c0 += (e.pos + e.R * Vector3(0, e.half.y, 0)) / entries.size()
	var tn := _mean_normal(on, ["Thumb"]); var fn := _mean_normal(on, FINGERS)
	if tn != Vector3.ZERO and fn != Vector3.ZERO and M.angle(tn, fn) >= OPPOSE: return
	for i in on.size(): for j in range(i + 1, on.size()): if M.angle(on[i].normal, on[j].normal) >= ENCLOSE: return
	var off := _hull_distance(c0, on.filter(func(c: Dictionary) -> bool: return c.normal.y <= BELOW).map(func(c: Dictionary) -> Vector3: return c.at))
	if off > SUPPORT_TOL: push.call("SUPPORT", "%s not supported" % h.id, f, minf(1.0, off), SUPPORT_TOL)

## The issues of every held span; frames are indexes of m.frames.
static func grasp_checks(m: Motion) -> Array:
	var issues := []; var push := Sev.pusher(issues); var gaps := {}; var fix: Variant = m.spec.get("fix")
	if fix is bool and not fix: return issues
	for h: Dictionary in held_spans(m):
		for f in range(maxi(h.from, m.f0), mini(h.to, m.f0 + m.frames.size() - 1) + 1):
			if h.held.is_valid() and not h.held.call(f): continue
			var entries := _entries_at(m, h.id, f)
			# the box stands clear of what is under it on every frame within SUPPORT_LEAD
			var clear := func() -> bool:
				for g in range(maxi(0, f - Sockets.SUPPORT_LEAD), mini(m.frame_count - 1, f + Sockets.SUPPORT_LEAD) + 1):
					var key := "%s|%d" % [h.id, g]
					if not gaps.has(key): gaps[key] = clearance_at(m, h.id, g).gap
					if gaps[key] < Sockets.SUPPORT_SLIDE: return false
				return true
			if entries.size(): _frame_issues(m.sk, m.frames[f - m.f0].s, h, entries, push, f - m.f0, clear)
	return issues
