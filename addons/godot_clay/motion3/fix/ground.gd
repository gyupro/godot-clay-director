extends RefCounted
## Soles on the floor: an ankle target goes up until the foot's lowest sole point is on the floor, eased in and out. The sole's shape
## depends only on fyaw and fpitch, so the lift is measured at the target, not where an out-of-reach leg left the ankle.
## Ported from CozyClay 3.3.10 src/motion3/fix/ground.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const GROUND_EPS := 0.001         # the depth a sole point may keep
const MAX_LIFT := 0.15            # past it the rest stays for QA (GROUND)
const EASE := 2

static func lift_soles(m: Motion) -> Variant:
	var touched := {}; var worst := 0.0
	for k: String in Pose.SIDES:
		var side: String = Pose.SIDES[k]; var ch := "foot_" + k; var ankle: int = m.sk.index[side + "Foot"]; var need := PackedFloat64Array(); var any := false
		if not m.baked.has(ch): continue
		for i in m.frames.size():
			var sp := G.sole_points(m.sk, m.frames[i].s, side); var low: float = minf(sp.heel.y, minf(sp.ball.y, sp.tip.y)) - m.frames[i].s.P[ankle].y + m.baked[ch][1][m.f0 + i]
			need.append(minf(MAX_LIFT, -low - GROUND_EPS)); any = any or need[i] > 0
		if not any: continue
		var lift := Ease.ease_around(need, EASE)
		for i in lift.size(): if lift[i] > 0: m.baked[ch][1][m.f0 + i] += lift[i]; worst = maxf(worst, need[i]); touched[m.f0 + i] = true
	if touched.is_empty(): return null
	Compile.solve(m, touched.keys())
	return {"frames": touched.size(), "max": Ease.round4(worst), "how": "soles lifted onto the floor"}
