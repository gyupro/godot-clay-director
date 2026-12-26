extends RefCounted
## Hints for goals that do not hold: whatever drives the goal's moving side goes by the shortfall. Two causes come first, for moving the hand's
## target cures neither: another anchor weight of that hand is on at the frame, or the arm is at full reach (then the body moves).
## Ported from CozyClay 3.3.10 src/motion3/qa/hints-goal.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Bones := preload("res://addons/godot_clay/motion3/bones.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Goals := preload("res://addons/godot_clay/motion3/qa/goals.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const F := preload("res://addons/godot_clay/motion3/qa/fmt.gd")
const Contact := preload("res://addons/godot_clay/motion3/qa/hints_contact.gd")
const MARGIN := 0.003
const LEAK := 0.02
const BODY_MAX := 0.2

## The body move that brings shoulder k `need` m nearer its hand at f: {delta, hint, fix}, or null when the arm points mostly up or down.
static func body_move(x: X, k: String, f: int, need: float, why := "") -> Variant:
	var v := x.joint(f, X.SIDES[k] + "Hand") - x.joint(f, X.SIDES[k] + "Arm"); var flat := Vector2(v.x, v.z).length() / maxf(v.length(), 1e-9)
	if flat < 0.5: return null
	var delta := M.norm(Vector3(v.x, 0, v.z)) * minf(BODY_MAX, need / flat)
	return {"delta": delta, "hint": "body: move %s m toward the target at f%d, %s (arm %s is at full reach)%s" % [F.vec(delta), f, x.cause("root", f), k, why], "fix": {"channel": "root", "f": f, "delta": delta, "hold": true}}

## Arm k cannot reach its wrist target at f (not a target inside the elbow's fold).
static func at_reach(x: X, k: String, f: int) -> bool:
	var d: Dictionary = x.fr(f).diag
	return d.get("reach_over_" + k, 0.0) > 1e-3 or (d.get("arm_miss_" + k, 0.0) > 2e-3 and not d.get("arm_fold_" + k))

## Another anchor weight of hand k is on while `d` leads it: key it 0 at the goal's last frame when it rises from 0 there, else at f.
static func _leak_hint(x: X, goal: Dictionary, k: String, f: int, why: String) -> Variant:
	var d := x.hand(k, f); var c: Dictionary = x.fr(f).c; var leak := ""; var w := LEAK
	if d.anchor == "": return null
	for ch: String in c: if ch != d.ch and ch.begins_with("w_") and ch.ends_with("_" + k) and ch.length() > 4 and c[ch] > w: leak = ch; w = c[ch]
	if leak == "": return null
	var end: int = goal.at[1] if goal.at is Array else goal.at; var b := x.bracket(leak, f)
	var at := end if b.prev != null and absf(Ch.num_at(x.m.baked, leak, JS.round_i(b.prev.f), 1.0)) <= LEAK and end >= f and not (b.next != null and b.next.f <= end) else f
	var share: float = w / maxf(1.0, c.get(d.ch, 1.0) + w)
	return Contact.hinted(x.cause(leak, f), "%s is %s at f%d, so anchor %s takes %s%% of the hand target from %s: key %s 0 at f%d%s" % [leak, F.m3(w), f, leak.substr(2, leak.length() - 4), F.whole(share * 100.0), d.label, leak, at, why], {"channel": leak, "f": at, "value": 0.0})

## The goal a group reports: the longest name its subject starts with. {goal, name, i}, or {} for none.
static func _goal_of(x: X, g: Dictionary) -> Dictionary:
	var best := {}; var goals: Array = x.spec.get("goals", [])
	for i in goals.size(): var name := Goals.name_of(goals[i], i); if g.subject.begins_with(name + ":") and (best.is_empty() or name.length() > best.name.length()): best = {"goal": goals[i], "name": name, "i": i}
	return best

static func _bare(ref: String) -> String:
	for end: String in [".center", ".top", ".base", ".rim"]: if ref.ends_with(end): return ref.trim_suffix(end)
	return ref

## The body part that moves ref at frame f: hand_<k>, foot_<k>, root, or "" for a still point.
static func _part_of(x: X, ref: String, f: int) -> String:
	var kind := ref.get_slice(":", 0); var rest := ref.substr(kind.length() + 1); var k := ""
	match kind:
		"prop": k = x.hand_of(rest.get_slice(".", 0)); return "hand_" + k if k != "" else ""
		"object":
			var id := _bare(rest)
			# the record that carries it: its own or a group's above it
			for key: String in [id] + x.m.scene.get("objects", {}).get(id, {}).get("ancestors", []): if Obj.in_hand_at(x.objects().get(key), f): k = x.hand_of(x.objects()[key].prop); break
			return "hand_" + k if k != "" else ""
		"landmark": return "root"
		"joint", "bone":
			var bone: String = Bones.resolve_bone(x.sk, rest).bone; var side := "l" if bone.begins_with("Left") else "r" if bone.begins_with("Right") else ""; var limb := bone.trim_prefix("Left").trim_prefix("Right")
			if side != "" and (limb.begins_with("Hand") or limb.begins_with("ForeArm")): return "hand_" + side
			if side != "" and (limb.begins_with("Foot") or limb.begins_with("Toe") or limb.begins_with("Leg")): return "foot_" + side
			return "root"
	return ""

