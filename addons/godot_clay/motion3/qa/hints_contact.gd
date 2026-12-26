extends RefCounted
## Hints for a body part inside a box, the floor, the head, the torso, the other limb or another person: a world move (direction and amount)
## for whatever drives that part. Ported from CozyClay 3.3.10 src/motion3/qa/hints-contact.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Foot := preload("res://addons/godot_clay/motion3/qa/foot_checks.gd")
const People := preload("res://addons/godot_clay/motion3/qa/people_checks.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const F := preload("res://addons/godot_clay/motion3/qa/fmt.gd")
const Knee := preload("res://addons/godot_clay/motion3/qa/hints_knee.gd")
const Selves := preload("res://addons/godot_clay/motion3/qa/hints_self.gd")
const MARGIN := 0.003
const LIFT_MAX := 0.25             # the most a foot is lifted over a body it went into through a side; higher, it backs out
const GRIP_LIFT := 0.035           # the most a grip's world anchor rises over a box's top its hand went into
const LIMB := {"hand": "Hand", "farm": "ForeArm", "uarm": "Arm"}

static func side_of(name: String) -> String: return "l" if name == "l" or name.ends_with("_l") or name.begins_with("Left") else "r" if name == "r" or name.ends_with("_r") or name.begins_with("Right") else ""
## The two names of "<a><by><b>", or [] when `a` is not one word.
static func halves(subject: String, by: String) -> Array: var i := subject.find(by); return [subject.left(i), subject.substr(i + by.length())] if i > 0 and not " " in subject.left(i) else []
## The box of body id as frame f has it, or null.
static func box_at(x: X, id: String, f: int) -> Variant: return Ground.objects(x.m, x.rel(f)).get(id)
static func capsule(x: X, name: String) -> Array:
	for c: Array in G.capsules_for(x.sk): if c[0] == name: return c
	return []

## The fix that moves anchor `name` of hand k by a world delta at f: its own point, in the frame that point is written in; null for none.
static func _anchor_fix(x: X, name: String, f: int, delta: Vector3, k: String) -> Variant:
	var a: Variant = x.anchor(name); var path := "/anchors/%s/" % name; var fr := x.fr(f)
	if a == null: return null
	match a.get("kind"):
		"world": return {"path": path + "p", "delta": delta}
		"body": return {"path": path + "p", "delta": M.ry(-fr.c.get("yaw", 0.0)) * delta}
		"bone", "segment", "prop", "person": return {"path": path + "offset", "delta": delta}
		"object":
			# local is in the object's axes where that hand's target read it
			var now: Dictionary = fr.duplicate(); now.diag = fr.diag.duplicate(); now.diag.frame = f
			return {"path": path + "local", "delta": delta * (Anchors.object_frame(x.m, a.object, name, now, k).R as Basis)}
	return null

## True when `local` moved by delta, a point in body id's axes from its base, is inside that body (a group: never).
static func _inside_body(x: X, id: String, local: Variant, delta: Vector3) -> bool:
	var o: Variant = x.m.scene.get("objects", {}).get(id)
	if o == null or o.get("half") == null: return false
	var h: Vector3 = o.half; var q: Vector3 = (M.v3(local) if local is Array else Vector3.ZERO) + delta
	return absf(q.x) < h.x and q.y > 0 and q.y < 2.0 * h.y and absf(q.z) < h.z

## The hint for a hand on an object anchor with no fit: the weight puts only the wrist on the point and the hand keeps its own turn, so moving
## the point cures nothing a grasp should; null when the hand has a fit, is not on an object anchor, or carries that object itself.
static func _bare_anchor_hint(x: X, d: Dictionary, k: String, f: int, move: Dictionary, why: String) -> Variant:
	var a: Variant = x.anchor(d.anchor)
	if a == null or a.get("kind") != "object" or d.fit >= 0: return null
	var scene: Dictionary = x.m.scene.get("objects", {}); var fix: Variant = move.get("fix")
	for id: String in [a.object] + scene.get(a.object, {}).get("ancestors", []): if x.hand_of(x.objects().get(id, {}).get("prop")) == k: return null
	var inside: bool = fix != null and fix.get("path") == "/anchors/%s/local" % d.anchor and _inside_body(x, a.object, a.get("local"), fix.delta); var grasp: Variant = a.get("grasp")
	if not grasp and not inside: return null
	var bare := "anchor %s has no fit, so %s puts only the %s wrist on its point and the hand keeps its own turn%s" % [d.anchor, d.ch, "left" if k == "l" else "right", " (grasp %s turns the hand only through a fit)" % grasp if grasp else ""]
	var grip := "put the hand on %s with reachGrip { anchor: \"%s\", side: \"%s\" } over that span (a fit that takes the grasp, closes the fingers and lets the hand touch %s)" % [a.object, d.anchor, k, a.object]
	if inside: return {"cause": move.cause, "hint": "%s: %s; moving the point would put the wrist inside %s%s" % [bare, grip, a.object, why]}
	var out := {"cause": move.cause, "hint": "%s: %s, or %s" % [bare, grip, move.hint]}
	if fix != null: out.fix = fix
	return out

static func hinted(cause: String, hint: String, fix: Variant = null) -> Dictionary: return {"cause": cause, "hint": hint} if fix == null else {"cause": cause, "hint": hint, "fix": fix}

## The hint for moving a body part (a capsule, prop_<name>, hand_<k>, sole_<k>) by `delta` at frame f.
static func move_hint(x: X, part: String, f: int, delta: Vector3, why := "") -> Dictionary:
	var prop := part.begins_with("prop_"); var k := x.hand_of(part.substr(5)) if prop else side_of(part); var label: String; var cause: String; var fix: Variant = null; var shown := delta; var driver := {}; var stem := part.get_slice("_", 0)
	if prop or (stem in LIMB and "_" in part):
		var d := x.hand(k, f); driver = d; label = d.label
		fix = _anchor_fix(x, d.anchor, f, delta, k) if d.anchor != "" else {"channel": d.ch, "f": f, "delta": delta} if d.ch == "hand_" + k else null
		# an object anchor moves its point on the object, never the object
		var a: Variant = x.anchor(d.anchor); var on: String = a.object if a != null and a.get("kind") == "object" else ""
		if on != "" and fix != null: label = "anchors.%s.local (a point on %s, in %s's axes; %s stays)" % [d.anchor, on, on, on]; shown = fix.delta
		cause = "anchor %s%s via %s" % [d.anchor, " (fits[%d])" % d.fit if d.fit >= 0 else "", x.cause(d.ch, f)] if d.anchor != "" else x.cause(d.ch, f)
		# a support hold with no local is the compiler's to place: a local would pin the palm where it says, the fingers off the bottom
		if on != "" and a.get("grasp") == "support" and not a.has("local"):
			return hinted(cause, "%s needs %s m at f%d%s; anchor %s is a support hold the compiler places on %s (the palm low on its side face, the fingers under it): keep it without local, which would pin the palm higher with the fingers off the bottom" % [part, F.vec(delta), f, why, d.anchor, on])
	elif stem in ["shin", "foot", "sole"] and "_" in part: label = "foot_" + k; cause = x.cause(label, f); fix = {"channel": label, "f": f, "delta": delta}
	else:
		# a body held since its key: what placed it moves
		label = "root"; cause = x.cause("root", f); fix = {"channel": "root", "f": f, "delta": delta}
		if cause.begins_with("root held since "): fix.hold = true
	# a key the walk generator wrote: the walk changes, not the key
	var said := " %s " % cause
	if (" walk " in said or " walkTo " in said) and ("step" in cause or "start" in cause or "end" in cause) and not label.begins_with("anchor"):
		return hinted(cause, "walk path: %s needs %s m at f%d%s; change that walk's heading/turnDistance/step (or give one a { range: [lo, hi] })" % [label, F.vec(delta), f, why])
	var move := hinted(cause, "%s: move %s m at f%d%s" % [label, F.vec(shown), f, why], fix); var bare: Variant = _bare_anchor_hint(x, driver, k, f, move, why) if driver.size() else null
	return bare if bare != null else move

## The deepest point of a capsule in a box at frame f.
static func _deepest(x: X, f: int, part: String, box: Dictionary) -> Vector3:
	var c := capsule(x, part); var best := INF; var at := Vector3.ZERO
	for p in G.seg_points(x.joint(f, c[1]), x.joint(f, c[2])): var d := G.sd_box(p, box); if d < best: best = d; at = p
	return at

static func _box_hint(x: X, g: Dictionary, part: String, id: String, need: float) -> Variant:
	var f: int = g.worstFrame; var box: Variant = box_at(x, id, f)
	return move_hint(x, part, f, G.box_normal(_deepest(x, f, part, box), box) * need, " (out of %s)" % id) if box != null and capsule(x, part).size() else null

## A foot in a box: through a side (a toe swung into a riser) it rises over the top, with the way straight out as the other choice; through the
## top it comes out along that face.
static func _foot_hint(x: X, g: Dictionary, part: String, id: String) -> Variant:
	var f: int = g.worstFrame; var got: Variant = box_at(x, id, f)
	if got == null: return null
	var box: Dictionary = got; var probes := Foot.foot_probes(x.sk, x.fr(f).s, "Left" if part.ends_with("_l") else "Right"); var d := Foot.foot_depths(probes, box); var need: float = g.worst - g.limit + MARGIN; var rise := -INF
	if not d.side > 0: return move_hint(x, part, f, G.box_normal(d.top_at, box) * need, " (out of %s's top)" % id) if d.top_at != null else null
	for p in probes: if G.sd_box(p, box) < 0: rise = maxf(rise, 2.0 * box.half.y - ((p - box.pos) * (box.R as Basis)).y)
	rise += MARGIN; var out := G.box_normal(d.side_at, box) * need
	# a step's riser is cleared by lifting the swing; a panel or a wall is left the way the foot came
	if rise > LIFT_MAX: return move_hint(x, part, f, out, " (out of %s's side)" % id)
	var r := move_hint(x, part, f, (box.R as Basis) * Vector3(0, rise, 0), " (over %s's top; its %s m is through a side)" % [id, JS.fixed(g.worst, 3)])
	r.hint += "; a higher lift raises the swing" if r.hint.begins_with("walk path") else "; or move %s m out of that side" % F.vec(out)
	return r

## The points of a hand or prop at frame f that the FACE and BODY checks read.
static func _probes(x: X, f: int, nm: String) -> PackedVector3Array:
	if nm.begins_with("hand_"): var side := "Left" if nm.ends_with("l") else "Right"; return G.seg_points(x.joint(f, side + "Hand"), x.joint(f, side + "HandMiddle3"), 5)
	var out := PackedVector3Array(); var points: Dictionary = x.fr(f).diag.get("props", {}).get(nm.substr(5), {})
	for key: String in points: if points[key] is Vector3 and key != "origin": out.append(points[key])
	return out

## A hand whose reachGrip world anchor sits too low over a scene box's top: that anchor rises by what the hit lacks.
static func _grip_lift(x: X, g: Dictionary, part: String, id: String, need: float) -> Variant:
	if not part in ["hand_l", "hand_r"] or x.objects().get(id) or not (need > 0 and need <= GRIP_LIFT): return null
	var f: int = g.worstFrame; var box: Variant = box_at(x, id, f); var d := x.hand(side_of(part), f); var a: Variant = x.anchor(d.anchor)
	if box == null or a == null or a.get("kind") != "world" or not x.keys(d.ch).any(func(k: Dictionary) -> bool: return k.src.ends_with(" reachGrip")): return null
	return move_hint(x, part, f, Vector3(0, need, 0), " (over %s's top)" % id) if G.box_normal(_deepest(x, f, part, box), box).y > 0.5 else null

## BODY's move: an arm out along the fitted skin where it goes deepest, else a part out of the torso capsule.
static func _body_hint(x: X, g: Dictionary) -> Variant:
	var of := halves(g.subject, " into ")
	if of.is_empty(): return null
	var nm: String = of[0]; var part: String = of[1]; var f: int = g.worstFrame; var s: Sk.State = x.fr(f).s; var stem := nm.left(-2); var body: Variant = Body.body_for(x.sk) if stem in LIMB else null; var need: float = g.worst - g.limit + MARGIN
	if body != null:
		var bone: int = x.index[X.SIDES[nm.right(1)] + LIMB[stem]]; var hit := Body.limb_depth(body, x.sk, s, bone); var out := Body.body_normal(body, s, hit.p, body.skip.get(bone, {})) if hit.p != null else Vector3.ZERO
		if out != Vector3.ZERO:
			var r := move_hint(x, nm, f, out * need, " (out of the %s)" % part)
			if stem != "hand": r.hint += "; or turn elbow_%s away from the %s" % [nm.right(1), part]
			return r
	var cap := capsule(x, part)
	if cap.is_empty(): return null
	var a := x.joint(f, cap[1]); var ab := x.joint(f, cap[2]) - a; var best := INF; var from := Vector3.ZERO
	for p in _probes(x, f, nm): var off := p - (a + ab * clampf((p - a).dot(ab) / ab.dot(ab), 0.0, 1.0)); if off.length() < best: best = off.length(); from = off
	return move_hint(x, nm, f, M.norm(from) * need, " (away from the torso)")

static func collide(x: X, g: Dictionary) -> Variant:
	var of := halves(g.subject, " x ")
	if of.is_empty(): return null
	var part: String = of[0]; var id: String = of[1]; var need: float = g.worst - g.limit + MARGIN
	if part in ["foot_l", "foot_r"]: return _foot_hint(x, g, part, id)
	var lift: Variant = _grip_lift(x, g, part, id, need)
	if lift != null: return lift
	var r: Variant = _box_hint(x, g, part, id, need); var fix: Variant = x.spec.get("fix")
	if r != null and part.left(5) in ["hand_", "farm_"] and not x.fix_of("penetration") and g.worst - g.limit <= 0.05:
		r.hint += "; or fix.penetration: 0.02 pushes shallow hand hits out"
		if not (fix is bool and not fix): r.fix = {"path": "/fix/penetration", "value": 0.02}
	return r

## The part out of the other person's deepest capsule, along the line between their nearest points.
static func person(x: X, g: Dictionary) -> Variant:
	var of := halves(g.subject, " x person:"); var mine := capsule(x, of[0]) if of.size() else []; var p0: Variant = x.m.scene.get("people", {}).get(of[1]) if of.size() else null
	if mine.is_empty() or p0 == null: return null
	var f: int = g.worstFrame; var pts := G.seg_points(x.joint(f, mine[1]), x.joint(f, mine[2])); var hit := {"depth": -INF}
	for c: Array in People.person_capsules(p0, f):
		var cd: Vector3 = c[2] - c[1]; var dd := maxf(cd.dot(cd), 1e-12)
		for p in pts: var q: Vector3 = c[1] + cd * clampf((p - c[1]).dot(cd) / dd, 0.0, 1.0); var depth: float = mine[3] + c[3] - (p - q).length(); if depth > hit.depth: hit = {"other": c[0], "p": p, "q": q, "depth": depth}
	var off: Vector3 = hit.p - hit.q; var away := M.norm(off) if off.length() > 1e-6 else M.norm(Vector3(off.x if off.x != 0 else 1.0, 0, off.z))
	var r := move_hint(x, of[0], f, away * (g.worst - g.limit + MARGIN), " (out of %s's %s)" % [p0.name, hit.other])
	r.hint += "; or, for a touch you mean, checks.allow [{ part: \"%s\", object: \"person:%s\", depth: %s }]" % [of[0], of[1], F.m3(g.worst + MARGIN)]
	return r

static func clearance(x: X, g: Dictionary) -> Variant:
	for k: Dictionary in x.spec.get("checks", {}).get("clearance", []): if g.subject.begins_with("%s:" % k.name): return _box_hint(x, g, k.part, k.object, k.min - g.worst + MARGIN)
	return null

static func ground(x: X, g: Dictionary) -> Dictionary:
	var k := "l" if g.subject.begins_with("Left") else "r"; var f: int = g.worstFrame; var c: Dictionary = x.fr(f).c; var fold: Variant = x.fr(f).diag.get("leg_fold_" + k); var foot := "foot_" + k; var up: float = g.worst + 0.001
	# the knee on its stop left the ankle under its target: raising the foot folds it further, so the root comes up
	if fold: return Knee.knee_fold_hint(x, k, f, Knee.knee_why("the sole is in the floor because the knee is on its stop: ", fold), c.get(foot, Vector3.ZERO))
	var pitch: float = c.get("fpitch_" + k, 0.0); var less := ", or less fpitch_%s (now %s deg; + lifts the heel)" % [k, F.m3(pitch)] if pitch else ""
	return hinted(x.cause(foot, f), "%s: raise %s m at f%d (foot_* is the ankle; it stands %s m above the floor)%s" % [foot, F.m3(up), f, JS.num(G.ankle_y(x.sk)), less], {"channel": foot, "f": f, "delta": Vector3(0, up, 0)})

static func face(x: X, g: Dictionary) -> Dictionary:
	var nm: String = g.subject.trim_suffix(" into head"); var f: int = g.worstFrame; var s: Sk.State = x.fr(f).s; var best := -INF; var at := Vector3.ZERO
	for p in _probes(x, f, nm): var d := G.head_depth(x.sk, s, p); if d > best: best = d; at = p
	var r := move_hint(x, nm, f, M.norm(at - Sk.bone_point(s, x.index.Head, x.sk.landmarks.head_centre)) * (g.worst - g.limit + MARGIN), " (away from the head)")
	r.hint += Selves.self_note(x, g, nm)
	return r

static func body(x: X, g: Dictionary) -> Variant:
	var r: Variant = _body_hint(x, g)
	if r != null: r.hint += Selves.self_note(x, g, halves(g.subject, " into ")[0])
	return r

static func own(x: X, g: Dictionary) -> Dictionary:
	var f: int = g.worstFrame
	if g.subject == "hands overlap":
		var d := M.norm(x.joint(f, "LeftHand") - x.joint(f, "RightHand")); var half: float = (g.worst - g.limit + MARGIN) / 2.0; var r := move_hint(x, "hand_l", f, d * half)
		return hinted(r.cause, "%s; and %s" % [r.hint, move_hint(x, "hand_r", f, d * -half).hint], move_hint(x, "hand_l", f, d * (2.0 * half)).get("fix"))
	var shins: bool = g.subject == "shins touch"; var least := G.leg_gap(x.sk, g.subject); var a := "Leg" if shins else "UpLeg"; var b := "Foot" if shins else "Leg"
	var gap := G.seg_dist(x.joint(f, "Left" + a), x.joint(f, "Left" + b), x.joint(f, "Right" + a), x.joint(f, "Right" + b)); var d := x.joint(f, "Left" + b) - x.joint(f, "Right" + b); d.y = 0.0
	var need := (least - gap + MARGIN) / 2.0; var dir := M.norm(d)
	return hinted(x.cause("foot_l", f), "foot_l: move %s m and foot_r %s m at f%d (%s %s m apart, need %s). Put a knee pole on every sit key: start at x +-0.06 and widen by 0.02 until SELF clears; if KNEE (bends backward) appears, go back one step; the KNEE hint's pole (x 0) is the baseline"
		% [F.vec(dir * need), F.vec(dir * -need), f, "shins" if shins else "thighs", F.m3(gap), JS.num(least)], {"channel": "foot_l", "f": f, "delta": dir * (2.0 * need)})

static func object(x: X, g: Dictionary) -> Variant:
	var of := halves(g.subject, " into "); var ch: Variant = x.objects().get(of[0], {}).get("channel") if of.size() else null; var f: int = g.worstFrame
	if not ch: return null
	var clean := Ch.num_at(x.m.baked, ch, g.first - 1 if g.first > 0 else 0)
	return hinted(x.cause(ch, f), "%s: keep it within %s deg (it reaches %s at f%d, %s m into %s), or move %s" % [ch, F.m3(clean), F.m3(Ch.num_at(x.m.baked, ch, f)), f, F.m3(g.worst), of[1], of[1]], {"channel": ch, "f": f, "value": clean})

static func balance(x: X, g: Dictionary) -> Variant:
	var f: int = g.worstFrame
	if g.subject == "no foot on the ground": return hinted(x.cause("root", f), "at f%d lower foot_l or foot_r onto the ground, the floor or the top of an object under it (the ankle stands %s m above it), or declare checks.supports for the seat the hips rest on" % [f, JS.num(G.ankle_y(x.sk))])
	# the centre of mass toward the support polygon's nearest point, to within limit - 1 cm of it
	var b: Variant = Com.balance_at(x.m, x.rel(f))
	if b == null or b.margin >= 0: return null
	var d: float = -b.margin; var t := (d - minf(d, maxf(0.0, g.limit - 0.01))) / d; var delta := Vector3((b.near.x - b.com.x) * t, 0, (b.near.y - b.com.z) * t)
	return hinted(x.cause("root", f), "root: move %s m at f%d (centre of mass %s, toward the nearest edge of the support polygon), or step a foot under it" % [F.vec(delta), f, Com.offset_words(b)], {"channel": "root", "f": f, "delta": delta})
