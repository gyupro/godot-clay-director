extends RefCounted
## How much each place of a mesh follows each bone. License: AGPL-3.0-or-later (godot_clay).
##
##   var w := Weights.heat(mesh, armature); w.normalize(); print(w.report)
##
## heat: "Automatic Rigging and Animation of 3D Characters" (Baran and Popović 2007): the bones are warm, the skin leads the warmth, (-L + H) w = H p, with
## the cotangent Laplacian and the mixed areas of "Discrete Differential-Geometry Operators for Triangulated 2-Manifolds" (Meyer et al. 2003).
## What the papers leave open (how warm, when two bones are equally near, what hides a bone, which small weights go) was measured on Blender's results.
## Like Blender's, the raw weights of heat() can add up to a little less than 1, because small ones are left out: normalize() makes it 1.

const RigMesh := preload("res://addons/godot_clay/rig/mesh.gd")
const WARMTH := 4.0             # H = WARMTH / distance²
const TIE := 1e-4               # bones this much further (share) than the nearest are as near
const SMALL := [0.025, 0.05]    # weights under the first are none, those up to the second fade in

var bones := PackedStringArray()
var w: Array[PackedFloat32Array] = []       # per bone, per place
var mesh: RigMesh
var report: Array[String] = []              # what could not be done as asked, in words
var ok := true

static func empty(p_mesh: RefCounted, p_bones: PackedStringArray) -> RefCounted:
	var o: RefCounted = load("res://addons/godot_clay/rig/weights.gd").new(); o.mesh = p_mesh; o.bones = p_bones
	for b in p_bones: var row := PackedFloat32Array(); row.resize(p_mesh.verts.size()); o.w.append(row)
	return o

static func _start(p_mesh: RefCounted, armature: RefCounted) -> RefCounted:
	var o := empty(p_mesh, armature.names()); var bad: Array = armature.check()
	for line: String in bad: o.report.append(line)
	if armature.size() == 0: o.report.append("the armature has no bones")
	if p_mesh.verts.is_empty(): o.report.append("the mesh has no vertices")
	o.ok = o.report.is_empty(); return o

func copy() -> RefCounted:
	var o := empty(mesh, bones); o.report = report.duplicate(); o.ok = ok
	for j in w.size(): o.w[j] = w[j].duplicate()
	return o

func at(bone: String, place: int) -> float: return w[bones.find(bone)][place]

func sum(place: int) -> float:
	var s := 0.0
	for row in w: s += row[place]
	return s

## {bone: weight} of a place, for reading.
func of_place(place: int) -> Dictionary:
	var out := {}
	for j in bones.size(): if w[j][place] > 0.0: out[bones[j]] = w[j][place]
	return out

## The nearest point to p on the line from a to b, as a share of the way.
static func _share(p: Vector3, a: Vector3, b: Vector3) -> float: var d := b - a; return clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0)

