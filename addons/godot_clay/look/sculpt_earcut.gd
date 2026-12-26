extends RefCounted
## addons/godot_clay/look/sculpt_earcut.gd — polygon triangulation with holes (earcut) and three's ShapeUtils.triangulateShape.
##
## Ported from three.js r187 (MIT) src/extras/lib/earcut.js (mapbox/earcut 3.0.2, ISC, Copyright (c) Mapbox, licence text in THIRD_PARTY.md) and src/extras/ShapeUtils.js, which
## CozyClay 3.2.2 (AGPL-3.0-or-later) calls from src/sculpt-geometry-shapes.js (extrude faces), src/sculpt-geometry.js (frame)
## and, through three's LoftGeometry, src/sculpt-geometry-loft-convex.js (loft caps).
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## The same algorithm on the same numbers, so the same triangles come out (earcut leaves a few zero-area slivers on collinear
## points; CozyClay's loft code knows about them). Nodes live in parallel arrays and are linked by index, because a
## doubly linked list of RefCounted objects would never be freed.

var ni := PackedInt32Array()      # vertex index in the coordinates array
var nx := PackedFloat64Array()
var ny := PackedFloat64Array()
var nz := PackedInt32Array()      # z-order value
var np := PackedInt32Array()      # prev
var nn := PackedInt32Array()      # next
var npz := PackedInt32Array()     # prevZ
var nnz := PackedInt32Array()     # nextZ
var nst := PackedByteArray()      # steiner


## earcut(data, holeIndices): data = [x0, y0, x1, y1, ...], holes = start vertex index of each hole. Returns index triples.
static func triangulate(data: PackedFloat64Array, hole_indices: PackedInt32Array = PackedInt32Array()) -> PackedInt32Array:
	var e := new()
	return e._run(data, hole_indices)


## ShapeUtils.triangulateShape(contour, holes): contour and every hole are lists of points (PackedVector2Array, or an Array of
## PackedFloat64Array [x, y] to keep doubles); returns an Array of PackedInt32Array(3) indexing the contour followed by the holes.
## A closing point equal to the first is dropped, like three does.
static func triangulate_shape(contour: Variant, holes: Array = []) -> Array:
	var data := PackedFloat64Array()
	var hole_indices := PackedInt32Array()
	var c_size := _loop_size(contour)
	for i in c_size:
		data.append(contour[i][0])
		data.append(contour[i][1])
	var hole_index := c_size
	for h in holes:
		var h_size := _loop_size(h)
		hole_indices.append(hole_index)
		hole_index += h_size
		for i in h_size:
			data.append(h[i][0])
			data.append(h[i][1])
	var tris := triangulate(data, hole_indices)
	var faces: Array = []
	var i := 0
	while i + 2 < tris.size():
		faces.append(PackedInt32Array([tris[i], tris[i + 1], tris[i + 2]]))
		i += 3
	return faces


# the size without a closing point that repeats the first (three's removeDupEndPts)
static func _loop_size(points: Variant) -> int:
	var l: int = points.size()
	if l > 2 and points[l - 1][0] == points[0][0] and points[l - 1][1] == points[0][1]:
		return l - 1
	return l


func _run(data: PackedFloat64Array, hole_indices: PackedInt32Array) -> PackedInt32Array:
	var dim := 2
	var has_holes := hole_indices.size() > 0
	var outer_len: int = hole_indices[0] * dim if has_holes else data.size()
	var outer := _linked_list(data, 0, outer_len, dim, true)
	var tris := PackedInt32Array()
	if outer < 0 or nn[outer] == np[outer]:
		return tris
	var min_x := 0.0
	var min_y := 0.0
	var inv_size := 0.0
	if has_holes:
		outer = _eliminate_holes(data, hole_indices, outer, dim)
	# if the shape is not too simple, a z-order curve hash is used later
	if data.size() > 80 * dim:
		min_x = data[0]
		min_y = data[1]
		var max_x := min_x
		var max_y := min_y
		var i := dim
		while i < outer_len:
			var x := data[i]
			var y := data[i + 1]
			if x < min_x:
				min_x = x
			if y < min_y:
				min_y = y
			if x > max_x:
				max_x = x
			if y > max_y:
				max_y = y
			i += dim
		inv_size = maxf(max_x - min_x, max_y - min_y)
		inv_size = 32767.0 / inv_size if inv_size != 0.0 else 0.0
	_earcut_linked(outer, tris, dim, min_x, min_y, inv_size, 0)
	return tris


