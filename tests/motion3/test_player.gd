extends "res://tests/motion3/lib.gd"
## A take on a figure: bodies of 0.5 and 1.5 times the size at the same work as CozyClay's own (ref_player.mjs), feet on the floor and the hand on what it
## takes hold of; the figure's bones where the take has them; a character with a skeleton of its own; scenes read from a person's list; and what a person
## could give that is not right.   License: AGPL-3.0-or-later (godot_clay).
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Player := preload("res://addons/godot_clay/motion3/player.gd")
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const People := preload("res://addons/godot_clay/motion3/people.gd")
const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const SCHEMA := "cozyclay.motion-spec.v1"

func same(group: String, name: String, got: Variant, want: Variant, tol := 1e-6) -> void:
	var d := differs(got, want, tol, name); seen(group, "v", 0.0 if d == "" else 1.0, 0.5, d.left(400))
func ok(group: String, name: String, good: bool) -> void: seen(group, "v", 0.0 if good else 1.0, 0.5, name); worst[group].n += 1

## Where a bone of a figure is, in the world. Read bone by bone: a skeleton that is not in the running tree yet (none is while a script's _initialize
## runs) answers get_bone_global_pose with its rest.
static func at(bones: Skeleton3D, i: int) -> Vector3:
	var t := bones.get_bone_pose(i); var p := bones.get_bone_parent(i); var n: Node = bones
	while p >= 0: t = bones.get_bone_pose(p) * t; p = bones.get_bone_parent(p)
	while n is Node3D: t = (n as Node3D).transform * t; n = n.get_parent()
	return t.origin

## The lowest point of the skin a figure shows.
static func lowest(body: PoseRig, bones: Skeleton3D) -> float:
	body.read(bones); var now := body.world(); var from := body.unbind(); var low := INF
	for m: Dictionary in body.skin:
		var per: int = m.per
		for v in range(0, m.pos.size(), 3):
			var p := Vector3.ZERO; var sum := 0.0
			for k in per: var w: float = m.weights[v * per + k]; if w > 0.0: var b: int = m.bones[v * per + k]; p += now[b] * (from[b] * (m.pos[v] as Vector3)) * w; sum += w
			if sum > 0.0: low = minf(low, p.y / sum)
	return low

func sizes(c: Dictionary) -> void:
	var r := Motion3.compile({"spec": c.spec, "scene": c.scene, "model": c.model, "size": c.size}); worst.get_or_add("sizes", {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}).n += 1
	if r.has("error"): seen("sizes", "v", 1.0, 0.5, "%s: %s" % [c.name, str(r.error).left(300)]); return
	same("sizes", c.name + " frames", r.take.frameCount, c.frames); same("sizes", c.name + " issues", r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count, g.severity]), c.groups, 0.02)
	var figure := RigModel.build(c.model, {"look": "block", "size": c.size}); root.add_child(figure); var player := Player.new(); var bad := player.setup(r.take, figure); ok("sizes", c.name + ": " + bad, bad == "")
	if bad != "": figure.free(); return
	var bones := Player.find_skeleton(figure); var body: PoseRig = PoseRig.of_figure(figure); var held := INF; var low := INF
	for w: Dictionary in c.at:
		player.apply(w.f)
		for i in c.bones.size():
			var b := bones.find_bone(c.bones[i])
			if b >= 0: seen("sizes", "p", at(bones, b).distance_to(Vector3(w.P[i][0], w.P[i][1], w.P[i][2])), 1e-4, "%s f%d %s" % [c.name, w.f, c.bones[i]])
		held = minf(held, at(bones, bones.find_bone("RightHandMiddle1")).distance_to(Vector3(c.target[0], c.target[1], c.target[2]))); low = minf(low, lowest(body, bones))
	print("[m3 player] %s: the hand comes within %.1f cm of what it takes hold of, the lowest skin of the take is %.1f mm over the floor" % [c.name, held * 100.0, low * 1000.0])
	seen("hand and floor", "p", held, 0.09 * c.size, c.name + " hand on the bar (knuckle to its middle)"); seen("hand and floor", "p", maxf(0.0, -low), 0.01 * maxf(1.0, c.size), c.name + " into the floor"); worst["hand and floor"].n += 1; from_file(c, r.take, figure); figure.free()

