extends RefCounted
## Actionable QA: the first groups get a `cause` (the spec element most responsible: a key and channel, an anchor, a fit, a skill) and a `hint`
## (what to change, with a direction and an amount in world metres or degrees, at a frame), from the geometry of the worst frame and the keys
## around it, and the fix as a patch on the spec as sent (patch.gd).
## Ported from CozyClay 3.3.10 src/motion3/qa/explain.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Load := preload("res://addons/godot_clay/motion3/load.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const Patch := preload("res://addons/godot_clay/motion3/qa/patch.gd")
const Contact := preload("res://addons/godot_clay/motion3/qa/hints_contact.gd")
const Moves := preload("res://addons/godot_clay/motion3/qa/hints_motion.gd")
const Objects := preload("res://addons/godot_clay/motion3/qa/hints_object.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/hints_floor.gd")
const Goal := preload("res://addons/godot_clay/motion3/qa/hints_goal.gd")
const Grasp := preload("res://addons/godot_clay/motion3/qa/hints_grasp.gd")
const Reach := preload("res://addons/godot_clay/motion3/qa/key_reach.gd")
const Wrist := preload("res://addons/godot_clay/motion3/qa/wrist_checks.gd")
const Finger := preload("res://addons/godot_clay/motion3/qa/finger_checks.gd")
const Drift := preload("res://addons/godot_clay/motion3/qa/held_drift.gd")
const Flight := preload("res://addons/godot_clay/motion3/qa/flight_checks.gd")
const LIMIT := 16

static func hint_of(x: X, g: Dictionary) -> Variant:
	match g.kind:
		"COLLIDE": var of: PackedStringArray = g.subject.split(" x ", true, 1); return Floor.fingers(x, g, of[0].right(1), of[1]) if of.size() > 1 and of[0] in ["fingers_l", "fingers_r"] else Objects.collide(x, g)
		"GROUND": return Floor.ground(x, g)
		"REACH": return Objects.reach(x, g)
		"GRAB": return Objects.grab(x, g)
		"PERSON": return Contact.person(x, g)
		"CLEARANCE": return Contact.clearance(x, g)
		"FACE": return Contact.face(x, g)
		"BODY": return Contact.body(x, g)
		"SELF": return Contact.own(x, g)
		"OBJECT": return Contact.object(x, g)
		"BALANCE": return Contact.balance(x, g)
		"KNEE": return Moves.knee(x, g)
		"ELBOW": return Moves.elbow(x, g)
		"FLIP": return Moves.flip(x, g)
		"SLIDE": return Moves.slide(x, g)
		"SPEED": return Moves.speed(x, g)
		"POP", "ACC": return Moves.pop(x, g)
		"FLOAT": return Moves.floating(x, g)
		"LENGTH": return {"cause": "compiler", "hint": "a bone changed length: report the spec, this is a compiler fault"}
		"CONTACT": return Moves.contact(x, g)
		"ORIENT": return Moves.orient(x, g)
		"BELOW": return Moves.below(x, g)
		"APPEAR": return Moves.appear(x, g)
		"GOAL": return Goal.goal(x, g)
		"WRIST": return Wrist.wrist_hint(x, g)
		"LOAD": return Load.load_hint(x, g)
		"KEY": return Reach.key_hint(x, g)
		"TELEPORT": return Reach.teleport_hint(x, g)
		"FINGER_GAP": return Grasp.finger_gap(x, g)
		"PALM_OFF": return Grasp.palm_off(x, g)
		"PALM_GAP": return Grasp.palm_gap(x, g)
		"FINGER_PEN": return Grasp.finger_pen(x, g)
		"THUMB_OFF": return Grasp.thumb_off(x, g)
		"TIPS_OFF": return Grasp.tips_off(x, g)
		"SUPPORT": return Grasp.support(x, g)
		"CATCH": return Grasp.catch_late(x, g)
		"FINGER_ROM": return Finger.rom_hint(x, g)
		"FINGER_SELF": return Finger.self_hint(x, g)
		"HELD_OBJECT_DRIFT": return Drift.drift_hint(x, g)
		"DROP": return Flight.drop_hint(x, g)
		"SPIN": return Flight.spin_hint(x, g)
	return null

## Adds cause, hint and patch to the groups (changed in place). user_spec: the spec as sent, which the patches address; null for no patches.
static func explain_groups(m: Motion, spec: Dictionary, groups: Array, user_spec: Variant = null, limit := LIMIT) -> Array:
	if groups.is_empty(): return groups
	var x := X.make(m, spec)
	for g: Dictionary in groups.slice(0, limit):
		var r: Variant = hint_of(x, g)
		if r != null: g.merge(r, true)
	Patch.attach(groups, x, user_spec)
	for g: Dictionary in groups: g.erase("fix")
	return groups
