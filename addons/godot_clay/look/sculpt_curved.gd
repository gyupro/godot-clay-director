extends RefCounted
## addons/godot_clay/look/sculpt_curved.gd — geometry for the sculpt shapes that follow points: lathe, tube, extrude.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-geometry-shapes.js   Pieces (welded-normal mesh builder), latheGeometry, tubeFrames, tubeGeometry, mitres, insetLimit, extrudeGeometry
##   src/sculpt-shapes-curved.js     latheRows, tubeCentre, tubeRadii
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## Normals are welded per piece: inside a piece every vertex at one position shares one normal; between pieces they stay apart.
## No uv (CozyClay's materials are triplanar). All the math is done in doubles like the JavaScript.

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Crv := preload("res://addons/godot_clay/look/sculpt_curve.gd")
const Earcut := preload("res://addons/godot_clay/look/sculpt_earcut.gd")

const AROUND := 48
const TUBE_SIDES := 20
const CAP_ROWS := 6
const BEVEL_ROWS := 4
const CREASE := 35.0 * PI / 180.0              # an outline corner that turns more than this keeps a hard edge on the side wall


# ------------------------------------------------------- small vector math ---


static func _sub(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	for i in a.size():
		o.append(a[i] - b[i])
	return o


static func _dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var s := 0.0
	for i in a.size():
		s += a[i] * b[i]
	return s


static func _scale(a: PackedFloat64Array, k: float) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	for i in a.size():
		o.append(a[i] * k)
	return o


static func _cross(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]])


static func _hypot(a: PackedFloat64Array) -> float:
	return sqrt(_dot(a, a))


## The unit vector, or an empty array for a (nearly) zero one.
static func _unit(v: PackedFloat64Array) -> PackedFloat64Array:
	var l := _hypot(v)
	return _scale(v, 1.0 / l) if l > 1e-12 else PackedFloat64Array()


static func _clamp(v: float, limit: float) -> float:
	return minf(limit, maxf(-limit, v))


# -------------------------------------------------------------- the builder ---


## A mesh made of pieces; `weld` maps each vertex to the first vertex at the same position inside its piece.
class Pieces:
	extends RefCounted
	var position := PackedFloat64Array()
	var index := PackedInt32Array()
	var weld := PackedInt32Array()

	func _vertex(keys: Dictionary, x: float, y: float, z: float) -> int:
		var id := position.size() / 3
		var key := Vector3i(int(floorf(x * 1e8 + 0.5)), int(floorf(y * 1e8 + 0.5)), int(floorf(z * 1e8 + 0.5)))
		if not keys.has(key):
			keys[key] = id
		weld.append(keys[key])
		position.append(x)
		position.append(y)
		position.append(z)
		return id

	## A rows x cols piece from `pts` (x, y, z per grid point, row by row). The column step crossed with the row step must point
	## out of the solid.
	func grid(rows: int, cols: int, pts: PackedFloat64Array) -> void:
		var keys := {}
		var ids := PackedInt32Array()
		for k in rows * cols:
			ids.append(_vertex(keys, pts[3 * k], pts[3 * k + 1], pts[3 * k + 2]))
		for i in rows - 1:
			for j in cols - 1:
				var a := ids[i * cols + j]
				var b := ids[i * cols + j + 1]
				var c := ids[(i + 1) * cols + j]
				var d := ids[(i + 1) * cols + j + 1]
				index.append_array([a, b, c, b, d, c])

	## A flat piece: points (x, y, z each) and triangles (Array of 3 point indices), wound outward.
	func fan(pts: PackedFloat64Array, triangles: Array) -> void:
		var keys := {}
		var ids := PackedInt32Array()
		for k in pts.size() / 3:
			ids.append(_vertex(keys, pts[3 * k], pts[3 * k + 1], pts[3 * k + 2]))
		for t in triangles:
			index.append_array([ids[t[0]], ids[t[1]], ids[t[2]]])

	## Area-weighted face normals, summed on each welded position.
	func build() -> G.Geo:
		var count := position.size() / 3
		var sum := PackedFloat64Array()
		sum.resize(position.size())
		var t := 0
		while t < index.size():
			var a := index[t]
			var b := index[t + 1]
			var c := index[t + 2]
			var abx := position[3 * b] - position[3 * a]
			var aby := position[3 * b + 1] - position[3 * a + 1]
			var abz := position[3 * b + 2] - position[3 * a + 2]
			var acx := position[3 * c] - position[3 * a]
			var acy := position[3 * c + 1] - position[3 * a + 1]
			var acz := position[3 * c + 2] - position[3 * a + 2]
			var nx := aby * acz - abz * acy
			var ny := abz * acx - abx * acz
			var nz := abx * acy - aby * acx
			for k in [a, b, c]:
				var w := weld[k]
				sum[w * 3] += nx
				sum[w * 3 + 1] += ny
				sum[w * 3 + 2] += nz
			t += 3
		var g := G.Geo.new()
		for i in count:
			g.pos.append(Vector3(position[3 * i], position[3 * i + 1], position[3 * i + 2]))
			var w := weld[i]
			var sx := sum[w * 3]
			var sy := sum[w * 3 + 1]
			var sz := sum[w * 3 + 2]
			var l := sqrt(sx * sx + sy * sy + sz * sz)
			g.nor.append(Vector3(sx / l, sy / l, sz / l) if l > 1e-12 else Vector3(0, 1, 0))
		g.idx = index
		return g


