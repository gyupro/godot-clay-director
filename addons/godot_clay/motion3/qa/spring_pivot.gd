extends RefCounted
## Measured, not judged (observations.spring): a carried spring object whose base, its pivot, is far from the hand.
## Ported from CozyClay 3.3.10 src/motion3/qa/spring-pivot.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const PIVOT_FAR := 0.15

static func spring_pivots(m: Motion) -> Variant:
	var lines := []; var own: Dictionary = m.spec.get("objects", {})
	for id: String in own:
		var o: Dictionary = own[id]
		if not o.get("spring") or not Carried.is_carried(o) or not m.spec.get("props", {}).has(o.prop): continue
		var span := Obj.span_of(m, o); var f := JS.round_i((span[0] + span[1]) / 2.0); var base: Variant = Obj.base_pose_at(m, id, f)
		if base == null: continue
		var d: float = (base.pos - Carried.prop_origin(m.sk, m.spec, Obj.frame_at(m, f).s, o.prop)).length()
		if d >= PIVOT_FAR: lines.append("SPRING_PIVOT %s: base is %.2f m from the hand; the swing pivots there, so put the base at the hand with at/along" % [id, d])
	return lines if lines.size() else null
