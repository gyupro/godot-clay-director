extends RefCounted
## addons/godot_clay/look/sculpt_geom.gd — the three.js geometry generators CozyClay's sculpt shapes are built on.
##
## Ported from three.js r187 (MIT), as CozyClay 3.2.2 (AGPL-3.0-or-later) uses them in
##   src/sculpt-geometry.js, src/sculpt-scatter-items.js, src/sculpt-detail.js (toNonIndexed)
## SphereGeometry, BoxGeometry, RoundedBoxGeometry (examples/jsm), CylinderGeometry, TorusGeometry, PolyhedronGeometry /
## IcosahedronGeometry, BufferGeometry.computeVertexNormals / scale / toNonIndexed, mergeGeometries.
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## Geo keeps three's layout (counter-clockwise triangles, optional index list); clay_sculpt.gd flips the winding when it makes
## the ArrayMesh (Godot's front face is clockwise). No uv: CozyClay's materials are triplanar and never read them.


class Geo:
	extends RefCounted
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()                  # empty: non-indexed (every 3 vertices a triangle)

	func triangle_count() -> int:
		return (idx.size() if idx.size() > 0 else pos.size()) / 3

	func copy() -> Geo:
		var g := Geo.new()
		g.pos = pos.duplicate()
		g.nor = nor.duplicate()
		g.col = col.duplicate()
		g.idx = idx.duplicate()
		return g


## BufferGeometry.computeVertexNormals: area-weighted per vertex when indexed, flat per triangle when not.
static func compute_normals(g: Geo) -> void:
	var n := g.pos.size()
	var sums := PackedVector3Array()
	sums.resize(n)
	var p := g.pos
	if g.idx.size() > 0:
		var i := 0
		while i < g.idx.size():
			var a := g.idx[i]
			var b := g.idx[i + 1]
			var c := g.idx[i + 2]
			var f := (p[c] - p[b]).cross(p[a] - p[b])
			sums[a] += f
			sums[b] += f
			sums[c] += f
			i += 3
	else:
		var i := 0
		while i + 2 < n:
			var f := (p[i + 2] - p[i + 1]).cross(p[i] - p[i + 1])
			sums[i] = f
			sums[i + 1] = f
			sums[i + 2] = f
			i += 3
	for i in n:
		sums[i] = normalize0(sums[i])
	g.nor = sums


## Vector3.normalize() of three: a zero vector stays zero.
static func normalize0(v: Vector3) -> Vector3:
	var l := v.length()
	return v / l if l > 0.0 else v


## BufferGeometry.scale: positions scale, normals take the inverse transpose and are renormalized.
static func scale_geo(g: Geo, sx: float, sy: float, sz: float) -> void:
	var s := Vector3(sx, sy, sz)
	for i in g.pos.size():
		g.pos[i] = g.pos[i] * s
	for i in g.nor.size():
		g.nor[i] = normalize0(g.nor[i] / s)


static func to_non_indexed(g: Geo) -> Geo:
	if g.idx.size() == 0:
		return g
	var o := Geo.new()
	var has_n := g.nor.size() == g.pos.size()
	var has_c := g.col.size() == g.pos.size()
	for k in g.idx:
		o.pos.append(g.pos[k])
		if has_n:
			o.nor.append(g.nor[k])
		if has_c:
			o.col.append(g.col[k])
	return o


## SphereGeometry(radius, widthSegments, heightSegments): positions, index and the sphere's own normals.
static func sphere(radius: float, ws: int, hs: int) -> Geo:
	var g := Geo.new()
	var grid: Array = []
	var index := 0
	for iy in hs + 1:
		var row := PackedInt32Array()
		var v := float(iy) / hs
		var theta := v * PI
		var y := radius * cos(theta)
		var ring := sqrt(radius * radius - y * y)
		for ix in ws + 1:
			var u := float(ix) / ws
			var phi := u * TAU
			var vertex := Vector3(-ring * cos(phi), y, ring * sin(phi))
			g.pos.append(vertex)
			g.nor.append(normalize0(vertex))
			row.append(index)
			index += 1
		grid.append(row)
	for iy in hs:
		for ix in ws:
			var a: int = grid[iy][ix + 1]
			var b: int = grid[iy][ix]
			var c: int = grid[iy + 1][ix]
			var d: int = grid[iy + 1][ix + 1]
			if iy != 0:
				g.idx.append_array([a, b, d])
			if iy != hs - 1:
				g.idx.append_array([b, c, d])
	return g


