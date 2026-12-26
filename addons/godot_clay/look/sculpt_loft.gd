extends RefCounted
## addons/godot_clay/look/sculpt_loft.gd — the `loft` and `convex` sculpt shapes: rings, skin, rocks and hulls.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-loft-rings.js            loftRings (sections -> rings: Catmull-Rom outlines, monotone cubic in y, resampling)
##   src/sculpt-shapes-loft-convex.js    rockPoints (seeded Fibonacci rock), convexPoints
##   src/sculpt-geometry-loft-convex.js  loftGeometry, convexGeometry, creaseNormals
## and from three.js r187 (MIT) examples/jsm/geometries/LoftGeometry.js and ConvexGeometry.js.
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## The convex hull is an incremental one (three uses quickhull): for points in general position the hull is unique, so the same
## facets come out; where four or more points are exactly coplanar the split into triangles can differ, the surface does not.

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const N := preload("res://addons/godot_clay/look/sculpt_noise.gd")
const Earcut := preload("res://addons/godot_clay/look/sculpt_earcut.gd")

const RING_POINTS := 48
const SPAN_STEPS := 6
const CURVE_STEPS := 8
const CORNER_STEPS := 6
const SHARP_TURN := 0.8660254037844387          # cos(30 degrees)
const LOFT_CREASE := 40.0 * PI / 180.0


static func _p2(x: float, y: float) -> PackedFloat64Array:
	return PackedFloat64Array([x, y])


