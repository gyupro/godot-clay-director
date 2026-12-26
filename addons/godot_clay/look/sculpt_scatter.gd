extends RefCounted
## addons/godot_clay/look/sculpt_scatter.gd — the scatter shape: `count` copies of one small item, laid out from the part's seed.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-scatter.js         scatterMesh (R2 ground spread, area-uniform shell spread, per-item fit inside the size box, mirror)
##   src/sculpt-scatter-items.js   blade, tuft, flower, leaf, pebble, twig and the grey foot-shade ramp (vertex colour)
##   src/sculpt-scatter-shape.js   SCATTER_ITEMS
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## scatter_layout() answers the item geometry plus one Transform3D per instance (a MultiMesh in clay_sculpt.gd). Quaternions are
## kept as plain doubles like three's, so the layout matches CozyClay's to float32 precision.

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const N := preload("res://addons/godot_clay/look/sculpt_noise.gd")

const SHELL_LEAN := 25.0
const R2 := [0.7548776662466927, 0.5698402909980532]

## stand: sized by the part's height on the ground; tilt: the most an item leans from its surface's normal (degrees); cover: size
## against the spacing `count` leaves (lying items, shells)
const ITEMS := {
	"blade": {"stand": true, "tilt": 16.0, "cover": 2.2},
	"tuft": {"stand": true, "tilt": 6.0, "cover": 1.4},
	"flower": {"stand": true, "tilt": 10.0, "cover": 1.4},
	"leaf": {"stand": false, "tilt": 18.0, "cover": 1.6},
	"pebble": {"stand": false, "tilt": 20.0, "cover": 1.0},
	"twig": {"stand": false, "tilt": 5.0, "cover": 2.0},
}

static var _built := {}


# ------------------------------------------------------------------- items ---


## `sides` points around (cx, y, cz), ordered so a loft's faces point outward.
static func _ring(sides: int, rx: float, rz: float, y: float, cx: float = 0.0, cz: float = 0.0, twist: float = 0.0) -> Array:
	var points: Array = []
	for i in sides:
		var angle := twist + (float(i) / sides) * TAU
		points.append(Vector3(cx + rx * cos(angle), y, cz - rz * sin(angle)))
	return points


## A closed tube up through `rings` (bottom capped; a one-point last ring is a tip), shaded grey by shade(0 bottom .. 1 top).
static func _loft(rings: Array, shade: Callable) -> G.Geo:
	var g := G.Geo.new()
	var starts: Array[int] = []
	for k in rings.size():
		starts.append(g.pos.size())
		var grey: float = shade.call(float(k) / (rings.size() - 1))
		for point in rings[k]:
			g.pos.append(point)
			g.col.append(Color(grey, grey, grey, 1.0))
	for k in rings.size() - 1:
		var a := starts[k]
		var b := starts[k + 1]
		var n: int = rings[k].size()
		for i in n:
			var j := (i + 1) % n
			if rings[k + 1].size() == 1:
				g.idx.append_array([a + i, a + j, b])
			else:
				g.idx.append_array([a + i, a + j, b + j, a + i, b + j, b + i])
	for i in range(1, rings[0].size() - 1):
		g.idx.append_array([starts[0], starts[0] + i + 1, starts[0] + i])
	return g


static func _foot_shade(t: float) -> float:
	return 0.5 + 0.5 * minf(1.0, t * 1.4)


static func _scale(g: G.Geo, x: float, y: float, z: float) -> void:
	G.transform_positions(g, Transform3D(Basis.from_scale(Vector3(x, y, z)), Vector3.ZERO))


static func _rotate(g: G.Geo, axis: Vector3, angle: float) -> void:
	G.transform_positions(g, Transform3D(Basis(axis, angle), Vector3.ZERO))


static func _translate(g: G.Geo, x: float, y: float, z: float) -> void:
	G.transform_positions(g, Transform3D(Basis.IDENTITY, Vector3(x, y, z)))


## A blade of grass: a flat three-sided spike curving toward +z.
static func _blade() -> G.Geo:
	var rings: Array = []
	for k in 4:
		var t := float(k) / 4.0
		var width := 0.04 * pow(1.0 - t, 0.7)
		rings.append(_ring(3, width, width * 0.4, t, 0.0, 0.18 * t * t, PI / 2.0))
	rings.append([Vector3(0, 1, 0.18)])
	return _loft(rings, _foot_shade)


