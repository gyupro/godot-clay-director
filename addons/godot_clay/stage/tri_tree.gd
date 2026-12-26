extends RefCounted
## A tree over triangles, for asking which point of them is nearest, whether a line meets one, whether a box reaches one.
## Ported from three-mesh-bvh 0.9.16 (MIT, Garrett Johnson), as far as CozyClay 3.3.10 uses it: MeshBVH with its CENTER split, closestPointToPoint, a two-sided
## ray, OrientedBox; three.js 0.187 Triangle and Ray (MIT). The order of the triangles and of the walk is the original's, so that of two equally near faces the
## same one answers.   License of this file: AGPL-3.0-or-later (godot_clay).
const LEAF := 10
const DEEPEST := 40
const HAIR := 5.960464477539063e-08          # 2^-24

var points: PackedFloat32Array              # nine numbers a triangle
var order: PackedInt32Array
var _box: PackedFloat32Array                # six a node: least x y z, greatest x y z
var _right: PackedInt32Array                # the second child; the first is the next node
var _first: PackedInt32Array
var _count: PackedInt32Array                # 0: a node with children
var _mid: PackedFloat32Array                # three a triangle: its box's middle
var _half: PackedFloat32Array
# what is asked for just now
var _q: PackedFloat64Array
var _best := INF
var _tri := -1
var _near: PackedFloat64Array

func _init(nine_a_triangle: PackedFloat32Array) -> void:
	points = nine_a_triangle; var n := points.size() / 9; order.resize(n); _mid.resize(n * 3); _half.resize(n * 3)
	for t in n:
		order[t] = t
		for k in 3:
			var a := points[t * 9 + k]; var b := points[t * 9 + 3 + k]; var c := points[t * 9 + 6 + k]; var lo := minf(a, minf(b, c)); var hi := maxf(a, maxf(b, c)); var mid := (lo + hi) / 2.0; var h := (hi - lo) / 2.0
			_mid[t * 3 + k] = mid; _half[t * 3 + k] = h + (absf(mid) + h) * HAIR
	if n: _split(0, n, 0)
	_mid.clear(); _half.clear()

func _split(from: int, count: int, depth: int) -> void:
	var node := _count.size(); var lo := [INF, INF, INF]; var hi := [-INF, -INF, -INF]; var least := [INF, INF, INF]; var most := [-INF, -INF, -INF]
	for i in range(from, from + count):
		var t := order[i] * 3
		for k in 3:
			var m := _mid[t + k]; var h := _half[t + k]
			if m - h < lo[k]: lo[k] = m - h
			if m + h > hi[k]: hi[k] = m + h
			if m < least[k]: least[k] = m
			if m > most[k]: most[k] = m
	_box.append_array(PackedFloat32Array(lo + hi)); _right.append(0); _first.append(from); _count.append(count)
	if count <= LEAF or depth >= DEEPEST: return
	var axis := 0; var length := -INF
	for k in 3: if most[k] - least[k] > length: length = most[k] - least[k]; axis = k
	var at: float = (most[axis] + least[axis]) / 2.0; var l := from; var r := from + count - 1
	while true:
		while l <= r and _mid[order[l] * 3 + axis] < at: l += 1
		while l <= r and _mid[order[r] * 3 + axis] >= at: r -= 1
		if l >= r: break
		var swap := order[l]; order[l] = order[r]; order[r] = swap; l += 1; r -= 1
	if l == from or l == from + count: return
	_count[node] = 0; _split(from, l - from, depth + 1); _right[node] = _count.size(); _split(l, from + count - l, depth + 1)

# ---------------------------------------------------------- nearest point ---

## The point of the triangles nearest to q: {point [x, y, z], tri, distance}; empty when there are none.
func closest(q: Array) -> Dictionary:
	_q = PackedFloat64Array(q); _best = INF; _tri = -1; _near = PackedFloat64Array([0.0, 0.0, 0.0]); if order.size(): _closest(0)
	return {} if _tri < 0 else {"point": Array(_near), "tri": _tri, "distance": sqrt(_best)}
func _far_from(node: int) -> float:
	var b := node * 6; var dx := clampf(_q[0], _box[b], _box[b + 3]) - _q[0]; var dy := clampf(_q[1], _box[b + 1], _box[b + 4]) - _q[1]; var dz := clampf(_q[2], _box[b + 2], _box[b + 5]) - _q[2]; return dx * dx + dy * dy + dz * dz