# -------------------------------------------------------------------- lathe ---


## The drawn profile: [r fraction, y metres from the part's centre].
static func lathe_rows(part: Dictionary, steps: int) -> Array:
	var rows: Array = Crv.monotone_curve(part.profile, steps) if part.smooth else part.profile
	var out: Array = []
	for row in rows:
		out.append(PackedFloat64Array([row[0], (row[1] - 0.5) * part.size.y]))
	return out


static func _lathe_ring(row: PackedFloat64Array, j: int, hx: float, hz: float) -> PackedFloat64Array:
	var angle := (float(j % AROUND) / AROUND) * TAU
	return PackedFloat64Array([row[0] * hx * sin(angle), row[1], row[0] * hz * cos(angle)])


## The profile turned round y with an elliptical section; caps close the ends that stand off the axis, so a pot has a bottom.
static func lathe_geometry(part: Dictionary) -> G.Geo:
	var hx: float = part.size.x / 2.0
	var hz: float = part.size.z / 2.0
	var rows: Array = lathe_rows(part, mini(12, int(ceil(120.0 / (part.profile.size() - 1)))))
	var mesh := Pieces.new()
	var wall := func(from: int, to: int) -> void:
		var pts := PackedFloat64Array()
		for i in to - from + 1:
			for j in AROUND + 1:
				pts.append_array(_lathe_ring(rows[from + i], j, hx, hz))
		mesh.grid(to - from + 1, AROUND + 1, pts)
	if part.smooth:
		wall.call(0, rows.size() - 1)
	else:
		for k in rows.size() - 1:
			wall.call(k, k + 1)
	var cap := func(rim: PackedFloat64Array, top: bool) -> void:
		var zero := PackedFloat64Array([0.0, rim[1]])
		var order: Array = [rim, zero] if top else [zero, rim]
		var pts := PackedFloat64Array()
		for i in 2:
			for j in AROUND + 1:
				pts.append_array(_lathe_ring(order[i], j, hx, hz))
		mesh.grid(2, AROUND + 1, pts)
	if rows[0][0] > 0.0:
		cap.call(rows[0], false)
	if rows[rows.size() - 1][0] > 0.0:
		cap.call(rows[rows.size() - 1], true)
	return mesh.build()


# --------------------------------------------------------------------- tube ---