# ---- by warmth ------------------------------------------------------------------------------------------------------
## Bones with "deform": false take no part.
static func heat(p_mesh: RefCounted, armature: RefCounted) -> RefCounted:
	var o := _start(p_mesh, armature)
	if not o.ok: return o
	var verts: PackedVector3Array = p_mesh.verts; var tris: PackedInt32Array = p_mesh.tris; var n := verts.size(); var used := PackedInt32Array(); var heads := PackedVector3Array(); var tails := PackedVector3Array()
	for j in armature.size(): if armature.bones[j].get("deform", true): used.append(j); heads.append(armature.bones[j].head); tails.append(armature.bones[j].tail)
	if used.is_empty(): o.report.append("no bone is there to deform the mesh"); o.ok = false; return o
	var normals: PackedVector3Array = p_mesh.normals(); var walls: PackedVector3Array = p_mesh.face_normals()
	if p_mesh.volume() < 0.0:
		for i in normals.size(): normals[i] = -normals[i]
		for i in walls.size(): walls[i] = -walls[i]
		o.report.append("the mesh is inside out: taken the other way round")
	var lap := laplacian(p_mesh); var area: PackedFloat64Array = lap.area
	var large := 1000.0 / maxf(p_mesh.reach(), 1e-6); var faces := PackedVector3Array(); for i in tris: faces.append(verts[i] * large)      # Godot's ray test leaves out triangles of a few millimetres
	var hit := TriangleMesh.new(); if faces.size(): hit.create_from_faces(faces)
	# the nearest bones of each place, further where the skin looks away from the bone, and the warmth they give when nothing stands between
	var warm := PackedFloat64Array(); warm.resize(n); var given := []; given.resize(used.size()); for k in used.size(): var g := PackedFloat64Array(); g.resize(n); given[k] = g
	var pieces: Dictionary = p_mesh.pieces(); var seen := PackedByteArray(); seen.resize(pieces.count); var dist := PackedFloat64Array(); dist.resize(used.size())
	for i in n:
		var p := verts[i]; var least := INF
		for k in used.size():
			var a := heads[k]; var d := p - a - (tails[k] - a) * _share(p, a, tails[k]); var l := d.length()
			var eff := l / (0.5 * (d.dot(normals[i]) / maxf(l, 1e-12) + 1.001)); dist[k] = eff; least = minf(least, eff)
		var near := PackedInt32Array()
		for k in used.size(): if dist[k] <= least * (1.0 + TIE) and not _hidden(hit, walls, tris, i, p * large, heads[k].lerp(tails[k], _share(p, heads[k], tails[k])) * large): near.append(k)
		if near.is_empty() or area[i] <= 0.0: continue
		seen[pieces.of[i]] = 1; least = maxf(least, 1e-6)
		warm[i] = area[i] * WARMTH * near.size() / (least * least)
		for k in near: given[k][i] = warm[i] / near.size()
	for i in n: lap.diag[i] += warm[i]
	# each bone by itself, side by side
	var got := []; got.resize(used.size())
	var task := WorkerThreadPool.add_group_task(func(k: int) -> void: got[k] = _solve(lap, given[k]), used.size(), clampi(OS.get_processor_count() / 2, 1, 7))
	WorkerThreadPool.wait_for_group_task_completion(task)
	for k in used.size():
		var x: PackedFloat64Array = got[k]; var row: PackedFloat32Array = o.w[used[k]]; var any := false
		for i in n: var v := x[i]; row[i] = 0.0 if v < SMALL[0] else (v - SMALL[0]) * SMALL[1] / (SMALL[1] - SMALL[0]) if v < SMALL[1] else minf(v, 1.0); any = any or row[i] > 0.0
		o.w[used[k]] = row
		if not any: o.report.append("nothing follows bone \"%s\"" % o.bones[used[k]])
	o._unseen(pieces, seen, armature, used); return o

## Whether a wall that faces place i stands between it and the bone. Walls seen from behind do not hide, nor do the place's own triangles.
static func _hidden(hit: TriangleMesh, walls: PackedVector3Array, tris: PackedInt32Array, i: int, p: Vector3, q: Vector3) -> bool:
	var l := p.distance_to(q); var from := p
	if walls.is_empty() or l < 1e-4: return false
	var u := (q - p) / l
	for k in 64:
		var r := hit.intersect_segment(from, q)
		if r.is_empty(): return false
		var t: int = r.face_index * 3
		if walls[r.face_index].dot(u) < 0.0 and i != tris[t] and i != tris[t + 1] and i != tris[t + 2]: return true
		from = r.position + u * 2e-3
		if (q - from).dot(u) <= 0.0: return false
	return false

## The cotangent Laplacian: {row, col, val, diag, area}, row i from row[i] to row[i + 1].
static func laplacian(m: RefCounted) -> Dictionary:
	var verts: PackedVector3Array = m.verts; var tris: PackedInt32Array = m.tris; var n := verts.size(); var area := PackedFloat64Array(); area.resize(n); var diag := PackedFloat64Array(); diag.resize(n)
	var off := []; off.resize(n); for i in n: off[i] = {}
	for t in range(0, tris.size(), 3):
		var id := [tris[t], tris[t + 1], tris[t + 2]]; var p := [verts[id[0]], verts[id[1]], verts[id[2]]]; var cot := PackedFloat64Array([0, 0, 0]); var twice := 0.0; var worst := 0
		for k in 3:
			var e: Vector3 = p[(k + 1) % 3] - p[k]; var f: Vector3 = p[(k + 2) % 3] - p[k]; var x := e.y * f.z - e.z * f.y; var y := e.z * f.x - e.x * f.z; var z := e.x * f.y - e.y * f.x
			twice = sqrt(x * x + y * y + z * z); cot[k] = (e.x * f.x + e.y * f.y + e.z * f.z) / maxf(twice, 1e-18)
			if cot[k] < cot[worst]: worst = k
		if twice < 1e-16: continue
		for k in 3:
			var a: int = id[(k + 1) % 3]; var b: int = id[(k + 2) % 3]; var c := 0.5 * cot[k]
			off[a][b] = off[a].get(b, 0.0) - c; off[b][a] = off[b].get(a, 0.0) - c; diag[a] += c; diag[b] += c
			if cot[worst] < 0.0: area[id[k]] += twice * (0.25 if k == worst else 0.125)
			else: area[id[k]] += (cot[(k + 2) % 3] * (p[(k + 1) % 3] - p[k]).length_squared() + cot[(k + 1) % 3] * (p[(k + 2) % 3] - p[k]).length_squared()) / 8.0
	var row := PackedInt32Array([0]); var col := PackedInt32Array(); var val := PackedFloat64Array()
	for i in n: col.append_array(PackedInt32Array(off[i].keys())); val.append_array(PackedFloat64Array(off[i].values())); row.append(col.size())
	return {"row": row, "col": col, "val": val, "diag": diag, "area": area}

