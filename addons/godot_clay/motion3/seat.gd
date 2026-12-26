extends RefCounted
## A carried object rests in the hand that holds it: it slides along the palm normal until the palm and the knuckles just touch it,
## easing there from the grab. Ported from CozyClay 3.3.10 src/motion3/seat.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const TOUCH := 0.002
const PALM := 0.022
const KNUCKLE := 0.012
const NEAR := 0.04
const FAR := 0.15
const STEPS := 12
const SETTLE := 4

static func grasp_on(spec: Dictionary) -> bool:
	var fix: Variant = spec.get("fix"); var own: Variant = fix.get("grasp") if fix is Dictionary else null
	return not (fix is bool and fix == false) and not (own is bool and own == false)

## True when carry o of id rests in its hand: grasp physics on, and a grasp named or an unpinned round body.
static func seats_in_hand(spec: Dictionary, o: Variant, scene: Dictionary, id: String) -> bool:
	if not (o is Dictionary and o.get("prop")) or not grasp_on(spec): return false
	if o.has("grasp"): return true
	var parts := Obj.parts_of(scene, id)
	return not o.has("at") and not o.has("along") and parts.size() == 1 and Shapes.shape_of(scene.objects[parts[0]]).kind != "box"

## The offset (in the palm frame of o's prop) that seats id against the palm.
static func seat_offset(m: Motion, id: String, o: Dictionary, offset: Dictionary) -> Dictionary:
	var seats: Dictionary = m.cache.get_or_add("seats", {}); var key := "%s|%s|%.6f,%.6f,%.6f" % [id, o.prop, offset.pos.x, offset.pos.y, offset.pos.z]
	if seats.has(key): return seats[key]
	var hand: String = m.spec.props[o.prop].hand; var side: String = Carried.SIDES[hand]; var s0 := m.sk.rest_state(); var frame := Carried.carried_pose(m.sk, m.spec, s0, {"prop": o.prop}, true)
	var local := func(joint: String) -> Vector3: return (s0.P[m.sk.index[side + joint]] - frame.pos) * (frame.R as Basis)
	var skin := [[local.call("Hand"), local.call("HandMiddle1"), PALM], [local.call("HandIndex1"), local.call("HandPinky1"), KNUCKLE]]; var parts := []
	var rest: Dictionary = Obj.rest_pose(m.scene, id)
	for p: String in Obj.parts_of(m.scene, id): var e: Dictionary = m.scene.objects[p]; parts.append([e, Carried.relative(rest, e)])
	var depth_at := func(u: float) -> float:
		var d := -INF; var at := {"pos": offset.pos + Vector3(0, u, 0), "R": offset.R}
		for p: Array in parts:
			var e := Carried.compose(at, p[1]); e.half = p[0].half; e.renderer = p[0].get("renderer")
			for h: Array in skin: d = maxf(d, Shapes.capsule_depth(e, h[0], h[1], h[2]))
		return d
	# out of the hand is the palm's side: the frame's +y on the left hand, -y on the right
	var inside: bool = depth_at.call(0.0) > -TOUCH; var sg := (1.0 if hand == "l" else -1.0) * (1.0 if inside else -1.0); var lo := 0.0; var hi := FAR if inside else NEAR
	if inside or depth_at.call(sg * hi) > -TOUCH:
		for i in STEPS:
			var mid := (lo + hi) / 2.0
			if (depth_at.call(sg * mid) > -TOUCH) == inside: lo = mid
			else: hi = mid
	else: lo = 0.0
	seats[key] = {"pos": offset.pos + Vector3(0, sg * (hi if inside else lo), 0), "R": offset.R}
	return seats[key]

## How far into its seat a carried object is at frame f: 0 at the grab, 1 from SETTLE frames on.
static func settle_at(grab: float, f: float) -> float: var t := clampf((f - grab) / SETTLE, 0.0, 1.0); return t * t * (3.0 - 2.0 * t)
static func between(from: Dictionary, to: Dictionary, t: float) -> Dictionary: return {"pos": from.pos + (to.pos - from.pos) * t, "R": to.R}