## The path's points in metres: the box shrunk by the thickness, so the round wall fits.
static func tube_knots(part: Dictionary) -> Array:
	var out: Array = []
	for point in part.path:
		var q := PackedFloat64Array()
		for axis in 3:
			q.append(point[axis] * (part.size[axis] - part.thickness))
		out.append(q)
	return out


static func tube_centre(part: Dictionary, steps: int) -> Array:
	return Crv.monotone_curve(tube_knots(part), steps, part.closed)


## Radius at each centreline sample; taper runs by length, so uneven points taper evenly.
static func tube_radii(part: Dictionary, centre: Array) -> PackedFloat64Array:
	var radius: float = part.thickness / 2.0
	var out := PackedFloat64Array()
	if part.taper == 0.0:
		for i in centre.size():
			out.append(radius)
		return out
	var run: Array[float] = [0.0]
	for k in range(1, centre.size()):
		run.append(run[k - 1] + _hypot(_sub(centre[k], centre[k - 1])))
	for length in run:
		var s: float = length / run[run.size() - 1]
		out.append(radius * (1.0 - maxf(0.0, part.taper) * s - maxf(0.0, -part.taper) * (1.0 - s)))
	return out


## Parallel-transport frames: the ring does not twist where the path bends. On a loop the leftover twist is spread along it.
static func _tube_frames(tangents: Array, closed: bool) -> Array:
	var across := func(t: PackedFloat64Array) -> PackedFloat64Array:
		return _unit(_cross(t, PackedFloat64Array([1.0, 0.0, 0.0]) if absf(t[0]) < 0.9 else PackedFloat64Array([0.0, 1.0, 0.0])))
	var normal: PackedFloat64Array = across.call(tangents[0])
	var frames: Array = []
	for t in tangents:
		var u := _unit(_sub(normal, _scale(t, _dot(normal, t))))
		normal = u if u.size() == 3 else across.call(t)
		frames.append([normal, _cross(t, normal)])
	if not closed:
		return frames
	var n0: PackedFloat64Array = frames[0][0]
	var b0: PackedFloat64Array = frames[0][1]
	var t0: PackedFloat64Array = tangents[0]
	var last: PackedFloat64Array = frames[frames.size() - 1][0]
	var e := _unit(_sub(last, _scale(t0, _dot(last, t0))))
	var end: PackedFloat64Array = e if e.size() == 3 else n0
	var twist := atan2(_dot(end, b0), _dot(end, n0))
	var out: Array = []
	for k in frames.size():
		var angle := (-twist * k) / frames.size()
		var n: PackedFloat64Array = frames[k][0]
		var b: PackedFloat64Array = frames[k][1]
		var turned := PackedFloat64Array()
		for axis in 3:
			turned.append(cos(angle) * n[axis] + sin(angle) * b[axis])
		out.append([turned, _cross(tangents[k], turned)])
	return out


