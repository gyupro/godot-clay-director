extends RefCounted
## The checks a spec declares: contacts, orient, below, clearance, appear. Ported from CozyClay 3.3.10 src/motion3/qa/spec-checks.js
## (AGPL-3.0-or-later). A point is "joint:Name", "prop:name.point" or "anchor:name"; `when` a weight channel or [f0, f1]. f indexes m.frames.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")

static func point_of(m: Motion, f: int, ref: String) -> Variant:
	var fr: Dictionary = m.frames[f]; var kind := ref.get_slice(":", 0); var rest := ref.substr(kind.length() + 1)
	match kind:
		"joint": var b := m.sk.at(rest); return fr.s.P[b] if b >= 0 else null
		"prop": return fr.diag.get("props", {}).get(rest.get_slice(".", 0), {}).get(rest.get_slice(".", 1) if "." in rest else "")
		"anchor": return Anchors.resolve_anchor(m, rest, fr.s, fr.diag, fr.c)
	m.fail("check point \"%s\"" % ref)
	return null

## The carry in its seat that the hand of prop point `ref` holds at timeline frame f, or "".
static func _seated_in(m: Motion, ref: String, f: int) -> String:
	if not ref.begins_with("prop:"): return ""
	var hand: Variant = m.spec.get("props", {}).get(ref.substr(5).get_slice(".", 0), {}).get("hand"); var own: Dictionary = m.spec.get("objects", {})
	if hand != null: for id: String in own: if Seat.seats_in_hand(m.spec, own[id], m.scene, id) and Obj.hand_of(m, id, f) == hand: return id
	return ""

## The part a contact target holds by when its anchor takes a grasp, or "".
static func _grasp_part(m: Motion, ref: String) -> String:
	var a: Variant = m.spec.get("anchors", {}).get(ref.substr(7)) if ref.begins_with("anchor:") else null
	if a == null or a.get("kind") != "object" or not a.get("grasp"): return ""
	var sock: Variant = m.sockets.get(ref.substr(7))
	return sock.owner if sock != null else a.object

static func active(m: Motion, f: int, when: Variant) -> bool:
	return (f + m.f0 >= when[0] and f + m.f0 <= when[1]) if when is Array else m.frames[f].c.get(when, 0.0) > 0.99 if when else true

## How far contact k's point is from its target at f, m, or null. A grasp's or a seated hold's fingers are on it when they are on its surface.
static func contact_gap(m: Motion, f: int, k: Dictionary) -> Variant:
	var a: Variant = point_of(m, f, k.point); var b: Variant = point_of(m, f, k.target)
	if a == null or b == null: return null
	var held := _grasp_part(m, k.target)
	if held == "": held = _seated_in(m, k.point, f + m.f0)
	var on: Variant = Refs.ref_distance(m, f + m.f0, k.point, "object:" + held) if held != "" else null
	return on if on != null else (a as Vector3).distance_to(b)

static func _along(m: Motion, f: int, along: Variant) -> Vector3:
	return Vector3.UP if along is String and along == "up" else L.carried(m.sk, m.frames[f].s, m.sk.index.Head, Vector3(0, 0, 1)) if along is String else M.norm(M.v3(along))

static func spec_checks(m: Motion, checks := {}) -> Array:
	var issues := []; var push := Sev.pusher(issues); var n := m.frames.size()
	for f in n:
		var p: PackedVector3Array = m.frames[f].s.P
		for k: Dictionary in checks.get("contacts", []): if active(m, f, k.get("when")):
			var e: Variant = contact_gap(m, f, k); var tol: float = k.get("tol", 0.01)
			if e != null and e > tol: push.call("CONTACT", "%s: %.1f cm apart" % [k.name, e * 100.0], f, e, tol)
		for k: Dictionary in checks.get("orient", []): if active(m, f, k.get("when")):
			var a: Variant = point_of(m, f, k.from); var b: Variant = point_of(m, f, k.to); var least: float = k.get("minCos", 0.64)
			if a == null or b == null: continue
			var cosv := M.norm(b - a).dot(_along(m, f, k.along))
			if cosv < least: push.call("ORIENT", "%s: cos %.2f" % [k.name, cosv], f, cosv, least)
		for k: Dictionary in checks.get("below", []): if active(m, f, k.get("when")):
			var drop: float = p[m.sk.index[k.ref]].y - p[m.sk.index[k.joint]].y; var least: float = k.get("min", 0.08)
			if drop < least: push.call("BELOW", "%s: %s only %.1f cm below %s" % [k.name, k.joint, drop * 100.0, k.ref], f, drop, least)
		for k: Dictionary in checks.get("clearance", []): if active(m, f, k.get("frames")):
			var box: Variant = Ground.objects(m, f).get(k.object); var d := Style.capsule_gap(m, f, k.part, box) if box != null else INF
			if d < k.min: push.call("CLEARANCE", "%s: %.1f cm" % [k.name, d * 100.0], f, d, k.min)
	for k: Dictionary in checks.get("appear", []): for f in range(1, n):
		if (m.frames[f - 1].c.get(k.channel, 0.0) > 0.5) == (m.frames[f].c.get(k.channel, 0.0) > 0.5): continue
		var a: Variant = point_of(m, f, "joint:" + k.joint); var b: Variant = point_of(m, f, "anchor:" + k.anchor); var tol: float = k.get("tol", 0.035)
		if a == null or b == null: continue
		var e: float = (a as Vector3).distance_to(b)
		if e > tol: push.call("APPEAR", "%s: switches with the hand %.1f cm from %s" % [k.name, e * 100.0, k.anchor], f, e, tol)
	return issues
