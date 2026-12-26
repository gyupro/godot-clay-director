extends RefCounted
## Hints for how the body moves (reach, knees and elbows past their stop, pole flips, sliding, pops, speed, floating) and for the spec's own
## checks (contacts, orient, below, appear). Orient and below try small changes of the wrist or the elbow on the worst frame and scale the best
## to what is needed. Ported from CozyClay 3.3.10 src/motion3/qa/hints-motion.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Spec := preload("res://addons/godot_clay/motion3/qa/spec_checks.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Arc := preload("res://addons/godot_clay/motion3/qa/ballistic.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const F := preload("res://addons/godot_clay/motion3/qa/fmt.gd")
const Contact := preload("res://addons/godot_clay/motion3/qa/hints_contact.gd")
const Knee := preload("res://addons/godot_clay/motion3/qa/hints_knee.gd")
const Goal := preload("res://addons/godot_clay/motion3/qa/hints_goal.gd")
const Patch := preload("res://addons/godot_clay/motion3/qa/patch.gd")
const LIMBS := {"Leg": ["UpLeg", "Leg", "Foot", "knee"], "ForeArm": ["Arm", "ForeArm", "Hand", "elbow"]}
const POLE_BACK := -0.5            # a hint's knee pole keeps its z above this share of its length (the spec check refuses one under -0.7)
const POLES := [Vector3(0, -1, 0), Vector3(0.5, -1, 0), Vector3(-0.5, -1, 0), Vector3(0, -1, -0.4), Vector3(0, -1, 0.4), Vector3(0.5, -1, 0.5), Vector3(-0.5, -1, 0.5), Vector3(0.5, -1, -0.4), Vector3(-0.5, -1, -0.4)]

static func _side(s: String) -> String: return "l" if s.begins_with("Left") else "r"
static func _weight(ch: String) -> float:
	if ch.begins_with("w_") or ch.begins_with("armw"): return 0.5
	return 1.0 if ch.left(4) in ["root", "foot", "hand"] else 0.2 if ch.begins_with("knee") or ch.begins_with("elbow") else 0.01

## The channels that move joint j, by how much each changed into frame f.
static func _movers(x: X, j: String, f: int) -> Array:
	var k := _side(j); var b := x.m.baked; var list := ["root", "yaw", "pitch"]
	if j == "Head": list = ["head_yaw", "head_pitch", "spine_pitch", "spine_yaw", "root", "yaw"]
	elif "Hand" in j or "ForeArm" in j:
		list = ["hand_" + k, "armw_" + k, "elbow_" + k, "aswing_" + k, "abend_" + k]
		for ch: String in b: if ch.begins_with("w_") and ch.ends_with("_" + k) and ch.length() > 4: list.append(ch)
		list += ["spine_yaw", "spine_pitch", "root", "yaw"]
	elif "Foot" in j or "Leg" in j: list = ["foot_" + k, "knee_" + k, "fpitch_" + k, "root"]
	var change := func(ch: String) -> float:
		var t: Variant = b[ch]
		if f < 1 or f >= x.m.frame_count: return 0.0
		if t is PackedFloat64Array: return -absf(t[f] - t[f - 1]) * _weight(ch)
		return -(Ch.vec_at(b, ch, f) - Ch.vec_at(b, ch, f - 1)).length() * _weight(ch) if Ch.is_vec(t) else 0.0
	return JS.sorted_by(list.filter(func(ch: String) -> bool: return b.has(ch)), change)

