extends SceneTree
## tests/test_sculpt.gd — the sculpt builder (addons/godot_clay/look/clay_sculpt.gd) without a window (headless, no GPU):
##   godot --headless --path . -s res://tests/test_sculpt.gd [-- cases=<cases.json>]
##   1. checks   what three.js's generators give by construction (vertex / triangle counts), refusals, mirrors, names, shadows,
##               cutters recorded as skipped, determinism, material_for
##   2. parity   (with cases=<file>, or out/test/sculpt_cases.json when it exists) the same recipes built by CozyClay itself
##               (node tests/sculpt_parity.mjs make out/test/sculpt_cases.json, or `node tests/sculpt_parity.mjs run` for both steps):
##               per part the transform, vertex and triangle count, bounding box, surface area, enclosed volume and position /
##               normal / colour fingerprints must agree within 1e-4 (instances: every matrix and colour)
## Prints "[sculpt] ..." lines and one summary. Exit code 0 = all passed.  License: AGPL-3.0-or-later (godot_clay).

const ClaySculpt := preload("res://addons/godot_clay/look/clay_sculpt.gd")
const Scatter := preload("res://addons/godot_clay/look/sculpt_scatter.gd")

const TOL := 1e-4
## fingerprints are sums over every vertex: the allowed float noise grows with the vertex count
const FP_TOL := 2e-4
const FP_TOL_PER_SQRT := 3e-5
## Cap triangulations of 48 collinear resampled points (a triangular loft end) break earcut ties on 1e-17 float noise: the same cap
## area, volume and box, a different sliver fan. Position / normal fingerprints are not compared for these.
const SLIVER_CAPS := ["loft_convex/loaf"]

var fails := 0
var checks := 0
var worst := {}


func chk(cond: bool, msg: String) -> void:
	checks += 1
	print("[sculpt] %s %s" % ["ok  " if cond else "FAIL", msg])
	if not cond:
		fails += 1