static func _lerp2(a: PackedFloat64Array, b: PackedFloat64Array, t: float) -> PackedFloat64Array:
	return _p2(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


static func _dist(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return sqrt((b[0] - a[0]) * (b[0] - a[0]) + (b[1] - a[1]) * (b[1] - a[1]))


static func _round_js(v: float) -> float:
	return floorf(v + 0.5)


## Twice the signed area in (x, z): positive runs from +x toward +z.
static func signed_area2(ring: Array) -> float:
	var total := 0.0
	for i in ring.size():
		var a: PackedFloat64Array = ring[i]
		var b: PackedFloat64Array = ring[(i + 1) % ring.size()]
		total += a[0] * b[1] - b[0] * a[1]
	return total


static func _centroid(ring: Array) -> PackedFloat64Array:
	var cx := 0.0
	var cz := 0.0
	for i in ring.size():
		var a: PackedFloat64Array = ring[i]
		var b: PackedFloat64Array = ring[(i + 1) % ring.size()]
		var cross := a[0] * b[1] - b[0] * a[1]
		cx += (a[0] + b[0]) * cross
		cz += (a[1] + b[1]) * cross
	var area := signed_area2(ring)
	return _p2(cx / (3.0 * area), cz / (3.0 * area))


## Drops repeated points, including a last point that repeats the first.
static func _dedupe(ring: Array) -> Array:
	var out: Array = []
	for i in ring.size():
		if i == 0 or _dist(ring[i], ring[i - 1]) > 1e-9:
			out.append(ring[i])
	while out.size() > 1 and _dist(out[0], out[out.size() - 1]) <= 1e-9:
		out.pop_back()
	return out


## w by d, centred on (x, z), corners rounded by roundness x half the short side.
static func _rounded_rect(s: Dictionary) -> Array:
	var hx: float = s.w / 2.0
	var hz: float = s.d / 2.0
	var r: float = s.roundness * minf(hx, hz)
	var steps := CORNER_STEPS if r > 0.0 else 0
	var points: Array = []
	for corner in [[hx - r, hz - r, 0], [r - hx, hz - r, 1], [r - hx, r - hz, 2], [hx - r, r - hz, 3]]:
		for i in steps + 1:
			var angle: float = (corner[2] + (float(i) / steps if steps > 0 else 0.5)) * (PI / 2.0)
			points.append(_p2(s.x + corner[0] + r * cos(angle), s.z + corner[1] + r * sin(angle)))
	return points


## A closed centripetal Catmull-Rom curve through `points` (three.js's formulation).
static func _catmull_rom(points: Array) -> Array:
	var n := points.size()
	var out: Array = []
	for i in n:
		var p0: PackedFloat64Array = points[(i - 1 + n) % n]
		var p1: PackedFloat64Array = points[i]
		var p2: PackedFloat64Array = points[(i + 1) % n]
		var p3: PackedFloat64Array = points[(i + 2) % n]
		var dt1 := sqrt(_dist(p1, p2))
		var dt0 := sqrt(_dist(p0, p1))
		var dt2 := sqrt(_dist(p2, p3))
		if dt1 < 1e-4:
			dt1 = 1.0
		if dt0 < 1e-4:
			dt0 = dt1
		if dt2 < 1e-4:
			dt2 = dt1
		var cs: Array = []
		for k in 2:
			var t1 := ((p1[k] - p0[k]) / dt0 - (p2[k] - p0[k]) / (dt0 + dt1) + (p2[k] - p1[k]) / dt1) * dt1
			var t2 := ((p2[k] - p1[k]) / dt1 - (p3[k] - p1[k]) / (dt1 + dt2) + (p3[k] - p2[k]) / dt2) * dt1
			cs.append([p1[k], t1, -3.0 * p1[k] + 3.0 * p2[k] - 2.0 * t1 - t2, 2.0 * p1[k] - 2.0 * p2[k] + t1 + t2])
		for s in CURVE_STEPS:
			var t := float(s) / CURVE_STEPS
			out.append(_p2(cs[0][0] + t * (cs[0][1] + t * (cs[0][2] + t * cs[0][3])), cs[1][0] + t * (cs[1][1] + t * (cs[1][2] + t * cs[1][3]))))
	return out


static func _extent(ring: Array, k: int) -> Vector2:
	var lo := INF
	var hi := -INF
	for p in ring:
		lo = minf(lo, p[k])
		hi = maxf(hi, p[k])
	return Vector2(lo, hi)


## Maps the curve's box onto the outline's box.
static func _fit_into(curve: Array, outline: Array) -> Array:
	var from_r := [_extent(curve, 0), _extent(curve, 1)]
	var to_r := [_extent(outline, 0), _extent(outline, 1)]
	var out: Array = []
	for point in curve:
		var q := PackedFloat64Array()
		for k in 2:
			var f: Vector2 = from_r[k]
			var t: Vector2 = to_r[k]
			q.append(t.x + ((point[k] - f.x) * (t.y - t.x)) / (f.y - f.x) if f.y - f.x > 1e-12 else point[k])
		out.append(q)
	return out


## The ring rotated to start where the line x = centroid x leaves its front (+z).
static func _start_at_front(ring: Array) -> Array:
	var cx: float = _centroid(ring)[0]
	var best_i := -1
	var best_t := 0.0
	var best_z := 0.0
	for i in ring.size():
		var a: PackedFloat64Array = ring[i]
		var b: PackedFloat64Array = ring[(i + 1) % ring.size()]
		if (a[0] - cx) * (b[0] - cx) > 0.0:
			continue
		var t := 0.0 if a[0] == b[0] else (cx - a[0]) / (b[0] - a[0])
		var z := a[1] + (b[1] - a[1]) * t
		if best_i < 0 or z > best_z:
			best_i = i
			best_t = t
			best_z = z
	if best_i < 0:
		return ring
	var start := _lerp2(ring[best_i], ring[(best_i + 1) % ring.size()], best_t)
	var seq: Array = [start]
	seq.append_array(ring.slice(best_i + 1))
	seq.append_array(ring.slice(0, best_i + 1))
	return _dedupe(seq)


## `count` samples spaced evenly by arc length (ring scaled to a unit box), each sharp corner taking its nearest sample's place.
static func _resample(ring: Array, count: int) -> Array:
	var n := ring.size()
	var span: Array[float] = []
	for k in 2:
		var e := _extent(ring, k)
		span.append(maxf(1e-9, e.y - e.x))
	var lengths: Array[float] = []
	var total := 0.0
	for i in n:
		var p: PackedFloat64Array = ring[i]
		var q: PackedFloat64Array = ring[(i + 1) % n]
		var l := sqrt(pow((q[0] - p[0]) / span[0], 2.0) + pow((q[1] - p[1]) / span[1], 2.0))
		lengths.append(l)
		total += l
	var out: Array = []
	var edge := 0
	var walked := 0.0
	for j in count:
		var target := (float(j) / count) * total
		while edge < n - 1 and walked + lengths[edge] < target:
			walked += lengths[edge]
			edge += 1
		out.append(_lerp2(ring[edge], ring[(edge + 1) % n], minf(1.0, (target - walked) / lengths[edge]) if lengths[edge] > 0.0 else 0.0))
	var taken := {}
	walked = 0.0
	for i in n:
		var point: PackedFloat64Array = ring[i]
		var before: PackedFloat64Array = ring[(i - 1 + n) % n]
		var after: PackedFloat64Array = ring[(i + 1) % n]
		var turn := ((point[0] - before[0]) * (after[0] - point[0]) + (point[1] - before[1]) * (after[1] - point[1])) / (_dist(before, point) * _dist(point, after))
		var k := int(_round_js((walked / total) * count)) % count
		if turn < SHARP_TURN and not taken.has(k):
			taken[k] = true
			out[k] = point
		walked += lengths[i]
	return out


## One section as RING_POINTS [x, z] fractions, wound the way LoftGeometry faces outward (negative signed area).
static func _section_ring(section: Dictionary, smooth: bool) -> Array:
	var outline: Array = section.points if section.has("points") else _rounded_rect(section)
	var ring: Array = _dedupe(_fit_into(_catmull_rom(outline), outline) if section.has("points") and smooth else outline)
	if signed_area2(ring) > 0.0:
		ring.reverse()
	return _resample(_start_at_front(ring), RING_POINTS)


## Fritsch-Carlson tangents: Catmull-Rom slopes, limited so each span stays monotone.
static func _monotone_slopes(ys: Array, values: Array) -> Array:
	var n := ys.size()
	var delta: Array[float] = []
	for k in n - 1:
		delta.append((values[k + 1] - values[k]) / (ys[k + 1] - ys[k]))
	var slopes: Array[float] = []
	for k in n:
		if k == 0:
			slopes.append(delta[0])
		elif k == n - 1:
			slopes.append(delta[n - 2])
		elif delta[k - 1] * delta[k] <= 0.0:
			slopes.append(0.0)
		else:
			slopes.append((delta[k - 1] + delta[k]) / 2.0)
	for k in delta.size():
		var d := delta[k]
		if d == 0.0:
			slopes[k] = 0.0
			slopes[k + 1] = 0.0
			continue
		var a := slopes[k] / d
		var b := slopes[k + 1] / d
		var s := a * a + b * b
		if s > 9.0:
			slopes[k] = (3.0 * a * d) / sqrt(s)
			slopes[k + 1] = (3.0 * b * d) / sqrt(s)
	return slopes


static func _hermite(y0: float, y1: float, v0: float, v1: float, m0: float, m1: float, y: float) -> float:
	var h := y1 - y0
	var t := (y - y0) / h
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * v0 + (t3 - 2.0 * t2 + t) * h * m0 + (-2.0 * t3 + 3.0 * t2) * v1 + (t3 - t2) * h * m1


## The loft's rings, bottom to top, each an Array of PackedFloat64Array [x, y, z] metres in the part's frame, plus `at`: the
## index of the ring each authored section became.  Returns {rings, at}.
static func loft_rings(part: Dictionary) -> Dictionary:
	var size: Vector3 = part.size
	var ys: Array = []
	var sections: Array = []
	for section in part.sections:
		ys.append(float(section.y))
		sections.append(_section_ring(section, part.smooth))
	var levels: Array = []                     # [y, ring]
	var at: Array = []
	if not part.smooth:
		for k in sections.size():
			at.append(levels.size())
			levels.append([ys[k], sections[k]])
	else:
		var slopes: Array = []
		for j in RING_POINTS:
			var per_axis: Array = []
			for axis in 2:
				var column: Array = []
				for ring in sections:
					column.append(ring[j][axis])
				per_axis.append(_monotone_slopes(ys, column))
			slopes.append(per_axis)
		for k in ys.size():
			at.append(levels.size())
			levels.append([ys[k], sections[k]])
			if k == ys.size() - 1:
				break
			for s in range(1, SPAN_STEPS):
				var y: float = ys[k] + ((ys[k + 1] - ys[k]) * s) / SPAN_STEPS
				var ring: Array = []
				for j in RING_POINTS:
					var q := PackedFloat64Array()
					for axis in 2:
						q.append(_hermite(ys[k], ys[k + 1], sections[k][j][axis], sections[k + 1][j][axis], slopes[j][axis][k], slopes[j][axis][k + 1], y))
					ring.append(q)
				levels.append([y, ring])
	var rings: Array = []
	for level in levels:
		var out: Array = []
		for p in level[1]:
			out.append(PackedFloat64Array([p[0] * size.x, (level[0] - 0.5) * size.y, p[1] * size.z]))
		rings.append(out)
	return {"rings": rings, "at": at}


# -------------------------------------------------------------- loft skin ---


static func _sub3(a: PackedFloat64Array, b: PackedFloat64Array) -> Vector3:
	return Vector3(a[0] - b[0], a[1] - b[1], a[2] - b[2])


## three's LoftGeometry with capStart and capEnd, then CozyClay's fixes (level caps) and, unless smooth, creased facets.
static func loft_geometry(part: Dictionary) -> G.Geo:
	var sections: Array = loft_rings(part).rings
	var rows := sections.size()
	var columns: int = (sections[0] as Array).size()
	var per_row := columns + 1
	var g := G.Geo.new()
	for i in rows:
		for j in per_row:
			var q: PackedFloat64Array = sections[i][j % columns]
			g.pos.append(Vector3(q[0], q[1], q[2]))
	for i in rows - 1:
		for j in per_row - 1:
			var a := i * per_row + j
			var b := i * per_row + j + 1
			var c := (i + 1) * per_row + j + 1
			var d := (i + 1) * per_row + j
			g.idx.append_array([a, b, d, b, c, d])
	_loft_cap(g, sections, 0, columns)
	_loft_cap(g, sections, rows - 1, columns)
	G.compute_normals(g)
	# the seam vertices of closed sections are duplicated, so their normals are averaged
	for i in rows:
		var a := i * per_row
		var b := i * per_row + (per_row - 1)
		var m := G.normalize0(g.nor[a] + g.nor[b])
		g.nor[a] = m
		g.nor[b] = m
	# the caps come last and are level: set outright
	var first := g.nor.size() - 2 * columns
	for i in range(first, g.nor.size()):
		g.nor[i] = Vector3(0.0, -1.0 if i < first + columns else 1.0, 0.0)
	if part.smooth:
		return g
	var faceted := G.to_non_indexed(g)
	_crease_normals(faceted, LOFT_CREASE)
	return faceted


static func _loft_cap(g: G.Geo, sections: Array, section_index: int, columns: int) -> void:
	var rows := sections.size()
	var section: Array = sections[section_index]
	# Plain floats in three's operation order (divideScalar multiplies by 1 / s), so the contour is bit for bit three's.
	var cx := 0.0
	var cy := 0.0
	var cz := 0.0
	var nx := 0.0
	var ny := 0.0
	var nz := 0.0
	for i in columns:
		var p: PackedFloat64Array = section[i]
		var q: PackedFloat64Array = section[(i + 1) % columns]
		cx += p[0]
		cy += p[1]
		cz += p[2]
		nx += (p[1] - q[1]) * (p[2] + q[2])
		ny += (p[2] - q[2]) * (p[0] + q[0])
		nz += (p[0] - q[0]) * (p[1] + q[1])
	var inv_c := 1.0 / columns
	cx *= inv_c
	cy *= inv_c
	cz *= inv_c
	var inv_l := 1.0 / (sqrt(nx * nx + ny * ny + nz * nz))
	nx *= inv_l
	ny *= inv_l
	nz *= inv_l
	# make sure the cap faces away from the rest of the surface
	var neighbor: Array = sections[1 if section_index == 0 else rows - 2]
	var mx := 0.0
	var my := 0.0
	var mz := 0.0
	for i in columns:
		var q: PackedFloat64Array = neighbor[i]
		mx += q[0]
		my += q[1]
		mz += q[2]
	mx = mx * inv_c - cx
	my = my * inv_c - cy
	mz = mz * inv_c - cz
	if nx * mx + ny * my + nz * mz > 0.0:
		nx = -nx
		ny = -ny
		nz = -nz
	# project the section onto the cap plane
	var tx := 1.0
	var ty := 0.0
	var tz := 0.0
	if absf(nx) > 0.9:
		tx = 0.0
		ty = 1.0
	var bx := ny * tz - nz * ty
	var by := nz * tx - nx * tz
	var bz := nx * ty - ny * tx
	var inv_b := 1.0 / (sqrt(bx * bx + by * by + bz * bz))
	bx *= inv_b
	by *= inv_b
	bz *= inv_b
	tx = by * nz - bz * ny
	ty = bz * nx - bx * nz
	tz = bx * ny - by * nx
	var contour: Array = []
	var points: Array = section.duplicate()
	for i in columns:
		var q: PackedFloat64Array = points[i]
		var dx: float = q[0] - cx
		var dy: float = q[1] - cy
		var dz: float = q[2] - cz
		contour.append(PackedFloat64Array([dx * tx + dy * ty + dz * tz, dx * bx + dy * by + dz * bz]))
	# triangulateShape() expects counter-clockwise contours
	var area := 0.0
	for i in columns:
		var p: PackedFloat64Array = contour[(i + columns - 1) % columns]
		var q: PackedFloat64Array = contour[i]
		area += p[0] * q[1] - q[0] * p[1]
	if area * 0.5 < 0.0:
		contour.reverse()
		points.reverse()
	var faces := Earcut.triangulate_shape(contour, [])
	var offset := g.pos.size()
	for i in columns:
		var q: PackedFloat64Array = points[i]
		g.pos.append(Vector3(q[0], q[1], q[2]))
	for face in faces:
		g.idx.append_array([offset + face[0], offset + face[1], offset + face[2]])


## Normals for a non-indexed mesh: each corner averages the area-weighted normals of the faces that share its position and turn
## less than `crease` from its own face.
static func _crease_normals(g: G.Geo, crease: float) -> void:
	var n := g.pos.size()
	var faces := n / 3
	var face_normals := PackedVector3Array()
	var faces_at := {}
	for f in faces:
		var a := g.pos[3 * f]
		var b := g.pos[3 * f + 1]
		var c := g.pos[3 * f + 2]
		face_normals.append((c - b).cross(a - b))
		for k in 3:
			var key := _key(g.pos[3 * f + k])
			if not faces_at.has(key):
				faces_at[key] = PackedInt32Array()
			faces_at[key].append(f)
	var limit := cos(crease)
	var previous := g.nor
	var out := PackedVector3Array()
	out.resize(n)
	for i in n:
		var own := G.normalize0(face_normals[i / 3])
		var total := Vector3.ZERO
		for f in faces_at[_key(g.pos[i])]:
			if G.normalize0(face_normals[f]).dot(own) >= limit:
				total += face_normals[f]
		# a zero-area face has no direction of its own: it keeps the one it had
		if total.length_squared() == 0.0 and previous.size() == n:
			total = previous[i]
		out[i] = G.normalize0(total)
	g.nor = out


static func _key(v: Vector3) -> Vector3i:
	return Vector3i(int(_round_js(v.x * 1e6)), int(_round_js(v.y * 1e6)), int(_round_js(v.z * 1e6)))


# ------------------------------------------------------------------ convex ---


## A rock of about `facet_count` triangles: a jittered Fibonacci sphere, tipped, pulled in by up to 12%, stretched to fill its box.
## Returns fractions (-0.5..0.5) as an Array of PackedFloat64Array [x, y, z].
static func rock_points(seed_value: int, facet_count: int) -> Array:
	var random := N.seeded_random(seed_value)
	var count := facet_count / 2 + 2
	var tilt := acos(1.0 - 2.0 * random.next())
	var spin := TAU * random.next()
	var golden := PI * (3.0 - sqrt(5.0))
	var raw: Array = []
	for i in count:
		var y := clampf(1.0 - (2.0 * (i + 0.5)) / count + (random.next() - 0.5) / count, -1.0, 1.0)
		var angle := i * golden + (random.next() - 0.5) * golden * 0.5
		var ring := sqrt(1.0 - y * y)
		var radius := 0.88 + 0.12 * random.next()
		var x0 := cos(angle) * ring
		var y0 := y
		var z0 := sin(angle) * ring
		var y1 := y0 * cos(tilt) - z0 * sin(tilt)
		var z1 := y0 * sin(tilt) + z0 * cos(tilt)
		raw.append(PackedFloat64Array([(x0 * cos(spin) + z1 * sin(spin)) * radius, y1 * radius, (z1 * cos(spin) - x0 * sin(spin)) * radius]))
	var ranges: Array = [_extent(raw, 0), _extent(raw, 1), _extent(raw, 2)]
	var out: Array = []
	for p in raw:
		var q := PackedFloat64Array()
		for k in 3:
			var r: Vector2 = ranges[k]
			q.append(_tidy((p[k] - (r.x + r.y) / 2.0) / (r.y - r.x)))
		out.append(q)
	return out


static func _tidy(value: float) -> float:
	var r := floorf(value * 1e4 + 0.5) / 1e4
	return 0.0 if r == 0.0 else r


static func convex_fractions(part: Dictionary) -> Array:
	return part.points if part.has("points") else rock_points(int(part.seed), int(part.facetCount))


## The hull's points in metres, in the part's frame.
static func convex_points(part: Dictionary) -> Array:
	var size: Vector3 = part.size
	var out: Array = []
	for p in convex_fractions(part):
		out.append(Vector3(p[0] * size.x, p[1] * size.y, p[2] * size.z))
	return out


## ConvexGeometry: flat facet normals, non-indexed, counter-clockwise outward. `facets: false` smooths all of them.
static func convex_geometry(part: Dictionary) -> G.Geo:
	var g := G.Geo.new()
	var tris := hull_triangles(convex_points(part))
	for t in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var n := G.normalize0((c - b).cross(a - b))
		g.pos.append_array([a, b, c])
		g.nor.append_array([n, n, n])
	if not part.facets:
		_crease_normals(g, PI)
	return g


## Convex hull triangles (each [a, b, c] counter-clockwise seen from outside) of a point list.
static func hull_triangles(pts: Array) -> Array:
	var n := pts.size()
	if n < 4:
		return []
	var tol_scale := Vector3.ZERO
	for p in pts:
		tol_scale = Vector3(maxf(tol_scale.x, absf(p.x)), maxf(tol_scale.y, absf(p.y)), maxf(tol_scale.z, absf(p.z)))
	# Godot's Vector3 is float32, so the tolerance is three float32 epsilons of the coordinate scale (three: 3 * Number.EPSILON)
	var tol := 3.0 * 1.1920929e-7 * (tol_scale.x + tol_scale.y + tol_scale.z)
	# the two most distant of the six axis extremes, then the point farthest from their line, then from their plane
	var ext: Array[int] = []
	for axis in 3:
		var lo := 0
		var hi := 0
		for i in n:
			if pts[i][axis] < pts[lo][axis]:
				lo = i
			if pts[i][axis] > pts[hi][axis]:
				hi = i
		ext.append(lo)
		ext.append(hi)
	var i0 := -1
	var i1 := -1
	var best := -1.0
	for a in ext:
		for b in ext:
			var d: float = (pts[a] - pts[b]).length_squared()
			if d > best:
				best = d
				i0 = a
				i1 = b
	if best <= tol * tol:
		return []
	var line: Vector3 = (pts[i1] - pts[i0]).normalized()
	var i2 := -1
	best = -1.0
	for i in n:
		var d: float = (pts[i] - pts[i0]).cross(line).length()
		if d > best:
			best = d
			i2 = i
	if best <= tol:
		return []
	var plane_n: Vector3 = (pts[i1] - pts[i0]).cross(pts[i2] - pts[i0]).normalized()
	var i3 := -1
	best = -1.0
	for i in n:
		var d := absf(plane_n.dot(pts[i] - pts[i0]))
		if d > best:
			best = d
			i3 = i
	if best <= tol:
		return []
	var faces: Array = []                    # each {v: [a, b, c], n: Vector3, o: float}
	var tetra := [[i0, i1, i2], [i0, i3, i1], [i1, i3, i2], [i2, i3, i0]]
	var centre: Vector3 = (pts[i0] + pts[i1] + pts[i2] + pts[i3]) / 4.0
	for f in tetra:
		faces.append(_make_face(pts, f[0], f[1], f[2], centre))
	for p in n:
		if p == i0 or p == i1 or p == i2 or p == i3:
			continue
		var visible: Array[int] = []
		for f in faces.size():
			if faces[f].n.dot(pts[p]) - faces[f].o > tol:
				visible.append(f)
		if visible.is_empty():
			continue
		var edges := {}
		for f in visible:
			var v: Array = faces[f].v
			for e in 3:
				edges[Vector2i(v[e], v[(e + 1) % 3])] = true
		var keep: Array = []
		for f in faces.size():
			if not visible.has(f):
				keep.append(faces[f])
		for e in edges.keys():
			if not edges.has(Vector2i(e.y, e.x)):
				keep.append(_make_face(pts, e.x, e.y, p, centre))
		faces = keep
	var out: Array = []
	for f in faces:
		out.append([pts[f.v[0]], pts[f.v[1]], pts[f.v[2]]])
	return out


static func _make_face(pts: Array, a: int, b: int, c: int, inside: Vector3) -> Dictionary:
	var nrm: Vector3 = (pts[b] - pts[a]).cross(pts[c] - pts[a]).normalized()
	var o := nrm.dot(pts[a])
	if nrm.dot(inside) - o > 0.0:
		return {"v": [a, c, b], "n": -nrm, "o": -o}
	return {"v": [a, b, c], "n": nrm, "o": o}