func _create(i: int, x: float, y: float) -> int:
	ni.append(i)
	nx.append(x)
	ny.append(y)
	nz.append(0)
	np.append(-1)
	nn.append(-1)
	npz.append(-1)
	nnz.append(-1)
	nst.append(0)
	return ni.size() - 1


func _insert(i: int, x: float, y: float, last: int) -> int:
	var p := _create(i, x, y)
	if last < 0:
		np[p] = p
		nn[p] = p
	else:
		nn[p] = nn[last]
		np[p] = last
		np[nn[last]] = p
		nn[last] = p
	return p


func _remove(p: int) -> void:
	nn[np[p]] = nn[p]
	np[nn[p]] = np[p]
	if npz[p] >= 0:
		nnz[npz[p]] = nnz[p]
	if nnz[p] >= 0:
		npz[nnz[p]] = npz[p]


static func _signed_area(data: PackedFloat64Array, start: int, end: int, dim: int) -> float:
	var total := 0.0
	var j := end - dim
	var i := start
	while i < end:
		total += (data[j] - data[i]) * (data[i + 1] + data[j + 1])
		j = i
		i += dim
	return total


# create a circular doubly linked list from polygon points in the specified winding order
func _linked_list(data: PackedFloat64Array, start: int, end: int, dim: int, clockwise: bool) -> int:
	var last := -1
	if clockwise == (_signed_area(data, start, end, dim) > 0.0):
		var i := start
		while i < end:
			last = _insert(i / dim, data[i], data[i + 1], last)
			i += dim
	else:
		var i := end - dim
		while i >= start:
			last = _insert(i / dim, data[i], data[i + 1], last)
			i -= dim
	if last >= 0 and _equals(last, nn[last]):
		_remove(last)
		last = nn[last]
	return last


# eliminate colinear or duplicate points
func _filter_points(start: int, end: int = -1) -> int:
	if start < 0:
		return start
	if end < 0:
		end = start
	var p := start
	var again := true
	while again or p != end:
		again = false
		if nst[p] == 0 and (_equals(p, nn[p]) or _area(np[p], p, nn[p]) == 0.0):
			_remove(p)
			p = np[p]
			end = p
			if p == nn[p]:
				break
			again = true
		else:
			p = nn[p]
	return end


# main ear slicing loop which triangulates a polygon (given as a linked list)
func _earcut_linked(ear: int, tris: PackedInt32Array, dim: int, min_x: float, min_y: float, inv_size: float, pass_n: int) -> void:
	if ear < 0:
		return
	if pass_n == 0 and inv_size != 0.0:
		_index_curve(ear, min_x, min_y, inv_size)
	var stop := ear
	while np[ear] != nn[ear]:
		var prev := np[ear]
		var next := nn[ear]
		var is_ear := _is_ear_hashed(ear, min_x, min_y, inv_size) if inv_size != 0.0 else _is_ear(ear)
		if is_ear:
			tris.append(ni[prev])
			tris.append(ni[ear])
			tris.append(ni[next])
			_remove(ear)
			# skipping the next vertex leads to less sliver triangles
			ear = nn[next]
			stop = nn[next]
			continue
		ear = next
		# if we looped through the whole remaining polygon and can't find any more ears
		if ear == stop:
			if pass_n == 0:
				_earcut_linked(_filter_points(ear), tris, dim, min_x, min_y, inv_size, 1)
			elif pass_n == 1:
				ear = _cure_local_intersections(_filter_points(ear), tris)
				_earcut_linked(ear, tris, dim, min_x, min_y, inv_size, 2)
			elif pass_n == 2:
				_split_earcut(ear, tris, dim, min_x, min_y, inv_size)
			break


