extends RefCounted
## A stored take as QA reads a compile: every joint in the world and the boxes the body can bump into, frame by frame, from the take's own bone turns and object
## tracks and the scene's records. So whoever draws over a take that is played asks QA's own functions, and what they say of it is QA's verdict.
## Ported from CozyClay 3.3.10 src/motion3/physics-frames.js and object-tracks.js (AGPL-3.0-or-later). The original keeps what it made per take; here the caller
## does (physics_view.gd view()). The original's take has its spec as `spec`; ours has it under `source`, with the body and its size.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Skills := preload("res://addons/godot_clay/motion3/skills/index.gd")

## The pose {pos, R} an object track has at frame f, or null.
static func track_pose(track: Variant, f: int) -> Variant:
	if not track is Dictionary or track.get("pos") == null or track.get("quat") == null or f < 0 or (f + 1) * 3 > track.pos.size(): return null
	var p: PackedFloat32Array = track.pos; var q: PackedFloat32Array = track.quat
	return {"pos": Vector3(p[f * 3], p[f * 3 + 1], p[f * 3 + 2]), "R": Basis(Quaternion(q[f * 4], q[f * 4 + 1], q[f * 4 + 2], q[f * 4 + 3]).normalized())}

## The boxes the body can bump into at frame f: what a hand carries or what follows the body is none, what a key or a hinge moves stands where the take has it.
static func _obstacles(take: Dictionary, movers: Dictionary, scene: Dictionary, f: int) -> Dictionary:
	var out := {}
	for id: String in scene.objects:
		var o: Dictionary = scene.objects[id]
		if not movers.has(id): out[id] = o; continue
		if movers[id] == "": continue
		var pose: Variant = track_pose(take.objects.get(movers[id]), f); var rest: Variant = scene.objects.get(movers[id], scene.groups.get(movers[id]))
		out[id] = o.merged(Carried.compose(pose, Carried.relative(rest, o)), true) if pose != null and rest != null else o
	return out

## The spec a take was compiled from, {} when it names none.
static func spec_of(take: Dictionary) -> Dictionary:
	var from: Variant = take.get("source"); var spec: Variant = take.get("spec", from.get("spec") if from is Dictionary else null)
	return spec if spec is Dictionary else {}

## The take as a compile: a Motion with sk, spec (the take's, its skills expanded), scene, fps and per frame {s: the joints in the world}, its obstacles
## (object_pose.gd obstacles_at) those of the take. records: the scene as scene.gd read() takes it. null for anything but a take of a body that is known.
static func motion_of(take: Variant, records: Variant = []) -> Variant:
	if not Take.is_take(take) or int(take.get("frameCount", 0)) <= 0: return null
	var sk: Sk = Rigs.skeleton_of(take)
	if sk == null: return null
	var m := Motion.new(); var at: Dictionary = take.get("placement", {}) if take.get("placement") is Dictionary else {}; var turn := M.ry(float(at.get("yaw", 0.0))); var to := M.v3(at.get("position", [0, 0, 0])); var size := float(take.get("scale", 1.0)); var n := int(take.frameCount)
	m.sk = sk; m.scene = Scene.read(records); m.fps = float(take.get("fps", 24)); m.frame_count = n
	var sent: Dictionary = spec_of(take); var full: Dictionary = Skills.expand_use(sent, {"sk": sk, "scene": m.scene, "lenient": true}); m.spec = sent if full.has("error") else full.spec
	for f in n:
		var s := Take.pose(take, sk, f)
		for i in s.P.size(): s.P[i] = to + turn * (s.P[i] * size)
		for i in s.R.size(): s.R[i] = turn * s.R[i]
		m.frames.append({"s": s, "diag": {}, "c": {}})
	# what moves a body: the first of itself and its groups that an entry moves; "" when a hand or the body does
	var entries: Dictionary = m.spec.get("objects", {}) if m.spec.get("objects") is Dictionary else {}; var movers := {}; var kept := {}; var still := {}
	for id: String in m.scene.objects: for k: String in [id] + m.scene.objects[id].get("ancestors", []): if not movers.has(id) and Carried.moves_record(entries.get(k)): movers[id] = "" if Carried.is_carried(entries[k]) or Carried.is_follow(entries[k]) else k
	var moving := movers.values().any(func(k: String) -> bool: return k != ""); if not moving: still = _obstacles(take, movers, m.scene, 0)
	for f in n: kept[f] = _obstacles(take, movers, m.scene, f) if moving else still
	m.bake.tracks = {"all": kept, "kept": kept, "map": m.time_map}; return m

## What the takes of a whole cast move: {id: {frameCount, characterId (whose take draws it), pos, quat, hold?, vis?, ...}}. takes: {character's id: take}.
static func object_tracks(takes: Dictionary) -> Dictionary:
	var out := {}
	for who: String in takes:
		if not Take.is_take(takes[who]): continue
		for id: String in takes[who].get("objects", {}): out[id] = {"frameCount": takes[who].frameCount, "characterId": who}.merged(takes[who].objects[id], true)
	return out
