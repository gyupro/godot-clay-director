extends RefCounted
## What a hand closes its fingers on at a frame: the object its grasp reaches for, then the one it carries.
## Ported from CozyClay 3.3.10 src/motion3/compiler/finger-close.js heldFor and carryFingers (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const Vocab := preload("res://addons/godot_clay/motion3/compiler/vocab.gd")
const OPEN_UNTIL := 0.6
const CLOSED_AT := 0.9

static func _closing(w: float) -> float: var t := clampf((w - OPEN_UNTIL) / (CLOSED_AT - OPEN_UNTIL), 0.0, 1.0); return t * t * (3.0 - 2.0 * t)

## {entries, stops?, weight, preset} hand k closes on at frame f with channels c on pose s, or null when it reaches for nothing.
static func held_for(m: Motion, c: Dictionary, f: int, k: String, s: Sk.State) -> Variant:
	var best: Variant = null; var own: Dictionary = c.get("fingers_" + k, {})
	for fit: Dictionary in m.spec.get("fits", []):
		var a: Variant = m.spec.get("anchors", {}).get(fit.anchor); var w: float = c.get("w_%s_%s" % [fit.anchor, k], 0.0)
		if fit.side != k or not (a is Dictionary and a.get("kind") == "object" and a.get("grasp")) or not w > 1e-4 or (best != null and best.weight >= w) or Obj.hand_of(m, a.object, f) == k: continue
		# a disc's rim socket (a steering wheel) is drawn as a solid disc: the hand keeps its rim grip
		var sock: Variant = m.sockets.get(fit.anchor)
		if sock != null and sock.rim: continue
		var at := Obj.objects_at(m, f); var entries := Obj.parts_of(m.scene, a.object).map(func(p: String) -> Dictionary: return at[p]); var grip := 0.0
		for p: String in own: grip += 0.0 if p == "relaxed" else float(own[p])
		if entries.size(): best = {"entries": entries, "weight": _closing(w) * minf(1.0, grip), "preset": own}
	return best if best != null else _carried_for(m, c, f, k, s)

static func _grasp_of(m: Motion, o: Dictionary, id: String) -> String:
	if o.has("grasp"): return o.grasp
	var parts := Obj.parts_of(m.scene, id); var kind: String = Shapes.shape_of(m.scene.objects[parts[0]]).kind if parts.size() == 1 else "box"
	return "spherical" if kind == "sphere" else "power" if kind == "cylinder" else "palm"

## The finger preset weights of hand k: the channel's, with a seated carry's grasp preset held on from its grab to its release.
static func carry_fingers(m: Motion, c: Dictionary, f: int, k: String) -> Variant:
	var own: Variant = c.get("fingers_" + k); var objects: Dictionary = m.spec.get("objects", {})
	for id: String in objects:
		var o: Variant = objects[id]
		if not Seat.seats_in_hand(m.spec, o, m.scene, id) or m.spec.get("props", {}).get(o.prop, {}).get("hand") != k: continue
		var span := Obj.span_of(m, o); var on := minf(1.0, float(f - span[0]) / Seat.SETTLE)
		if o.has("release"): on = minf(on, float(span[1] - f) / Seat.SETTLE)
		if not on > 0: continue
		var preset: String = Vocab.GRASP_FINGERS[_grasp_of(m, o, id)]; var out: Dictionary = own.duplicate() if own != null else {}
		out[preset] = maxf(out.get(preset, 0.0), on)
		return out
	return own

## A carry on the grasp path hand k holds at frame f, at its seat on pose s, with the bodies near it as stops.
static func _carried_for(m: Motion, c: Dictionary, f: int, k: String, s: Sk.State) -> Variant:
	var objects: Dictionary = m.spec.get("objects", {})
	for id: String in objects:
		var o: Variant = objects[id]
		if not Seat.seats_in_hand(m.spec, o, m.scene, id) or m.spec.get("props", {}).get(o.prop, {}).get("hand") != k: continue
		var span := Obj.span_of(m, o)
		if f < span[0] or f > span[1] or (m.hold and m.hold.attaching.has(id)): continue
		var parts := Obj.parts_of(m.scene, id); var entries := []; var near := []; var at := Obj.objects_at(m, f)
		for p: String in parts: var e: Dictionary = m.scene.objects[p].duplicate(); e.merge(Obj.object_pose_at(m, p, f, {"s": s, "diag": {}, "c": c}), true); entries.append(e)
		for key: String in at:
			var e: Dictionary = at[key]
			if not key in parts and not e.has("carried") and entries.any(func(h: Dictionary) -> bool: return (h.pos - e.pos).length() < 0.25 + e.half.length()): near.append(e)
		if entries.size(): return {"entries": entries, "stops": near, "weight": 1.0, "preset": carry_fingers(m, c, f, k)}
	return null