## Conjugate gradients with the diagonal as a guide: the matrix is symmetric and its warmth keeps it well away from singular. Rows without any stay 0.
static func _solve(lap: Dictionary, b: PackedFloat64Array) -> PackedFloat64Array:
	var row: PackedInt32Array = lap.row; var col: PackedInt32Array = lap.col; var val: PackedFloat64Array = lap.val; var diag: PackedFloat64Array = lap.diag; var n := b.size()
	var x := PackedFloat64Array(); x.resize(n); var r := b.duplicate(); var z := PackedFloat64Array(); z.resize(n); var p := PackedFloat64Array(); p.resize(n); var ap := PackedFloat64Array(); ap.resize(n); var rz := 0.0
	for i in n: z[i] = r[i] / diag[i] if diag[i] > 1e-300 else 0.0; p[i] = z[i]; rz += r[i] * z[i]
	var end := rz * 1e-16
	for step in 2000:
		if rz <= end or rz == 0.0: break
		var pap := 0.0
		for i in n:
			var s := diag[i] * p[i]
			for k in range(row[i], row[i + 1]): s += val[k] * p[col[k]]
			ap[i] = s; pap += s * p[i]
		if pap <= 0.0: break
		var a := rz / pap; var next := 0.0
		for i in n:
			x[i] += a * p[i]; r[i] -= a * ap[i]; var d := diag[i]
			if d > 1e-300: z[i] = r[i] / d; next += r[i] * z[i]
		var beta := next / rz; rz = next
		for i in n: p[i] = z[i] + beta * p[i]
	return x

## Pieces no bone can see (a button, a hat): each of their places takes the weights of the nearest place that has some, so they go along with what they
## sit on. Without any such place the nearest bone takes them.
func _unseen(pieces: Dictionary, seen: PackedByteArray, armature: RefCounted, used: PackedInt32Array) -> void:
	if not 0 in seen: return
	var verts := mesh.verts; var n := verts.size(); var warm := PackedInt32Array(); var lost := {}
	for i in n:
		if seen[pieces.of[i]] and sum(i) > 0.0: warm.append(i)
		elif not seen[pieces.of[i]]: lost.get_or_add(pieces.of[i], []).append(i)
	for k: int in lost:
		var list: Array = lost[k]; var middle := Vector3.ZERO
		for i: int in list:
			var from := -1; var least := INF; var p := verts[i]; middle += p
			for q in warm: var d := p.distance_squared_to(verts[q]); if d < least: least = d; from = q
			if from >= 0:
				for j in w.size(): w[j][i] = w[j][from]
				continue
			for j in used: var d := p.distance_to((armature.bones[j].head as Vector3).lerp(armature.bones[j].tail, _share(p, armature.bones[j].head, armature.bones[j].tail))); if d < least: least = d; from = j
			w[from][i] = 1.0
		report.append("no bone sees a loose piece of %d vertices around %s: it follows %s" % [list.size(), (middle / list.size()).snappedf(0.001), "what it sits on" if warm.size() else "its nearest bone"])

# ---- by reach -------------------------------------------------------------------------------------------------------
## Full weight inside the bone's radius (from head_radius to tail_radius), fading to none over `envelope` metres more. (Blender's envelope weight counts only without vertex groups.)
static func envelope(p_mesh: RefCounted, armature: RefCounted) -> RefCounted:
	var o := _start(p_mesh, armature)
	if not o.ok: return o
	for j in armature.size():
		var b: Dictionary = armature.bones[j]; var row: PackedFloat32Array = o.w[j]; var any := false
		if not b.get("deform", true): continue
		for i in row.size():
			var p: Vector3 = p_mesh.verts[i]; var t := _share(p, b.head, b.tail); var over := p.distance_to((b.head as Vector3).lerp(b.tail, t)) - lerpf(b.head_radius, b.tail_radius, t)
			var v := 1.0 if over <= 0.0 else 0.0 if over >= b.envelope else 1.0 - pow(over / b.envelope, 2.0)
			row[i] = v; any = any or v > 0.0
		o.w[j] = row
		if not any: o.report.append("nothing is within reach of bone \"%s\"" % b.name)
	var far := 0
	for i: int in p_mesh.verts.size(): if o.sum(i) <= 0.0: far += 1
	if far: o.report.append("%d vertices are within reach of no bone" % far)
	return o

