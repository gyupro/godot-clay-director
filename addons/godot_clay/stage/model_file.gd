extends RefCounted
## A model file (GLB, OBJ, FBX) told by what is in it, measured, and given its standing size in metres.
## Ported from CozyClay 3.3.10: src/scene-mesh.js, src/mesh-sniff.js, src/scene-fbx.js.   License: AGPL-3.0-or-later (godot_clay).
## three.js reads an FBX file in the file's own unit, Godot in metres: the size is turned back into the file's unit here, so the same file stands as high.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const LOW := 0.05                # a file this high (m) or up to HIGH stands as it is
const HIGH := 10.0
const MOST_BYTES := 32 * 1024 * 1024
const NO_GEOMETRY := "That model has no measurable geometry."
const KNOWN_PACKING := ["KHR_draco_mesh_compression", "EXT_meshopt_compression"]
## Godot 4.7 decodes neither packing at run time; the original does both. Such a file is measured, but drawn as the grey box.

static func is_glb(b: PackedByteArray) -> bool: return b.size() >= 4 and b.decode_u32(0) == 0x46546c67
static func is_fbx(b: PackedByteArray) -> bool: return b.slice(0, 21) == ("Kaydara FBX Binary  ".to_ascii_buffer() + PackedByteArray([0]))
static func _head(b: PackedByteArray, n: int) -> String: return b.slice(0, n).get_string_from_utf8() if b.size() else ""
static func _ascii(b: PackedByteArray, n: int) -> String: return b.slice(0, n).get_string_from_ascii()
static var _version := RegEx.create_from_string("FBXVersion: (\\d+)")
static var _corner := RegEx.create_from_string("^v\\s+(\\S+)\\s+(\\S+)\\s+(\\S+)")
## The version a text FBX states, or -1.
static func fbx_version(b: PackedByteArray) -> int: var m := _version.search(_ascii(b, 65536)); return int(m.get_string(1)) if m else -1
## "glb", "fbx", "fbx-old", "obj" or "".
static func kind_of(b: PackedByteArray) -> String:
	if is_glb(b): return "glb"
	var v := fbx_version(b); if is_fbx(b) or v >= 7000: return "fbx"
	if v >= 0: return "fbx-old"
	for line in _head(b, 262144).split("\n"): var m := _corner.search(Rec.trim(line)); if m and range(1, 4).all(func(i: int) -> bool: return is_finite(JS.number(m.get_string(i)))): return "obj"
	return ""

class Box extends RefCounted:
	var lo := [INF, INF, INF]
	var hi := [-INF, -INF, -INF]
	var n := 0
	func add(a: Array, b: Array) -> void:
		n += 1; for k in 3: lo[k] = minf(lo[k], a[k]); hi[k] = maxf(hi[k], b[k])
	func out() -> Variant: return {"min": {"x": lo[0], "y": lo[1], "z": lo[2]}, "max": {"x": hi[0], "y": hi[1], "z": hi[2]}} if n else null

static func glb_json(b: PackedByteArray) -> Dictionary:
	if not is_glb(b): return {}
	var at := 12
	while at + 8 <= b.size():
		var n := b.decode_u32(at); var kind := b.decode_u32(at + 4); if at + 8 + n > b.size(): return {}
		if kind == 0x4e4f534a:
			var end := at + 8 + n
			while end > at + 8 and b[end - 1] in [0, 9, 10, 13, 32]: end -= 1
			var v: Variant = JS.parse(b.slice(at + 8, end).get_string_from_utf8()); return v if v is Dictionary else {}
		at += 8 + n
	return {}
static func _pieces(json: Dictionary) -> Array:
	var out := []; for m: Variant in JS.list(json.get("meshes")): out.append_array(JS.list(JS.field(m, "primitives")).filter(func(p: Variant) -> bool: return p is Dictionary))
	return out
static func _is_point(v: Variant) -> bool: return v is Array and v.size() == 3 and v.all(func(n: Variant) -> bool: return JS.is_num(n) and is_finite(n))
## The box of a GLB as its corners' own lists state it: {min, max}, or null.
static func glb_bounds(b: PackedByteArray) -> Variant:
	var json := glb_json(b); var lists := JS.list(json.get("accessors")); var seen := {}; var box := Box.new()
	for p: Dictionary in _pieces(json):
		var i: Variant = JS.field(p.get("attributes"), "POSITION"); if not JS.is_num(i) or i != floorf(i) or seen.has(int(i)): continue
		seen[int(i)] = true; var a: Variant = lists[int(i)] if i >= 0 and i < lists.size() else null
		if _is_point(JS.field(a, "min")) and _is_point(JS.field(a, "max")): box.add(a.min, a.max)
	return box.out()
