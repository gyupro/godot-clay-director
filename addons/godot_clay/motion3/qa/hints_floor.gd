extends RefCounted
## Hints for the body above the soles in the floor and the fingers in a body. The sunk limb moves first, each move judged on the compiler's own
## solve of the worst frame with it keyed; the root goes up only when the trunk itself is under the floor, and a limb no move of its own lifts
## gets no fix. Ported from CozyClay 3.3.10 src/motion3/qa/hints-floor.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const F := preload("res://addons/godot_clay/motion3/qa/fmt.gd")
const Contact := preload("res://addons/godot_clay/motion3/qa/hints_contact.gd")
const Patch := preload("res://addons/godot_clay/motion3/qa/patch.gd")
const MARGIN := 0.003
const FLEX_MAX := 70
const FLEX_STEP := 5
const PITCH_MAX := 60
const PITCH_STEP := 10
const GAIN := 0.005
const POLE_UP := [0.15, 0.3, 0.5, 0.75]     # a pole turned toward world up: these shares of its length added
const AWAY := [0.02, 0.04, 0.06, 0.1]       # a foot moved away from its hip (m)
const KNEE_REST := Vector3(0, 0, 1)          # the poles of pose.gd when none is keyed
const ELBOW_REST := Vector3(0, -1, -0.3)
const TRUNK := ["hips", "torso_lo", "torso_hi", "shoulder_l", "shoulder_r"]
const WORDS := "a part that lies on the floor touches it, it does not sink into it"

## The wflex value for hand k at f nearest the frame's that keeps the fingers and the palm out of the floor, else the one that leaves them least
## deep: {now, value, depth, clear}, or {} when no turn gains a centimetre.
static func _best_flex(x: X, k: String, f: int, limit: float, worst: float) -> Dictionary:
	var s: Sk.State = x.fr(f).s; var now: float = x.fr(f).c.get("wflex_" + k, 0.0); var best := {}
	for v in range(-FLEX_MAX, FLEX_MAX + 1, FLEX_STEP):
		var t := s.copy(); L.wrist(x.sk, t, X.SIDES[k], 0.0, v - now)
		var deep := Floor.floor_depths(x.sk, t); var depth: float = maxf(deep.get("fingers_" + k, -1.0), deep.get("hand_" + k, -1.0)); var clear := depth <= limit - MARGIN
		if best.is_empty() or (clear and (not best.clear or absf(v - now) < absf(best.value - now))) or (not best.clear and not clear and depth < best.depth): best = {"now": now, "value": v, "depth": depth, "clear": clear}
	return best if best.clear or best.depth < worst - 0.01 else {}

static func ground(x: X, g: Dictionary) -> Dictionary:
	if not g.subject.ends_with(" below floor") or " " in g.subject.trim_suffix(" below floor"): return Contact.ground(x, g)
	var part: String = g.subject.trim_suffix(" below floor"); var f: int = g.worstFrame; var up := Vector3(0, g.worst + 0.001, 0); var stem := part.left(-2); var k := part.right(1); var why := " (%s %s m under the floor)" % [part, F.m3(g.worst)]
	if stem == "fingers":
		var flex := _best_flex(x, k, f, g.limit, g.worst); var ch := "wflex_" + k
		if flex.size():
			var rest: String = "they lie along it with the palm on it" if flex.clear else "%s m are left: raise the hand that much too (%s)" % [F.m3(flex.depth), Contact.move_hint(x, "hand_" + k, f, Vector3(0, flex.depth + 0.001, 0)).hint]
			return Contact.hinted(x.cause(ch, f), "%s: key %d deg at f%d (now %s): the hand points the fingers %s m into the floor; turned so, %s" % [ch, flex.value, f, F.m3(flex.now), F.m3(g.worst), rest], {"channel": ch, "f": f, "value": float(flex.value)})
		var r := Contact.move_hint(x, "hand_" + k, f, up, why); r.hint += "; or turn the hand so the fingers lie along the floor (wflex_%s, wtwist_%s) or curl them (a fingers_%s preset)" % [k, k, k]
		return r
	if stem in ["hand", "farm"]: return Contact.move_hint(x, "hand_" + k, f, up, why)
	var deep := Floor.floor_depths(x.sk, x.fr(f).s); var trunk := ["", -1.0]
	for p: String in deep: if p in TRUNK and deep[p] > trunk[1]: trunk = [p, deep[p]]
	if part in TRUNK or trunk[1] > g.limit:
		# the trunk itself in the floor: the root up by its depth, and the limb for what that leaves
		var lift: float = g.worst if part in TRUNK else trunk[1]; var r := Contact.move_hint(x, "root", f, Vector3(0, lift + 0.001, 0), " (%s %s m under the floor)" % [part if part in TRUNK else trunk[0], F.m3(lift)])
		r.hint += "; %s%s" % [WORDS, "; %s stays %s m in after it: then %s" % [part, F.m3(g.worst - lift), _limb_move(stem, k)] if g.worst - lift > g.limit else ""]
		return r
	return _limb_hint(x, g, part, up, why, trunk)