static func _speed(x: X, g: Dictionary, power: float) -> Dictionary:
	var f: int = g.worstFrame; var by := _movers(x, g.subject.get_slice(" ", 0), f); var ch: String = by[0] if by.size() else "root"; var b := x.bracket(ch, f); var fix: Variant = x.spec.get("fix")
	for k: Dictionary in x.keys(ch): if k.step and absf(k.f - f) <= 1: return Contact.hinted(x.cause(ch, f), "%s: a step key jumps at f%d; ease it over 4+ frames (key the old value 4 frames earlier, drop the step)" % [ch, JS.round_i(k.f)])
	var factor := ceilf(pow(g.worst / g.limit, power) * 1.1 * 10.0) / 10.0; var from := JS.round_i(b.prev.f if b.prev != null else f - 4.0); var to := JS.round_i(b.next.f if b.next != null else f + 4.0)
	var anchor := " - the hand switches to anchor %s too fast" % ch.substr(2, ch.length() - 4) if Ch.is_weight(ch) else ""
	return Contact.hinted(x.cause(ch, f), "retime: stretch f%d-f%d by %sx (+%d frames, move the keys from f%d on later)%s" % [from, to, JS.num(factor), ceili((to - from) * (factor - 1.0)), to, anchor], null if fix is bool and not fix else {"path": "/fix/retime", "value": true})
static func speed(x: X, g: Dictionary) -> Dictionary: return _speed(x, g, 1.0)
static func pop(x: X, g: Dictionary) -> Dictionary: return _speed(x, g, 0.5)

## A check point (joint:, prop:, anchor:) on a solved frame.
static func _point_on(x: X, fr: Dictionary, ref: String) -> Variant:
	var kind := ref.get_slice(":", 0); var rest := ref.substr(kind.length() + 1)
	if kind == "joint": return fr.s.P[x.index[rest]]
	if kind == "prop": return fr.diag.get("props", {}).get(rest.get_slice(".", 0), {}).get(rest.get_slice(".", 1))
	return Anchors.resolve_anchor(x.m, rest, fr.s, fr.diag, fr.c)

static func _with(c: Dictionary, ch: String, value: Variant) -> Dictionary: var out := c.duplicate(); out[ch] = value; return out

## The arc a FLOAT group's run should follow: {f, dy, from, to, dy_at, keys: [{f, dy}]}, {presc} past the most a fix moves, null without anchors.
static func _float_arc(x: X, g: Dictionary) -> Variant:
	var f0 := x.m.f0; var a: int = g.first; var b: int = g.last; var y := PackedFloat64Array(); var gravity := 9.81 / (x.m.fps * x.m.fps); var i: int = g.subject.find(" f"); var hips: int = x.index.Hips
	var span := RegEx.create_from_string(" f(\\d+)-f(\\d+)").search(g.subject) if i >= 0 else null
	if span != null: a = int(span.get_string(1)); b = int(span.get_string(2))
	for fr: Dictionary in x.m.frames: y.append(fr.s.P[hips].y)
	var arc: Variant = Arc.arc(y, a - f0, b - f0, gravity)
	if arc == null:
		var p: Variant = Arc.prescription(y, a - f0, b - f0, gravity)
		if p != null: p.from = a - 1; p.to = b + 1; return {"presc": p}
		return null
	var dy_at := func(f: int) -> float: var at: int = f - f0 - arc.from - 1; return JS.round_to(arc.delta[at], 4) if at >= 0 and at < arc.delta.size() else 0.0
	return {"f": arc.worst + f0, "dy": dy_at.call(arc.worst + f0), "from": arc.from + f0, "to": arc.to + f0, "dy_at": dy_at, "keys": Arc.arc_frames(arc).map(func(q: int) -> Dictionary: return {"f": q + f0, "dy": dy_at.call(q + f0)})}