static func forget(id: String) -> void: for known: Dictionary in [Rigs._rigs, Rigs._cache, Rigs._fits, Rigs._posted] if not Rigs.is_shipped(id) else []: known.erase(id)
## The same take read from a file by a program that never made a body of this size: the figure goes where it went.
func from_file(c: Dictionary, take: Dictionary, figure: Node3D) -> void:
	var path := "user://m3_player_%d.take" % OS.get_process_id(); var name: String = c.name + " from a file"; ok("from a file", name + ": written", Motion3.save_take(path, take))
	forget(take.rig); var read := Motion3.load_take(path); DirAccess.remove_absolute(path); same("from a file", name + ": somebody else on the set", People.people_of([{"id": "anna", "take": read}]).keys(), ["anna"]); forget(take.rig); var player := Player.new(); var bad := player.setup(read, figure); ok("from a file", name + ": " + bad, bad == "")
	if bad != "": return
	var bones := Player.find_skeleton(figure); ok("from a file", name + ": nobody for a camera to follow", not player.subject(0).is_empty())
	for w: Dictionary in c.at:
		player.apply(w.f)
		for i in c.bones.size(): var b := bones.find_bone(c.bones[i]); if b >= 0: seen("from a file", "p", at(bones, b).distance_to(Vector3(w.P[i][0], w.P[i][1], w.P[i][2])), 1e-4, "%s f%d %s" % [name, w.f, c.bones[i]])