static func _limb_move(stem: String, k: String) -> String:
	if stem in ["thigh", "shin"]: return "foot_%s up or knee_%s turned up" % [k, k]
	return "hand_%s up or elbow_%s turned up" % [k, k] if stem == "uarm" else "turn the head off the floor with head_pitch (+ looks down: lying on the back, + lifts the head)"

## The knee off the hip-ankle line against the toes (across the shin once the pelvis tilts past 60 deg).
static func _knee_back(sk: Sk, s: Sk.State, side: String) -> bool:
	var i := sk.index; var th := s.P[i[side + "UpLeg"]]; var kn := s.P[i[side + "Leg"]]; var an := s.P[i[side + "Foot"]]; var toe := s.P[i[side + "ToeBase"]] - an
	if M.norm(s.P[i.Spine] - s.P[i.Hips]).y < 0.5: var shin := M.norm(an - kn); toe -= shin * toe.dot(shin)
	else: toe.y = 0.0
	return M.angle(kn - th, an - kn) > 3 and (kn - (th + an) * 0.5).dot(toe) < -0.002

## Of `moves` ({ch, set, ...}) the one that takes `parts` out of the floor at the worst frame with them keyed: of those that clear it the one that
## moves the body least, else the one that leaves least once it gains GAIN; never one that sinks another part or bends a knee backward. {} for none.
static func _best_move(x: X, g: Dictionary, parts: Array, moves: Array) -> Dictionary:
	var f: int = g.worstFrame; var c0 := Ch.channels_at(x.m.baked, f); var s0: Sk.State = Compile.solve_frame(x.m, c0, f).s; var d0 := Floor.floor_depths(x.sk, s0); var back := {}; var best := {}
	for side: String in ["Left", "Right"]: back[side] = _knee_back(x.sk, s0, side)
	for move: Dictionary in moves:
		var s: Sk.State = Compile.solve_frame(x.m, c0.merged(move.set, true), f).s; var d1 := Floor.floor_depths(x.sk, s); var d := -INF; var cost := 0.0
		for p: String in parts: d = maxf(d, d1.get(p, -1.0))
		if not d < g.worst - GAIN or d1.keys().any(func(p: String) -> bool: return not p in parts and d1[p] > maxf(d0.get(p, -1.0), g.limit) + MARGIN): continue
		if back.keys().any(func(side: String) -> bool: return not back[side] and _knee_back(x.sk, s, side)): continue
		var clear: bool = d <= g.limit - MARGIN
		for j in s.P.size(): cost = maxf(cost, (s.P[j] - s0.P[j]).length())
		if best.is_empty() or (clear and (not best.clear or cost < best.cost - 1e-7)) or (not clear and not best.clear and d < best.d): best = move.duplicate(); best.merge({"d": d, "clear": clear, "cost": cost}, true)
	return best