## The root keys moved up or down by the arc: the user's root key within 2 frames moves by the arc at its own frame, else a key is added; the
## anchors get their own height unless a root key sits near them.
static func _arc_ops(x: X, user: Dictionary, arc: Dictionary) -> Array:
	var keys: Array = user.get("keys", []) if user.get("keys") is Array else []; var ops: Array = [] if user.get("keys") is Array else [{"op": "add", "path": "/keys", "value": []}]; var used := {}
	var rooted := func(k: Variant) -> bool: return k is Dictionary and k.get("set") is Dictionary and k.set.get("root") is Array
	for at: Dictionary in arc.keys:
		var i := -1
		for j in keys.size(): if rooted.call(keys[j]) and keys[j].set.root.size() == 3 and absf(keys[j].f - at.f) <= 2 and keys[j].f > arc.from and keys[j].f < arc.to: i = j; break
		if used.has(i): continue
		var r: Variant = keys[i].set.root if i >= 0 else Patch.plain(x.fr(at.f).c.get("root"))
		if not r is Array: continue
		if i >= 0: used[i] = true
		var value: Array = Patch.round4([r[0], r[1] + (arc.dy_at.call(int(keys[i].f)) if i >= 0 else at.dy), r[2]])
		ops.append({"op": "replace", "path": "/keys/%d/set/root" % i, "value": value} if i >= 0 else {"op": "add", "path": "/keys/-", "value": {"f": at.f, "set": {"root": value}}})
	for f: int in [arc.from, arc.to]:
		var root: Variant = Patch.plain(x.fr(f).c.get("root"))
		if root is Array and not keys.any(func(k: Variant) -> bool: return rooted.call(k) and absf(k.f - f) <= 2): ops.append({"op": "add", "path": "/keys/-", "value": {"f": f, "set": {"root": Patch.round4(root)}}})
	return ops

## The knee pole (body frame, unit) that bends leg `side` toward its front at f: the knee's front on the hip-ankle line, moved along that line
## until it faces forward enough for the spec check; ZERO when none does.
static func _knee_pole(x: X, side: String, f: int) -> Vector3:
	var fr := x.fr(f); var c: Dictionary = fr.c; var u := M.norm(x.joint(f, side + "Foot") - x.joint(f, side + "UpLeg")); var front := Checks.knee_front(x.sk, fr.s, side, u)
	if front == Vector3.ZERO: return Vector3.ZERO
	var tilt: Variant = Pose.tilt_frame(c.get("yaw", 0.0), c.get("pitch", 0.0), c.get("roll", 0.0)); var body: Basis = tilt.R if tilt != null else M.ry(c.get("yaw", 0.0)); var p := front * body; var along := u * body; var up := signf(along.z) if along.z != 0 else 1.0
	for t: float in [0.0, 0.5, 1.0, 2.0, 4.0]: var q := p + along * (t * up); if q.z >= POLE_BACK * q.length(): return M.norm(q)
	return Vector3.ZERO