func _initialize() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var t0 := Time.get_ticks_msec()
	_checks()
	var cases_path: String = a.get("cases", "res://out/test/sculpt_cases.json")
	if FileAccess.file_exists(cases_path):
		_parity(cases_path)
	else:
		print("[sculpt] (no cases file: run `node tests/sculpt_parity.mjs run` for the CozyClay parity part)")
	print("[sculpt] DONE checks=%d fails=%d worst=%s time=%.1fs" % [checks, fails, str(worst), (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------- 1. checks ---


func _mesh_stats(node: Node) -> Dictionary:
	var mesh: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else (node as MultiMeshInstance3D).multimesh.mesh
	if mesh.get_surface_count() == 0:
		return {"verts": 0, "tris": 0}
	var arr := mesh.surface_get_arrays(0)
	return {"verts": (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "tris": (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3}


func _one(shape_part: Dictionary) -> Node:
	var root := ClaySculpt.build({"parts": [shape_part]})
	var kid := root.get_child(0)
	root.remove_child(kid)
	root.free()
	return kid


func _checks() -> void:
	# three's generators, by construction: SphereGeometry(1, 64, 48) has 65 * 49 vertices and 64 * 48 * 2 - 2 * 64 triangles ...
	var blob := _one({"id": "b", "shape": "blob", "size": [0.6, 0.8, 0.5]})
	var st := _mesh_stats(blob)
	chk(st.verts == 3185 and st.tris == 6016, "blob = SphereGeometry(64, 48): %d vertices, %d triangles (3185, 6016)" % [st.verts, st.tris])
	blob.free()
	# ... RoundedBoxGeometry(segments 4) = BoxGeometry with 9 segments per side, non-indexed: 6 * 81 * 2 = 972 triangles ...
	var box := _one({"id": "b", "shape": "box", "size": [0.3, 0.2, 0.25]})
	st = _mesh_stats(box)
	chk(st.verts == 2916 and st.tris == 972, "rounded box: %d vertices, %d triangles (2916, 972)" % [st.verts, st.tris])
	box.free()
	var plain := _one({"id": "b", "shape": "box", "size": [0.3, 0.2, 0.25], "roundness": 0})
	st = _mesh_stats(plain)
	chk(st.verts == 24 and st.tris == 12, "box with roundness 0 is BoxGeometry: %d vertices, %d triangles (24, 12)" % [st.verts, st.tris])
	plain.free()
	# ... CylinderGeometry(40 radial, 1 high) with two caps: 82 * 2 + 2 * (40 + 41) vertices, 80 + 80 triangles ...
	var cyl := _one({"id": "c", "shape": "cylinder", "size": [0.3, 0.5, 0.2]})
	st = _mesh_stats(cyl)
	chk(st.verts == 244 and st.tris == 160, "cylinder: %d vertices, %d triangles (244, 160)" % [st.verts, st.tris])
	cyl.free()
	var cone := _one({"id": "c", "shape": "cylinder", "size": [0.3, 0.5, 0.2], "taper": 1})
	st = _mesh_stats(cone)
	chk(st.verts == 163 and st.tris == 80, "cone: one cap, a tip: %d vertices, %d triangles (163, 80)" % [st.verts, st.tris])
	cone.free()
	# ... TorusGeometry(20, 64) ...
	var torus := _one({"id": "t", "shape": "torus", "size": [0.5, 0.4, 0.1]})
	st = _mesh_stats(torus)
	chk(st.verts == 21 * 65 and st.tris == 20 * 64 * 2, "torus: %d vertices, %d triangles (1365, 2560)" % [st.verts, st.tris])
	torus.free()
	var frame := _one({"id": "f", "shape": "frame", "size": [0.6, 0.5, 0.1], "border": 0.08})
	st = _mesh_stats(frame)
	chk(st.tris == 8 * 2 + 8 * 2, "frame (extruded rectangle with a rectangular hole): %d triangles (16 lids + 16 side)" % st.tris)
	frame.free()

	# a mirrored part with a parent chain: ids, names, transforms
	var recipe := {"parts": [
		{"id": "head", "shape": "blob", "size": [0.4, 0.4, 0.4], "position": [0, 1, 0]},
		{"id": "eye", "shape": "blob", "size": [0.06, 0.08, 0.05], "position": [0.1, 0.05, 0.18], "rotation": [0, 30, 0], "parent": "head", "mirror": true},
		{"id": "pupil", "shape": "blob", "size": [0.02, 0.02, 0.02], "position": [0, 0, 0.03], "parent": "eye"},
	]}
	var root := ClaySculpt.build(recipe)
	var ids := []
	for c in root.get_children():
		ids.append(c.get_meta("sculpt_part"))
	chk(ids == ["head", "eye", "pupil", "eye.mirror", "pupil.mirror"], "expanded parts in parent-before-child order, mirror brings its subtree: %s" % str(ids))
	chk(root.get_child(3).name == &"eye_mirror", "node name of eye.mirror is %s (a dot is not allowed in a node name)" % root.get_child(3).name)
	var eye: Node3D = root.get_child(1)
	var eye_m: Node3D = root.get_child(3)
	chk(eye.position.is_equal_approx(Vector3(0.1, 1.05, 0.18)) and eye_m.position.is_equal_approx(Vector3(-0.1, 1.05, 0.18)), "mirror flips x: %s / %s" % [eye.position, eye_m.position])
	chk(absf(eye.rotation_degrees.y - 30.0) < 1e-3 and absf(eye_m.rotation_degrees.y + 30.0) < 1e-3, "mirror turns the yaw the other way: %.2f / %.2f" % [eye.rotation_degrees.y, eye_m.rotation_degrees.y])
	chk(root.get_meta("sculpt") == true and (root.get_meta("clay_sculpt_skipped") as Array).is_empty(), "group meta: sculpt, nothing skipped")
	for c in root.get_children():
		chk((c as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "%s casts a shadow" % c.name)
		break
	# determinism: the same recipe, the same triangles
	var again := ClaySculpt.build(recipe)
	var same := true
	for i in root.get_child_count():
		same = same and (root.get_child(i) as MeshInstance3D).mesh.get_faces() == (again.get_child(i) as MeshInstance3D).mesh.get_faces()
	chk(same, "building twice gives the same geometry")
	root.free()
	again.free()

	# glass casts no shadow; material_for replaces the look
	var glass := ClaySculpt.build({"parts": [{"id": "g", "shape": "box", "size": [0.2, 0.2, 0.2]}]}, {"material_for": func(_p: Dictionary) -> Material:
		var m := StandardMaterial3D.new()
		m.set_meta("clay_transmission", true)
		return m})
	var gm := (glass.get_child(0) as MeshInstance3D)
	chk(gm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and gm.mesh.surface_get_material(0).has_meta("clay_transmission"), "material_for is used; transmission means no shadow")
	glass.free()

	# cutters: not drawn, the parent whole, recorded
	var cut := ClaySculpt.build({"parts": [
		{"id": "wall", "shape": "box", "size": [1, 0.8, 0.1]},
		{"id": "window", "shape": "box", "size": [0.3, 0.3, 0.3], "parent": "wall", "op": "subtract"}]})
	chk(cut.get_child_count() == 1 and cut.get_meta("clay_sculpt_skipped") == ["subtract window on wall"], "cutter skipped and recorded: %s" % str(cut.get_meta("clay_sculpt_skipped")))
	cut.free()

	# refusals
	var bad := [
		[{"parts": [{"id": "a", "shape": "blob", "size": [40, 1, 1]}]}, "parts[a].size[0]"],
		[{"parts": [{"id": "a", "shape": "blob", "size": [1, 1, 1], "wobble": 1}]}, "parts[0].wobble"],
		[{"parts": [{"id": "a", "shape": "box", "size": [1, 1, 1], "taper": 0.5}]}, "parts[a].taper"],
		[{"parts": [{"id": "a", "shape": "blob", "size": [1, 1, 1], "parent": "b"}, {"id": "b", "shape": "blob", "size": [1, 1, 1], "parent": "a"}]}, "parts[a].parent"],
		[{"parts": [{"id": "a", "shape": "blob", "size": [1, 1, 1], "mirror": true}, {"id": "b", "shape": "blob", "size": [1, 1, 1], "parent": "a", "mirror": true}]}, "parts[b].mirror"],
		[{"parts": [{"id": "a", "shape": "blob", "size": [1, 1, 1]}, {"id": "a", "shape": "blob", "size": [1, 1, 1]}]}, "parts[a].id"],
		[{"parts": [{"id": "A", "shape": "blob", "size": [1, 1, 1]}]}, "parts[0].id"],
		[{"parts": [{"id": "a", "shape": "torus", "size": [1, 1, 1]}]}, "parts[a].size"],
		[{"parts": [{"id": "a", "shape": "blob", "size": [1, 1, 1], "detail": {"scale": 3}}]}, "parts[a].detail.amount"],
		[{"parts": [{"id": "a", "shape": "blob", "size": [1, 1, 1], "op": "subtract"}]}, "parts[a].op"],
		[{"parts": []}, "recipe.parts"],
	]
	for pair in bad:
		var res := ClaySculpt.normalize(pair[0])
		chk(not res.ok and res.path == pair[1], "refused at %s: %s" % [pair[1], str(res.get("error", "accepted"))])
	var refused := ClaySculpt.build({"parts": []})
	chk(refused.get_child_count() == 0 and refused.has_meta("clay_sculpt_error"), "build() of a refused recipe is an empty node with meta clay_sculpt_error")
	refused.free()

	# a scatter is one MultiMeshInstance3D with `count` instances
	var field := ClaySculpt.build({"parts": [{"id": "grass", "shape": "scatter", "item": "blade", "count": 50, "size": [1, 0.3, 1]}]})
	var mmi := field.get_child(0) as MultiMeshInstance3D
	chk(mmi != null and mmi.multimesh.instance_count == 50 and mmi.multimesh.use_colors, "scatter: a MultiMeshInstance3D with 50 instances and instance colours")
	field.free()


# ---------------------------------------------------------------- 2. parity ---


## Position statistics from the ArrayMesh; normal and colour fingerprints from `geo` (Godot stores mesh normals octahedral-compressed
## and colours as 8 bits, so they are checked before the mesh is made).
func _fp_stats(mesh: Mesh, geo: Object) -> Dictionary:
	if mesh.get_surface_count() == 0:
		return {"verts": 0, "tris": 0, "min": [0, 0, 0], "max": [0, 0, 0], "area": 0.0, "volume": 0.0, "fp": [0.0, 0.0, 0.0, 0.0], "hasColor": false}
	var arr := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = geo.nor
	var col: PackedColorArray = geo.col
	assert(geo.pos == pos)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var fp := [0.0, 0.0, 0.0, 0.0]
	for i in pos.size():
		var p := pos[i]
		lo = lo.min(p)
		hi = hi.max(p)
		fp[0] += sin(7.31 * p.x + 11.17 * p.y + 5.53 * p.z + 0.3)
		fp[1] += cos(3.91 * p.x - 9.07 * p.y + 13.3 * p.z + 1.1)
		if nor.size() == pos.size():
			var n := nor[i]
			fp[2] += sin(4.7 * n.x + 6.1 * n.y + 3.3 * n.z + 9.3 * p.x + 5.1 * p.y + 7.7 * p.z)
		if col.size() == pos.size():
			fp[3] += sin(11.0 * col[i].r + 7.0 * col[i].g + 5.0 * col[i].b + 3.0 * p.x + 2.0 * p.y)
	var area := 0.0
	var volume := 0.0
	var t := 0
	while t < idx.size():
		# the mesh is wound clockwise (Godot), three's counter-clockwise: swap back for the volume sign
		var a := pos[idx[t]]
		var b := pos[idx[t + 2]]
		var c := pos[idx[t + 1]]
		area += (b - a).cross(c - a).length() / 2.0
		volume += a.dot(b.cross(c)) / 6.0
		t += 3
	return {"verts": pos.size(), "tris": idx.size() / 3, "min": [lo.x, lo.y, lo.z], "max": [hi.x, hi.y, hi.z], "area": area, "volume": volume, "fp": fp, "hasColor": col.size() == pos.size()}


func _m16(t: Transform3D) -> Array:
	var b := t.basis
	return [b.x.x, b.x.y, b.x.z, 0.0, b.y.x, b.y.y, b.y.z, 0.0, b.z.x, b.z.y, b.z.z, 0.0, t.origin.x, t.origin.y, t.origin.z, 1.0]


func _maxdiff(a: Array, b: Array) -> float:
	var d := 0.0
	for i in mini(a.size(), b.size()):
		d = maxf(d, absf(float(a[i]) - float(b[i])))
	return d if a.size() == b.size() else INF


func _note(key: String, d: float) -> void:
	if d != INF and d > float(worst.get(key, 0.0)):
		worst[key] = snappedf(d, 1e-7)


func _compare(tag: String, node: Node3D, want: Dictionary, geo: Object) -> void:
	var problems: Array[String] = []
	var inst := node is MultiMeshInstance3D
	var mesh: Mesh = (node as MultiMeshInstance3D).multimesh.mesh if inst else (node as MeshInstance3D).mesh
	var got := _fp_stats(mesh, geo)
	if node.get_meta("sculpt_part") != want.id:
		problems.append("id %s != %s" % [node.get_meta("sculpt_part"), want.id])
	if bool(want.instanced) != inst:
		problems.append("instanced %s != %s" % [inst, want.instanced])
	var shadow_on: bool = (node as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if shadow_on != bool(want.shadow):
		problems.append("castShadow %s != %s" % [shadow_on, want.shadow])
	var dm := _maxdiff(_m16(node.transform), want.matrix)
	_note("matrix", dm)
	if dm > TOL:
		problems.append("matrix differs by %s" % dm)
	if int(got.verts) != int(want.verts) or int(got.tris) != int(want.tris):
		problems.append("verts/tris %d/%d != %d/%d" % [got.verts, got.tris, want.verts, want.tris])
	var db := maxf(_maxdiff(got.min, want.min), _maxdiff(got.max, want.max))
	_note("bbox", db)
	if db > TOL:
		problems.append("bbox differs by %s (%s %s vs %s %s)" % [db, got.min, got.max, want.min, want.max])
	var da := absf(got.area - float(want.area)) / maxf(1.0, float(want.area))
	var dv := absf(got.volume - float(want.volume)) / maxf(1.0, absf(float(want.volume)))
	_note("area", da)
	_note("volume", dv)
	if da > TOL or dv > TOL:
		problems.append("area %.6f vs %.6f, volume %.6f vs %.6f" % [got.area, want.area, got.volume, want.volume])
	for k in 4:
		if SLIVER_CAPS.has(tag):
			break
		var df := absf(got.fp[k] - float(want.fp[k]))
		_note("fp", df)
		if df > FP_TOL + FP_TOL_PER_SQRT * sqrt(float(got.verts)):
			problems.append("fingerprint %d %.5f vs %.5f" % [k, got.fp[k], want.fp[k]])
	if bool(got.hasColor) != bool(want.hasColor):
		problems.append("vertex colour %s != %s" % [got.hasColor, want.hasColor])
	if inst:
		var mm := (node as MultiMeshInstance3D).multimesh
		var inst_data: Dictionary = node.get_meta("sculpt_instances")
		if mm.instance_count != int(want.count):
			problems.append("instances %d != %d" % [mm.instance_count, want.count])
		else:
			var mdiff := 0.0
			var cdiff := 0.0
			for i in mm.instance_count:
				var w: Array = (want.matrices as Array).slice(16 * i, 16 * i + 16)
				mdiff = maxf(mdiff, _maxdiff(_m16(inst_data.transforms[i]), w))
				if want.colors != null:
					var c: Color = inst_data.colors[i]
					cdiff = maxf(cdiff, maxf(absf(c.r - float(want.colors[3 * i])), maxf(absf(c.g - float(want.colors[3 * i + 1])), absf(c.b - float(want.colors[3 * i + 2])))))
			_note("instance matrix", mdiff)
			_note("instance colour", cdiff)
			if mdiff > TOL:
				problems.append("instance matrices differ by %s" % mdiff)
			if cdiff > TOL:
				problems.append("instance colours differ by %s" % cdiff)
		var b := mm.custom_aabb
		var db2 := maxf(_maxdiff([b.position.x, b.position.y, b.position.z], want.bounds.min), _maxdiff([b.end.x, b.end.y, b.end.z], want.bounds.max))
		_note("instance bounds", db2)
		if db2 > TOL:
			problems.append("fitted bounds differ by %s" % db2)
	chk(problems.is_empty(), "%s: %d vertices %d triangles%s%s" % [tag, got.verts, got.tris, "" if problems.is_empty() else "  <- ", "; ".join(problems)])


func _parity(path: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	print("[sculpt] parity with CozyClay %s (%s)" % [data.cozyclay, path])
	for c in data.cases:
		var t0 := Time.get_ticks_msec()
		var root := ClaySculpt.build(c.recipe)
		var want: Array = c.expect
		var parts: Array = []
		for part in ClaySculpt.expand_parts(ClaySculpt.normalize(c.recipe).recipe):
			if not part.has("op"):
				parts.append(part)
		if not c.numeric:
			var names := []
			for k in root.get_children():
				names.append(k.get_meta("sculpt_part"))
			var expect_names := []
			for w in want:
				expect_names.append(w.id)
			chk(names == expect_names and (root.get_meta("clay_sculpt_skipped") as Array).size() == 1, "%s: same drawn parts %s, cut left out and recorded %s" % [c.name, str(names), str(root.get_meta("clay_sculpt_skipped"))])
			root.free()
			continue
		chk(root.get_child_count() == want.size(), "%s: %d parts (CozyClay %d) built in %d ms" % [c.name, root.get_child_count(), want.size(), Time.get_ticks_msec() - t0])
		if root.get_child_count() == want.size():
			for i in want.size():
				var part: Dictionary = parts[i]
				var geo: Object = Scatter.item(part.item).geo if part.shape == "scatter" else ClaySculpt.part_geo(part)
				_compare("%s/%s" % [c.name, want[i].id], root.get_child(i), want[i], geo)
		root.free()
