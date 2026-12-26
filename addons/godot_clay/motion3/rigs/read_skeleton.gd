extends RefCounted
## A loaded character's skeleton as adapt.gd's raw ({model, units, bones: [{name, parent, localPos, localQuat [x, y, z, w]}]}), read from a glTF file's JSON
## or from a Skeleton3D.
##   Joints: the skin's joints (skins[skin].joints; every node without a mesh or camera when the file has no skin), or the Skeleton3D's bones at their
##   rest. A node between two joints that is not one is folded into the lower joint; nodes above the top joint are not: raw lives in its parent space.
##   Scale is not read: a joint whose scale is not 1 is listed in `scaled`.
##   Units: given, else read from the skeleton's size in its own numbers: 10 or more is centimetres, less is metres.
##   VRM: a humanoid mapping (VRMC_vrm 1.0 or VRM 0.x) renames each mapped joint to its humanoid name; `sources` keeps each bone's own node name.
## Every reader answers {raw, units_detected, extent, template ("vrm" or ""), sources, scaled} or {error}.
## Ported from CozyClay 3.3.10 src/motion3/rigs/read-skeleton.js (AGPL-3.0-or-later); the Skeleton3D reader takes the place of the three.js one.

const V := preload("res://addons/godot_clay/motion3/v64.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Pose := preload("res://addons/godot_clay/motion3/rigs/adapt_pose.gd")
const CM_FROM := 10.0

## The largest side of the joints' bounding box, in the skeleton's own numbers.
static func _size_of(bones: Array) -> float:
	var src := Pose.source_pose({"units": "m", "bones": bones}); var most := 0.0
	if bones.is_empty() or src.has("error"): return 0.0
	for k in 3:
		var lo := INF; var hi := -INF
		for p: Array in src.P: lo = minf(lo, p[k]); hi = maxf(hi, p[k])
		most = maxf(most, hi - lo)
	return most

## nodes: [{name, parent (node index or -1), t [3], q [4], joint, scaled}]; humanoid: {node index: humanoid name}.
static func _raw_of(nodes: Array, humanoid: Dictionary, opts: Dictionary) -> Dictionary:
	var joints := range(nodes.size()).filter(func(i: int) -> bool: return nodes[i].joint); var at := {}; var bones := []
	for k in joints.size(): at[joints[k]] = k
	for i: int in joints:
		var R := V.mat(Pose.unit4(nodes[i].q)); var t: Array = nodes[i].t; var p: int = nodes[i].parent; var between := []
		while p >= 0 and not nodes[p].joint: between.append(p); p = nodes[p].parent
		if p >= 0: for m: int in between: var up := V.mat(Pose.unit4(nodes[m].q)); t = V.add(nodes[m].t, V.apply(up, t)); R = V.mul(up, R)
		bones.append({"name": humanoid.get(i, nodes[i].name), "parent": at[p] if p >= 0 else -1, "localPos": t, "localQuat": V.quat_of(R)})
	var extent := _size_of(bones); var units: Variant = opts.get("units", "cm" if extent >= CM_FROM else "m")
	if not units is String or not units in ["cm", "m"]: return {"error": "readSkeleton: units must be \"cm\" or \"m\", got %s" % JS.json(units)}
	var raw := {"units": units, "bones": bones}
	if opts.get("model"): raw.model = opts.model
	return {"raw": raw, "units_detected": not opts.has("units"), "extent": extent, "template": "vrm" if humanoid.size() else "", "sources": joints.map(func(i: int) -> String: return nodes[i].name), "scaled": joints.filter(func(i: int) -> bool: return nodes[i].scaled).map(func(i: int) -> String: return nodes[i].name)}

## The bones of a Skeleton3D at their rest, in its own space. opts: {units?, model?, humanoid? ({human bone: bone name})}.
static func read_skeleton(sk: Skeleton3D, opts := {}) -> Dictionary:
	var nodes := []; var humanoid := {}
	for i in sk.get_bone_count():
		var rest := sk.get_bone_rest(i); var s := rest.basis.get_scale(); var q := rest.basis.get_rotation_quaternion()
		nodes.append({"name": sk.get_bone_name(i), "parent": sk.get_bone_parent(i), "t": V.of(rest.origin), "q": V.quat(q), "joint": true, "scaled": maxf(absf(s.x - 1.0), maxf(absf(s.y - 1.0), absf(s.z - 1.0))) > 1e-5})
	for human: String in opts.get("humanoid", {}): var i := sk.find_bone(opts.humanoid[human]); if i >= 0: humanoid[i] = human
	return _raw_of(nodes, humanoid, opts)

static func _numbers(v: Variant, n: int, other: Array) -> Array: return v if v is Array and v.size() == n else other

## A node's translation, rotation and scale (a matrix: column-major, its scale taken out of the columns).
static func _trs(node: Dictionary) -> Array:
	if not node.get("matrix") is Array: return [_numbers(node.get("translation"), 3, [0.0, 0.0, 0.0]), _numbers(node.get("rotation"), 4, [0.0, 0.0, 0.0, 1.0]), _numbers(node.get("scale"), 3, [1.0, 1.0, 1.0])]
	var m: Array = node.matrix; var c := [0, 4, 8].map(func(o: int) -> Array: return [m[o], m[o + 1], m[o + 2]]); var s := c.map(V.ln); var u := [0, 1, 2].map(func(k: int) -> Array: return V.scale(c[k], 1.0 / s[k]))
	return [[m[12], m[13], m[14]], V.quat_of(PackedFloat64Array([u[0][0], u[1][0], u[2][0], u[0][1], u[1][1], u[2][1], u[0][2], u[1][2], u[2][2]])), s]

## VRM humanoid of a glTF JSON: node index -> humanoid bone name (VRM 1.0 VRMC_vrm, else VRM 0.x).
static func _vrm(json: Dictionary) -> Dictionary:
	var ext := JS.dict(json.get("extensions")); var one: Variant = JS.field(JS.field(ext.get("VRMC_vrm"), "humanoid"), "humanBones"); var zero: Variant = JS.field(JS.field(ext.get("VRM"), "humanoid"), "humanBones"); var out := {}
	if one is Dictionary: for bone: String in one: if JS.is_int(JS.field(one[bone], "node")): out[int(one[bone].node)] = bone
	if not one is Dictionary: for v: Variant in JS.list(zero): if JS.is_int(JS.field(v, "node")) and JS.field(v, "bone") is String: out[int(v.node)] = v.bone
	return out

## json: a glTF 2.0 file's JSON (a .gltf, or a .glb's JSON chunk: glb_json). opts: {units?, model?, skin? (index, default 0)}.
static func read_gltf(json: Variant, opts := {}) -> Dictionary:
	var list := JS.list(JS.field(json, "nodes")); var parent := []; var nodes := []; var joints := {}
	if list.is_empty(): return {"error": "readGltfSkeleton: the glTF has no nodes"}
	for i in list.size(): parent.append(-1)
	for i in list.size(): for c: Variant in JS.list(list[i].get("children")): parent[int(c)] = i
	var skins := JS.list(json.get("skins")); var k := int(opts.get("skin", 0)); var skin := JS.list(JS.field(skins[k], "joints")) if k < skins.size() else []; var humanoid := _vrm(json)
	for i: Variant in skin if skin.size() else range(list.size()).filter(func(i: int) -> bool: return not list[i].has("mesh") and not list[i].has("camera")): joints[int(i)] = true
	for i: int in humanoid: joints[i] = true
	for i in list.size(): var x := _trs(list[i]); nodes.append({"name": str(list[i].get("name", "node%d" % i)), "parent": parent[i], "t": x[0], "q": x[1], "joint": joints.has(i), "scaled": x[2].any(func(v: float) -> bool: return absf(v - 1.0) > 1e-6)})
	return _raw_of(nodes, humanoid, opts)

## The JSON of a .gltf or .glb file, or null.
static func file_json(path: String) -> Variant:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 20: return null
	if bytes.decode_u32(0) != 0x46546C67: return JS.parse(bytes.get_string_from_utf8())
	return JS.parse(bytes.slice(20, 20 + bytes.decode_u32(12)).get_string_from_utf8()) if bytes.decode_u32(16) == 0x4E4F534A else null