static func reach(x: X, g: Dictionary) -> Variant:
	var limb: String = g.subject.get_slice("_", 0); var k: String = g.subject.right(1); var f: int = g.worstFrame; var need: float = g.worst + 0.002; var diag: Dictionary = x.fr(f).diag; var side: String = X.SIDES[k]
	if limb == "leg":
		var foot := "foot_" + k; var fold: Variant = diag.get("leg_fold_" + k); var t: Vector3 = x.fr(f).c.get(foot, Vector3.ZERO)
		if fold: return Knee.knee_fold_hint(x, k, f, Knee.knee_why("the ankle target is %s m inside the shin's reach: " % F.m3(g.worst), fold), t)
		var h := x.joint(f, side + "UpLeg"); var v := t - h; var r: float = v.length() - g.worst; var disc := v.y * v.y - v.dot(v) + r * r; var flat := Vector3(v.x, 0, v.z); var move := M.norm(-v) * need
		var alt := "or root down %s m%s" % [F.m3(-v.y - sqrt(disc) + 0.002), " (fix.reach does this when on)" if g.worst <= 0.05 else ""] if disc >= 0 else "or root %s m toward the foot (the foot is %s m sideways of the hip: the root and foot keys disagree)" % [F.vec(M.norm(flat) * (flat.length() - r * 0.95)), F.m3(flat.length())]
		return Contact.hinted(x.cause(foot, f), "%s: move %s m toward the hip at f%d, %s" % [foot, F.vec(move), f, alt], {"channel": foot, "f": f, "delta": move})
	var dir := M.norm(x.joint(f, side + "Hand") - x.joint(f, side + "Arm")); var fold: Variant = diag.get("arm_fold_" + k)
	# a target nearer the shoulder than the elbow folds: out from the shoulder, or the body back from it
	if fold:
		var out := Contact.move_hint(x, "hand_" + k, f, dir * need, " (the hand target is %s m inside the forearm's reach: the elbow would fold %sdeg; it bends to %ddeg and stops at %ddeg)" % [F.m3(g.worst), F.whole(fold), L.ELBOW_FOLD, L.ELBOW_STOP])
		return Contact.hinted(out.cause, "%s, or bring root %s m back from it" % [out.hint, F.vec(Vector3(-dir.x, 0, -dir.z) * need)], out.get("fix"))
	var r := Contact.move_hint(x, "hand_" + k, f, dir * -need); var d := x.hand(k, f); var a: Variant = x.anchor(d.anchor)
	# a hand on a point the scene or the spec pins stays: the body comes closer
	var pinned: bool = d.anchor != "" and ((a != null and a.get("kind") == "object") or "\"anchor:%s\"" % d.anchor in JSON.stringify([x.spec.get("goals", []), x.spec.get("checks", {}).get("contacts", [])]))
	var fit: Dictionary = x.spec.fits[d.fit] if d.fit >= 0 else {}; var own: Dictionary = fit.get("effector", {}); var eff: Variant = diag.get("props", {}).get(own.prop, {}).get(own.get("point")) if own.get("prop") else null
	# a fit pushes the wrist target far past reach; the body comes as far as the effector is short
	var gap: float = (eff - _point_on(x, x.fr(f), "anchor:" + d.anchor) - Carried.opt_vec(fit, "offset")).length() + 0.01 if eff is Vector3 else need
	var body: Variant = Goal.body_move(x, k, f, minf(need, gap)) if pinned else null
	if body != null: return Contact.hinted(r.cause, "%s (out of reach by %s m), or %s" % [body.hint, F.m3(g.worst), r.hint], body.fix)
	return Contact.hinted(r.cause, "%s (out of reach by %s m), or bring root %s m closer" % [r.hint, F.m3(g.worst), F.vec(Vector3(dir.x, 0, dir.z) * need)], r.get("fix"))

static func knee(x: X, g: Dictionary) -> Dictionary:
	var k := _side(g.subject); var side: String = X.SIDES[k]; var f: int = g.worstFrame; var h := x.joint(f, side + "UpLeg"); var kn := x.joint(f, side + "Leg"); var a := x.joint(f, side + "Foot"); var foot := "foot_" + k
	if "backward" in g.subject:
		var pole := _knee_pole(x, side, f); var conv := "a knee pole is +z forward, +x the character's left"
		if pole == Vector3.ZERO: return Contact.hinted(x.cause("knee_" + k, f), "knee_%s: the knee bends away from its front at f%d; key a pole toward the front of the knee there (%s)" % [k, f, conv])
		return Contact.hinted(x.cause("knee_" + k, f), "knee_%s: key %s (body frame: the knee's front, the hips' forward down the leg) at f%d; %s" % [k, F.vec(pole), f, conv], {"channel": "knee_" + k, "f": f, "value": pole})
	# past the stop: this pose came from outside the solver
	if " folds " in g.subject: return Knee.knee_fold_hint(x, k, f, " (the knee folds %sdeg, past its %sdeg stop; it bends freely to %ddeg)" % [F.m3(g.worst), JS.num(g.limit), L.KNEE_FOLD], a)
	var p := (kn - h).length(); var q := (a - kn).length(); var want := sqrt(p * p + q * q - 2.0 * p * q * cos(deg_to_rad(180.0 - (g.limit - 5.0)))); var delta := M.norm(a - h) * (want - (a - h).length())
	return Contact.hinted(x.cause(foot, f), "%s: move %s m away from the hip at f%d (the knee folds %s deg, limit %s)" % [foot, F.vec(delta), f, F.m3(g.worst), JS.num(g.limit)], {"channel": foot, "f": f, "delta": delta})