## A round tube along the path; an open one ends in half-balls.
static func tube_geometry(part: Dictionary) -> G.Geo:
	var closed: bool = part.closed
	var segments: int = part.path.size() if closed else part.path.size() - 1
	var centre: Array = tube_centre(part, mini(24, maxi(4, int(ceil(128.0 / segments)))))
	var radii := tube_radii(part, centre)
	var n := centre.size()
	var near := func(k: int) -> PackedFloat64Array:
		return centre[(k + n) % n] if closed else centre[mini(n - 1, maxi(0, k))]
	var previous := PackedFloat64Array([0.0, 1.0, 0.0])
	var tangents: Array = []
	for k in n:
		var u := _unit(_sub(near.call(k + 1), near.call(k - 1)))
		if u.size() == 3:
			previous = u
		tangents.append(previous)
	var frames := _tube_frames(tangents, closed)
	var rows: Array = []                        # each {c, r, frame}
	for k in n:
		rows.append({"c": centre[k], "r": radii[k], "frame": frames[k]})
	if closed:
		rows.append(rows[0])
	else:
		var before: Array = []
		var after: Array = []
		for i in CAP_ROWS:
			var angle := (float(CAP_ROWS - i) / CAP_ROWS) * PI / 2.0
			var cos_a := cos(angle)
			var sin_a := sin(angle)
			var reach0 := radii[0] * sin_a
			before.append({"c": _add(centre[0], _scale(tangents[0], -reach0)), "r": radii[0] * cos_a if i > 0 else 0.0, "frame": frames[0]})
			var reach1 := radii[n - 1] * sin_a
			after.append({"c": _add(centre[n - 1], _scale(tangents[n - 1], reach1)), "r": radii[n - 1] * cos_a if i > 0 else 0.0, "frame": frames[n - 1]})
		after.reverse()
		before.append_array(rows)
		before.append_array(after)
		rows = before
	var mesh := Pieces.new()
	var pts := PackedFloat64Array()
	for i in rows.size():
		var row: Dictionary = rows[i]
		var c: PackedFloat64Array = row.c
		var normal: PackedFloat64Array = row.frame[0]
		var binormal: PackedFloat64Array = row.frame[1]
		for j in TUBE_SIDES + 1:
			var angle := (float(j % TUBE_SIDES) / TUBE_SIDES) * TAU
			var cs := cos(angle)
			var sn := sin(angle)
			for axis in 3:
				pts.append(c[axis] + row.r * (cs * normal[axis] + sn * binormal[axis]))
	mesh.grid(rows.size(), TUBE_SIDES + 1, pts)
	return mesh.build()


