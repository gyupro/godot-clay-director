extends RefCounted
## A plain closed skin round the bones, for a body that has no mesh yet. License: AGPL-3.0-or-later (godot_clay).
##
##   var mesh := Skin.around(armature, {"thigh.L": [0.085, 0.06], "shin.L": [0.058, 0.04]}, {"grain": 0.015, "blend": 0.012})
##
## Every named bone is a round stick, thick as said at its head and its tail ([head, tail] or [head, tail, flat]: flat < 1 makes it thinner from front to back),
## and where sticks meet they flow into one another (blend, metres). The surface is taken off a grid (Gibson, "Constrained Elastic Surface Nets", 1998): one
## place per cell the skin goes through, all of them in squares, no holes. A stick thinner than two grains may break up.
## o.also: sticks that are no bones, a heel for one: [[from], [to], thick, thick], each on both sides of the body where it is off the middle.

## An ArrayMesh in the armature's space, normals outward; null when no bone is named.
static func around(armature: RefCounted, sizes: Dictionary, o := {}) -> ArrayMesh:
	var g: float = o.get("grain", 0.015); var soft: float = maxf(1e-4, o.get("blend", 0.012)); var sticks := []; var box := AABB(); var first := true
	for n: String in sizes:
		if not armature.has(n): continue
		var b: Dictionary = armature.bone(n); var s: Array = sizes[n]; var r := maxf(s[0], s[1]) + soft * 7.0; var a := AABB(b.head, Vector3.ZERO).expand(b.tail).grow(r)
		sticks.append([b.head, b.tail, float(s[0]), float(s[1]), 1.0 / float(s[2] if s.size() > 2 else 1.0), a]); box = a if first else box.merge(a); first = false
	for s: Array in o.get("also", []) if not first else []:
		for side in [1.0, -1.0] if absf(s[0][0]) > 1e-6 else [1.0]:
			var p := Vector3(s[0][0] * side, s[0][1], s[0][2]); var q := Vector3(s[1][0] * side, s[1][1], s[1][2]); var a := AABB(p, Vector3.ZERO).expand(q).grow(maxf(s[2], s[3]) + soft * 7.0); sticks.append([p, q, float(s[2]), float(s[3]), 1.0, a]); box = box.merge(a)
	if sticks.is_empty(): return null
	var low := (box.position / g).floor(); var size := Vector3i((box.end / g).ceil() - low) + Vector3i.ONE; var nx := size.x; var nxy := size.x * size.y; var sums := PackedFloat64Array(); sums.resize(nxy * size.z)
	for s: Array in sticks:
		var a: AABB = s[5]; var from := Vector3i((a.position / g).floor() - low); var to := Vector3i((a.end / g).ceil() - low); var head: Vector3 = s[0]; var way: Vector3 = s[1] - head; var l := way.length_squared(); var flat: float = s[4]
		for z in range(from.z, mini(to.z + 1, size.z)):
			for y in range(from.y, mini(to.y + 1, size.y)):
				for x in range(from.x, mini(to.x + 1, size.x)):
					var p := (low + Vector3(x, y, z)) * g; var t := clampf((p - head).dot(way) / l, 0.0, 1.0); var d := p - head - way * t; d.z *= flat; sums[x + y * nx + z * nxy] += exp(-(d.length() - lerpf(s[2], s[3], t)) / soft)
	# inside where the sum is over 1
	var verts := PackedVector3Array(); var at := {}; var step := [1, nx, nxy]
	for z in size.z - 1: for y in size.y - 1: for x in size.x - 1:
		var c := x + y * nx + z * nxy; var some := false; var in_ := sums[c] > 1.0
		for k in range(1, 8): if (sums[c + (k & 1) + (k >> 1 & 1) * nx + (k >> 2) * nxy] > 1.0) != in_: some = true; break
		if not some: continue
		var mean := Vector3.ZERO; var n := 0
		for k in 8:
			for ax in 3:
				if k >> ax & 1: continue
				var i: int = c + (k & 1) + (k >> 1 & 1) * nx + (k >> 2) * nxy; var u := _far(sums[i], soft); var v := _far(sums[i + step[ax]], soft)
				if (u < 0.0) == (v < 0.0): continue
				var p := Vector3(k & 1, k >> 1 & 1, k >> 2); p[ax] += u / (u - v); mean += p; n += 1
		at[c] = verts.size(); verts.append((low + Vector3(x, y, z) + mean / n) * g)
	var tris := PackedInt32Array()
	for z in range(1, size.z - 1): for y in range(1, size.y - 1): for x in range(1, size.x - 1):
		var c := x + y * nx + z * nxy
		for ax in 3:
			var a := sums[c] > 1.0
			if a == (sums[c + step[ax]] > 1.0): continue
			var u: int = step[(ax + 1) % 3]; var v: int = step[(ax + 2) % 3]; var q := [at[c - u - v], at[c - v], at[c], at[c - u]]
			if a: q.reverse()
			var short := verts[q[0]].distance_squared_to(verts[q[2]]) <= verts[q[1]].distance_squared_to(verts[q[3]]); tris.append_array([q[0], q[1], q[2], q[0], q[2], q[3]] if short else [q[1], q[2], q[3], q[1], q[3], q[0]])
	var normals := PackedVector3Array(); normals.resize(verts.size())
	for i in range(0, tris.size(), 3):
		var w := (verts[tris[i + 2]] - verts[tris[i]]).cross(verts[tris[i + 1]] - verts[tris[i]])
		for k in 3: normals[tris[i + k]] += w
	for i in normals.size(): normals[i] = normals[i].normalized()
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = normals; arrays[Mesh.ARRAY_INDEX] = tris
	var out := ArrayMesh.new(); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays); return out

static func _far(sum: float, soft: float) -> float: return -soft * log(maxf(sum, 1e-30))
