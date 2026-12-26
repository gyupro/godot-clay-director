extends RefCounted
## The other people in a compile: scene.people[id] = {name, rig, frames, names, P (frames * names * 3, world m), scale?}.
## Ported from CozyClay 3.3.10 src/motion3/people.js (AGPL-3.0-or-later).

const Bones := preload("res://addons/godot_clay/motion3/bones.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Body := preload("res://addons/godot_clay/motion3/qa/people_checks.gd")
const TAKE := "cozyclay.take.v3"

static var _ref := RegEx.create_from_string("^person:([^.]+)(?:\\.(.+))?$")

## scene.people of a compile: `cast` is [{id, take, name?, position?, yaw?, scale?, hidden?}, ...], each with the take it plays (take.gd) and where it
## stands (left out: where the take was made for); the one named self_id, hidden ones and ones without a take are left out. Every joint of every frame in
## the world, to 1e-5 m: what a saved take keeps of them (kept) is then exactly what its compile read.
static func people_of(cast: Array, self_id := "") -> Dictionary:
	var out := {}
	for c: Variant in cast:
		if not c is Dictionary or not c.get("id") is String or c.id == self_id or c.get("hidden"): continue
		var take: Variant = c.get("take")
		if not take is Dictionary or take.get("schema") != TAKE or int(take.get("frameCount", 0)) < 1: continue
		var sk: Sk = Rigs.skeleton_of(take)
		if sk == null: continue
		var n := int(take.frameCount); var B: int = take.bones.size(); var J := sk.names.size(); var from := []; var P := PackedFloat64Array(); P.resize(n * J * 3)
		for b in sk.names: from.append(take.bones.find(b))
		var home: Dictionary = take.get("placement", {}); var at: Variant = c.get("position", home.get("position", [0, 0, 0])); var yaw := float(c.get("yaw", home.get("yaw", 0.0))); var size := float(c.scale) if JS.is_num(c.get("scale")) else 1.0; var turn := Basis(Vector3.UP, deg_to_rad(yaw)); var place: Vector3 = at if at is Vector3 else Vector3(at[0], at[1], at[2]); var rot: PackedFloat32Array = take.rot
		for f in n:
			var quats: Array[Quaternion] = []
			for b: int in from: var i := (f * B + b) * 4; quats.append(Quaternion(rot[i], rot[i + 1], rot[i + 2], rot[i + 3]) if b >= 0 else Quaternion.IDENTITY)
			var s := sk.fk(quats, Vector3(take.hips[f * 3], take.hips[f * 3 + 1], take.hips[f * 3 + 2]))
			for j in J: var p := place + turn * (s.P[j] * size); for k in 3: P[(f * J + j) * 3 + k] = JS.round_to(p[k], 5)
		out[c.id] = {"name": str(c.get("name", c.id)), "rig": take.rig, "frames": n, "names": sk.names.duplicate(), "P": P}
		if size != 1.0: out[c.id].scale = size
	return out

## What a take keeps of the people, so that its spec compiles the same again without the others' takes: the joints its person anchors and refs name
## (anywhere in `specs`; a bare person:<id> in a skill's `from` is that person's Hips), and when fix.person moved an arm every capsule joint of each person
## whose hips came within reach. {} when nothing is named. m: the compiled motion.
static func kept(scene: Dictionary, specs: Array, m: Object) -> Dictionary:
	var want := {}; var people: Dictionary = scene.get("people", {}); _named(specs, "", people, want)
	if m != null and int(JS.dict(m.fixed.get("person")).get("frames", 0)) > 0:
		var h: int = m.sk.index.Hips; var hips: String = G.CAPSULES.filter(func(c: Array) -> bool: return c[0] == "hips")[0][1]
		for id: String in people:
			var p: Dictionary = people[id]; var j: int = p.names.find(hips); var near := false
			for i in m.frames.size() if j >= 0 else 0: var at: int = (clampi(i + m.f0, 0, p.frames - 1) * p.names.size() + j) * 3; near = near or (m.frames[i].s.P[h] as Vector3).distance_to(Vector3(p.P[at], p.P[at + 1], p.P[at + 2])) <= Body.apart_of(p)
			if near: for c: Array in G.CAPSULES: for b: String in [c[1], c[2]]: if b in p.names: _keep(id, b, people, want)
	var out := {}
	for id: String in want:
		var p: Dictionary = people[id]; var names: Array = want[id].keys(); var P := PackedFloat64Array()
		for f: int in p.frames: for b: String in names: var i: int = (f * p.names.size() + p.names.find(b)) * 3; for k in 3: P.append(p.P[i + k])
		out[id] = {"name": p.name, "rig": p.rig, "frames": p.frames, "names": names, "P": P}
		if p.get("scale", 1.0) != 1.0: out[id].scale = p.scale
	return out

static func _keep(id: String, bone: String, people: Dictionary, want: Dictionary) -> void:
	if not people.has(id): return
	var b: Variant = Bones.resolve_bone(Rigs.skeleton_for(people[id].rig), bone).get("bone")
	if b is String and b != "": want.get_or_add(id, {})[b] = true
static func _named(v: Variant, key: String, people: Dictionary, want: Dictionary) -> void:
	if v is String:
		var m := _ref.search(v)
		if m != null and (m.get_string(2) != "" or key == "from"): _keep(m.get_string(1), m.get_string(2) if m.get_string(2) != "" else "Hips", people, want)
	elif v is Array: for x: Variant in v: _named(x, "", people, want)
	elif v is Dictionary:
		if v.get("kind") is String and v.kind == "person" and v.get("person") is String: _keep(v.person, str(v.get("bone", "")), people, want)
		for k: Variant in v: _named(v[k], str(k), people, want)

## The person's joint `bone` at timeline frame f, or null (unknown person or bone). Past a take's end its last frame holds.
static func person_joint(scene: Dictionary, id: String, bone: String, f: float) -> Variant:
	var p: Variant = scene.get("people", {}).get(id)
	if p == null: return null
	var j: int = p.names.find(Bones.resolve_bone(Rigs.skeleton_for(p.rig), bone).bone)
	if j < 0: return null
	var at: int = (clampi(JS.round_i(f), 0, p.frames - 1) * p.names.size() + j) * 3
	return Vector3(p.P[at], p.P[at + 1], p.P[at + 2])

static func people_list(scene: Dictionary) -> String:
	var out: Array = scene.get("people", {}).keys().map(func(id: String) -> String: return "%s (%s)" % [id, scene.people[id].name])
	return ", ".join(PackedStringArray(out)) if out.size() else "none: no other character has an installed take"