func _is_ear(ear: int) -> bool:
	var a := np[ear]
	var b := ear
	var c := nn[ear]
	if _area(a, b, c) >= 0.0:
		return false
	var ax := nx[a]
	var bx := nx[b]
	var cx := nx[c]
	var ay := ny[a]
	var by := ny[b]
	var cy := ny[c]
	var x0 := minf(ax, minf(bx, cx))
	var y0 := minf(ay, minf(by, cy))
	var x1 := maxf(ax, maxf(bx, cx))
	var y1 := maxf(ay, maxf(by, cy))
	var p := nn[c]
	while p != a:
		if nx[p] >= x0 and nx[p] <= x1 and ny[p] >= y0 and ny[p] <= y1 \
				and _in_triangle_except_first(ax, ay, bx, by, cx, cy, nx[p], ny[p]) and _area(np[p], p, nn[p]) >= 0.0:
			return false
		p = nn[p]
	return true


func _is_ear_hashed(ear: int, min_x: float, min_y: float, inv_size: float) -> bool:
	var a := np[ear]
	var b := ear
	var c := nn[ear]
	if _area(a, b, c) >= 0.0:
		return false
	var ax := nx[a]
	var bx := nx[b]
	var cx := nx[c]
	var ay := ny[a]
	var by := ny[b]
	var cy := ny[c]
	var x0 := minf(ax, minf(bx, cx))
	var y0 := minf(ay, minf(by, cy))
	var x1 := maxf(ax, maxf(bx, cx))
	var y1 := maxf(ay, maxf(by, cy))
	var min_z := _z_order(x0, y0, min_x, min_y, inv_size)
	var max_z := _z_order(x1, y1, min_x, min_y, inv_size)
	var p := npz[ear]
	var n := nnz[ear]
	# look for points inside the triangle in both directions
	while p >= 0 and nz[p] >= min_z and n >= 0 and nz[n] <= max_z:
		if nx[p] >= x0 and nx[p] <= x1 and ny[p] >= y0 and ny[p] <= y1 and p != a and p != c \
				and _in_triangle_except_first(ax, ay, bx, by, cx, cy, nx[p], ny[p]) and _area(np[p], p, nn[p]) >= 0.0:
			return false
		p = npz[p]
		if nx[n] >= x0 and nx[n] <= x1 and ny[n] >= y0 and ny[n] <= y1 and n != a and n != c \
				and _in_triangle_except_first(ax, ay, bx, by, cx, cy, nx[n], ny[n]) and _area(np[n], n, nn[n]) >= 0.0:
			return false
		n = nnz[n]
	# look for remaining points in decreasing z-order
	while p >= 0 and nz[p] >= min_z:
		if nx[p] >= x0 and nx[p] <= x1 and ny[p] >= y0 and ny[p] <= y1 and p != a and p != c \
				and _in_triangle_except_first(ax, ay, bx, by, cx, cy, nx[p], ny[p]) and _area(np[p], p, nn[p]) >= 0.0:
			return false
		p = npz[p]
	# look for remaining points in increasing z-order
	while n >= 0 and nz[n] <= max_z:
		if nx[n] >= x0 and nx[n] <= x1 and ny[n] >= y0 and ny[n] <= y1 and n != a and n != c \
				and _in_triangle_except_first(ax, ay, bx, by, cx, cy, nx[n], ny[n]) and _area(np[n], n, nn[n]) >= 0.0:
			return false
		n = nnz[n]
	return true


# go through all polygon nodes and cure small local self-intersections
func _cure_local_intersections(start: int, tris: PackedInt32Array) -> int:
	var p := start
	while true:
		var a := np[p]
		var b := nn[nn[p]]
		if not _equals(a, b) and _intersects(a, p, nn[p], b) and _locally_inside(a, b) and _locally_inside(b, a):
			tris.append(ni[a])
			tris.append(ni[p])
			tris.append(ni[b])
			# remove two nodes involved
			_remove(p)
			_remove(nn[p])
			start = b
			p = b
		p = nn[p]
		if p == start:
			break
	return _filter_points(p)