static func elbow(x: X, g: Dictionary) -> Dictionary:
	var k := _side(g.subject); var side: String = X.SIDES[k]; var f: int = g.worstFrame; var a := x.joint(f, side + "Arm"); var e := x.joint(f, side + "ForeArm"); var w := x.joint(f, side + "Hand")
	return Contact.move_hint(x, "hand_" + k, f, M.norm(w - a) * (L.reach_at((e - a).length(), (w - e).length(), L.ELBOW_FOLD) - (w - a).length()), " (the elbow folds %sdeg, past its %sdeg stop; it bends freely to %ddeg)" % [F.m3(g.worst), JS.num(g.limit), L.ELBOW_FOLD])

static func flip(x: X, g: Dictionary) -> Variant:
	var side := "Left" if g.subject.begins_with("Left") else "Right"; var limb: String = g.subject.trim_prefix(side).get_slice(" ", 0)
	if not LIMBS.has(limb): return null
	var f: int = g.worstFrame; var k := _side(side); var of: Array = LIMBS[limb]; var gap := 1; var i: int = g.subject.find(" over "); var diag: Dictionary = x.fr(f).diag
	if i >= 0 and g.subject.ends_with(" frames"): gap = int(g.subject.substr(i + 6))
	# an elbow on its stop: the target passes near the shoulder and the stopped hand swings round it, whatever the pole
	var hold: Variant = diag.get("hold_" + k); var held_fold: Variant = hold.get("fold") if hold is Dictionary else null; var asked: Variant = diag.get("arm_fold_" + k, held_fold) if limb == "ForeArm" else null
	if asked:
		var held := ""
		if held_fold: for id: String in x.objects(): if x.objects()[id].get("keys") and x.hand_of(x.objects()[id].get("prop")) == k: held = id; break
		return Contact.hinted("objects.%s.keys" % held if held != "" else x.cause(x.hand(k, f).ch, f), "the %s the elbow to fold %sdeg at f%d, past its %ddeg stop, so the hand swings round the shoulder on the stop: move %s out from the shoulder (REACH says how far)"
			% ["keys of %s ask" % held if held != "" else "hand target asks", F.whole(asked), f, L.ELBOW_STOP, "the keyed pose" if held != "" else "the target"])
	var bend_at := func(q: int) -> float: return M.angle(x.joint(q, side + of[1]) - x.joint(q, side + of[0]), x.joint(q, side + of[2]) - x.joint(q, side + of[1]))
	# a flip over several frames passed through the straight (or folded) frames between: the straightest names it
	var fb := f - 1 if gap > 1 else f; var bend: float = bend_at.call(fb)
	for q in range(1, gap - 1): var b: float = bend_at.call(f - 1 - q); if b < bend: bend = b; fb = f - 1 - q
	var ch: String = "%s_%s" % [of[3], k]; var prev: Variant = Ch.vec_at(x.m.baked, ch, maxi(0, f - 1)) if x.m.baked.has(ch) else null
	if prev != null and prev.length() < 0.5: return Contact.hinted(x.cause(ch, f), "%s: the pole passes near zero (length %s) at f%d while it turns between opposite keys; add an in-between pole key (e.g. the average direction, normalised) so it turns, not shrinks" % [ch, F.m3(prev.length()), f])
	var straight := "the limb is almost straight at f%d (bend %s deg), so the pole cannot hold it: bring the %s target ~0.02 m toward the %s, or " % [fb, F.m3(bend), "foot" if limb == "Leg" else "hand", "hip" if limb == "Leg" else "shoulder"] if bend < 12 else ""
	return Contact.hinted(x.cause(ch, f), "%s: %skeep the pole on one side through f%d%s" % [ch, straight, f, " (key %s there)" % F.vec(prev) if prev != null else ""], {"channel": ch, "f": f, "value": prev} if prev != null else null)

