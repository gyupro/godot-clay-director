extends RefCounted
## addons/godot_clay/look/sculpt_shapes.gd — one geometry per sculpt shape: blob, box, cylinder, torus, frame and the shapes that follow points.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-geometry.js   blobGeometry (superellipsoid on a UV sphere, taper), boxGeometry, cylinderGeometry, torusGeometry, frameGeometry, sculptPartGeometry
##   src/sculpt-shapes.js     BLOB_TAPER
## and from three.js r187 (MIT) ExtrudeGeometry (no bevel, one step: the frame).
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Earcut := preload("res://addons/godot_clay/look/sculpt_earcut.gd")
const Curved := preload("res://addons/godot_clay/look/sculpt_curved.gd")
const Loft := preload("res://addons/godot_clay/look/sculpt_loft.gd")
const Detail := preload("res://addons/godot_clay/look/sculpt_detail.gd")

## How far a full taper narrows a blob's end.
const BLOB_TAPER := 0.6


## roundness 0..1 -> superellipse exponent 2..8
static func blob_exponent(roundness: float) -> float:
	return 2.0 + 6.0 * roundness


## The x/z scale at height fraction t (-1 bottom, +1 top). Positive taper narrows the top, negative narrows the bottom.
static func taper_scale(taper: float, t: float, strength: float) -> float:
	if taper > 0.0:
		return 1.0 - taper * strength * ((t + 1.0) / 2.0)
	if taper < 0.0:
		return 1.0 + taper * strength * ((1.0 - t) / 2.0)
	return 1.0


static func blob_geometry(part: Dictionary) -> G.Geo:
	var half: Vector3 = part.size / 2.0
	var p := blob_exponent(part.roundness)
	var g := G.sphere(1.0, 64, 48)
	for i in g.pos.size():
		var v := g.pos[i]
		var s := pow(absf(v.x), p) + pow(absf(v.y), p) + pow(absf(v.z), p)
		var m := pow(s, -1.0 / p) if s > 0.0 else 0.0
		var x := v.x * m
		var y := v.y * m
		var z := v.z * m
		var k := taper_scale(part.taper, y, BLOB_TAPER)
		g.pos[i] = Vector3(x * half.x * k, y * half.y, z * half.z * k)
	G.compute_normals(g)
	return g


static func box_geometry(part: Dictionary) -> G.Geo:
	var s: Vector3 = part.size
	var radius: float = part.roundness * minf(s.x, minf(s.y, s.z)) / 2.0
	if radius <= 1e-4:
		return G.box(s.x, s.y, s.z, 1, 1, 1)
	return G.rounded_box(s.x, s.y, s.z, 4, radius)


## An upright cylinder with an elliptical section (size x by size z). Taper 1 is a cone; -1 is a cone standing on its point.
static func cylinder_geometry(part: Dictionary) -> G.Geo:
	var s: Vector3 = part.size
	var r := s.x / 2.0
	var top := r * maxf(0.0, 1.0 - maxf(0.0, part.taper))
	var bottom := r * maxf(0.0, 1.0 - maxf(0.0, -part.taper))
	var g := G.cylinder(top, bottom, s.y, 40, 1)
	G.scale_geo(g, 1.0, 1.0, s.z / s.x)
	return g


## A ring in the x/y plane: size [outer x, outer y, tube diameter].
static func torus_geometry(part: Dictionary) -> G.Geo:
	var s: Vector3 = part.size
	var tube := s.z / 2.0
	var g := G.torus(s.x / 2.0 - tube, tube, 20, 64)
	G.scale_geo(g, 1.0, (s.y - s.z) / (s.x - s.z), 1.0)
	return g


## three's ExtrudeGeometry without bevel, one step: contour (clockwise) and holes (counter-clockwise), pushed through `depth`;
## flat-shaded (non-indexed).
static func extrude_flat(contour: Array, holes: Array, depth: float) -> G.Geo:
	var vertices: Array = contour.duplicate()
	for h in holes:
		vertices.append_array(h)
	var vlen := vertices.size()
	var faces := Earcut.triangulate_shape(contour, holes)
	var g := G.Geo.new()
	var vert := func(i: int) -> void:
		var q: PackedFloat64Array = vertices[i % vlen]
		g.pos.append(Vector3(q[0], q[1], depth if i >= vlen else 0.0))
	for f in faces:
		vert.call(f[2])
		vert.call(f[1])
		vert.call(f[0])
	for f in faces:
		vert.call(f[0] + vlen)
		vert.call(f[1] + vlen)
		vert.call(f[2] + vlen)
	var layer_offset := 0
	var rings: Array = [contour]
	rings.append_array(holes)
	for ring in rings:
		var n: int = ring.size()
		var i := n
		while true:
			i -= 1
			if i < 0:
				break
			var j := i
			var k := i - 1 if i > 0 else n - 1
			var a := layer_offset + j
			var b := layer_offset + k
			var c := layer_offset + k + vlen
			var d := layer_offset + j + vlen
			for idx in [a, b, d, b, c, d]:
				vert.call(idx)
		layer_offset += n
	for i in g.pos.size():
		g.pos[i] = g.pos[i] + Vector3(0, 0, -depth / 2.0)
	G.compute_normals(g)
	return g


## A rectangular ring in the x/y plane, `border` metres wide, size z deep.
static func frame_geometry(part: Dictionary) -> G.Geo:
	var s: Vector3 = part.size
	var ox := s.x / 2.0
	var oy := s.y / 2.0
	var ix: float = ox - part.border
	var iy: float = oy - part.border
	# the loops as three's Shape.extractPoints + ExtrudeGeometry leave them: outer clockwise, hole counter-clockwise
	var contour: Array = [PackedFloat64Array([-ox, oy]), PackedFloat64Array([ox, oy]), PackedFloat64Array([ox, -oy]), PackedFloat64Array([-ox, -oy])]
	var hole: Array = [PackedFloat64Array([ix, -iy]), PackedFloat64Array([ix, iy]), PackedFloat64Array([-ix, iy]), PackedFloat64Array([-ix, -iy])]
	return extrude_flat(contour, [hole], s.z)


## The part's geometry (before cutters), with its surface `detail` applied.
static func part_geometry(part: Dictionary) -> G.Geo:
	var g: G.Geo
	match part.shape:
		"blob":
			g = blob_geometry(part)
		"box":
			g = box_geometry(part)
		"cylinder":
			g = cylinder_geometry(part)
		"torus":
			g = torus_geometry(part)
		"frame":
			g = frame_geometry(part)
		"lathe":
			g = Curved.lathe_geometry(part)
		"tube":
			g = Curved.tube_geometry(part)
		"extrude":
			g = Curved.extrude_geometry(part)
		"loft":
			g = Loft.loft_geometry(part)
		"convex":
			g = Loft.convex_geometry(part)
		_:
			push_error("sculpt: unknown shape \"%s\"" % part.shape)
			return G.Geo.new()
	return Detail.apply(g, part)
