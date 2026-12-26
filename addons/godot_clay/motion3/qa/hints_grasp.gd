extends RefCounted
## Hints for the grasp kinds: the hand toward the held object or out of it, the grasp its shape takes, a support hold's key, a late catch.
## Where a fit holds a bar is the compiler's, so PALM_GAP says that and gives no patch.
## Ported from CozyClay 3.3.10 src/motion3/qa/hints-grasp.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const Grasp := preload("res://addons/godot_clay/motion3/qa/grasp_checks.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const F := preload("res://addons/godot_clay/motion3/qa/fmt.gd")
const Contact := preload("res://addons/godot_clay/motion3/qa/hints_contact.gd")
const Goal := preload("res://addons/godot_clay/motion3/qa/hints_goal.gd")
const MARGIN := 0.005
const TILT := 10.0

static func _grasp_off(x: X) -> bool: var on: Variant = x.fix_of("grasp"); return on is bool and not on
static func _turn_on() -> Dictionary: return {"cause": "spec.fix.grasp false: the fingers stopped at the preset curl", "hint": "turn grasp physics on (fix.grasp true): the fingers close until they touch and the thing rests in the hand", "fix": {"path": "/fix/grasp", "value": true}}

## [side, id] of "<left|right> <words> <id>", or [].
static func _side_id(subject: String, words: String) -> Array:
	for side: String in ["left", "right"]: if subject.begins_with("%s %s " % [side, words]): return [side, subject.substr(side.length() + words.length() + 2)]
	return []

## The entry of `parts` nearest p.
static func _nearest(parts: Array, p: Vector3) -> Dictionary:
	var best: Dictionary = parts[0]; var d := INF
	for e: Dictionary in parts: var at := Shapes.signed_distance(e, p); if at < d: d = at; best = e
	return best

## When hand k is at full reach just before the grab of carry id the body moves `need` m nearer, or the object does; null when the arm reached.
static func _out_of_reach(x: X, k: String, id: String, need: float) -> Variant:
	var grab: Variant = x.objects().get(id, {}).get("grab"); var f := -1
	if not JS.is_num(grab) or grab != floorf(grab): return null
	for g: int in [int(grab), int(grab) - 1, int(grab) - 2]: if g >= 0 and Goal.at_reach(x, k, g): f = g; break
	if f < 0: return null
	var body: Variant = Goal.body_move(x, k, f, maxf(need, 0.03), " (%s is out of reach: the hand stops at its rim and the fingers cannot close round it; or move %s nearer the body first)" % [id, id]); var cause := "%s out of reach at f%d" % [id, f]
	return Contact.hinted(cause, body.hint, body.fix) if body != null else Contact.hinted(cause, "%s: arm %s is at full reach at f%d; move %s nearer the body, or the body nearer it" % [id, k, f, id])

## The hand moved toward the held object until its palm centre is `keep` m from it; reach: an arm at full reach before the grab says so instead.
static func _hand_toward(x: X, g: Dictionary, words: String, keep: float, why: String, reach := false) -> Variant:
	var of := _side_id(g.subject, words)
	if of.is_empty(): return null
	var k: String = of[0].left(1); var f: int = g.worstFrame; var palm := Grasp._palm_centre(x.sk, x.fr(f).s, k); var parts := Grasp._entries_at(x.m, of[1], f)
	if parts.is_empty(): return null
	var near := _nearest(parts, palm); var need := maxf(0.0, Shapes.signed_distance(near, palm) - keep); var instead: Variant = _out_of_reach(x, k, of[1], need) if reach else null
	return instead if instead != null else Contact.move_hint(x, "hand_" + k, f, Shapes.normal_at(near, palm) * -need, why % of[1])

static func finger_gap(x: X, g: Dictionary) -> Variant:
	return _turn_on() if _grasp_off(x) else _hand_toward(x, g, "fingers off", 0.03, " (onto %s: the fingers reach it from nearer)", true)

## The palm's bones sit about 2 cm under its skin: the palm centre that far from the face presses it.
static func palm_off(x: X, g: Dictionary) -> Variant: return _hand_toward(x, g, "palm off", 0.02, " (the palm onto %s: a palm hold presses the palm, not only the fingertips)")

static func palm_gap(x: X, g: Dictionary) -> Variant:
	var of := _side_id(g.subject, "palm centre off")
	if of.is_empty(): return null
	var id: String = of[1]; var f: int = g.worstFrame; var d := x.hand(of[0].left(1), f); var name: String = d.anchor if d.anchor != "" else "its anchor"; var a: Variant = x.anchor(d.anchor); var grasp: Variant = a.get("grasp") if a != null else null
	return Contact.hinted("anchors.%s%s (the fit holds %s on the fingers' point)" % [name, ".grasp %s" % grasp if grasp else " (no grasp)", id],
		"%s sits on the %s fingers, the palm centre %s cm off it at f%d (a hand on a bar has it within %s cm): where a fit holds a bar is the compiler's; another grasp (power, hook or none) leaves the palm as far off, and moving anchors.%s.local turns the hand round %s and does not seat it in the palm, so report the palm off %s (a compiler limit)"
		% [id, of[0], JS.fixed(g.worst * 100.0, 1), f, JS.fixed(g.limit * 100.0, 0), name, id, id])

static func finger_pen(x: X, g: Dictionary) -> Variant:
	if _grasp_off(x): return _turn_on()
	var of := Contact.halves(g.subject, " into ")
	if of.is_empty() or not x.index.has(of[0]): return null
	var f: int = g.worstFrame; var p := x.joint(f, of[0]); var parts := Grasp._entries_at(x.m, of[1], f)
	return Contact.move_hint(x, "hand_l" if of[0].begins_with("Left") else "hand_r", f, Shapes.normal_at(_nearest(parts, p), p) * (g.worst - g.limit + MARGIN), " (out of %s)" % of[1]) if parts.size() else null