func _closest(node: int) -> void:
	if _count[node] > 0:
		for i in range(_first[node], _first[node] + _count[node]): _nearest_on(order[i])
		return
	var a := node + 1; var b := _right[node]; var da := _far_from(a); var db := _far_from(b)
	if db < da: var n := a; a = b; b = n; var d := da; da = db; db = d
	if da < _best: _closest(a)
	if db < _best: _closest(b)
func _nearest_on(t: int) -> void:
	var o := t * 9; var ax := points[o]; var ay := points[o + 1]; var az := points[o + 2]; var bx := points[o + 3]; var by := points[o + 4]; var bz := points[o + 5]; var cx := points[o + 6]; var cy := points[o + 7]; var cz := points[o + 8]
	var ux := bx - ax; var uy := by - ay; var uz := bz - az; var vx := cx - ax; var vy := cy - ay; var vz := cz - az; var px := _q[0] - ax; var py := _q[1] - ay; var pz := _q[2] - az
	var d1 := ux * px + uy * py + uz * pz; var d2 := vx * px + vy * py + vz * pz; var x: float; var y: float; var z: float
	if d1 <= 0.0 and d2 <= 0.0: _take(t, ax, ay, az); return
	px = _q[0] - bx; py = _q[1] - by; pz = _q[2] - bz; var d3 := ux * px + uy * py + uz * pz; var d4 := vx * px + vy * py + vz * pz
	if d3 >= 0.0 and d4 <= d3: _take(t, bx, by, bz); return
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0: var v := d1 / (d1 - d3); _take(t, ax + ux * v, ay + uy * v, az + uz * v); return
	px = _q[0] - cx; py = _q[1] - cy; pz = _q[2] - cz; var d5 := ux * px + uy * py + uz * pz; var d6 := vx * px + vy * py + vz * pz
	if d6 >= 0.0 and d5 <= d6: _take(t, cx, cy, cz); return
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0: var w := d2 / (d2 - d6); _take(t, ax + vx * w, ay + vy * w, az + vz * w); return
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and d4 - d3 >= 0.0 and d5 - d6 >= 0.0: var w := (d4 - d3) / ((d4 - d3) + (d5 - d6)); _take(t, bx + (cx - bx) * w, by + (cy - by) * w, bz + (cz - bz) * w); return
	var all := va + vb + vc; var k := 1.0 / all if all != 0.0 else INF; x = ax + ux * (vb * k) + vx * (vc * k); y = ay + uy * (vb * k) + vy * (vc * k); z = az + uz * (vb * k) + vz * (vc * k); _take(t, x, y, z)
func _take(t: int, x: float, y: float, z: float) -> void:
	var dx := _q[0] - x; var dy := _q[1] - y; var dz := _q[2] - z; var d := dx * dx + dy * dy + dz * dz
	if d < _best: _best = d; _tri = t; _near[0] = x; _near[1] = y; _near[2] = z
## Which way a triangle looks: (c - b) x (a - b), a unit.
func normal(t: int) -> Array:
	var o := t * 9; var ex := points[o + 6] - points[o + 3]; var ey := points[o + 7] - points[o + 4]; var ez := points[o + 8] - points[o + 5]; var fx := points[o] - points[o + 3]; var fy := points[o + 1] - points[o + 4]; var fz := points[o + 2] - points[o + 5]
	var x := ey * fz - ez * fy; var y := ez * fx - ex * fz; var z := ex * fy - ey * fx; var l := x * x + y * y + z * z
	if l <= 0.0: return [0.0, 0.0, 0.0]
	var k := 1.0 / sqrt(l); return [x * k, y * k, z * k]

# ------------------------------------------------------------------- rays ---

