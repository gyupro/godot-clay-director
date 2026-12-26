extends RefCounted
## HELD_OBJECT_DRIFT: an object that moves while the hand that holds it is far from its grip point; not within LET_GO frames of a release.
## Ported from CozyClay 3.3.10 src/motion3/qa/held-drift.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const DRIFT := 0.25
const MOVE := 0.002
const LET_GO := 6
const HOLD := 0.99
const SIDE := {"l": "Left", "r": "Right"}

## The anchor name and hand of weight channel ch when it is an object anchor of id, else [].
static func _anchor_of(anchors: Dictionary, id: String, ch: String) -> Array:
	if not ch.begins_with("w_") or not (ch.ends_with("_l") or ch.ends_with("_r")): return []
	var name := ch.substr(2, ch.length() - 4); var a: Variant = anchors.get(name)
	return [name, ch.right(1)] if a != null and a.get("kind") == "object" and a.object == id else []

## The object anchors of id a hand leads with at channels c: [{name, k, ch}].
static func holds_of(anchors: Dictionary, id: String, c: Dictionary) -> Array:
	var out := []
	for ch: String in c: var a := _anchor_of(anchors, id, ch); if a.size() and c[ch] >= 0.5: out.append({"name": a[0], "k": a[1], "ch": ch})
	return out

## The frames a hand lets go of id: its release key, and the last frame at hold weight before each anchor of it falls under 0.5.
static func _let_go_frames(m: Motion, id: String, anchors: Dictionary) -> Array:
	var at := []; var release: Variant = m.spec.objects[id].get("release"); var chs := {}
	if JS.is_num(release): at.append(float(release))
	for fr: Dictionary in m.frames: for ch: String in fr.c: if not chs.has(ch): chs[ch] = _anchor_of(anchors, id, ch).size() > 0
	for ch: String in chs:
		if not chs[ch]: continue
		var held := -1
		for i in m.frames.size():
			var w: float = m.frames[i].c.get(ch, 0.0)
			if w >= HOLD: held = i + m.f0
			elif w < 0.5 and held >= 0: at.append(float(held)); held = -1
	return at

static func held_drift_issues(m: Motion) -> Array:
	var anchors: Dictionary = m.spec.get("anchors", {}); var issues := []; var x := m.sk.index
	for id: String in m.spec.get("objects", {}):
		var let_go := _let_go_frames(m, id, anchors); var prev: Variant = null
		for i in m.frames.size():
			var f := i + m.f0; var boxes: Variant = Obj.object_boxes_at(m, id, f); var now: Variant = boxes[0].pos if boxes else null
			var moved: bool = prev != null and now != null and (now - prev).length() > MOVE; prev = now
			if not moved or let_go.any(func(l: float) -> bool: return f > l and f <= l + LET_GO): continue
			var fr: Dictionary = m.frames[i]; var s: Sk.State = fr.s; var carrier := Obj.hand_of(m, id, f); var best := INF
			var palm := func(k: String) -> Vector3: return (s.P[x[SIDE[k] + "HandIndex2"]] + s.P[x[SIDE[k] + "HandMiddle2"]]) * 0.5
			if carrier != "":
				for b: Dictionary in boxes: best = minf(best, G.sd_box(palm.call(carrier), b))
				best = maxf(0.0, best)
			for h: Dictionary in holds_of(anchors, id, fr.c):
				var diag: Dictionary = fr.diag.duplicate(); diag.frame = f; var error := m.error; var p := Anchors.resolve_anchor(m, h.name, s, diag, fr.c)
				# an anchor that cannot be resolved here holds nothing
				if m.error != error: m.error = error; continue
				best = minf(best, minf((palm.call(h.k) - p).length(), (s.P[x[SIDE[h.k] + "Hand"]] - p).length()))
			if is_finite(best) and best > DRIFT: issues.append(Sev.issue("HELD_OBJECT_DRIFT", "%s: hand %.1f cm from it while it moves" % [id, best * 100.0], i, best, DRIFT))
	return issues

## The object left the hand: the weight to keep, or the carry to make.
static func drift_hint(x: X, g: Dictionary) -> Dictionary:
	var id: String = g.subject.get_slice(":", 0); var holds := holds_of(x.spec.get("anchors", {}), id, x.fr(g.worstFrame).c); var span := "f%d-f%d" % [g.first, g.last]
	var keep := "keep %s and armw_%s at 1 through %s" % [holds[0].ch, holds[0].k, span] if holds.size() else "put a hand on %s through %s" % [id, span]
	return {"cause": x.cause("armw_" + holds[0].k, g.worstFrame) if holds.size() else "objects.%s.keys" % id, "hint": "%s left the hand while it moves (%s): %s, or carry %s (prop + grab/release) so it follows the hand" % [id, span, keep, id]}