## Why a GLB's packing cannot be read, or "".
static func packing(b: PackedByteArray) -> String:
	var json := glb_json(b); var names := {}
	for n: Variant in JS.list(json.get("extensionsUsed")) + JS.list(json.get("extensionsRequired")): names[n] = true
	for p: Dictionary in _pieces(json): for n: Variant in Rec.js_keys(JS.dict(p.get("extensions"))): names[n] = true
	for n: Variant in names: if n is String and not n in KNOWN_PACKING and (n.containsn("compression") or n.containsn("basisu")): return "That model uses unsupported compression (%s). Export it uncompressed and import it again." % n
	return ""

static func obj_text(b: PackedByteArray) -> String: return b.get_string_from_utf8().trim_prefix("\ufeff")
static func obj_bounds(b: PackedByteArray) -> Variant:
	var box := Box.new()
	for line in obj_text(b).split("\n"):
		var t := Rec.trim(line).replace("\t", " ").split(" ", false); if t.size() < 4 or t[0] != "v": continue
		var p := range(1, 4).map(func(i: int) -> float: return JS.number(t[i])); if p.all(is_finite): box.add(p, p)
	return box.out()

## The size a model stands with: {width, height, depth, fitScale, footprint}, or null. Metres while the height is one of a prop, else made 1 m high.
static func fit(bounds: Variant) -> Variant:
	var side := func(axis: String) -> float: return Rec.num(JS.dict(JS.field(bounds, "max")), axis) - Rec.num(JS.dict(JS.field(bounds, "min")), axis)
	var h: float = side.call("y"); if not is_finite(h) or h <= 0.0: return null
	var k := 1.0 if h >= LOW and h <= HIGH else 1.0 / h; var w: float = side.call("x") * k; var d: float = side.call("z") * k
	return {"width": w, "height": h * k, "depth": d, "fitScale": k, "footprint": {"width": w, "depth": d}}

## What a file is and how high it stands: {type, height, footprint}, or {error}. `name` only words a refusal.
static func measure(b: PackedByteArray, name := "") -> Dictionary:
	if b.size() > MOST_BYTES: return {"error": "That model is too large to import — larger than 32 MB."}
	var ending := name.to_lower().get_extension(); var bounds: Variant; var type: String
	match kind_of(b) if ending != "glb" or is_glb(b) else "not-glb":
		"glb":
			var why := packing(b); if why != "": return {"error": why}
			type = "model/gltf-binary"; bounds = glb_bounds(b)
		"not-glb": return {"error": "That file is not a GLB model."}
		"fbx":
			type = "model/fbx"; var scene := scene_of(b); if scene == null: return {"error": "That file is not an FBX model."}
			bounds = box_of(scene, 100.0 / fbx_unit(b)); scene.free()
		"fbx-old": return {"error": "That FBX file is too old to import."}
		_:
			if ending == "fbx": return {"error": "That file is not an FBX model."}
			type = "model/obj"; bounds = obj_bounds(b); if bounds == null: return {"error": "That file is not an OBJ model." if ending == "obj" else "That file is not a 3D model."}
	var f: Variant = fit(bounds); return {"error": NO_GEOMETRY} if f == null else {"type": type, "height": f.height, "footprint": f.footprint}
## A model gets its id from its bytes: the same file, the same id, whatever it is called.
static func id_of(b: PackedByteArray) -> String: var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(b); return "mesh-" + h.finish().hex_encode().left(32)

# ------------------------------------------------------------- the scene ---

## How many centimetres one unit of an FBX file is.
static func fbx_unit(b: PackedByteArray) -> float:
	if is_fbx(b):
		var key := "UnitScaleFactor".to_ascii_buffer(); var i := b.find(key[0])
		while i >= 0 and i < b.size():
			if b.slice(i, i + key.size()) == key:
				# a name, then three texts (S, length, letters), then D and eight bytes
				var at := i + key.size()
				for k in 3: if at + 5 <= b.size() and b[at] == 0x53: at += 5 + b.decode_u32(at + 1)
				if at + 9 <= b.size() and b[at] == 0x44: return b.decode_double(at + 1)
			i = b.find(key[0], i + 1)
		return 1.0
	var m := RegEx.create_from_string("\"UnitScaleFactor\"[^\\n]*,\\s*([-\\d.eE+]+)").search(b.get_string_from_utf8()); return float(m.get_string(1)) if m else 1.0

static func _skinned(mi: MeshInstance3D, sk: Skeleton3D, box: Box, to: Transform3D, k: float) -> void:
	var binds := []
	for i in mi.skin.get_bind_count(): var j := mi.skin.get_bind_bone(i); j = j if j >= 0 else sk.find_bone(mi.skin.get_bind_name(i)); binds.append((sk.get_bone_global_pose(j) if j >= 0 else Transform3D.IDENTITY) * mi.skin.get_bind_pose(i))
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s); var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]; var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; var n := bones.size() / maxi(1, pos.size())
		for v in pos.size():
			var p := Vector3.ZERO; for i in n: if w[v * n + i] > 0.0: p += binds[bones[v * n + i]] * pos[v] * w[v * n + i]
			p = to * p * k; box.add([p.x, p.y, p.z], [p.x, p.y, p.z])