static func _add(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	var o := PackedFloat64Array()
	for i in a.size():
		o.append(a[i] + b[i])
	return o


# ------------------------------------------------------------------ extrude ---


## Each corner's inward offset per metre of inset (a mitre, capped at 2x so a spike cannot shoot far).
static func _mitres(loop: Array) -> Array:
	var left := func(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
		return _unit(PackedFloat64Array([a[1] - b[1], b[0] - a[0]]))
	var out: Array = []
	var n := loop.size()
	for i in n:
		var p: PackedFloat64Array = loop[i]
		var n1: PackedFloat64Array = left.call(loop[(i + n - 1) % n], p)
		var n2: PackedFloat64Array = left.call(p, loop[(i + 1) % n])
		var m := _unit(PackedFloat64Array([n1[0] + n2[0], n1[1] + n2[1]]))
		if m.size() != 2:
			m = n1
		var scale := 1.0 / maxf(0.5, _dot(m, n1))
		out.append(PackedFloat64Array([m[0] * scale, m[1] * scale]))
	return out


## The deepest inset before an edge of the loop turns round, which is where a thin spike would fold through itself.
static func _inset_limit(loop: Array, offsets: Array) -> float:
	var limit := INF
	var n := loop.size()
	for i in n:
		var k := (i + 1) % n
		var edge := _sub(loop[k], loop[i])
		var shrink := _dot(_sub(offsets[k], offsets[i]), edge)
		if shrink < 0.0:
			limit = minf(limit, -_dot(edge, edge) / shrink)
	return limit


static func _loop_metres(loop: Array, size: Vector3, ccw: bool) -> Array:
	var points: Array = []
	for p in loop:
		points.append(PackedFloat64Array([p[0] * size.x, p[1] * size.y]))
	if (Crv.signed_area(points) > 0.0) == ccw:
		return points
	points.reverse()
	return points


## The outline pushed through size z, with an optional rounded bevel and holes.
static func extrude_geometry(part: Dictionary) -> G.Geo:
	var size: Vector3 = part.size
	var hx := size.x / 2.0
	var hy := size.y / 2.0
	var hz := size.z / 2.0
	var loops: Array = [_loop_metres(part.outline, size, true)]
	for hole in part.get("holes", []):
		loops.append(_loop_metres(hole, size, false))
	var spans: Array[float] = []
	for axis in 2:
		var lo := INF
		var hi := -INF
		for p in loops[0]:
			lo = minf(lo, p[axis])
			hi = maxf(hi, p[axis])
		spans.append(hi - lo)
	var bevel: float = (part.roundness * minf(size.z, minf(spans[0], spans[1]))) / 2.0
	var offsets: Array = []
	for loop in loops:
		offsets.append(_mitres(loop))
	var limit := INF
	for l in loops.size():
		limit = minf(limit, _inset_limit(loops[l], offsets[l]))
	# star points and thin arms take a shallower inset than the bevel's depth, so the face never folds
	var inset := minf(bevel, 0.5 * limit)
	var quarter: Array = []                     # [offset, z]
	for i in (BEVEL_ROWS + 1 if bevel > 0.0 else 1):
		var angle := (float(i) / BEVEL_ROWS) * (PI / 2.0)
		quarter.append([inset * (1.0 - sin(angle)), hz - bevel * (1.0 - cos(angle))])
	var back: Array = []
	for q in quarter:
		back.append([q[0], -q[1]])
	var front: Array = quarter.duplicate()
	front.reverse()
	var section: Array = back.duplicate()
	section.append_array(front.slice(1) if back[back.size() - 1][1] == front[0][1] else front)
	var at := func(l: int, i: int, depth: float) -> PackedFloat64Array:
		return PackedFloat64Array([_clamp(loops[l][i][0] + offsets[l][i][0] * depth, hx), _clamp(loops[l][i][1] + offsets[l][i][1] * depth, hy)])
	var mesh := Pieces.new()
	for l in loops.size():
		var loop: Array = loops[l]
		var n := loop.size()
		var corners: Array[int] = []
		for i in n:
			var p: PackedFloat64Array = loop[i]
			var u1 := _unit(_sub(p, loop[(i + n - 1) % n]))
			var u2 := _unit(_sub(loop[(i + 1) % n], p))
			if u1.size() == 0 or u2.size() == 0:
				continue
			var turn := acos(clampf(_dot(u1, u2), -1.0, 1.0))
			if turn > CREASE:
				corners.append(i)
		var runs: Array = []
		if corners.is_empty():
			runs.append([0, n])
		else:
			for k in corners.size():
				runs.append([corners[k], corners[k + 1] if k + 1 < corners.size() else corners[0] + n])
		for run in runs:
			var from: int = run[0]
			var to: int = run[1]
			var pts := PackedFloat64Array()
			for i in section.size():
				for j in to - from + 1:
					var k := from + j
					var xy: PackedFloat64Array = at.call(l, k % n, section[i][0])
					pts.append(xy[0])
					pts.append(xy[1])
					pts.append(section[i][1])
			mesh.grid(section.size(), to - from + 1, pts)
	var flat: Array = []                        # [loop, point]
	for l in loops.size():
		for i in loops[l].size():
			flat.append([l, i])
	var holes_only: Array = loops.slice(1)
	var faces: Array = []
	for face in Earcut.triangulate_shape(loops[0], holes_only):
		var tri: Array = []
		for k in face:
			tri.append(loops[flat[k][0]][flat[k][1]])
		faces.append(face if Crv.signed_area(tri) >= 0.0 else PackedInt32Array([face[0], face[2], face[1]]))
	for sign_v in [1.0, -1.0]:
		var pts := PackedFloat64Array()
		for f in flat:
			var xy: PackedFloat64Array = at.call(f[0], f[1], inset)
			pts.append(xy[0])
			pts.append(xy[1])
			pts.append(sign_v * hz)
		if sign_v > 0.0:
			mesh.fan(pts, faces)
		else:
			var flipped: Array = []
			for f in faces:
				flipped.append([f[0], f[2], f[1]])
			mesh.fan(pts, flipped)
	return mesh.build()
