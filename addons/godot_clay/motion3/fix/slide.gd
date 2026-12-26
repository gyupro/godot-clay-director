extends RefCounted
## Planted-foot lock: while a heel or ball is planted over the ground under it (ground.gd) and drifts less than 1 cm, the ankle target is
## shifted so the planted point stays where it landed. A pivot (the only point down) is held whatever its drift up to PIVOT_MAX, so the
## foot turns about that point instead of the ankle; it lets go no faster than EASE_STEP a frame.
## Ported from CozyClay 3.3.10 src/motion3/fix/slide.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const MAX_DRIFT := 0.01
const DECAY := 4
const PIVOT_H := 0.03             # a held pivot goes on while its point is under this (a hover, not a step)
const EASE_STEP := 0.02
const PIVOT_MAX := 0.15           # carried farther, the foot is going somewhere: a kneel, a step back

## True when sole point `key` is down and still from index i - 1 to i.
static func planted(sole: Array, i: int, key: String) -> bool:
	var a: float = sole[i][key].y; var b: float = sole[i - 1][key].y
	return a < Checks.LIMITS.plantH and b < Checks.LIMITS.plantH and absf(a - b) < 0.0005

static func lock_feet(m: Motion) -> Variant:
	var n := m.frames.size(); var plants := 0; var pivots := 0; var worst := 0.0; var touched := {}
	for k: String in Pose.SIDES:
		if not m.baked.has("foot_" + k): continue
		var sole := range(n).map(func(i: int) -> Dictionary: return Ground.ground_sole(m, i, Pose.SIDES[k])); var delta := []; delta.resize(n); var i := 1
		while i < n:
			if not planted(sole, i, "ball") and not planted(sole, i, "heel"): i += 1; continue
			# one contact run: the ball wins over the heel; a switch anchors the new point where the last shift put it
			var key := ""; var ref := Vector3.ZERO; var j := i; var most := 0.0; var last := Vector3.ZERO; var pivot := false; var run := []
			while j < n:
				var ball := planted(sole, j, "ball")
				if ball or planted(sole, j, "heel"):
					var on := "ball" if ball else "heel"; pivot = pivot or sole[j]["heel" if ball else "ball"].y >= Checks.LIMITS.plantH
					if on != key: key = on; ref = sole[j - 1][key] + last
				else: break
				last = ref - sole[j][key]; last.y = 0; run.append([j, last]); most = maxf(most, last.length()); j += 1
			if pivot and most >= MAX_DRIFT:
				while j < n and sole[j][key].y < PIVOT_H: last = ref - sole[j][key]; last.y = 0; run.append([j, last]); most = maxf(most, last.length()); j += 1
			if most > 2e-4 and (most < MAX_DRIFT or (pivot and most < PIVOT_MAX)):
				plants += 1; worst = maxf(worst, most)
				if most >= MAX_DRIFT: pivots += 1
				for r: Array in run: delta[r[0]] = r[1]
				var decay := maxi(DECAY, ceili(last.length() / EASE_STEP))
				for q in range(1, decay + 1):
					if j - 1 + q >= n or delta[j - 1 + q] != null: break
					delta[j - 1 + q] = last * (1.0 - Ease.smooth(q / (decay + 1.0)))
			i = j
		for q in n: if delta[q] != null: Ch.add_vec(m.baked, "foot_" + k, m.f0 + q, delta[q]); touched[m.f0 + q] = true
	if plants == 0: return null
	Compile.solve(m, touched.keys())
	var out := {"plants": plants}
	if pivots: out.pivots = pivots
	out.merge({"frames": touched.size(), "max": Ease.round4(worst), "how": "planted heel/ball held in place; turning feet pivot on it" if pivots else "planted heel/ball held in place"})
	return out