# ---- the tools ------------------------------------------------------------------------------------------------------
## Weights of every place add up to 1; one without any stays without.
func normalize() -> RefCounted:
	for i in mesh.verts.size():
		var s := sum(i)
		if s > 0.0: for j in w.size(): w[j][i] = w[j][i] / s
	return self

## Each step moves every weight by `factor` towards the mean of its neighbours along the edges.
func smooth(steps := 1, factor := 0.5) -> RefCounted:
	var near := mesh.neighbours()
	for j in w.size():
		for step in steps:
			var old := w[j]; var new := old.duplicate()
			for i in new.size():
				if near[i].is_empty(): continue
				var s := 0.0
				for k in near[i]: s += old[k]
				new[i] = lerpf(old[i], s / near[i].size(), factor)
			w[j] = new
	return self

## The right side takes the left side's weights (or the other way), for the bones of the other side; the middle stays. Returns how many places of that
## side have no partner within `reach` metres.
func mirror(to_right := true, reach := 1e-4) -> int:
	const Armature := preload("res://addons/godot_clay/rig/armature.gd")
	var other := PackedInt32Array(); var grid := {}; var alone := 0; var old: Array[PackedFloat32Array] = []; var side := 1.0 if to_right else -1.0; var cell := reach * 4.0
	for j in w.size(): old.append(w[j].duplicate()); var k := bones.find(Armature.flip_name(bones[j])); other.append(k if k >= 0 else j)
	for i in mesh.verts.size(): if mesh.verts[i].x * side > reach: grid.get_or_add(Vector3i((mesh.verts[i] / cell).floor()), []).append(i)
	for i in mesh.verts.size():
		var p := mesh.verts[i]; var q := Vector3(-p.x, p.y, p.z)
		if p.x * side >= -reach: continue
		var from := -1; var least := reach; var c := Vector3i((q / cell).floor())
		for x in range(-1, 2): for y in range(-1, 2): for z in range(-1, 2): for k: int in grid.get(c + Vector3i(x, y, z), []): if mesh.verts[k].distance_to(q) <= least: least = mesh.verts[k].distance_to(q); from = k
		if from < 0: alone += 1; continue
		for j in w.size(): w[j][i] = old[other[j]][from]
	if alone: report.append("%d vertices have no partner on the other side" % alone)
	return alone

## Only the `count` largest weights of a place stay.
func limit(count := 4) -> RefCounted:
	for i in mesh.verts.size():
		var has := []
		for j in w.size(): if w[j][i] > 0.0: has.append(j)
		if has.size() <= count: continue
		has.sort_custom(func(a: int, b: int) -> bool: return w[a][i] > w[b][i] if w[a][i] != w[b][i] else a < b)
		for j: int in has.slice(count): w[j][i] = 0.0
	return self

## Weights of `least` and under go.
func clean(least := 0.0) -> RefCounted:
	for j in w.size():
		var row := w[j]
		for i in row.size(): if row[i] <= least: row[i] = 0.0
		w[j] = row
	return self

## The largest number of bones any place follows.
func most() -> int:
	var out := 0
	for i in mesh.verts.size():
		var c := 0
		for row in w: if row[i] > 0.0: c += 1
		out = maxi(out, c)
	return out

## What a Skin wants: the `count` largest of each place, adding up to 1: {bones, weights}, count entries per place.
func table(count := 4) -> Dictionary:
	var ids := PackedInt32Array(); var vals := PackedFloat32Array(); ids.resize(mesh.verts.size() * count); vals.resize(ids.size())
	for i in mesh.verts.size():
		var has := []; var s := 0.0
		for j in w.size(): if w[j][i] > 0.0: has.append(j)
		has.sort_custom(func(a: int, b: int) -> bool: return w[a][i] > w[b][i] if w[a][i] != w[b][i] else a < b)
		has = has.slice(0, count)
		for j: int in has: s += w[j][i]
		if has.is_empty(): vals[i * count] = 1.0
		for k in has.size(): ids[i * count + k] = has[k]; vals[i * count + k] = w[has[k]][i] / s
	return {"bones": ids, "weights": vals}
