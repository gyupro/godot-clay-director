extends RefCounted
## Swinging feet out of scene bodies: a moving foot whose skin goes into a box moves its ankle target up over the box, or back out
## through the side it entered when the box is too tall. A still foot only comes back up onto a top it sank into; one in a side is the
## stance's. Ported from CozyClay 3.3.10 src/motion3/fix/clear.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Foot := preload("res://addons/godot_clay/motion3/qa/foot_checks.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const EASE := 3
const MAX_LIFT := 0.3
const SWING := 0.008
const MARGIN := 0.006
const PASSES := 3
const FOOT := 0.3                 # no skin of a foot is farther from its ankle

## The ankle move that takes one foot out of one box at one frame, or null.
static func _move_out(probes: PackedVector3Array, box: Dictionary, swinging: bool) -> Variant:
	var d := Foot.foot_depths(probes, box); var side: bool = d.side > Checks.LIMITS.allow
	if not side: return Vector3(0, d.top + MARGIN, 0) if d.top > Checks.LIMITS.groundAllow else null
	# a still foot in a side is left to the stance and QA
	if not swinging: return null
	var top: float = box.pos.y + 2.0 * box.half.y; var low := INF
	for p in probes: if p.y < top: low = minf(low, p.y)
	if absf(box.R.y.y) > 0.99 and is_finite(low) and top - low + MARGIN <= MAX_LIFT: return Vector3(0, top - low + MARGIN, 0)
	# nearest the top or bottom face there is no side to go back out of (the original's zero move there makes the target NaN)
	var n := G.box_normal(d.side_at, box); var h := Vector2(n.x, n.z).length()
	return Vector3(n.x, 0, n.z) / h * (d.side + MARGIN) if h > 0 else null

## {touched, worst} of one pass over both feet.
static func _pass(m: Motion, skip: Dictionary) -> Dictionary:
	var n := m.frames.size(); var touched := {}; var worst := 0.0
	for k: String in Pose.SIDES:
		var ch := "foot_" + k; var side: String = Pose.SIDES[k]
		if not m.baked.has(ch): continue
		var moves := []; var size := PackedFloat64Array()
		for i in n:
			var f := m.f0 + i; var step := (Ch.vec_at(m.baked, ch, mini(m.f0 + n - 1, f + 1)) - Ch.vec_at(m.baked, ch, maxi(m.f0, f - 1))) / 2.0; var swinging := Vector2(step.x, step.z).length() > SWING or absf(step.y) > SWING
			var a: Vector3 = m.frames[i].s.P[m.sk.index[side + "Foot"]]; var best: Variant = null; var probes := PackedVector3Array()
			for b: Dictionary in Ground.spheres(m, i):
				if skip.has(b.id) or (a - b.c).length() > b.r + FOOT: continue
				if probes.is_empty(): probes = Foot.foot_probes(m.sk, m.frames[i].s, side)
				var move: Variant = _move_out(probes, b.box, swinging)
				if move != null and (best == null or move.length() > best.length()): best = move
			moves.append(best); size.append(best.length() if best != null else 0.0)
		var eased := Ease.ease_around(size, EASE)
		for i in n:
			if not eased[i] > 0: continue
			var by: Variant = null
			for r in EASE + 2:
				if by == null and i >= r: by = moves[i - r]
				if by == null and i + r < n: by = moves[i + r]
			if by == null: continue
			var f := m.f0 + i; var at := Ch.vec64_at(m.baked, ch, f); var by_v: Vector3 = by; var v := by_v * (eased[i] / by_v.length())
			Ch.put_vec(m.baked, ch, f, [Ease.round4(at[0] + v.x), Ease.round4(at[1] + v.y), Ease.round4(at[2] + v.z)]); worst = maxf(worst, size[i]); touched[f] = true
	if touched.size(): Compile.solve(m, touched.keys())
	return {"touched": touched, "worst": worst}

static func clear_feet(m: Motion) -> Variant:
	var skip := {}; var all := {}; var worst := 0.0; var own: Dictionary = m.spec.get("objects", {})
	for id: String in own: if own[id] is Dictionary and own[id].get("prop"): skip[id] = true
	for p in PASSES:
		var r := _pass(m, skip)
		if r.touched.is_empty(): break
		all.merge(r.touched); worst = maxf(worst, r.worst)
	return {"frames": all.size(), "max": Ease.round4(worst), "how": "swinging feet moved out of scene bodies: over the box, or back out of a tall one"} if all.size() else null