## Pole channel ch (rest: its value unkeyed) turned toward world up by the POLE_UP steps.
static func _pole_turns(c0: Dictionary, ch: String, rest: Vector3) -> Array:
	var tilt: Variant = Pose.tilt_frame(c0.get("yaw", 0.0), c0.get("pitch", 0.0), c0.get("roll", 0.0)); var body: Basis = tilt.R if tilt != null else M.ry(c0.get("yaw", 0.0)); var p: Vector3 = c0.get(ch, rest); var up := Vector3.UP * body * p.length()
	return POLE_UP.map(func(t: float) -> Dictionary: var v := (p + up * t).snappedf(0.01); return {"ch": ch, "set": {ch: v}, "now": p, "value": v, "turn": JS.round_i(M.angle(v, p)), "keyed": c0.has(ch)})

## The keys that hold ch at one value through f, one on each side of it: {first, last, at: the one before f}, or {}.
static func _hold_at(x: X, ch: String, f: int) -> Dictionary:
	var keys := JS.sorted_by(x.m.keys.filter(func(k: Dictionary) -> bool: return k.get("set", {}).get(ch) is Array), func(k: Dictionary) -> float: return k.f); var i := -1
	for j in keys.size(): if keys[j].f <= f: i = j
	var same := func(j: int) -> bool: return Patch._same(keys[j].set[ch], keys[i].set[ch])
	if i < 0 or i + 1 >= keys.size() or not same.call(i + 1): return {}
	var a := i; var b := i + 1
	while a > 0 and same.call(a - 1): a -= 1
	while b + 1 < keys.size() and same.call(b + 1): b += 1
	return {"first": keys[a], "last": keys[b], "at": keys[i]}

## A pole move's hint: the turned pole at f; a pole the user's keys hold through f turns on those keys, so the hold moves whole.
static func _pole_hint(x: X, f: int, m: Dictionary, joint: String, stays: String, why: String) -> Dictionary:
	var hold := _hold_at(x, m.ch, f) if m.keyed else {}; var on := JS.round_i(hold.at.f) if hold.size() and Patch._user_index(str(hold.at.get("src", ""))) >= 0 else f
	var held := ", held f%d-%d%s" % [JS.round_i(hold.first.f), JS.round_i(hold.last.f), ": turn that hold" if on != f else ""] if hold.size() else ""
	return Contact.hinted(x.cause(m.ch, f), "%s: key %s at f%d (now %s%s)%s: the %s turns %d deg up off the floor, the %s stay" % [m.ch, F.vec(m.value), f, F.vec(m.now), held, why, joint, m.turn, stays], {"channel": m.ch, "f": on, "delta": m.value - m.now} if m.keyed else {"channel": m.ch, "f": f, "value": m.value})