static func slide(x: X, g: Dictionary) -> Dictionary:
	var k := _side(g.subject); var side: String = X.SIDES[k]; var key := "heel" if "heel" in g.subject else "ball"; var from := maxi(0, g.first - 1); var to: int = g.last; var b := x.m.baked; var foot := "foot_" + k; var fyaw := "fyaw_" + k
	var at := func(f: int) -> Vector2: var p: Vector3 = G.sole_points(x.sk, x.fr(f).s, side)[key]; return Vector2(p.x, p.z)
	var slid: float = (at.call(to) - at.call(from)).length(); var hold: Variant = Ch.vec_at(b, foot, from) if b.has(foot) else null
	# the ankle stays and the foot turns flat on the floor: the turn is the slide
	if b.has(fyaw) and hold != null:
		var moved: Vector3 = Ch.vec_at(b, foot, to) - hold; var a := Ch.num_at(b, fyaw, from); var c := Ch.num_at(b, fyaw, to)
		if Vector2(moved.x, moved.z).length() < slid / 2.0 and absf(c - a) > 1:
			return Contact.hinted(x.cause(fyaw, g.worstFrame), "%s: the flat foot turns %s -> %s deg over f%d-f%d and the %s slides %s m; key %s %s at f%d so it turns once the foot is up, or lift the heel first (fpitch_%s +) so it pivots on the ball" % [fyaw, F.m3(a), F.m3(c), from, to, key, F.m3(slid), fyaw, F.m3(a), to, k], {"channel": fyaw, "f": to, "value": a})
	return Contact.hinted(x.cause(foot, g.worstFrame), "%s: hold it still over f%d-f%d%s; the %s slides %s m%s" % [foot, from, to, " (key %s at both ends)" % F.vec(hold) if hold != null else "", key, F.m3(slid), "; fix.slide locks this when on" if slid < 0.01 else ""], {"channel": foot, "f": to, "value": hold} if hold != null else null)

static func floating(x: X, g: Dictionary) -> Dictionary:
	var base := "over f%d-f%d lower the root or key foot_l/foot_r back onto the ground, the floor or the top of an object under the foot (the ankle stands %s m above it); a jump needs the hips to rise and fall; a seat or ledge the hips rest on goes in checks.supports (a foot on an object's top needs none)" % [g.first, g.last, JS.num(G.ankle_y(x.sk))]
	var arc: Variant = _float_arc(x, g)
	if arc == null: return Contact.hinted(x.cause("root", g.worstFrame), base)
	if arc.has("presc"):
		var p: Dictionary = arc.presc; var other := ", or %s the air run to %d frames for this apex (%s m)" % ["shorten" if p.fits < p.frames else "lengthen", p.fits, JS.fixed(p.height, 2)] if p.fits >= 2 and p.fits != p.frames else ""
		return Contact.hinted(x.cause("root", g.worstFrame), "hips held %s m %s a ballistic arc over %d frames (f%d-f%d): either %s the apex to %s m above takeoff%s; or %s" % [JS.fixed(absf(p.off), 2), "below" if p.off > 0 else "above", p.frames, p.from, p.to, "raise" if p.apex > p.height else "lower", JS.fixed(p.apex, 2), other, base])
	var f: int = arc.f; var dy: float = arc.dy; var along := " (keys at %s follow the arc)" % ", ".join(arc.keys.map(func(k: Dictionary) -> String: return "f%d %s" % [k.f, F.vec(Vector3(0, k.dy, 0))])) if arc.keys.size() > 1 else ""
	return Contact.hinted(x.cause("root", f), "hips should be %s cm %s at f%d (ballistic arc from f%d to f%d): root %s m there%s; or %s" % [F.whole(absf(dy) * 100.0), "lower" if dy < 0 else "higher", f, arc.from, arc.to, F.vec(Vector3(0, dy, 0)), along, base], {"channel": "root", "f": f, "delta": Vector3(0, dy, 0), "ops": func(user: Dictionary) -> Array: return _arc_ops(x, user, arc)})