## A character of somebody else's: the bot's joints as Godot names an imported Mixamo file's, its bones turned about, under a root of its own, in metres or centimetres.
func stranger(unit: float, model: String) -> void:
	var sk := Rigs.new_skeleton(model); var s := Skeleton3D.new(); var figure := Node3D.new(); figure.add_child(s); root.add_child(figure); var at_bone := {}; var name := "%s in %s" % [model, "m" if unit == 1.0 else "cm"]
	var spin := func(i: int) -> Quaternion: return Quaternion(Vector3(sin(i), cos(i * 2.0), 0.4).normalized(), deg_to_rad(fmod(i * 37.0, 180.0)))
	s.add_bone("root"); s.set_bone_rest(0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-90.0)), Vector3.ZERO)); var world := {-1: Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-90.0)), Vector3.ZERO)}
	for i in sk.names.size() - sk.markers:
		var n := s.get_bone_count(); s.add_bone("mixamorig_" + sk.names[i]); at_bone[i] = n; world[i] = Transform3D(sk.rest_world_rot[i] * Basis(spin.call(i)), sk.rest_world_pos[i] / unit); s.set_bone_parent(n, at_bone.get(sk.parent[i], 0)); s.set_bone_rest(n, (world[sk.parent[i]] as Transform3D).affine_inverse() * (world[i] as Transform3D))
	s.reset_bone_poses(); var got := Player.import_character(figure, name); ok("import", "%s: %s" % [name, got.get("error", "")], not got.has("error"))
	if got.has("error"): figure.free(); return
	var r := Motion3.compile({"model": got.model, "placement": {"position": [1.0, 0.0, 2.0], "yaw": 40.0}, "spec": {"schema": SCHEMA, "fps": 24, "frames": "auto", "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [0, 0], "heading": 0}}, {"skill": "walkTo", "f0": 8, "args": {"to": [0, 0.95]}}]}})
	ok("import", "%s: %s" % [name, str(r.get("error", "")).left(300)], not r.has("error"))
	if r.has("error"): figure.free(); return
	var player := Player.new(); var bad := player.setup(r.take, figure); ok("import", name + ": " + bad, bad == ""); var mine := Rigs.skeleton_for(got.model); var base := Transform3D(Basis(Vector3.UP, deg_to_rad(40.0)), Vector3(1, 0, 2))
	for f in range(0, r.take.frameCount, 9):
		player.apply(f); var pose := Take.pose(r.take, mine, f)
		# (the tips have no joint that turns: the adapter sets a toe's tip on the floor, and the file's own bone rides its toe)
		for i in mine.names.size() - mine.markers: var b := s.find_bone("mixamorig_" + mine.names[i]); if b >= 0 and not mine.names[i].ends_with("_End"): seen("import", "p", at(s, b).distance_to(base * pose.P[i]), 1e-4, "%s f%d %s" % [name, f, mine.names[i]])
	figure.free()

static func apart(a: Variant, b: Variant) -> float:
	var out := 0.0 if a.size() == b.size() else INF
	for i in mini(a.size(), b.size()): out = maxf(out, absf(a[i] - b[i]))
	return out

## Somebody else in the scene: where their take puts every joint, a hand on their shoulder, an arm pushed out of them, and what the take keeps of them.
func people(c: Dictionary) -> void:
	var a := Motion3.compile({"spec": c.a, "model": "y-bot-tpose", "placement": c.placement}); ok("people", str(a.get("error", "")), not a.has("error"))
	if a.has("error"): return
	var cast := [{"id": "anna", "name": "Anna", "take": a.take}, {"id": "me", "take": a.take}, {"id": "gone", "hidden": true, "take": a.take}, {"id": "still"}, null, {"id": 5}]; var got := People.people_of(cast, "me"); same("people", "who is there", got.keys(), ["anna"]); same("people", "their joints", Array(got.anna.names), c.names); same("people", "their frames", got.anna.frames, c.frames)
	for row: Array in [["where they are", got.anna.P, c.P], ["one of 1.2 times the size", People.people_of([{"id": "anna", "take": a.take, "scale": 1.2}]).anna.P, c.big]]:
		seen("people", "p", apart(row[1], row[2]), 2.1e-5, row[0]); same("people", row[0] + " (numbers)", row[1].size(), row[2].size())
	for j: Dictionary in c.jobs:
		var r := Motion3.compile({"spec": j.b, "id": "me", "people": cast}); ok("people", "%s: %s" % [j.name, str(r.get("error", "")).left(300)], not r.has("error"))
		if r.has("error"): continue
		same("people", j.name + " frames", r.take.frameCount, j.frames); same("people", j.name + " fixes", r.fixed.keys(), j.fixed); same("people", j.name + " issues", r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count, g.severity]), j.groups, 0.02)
		for w: Dictionary in j.at: for i in c.joints.size(): seen("people", "p", (r.motion.frames[w.f].s.P[r.motion.sk.index[c.joints[i]]] as Vector3).distance_to(Vector3(w.P[i][0], w.P[i][1], w.P[i][2])), 1e-4, "%s f%d %s" % [j.name, w.f, c.joints[i]])
		var near: Dictionary = r.take.get("people", {}); same("people", j.name + " kept", near.keys(), j.kept.keys() if j.kept != null else [])
		for id: String in near: same("people", "%s kept of %s" % [j.name, id], [near[id].names, near[id].frames], [j.kept[id].names, j.kept[id].frames]); seen("people", "p", apart(near[id].P, j.kept[id].P), 2.1e-5, "%s: where %s is kept" % [j.name, id])
		if near.size(): var again := Motion3.compile({"spec": r.take.source.spec, "scene": {"objects": {}, "people": near}, "lenient": true}); ok("people", "%s compiled again from what the take keeps: %s" % [j.name, str(again.get("error", "")).left(200)], not again.has("error"))

## Where a node is, bone by bone or node by node, in the world.
static func place(n: Node3D) -> Transform3D:
	var t := n.transform; var up: Node = n.get_parent()
	while up is Node3D: t = (up as Node3D).transform * t; up = up.get_parent()
	return t

## The demo on its stage: the torch stands where the scene has it until the hand takes it, then goes with the hand, its flame with it.
func stage() -> void:
	var s: Node3D = load("res://demo/motion3_demo.tscn").instantiate(); s.autoplay = false; s.apply_look = false; root.add_child(s); await process_frame
	ok("stage", str(s.report.get("error", "no take")).left(300), s.report.has("take"))
	if s.report.has("take"):
		var torch: Node3D = s.content.find_child("torch", true, false); var flame: Node3D = s.content.find_child("flame", true, false); ok("stage", "the torch and its flame are there", torch != null and flame != null and s.content.find_child("crate", true, false) != null)
		if torch != null and flame != null:
			var bones := Player.find_skeleton(s.figure); var hand := bones.find_bone("LeftHand"); var rows := []
			for f: int in [0, 80, 130, 190, 260]: s.clay_apply(f); rows.append([place(torch).origin, at(bones, hand), place(torch).affine_inverse() * place(flame)])
			seen("stage", "p", (rows[0][0] as Vector3).distance_to(Vector3(0.28, 0.86, 1.78)), 1e-6, "the torch in its bracket"); seen("stage", "p", (rows[1][0] as Vector3).distance_to(rows[0][0]), 1e-6, "the torch before it is taken"); ok("stage", "carried off", (rows[4][0] as Vector3).distance_to(rows[0][0]) > 0.8)
			for r: Array in rows.slice(2): seen("stage", "v", absf((r[0] as Vector3).distance_to(r[1]) - (rows[2][0] as Vector3).distance_to(rows[2][1])), 0.03, "the torch away from the hand")
			for r: Array in rows: seen("stage", "p", ((r[2] as Transform3D).origin).distance_to((rows[0][2] as Transform3D).origin), 1e-5, "the flame away from its stick")
	ok("stage", "a stage that stands says it could not start: " + s.clay_error(), s.clay_error() == ""); s.free()
	# what cannot start says so, and a command that draws it can stop
	for bad: Array in [["spec_file", "res://no_such_file.json"], ["figure_look", "nobody"]]:
		var e: Node3D = load("res://demo/motion3_demo.tscn").instantiate(); e.autoplay = false; e.apply_look = false; e.set(bad[0], bad[1]); root.add_child(e); await process_frame
		ok("stage", "%s = %s: %s" % [bad[0], bad[1], e.clay_error()], (e.clay_error() != "") == (bad[0] == "spec_file")); e.free()
	# a request with somebody else in it: they stand where it has them, at its frame of their own take
	var idle := {"schema": SCHEMA, "fps": 24, "frames": 24, "use": [{"skill": "standIdle", "f0": 0, "args": {"at": [0, 0], "heading": 0}}]}; var hers := "user://m3_anna_%d.take" % OS.get_process_id(); var ask := "user://m3_two_%d.json" % OS.get_process_id()
	Motion3.save_take(hers, Motion3.compile({"spec": idle, "size": 0.9}).take); var f := FileAccess.open(ask, FileAccess.WRITE); f.store_string(JSON.stringify({"spec": idle, "people": [{"id": "anna", "take": hers, "position": [1.2, 0, 0.5], "yaw": 180}, {"id": "nobody", "take": "user://none.take"}, 7]})); f.close()
	var two: Node3D = load("res://addons/godot_clay/motion3/motion_stage.tscn").instantiate(); two.spec_file = ask; two.autoplay = false; two.apply_look = false; root.add_child(two); await process_frame
	ok("stage", "two people: %s, %d others" % [two.clay_error(), two.others.size()], two.clay_error() == "" and two.others.size() == 1)
	if two.others.size() == 1:
		two.clay_apply(12); var b: Skeleton3D = two.others[0].bones; var mine := Player.find_skeleton(two.figure); var h := at(b, b.find_bone("Hips")); var m := at(mine, mine.find_bone("Hips"))
		seen("stage", "p", Vector2(h.x - 1.2, h.z - 0.5).length(), 0.1, "the other one's hips over where the request puts them"); seen("stage", "v", absf(h.y / m.y - 0.9), 0.02, "the other one, made at 0.9 of the size, is as tall as that")
	two.free(); for p: String in [hers, ask]: DirAccess.remove_absolute(p)

func broken() -> void:
	var empty := Node3D.new(); ok("broken", "a figure without bones", Player.import_character(empty, "x").has("error")); var player := Player.new(); ok("broken", "no take", player.setup({}, empty) != ""); player.apply(3); player.apply(NAN)
	for bad: Variant in [null, 5, "walk", [], {}, {"spec": null}, {"spec": {}}, {"spec": {"frames": 0}}, {"spec": {"frames": 24, "keys": "none"}}, {"spec": {"frames": 24, "keys": [null, {"f": "a"}, {"f": 3, "set": 5}]}}, {"spec": {"frames": 24, "keys": [{"f": 0, "set": {"rooot": [0, 1, 0]}}]}}, {"spec": {"frames": 24, "keys": [{"f": 0, "set": {"root": [0, NAN, 0]}}]}}]:
		var r := Motion3.compile(Motion3.request_of(bad)); ok("broken", "%s was taken" % str(bad).left(80), r.has("error") and str(r.error).length() > 10)
	for bad: Dictionary in [{"model": "nobody"}, {"size": 0}, {"size": "big"}, {"size": NAN}, {"size": -1}]: ok("broken", "%s was taken" % [bad], Motion3.compile({"spec": {"schema": SCHEMA, "fps": 24, "frames": 2, "keys": []}}.merged(bad)).has("error"))
	# a take of one frame, and frames asked for beyond either end
	var one := Motion3.compile({"spec": {"schema": SCHEMA, "fps": 24, "frames": 1, "keys": []}}); ok("broken", "one frame: %s" % str(one.get("error", "")).left(200), not one.has("error"))
	if not one.has("error"): var f := RigModel.build(); ok("broken", "one frame plays", player.setup(one.take, f) == ""); for x: float in [-5.0, 0.0, 99.0]: player.apply(x)
	empty.free()

func _initialize() -> void:
	var ref: Dictionary = load_json(arg("ref"))
	for c: Dictionary in share(ref.takes): sizes(c)
	if arg("part") == "" or arg("part").begins_with("1/"):
		for c: Dictionary in ref.scenes:
			var got := Scene.from_records(c.list); var want := Scene.from_json(c.scene); ok("scenes", c.name, true)
			same("scenes", c.name + " bodies", got.objects.keys(), c.scene.objects.keys()); same("scenes", c.name + " others", got.others, c.scene.others); same("scenes", c.name + " groups", got.groups.keys(), c.scene.groups.keys())
			for id: String in want.objects:
				var a: Dictionary = got.objects[id]; var b: Dictionary = want.objects[id]
				for k: String in ["pos64", "half64", "rot64"]: same("scenes", "%s %s %s" % [c.name, id, k], Array(a[k]), Array(b[k]))
				for k: String in ["name", "renderer", "ancestors", "thin", "disc", "glow", "grasp"]: same("scenes", "%s %s %s" % [c.name, id, k], a.get(k), b.get(k))
			for id: String in want.groups: same("scenes", "%s %s" % [c.name, id], [Array(got.groups[id].pos64), Array(got.groups[id].rot64), got.groups[id].children, got.groups[id].ancestors], [Array(want.groups[id].pos64), Array(want.groups[id].rot64), want.groups[id].children, want.groups[id].ancestors])
		for model: String in ["x-bot-tpose", "y-bot-tpose"]: for unit: float in [1.0, 0.01]: stranger(unit, model)
		people(ref.people); broken(); await stage()
	done("m3 player")
