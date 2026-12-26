extends RefCounted
## An arm's path over a keyed span: the angle per frame that minimises each frame's cost plus the squared acceleration of the point
## it moves, never jumping across a ridge when it can go over it. Ported from CozyClay 3.3.10 src/motion3/hold-plan.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const SMOOTH := 1000.0
const NEWTON := 4
const STEP := 0.03
const MAX_STEP := 0.6
const MIN_CURVE := 0.05
const SIGMA := 2
const JUMP := 45.0
const SPIKE := 2.0
const FLOOR := 0.05
const TURN := 10.0
const OVER_TURN := 400.0
const BOOST := 16.0
const AROUND := 4
const GRID := 72

## Solves the symmetric 5-diagonal system a x = b in place; a[i * 5 + k] is the entry (i, i + k - 2).
static func _solve_band(a: PackedFloat64Array, x: PackedFloat64Array) -> void:
	var n := x.size()
	for i in n:
		for j in range(i + 1, mini(i + 2, n - 1) + 1):
			var f := a[j * 5 + i - j + 2] / a[i * 5 + 2]
			for k in range(i, mini(i + 2, n - 1) + 1): a[j * 5 + k - j + 2] -= f * a[i * 5 + k - i + 2]
			x[j] -= f * x[i]
	for i in range(n - 1, -1, -1):
		for k in range(i + 1, mini(i + 2, n - 1) + 1): x[i] -= a[i * 5 + k - i + 2] * x[k]
		x[i] /= a[i * 5 + 2]

## The angles from x0 that minimise the sum of cost(i, x) and SMOOTH * weight * |acceleration of point(i, x)|^2.
static func smooth_path(cost: Callable, point: Callable, x0: PackedFloat64Array, weight := PackedFloat64Array()) -> PackedFloat64Array:
	var n := x0.size(); var x := x0.duplicate()
	for i in range(1, n): x[i] = x[i - 1] + atan2(sin(x[i] - x[i - 1]), cos(x[i] - x[i - 1]))
	if n <= 2: return x
	for it in NEWTON:
		var a := PackedFloat64Array(); a.resize(n * 5); var b := PackedFloat64Array(); b.resize(n); var p := PackedVector3Array(); var tan := PackedVector3Array()
		for i in n:
			var c0: float = cost.call(i, x[i]); var cp: float = cost.call(i, x[i] + STEP); var cm: float = cost.call(i, x[i] - STEP)
			a[i * 5 + 2] = maxf(MIN_CURVE, (cp + cm - 2.0 * c0) / (STEP * STEP)); b[i] = -(cp - cm) / (2.0 * STEP)
			p.append(point.call(i, x[i])); tan.append((point.call(i, x[i] + STEP) - point.call(i, x[i] - STEP)) / (2.0 * STEP))
		for r in n - 2:
			var acc := p[r] - p[r + 1] * 2.0 + p[r + 2]; var k := 2.0 * SMOOTH * (weight[r] if weight.size() else 1.0)
			for i in 3:
				var ci := -2.0 if i == 1 else 1.0; b[r + i] -= k * ci * acc.dot(tan[r + i])
				for j in 3: a[(r + i) * 5 + j - i + 2] += k * ci * (-2.0 if j == 1 else 1.0) * tan[r + i].dot(tan[r + j])
		_solve_band(a, b)
		for i in n: x[i] += clampf(b[i], -MAX_STEP, MAX_STEP)
	return x

## The frames i where the path jumps to i + 1: the pole turns past JUMP while the point moves SPIKE times as far as around it.
static func _jumps(x: PackedFloat64Array, dir: Callable, point: Callable) -> PackedInt32Array:
	var out := PackedInt32Array(); var step := PackedFloat64Array(); var last := Vector3.ZERO
	for i in x.size():
		var p: Vector3 = point.call(i, x[i])
		if i: step.append((p - last).length())
		last = p
	for i in step.size():
		if step[i] > FLOOR and step[i] > SPIKE * maxf(step[i - 1] if i else 0.0, step[i + 1] if i + 1 < step.size() else 0.0) and M.angle(dir.call(i, x[i]), dir.call(i + 1, x[i + 1])) > JUMP: out.append(i)
	return out

## The cheapest path over the pole grid that pays for every turn and dearly past JUMP a frame (dynamic programming).
static func _continuous(cost: Callable, dir: Callable, n: int) -> PackedFloat64Array:
	var lim := deg_to_rad(JUMP); var total := PackedFloat64Array(); var back := []; var dirs := PackedVector3Array(); var x := PackedFloat64Array(); x.resize(n)
	for k in GRID: total.append(cost.call(0, TAU * k / GRID - PI)); dirs.append(dir.call(0, TAU * k / GRID - PI))
	for i in range(1, n):
		var next := PackedFloat64Array(); var from := PackedInt32Array(); var here := PackedVector3Array()
		for k in GRID:
			var u: Vector3 = dir.call(i, TAU * k / GRID - PI); var best := INF; var pick := 0; here.append(u)
			for j in GRID:
				var a := acos(clampf(dirs[j].dot(u), -1.0, 1.0)); var t := total[j] + TURN * a * a + (OVER_TURN * (a - lim) * (a - lim) if a > lim else 0.0)
				if t < best: best = t; pick = j
			next.append(best + cost.call(i, TAU * k / GRID - PI)); from.append(pick)
		back.append(from); total = next; dirs = here
	var k := 0
	for j in GRID: if total[j] < total[k]: k = j
	for i in range(n - 1, -1, -1):
		x[i] = TAU * k / GRID - PI
		if i: k = back[i - 1][k]
	return x

## smooth_path that goes over a ridge instead of jumping it, where the keys themselves do not force the jump.
static func steady_path(cost: Callable, point: Callable, x0: PackedFloat64Array, dir: Callable) -> PackedFloat64Array:
	var x := smooth_path(cost, point, x0)
	if _jumps(x, dir, point).is_empty(): return x
	var y0 := _continuous(cost, dir, x.size()); var y := smooth_path(cost, point, y0); var jumps := _jumps(y, dir, point)
	if jumps.is_empty(): return y
	var weight := PackedFloat64Array()
	for r in maxi(0, y.size() - 2): weight.append(BOOST if Array(jumps).any(func(j: int) -> bool: return j >= r - AROUND and j <= r + 1 + AROUND) else 1.0)
	var z := smooth_path(cost, point, y0, weight)
	return x if _jumps(z, dir, point).size() else z

## Values over frames in a row, smoothed by a Gaussian of SIGMA frames.
static func smoothed(v: PackedFloat64Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in v.size():
		var sum := 0.0; var w := 0.0
		for j in range(maxi(0, i - 3 * SIGMA), mini(v.size() - 1, i + 3 * SIGMA) + 1): var g := exp(-float((j - i) * (j - i)) / (2.0 * SIGMA * SIGMA)); sum += g * v[j]; w += g
		out.append(sum / w)
	return out
