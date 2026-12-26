extends RefCounted
## Hints for the objects the spec moves: the frame the hand is there to grab, a carried body out of what it is in, a keyed one off its keys.
## Any other COLLIDE or REACH is the body's hint. Ported from CozyClay 3.3.10 src/motion3/qa/hints-object.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Objects := preload("res://addons/godot_clay/motion3/qa/object_checks.gd")
const KeyChecks := preload("res://addons/godot_clay/motion3/qa/key_checks.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const Contact := preload("res://addons/godot_clay/motion3/qa/hints_contact.gd")
const Moves := preload("res://addons/godot_clay/motion3/qa/hints_motion.gd")
const MARGIN := 0.003
const SEARCH := 24

## A fix that moves hand k by delta at f, on whatever drives it there: the hand channel, a fit's offset or a world anchor.
static func _hand_fix(x: X, k: String, f: int, delta: Vector3) -> Variant:
	var d := x.hand(k, f); var a: Variant = x.anchor(d.anchor)
	if d.ch == "hand_" + k: return {"channel": d.ch, "f": f, "delta": delta}
	if d.fit >= 0: return {"path": "/fits/%d/offset" % d.fit, "delta" if x.spec.fits[d.fit].get("offset") else "value": delta}
	return {"path": "/anchors/%s/p" % d.anchor, "delta": delta} if a != null and a.get("kind") == "world" else null

static func _move_hand(x: X, k: String, f: int, delta: Vector3, why: String) -> Dictionary:
	var r := Contact.move_hint(x, "hand_" + k, f, delta, why); var fix: Variant = _hand_fix(x, k, f, delta)
	if fix != null: r.fix = fix
	return r

## True when hand k is on an object anchor on record id, or on a body or group under it, at f.
static func _anchored_on(x: X, k: String, f: int, id: String) -> bool:
	var a: Variant = x.anchor(x.hand(k, f).anchor); var scene: Dictionary = x.m.scene
	return a != null and a.get("kind") == "object" and (a.object == id or id in scene.objects.get(a.object, {}).get("ancestors", []) or id in scene.groups.get(a.object, {}).get("ancestors", []))

## The closest point of a box (base pivot) to p.
static func _closest(box: Dictionary, p: Vector3) -> Vector3:
	var h: Vector3 = box.half; return box.pos + box.R * ((p - box.pos) * (box.R as Basis)).clamp(Vector3(-h.x, 0, -h.z), Vector3(h.x, 2.0 * h.y, h.z))

static func reach(x: X, g: Dictionary) -> Variant: var own: Variant = KeyChecks.key_hint(x, g); return own if own != null else Moves.reach(x, g)

static func grab(x: X, g: Dictionary) -> Dictionary:
	var id: String = g.subject.get_slice(":", 0); var at: int = g.worstFrame; var o: Variant = x.objects().get(id); var cause := "objects.%s.grab" % id; var best := -1; var gap := 0.0; var limit: float = g.limit
	if not Carried.is_carried(o): return Contact.hinted(cause, "%s: move the hand to it by f%d, or set objects.%s.grab to the frame the hand arrives" % [id, at, id])
	for f in range(at - SEARCH, at + SEARCH + 1):
		var d: Variant = Objects.grab_gap(x.m, id, f)
		if d != null and d <= limit and (best < 0 or absi(f - at) < absi(best - at)): best = f; gap = d
	if best >= 0: return Contact.hinted(cause, "%s: set objects.%s.grab to %d (the hand is %s cm from it there, %s cm at f%d)" % [id, id, best, JS.fixed(gap * 100.0, 1), JS.fixed(g.worst * 100.0, 1), at], {"path": "/objects/%s/grab" % id, "value": best})
	var p := Carried.prop_origin(x.sk, x.spec, x.fr(at).s, o.prop); var to := Vector3.INF
	for part: String in Obj.parts_of(x.m.scene, id): var c := _closest(x.m.scene.objects[part], p) - p; if c.length() < to.length(): to = c
	var far := to.length(); var r := _move_hand(x, x.spec.props[o.prop].hand, at, to * ((far - limit / 2.0) / far if far > 1e-9 else 0.0), " (to %s at grab)" % id)
	r.hint += "; or set objects.%s.grab to the frame the hand arrives" % id
	return r

static func collide(x: X, g: Dictionary) -> Variant:
	var of := Contact.halves(g.subject, " x "); var own := x.objects(); var id: String = "" if of.is_empty() else of[1] if Carried.is_carried(own.get(of[1])) else of[0] if Carried.is_carried(own.get(of[0])) else ""
	if id == "": return Contact.collide(x, g)
	var a: String = of[0]; var b: String = of[1]; var o: Dictionary = own[id]; var k: String = x.spec.props[o.prop].hand; var span := Obj.span_of(x.m, o); var need: float = g.worst - g.limit + MARGIN; var f: int = g.worstFrame; var held: bool = f >= span[0] and f <= span[1]
	var found: Variant = Obj.object_boxes_at(x.m, id, f); var boxes: Array = found if found != null else []
	if id == b:
		var cap := Contact.capsule(x, a); var box := {}; var at := Vector3.ZERO; var deep := INF
		if cap.is_empty() or boxes.is_empty(): return null
		for bx: Dictionary in boxes: for q in G.seg_points(x.joint(f, cap[1]), x.joint(f, cap[2])): var d := G.sd_box(q, bx); if d < deep: deep = d; box = bx; at = q
		var n := G.box_normal(at, box); var j := a.right(1) if a.left(-2) in ["hand", "farm", "uarm"] else ""
		# the other hand on what hand k carries rides with it: moving the carry cannot part them, its point moves out
		if held and j != "" and j != k and _anchored_on(x, j, f, id): return Contact.move_hint(x, "hand_" + j, f, n * need, " (out of %s)" % id)
		return _move_hand(x, k, f, n * -need, " (%s off %s)" % [id, a]) if held else Contact.move_hint(x, a, f, n * need, " (out of %s)" % id)
	var ob: Variant = Contact.box_at(x, b, f)
	if ob == null or boxes.is_empty(): return null
	# out on the side it came from: where it was the frame before the hit, or at the grab
	var before: Variant = Obj.object_boxes_at(x.m, id, maxi(span[0], g.first - 1)); var was: Array = before if before != null else boxes; var hit := {"depth": -INF}
	for i in boxes.size(): var h := Objects.box_overlap(boxes[i], ob, was[i].pos - ob.pos); if h.depth > hit.depth: hit = h
	return _move_hand(x, k, mini(f, span[1]), hit.axis * (hit.depth - g.limit + MARGIN), " (%s out of %s)" % [id, b] if held else " (%s is put down in %s; it stays where the hand lets go at f%d)" % [id, b, span[1]])