## Six blades fanned out from one root.
static func _tuft() -> G.Geo:
	var random := N.seeded_random(0x7a1f)
	var blades: Array = []
	for i in 6:
		var one := _blade()
		_scale(one, 1.3, 0.7 + 0.3 * random.next(), 1.3)
		_rotate(one, Vector3.RIGHT, 0.2 + 0.35 * random.next())
		_rotate(one, Vector3.UP, (float(i) / 6.0) * TAU + random.next() * 0.6)
		blades.append(one)
	return G.merge(blades)


## A stem with a five-petal head facing +y.
static func _flower() -> G.Geo:
	var stem := _loft([_ring(4, 0.02, 0.02, 0.0), _ring(4, 0.018, 0.018, 0.45, 0.01, 0.02), _ring(4, 0.016, 0.016, 0.8, 0.0, 0.03)], func(_t: float) -> float: return 0.55)
	var petals: Array = []
	for i in 15:
		var angle := (float(i) / 15.0) * TAU
		var r := 0.24 * (0.7 + 0.3 * cos(5.0 * angle))
		petals.append(Vector3(r * cos(angle), 0.86, 0.03 - r * sin(angle)))
	var head := _loft([_ring(15, 0.05, 0.05, 0.78, 0.0, 0.03), petals, _ring(15, 0.09, 0.09, 0.93, 0.0, 0.03), [Vector3(0, 0.97, 0.03)]], func(_t: float) -> float: return 1.0)
	return G.merge([stem, head])


## A leaf lying on y = 0: a thin arched lens one unit long along z.
static func _leaf() -> G.Geo:
	var rings: Array = []
	for k in 6:
		var t := float(k) / 6.0
		var half := maxf(0.015, 0.21 * pow(sin(PI * minf(1.0, 0.15 + t)), 0.8))
		rings.append(_ring(6, half, 0.02, t, 0.0, -0.07 * sin(PI * t)))
	rings.append([Vector3(0, 1, 0)])
	var g := _loft(rings, func(t: float) -> float: return 0.8 + 0.2 * t)
	_rotate(g, Vector3.RIGHT, PI / 2.0)
	return g


## A flattened, faceted stone; the facets read as gravel.
static func _pebble() -> G.Geo:
	var g := G.icosahedron(0.5, 1)
	for i in g.pos.size():
		var p := g.pos[i]
		var k := 1.0 + 0.2 * N.fbm3(p.x * 2.4 + 3.1, p.y * 2.4 + 1.7, p.z * 2.4 + 5.3, 11)
		g.pos[i] = Vector3(p.x * k, p.y * k * 0.5, p.z * k * 0.8)
	g.nor = PackedVector3Array()
	for i in g.pos.size():
		g.col.append(Color(1, 1, 1, 1))
	return g


## A crooked stick with one side branch, lying along x.
static func _twig() -> G.Geo:
	var stick := func(length: float, radius: float) -> G.Geo:
		var rings: Array = []
		for k in 6:
			var t := float(k) / 5.0
			rings.append(_ring(5, radius * (1.0 - 0.5 * t), radius * (1.0 - 0.5 * t), t * length, 0.04 * sin(t * 7.3), 0.03 * sin(t * 4.1 + 1.0)))
		return _loft(rings, func(_t: float) -> float: return 0.85)
	var branch: G.Geo = stick.call(0.35, 0.018)
	_rotate(branch, Vector3.RIGHT, -0.7)
	_translate(branch, 0.0, 0.45, 0.0)
	var g := G.merge([stick.call(1.0, 0.03), branch])
	_rotate(g, Vector3.BACK, -PI / 2.0)
	return g


## The item's cached template {geo, points (flat doubles of the distinct vertices and their reflections across x = 0), size
## (bounding box min/max), stand, tilt, cover}. Centred on x, standing on y = 0; a lying item is centred on z too.
static func item(name: String) -> Dictionary:
	if _built.has(name):
		return _built[name]
	var g: G.Geo
	match name:
		"blade":
			g = _blade()
		"tuft":
			g = _tuft()
		"flower":
			g = _flower()
		"leaf":
			g = _leaf()
		"pebble":
			g = _pebble()
		"twig":
			g = _twig()
	var spec: Dictionary = ITEMS[name]
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for p in g.pos:
		lo = lo.min(p)
		hi = hi.max(p)
	_translate(g, -(lo.x + hi.x) / 2.0, -lo.y, 0.0 if spec.stand else -(lo.z + hi.z) / 2.0)
	G.compute_normals(g)
	lo = Vector3(INF, INF, INF)
	hi = Vector3(-INF, -INF, -INF)
	for p in g.pos:
		lo = lo.min(p)
		hi = hi.max(p)
	var seen := {}
	var points := PackedFloat64Array()
	for p in g.pos:
		for sx in [p.x, -p.x]:
			var key := Vector3i(int(floorf(sx * 1e6 + 0.5)), int(floorf(p.y * 1e6 + 0.5)), int(floorf(p.z * 1e6 + 0.5)))
			if not seen.has(key):
				seen[key] = true
				points.append(sx)
				points.append(p.y)
				points.append(p.z)
	var out := {"geo": g, "points": points, "min": lo, "max": hi, "stand": spec.stand, "tilt": spec.tilt, "cover": spec.cover}
	_built[name] = out
	return out


