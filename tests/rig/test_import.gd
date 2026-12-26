extends "res://tests/rig/lib.gd"
## Characters written by Blender, read here: where the skin goes in their own movement, which bone is which, a motion3 body on them (feet on the floor, hands
## where the take has them), and out again as GLB, which tests/rig/after_import.py lets Blender read.   License: AGPL-3.0-or-later (godot_clay).

const Action := preload("res://addons/godot_clay/rig/action.gd")
const Bind := preload("res://addons/godot_clay/rig/bind.gd")
const Export := preload("res://addons/godot_clay/rig/export.gd")
const Humanoid := preload("res://addons/godot_clay/rig/humanoid.gd")
const Import := preload("res://addons/godot_clay/rig/import.gd")
const M3Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const M3Poses := preload("res://addons/godot_clay/motion3/poses.gd")
const Nla := preload("res://addons/godot_clay/rig/nla.gd")
const Pipeline := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Take := preload("res://addons/godot_clay/rig/take.gd")

var sk: Object
var again := []
var walk: Array = []        # a take: standing, then five steps

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref")); sk = Rigs.skeleton_for("y-bot-tpose")
	var take := Pipeline.compile_spec({"schema": "cozyclay.motion-spec.v1", "frames": "auto", "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [0, 0], "heading": 0}}, {"skill": "walkTo", "f0": 4, "args": {"to": [0.5, 2.4]}}]}, sk, Scene.from_json({})); holds("a take", not take.has("error"), str(take.get("error"))); if not take.has("error"): walk = take.motion.frames
	for i: int in ref.people.size(): _person(ref.people[i], i)
	_others(); FileAccess.open(arg("out").path_join("import_again.json"), FileAccess.WRITE).store_string(JSON.stringify(again)); done("rig import")

func _person(p: Dictionary, n: int) -> void:
	var c := Import.load_file(p.file); var fbx: bool = p.file.ends_with("fbx"); var kind := "fbx" if fbx else "glb"; var tag := "%d %s" % [n, p.style]
	holds(kind, c.error == "", "%s: %s" % [tag, c.error])
	if c.error != "": return
	holds(kind, c.armature.check().is_empty(), "%s: %s" % [tag, c.armature.check()])
	for b: String in p.heads: var k: int = c.armature.at(Bind.bone_name(b)); holds(kind, k >= 0, "%s: no bone %s" % [tag, b]); if k >= 0: near(kind + ", heads", c.armature.bones[k].head, v3(p.heads[b]), "%s %s" % [tag, b], 1e-4 * p.tall)
	# its own movement, by the skin
	var part: Dictionary = c.parts[0]; var places: PackedVector3Array = part.weights.mesh.verts; var to := PackedInt32Array(); var names: Array = c.animations.keys(); holds(kind, names.size() == 1, "%s: animations %s" % [tag, names])
	var grid := _grid(places)
	for v: Array in p.rest: var q := v3(v); var best := _nearest(places, grid, q); to.append(best); near(kind + ", at rest", places[best], q, tag, 2e-4 * p.tall)
	var act: Animation = c.animations[names[0]]; var start := INF
	for t in act.get_track_count(): start = minf(start, act.track_get_key_time(t, 0))
	for f: String in p.want:
		var frames: Array[Transform3D] = Import.pose_at(c, act, (f.to_float() - 1.0) / 24.0 + start).frames(); var got := Bind.deform(part.weights, c.armature, frames)
		for i in to.size(): near(kind + ", moving", got[to[i]], v3(p.want[f][i]), "%s frame %s vertex %d" % [tag, f, i], 5e-4 * p.tall)
	_known(c, p, tag); _play(c, tag, p.tall)
	# out and in again
	var keyed := Import.action(c, names[0]); var path := "%s/again%d.glb" % [arg("out"), n]; var why := Export.save(path, c.armature, c.parts, {"move": Nla.animation_of(c.armature, func(f: float) -> RefCounted: return Action.pose_at(c.armature, keyed, f), 1, 13, 24.0)}); holds("again", why == "", "%s: %s" % [tag, why])
	var d := Import.load_file(path); holds("again", d.error == "", tag)
	if d.error != "": return
	var say := {"file": path, "frames": {}, "rest": []}; for v in places: say.rest.append([v.x, v.y, v.z])
	for f in [1, 6, 13]:
		var a := Bind.deform(part.weights, c.armature, Action.pose_at(c.armature, keyed, f).frames()); var b := Bind.deform(d.parts[0].weights, d.armature, Import.pose_at(d, d.animations.move, (f - 1) / 24.0).frames()); var o: PackedVector3Array = d.parts[0].weights.mesh.verts; say.frames[f] = []
		for i in a.size(): say.frames[f].append([a[i].x, a[i].y, a[i].z])
		for i in range(0, o.size(), 3): var k := _nearest(places, grid, o[i]); near("again", b[i], a[k], "%s frame %d" % [tag, f], 2e-4 * p.tall)
	again.append(say)

func _grid(all: PackedVector3Array) -> Dictionary:
	var out := {}
	for i in all.size(): out.get_or_add((all[i] / 0.005).round(), []).append(i)
	return out

func _nearest(all: PackedVector3Array, grid: Dictionary, p: Vector3) -> int:
	var best := 0; var home := (p / 0.005).round()
	for x in [0, -1, 1]: for y in [0, -1, 1]: for z in [0, -1, 1]: for i: int in grid.get(home + Vector3(x, y, z), []): if all[i].distance_squared_to(p) < all[best].distance_squared_to(p): best = i
	return best

## Which bone is which: by name, or by shape where the names say nothing.
func _known(c: Dictionary, p: Dictionary, tag: String) -> void:
	var who := Humanoid.find(c.armature); var kind := "known by shape" if p.blank else "known by name"; var wrong := []
	for k: String in p.names: if who.bones.get(k, "") != Bind.bone_name(p.names[k]): wrong.append("%s: %s, not %s" % [k, who.bones.get(k, "-"), p.names[k]])
	holds(kind, wrong.is_empty(), "%s: %s" % [tag, wrong.slice(0, 6)]); value(kind, angle_difference(deg_to_rad(who.facing), deg_to_rad(p.yaw)), 0.0, 0.05, "%s faces %.1f, not %.1f; %s" % [tag, who.facing, p.yaw, who.notes])
	if not p.blank: holds(kind, who.notes.is_empty(), "%s: %s" % [tag, who.notes])

## motion3's poses on it: ankles and wrists where the take has them (by its scale), whole bones, elbows and knees bent the right way.
func _play(c: Dictionary, tag: String, tall: float) -> void:
	var who := Humanoid.find(c.armature); var f := Take.fit(c.armature, who, sk, {"parts": c.parts}); var a: RefCounted = c.armature
	for name: String in ["stand", "ready", "crouch", "lunge", "kneel_one"]:
		var state: Object = M3Pose.pose(sk, M3Poses.pose_channels(name, sk, [0.3, -0.2], 25.0)).s; var pose: RefCounted = Take.pose(f, state); var all: Array[Transform3D] = pose.frames(); var out: Transform3D = a.object
		for limb: Dictionary in f.limbs:
			var want: Vector3 = state.P[limb.to] * f.scale + Vector3(0, limb.lift, 0); var got: Vector3 = out * all[limb.bones[2]].origin; var root_: Vector3 = out * all[limb.bones[0]].origin; var reach: float = root_.distance_to(out * all[limb.bones[1]].origin) + (out * all[limb.bones[1]].origin).distance_to(got)
			near("a take: feet" if limb.leg else "a take: hands", got, want if root_.distance_to(want) < reach - 1e-5 else root_ + (want - root_).normalized() * reach, "%s %s: %s" % [tag, name, a.bones[limb.bones[2]].name], 1e-4 * tall)
		for i in all.size(): holds("a take", all[i].is_finite() and absf(all[i].basis.determinant() - 1.0) < 1e-3, "%s %s: %s" % [tag, name, a.bones[i].name])

	# the walk: ankles where the take has them, on every fourth frame, and no bone turns further from frame to frame than the take's own do by much
	var last: Array[Transform3D] = []; var jump := 0.0; var own := 0.0; var before: Object = null
	for k in range(0, walk.size(), 4 if n_of(tag) % 5 else 1):
		var state: Object = walk[k].s; var all: Array[Transform3D] = Take.pose(f, state).frames()
		for limb: Dictionary in f.limbs: if limb.leg: near("a walk: feet", a.object * all[limb.bones[2]].origin, state.P[limb.to] * f.scale + Vector3(0, limb.lift, 0), "%s frame %d" % [tag, k], 1e-4 * tall)
		if last: for i in all.size(): if f.by.has(i): jump = maxf(jump, rad_to_deg(Quaternion(all[i].basis.orthonormalized()).angle_to(Quaternion(last[i].basis.orthonormalized())))); own = maxf(own, rad_to_deg(Quaternion(state.R[f.pairs[f.by[i]][1]].orthonormalized()).angle_to(Quaternion(before.R[f.pairs[f.by[i]][1]].orthonormalized()))))
		last = all; before = state
	holds("a walk", jump < own * 1.5 + 2.0, "%s: a bone turns %.1f degrees between two looks, the take's %.1f" % [tag, jump, own])

func n_of(tag: String) -> int: return tag.to_int() if tag.left(1).is_valid_int() else 1

## Characters of others, where they are: Unreal's and Rigify's names, thousands of vertices.
func _others() -> void:
	var from := OS.get_environment("CLAY_ANIM_DIR")
	for path: String in [from + "/quaternius_ual2/Universal Animation Library 2 [Standard]/Female Mannequin/Unreal-Godot/Mannequin_F.glb", OS.get_environment("COZYCLAY") + "/dist/models/y-bot-tpose.fbx"]:
		if not FileAccess.file_exists(path): print("[rig import]  skipped, not here: ", path.get_file()); continue
		var c := Import.load_file(path); holds("others", c.error == "", path)
		if c.error != "": continue
		var who := Humanoid.find(c.armature); holds("others", who.notes.is_empty(), "%s: %s" % [path.get_file(), who.notes]); var f := Take.fit(c.armature, who, sk, {"parts": c.parts}); var low := []
		for name: String in ["stand", "ready", "crouch", "lunge"]:
			var state: Object = M3Pose.pose(sk, M3Poses.pose_channels(name, sk)).s; var frames: Array[Transform3D] = Take.pose(f, state).frames(); var least := INF
			for part: Dictionary in c.parts: for v in Bind.deform(part.weights, c.armature, frames): least = minf(least, (c.armature.object * v).y)
			low.append(snappedf(least * 1000.0, 0.1)); value("others: the sole", least, 0.0, 0.02, "%s %s" % [path.get_file(), name])
		print("[rig import]      %s: %d of motion3's bones found, faces %.1f, scale %.3f, lowest place in four poses %s mm" % [path.get_file(), who.bones.size(), who.facing, f.scale, low]); _play(c, path.get_file(), 1.8)
