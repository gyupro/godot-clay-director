extends RefCounted
## The hips go down, eased over neighbouring frames, until every ankle target is reachable; the wrists clamped by pose.gd are counted.
## Both take misses up to 5 cm only: anything farther is a staging error QA must keep reporting.
## Ported from CozyClay 3.3.10 src/motion3/fix/reach.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const EASE := 6

static func lower_hips(m: Motion) -> Variant:
	if not m.baked.has("root"): return null
	var x := m.sk.index; var p := m.sk.rest_world_pos; var n := m.frames.size(); var need := PackedFloat64Array(); need.resize(n); var frames := 0; var most := 0.0; var touched := []
	for i in n:
		var fr: Dictionary = m.frames[i]; var s: Sk.State = fr.s
		for k: String in Pose.SIDES:
			var side: String = Pose.SIDES[k]
			if not fr.diag.get("leg_miss_" + k, 0.0) > 5e-4 or not fr.c.get("foot_" + k) is Vector3: continue
			var r := 0.999 * ((p[x[side + "Leg"]] - p[x[side + "UpLeg"]]).length() + (p[x[side + "Foot"]] - p[x[side + "Leg"]]).length())
			# down by d so that |v + d up| = r (the smaller root); a miss sideways only gets closer
			var v: Vector3 = fr.c["foot_" + k] - s.P[x[side + "UpLeg"]]; var disc := r * r - v.x * v.x - v.z * v.z; var d := -v.y - sqrt(disc) if disc >= 0 else -v.y
			if d > 0 and d <= Pose.REACH_FIX_MAX: need[i] = maxf(need[i], d + 5e-4)
		if need[i] > 0: frames += 1; most = maxf(most, need[i])
	if frames == 0: return null
	var drop := Ease.ease_around(need, EASE)
	for i in n: if drop[i] > 0: m.baked.root[1][m.f0 + i] -= drop[i]; touched.append(m.f0 + i)
	Compile.solve(m, touched)
	return {"frames": frames, "eased": touched.size(), "max": Ease.round4(most), "how": "hips lowered"}

## The frames whose wrist target was past reach and got the soft clamp.
static func arm_reach(m: Motion) -> Variant:
	var frames := 0; var most := 0.0
	for fr: Dictionary in m.frames: for k: String in Pose.SIDES:
		var over: float = fr.diag.get("reach_over_" + k, 0.0)
		if over > 1e-3: frames += 1; most = maxf(most, over)
	return {"frames": frames, "max": Ease.round4(most), "how": "wrist target clamped to reach"} if frames else null
