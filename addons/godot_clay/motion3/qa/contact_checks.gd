extends RefCounted
## Held prop points in the torso, the two hands in each other, and scene objects the spec moves passing through the rest of the scene.
## Ported from CozyClay 3.3.10 src/motion3/qa/contact-checks.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Settle := preload("res://addons/godot_clay/motion3/settle.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const PROP_R := 0.004

## The prop points of a frame but the origins: [[prop, point, position]].
static func prop_points(diag: Dictionary) -> Array:
	var out := []; var props: Dictionary = diag.get("props", {})
	for pn: String in props: for k: String in props[pn]: if props[pn][k] is Vector3 and k != "origin": out.append([pn, k, props[pn][k]])
	return out

static func contact_checks(m: Motion, limits: Dictionary, push: Callable, allowed: Callable) -> void:
	var x := m.sk.index; var own: Dictionary = m.spec.get("objects", {}); var moved := own.keys().filter(func(id: String) -> bool: return Carried.moves_record(own[id])); var torso := []; var hand := 0.0
	for c: Array in G.capsules_for(m.sk):
		if c[0].begins_with("torso"): torso.append(c)
		elif c[0] == "hand_l": hand = c[3]
	var both: Variant = allowed.call("hand_l", "hand_r"); var most := maxf(both if both != null else 0.0, limits.hands)
	for f in m.frames.size():
		var p: PackedVector3Array = m.frames[f].s.P; var probes := prop_points(m.frames[f].diag)
		for c: Array in torso:
			var a := p[x[c[1]]]; var ab := p[x[c[2]]] - a; var worst := {}
			for q: Array in probes: worst[q[0]] = maxf(worst.get(q[0], -INF), c[3] + PROP_R - (q[2] - (a + ab * clampf((q[2] - a).dot(ab) / maxf(ab.dot(ab), 1e-12), 0.0, 1.0))).length())
			for pn: String in worst: if worst[pn] > limits.body: push.call("BODY", "prop_%s into %s" % [pn, c[0]], f, worst[pn], limits.body)
		var overlap := 2.0 * hand - G.seg_dist(p[x.LeftHand], p[x.LeftHandMiddle3], p[x.RightHand], p[x.RightHandMiddle3])
		if overlap > most: push.call("SELF", "hands overlap", f, overlap, most)
		if moved.is_empty(): continue
		var objs := Ground.objects(m, f)
		for id: String in moved:
			if not objs.has(id) or objs[id].get("half") == null: continue
			var corners := Settle.corners(objs[id])
			for oid: String in objs:
				var box: Dictionary = objs[oid]
				if oid in moved or box.get("half") == null or box.get("ignore"): continue
				var depth := -INF
				for q in corners: depth = maxf(depth, -G.sd_box(q, box))
				if depth > limits.object: push.call("OBJECT", "%s into %s" % [id, oid], f, depth, limits.object)