# try splitting polygon into two and triangulate them independently
func _split_earcut(start: int, tris: PackedInt32Array, dim: int, min_x: float, min_y: float, inv_size: float) -> void:
	var a := start
	while true:
		var b := nn[nn[a]]
		while b != np[a]:
			if ni[a] != ni[b] and _is_valid_diagonal(a, b):
				# split the polygon in two by the diagonal
				var c := _split_polygon(a, b)
				# filter colinear points around the cuts
				a = _filter_points(a, nn[a])
				c = _filter_points(c, nn[c])
				# run earcut on each half
				_earcut_linked(a, tris, dim, min_x, min_y, inv_size, 0)
				_earcut_linked(c, tris, dim, min_x, min_y, inv_size, 0)
				return
			b = nn[b]
		a = nn[a]
		if a == start:
			break


# link every hole into the outer loop, producing a single-ring polygon without holes
func _eliminate_holes(data: PackedFloat64Array, hole_indices: PackedInt32Array, outer: int, dim: int) -> int:
	var queue: Array[int] = []
	var count := hole_indices.size()
	for i in count:
		var start := hole_indices[i] * dim
		var end := hole_indices[i + 1] * dim if i < count - 1 else data.size()
		var list := _linked_list(data, start, end, dim, false)
		if list == nn[list]:
			nst[list] = 1
		queue.append(_get_leftmost(list))
	# stable insertion sort (JavaScript's sort is stable)
	for i in range(1, queue.size()):
		var item := queue[i]
		var j := i - 1
		while j >= 0 and _compare_xy_slope(queue[j], item) > 0.0:
			queue[j + 1] = queue[j]
			j -= 1
		queue[j + 1] = item
	# process holes from left to right
	for h in queue:
		outer = _eliminate_hole(h, outer)
	return outer


func _compare_xy_slope(a: int, b: int) -> float:
	var result := nx[a] - nx[b]
	# when the left-most point of 2 holes meet at a vertex, sort the holes counterclockwise
	if result == 0.0:
		result = ny[a] - ny[b]
		if result == 0.0:
			var a_slope := (ny[nn[a]] - ny[a]) / (nx[nn[a]] - nx[a])
			var b_slope := (ny[nn[b]] - ny[b]) / (nx[nn[b]] - nx[b])
			result = a_slope - b_slope
	return result


# find a bridge between vertices that connects hole with an outer ring and link it
func _eliminate_hole(hole: int, outer: int) -> int:
	var bridge := _find_hole_bridge(hole, outer)
	if bridge < 0:
		return outer
	var bridge_reverse := _split_polygon(bridge, hole)
	# filter collinear points around the cuts
	_filter_points(bridge_reverse, nn[bridge_reverse])
	return _filter_points(bridge, nn[bridge])


# David Eberly's algorithm for finding a bridge between hole and outer polygon
func _find_hole_bridge(hole: int, outer: int) -> int:
	var p := outer
	var hx := nx[hole]
	var hy := ny[hole]
	var qx := -INF
	var m := -1
	# find a segment intersected by a ray from the hole's leftmost point to the left
	if _equals(hole, p):
		return p
	while true:
		if _equals(hole, nn[p]):
			return nn[p]
		elif hy <= ny[p] and hy >= ny[nn[p]] and ny[nn[p]] != ny[p]:
			var x := nx[p] + (hy - ny[p]) * (nx[nn[p]] - nx[p]) / (ny[nn[p]] - ny[p])
			if x <= hx and x > qx:
				qx = x
				m = p if nx[p] < nx[nn[p]] else nn[p]
				if x == hx:
					return m
		p = nn[p]
		if p == outer:
			break
	if m < 0:
		return -1
	# look for points inside the triangle of hole point, segment intersection and endpoint
	var stop := m
	var mx := nx[m]
	var my := ny[m]
	var tan_min := INF
	p = m
	while true:
		if hx >= nx[p] and nx[p] >= mx and hx != nx[p] \
				and _in_triangle(hx if hy < my else qx, hy, mx, my, qx if hy < my else hx, hy, nx[p], ny[p]):
			var tan_v := absf(hy - ny[p]) / (hx - nx[p])
			if _locally_inside(p, hole) and (tan_v < tan_min or (tan_v == tan_min and (nx[p] > nx[m] or (nx[p] == nx[m] and _sector_contains_sector(m, p))))):
				m = p
				tan_min = tan_v
		p = nn[p]
		if p == stop:
			break
	return m


