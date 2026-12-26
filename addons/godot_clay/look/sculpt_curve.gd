extends RefCounted
## addons/godot_clay/look/sculpt_curve.gd — curve and outline math for the sculpt shapes that follow points (lathe, tube, extrude).
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-curve.js   monotoneCurve, signedArea, loopCrossing, insideLoop
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## A point list is an Array of PackedFloat64Array (2 or 3 components each), kept in doubles like the JavaScript.

const EPSILON := 1e-9


static func _knot_slope(before: float, after: float, has_before: bool, has_after: bool) -> float:
	if not has_before:
		return after
	if not has_after:
		return before
	return 0.0 if before * after <= 0.0 else (2.0 * before * after) / (before + after)


## A smooth curve through `points`, `steps` samples per segment; every axis a monotone cubic (never leaves the box the two
## neighbouring points span). `closed` joins the last point back to the first and returns no repeated end sample.
static func monotone_curve(points: Array, steps: int, closed: bool = false) -> Array:
	var n := points.size()
	var dims: int = (points[0] as PackedFloat64Array).size()
	var tangents: Array = []
	for k in n:
		var t := PackedFloat64Array()
		var has_before := closed or k > 0
		var has_after := closed or k < n - 1
		var prev: PackedFloat64Array = points[(k - 1 + n) % n if closed else maxi(k - 1, 0)]
		var next: PackedFloat64Array = points[(k + 1) % n if closed else mini(k + 1, n - 1)]
		var here: PackedFloat64Array = points[k]
		for axis in dims:
			t.append(_knot_slope(here[axis] - prev[axis], next[axis] - here[axis], has_before, has_after))
		tangents.append(t)
	var out: Array = []
	var segments := n if closed else n - 1
	for segment in segments:
		var a: PackedFloat64Array = points[segment % n]
		var b: PackedFloat64Array = points[(segment + 1) % n]
		var ta: PackedFloat64Array = tangents[segment]
		var tb: PackedFloat64Array = tangents[(segment + 1) % n]
		for i in steps:
			var t := float(i) / steps
			var t2 := t * t
			var t3 := t2 * t
			var h00 := 2.0 * t3 - 3.0 * t2 + 1.0
			var h10 := t3 - 2.0 * t2 + t
			var h01 := 3.0 * t2 - 2.0 * t3
			var h11 := t3 - t2
			var p := PackedFloat64Array()
			for axis in dims:
				p.append(h00 * a[axis] + h10 * ta[axis] + h01 * b[axis] + h11 * tb[axis])
			out.append(p)
	if not closed:
		out.append((points[n - 1] as PackedFloat64Array).duplicate())
	return out


## Signed area: positive when the loop runs counter-clockwise.
static func signed_area(loop: Array) -> float:
	var total := 0.0
	var j := loop.size() - 1
	for i in loop.size():
		total += loop[j][0] * loop[i][1] - loop[i][0] * loop[j][1]
		j = i
	return total / 2.0


static func _cross(o: PackedFloat64Array, a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


static func _side(o: PackedFloat64Array, a: PackedFloat64Array, b: PackedFloat64Array) -> int:
	var v := _cross(o, a, b)
	if absf(v) <= EPSILON:
		return 0
	return 1 if v > 0.0 else -1


static func _within(a: PackedFloat64Array, b: PackedFloat64Array, p: PackedFloat64Array) -> bool:
	return minf(a[0], b[0]) - EPSILON <= p[0] and p[0] <= maxf(a[0], b[0]) + EPSILON \
		and minf(a[1], b[1]) - EPSILON <= p[1] and p[1] <= maxf(a[1], b[1]) + EPSILON


static func _segments_touch(a: PackedFloat64Array, b: PackedFloat64Array, c: PackedFloat64Array, d: PackedFloat64Array) -> bool:
	var o1 := _side(a, b, c)
	var o2 := _side(a, b, d)
	var o3 := _side(c, d, a)
	var o4 := _side(c, d, b)
	if o1 != o2 and o3 != o4:
		return true
	return (o1 == 0 and _within(a, b, c)) or (o2 == 0 and _within(a, b, d)) or (o3 == 0 and _within(c, d, a)) or (o4 == 0 and _within(c, d, b))


## The first two edges that touch or cross, across every loop, as {a: {loop, edge}, b: {loop, edge}}, or {} when the loops are
## simple and apart. Neighbouring edges of one loop only count when the second folds back along the first.
static func loop_crossing(loops: Array) -> Dictionary:
	var edges: Array = []
	for index in loops.size():
		var loop: Array = loops[index]
		for edge in loop.size():
			edges.append({"loop": index, "edge": edge, "n": loop.size(), "a": loop[edge], "b": loop[(edge + 1) % loop.size()]})
	for i in edges.size():
		for j in range(i + 1, edges.size()):
			var e: Dictionary = edges[i]
			var f: Dictionary = edges[j]
			var follows: bool = e.loop == f.loop and (e.edge + 1) % e.n == f.edge
			var precedes: bool = e.loop == f.loop and (f.edge + 1) % f.n == e.edge
			var touch: bool
			if follows or precedes:
				var shared: PackedFloat64Array = e.b if follows else e.a
				var p: PackedFloat64Array = e.a if follows else e.b
				var q: PackedFloat64Array = f.b if follows else f.a
				touch = _side(shared, p, q) == 0 and (p[0] - shared[0]) * (q[0] - shared[0]) + (p[1] - shared[1]) * (q[1] - shared[1]) > 0.0
			else:
				touch = _segments_touch(e.a, e.b, f.a, f.b)
			if touch:
				return {"a": {"loop": e.loop, "edge": e.edge}, "b": {"loop": f.loop, "edge": f.edge}}
	return {}


## Even-odd test of a point against a closed loop.
static func inside_loop(pt: PackedFloat64Array, loop: Array) -> bool:
	var inside := false
	var j := loop.size() - 1
	for i in loop.size():
		var xi: float = loop[i][0]
		var yi: float = loop[i][1]
		var xj: float = loop[j][0]
		var yj: float = loop[j][1]
		if (yi > pt[1]) != (yj > pt[1]) and pt[0] < ((xj - xi) * (pt[1] - yi)) / (yj - yi) + xi:
			inside = not inside
		j = i
	return inside