# ------------------------------------------------------------------ layout ---


## Surface area of an ellipsoid (Knud Thomsen, within about 1%).
static func _ellipsoid_area(a: float, b: float, c: float) -> float:
	var p := 1.6075
	return 4.0 * PI * pow((pow(a * b, p) + pow(a * c, p) + pow(b * c, p)) / 3.0, 1.0 / p)


## A point on the ellipsoid with semi-axes `axes`, area-uniform, and its outward normal: returns [point, normal].
static func _shell_point(axes: Vector3, random: N.Rng) -> Array:
	var least := minf(axes.x, minf(axes.y, axes.z))
	var tries := 0
	while true:
		var y := random.next() * 2.0 - 1.0
		var angle := random.next() * TAU
		var r := sqrt(1.0 - y * y)
		var dx := r * cos(angle)
		var dz := r * sin(angle)
		var normal := Vector3(dx / axes.x, y / axes.y, dz / axes.z)
		# stretching a sphere into an ellipsoid stretches area by |normal| * abc; keep points in proportion
		if random.next() <= normal.length() * least or tries >= 32:
			return [Vector3(dx * axes.x, y * axes.y, dz * axes.z), normal.normalized()]
		tries += 1
	return []


## three's Quaternion.setFromUnitVectors for unit vectors, as [x, y, z, w].
static func _from_unit_vectors(f: Vector3, t: Vector3) -> Array:
	var r := f.dot(t) + 1.0
	var q: Array
	if r < 2.220446049250313e-16:
		if absf(f.x) > absf(f.z):
			q = [-f.y, f.x, 0.0, 0.0]
		else:
			q = [0.0, -f.z, f.y, 0.0]
	else:
		q = [f.y * t.z - f.z * t.y, f.z * t.x - f.x * t.z, f.x * t.y - f.y * t.x, r]
	return _qnormalize(q)


static func _qnormalize(q: Array) -> Array:
	var l := sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
	if l == 0.0:
		return [0.0, 0.0, 0.0, 1.0]
	l = 1.0 / l
	return [q[0] * l, q[1] * l, q[2] * l, q[3] * l]


static func _from_axis_angle(axis: Vector3, angle: float) -> Array:
	var s := sin(angle / 2.0)
	return [axis.x * s, axis.y * s, axis.z * s, cos(angle / 2.0)]


static func _qmul(a: Array, b: Array) -> Array:
	return [
		a[0] * b[3] + a[3] * b[0] + a[1] * b[2] - a[2] * b[1],
		a[1] * b[3] + a[3] * b[1] + a[2] * b[0] - a[0] * b[2],
		a[2] * b[3] + a[3] * b[2] + a[0] * b[1] - a[1] * b[0],
		a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2]]


## Matrix4.compose(position, quaternion, uniform scale) as a Transform3D.
static func compose(position: Vector3, q: Array, s: float) -> Transform3D:
	var x: float = q[0]
	var y: float = q[1]
	var z: float = q[2]
	var w: float = q[3]
	var x2 := x + x
	var y2 := y + y
	var z2 := z + z
	var xx := x * x2
	var xy := x * y2
	var xz := x * z2
	var yy := y * y2
	var yz := y * z2
	var zz := z * z2
	var wx := w * x2
	var wy := w * y2
	var wz := w * z2
	return Transform3D(Basis(
		Vector3((1.0 - (yy + zz)) * s, (xy + wz) * s, (xz - wy) * s),
		Vector3((xy - wz) * s, (1.0 - (xx + zz)) * s, (yz + wx) * s),
		Vector3((xz + wy) * s, (yz - wx) * s, (1.0 - (xx + yy)) * s)), position)