## Does the ray from o along the unit direction d meet a triangle, seen from either side, within `far`?
func meets(o: Array, d: Array, far := INF) -> bool: return order.size() > 0 and _ray(0, o[0], o[1], o[2], d[0], d[1], d[2], far)
var met := -1                       # the triangle first() found last
## How far along that ray the nearest triangle is met, -1 for none within `far`. front: only triangles that look toward it count, as three.js's Raycaster has it for a one-sided surface.
func first(o: Array, d: Array, far := INF, front := false) -> float:
	var best := far; var hit := false; var todo: Array[int] = [0]; if order.is_empty(): return -1.0
	while todo.size():
		var node: int = todo.pop_back(); if not _enters(node, o[0], o[1], o[2], d[0], d[1], d[2], best): continue
		if _count[node] == 0: todo.append(_right[node]); todo.append(node + 1); continue
		for i in range(_first[node], _first[node] + _count[node]): var q := _along(order[i] * 9, o[0], o[1], o[2], d[0], d[1], d[2], front); if q >= 0.0 and q <= best: best = q; hit = true; met = order[i]
	return best if hit else -1.0
func _along(o: int, ox: float, oy: float, oz: float, dx: float, dy: float, dz: float, front: bool) -> float:
	var ax := points[o]; var ay := points[o + 1]; var az := points[o + 2]; var ux := points[o + 3] - ax; var uy := points[o + 4] - ay; var uz := points[o + 5] - az; var vx := points[o + 6] - ax; var vy := points[o + 7] - ay; var vz := points[o + 8] - az
	var nx := uy * vz - uz * vy; var ny := uz * vx - ux * vz; var nz := ux * vy - uy * vx; var dn := dx * nx + dy * ny + dz * nz; var s := 1.0
	if dn == 0.0 or front and dn > 0.0: return -1.0
	if dn < 0.0: s = -1.0; dn = -dn
	var ex := ox - ax; var ey := oy - ay; var ez := oz - az; var a := s * (dx * (ey * vz - ez * vy) + dy * (ez * vx - ex * vz) + dz * (ex * vy - ey * vx)); if a < 0.0: return -1.0
	var b := s * (dx * (uy * ez - uz * ey) + dy * (uz * ex - ux * ez) + dz * (ux * ey - uy * ex)); if b < 0.0 or a + b > dn: return -1.0
	var q := -s * (ex * nx + ey * ny + ez * nz); return q / dn if q >= 0.0 else -1.0
func _enters(node: int, ox: float, oy: float, oz: float, dx: float, dy: float, dz: float, far: float) -> bool:
	var b := node * 6; var lo := 0.0; var hi := far; var o := [ox, oy, oz]; var d := [dx, dy, dz]
	for k in 3:
		if d[k] == 0.0:
			if o[k] < _box[b + k] or o[k] > _box[b + 3 + k]: return false
			continue
		var i: float = 1.0 / d[k]; var t0: float = (_box[b + k] - o[k]) * i; var t1: float = (_box[b + 3 + k] - o[k]) * i
		if t0 > t1: var t := t0; t0 = t1; t1 = t
		lo = maxf(lo, t0); hi = minf(hi, t1)
		if lo > hi: return false
	return true
func _ray(node: int, ox: float, oy: float, oz: float, dx: float, dy: float, dz: float, far: float) -> bool:
	if _count[node] == 0: return (_enters(node + 1, ox, oy, oz, dx, dy, dz, far) and _ray(node + 1, ox, oy, oz, dx, dy, dz, far)) or (_enters(_right[node], ox, oy, oz, dx, dy, dz, far) and _ray(_right[node], ox, oy, oz, dx, dy, dz, far))
	for i in range(_first[node], _first[node] + _count[node]):
		var o := order[i] * 9; var ax := points[o]; var ay := points[o + 1]; var az := points[o + 2]; var ux := points[o + 3] - ax; var uy := points[o + 4] - ay; var uz := points[o + 5] - az; var vx := points[o + 6] - ax; var vy := points[o + 7] - ay; var vz := points[o + 8] - az
		var nx := uy * vz - uz * vy; var ny := uz * vx - ux * vz; var nz := ux * vy - uy * vx; var dn := dx * nx + dy * ny + dz * nz; var s := 1.0
		if dn == 0.0: continue
		if dn < 0.0: s = -1.0; dn = -dn
		var ex := ox - ax; var ey := oy - ay; var ez := oz - az; var a := s * (dx * (ey * vz - ez * vy) + dy * (ez * vx - ex * vz) + dz * (ex * vy - ey * vx))
		if a < 0.0: continue
		var b := s * (dx * (uy * ez - uz * ey) + dy * (uz * ex - ux * ez) + dz * (ux * ey - uy * ex))
		if b < 0.0 or a + b > dn: continue
		var q := -s * (ex * nx + ey * ny + ez * nz)
		if q < 0.0: continue
		if q / dn <= far: return true
	return false

