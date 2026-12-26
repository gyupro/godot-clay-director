extends "res://tests/rig/lib.gd"
## Weights by warmth and by reach, the weight tools and the skinned mesh against Blender.   License: AGPL-3.0-or-later (godot_clay).

const Armature := preload("res://addons/godot_clay/rig/armature.gd")
const RigMesh := preload("res://addons/godot_clay/rig/mesh.gd")
const Weights := preload("res://addons/godot_clay/rig/weights.gd")
const Bind := preload("res://addons/godot_clay/rig/bind.gd")
const Pose := preload("res://addons/godot_clay/rig/pose.gd")
const WEIGHT := 0.01

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref"))
	for c: Dictionary in ref.heat: _heat(c, ref)
	_known(); _envelope(ref.envelope); _tools(ref.tools); _odd(); _seams(); done("rig weights")

func mesh_of(m: Dictionary) -> RefCounted:
	var v := PackedVector3Array(); for i in range(0, m.verts.size(), 3): v.append(Vector3(m.verts[i], m.verts[i + 1], m.verts[i + 2]))
	return RigMesh.of(v, PackedInt32Array(m.tris))

func compare(group: String, w: RefCounted, groups: Dictionary, what: String, tol: float, skip := {}) -> void:
	for j: int in w.bones.size():
		var want := PackedFloat32Array(); want.resize(w.mesh.verts.size()); var g: Array = groups.get(w.bones[j], [])
		for k in range(0, g.size(), 2): want[g[k]] = g[k + 1]
		for i in want.size(): if not skip.has(i): value(group, w.w[j][i], want[i], tol, "%s: bone %s at %s, want %.4f" % [what, w.bones[j], w.mesh.verts[i], want[i]])

func _heat(c: Dictionary, ref: Dictionary) -> void:
	var m := mesh_of(c.mesh); var a: RefCounted = Armature.from(c.bones); var t := Time.get_ticks_msec(); var w: RefCounted = Weights.heat(m, a); t = Time.get_ticks_msec() - t; var lost := {}
	if c.name == "unseen piece":     # Blender leaves such a piece without weights; here it goes along with what it sits on
		for i: int in m.verts.size(): if m.verts[i].x > 0.1: lost[i] = true
		holds("pieces", w.report.size() == 1 and "80 vertices" in w.report[0], "report: %s" % [w.report])
		var one := {}; for i: int in lost: one[var_to_str(w.of_place(i))] = true
		holds("pieces", one.size() <= 12, "%d kinds of weights on the piece" % one.size())
	else: holds("pieces", w.report.is_empty(), "%s: %s" % [c.name, w.report])
	compare(c.name, w, c.groups, c.name, WEIGHT, lost); print("[rig weights]      %-14s %5d places, %2d bones, %d ms" % [c.name, m.verts.size(), a.size(), t])
	var again: RefCounted = Weights.heat(m, a); holds("pieces", again.w == w.w, c.name + " is not the same twice")
	w.normalize()
	for i: int in m.verts.size(): value("sums to 1", w.sum(i), 1.0, 1e-6, "%s place %d" % [c.name, i])
	if c.name == "body": _bent(ref.bent, m, a, w)

## The posed skeleton's frames and the skin, first worked out here, then as Godot's own Skeleton3D and Skin have it.
func _bent(bent: Dictionary, m: RefCounted, a: RefCounted, w: RefCounted) -> void:
	var p := Pose.new(a)
	for n: String in bent.pose: var i: int = a.at(n); var c: Dictionary = bent.pose[n]; p.loc[i] = v3(c.loc); p.rot[i] = Quaternion(c.rot[0], c.rot[1], c.rot[2], c.rot[3]).normalized(); p.size[i] = v3(c.size)
	var frames := p.frames(); var out: PackedVector3Array = Bind.deform(w, a, frames, 8); var four: PackedVector3Array = Bind.deform(w, a, frames, 4); var r: Dictionary = Bind.bind(m, a, w); p.show(r.skeleton)
	for n: String in bent.frames: frame("frames", frames[a.at(n)], xf(bent.frames[n]), n)
	var worst := 0.0; var many: int = r.mesh_instance.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS; holds("skin", w.most() <= 4 or many, "%d bones on a place need Godot's 8" % w.most())
	for i in out.size(): var want := Vector3(bent.verts[i * 3], bent.verts[i * 3 + 1], bent.verts[i * 3 + 2]); near("skin", out[i], want, "place %d" % i); worst = maxf(worst, four[i].distance_to(want))
	print("[rig weights]      with only 4 bones per place the skin would be up to %.2f mm off" % (worst * 1000.0))
	# without the two bones that are scaled unevenly Godot's skeleton (place, turn and size per bone) has no other choice than these frames
	for n in ["spine", "arm.L"]: p.size[a.at(n)] = Vector3.ONE
	p.show(r.skeleton); frames = p.frames(); var arrays: Array = r.mesh_instance.mesh.surface_get_arrays(0); var each: int = arrays[Mesh.ARRAY_BONES].size() / arrays[Mesh.ARRAY_VERTEX].size(); four = Bind.deform(w, a, frames, each)
	for i in frames.size(): frame("Skeleton3D", r.skeleton.get_bone_global_pose(i), frames[i], a.bones[i].name)
	for i in range(0, four.size(), 7):
		var q := Vector3.ZERO
		for k in each: var j: int = arrays[Mesh.ARRAY_BONES][i * each + k]; q += r.skeleton.get_bone_global_pose(j) * r.mesh_instance.skin.get_bind_pose(j) * (arrays[Mesh.ARRAY_VERTEX][i] as Vector3) * arrays[Mesh.ARRAY_WEIGHTS][i * each + k]
		near("Skeleton3D", q, four[i], "place %d" % i)
	r.skeleton.free()