func _sector_contains_sector(m: int, p: int) -> bool:
	return _area(np[m], m, np[p]) < 0.0 and _area(nn[p], m, nn[m]) < 0.0


# interlink polygon nodes in z-order
func _index_curve(start: int, min_x: float, min_y: float, inv_size: float) -> void:
	var p := start
	while true:
		if nz[p] == 0:
			nz[p] = _z_order(nx[p], ny[p], min_x, min_y, inv_size)
		npz[p] = np[p]
		nnz[p] = nn[p]
		p = nn[p]
		if p == start:
			break
	nnz[npz[p]] = -1
	npz[p] = -1
	_sort_linked(p)


# Simon Tatham's linked list merge sort algorithm
func _sort_linked(list: int) -> int:
	var num_merges := 0
	var in_size := 1
	while true:
		var p := list
		var e := -1
		list = -1
		var tail := -1
		num_merges = 0
		while p >= 0:
			num_merges += 1
			var q := p
			var p_size := 0
			for i in in_size:
				p_size += 1
				q = nnz[q]
				if q < 0:
					break
			var q_size := in_size
			while p_size > 0 or (q_size > 0 and q >= 0):
				if p_size != 0 and (q_size == 0 or q < 0 or nz[p] <= nz[q]):
					e = p
					p = nnz[p]
					p_size -= 1
				else:
					e = q
					q = nnz[q]
					q_size -= 1
				if tail >= 0:
					nnz[tail] = e
				else:
					list = e
				npz[e] = tail
				tail = e
			p = q
		nnz[tail] = -1
		in_size *= 2
		if num_merges <= 1:
			break
	return list


# z-order of a point given coords and inverse of the longer side of data bbox
static func _z_order(x_in: float, y_in: float, min_x: float, min_y: float, inv_size: float) -> int:
	# coords are transformed into non-negative 15-bit integer range
	var x := int((x_in - min_x) * inv_size)
	var y := int((y_in - min_y) * inv_size)
	x = (x | (x << 8)) & 0x00FF00FF
	x = (x | (x << 4)) & 0x0F0F0F0F
	x = (x | (x << 2)) & 0x33333333
	x = (x | (x << 1)) & 0x55555555
	y = (y | (y << 8)) & 0x00FF00FF
	y = (y | (y << 4)) & 0x0F0F0F0F
	y = (y | (y << 2)) & 0x33333333
	y = (y | (y << 1)) & 0x55555555
	return x | (y << 1)


# find the leftmost node of a polygon ring
func _get_leftmost(start: int) -> int:
	var p := start
	var leftmost := start
	while true:
		if nx[p] < nx[leftmost] or (nx[p] == nx[leftmost] and ny[p] < ny[leftmost]):
			leftmost = p
		p = nn[p]
		if p == start:
			break
	return leftmost


static func _in_triangle(ax: float, ay: float, bx: float, by: float, cx: float, cy: float, px: float, py: float) -> bool:
	return (cx - px) * (ay - py) >= (ax - px) * (cy - py) \
		and (ax - px) * (by - py) >= (bx - px) * (ay - py) \
		and (bx - px) * (cy - py) >= (cx - px) * (by - py)


static func _in_triangle_except_first(ax: float, ay: float, bx: float, by: float, cx: float, cy: float, px: float, py: float) -> bool:
	return not (ax == px and ay == py) and _in_triangle(ax, ay, bx, by, cx, cy, px, py)


