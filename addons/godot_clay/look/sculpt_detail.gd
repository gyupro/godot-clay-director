extends RefCounted
## addons/godot_clay/look/sculpt_detail.gd — surface detail: a part's `detail` turns a smooth primitive into a lumpy cloud, bush, rock or loaf.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/sculpt-detail.js           applySculptDetail (weld, subdivide long edges, seeded billowed fBm along the normals, creased normals)
##   src/sculpt-surface-fields.js   DETAIL_RELIEF
## License: AGPL-3.0-or-later (this file and the files that use it, like their source).
##
## Vertices are welded by position before anything moves, so both sides of a sphere's seam (or a box's edge) move together; a box or
## a one-segment cylinder is subdivided until its edges are a fraction of a bump; the base is shrunk by the bump height first so the
## lumps end inside the declared size. The result is non-indexed.
## The slow part (from the welding on) is compiled: native/clay_rs/src/detail.rs says the same as _lumps, to the last bit (tests/test_detail.gd).

const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const N := preload("res://addons/godot_clay/look/sculpt_noise.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")

## Bump height at amount 1, as a fraction of the part's smallest half-extent.
const DETAIL_RELIEF := 0.35
## A detailed part stops splitting edges past this many triangles.
const MAX_TRIANGLES := 40000
## Edges are split until a bump spans about this many of them.
const EDGES_PER_BUMP := 5
## Faces meeting more sharply than this stay creased (a box edge); lumps shade smooth.
const CREASE_COS := 0.42261826174069944          # cos(65 degrees)

## Local corners per split mask (bit 0 = edge ab, 1 = bc, 2 = ca); 3, 4, 5 are the midpoints of ab, bc, ca.
const PATTERNS := [
	[0, 1, 2],
	[0, 3, 2, 3, 1, 2],
	[1, 4, 0, 4, 2, 0],
	[3, 1, 4, 0, 3, 4, 0, 4, 2],
	[2, 5, 1, 5, 0, 1],
	[5, 0, 3, 2, 5, 3, 2, 3, 1],
	[4, 2, 5, 1, 4, 5, 1, 5, 0],
	[0, 3, 5, 3, 1, 4, 5, 4, 2, 3, 4, 5],
]


## Vertex -> id shared by every vertex at the same position (within `eps`). Returns {ids: PackedInt32Array, count}.
static func _weld(position: PackedFloat64Array, eps: float) -> Dictionary:
	var count := position.size() / 3
	var ids := PackedInt32Array()
	ids.resize(count)
	var table := {}
	var unique := 0
	for i in count:
		var key := Vector3i(int(floorf(position[3 * i] / eps + 0.5)), int(floorf(position[3 * i + 1] / eps + 0.5)), int(floorf(position[3 * i + 2] / eps + 0.5)))
		if table.has(key):
			ids[i] = table[key]
		else:
			table[key] = unique
			ids[i] = unique
			unique += 1
	return {"ids": ids, "count": unique}


## The non-indexed positions with every edge longer than `max_edge` halved, pass by pass, within MAX_TRIANGLES.
static func _subdivide(position: PackedFloat64Array, max_edge: float) -> PackedFloat64Array:
	var limit := max_edge * max_edge
	for pass_n in 10:
		var triangles := position.size() / 9
		var masks := PackedByteArray()
		masks.resize(triangles)
		var next := 0
		for t in triangles:
			var mask := 0
			for e in 3:
				var a := 9 * t + 3 * e
				var b := 9 * t + 3 * ((e + 1) % 3)
				var dx := position[a] - position[b]
				var dy := position[a + 1] - position[b + 1]
				var dz := position[a + 2] - position[b + 2]
				if dx * dx + dy * dy + dz * dz > limit:
					mask |= 1 << e
			masks[t] = mask
			next += (PATTERNS[mask] as Array).size() / 3
		if next == triangles or next > MAX_TRIANGLES:
			break
		var out := PackedFloat64Array()
		out.resize(next * 9)
		var o := 0
		for t in triangles:
			var base := 9 * t
			for corner in PATTERNS[masks[t]]:
				# (a + b) / 2 is the same bits from either side, so neighbours share the midpoint exactly
				var a: int = corner if corner < 3 else corner - 3
				var b: int = corner if corner < 3 else (corner - 2) % 3
				for k in 3:
					out[o] = (position[base + a * 3 + k] + position[base + b * 3 + k]) / 2.0
					o += 1
		position = out
	return position


## Unnormalized area-weighted normal of every triangle (3 numbers per triangle).
static func _face_normals(position: PackedFloat64Array) -> PackedFloat64Array:
	var normals := PackedFloat64Array()
	normals.resize(position.size() / 3)
	var f := 0
	while f < position.size():
		var ax := position[f + 3] - position[f]
		var ay := position[f + 4] - position[f + 1]
		var az := position[f + 5] - position[f + 2]
		var bx := position[f + 6] - position[f]
		var by := position[f + 7] - position[f + 1]
		var bz := position[f + 8] - position[f + 2]
		normals[f / 3] = ay * bz - az * by
		normals[f / 3 + 1] = az * bx - ax * bz
		normals[f / 3 + 2] = ax * by - ay * bx
		f += 9
	return normals