## The values of the plan: the upper bone by height on a tube 0.06 x 1 m.
func _known() -> void:
	var v := PackedVector3Array(); var t := PackedInt32Array(); var seg := 16; var rings := 20
	for i in rings + 1: for k in seg: v.append(Vector3(0.06 * cos(TAU * k / seg), float(i) / rings, 0.06 * sin(TAU * k / seg)))
	for i in rings: for k in seg: var a := i * seg + k; var b := i * seg + (k + 1) % seg; t.append_array([a, b, b + seg, a, b + seg, a + seg])
	var arm := Armature.new(); arm.add("a", Vector3.ZERO, Vector3(0, 0.5, 0)); arm.add("b", Vector3.ZERO, Vector3.UP, 0, "a", true); var w: RefCounted = Weights.heat(RigMesh.of(v, t), arm)
	for row: Array in [[0.45, 0.1096], [0.5, 0.5], [0.55, 0.8904], [0.6, 0.976], [0.7, 0.9988]]: holds("known", w.report.size() < 2, str(w.report)); value("known", w.at("b", roundi(row[0] * rings) * seg), row[1], WEIGHT, "at height %s" % row[0])

func _envelope(c: Dictionary) -> void:
	var a: RefCounted = Armature.from(c.bones)
	for b: Dictionary in a.bones: var r: Array = c.radii[b.name]; b.head_radius = r[0]; b.tail_radius = r[1]; b.envelope = r[2]
	compare("reach", Weights.envelope(mesh_of(c.mesh), a), c.groups, "envelope", 1e-5)

func _tools(c: Dictionary) -> void:
	for s: Dictionary in c.steps:
		var w: RefCounted = Weights.empty(mesh_of(c.mesh), PackedStringArray(c.bones))
		for j: int in w.bones.size(): var g: Array = c.start[w.bones[j]]; for k in range(0, g.size(), 2): w.w[j][g[k]] = g[k + 1]
		w.callv(s.op[0], s.op.slice(1).map(func(x: float) -> Variant: return int(x) if s.op[0] == "limit" else x)); compare("tools", w, s.groups, str(s.op), 1e-5)

## Input that is none: a word about it and nothing half done.
func _odd() -> void:
	var m: RefCounted = RigMesh.of(PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3(5, 5, 5)]), PackedInt32Array([0, 1, 2])); var bad: RefCounted = Armature.from([{"name": "a"}])
	var w: RefCounted = Weights.heat(m, bad); holds("odd", not w.ok and "no length" in w.report[0] and Bind.bind(m, bad, w).is_empty(), "%s" % [w.report])
	w = Weights.heat(m, Armature.new()); holds("odd", not w.ok and "no bones" in w.report[0], "%s" % [w.report])
	# a bone that runs along an edge, a triangle seen edge on, a place without a triangle
	var a := Armature.new(); a.add("a", Vector3.ZERO, Vector3.RIGHT); w = Weights.heat(m, a).normalize()
	for i in 4: value("odd", w.sum(i), 1.0, 1e-6, "place %d: %s" % [i, w.report])

## A box as Godot makes it holds each corner three times: one place, one weight.
func _seams() -> void:
	var box := BoxMesh.new(); box.size = Vector3(0.2, 1, 0.2); box.subdivide_height = 9; var m: RefCounted = RigMesh.from(box, Transform3D(Basis(), Vector3(0, 0.5, 0))); holds("seams", m.verts.size() < 60 and m.pieces().count == 1, "%d places, %d pieces" % [m.verts.size(), m.pieces().count])
	value("seams", m.volume(), 0.04, 1e-5, "volume")
	var a := Armature.new(); a.add("a", Vector3.ZERO, Vector3(0, 0.5, 0)); a.add("b", Vector3.ZERO, Vector3.UP, 0, "a", true); var w: RefCounted = Weights.heat(m, a); holds("seams", w.report.is_empty(), str(w.report))
	var r: Dictionary = Bind.bind(box, a, w); var arrays: Array = r.mesh_instance.mesh.surface_get_arrays(0); var known := {}
	for i: int in arrays[Mesh.ARRAY_VERTEX].size():
		var says := "%s %s" % [arrays[Mesh.ARRAY_BONES].slice(i * 4, i * 4 + 4), arrays[Mesh.ARRAY_WEIGHTS].slice(i * 4, i * 4 + 4)]; holds("seams", known.get_or_add(arrays[Mesh.ARRAY_VERTEX][i], says) == says, "one place, two weights")
	r.skeleton.free()