static func _walk(node: Node, to: Transform3D, box: Box, k: float) -> void:
	var here := to * (node as Node3D).transform if node is Node3D else to
	if node is MeshInstance3D and node.mesh != null:
		var sk: Node = node.get_node_or_null(node.skeleton) if node.skin != null else null
		if sk is Skeleton3D: _skinned(node, sk, box, here if sk.get_parent() == node else to, k)
		else: var a: AABB = here * node.mesh.get_aabb(); var lo := a.position * k; var hi := a.end * k; box.add([lo.x, lo.y, lo.z], [hi.x, hi.y, hi.z])
	for c in node.get_children(): _walk(c, here, box, k)
## The box of everything in a scene, {min, max} times `k`; null when it holds nothing.
static func box_of(root: Node, k := 1.0) -> Variant: var box := Box.new(); _walk(root, Transform3D.IDENTITY, box, k); return box.out()

## The scene in a file's bytes, or null. A picture an OBJ names is not in the file, so its faces come in the plain grey of three's loader.
static func scene_of(b: PackedByteArray) -> Node3D:
	var kind := kind_of(b)
	if kind == "obj": return _obj_scene(b)
	if kind != "glb" and kind != "fbx": return null
	var doc: GLTFDocument = FBXDocument.new() if kind == "fbx" else GLTFDocument.new(); var state: GLTFState = FBXState.new() if kind == "fbx" else GLTFState.new()
	if doc.append_from_buffer(b, "", state) != OK: return null
	var root := doc.generate_scene(state) as Node3D; if kind == "glb": _glass(state)
	return root
## What Godot's reader leaves out: how much light a surface of the file lets through (KHR_materials_transmission, with _ior and _volume), kept on the material for assets.gd own_look.
static func _glass(state: GLTFState) -> void:
	var made := state.get_materials(); var told: Array = state.json.get("materials", [])
	for i in mini(made.size(), told.size()):
		var ext: Dictionary = told[i].get("extensions", {}); var through: float = ext.get("KHR_materials_transmission", {}).get("transmissionFactor", 0.0)
		if through > 0.0: made[i].set_meta("clay_transmission", through); made[i].set_meta("clay_glass", {"transmission": through, "ior": ext.get("KHR_materials_ior", {}).get("ior", 1.5), "thickness": ext.get("KHR_materials_volume", {}).get("thicknessFactor", 0.0)})

## v, vt, vn, vertex colours and faces of any number of corners, one surface; a file without normals gets flat ones.
static func _obj_scene(b: PackedByteArray) -> Node3D:
	var v := PackedVector3Array(); var c := PackedColorArray(); var vt := PackedVector2Array(); var vn := PackedVector3Array(); var pos := PackedVector3Array(); var nor := PackedVector3Array(); var uv := PackedVector2Array(); var col := PackedColorArray()
	for line in obj_text(b).split("\n"):
		var t := Rec.trim(line).replace("\t", " ").split(" ", false); if t.size() < 3: continue
		match t[0]:
			"v": v.append(Vector3(float(t[1]), float(t[2]), float(t[3]) if t.size() > 3 else 0.0)); c.append(Color(float(t[4]), float(t[5]), float(t[6])).srgb_to_linear() if t.size() >= 7 else Color.WHITE)
			"vt": vt.append(Vector2(float(t[1]), 1.0 - float(t[2])))
			"vn": vn.append(Vector3(float(t[1]), float(t[2]), float(t[3])))
			"f":
				var face := []
				for i in range(1, t.size()): var p := t[i].split("/"); face.append([_index(p[0], v.size()), _index(p[1], vt.size()) if p.size() > 1 else -1, _index(p[2], vn.size()) if p.size() > 2 else -1])
				# Godot's front faces go the other way round
				for i in range(2, face.size()):
					var flat := -Plane(v[face[0][0]], v[face[i - 1][0]], v[face[i][0]]).normal
					for k: int in [0, i, i - 1]: var q: Array = face[k]; pos.append(v[q[0]]); col.append(c[q[0]]); uv.append(vt[q[1]] if q[1] >= 0 else Vector2.ZERO); nor.append(vn[q[2]] if q[2] >= 0 else flat)
	var root := Node3D.new(); if pos.is_empty(): return root
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_NORMAL] = nor; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_COLOR] = col
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; mesh.surface_set_material(0, m)
	var mi := MeshInstance3D.new(); mi.mesh = mesh; root.add_child(mi); return root
static func _index(s: String, n: int) -> int: return -1 if s == "" else int(s) - 1 if int(s) > 0 else n + int(s)