## The spec's own check a group names, or null.
static func _check(x: X, kind: String, g: Dictionary) -> Variant:
	for c: Dictionary in x.spec.get("checks", {}).get(kind, []): if g.subject.begins_with("%s:" % c.name): return c
	return null
static func _holder(x: X, ref: String) -> String: return x.hand_of(ref.substr(5).get_slice(".", 0)) if ref.begins_with("prop:") else _side(ref.substr(6))

static func contact(x: X, g: Dictionary) -> Variant:
	var ck: Variant = _check(x, "contacts", g); var f: int = g.worstFrame; var i := x.rel(f)
	if ck == null: return null
	var a: Vector3 = Spec.point_of(x.m, i, ck.point); var b: Vector3 = Spec.point_of(x.m, i, ck.target); var delta := b - a; var k := _holder(x, ck.point); var diag: Dictionary = x.fr(f).diag; var prop: String = ck.point.substr(5).get_slice(".", 0) if ck.point.begins_with("prop:") else ""
	var over := maxf(diag.get("reach_over_" + k, 0.0), diag.get("arm_miss_" + k, 0.0)); var anchor: String = ck.target.substr(7) if ck.target.begins_with("anchor:") else ""; var fits: Array = x.spec.get("fits", []); var fit := -1
	for j in fits.size(): if fits[j].side == k and fits[j].anchor == anchor: fit = j; break
	var r := Contact.move_hint(x, "hand_" + k, f, delta); var cause: String = "fits[%d] (%s -> anchor %s)" % [fit, k, anchor] if fit >= 0 else r.cause; var fold: Variant = diag.get("arm_fold_" + k); var at := anchor if anchor != "" else "the target"
	if over > 0.002 and fold:
		var s := x.joint(f, X.SIDES[k] + "Arm"); var back := M.norm(Vector3(s.x - b.x, 0, s.z - b.z)) * (over + 0.01)
		return Contact.hinted(cause, "inside the forearm's reach by %s m at f%d (the elbow would fold %sdeg; it stops at %ddeg): bring root %s m back from %s, or move the target out from the shoulder" % [F.m3(over), f, F.whole(fold), L.ELBOW_STOP, F.vec(back), at], {"channel": "root", "f": f, "delta": back})
	var to := M.norm(Vector3(delta.x, 0, delta.z)) * (over + 0.01)
	if over > 0.002: return Contact.hinted(cause, "out of reach by %s m at f%d: bring root %s m toward %s, or move the target" % [F.m3(over), f, F.vec(to), at], {"channel": "root", "f": f, "delta": to})
	var more := "; or add fits: [{ side: \"%s\", anchor: \"%s\", effector: %s }]" % [k, anchor, "{ prop: \"%s\", point: \"%s\" }" % [prop, ck.point.get_slice(".", 1)] if prop != "" else "{ joints: [...] }"] if fit < 0 and anchor != "" else ""
	return Contact.hinted(cause, r.hint + more, r.get("fix"))

