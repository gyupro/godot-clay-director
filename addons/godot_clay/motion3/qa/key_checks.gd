extends RefCounted
## Held-object keys: how far the drawn object is off the pose its keys ask for (REACH "<id>: 6.2 cm off its keys"), and every key as drawn.
## Ported from CozyClay 3.3.10 src/motion3/qa/key-checks.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Keys := preload("res://addons/godot_clay/motion3/object_keys.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Settle := preload("res://addons/godot_clay/motion3/settle.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const HELD_UNITS := "held: per key, deg = the drawn +Y off the asked one (aim, or rot's +Y), cm = the drawn base off pos, got = the drawn +Y (when 1 deg off or more), rot = what an aim key used, lean = the lean a mouth key took by default (give lean 0 to hold aim exactly)"

## The corners of id's part boxes in its root frame.
static func _corners_of(scene: Dictionary, id: String) -> PackedVector3Array:
	var root: Dictionary = Obj.rest_pose(scene, id); var out := PackedVector3Array()
	for p: String in Obj.parts_of(scene, id): var rel := Carried.relative(root, scene.objects[p]); rel.half = scene.objects[p].half; out.append_array(Settle.corners(rel))
	return out

static func key_issues(m: Motion, limits: Dictionary, push: Callable) -> void:
	for id: String in Keys.keyed(m.spec):
		var curve: RefCounted = m.hold.curve_in(m, id); var corners := _corners_of(m.scene, id)
		if corners.is_empty(): continue
		for f in range(maxi(m.f0, ceili(curve.t[0])), mini(m.f0 + m.frames.size() - 1, floori(curve.t[-1])) + 1):
			var want: Dictionary = curve.at(f); var got: Dictionary = Obj.base_pose_at(m, id, f); var off := 0.0
			for c in corners: off = maxf(off, (want.pos + want.R * c - got.pos - got.R * c).length())
			if off > limits.reach: push.call("REACH", "%s: %.1f cm off its keys" % [id, off * 100.0], f - m.f0, off, limits.reach)

## {id: [{f, deg, cm, got?, rot?, lean?}]} in key order, or null when nothing is keyed.
static func held_readings(m: Motion) -> Variant:
	var out := {}
	for id: String in Keys.keyed(m.spec):
		var curve: RefCounted = m.hold.curve_in(m, id); var keys := JS.sorted_by(m.hold.entry(m, id).keys, func(k: Dictionary) -> float: return k.f); var rows := []
		for i in keys.size():
			var k: Dictionary = keys[i]; var got: Dictionary = Obj.base_pose_at(m, id, JS.round_i(curve.t[i])); var y: Vector3 = got.R.y; var want: Vector3 = M.norm(M.v3(k.aim)) if k.get("aim") else M.mat_from_quat(curve.q[i]).y
			var deg := M.angle(want, y); var row := {"f": k.f, "deg": JS.round_to(deg, 1), "cm": JS.round_to(M.v3(k.pos).distance_to(got.pos) * 100.0, 1)}
			if row.deg >= 1: row.got = [y.x, y.y, y.z].map(func(v: float) -> float: return JS.round_to(v, 2))
			if k.get("aim"): row.rot = curve.rots[i]
			if k.get("leaned"): row.lean = k.lean
			rows.append(row)
		out[id] = rows
	return out if out.size() else null

const WRIST_WORDS := {"twist": "twist about the forearm", "flex": "flex", "dev": "deviation (+ toward the thumb)"}

## The hint for a keyed object off its keys: the key nearest the worst frame and why the hand fell short (diag.hold_<k>), or null for any other group.
static func key_hint(x: X, g: Dictionary) -> Variant:
	var id: String = g.subject.get_slice(": ", 0); var o: Variant = x.objects().get(id)
	if not g.subject.ends_with(" cm off its keys") or o == null or not o.get("keys"): return null
	var f: int = g.worstFrame; var hold: Variant = x.fr(f).diag.get("hold_" + x.hand_of(o.get("prop"))); var h: Dictionary = hold if hold is Dictionary else {}; var near := 0; var why := []; var wrist := []; var miss: float = h.get("miss", 0.0)
	for i in o.keys.size(): if absf(o.keys[i].f - f) < absf(o.keys[near].f - f): near = i
	for n: String in AO.WRIST_LIMITS:
		var lim: Array = AO.WRIST_LIMITS[n]; if h.has(n) and (h[n] < lim[0] or h[n] > lim[1]): wrist.append("the wrist %s needs %ddeg (limit %d..%d)" % [WRIST_WORDS[n], JS.round_i(h[n]), lim[0], lim[1]])
	# the arm already swung the elbow and turned the forearm: say so with what the wrist still needs
	if wrist.size(): wrist[-1] += " after the elbow swung %ddeg and the forearm turned" % JS.round_i(h.get("swivel", 0.0))
	var fold: bool = miss > 0.005 and h.has("fold")
	if fold: why.append("the grip is %s cm inside the forearm's reach (the elbow would fold %ddeg; it bends to %ddeg and stops at %ddeg)" % [JS.fixed(miss * 100.0, 1), JS.round_i(h.fold), L.ELBOW_FOLD, L.ELBOW_STOP])
	elif miss > 0.005: why.append("the arm is %s cm short" % JS.fixed(miss * 100.0, 1))
	why += wrist; var key: Dictionary = o.keys[near]
	return {"cause": "objects.%s.keys[%d] f%s" % [id, near, JS.num(key.f)], "hint": "%s at f%d: %s; %s (root, yaw, spine_yaw)%s" % [id, f, ", ".join(why) if why.size() else "the hand cannot hold it there",
		"key a pose farther from the shoulder, or turn or move the body away from it" if fold else "key a pose nearer the hand, or bring the body to it", "" if key.get("aim") and not key.has("roll") else "; an aim key without roll takes the roll the arm holds most easily"]}