## The box (low, high per axis) of `points` turned by `q` and scaled, around the item's origin.
static func _turned_extent(points: PackedFloat64Array, q: Array, scale: float) -> Array:
	var low := [INF, INF, INF]
	var high := [-INF, -INF, -INF]
	var qx: float = q[0]
	var qy: float = q[1]
	var qz: float = q[2]
	var qw: float = q[3]
	var i := 0
	while i < points.size():
		var x := points[i]
		var y := points[i + 1]
		var z := points[i + 2]
		var tx := 2.0 * (qy * z - qz * y)
		var ty := 2.0 * (qz * x - qx * z)
		var tz := 2.0 * (qx * y - qy * x)
		var rx := (x + qw * tx + qy * tz - qz * ty) * scale
		var ry := (y + qw * ty + qz * tx - qx * tz) * scale
		var rz := (z + qw * tz + qx * ty - qy * tx) * scale
		if rx < low[0]:
			low[0] = rx
		if rx > high[0]:
			high[0] = rx
		if ry < low[1]:
			low[1] = ry
		if ry > high[1]:
			high[1] = ry
		if rz < low[2]:
			low[2] = rz
		if rz > high[2]:
			high[2] = rz
		i += 3
	return [low, high]


## The scatter's layout: {geo (the item's geometry, shared: do not modify), transforms: Array[Transform3D], bounds: AABB}.
static func scatter_layout(part: Dictionary) -> Dictionary:
	var it := item(part.item)
	var size: Vector3 = part.size
	var half := size / 2.0
	var count: int = part.count
	var random := N.seeded_random(N.part_seed(part, int(part.seed)))
	var shell: bool = part.spread == "shell"
	var lo: Vector3 = it.min
	var hi: Vector3 = it.max
	var height := hi.y - lo.y
	var length := maxf(hi.x - lo.x, hi.z - lo.z)
	var stand: bool = it.stand
	var spacing := sqrt((_ellipsoid_area(half.x, half.y, half.z) if shell else size.x * size.z) / count)
	var nominal := size.y / height if (not shell and stand) else (float(it.cover) * spacing) / (height if stand else length)
	var lean := (float(it.tilt) + (SHELL_LEAN if shell else 0.0)) * (PI / 180.0)
	# shell anchors sit inside the ellipsoid by about an item's outward reach, so the items end near its surface
	var outward := nominal * (height if stand else height + 0.5 * length * sin(lean)) * 0.85
	var axes := Vector3(maxf(half.x - outward, half.x * 0.35), maxf(half.y - outward, half.y * 0.35), maxf(half.z - outward, half.z * 0.35))
	var start := [random.next(), random.next()]
	var jitter := 0.35 / sqrt(count)
	var mirror := N.is_mirror_copy(part)
	var transforms: Array[Transform3D] = []
	var bmin := Vector3(INF, INF, INF)
	var bmax := Vector3(-INF, -INF, -INF)
	for i in count:
		var point: Vector3
		var up := Vector3.UP
		if shell:
			var sp := _shell_point(axes, random)
			point = sp[0]
			up = sp[1]
		else:
			var u := fposmod(start[0] + i * R2[0], 1.0) + (random.next() - 0.5) * jitter
			var v := fposmod(start[1] + i * R2[1], 1.0) + (random.next() - 0.5) * jitter
			point = Vector3((u - 0.5) * size.x, -half.y, (v - 0.5) * size.z)
		var scale := nominal * (0.6 + 0.4 * random.next())
		var spin := _from_axis_angle(Vector3.UP, random.next() * TAU)
		var tilt := _from_axis_angle(Vector3.RIGHT, random.next() * lean)
		var turn := _qmul(_qmul(_from_unit_vectors(Vector3.UP, up), tilt), spin)
		var ext := _turned_extent(it.points, turn, scale)
		var low: Array = ext[0]
		var high: Array = ext[1]
		var fit := 1.0
		for axis in 3:
			fit = minf(fit, (2.0 * half[axis] * 0.999) / (high[axis] - low[axis]))
		scale *= fit
		for axis in 3:
			var l: float = low[axis] * fit
			var h: float = high[axis] * fit
			var value: float
			if not shell and axis == 1:
				value = -half[1] - l
			else:
				value = clampf(point[axis], -half[axis] - l, half[axis] - h)
			point[axis] = value
			bmin[axis] = minf(bmin[axis], value + l)
			bmax[axis] = maxf(bmax[axis], value + h)
		if mirror:
			point.x = -point.x
			turn = [turn[0], -turn[1], -turn[2], turn[3]]
		transforms.append(compose(point, turn, scale))
	if mirror:
		var t := bmin.x
		bmin.x = -bmax.x
		bmax.x = -t
	return {"geo": it.geo, "transforms": transforms, "bounds": AABB(bmin, bmax - bmin)}