static func orient(x: X, g: Dictionary) -> Variant:
	var ck: Variant = _check(x, "orient", g); var f: int = g.worstFrame
	if ck == null: return null
	var k := _holder(x, ck.from); var least: float = ck.get("minCos", 0.64); var c0 := Ch.channels_at(x.m.baked, f); var best := {}
	var cosv := func(fr: Dictionary) -> float:
		var along: Vector3 = Vector3.UP if ck.along is String and ck.along == "up" else L.carried(x.sk, fr.s, x.index.Head, Vector3(0, 0, 1)) if ck.along is String and ck.along == "face" else M.norm(M.v3(ck.along))
		return M.norm(_point_on(x, fr, ck.to) - _point_on(x, fr, ck.from)).dot(along)
	var base: float = cosv.call(x.fr(f))
	for t: Array in [["wtwist_", 85.0, 15.0], ["wtwist_", 85.0, -15.0], ["wflex_", 70.0, 15.0], ["wflex_", 70.0, -15.0]]:
		var ch: String = t[0] + k; var now: float = c0.get(ch, 0.0); var value := clampf(now + t[2], -t[1], t[1]); var gain: float = cosv.call(Compile.solve_frame(x.m, _with(c0, ch, value), f)) - base
		if gain > 1e-6 and (best.is_empty() or gain > best.gain): best = {"ch": ch, "value": value, "gain": gain, "now": now, "most": t[1]}
	if best.is_empty(): return Contact.hinted(x.cause("wtwist_" + k, f), "turn the prop another way: wrist twist/flex do not help at f%d (cos %s, needs %s); change elbow_%s or the prop points" % [f, F.m3(base), JS.num(least), k])
	var want := clampf(best.now + (best.value - best.now) * minf(4.0, (least - base + 0.03) / best.gain), -best.most, best.most)
	return Contact.hinted(x.cause(best.ch, f), "%s: key %s deg at f%d (now %s; cos %s, needs %s)" % [best.ch, F.m3(want), f, F.m3(best.now), F.m3(base), JS.num(least)], {"channel": best.ch, "f": f, "value": want})

static func below(x: X, g: Dictionary) -> Variant:
	var ck: Variant = _check(x, "below", g); var f: int = g.worstFrame
	if ck == null: return null
	var ch := "%s_%s" % ["knee" if "Leg" in ck.joint else "elbow", _side(ck.joint)]; var c0 := Ch.channels_at(x.m.baked, f); var pole: Vector3 = c0.get(ch, Vector3(0, -1, -0.3)); var least: float = ck.get("min", 0.08); var best := {}; var ok := {}
	var drop := func(fr: Dictionary) -> float: return fr.s.P[x.index[ck.ref]].y - fr.s.P[x.index[ck.joint]].y
	var base: float = drop.call(x.fr(f))
	# of the poles that are enough the one nearest the current, else the one that lowers it most
	for p: Vector3 in POLES:
		var t := {"p": p, "d": drop.call(Compile.solve_frame(x.m, _with(c0, ch, p), f)), "turn": M.angle(p, pole)}
		if t.d >= least + 0.01 and (ok.is_empty() or t.turn < ok.turn): ok = t
		if best.is_empty() or t.d > best.d: best = t
	if ok.size(): best = ok
	if not best.d > base: return Contact.hinted(x.cause(ch, f), "%s: no pole change lowers %s at f%d; lower the hand target instead" % [ch, ck.joint, f])
	return Contact.hinted(x.cause(ch, f), "%s: key %s (body frame: +y up, +z forward) at f%d (%s %s m below %s -> %s, needs %s)" % [ch, F.vec(best.p), f, ck.joint, F.m3(base), ck.ref, F.m3(best.d), JS.num(least)], {"channel": ch, "f": f, "value": best.p})

static func appear(x: X, g: Dictionary) -> Variant:
	var ck: Variant = _check(x, "appear", g); var f: int = g.worstFrame; var at := 0; var best := INF
	if ck == null: return null
	for q in range(maxi(x.m.f0, f - 24), mini(x.m.f0 + x.m.frames.size() - 1, f + 24) + 1):
		var d: float = (Spec.point_of(x.m, x.rel(q), "joint:" + ck.joint) - Spec.point_of(x.m, x.rel(q), "anchor:" + ck.anchor)).length()
		if d < best: best = d; at = q
	var tol: float = ck.get("tol", 0.035)
	if best <= tol: return Contact.hinted(x.cause(ck.channel, f), "%s: move the step from f%d to f%d (%s %s m from %s there)" % [ck.channel, f, at, ck.joint, F.m3(best), ck.anchor])
	return Contact.hinted(x.cause(ck.channel, f), "%s never gets within %s m of %s near f%d (closest %s m at f%d): hold its weight w_%s_%s at 1 around the switch" % [ck.joint, JS.num(tol), ck.anchor, f, F.m3(best), at, ck.anchor, _side(ck.joint)])