## BoxGeometry(width, height, depth, widthSegments, heightSegments, depthSegments), indexed.
static func box(w: float, h: float, d: float, ws: int, hs: int, ds: int) -> Geo:
	var g := Geo.new()
	var counter := [0]
	_plane(g, counter, 2, 1, 0, -1.0, -1.0, d, h, w, ds, hs)
	_plane(g, counter, 2, 1, 0, 1.0, -1.0, d, h, -w, ds, hs)
	_plane(g, counter, 0, 2, 1, 1.0, 1.0, w, d, h, ws, ds)
	_plane(g, counter, 0, 2, 1, 1.0, -1.0, w, d, -h, ws, ds)
	_plane(g, counter, 0, 1, 2, 1.0, -1.0, w, h, d, ws, hs)
	_plane(g, counter, 0, 1, 2, -1.0, -1.0, w, h, -d, ws, hs)
	return g


static func _plane(g: Geo, counter: Array, u: int, v: int, w: int, udir: float, vdir: float, width: float, height: float, depth: float, gx: int, gy: int) -> void:
	var seg_w := width / gx
	var seg_h := height / gy
	var width_half := width / 2.0
	var height_half := height / 2.0
	var depth_half := depth / 2.0
	var gx1 := gx + 1
	var base: int = counter[0]
	for iy in gy + 1:
		var y := iy * seg_h - height_half
		for ix in gx1:
			var x := ix * seg_w - width_half
			var vec := Vector3.ZERO
			vec[u] = x * udir
			vec[v] = y * vdir
			vec[w] = depth_half
			g.pos.append(vec)
			var nrm := Vector3.ZERO
			nrm[w] = 1.0 if depth > 0.0 else -1.0
			g.nor.append(nrm)
	for iy in gy:
		for ix in gx:
			var a := base + ix + gx1 * iy
			var b := base + ix + gx1 * (iy + 1)
			var c := base + (ix + 1) + gx1 * (iy + 1)
			var dd := base + (ix + 1) + gx1 * iy
			g.idx.append_array([a, b, dd, b, c, dd])
	counter[0] = base + gx1 * (gy + 1)


static func _sign(v: float) -> float:
	return 1.0 if v > 0.0 else (-1.0 if v < 0.0 else 0.0)


## RoundedBoxGeometry(width, height, depth, segments, radius): non-indexed, normals follow the rounding.
static func rounded_box(w: float, h: float, d: float, segments: int, radius: float) -> Geo:
	var total := segments * 2 + 1
	radius = minf(minf(w / 2.0, h / 2.0), minf(d / 2.0, radius))
	var base := to_non_indexed(box(1.0, 1.0, 1.0, total, total, total))
	if total == 1:
		return base
	var half := Vector3(w, h, d) / 2.0 - Vector3(radius, radius, radius)
	var half_segment := 0.5 / total
	for i in base.pos.size():
		var p := base.pos[i]
		var n := Vector3(p.x - _sign(p.x) * half_segment, p.y - _sign(p.y) * half_segment, p.z - _sign(p.z) * half_segment)
		n = normalize0(n)
		base.pos[i] = Vector3(half.x * _sign(p.x) + n.x * radius, half.y * _sign(p.y) + n.y * radius, half.z * _sign(p.z) + n.z * radius)
		base.nor[i] = n
	return base