## The fix that moves `part` by delta at f when a channel or a world anchor drives it, else null.
static func _fix_for(x: X, part: String, f: int, delta: Vector3) -> Variant:
	if not part.begins_with("hand_"): return {"channel": part, "f": f, "delta": delta}
	var d := x.hand(part.right(1), f)
	if d.ch == part: return {"channel": d.ch, "f": f, "delta": delta}
	return {"path": "/anchors/%s/p" % d.anchor, "delta": delta} if d.anchor != "" and x.anchor(d.anchor) != null and x.anchor(d.anchor).get("kind") == "world" else null

static func _rank(part: String) -> int: return 2 if part.begins_with("hand_") else 1 if part != "" else 0

## What moves and by how much: [part, delta], hands first, then a body part; a still goal goes back toward its home. [] when nothing does.
static func _plan(x: X, goal: Dictionary, kind: String, f: int, amount: float, from: Variant) -> Array:
	if kind in ["moved", "still"]:
		var part := _part_of(x, goal[kind], f)
		if part == "": return []
		var home: Variant = Goals.moved_home(x.m, goal, from if from != null else 0); var p: Variant = Refs.ref_point(x.m, f, Goals.moved_ref(goal[kind]))
		var away: Vector3 = M.norm(p - home) if p != null and home != null and (p - home).length() > 1e-3 else Vector3.UP
		return [part, away * (-amount if kind == "still" else amount)]
	var refs: Array = Goals.near_refs(x.m.scene, goal) if kind == "near" else goal[kind]; var pa := _part_of(x, refs[0], f); var pb := _part_of(x, refs[1], f)
	var first := _rank(pa) >= _rank(pb); var part := pa if first else pb; var by := amount if first else -amount
	if part == "": return []
	if kind == "above": return [part, Vector3(0, by, 0)]
	var a: Variant = Refs.ref_point(x.m, f, refs[0]); var b: Variant = Refs.ref_point(x.m, f, refs[1])
	return [part, M.norm(b - a) * by] if a != null and b != null else []

static func goal(x: X, g: Dictionary) -> Dictionary:
	var found := _goal_of(x, g); var f: int = g.worstFrame
	if found.is_empty(): return Contact.hinted("goal " + g.subject.get_slice(":", 0), "change the keys around f%d until the goal holds" % f)
	var own: Dictionary = found.goal; var name: String = found.name; var kind: String = Goals.kinds_of(own)[0]; var amount: float = g.worst + MARGIN; var w := Goals.goal_window(x.m, x.spec.goals, found.i)
	if w.has("wait"):
		var both := " and \"%s\"" % own.before if own.has("after") and own.has("before") else ""
		return Contact.hinted("goal " + name, "%s %s: make goal \"%s\" hold%s where this one needs it, or move at" % [name, w.wait, own.get("after", own.get("before")), both])
	var why := " (goal \"%s\" is %s %s %s; needs %s %s)" % [name, F.m3(g.worst), "m/s" if kind == "speed" else "m", "off" if kind == "still" else "short", "<=" if kind in Goals.AT_MOST else ">=", JS.num(Goals.need_of(own, kind))]
	if kind == "speed":
		var part := _part_of(x, own.speed, f)
		return Contact.hinted(x.cause(part, f) if part != "" else "goal " + name, "%s is too slow at f%d: put its keys around f%d closer in time, or farther apart in space%s" % [own.speed, f, f, why])
	var move := _plan(x, own, kind, f, amount, w.get("a"))
	if move.is_empty():
		if not kind in ["still", "moved"]: return Contact.hinted("goal " + name, "neither %s nor %s moves with the body at f%d; name a joint, prop point or held object" % [own[kind][0], own[kind][1], f])
		var ref: String = own[kind]; var id := _bare(ref.trim_prefix("object:"))
		if kind == "still" and ref.begins_with("object:"): return Contact.hinted("objects." + id, "%s moves at f%d, where it should stay: hold its hinge channel or keys until then, or start them later%s" % [id, f, why])
		if kind == "still": return Contact.hinted("goal " + name, "%s moves at f%d and nothing that follows the body moves it; name a joint, prop point or held object%s" % [ref, f, why])
		if not ref.begins_with("object:"): return Contact.hinted("goal " + name, "%s does not move with the body at f%d; name a joint, prop point or held object" % [ref, f])
		return Contact.hinted("objects." + id, "%s is not in a hand at f%d, so nothing moves it: carry it (objects.%s = { prop, grab }) or hinge it" % [id, f, id])
	var part: String = move[0]; var delta: Vector3 = move[1]
	if part.begins_with("hand_"):
		var k := part.right(1); var leak: Variant = _leak_hint(x, own, k, f, why)
		if leak != null: return leak
		var body: Variant = body_move(x, k, f, amount, why) if at_reach(x, k, f) else null
		if body != null: return Contact.hinted(x.cause("root", f), body.hint, body.fix)
	var r := Contact.move_hint(x, part, f, delta, why)
	return Contact.hinted(r.cause, r.hint, _fix_for(x, part, f, delta))