# check if a diagonal between two polygon nodes is valid (lies in polygon interior)
func _is_valid_diagonal(a: int, b: int) -> bool:
	return ni[nn[a]] != ni[b] and ni[np[a]] != ni[b] and not _intersects_polygon(a, b) \
		and ((_locally_inside(a, b) and _locally_inside(b, a) and _middle_inside(a, b) \
			and (_area(np[a], a, np[b]) != 0.0 or _area(a, np[b], b) != 0.0)) \
		or (_equals(a, b) and _area(np[a], a, nn[a]) > 0.0 and _area(np[b], b, nn[b]) > 0.0))


# signed area of a triangle
func _area(p: int, q: int, r: int) -> float:
	return (ny[q] - ny[p]) * (nx[r] - nx[q]) - (nx[q] - nx[p]) * (ny[r] - ny[q])


func _equals(p1: int, p2: int) -> bool:
	return nx[p1] == nx[p2] and ny[p1] == ny[p2]


# check if two segments intersect
func _intersects(p1: int, q1: int, p2: int, q2: int) -> bool:
	var o1 := _sign(_area(p1, q1, p2))
	var o2 := _sign(_area(p1, q1, q2))
	var o3 := _sign(_area(p2, q2, p1))
	var o4 := _sign(_area(p2, q2, q1))
	if o1 != o2 and o3 != o4:
		return true
	if o1 == 0 and _on_segment(p1, p2, q1):
		return true
	if o2 == 0 and _on_segment(p1, q2, q1):
		return true
	if o3 == 0 and _on_segment(p2, p1, q2):
		return true
	if o4 == 0 and _on_segment(p2, q1, q2):
		return true
	return false


# for collinear points p, q, r, check if point q lies on segment pr
func _on_segment(p: int, q: int, r: int) -> bool:
	return nx[q] <= maxf(nx[p], nx[r]) and nx[q] >= minf(nx[p], nx[r]) and ny[q] <= maxf(ny[p], ny[r]) and ny[q] >= minf(ny[p], ny[r])


static func _sign(v: float) -> int:
	return 1 if v > 0.0 else (-1 if v < 0.0 else 0)


# check if a polygon diagonal intersects any polygon segments
func _intersects_polygon(a: int, b: int) -> bool:
	var p := a
	while true:
		if ni[p] != ni[a] and ni[nn[p]] != ni[a] and ni[p] != ni[b] and ni[nn[p]] != ni[b] and _intersects(p, nn[p], a, b):
			return true
		p = nn[p]
		if p == a:
			break
	return false


# check if a polygon diagonal is locally inside the polygon
func _locally_inside(a: int, b: int) -> bool:
	if _area(np[a], a, nn[a]) < 0.0:
		return _area(a, b, nn[a]) >= 0.0 and _area(a, np[a], b) >= 0.0
	return _area(a, b, np[a]) < 0.0 or _area(a, nn[a], b) < 0.0


# check if the middle point of a polygon diagonal is inside the polygon
func _middle_inside(a: int, b: int) -> bool:
	var p := a
	var inside := false
	var px := (nx[a] + nx[b]) / 2.0
	var py := (ny[a] + ny[b]) / 2.0
	while true:
		if ((ny[p] > py) != (ny[nn[p]] > py)) and ny[nn[p]] != ny[p] \
				and (px < (nx[nn[p]] - nx[p]) * (py - ny[p]) / (ny[nn[p]] - ny[p]) + nx[p]):
			inside = not inside
		p = nn[p]
		if p == a:
			break
	return inside


# link two polygon vertices with a bridge; same ring: splits the polygon in two, outer ring and hole: merges into one ring
func _split_polygon(a: int, b: int) -> int:
	var a2 := _create(ni[a], nx[a], ny[a])
	var b2 := _create(ni[b], nx[b], ny[b])
	var an := nn[a]
	var bp := np[b]
	nn[a] = b
	np[b] = a
	nn[a2] = an
	np[an] = a2
	nn[b2] = a2
	np[a2] = b2
	nn[bp] = b2
	np[b2] = bp
	return b2