## CylinderGeometry(top, bottom, height, radialSegments, heightSegments) with both caps (a cap with radius 0 is left out).
static func cylinder(top: float, bottom: float, height: float, radial: int, hsegs: int) -> Geo:
	var g := Geo.new()
	var half_h := height / 2.0
	var index := 0
	var rows: Array = []
	var slope := (bottom - top) / height
	for y in hsegs + 1:
		var row := PackedInt32Array()
		var v := float(y) / hsegs
		var radius := v * (bottom - top) + top
		for x in radial + 1:
			var u := float(x) / radial
			var theta := u * TAU
			var s := sin(theta)
			var c := cos(theta)
			g.pos.append(Vector3(radius * s, -v * height + half_h, radius * c))
			g.nor.append(normalize0(Vector3(s, slope, c)))
			row.append(index)
			index += 1
		rows.append(row)
	for x in radial:
		for y in hsegs:
			var a: int = rows[y][x]
			var b: int = rows[y + 1][x]
			var c: int = rows[y + 1][x + 1]
			var d: int = rows[y][x + 1]
			if top > 0.0 or y != 0:
				g.idx.append_array([a, b, d])
			if bottom > 0.0 or y != hsegs - 1:
				g.idx.append_array([b, c, d])
	for cap in 2:
		var is_top := cap == 0
		var radius := top if is_top else bottom
		if radius <= 0.0:
			continue
		var sgn := 1.0 if is_top else -1.0
		var centre_start := index
		for x in radial:
			g.pos.append(Vector3(0.0, half_h * sgn, 0.0))
			g.nor.append(Vector3(0.0, sgn, 0.0))
			index += 1
		var centre_end := index
		for x in radial + 1:
			var theta := float(x) / radial * TAU
			g.pos.append(Vector3(radius * sin(theta), half_h * sgn, radius * cos(theta)))
			g.nor.append(Vector3(0.0, sgn, 0.0))
			index += 1
		for x in radial:
			var c := centre_start + x
			var i := centre_end + x
			if is_top:
				g.idx.append_array([i, i + 1, c])
			else:
				g.idx.append_array([i + 1, i, c])
	return g


## TorusGeometry(radius, tube, radialSegments, tubularSegments): a ring in the x/y plane.
static func torus(radius: float, tube: float, radial: int, tubular: int) -> Geo:
	var g := Geo.new()
	for j in radial + 1:
		var v := float(j) / radial * TAU
		for i in tubular + 1:
			var u := float(i) / tubular * TAU
			var vertex := Vector3((radius + tube * cos(v)) * cos(u), (radius + tube * cos(v)) * sin(u), tube * sin(v))
			g.pos.append(vertex)
			g.nor.append(normalize0(vertex - Vector3(radius * cos(u), radius * sin(u), 0.0)))
	for j in range(1, radial + 1):
		for i in range(1, tubular + 1):
			var a := (tubular + 1) * j + i - 1
			var b := (tubular + 1) * (j - 1) + i - 1
			var c := (tubular + 1) * (j - 1) + i
			var d := (tubular + 1) * j + i
			g.idx.append_array([a, b, d, b, c, d])
	return g


## IcosahedronGeometry(radius, detail): non-indexed, flat normals when detail is 0.
static func icosahedron(radius: float, detail: int) -> Geo:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var vs := [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var ix := [
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11,
		1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9,
		4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var g := Geo.new()
	var cols := detail + 1
	var k := 0
	while k < ix.size():
		var a: Vector3 = vs[ix[k]]
		var b: Vector3 = vs[ix[k + 1]]
		var c: Vector3 = vs[ix[k + 2]]
		k += 3
		var v: Array = []
		for i in cols + 1:
			var row: Array = []
			var aj := a.lerp(c, float(i) / cols)
			var bj := b.lerp(c, float(i) / cols)
			var rows := cols - i
			for j in rows + 1:
				if j == 0 and i == cols:
					row.append(aj)
				else:
					row.append(aj.lerp(bj, float(j) / rows))
			v.append(row)
		for i in cols:
			for j in 2 * (cols - i) - 1:
				var kk := j / 2
				if j % 2 == 0:
					g.pos.append_array([v[i][kk + 1], v[i + 1][kk], v[i][kk]])
				else:
					g.pos.append_array([v[i][kk + 1], v[i + 1][kk + 1], v[i + 1][kk]])
	for i in g.pos.size():
		g.pos[i] = normalize0(g.pos[i]) * radius
	compute_normals(g)
	return g


## mergeGeometries for indexed or non-indexed parts with the same attributes: concatenated, indices offset.
static func merge(parts: Array) -> Geo:
	var o := Geo.new()
	var indexed := (parts[0] as Geo).idx.size() > 0
	for part in parts:
		var g: Geo = part
		var offset := o.pos.size()
		o.pos.append_array(g.pos)
		o.col.append_array(g.col)
		if indexed:
			for k in g.idx:
				o.idx.append(k + offset)
	return o


## Geometry.translate / rotateX / rotateY / rotateZ / scale on positions (before normals exist).
static func transform_positions(g: Geo, t: Transform3D) -> void:
	for i in g.pos.size():
		g.pos[i] = t * g.pos[i]