## Per-vertex normals: the faces around the welded vertex that meet the vertex's own face within the crease angle, area-weighted.
static func _creased_normals(position: PackedFloat64Array, ids: PackedInt32Array, count: int) -> PackedVector3Array:
	var faces := _face_normals(position)
	var unit := PackedFloat64Array()
	unit.resize(faces.size())
	for i in faces.size():
		var s := i - (i % 3)
		var l := sqrt(faces[s] * faces[s] + faces[s + 1] * faces[s + 1] + faces[s + 2] * faces[s + 2])
		unit[i] = faces[i] / (l if l != 0.0 else 1.0)
	var start := PackedInt32Array()
	start.resize(count + 1)
	for id in ids:
		start[id + 1] += 1
	for id in count:
		start[id + 1] += start[id]
	var fill := start.slice(0, count)
	var around := PackedInt32Array()
	around.resize(ids.size())
	for v in ids.size():
		around[fill[ids[v]]] = v / 3
		fill[ids[v]] += 1
	var normals := PackedVector3Array()
	normals.resize(ids.size())
	for v in ids.size():
		var own := 3 * (v / 3)
		var flat := unit[own] == 0.0 and unit[own + 1] == 0.0 and unit[own + 2] == 0.0
		var x := 0.0
		var y := 0.0
		var z := 0.0
		for k in range(start[ids[v]], start[ids[v] + 1]):
			var g := 3 * around[k]
			if not flat and unit[g] * unit[own] + unit[g + 1] * unit[own + 1] + unit[g + 2] * unit[own + 2] < CREASE_COS:
				continue
			x += faces[g]
			y += faces[g + 1]
			z += faces[g + 2]
		var length := sqrt(x * x + y * y + z * z)
		normals[v] = Vector3(x / length, y / length, z / length) if length > 0.0 else Vector3(0, 1, 0)
	return normals


## The part's geometry with its `detail` applied, or the geometry untouched when the part has none (non-indexed result).
static func apply(geo: G.Geo, part: Dictionary) -> G.Geo:
	var amount: float = part.detail.amount if part.has("detail") else 0.0
	if not (amount > 0.0):
		return geo
	var size: Vector3 = part.size
	var half := size / 2.0
	var longest := maxf(size.x, maxf(size.y, size.z))
	var relief := amount * DETAIL_RELIEF * minf(half.x, minf(half.y, half.z))
	G.scale_geo(geo, (half.x - relief) / half.x, (half.y - relief) / half.y, (half.z - relief) / half.z)
	# a mirrored copy reads the noise at -x, so it lumps as its source's reflection
	var seed_value := N.part_seed(part, int(part.detail.seed))
	var random := N.seeded_random(seed_value)
	var say := PackedFloat64Array([longest * 1e-5, longest / part.detail.scale / EDGES_PER_BUMP, relief, part.detail.scale / longest,
		random.next() * 64.0, random.next() * 64.0, random.next() * 64.0, -1.0 if N.is_mirror_copy(part) else 1.0])
	var source := G.to_non_indexed(geo)
	var core := Native.core()
	var made: Array = core.detail(source.pos, say, seed_value) if core != null else []
	if made.is_empty():
		return _lumps(source, say, seed_value)
	var detailed := G.Geo.new()
	detailed.pos = made[0]
	detailed.nor = made[1]
	return detailed


## say: [weld distance, longest edge, relief, frequency of the noise, its offset x, y, z, -1 for a mirrored copy]
static func _lumps(source: G.Geo, say: PackedFloat64Array, seed_value: int) -> G.Geo:
	var relief := say[2]
	var frequency := say[3]
	var flip := say[7]
	var position := PackedFloat64Array()
	position.resize(source.pos.size() * 3)
	for i in source.pos.size():
		position[3 * i] = source.pos[i].x
		position[3 * i + 1] = source.pos[i].y
		position[3 * i + 2] = source.pos[i].z
	# snap every vertex onto its welded twin so split decisions and midpoints match bit for bit
	var eps := say[0]
	var welded := _weld(position, eps)
	var ids: PackedInt32Array = welded.ids
	var count: int = welded.count
	var first := PackedInt32Array()
	first.resize(count)
	first.fill(-1)
	for v in ids.size():
		var id := ids[v]
		if first[id] < 0:
			first[id] = v
		else:
			for k in 3:
				position[3 * v + k] = position[3 * first[id] + k]
	position = _subdivide(position, say[1])
	welded = _weld(position, eps)
	ids = welded.ids
	count = welded.count
	var faces := _face_normals(position)
	var normal := PackedFloat64Array()
	normal.resize(count * 3)
	for v in ids.size():
		var id := ids[v]
		var f := 3 * (v / 3)
		for k in 3:
			normal[3 * id + k] += faces[f + k]
	# noise per welded vertex
	var lift := PackedFloat64Array()
	lift.resize(count)
	lift.fill(NAN)
	for v in ids.size():
		var id := ids[v]
		if is_nan(lift[id]):
			lift[id] = absf(N.fbm3(flip * position[3 * v] * frequency + say[4], position[3 * v + 1] * frequency + say[5], position[3 * v + 2] * frequency + say[6], seed_value))
	var low := INF
	var high := -INF
	for value in lift:
		low = minf(low, value)
		high = maxf(high, value)
	# rescaled to 0..1, so the highest lump reaches the declared size and the deepest stays on the shrunk base
	var span := high - low
	if span == 0.0:
		span = 1.0
	for v in ids.size():
		var id := ids[v]
		var n := 3 * id
		var length := sqrt(normal[n] * normal[n] + normal[n + 1] * normal[n + 1] + normal[n + 2] * normal[n + 2])
		if not (length > 0.0):
			continue
		var push := (relief * (lift[id] - low)) / span / length
		for k in 3:
			position[3 * v + k] += normal[n + k] * push
	var detailed := G.Geo.new()
	for i in position.size() / 3:
		detailed.pos.append(Vector3(position[3 * i], position[3 * i + 1], position[3 * i + 2]))
	detailed.nor = _creased_normals(position, ids, count)
	return detailed