# ------------------------------------------------------------------ a box ---

## A box seen from the triangles' own frame: `corner` lists its eight corners there, corner i with x, y, z at the greater end where bit 1, 2, 4 of i is set.
func reached(corner: Array) -> bool:
	if order.is_empty(): return false
	var c := PackedFloat64Array(); for p: Array in corner: c.append_array(PackedFloat64Array(p))
	var axes := PackedFloat64Array(); for i: int in [1, 2, 4]: axes.append_array(PackedFloat64Array([c[0] - c[i * 3], c[1] - c[i * 3 + 1], c[2] - c[i * 3 + 2]]))
	var reach := PackedFloat64Array()                                              # least and greatest of the box along its own three axes and along x, y, z
	for a in 3: reach.append_array(_span(c, axes[a * 3], axes[a * 3 + 1], axes[a * 3 + 2]))
	for a in 3: reach.append_array(_span(c, 1.0 if a == 0 else 0.0, 1.0 if a == 1 else 0.0, 1.0 if a == 2 else 0.0))
	return _reach(0, c, axes, reach)
static func _span(p: PackedFloat64Array, x: float, y: float, z: float) -> PackedFloat64Array:
	var lo := INF; var hi := -INF
	for i in range(0, p.size(), 3): var v := x * p[i] + y * p[i + 1] + z * p[i + 2]; lo = minf(lo, v); hi = maxf(hi, v)
	return PackedFloat64Array([lo, hi])
func _touches(node: int, axes: PackedFloat64Array, reach: PackedFloat64Array) -> bool:
	var b := node * 6
	for k in 3: if reach[6 + k * 2] > _box[b + 3 + k] or _box[b + k] > reach[7 + k * 2]: return false
	for a in 3:
		var lo := 0.0; var hi := 0.0
		for k in 3: var u := axes[a * 3 + k] * _box[b + k]; var v := axes[a * 3 + k] * _box[b + 3 + k]; lo += minf(u, v); hi += maxf(u, v)
		if reach[a * 2] > hi or lo > reach[a * 2 + 1]: return false
	return true
func _reach(node: int, c: PackedFloat64Array, axes: PackedFloat64Array, reach: PackedFloat64Array) -> bool:
	if _count[node] == 0:
		if _touches(node + 1, axes, reach) and _reach(node + 1, c, axes, reach): return true
		return _touches(_right[node], axes, reach) and _reach(_right[node], c, axes, reach)
	for i in range(_first[node], _first[node] + _count[node]): if _cut(order[i], c, axes, reach): return true
	return false
func _cut(t: int, c: PackedFloat64Array, axes: PackedFloat64Array, reach: PackedFloat64Array) -> bool:
	var o := t * 9; var p := PackedFloat64Array(); for i in 9: p.append(points[o + i])
	for a in 3: var s := _span(p, axes[a * 3], axes[a * 3 + 1], axes[a * 3 + 2]); if reach[a * 2] > s[1] or s[0] > reach[a * 2 + 1]: return false
	var n := normal(t); var own := PackedFloat64Array([n[0], n[1], n[2], p[0] - p[3], p[1] - p[4], p[2] - p[5], p[3] - p[6], p[4] - p[7], p[5] - p[8], p[6] - p[0], p[7] - p[1], p[8] - p[2]])
	for a in 3: var s := _span(p, own[a * 3], own[a * 3 + 1], own[a * 3 + 2]); var b := _span(c, own[a * 3], own[a * 3 + 1], own[a * 3 + 2]); if s[0] > b[1] or b[0] > s[1]: return false
	for a in 3:
		for e in 4:
			var ux := axes[a * 3]; var uy := axes[a * 3 + 1]; var uz := axes[a * 3 + 2]; var vx := own[e * 3]; var vy := own[e * 3 + 1]; var vz := own[e * 3 + 2]; var x := uy * vz - uz * vy; var y := uz * vx - ux * vz; var z := ux * vy - uy * vx
			var s := _span(p, x, y, z); var b := _span(c, x, y, z); if s[0] > b[1] or b[0] > s[1]: return false
	return true