static func _limb_hint(x: X, g: Dictionary, part: String, up: Vector3, why: String, trunk: Array) -> Dictionary:
	var f: int = g.worstFrame; var k := part.right(1); var stem := part.left(-2); var c0 := Ch.channels_at(x.m.baked, f); var tried := ""; var ch := ""
	var left := func(m: Dictionary) -> String: return "; it leaves %s m in" % F.m3(m.d) if m.d > g.limit else ""
	if stem in ["thigh", "shin"]:
		ch = "foot_" + k; var foot: Variant = c0.get(ch)
		if not foot is Vector3: tried = "the leg has no foot_%s target to move" % k
		else:
			var hip := x.joint(f, X.SIDES[k] + "UpLeg"); var away := M.norm(Vector3(foot.x - hip.x, 0, foot.z - hip.z)); var turns := _pole_turns(c0, "knee_" + k, KNEE_REST)
			var m := _best_move(x, g, ["thigh_" + k, "shin_" + k], [{"ch": "up", "delta": up, "set": {ch: foot + up}}] + turns + AWAY.map(func(s: float) -> Dictionary: return {"ch": "away", "delta": away * s, "set": {ch: foot + away * s}}))
			if m.get("ch") in ["up", "away"]: var r := Contact.move_hint(x, "shin_" + k, f, m.delta, why); r.hint += ": the knee %s, the hips stay%s" % ["rides the foot" if m.ch == "up" else "opens off the floor", left.call(m)]; return r
			if m.size(): var r := _pole_hint(x, f, m, "knee", "hips", why); r.hint += left.call(m); return r
			tried = "foot_%s up, knee_%s turned up to %d deg, foot_%s up to %s m away from the hip" % [k, k, turns[-1].turn, k, JS.num(AWAY[-1])]
	elif stem == "uarm":
		# an IK hand on its own target is solved with it raised; one on an anchor or a fit moves as move_hint says
		var hand: Variant = c0.get("hand_" + k); var rides := ": the elbow rides the hand, the shoulders stay"
		if x.hand(k, f).ch != "hand_" + k or not hand is Vector3: var r := Contact.move_hint(x, part, f, up, why); r.hint += rides; return r
		var turns := _pole_turns(c0, "elbow_" + k, ELBOW_REST); var m := _best_move(x, g, [part], [{"ch": "up", "set": {"hand_" + k: hand + up}}] + turns)
		if m.get("ch") == "up": var r := Contact.move_hint(x, part, f, up, why); r.hint += rides + left.call(m); return r
		if m.size(): var r := _pole_hint(x, f, m, "elbow", "shoulders", why); r.hint += left.call(m); return r
		ch = "elbow_" + k; tried = "hand_%s up, elbow_%s turned up to %d deg" % [k, k, turns[-1].turn]
	else:
		# the neck or the head on the floor: turned off it at the neck
		var now: float = c0.get("head_pitch", 0.0); var moves := []; ch = "head_pitch"
		for t in range(PITCH_STEP, PITCH_MAX + 1, PITCH_STEP): for v: float in [now + t, now - t]: if absf(v) <= 120: moves.append({"ch": ch, "set": {ch: v}, "value": v})
		var m := _best_move(x, g, ["head", "neck"], moves)
		if m.size(): return Contact.hinted(x.cause(ch, f), "head_pitch: key %s deg at f%d (now %s)%s: the head turns off the floor, the body stays%s" % [F.m3(m.value), f, F.m3(now), why, left.call(m)], {"channel": ch, "f": f, "value": m.value})
		tried = "head_pitch within %d deg" % PITCH_MAX
	# nothing of the limb's own takes it out, and the trunk is out of the floor: the root stays and there is no fix
	var over := ", %s %s m over it" % [trunk[0], F.m3(-trunk[1])] if trunk[0] != "" else ""
	return Contact.hinted(x.cause(ch, f), "%s: %s m under the floor at f%d and no move of its own takes it out (%s); the trunk is out of the floor%s, so the root stays: re-pose that limb at f%d; %s" % [part, F.m3(g.worst), f, tried, over, f, WORDS])

## The hand out of body id along its normal at the deepest phalanx.
static func fingers(x: X, g: Dictionary, k: String, id: String) -> Variant:
	var f: int = g.worstFrame; var box: Variant = Contact.box_at(x, id, f); var deep := -INF; var at := Vector3.ZERO; var caps := G.finger_capsules(x.sk, x.fr(f).s, X.SIDES[k])
	if box == null or caps.is_empty(): return null
	for c: Array in caps: for p in G.seg_points(c[1], c[2], 4): var d: float = c[3] - G.sd_box(p, box); if d > deep: deep = d; at = p
	var r := Contact.move_hint(x, "hand_" + k, f, G.box_normal(at, box) * (g.worst - g.limit + MARGIN), " (the fingers out of %s)" % id)
	r.hint += "; or a fingers_%s preset that keeps them on its face (flat on a face, grip round a bar)" % k
	return r