static func thumb_off(x: X, g: Dictionary) -> Variant:
	if _grasp_off(x): return _turn_on()
	var of := _side_id(g.subject, "thumb off")
	if of.is_empty(): return null
	var ch: String = "fingers_" + of[0].left(1)
	return Contact.hinted(x.cause(ch, g.worstFrame), "%s: the thumb is %s cm off it; key %s with the grip (or spherical) preset at 1 while the hand holds it, or set the hand so %s sits in the palm" % [of[1], JS.fixed(g.worst * 100.0, 1), ch, of[1]])

## The ops that remove anchor `name`'s local from the spec as sent (its anchors entry, or the reachGrip define that makes it), or null.
static func _drop_local(user: Dictionary, name: String) -> Variant:
	var own: Variant = user.get("anchors", {}).get(name); var use: Array = user.get("use", [])
	if own is Dictionary and own.has("local"): return [{"op": "remove", "path": "/anchors/%s/local" % name}]
	for i in use.size(): var a: Dictionary = use[i].get("args", {}); if a.get("anchor") == name and a.get("define") is Dictionary and a.define.has("local"): return [{"op": "remove", "path": "/use/%d/args/define/local" % i}]
	return null

static func tips_off(x: X, g: Dictionary) -> Variant:
	var of := _side_id(g.subject, "fingertips not under")
	if of.is_empty(): return null
	var id: String = of[1]; var f: int = g.worstFrame; var name: String = x.hand(of[0].left(1), f).anchor; var a: Variant = x.anchor(name)
	var head := "%s at f%d: %s of 4 %s fingertips under its bottom" % [id, f, JS.num(4.0 - g.worst), of[0]]
	if a != null and a.get("grasp") == "support" and a.get("local"):
		return Contact.hinted("anchors.%s.local" % name, "%s; anchors.%s.local holds the palm %s cm above the bottom: remove it and the compiler puts the hand low on the face, the fingers round the bottom edge" % [head, name, JS.fixed(a.local[1] * 100.0, 0)], {"ops": func(user: Dictionary) -> Variant: return _drop_local(user, name)})
	var clear := Grasp.clearance_at(x.m, id, f); var at: Variant = Obj.object_pose_at(x.m, id, f); var tilt := rad_to_deg(acos(minf(1.0, absf(at.R.y.y)))) if at != null else 0.0; var keys: Array = x.objects().get(id, {}).get("keys", []); var i := 0
	for j in keys.size(): if absf(keys[j].f - f) < absf(keys[i].f - f): i = j
	return Contact.hinted("objects.%s.keys[%d] f%s" % [id, i, JS.num(keys[i].f)] if keys.size() else "objects." + id, "%s, which is %s cm over %s%s; a support hold's hand is the compiler's: key %s level and nearer the chest there, where the arms reach under it"
		% [head, JS.fixed(clear.gap * 100.0, 1), clear.on if clear.on else "the floor", " and tilted %d deg" % JS.round_i(tilt) if tilt >= TILT else "", id])

static func support(x: X, g: Dictionary) -> Variant:
	if _grasp_off(x): return _turn_on()
	var id: String = g.subject.trim_suffix(" not supported"); var o: Variant = x.objects().get(id)
	if id == g.subject or o == null: return null
	var parts := Obj.parts_of(x.m.scene, id); var kind: String = Shapes.shape_of(x.m.scene.objects[parts[0]]).kind if parts.size() else "box"; var grasp := "spherical" if kind == "sphere" else "power" if kind == "cylinder" else "palm"
	var k := x.hand_of(o.get("prop")); var short: Variant = _out_of_reach(x, k, id, 0.03) if k != "" else null
	if short != null: return short
	if o.get("grasp") == grasp: return Contact.hinted("objects.%s.grasp %s" % [id, grasp], "%s rests on the fingers only: hold it nearer the palm (the hand lower under it) or with both hands" % id)
	return Contact.hinted("objects.%s (no grasp for a %s)" % [id, kind], "%s: set objects.%s.grasp to \"%s\" (how a %s is held)" % [id, id, grasp, kind], {"path": "/objects/%s/grasp" % id, "value": grasp})

static func catch_late(x: X, g: Dictionary) -> Variant:
	var id: String = g.subject.get_slice(" missed by", 0); var grab: int = g.worstFrame; var a: Variant = x.anchor(id + "Catch0"); var off := JS.fixed(g.worst * 100.0, 1); var best := -1; var near := INF
	if id == g.subject or not x.objects().has(id): return null
	if a == null or not a.get("p"): return Contact.hinted("objects.%s.grab" % id, "%s: the hand is %s cm from it at f%d; reach it earlier" % [id, off, grab])
	# the frame the flight was at the catch point: the hand came that many frames after it
	for f in range(maxi(0, grab - 30), grab): var at: Variant = Obj.resting_at(x.m, id, f); if at != null: var d: float = (at.pos - M.v3(a.p)).length(); if d < near: near = d; best = f
	var lead := grab - best if best >= 0 else 0; var hint := "%s: the hand gets there %d frame(s) after it passed (%s cm off at f%d); start catchObject %d frame(s) earlier" % [id, lead, off, grab, lead]
	if lead <= 0: return Contact.hinted("use catchObject " + id, hint)
	return Contact.hinted("use catchObject %s f0" % id, hint, {"ops": func(user: Dictionary) -> Variant:
		var use: Array = user.get("use", [])
		for i in use.size(): if use[i].get("skill") == "catchObject" and use[i].get("args", {}).get("object") == id: return [{"op": "replace", "path": "/use/%d/f0" % i, "value": maxf(0.0, use[i].f0 - lead)}]
		return null})
