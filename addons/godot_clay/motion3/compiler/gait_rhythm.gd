extends RefCounted
## The walk's rhythm: when each step lifts off, how long the foot is in the air, how far it goes, how high it lifts and how much
## the arms swing. Ported from CozyClay 3.3.10 src/motion3/compiler/gait-rhythm.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const TIME := {"noise": 0.02, "side": 0.03, "first": 0.22, "second": 0.08, "last": 0.22, "before_last": 0.08, "turn": 0.0}
const LENGTH := {"noise": 0.025, "side": 0.012, "stride": 0.035, "second": 0.05, "before_last": 0.06, "turn": 0.06}
const LIFT := {"noise": 0.1, "first": 0.1, "last": 0.25}
const ARM := 0.1
const CLOSE := 3.0
const TURN_FULL := 60.0

## {lift, air, inc, height, arm} per step. w: the walk's fields with defaults; turn(sa, sb): degrees the heading turns.
static func walk_rhythm(w: Dictionary, s0: float, turn: Callable, seed: String) -> Dictionary:
	var n := int(w.steps); var v := clampf(w.get("vary", 1.0), 0, 2); var rng := JS.Rng.new(seed); var rows := []; var strides := []
	for i in n: rows.append([rng.next(), rng.next(), rng.next(), rng.next()])   # time, length, lift, arm
	var quick := 1.0 if rng.next() < 0 else -1.0
	for i in ceili(n / 2.0): strides.append(rng.next())
	var side := func(i: int) -> float: return quick if i % 2 == 0 else -quick
	var inc0 := []; var turned := []; var share := []; var s := s0; var long := n >= 4; var total := 0.0
	for i in n:
		inc0.append(0.0 if i == n - 1 else float(w.firstStep) if i == 0 else float(w.step))
		turned.append(minf(1.0, absf(turn.call(s, s + inc0[i])) / TURN_FULL)); s += inc0[i]
	for i in n:
		var x := 0.0
		if n >= 2:
			x = (0.5 if i == 0 or i == n - 1 else 1.0) * (TIME.noise * rows[i][0] + TIME.side * side.call(i)) + TIME.turn * turned[i]
			if i == 0: x += TIME.first * (1.0 - turned[0])
			if i == 1 and long: x += TIME.second
			if i == n - 1: x += TIME.last
			if i == n - 2 and long: x += TIME.before_last
		share.append(1.0 + v * x if n >= 2 else 1.0); total += share[i]
	var span: float = n * w.period; var lift := []; var air := []; var t := 0.0; var support: float = w.period - w.swing
	for i in n: lift.append(float(JS.round_i(t))); t += (span * share[i]) / total
	for i in n:
		var gap: float = (lift[i + 1] if i < n - 1 else span) - lift[i]
		air.append(float(w.swing) if v == 0 else minf(minf(gap - 2.0, maxf(w.swing, gap - support)), w.swing + CLOSE if i == n - 1 else INF))
	# the middle strides (not the first, not the closing one) keep their sum
	var g := []; var count := 0; var sum := 0.0
	for i in n:
		if not (i > 0 and i < n - 1): g.append(1.0); continue
		var x: float = LENGTH.noise * (0.7 * rows[i][1] + 0.3 * rows[i][0]) + LENGTH.side * side.call(i) + LENGTH.stride * strides[(i - 1) / 2] - LENGTH.turn * turned[i]
		if i == 1 and long: x -= LENGTH.second
		if i == n - 2 and long: x -= LENGTH.before_last
		g.append(1.0 + v * x); count += 1; sum += g[i]
	var inc := []; var height := []; var arm := []
	for i in n:
		inc.append((inc0[i] * g[i] * count) / sum if i > 0 and i < n - 1 and v > 0 else inc0[i])
		height.append(w.lift * (1.0 + v * (LIFT.noise * rows[i][2] - (LIFT.first if i == 0 else 0.0) - (LIFT.last if i == n - 1 and n > 1 else 0.0)))); arm.append(1.0 + v * ARM * rows[i][3])
	return {"lift": lift, "air": air, "inc": inc, "height": height, "arm": arm}
