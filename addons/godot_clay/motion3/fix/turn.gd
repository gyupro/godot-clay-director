extends RefCounted
## A planted flat foot keeps its heading: with its heel and ball both down it cannot turn without one of them sliding, so a turn the
## channels ask for waits until the heel or the toes come up, then eases onto the keyed heading at about TURN_RATE degrees a frame.
## Ported from CozyClay 3.3.10 src/motion3/fix/turn.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const Slide := preload("res://addons/godot_clay/motion3/fix/slide.gd")
const TURN_RATE := 6.0
const DECAY := 4
const TOL := 1.0                  # a turn this small moves the heel under 3 mm

## {frames, max deg} of the turns that waited, or null.
static func hold_turns(m: Motion) -> Variant:
	var n := m.frames.size(); var touched := {}; var worst := 0.0; var f0 := m.f0
	for k: String in Pose.SIDES:
		var ch := "fyaw_" + k; var keyed: Variant = m.baked.get(ch, m.baked.get("yaw"))
		if not m.baked.has("foot_" + k) or keyed == null: continue
		var sole := range(n).map(func(i: int) -> Dictionary: return Ground.ground_sole(m, i, Pose.SIDES[k]))
		var flat := func(i: int) -> bool: return i > 0 and i < n and Slide.planted(sole, i, "heel") and Slide.planted(sole, i, "ball")
		var want: PackedFloat64Array = keyed.slice(f0, f0 + n); var yaw := want.duplicate(); var i := 1
		while i < n:
			if not flat.call(i): i += 1; continue
			var held := yaw[i - 1]; var j := i; var turn := 0.0
			while flat.call(j): turn = maxf(turn, absf(yaw[j] - held)); j += 1
			if turn <= TOL: i = j + 1; continue
			worst = maxf(worst, turn)
			for q in range(i, j): yaw[q] = held
			# then onto the keyed heading, as long as the foot does not plant flat again
			var gap := want[j] - held if j < n else 0.0; var ease := maxi(DECAY, ceili(absf(gap) / TURN_RATE)); var q := 0
			while gap != 0.0 and q < ease and j + q < n and not flat.call(j + q): yaw[j + q] = want[j + q] - gap * (1.0 - Ease.smooth((q + 1) / (ease + 1.0))); q += 1
			i = j + 1
		if yaw == want: continue
		m.baked[ch] = keyed.duplicate()
		for q in n: if yaw[q] != want[q]: m.baked[ch][f0 + q] = yaw[q]; touched[f0 + q] = true
	if touched.is_empty(): return null
	Compile.solve(m, touched.keys())
	return {"frames": touched.size(), "max": Ease.round4(worst)}
