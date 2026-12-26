extends SceneTree
## tests/test_rig.gd — the engine and its scene bridge without a window (headless, no GPU):
##   godot --headless --path . -s res://tests/test_rig.gd -- tmp=<empty folder for scratch files>
##   1. golden      the decoupled engine gives the same framings as godot_cartoon's original (tests/golden), bit for bit
##   2. random      random access == film order (a fresh rig asked backwards)
##   3. subjects    every form subject_fn may answer in
##   4. recorded    clay_stage.gd on a scene that only has clay_apply(): subjects recorded from nodes
##   5. animation   clay_stage.gd on a scene with nothing but an AnimationPlayer
##   6. frames      the CLI's frame specs
##   7. files       cam_io.gd: new file, bare array, object with other members (bytes outside "camera" unchanged)
## Exit code 0 = all passed.  License: AGPL-3.0-or-later (godot_clay).

const M := preload("res://addons/godot_clay/cam_math.gd")
const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")
const ClayStage := preload("res://addons/godot_clay/clay_stage.gd")
const IO := preload("res://addons/godot_clay/cam_io.gd")
const Cli := preload("res://addons/godot_clay/cli/clay_cli.gd")

var fails := 0


func chk(cond: bool, msg: String) -> void:
	print("[rig] %s %s" % ["ok  " if cond else "FAIL", msg])
	if not cond:
		fails += 1


# the stand-in cast of tests/golden/gen_golden_cartoon.gd (same numbers) ...
static func motion_state(who: String, f: float) -> Dictionary:
	if who == "walker":
		var d := minf(maxf(f - 12.0, 0.0) / 24.0 * 1.3, 9.5)
		var x := 10.0 + minf(d, 5.0)
		var z := -2.0 - maxf(d - 5.0, 0.0)
		return {"pos": Vector3(x, 0.02 * sin(f * 0.7), z), "yaw": PI * 0.5 if d < 5.0 else PI, "lean": 0.1 * sin(f * 0.05), "hips_y": -0.03 * absf(sin(f * 0.35))}
	return {"pos": Vector3(12.5 + 0.3 * sin(f * 0.02), 0.0, -4.0), "yaw": 0.4 * sin(f / 37.0), "lean": 0.0}


# ... and what godot_cartoon's main.gd side made of it (the adapter a godot_cartoon port would use as subject_fn)
static func cartoon_subject(id: String, f: int) -> Variant:
	if id != "walker" and id != "sitter":
		return null
	var s := motion_state(id, float(f))
	var p: Vector3 = s.pos
	var lean := 0.35 * float(s.get("lean", 0.0))
	var yaw := float(s.yaw)
	return {"x": float(p.x), "y": float(p.y), "z": float(p.z), "yaw": yaw,
		"ex": float(p.x) + sin(yaw) * lean, "ey": float(p.y) + 1.52 + float(s.get("hips_y", 0.0)), "ez": float(p.z) + cos(yaw) * lean}


static func flat(fr: Variant) -> Variant:
	return null if fr == null else [fr.x, fr.y, fr.z, fr.yaw, fr.pitch, float(fr.get("roll", 0.0)), fr.mm]


func _initialize() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame                                       # the root is in the tree from here on
	_golden()
	_subjects()
	_recorded()
	_animation()
	_frames()
	if a.has("tmp"):
		_files(str(a["tmp"]))
	print("[rig] DONE fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _golden() -> void:
	var g: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/golden/rig_golden.json"))
	var rig := ClayRig.new()
	var sheet: Dictionary = JSON.parse_string(g.sheet_json)
	rig.load_data(sheet)
	rig.subject_fn = cartoon_subject
	var first := int(g.first)
	var n := 0
	var nulls := 0
	var bad := 0
	var worst := 0.0
	var got_all := []
	for k in g.frames.size():
		var want: Variant = null if g.frames[k] == "" else Array(str(g.frames[k]).hex_decode().to_float64_array())
		var got: Variant = flat(rig.framing_at(first + k))
		got_all.append(got)
		if want == null or got == null:
			nulls += 1 if want == null else 0
			if (want == null) != (got == null):
				bad += 1
			continue
		for c in 7:
			n += 1
			var d := absf(float(want[c]) - float(got[c]))
			worst = maxf(worst, d)
			if d != 0.0:
				bad += 1
	chk(bad == 0, "golden: %d frames (%d without a block), %d values against godot_cartoon's engine: %d differ (exact bits), max abs diff %s" % [g.frames.size(), nulls, n, bad, str(worst)])
	chk(rig.errors.size() == int(g.errors) and rig.errors.size() == 1, "golden: the unusable block is reported (%s)" % str(rig.errors))
	# random access: a fresh rig asked backwards gives the same numbers
	var rig2 := ClayRig.new()
	rig2.load_data(JSON.parse_string(g.sheet_json))
	rig2.subject_fn = cartoon_subject
	var diff := 0
	for k in range(g.frames.size() - 1, -1, -1):
		if flat(rig2.framing_at(first + k)) != got_all[k]:
			diff += 1
	chk(diff == 0, "random: %d frames asked backwards on a fresh rig, %d differ from film order" % [g.frames.size(), diff])
	# without a host: subjects that only exist as "cast" positions in the file still work
	var rig3 := ClayRig.new()
	rig3.load_data(JSON.parse_string(g.sheet_json))
	chk(rig3.framing_at(260) != null and rig3.framing_at(180) != null and rig3.cast_at("statue", 0).ey == 0.4 + ClayRig.EYE_HEIGHT, "file-only cast: follow on a \"cast\" position works with no subject_fn")


func _subjects() -> void:
	var want := {"x": 1.0, "y": 0.5, "z": -2.0, "yaw": 0.25, "ex": 1.0, "ey": 0.5 + ClayRig.EYE_HEIGHT, "ez": -2.0}
	var n := Node3D.new()
	root.add_child(n)
	n.position = Vector3(1.0, 0.5, -2.0)
	n.rotation = Vector3(0.0, 0.25, 0.0)
	var forms := {
		"floats": {"x": 1.0, "y": 0.5, "z": -2.0, "yaw": 0.25},
		"pos Vector3": {"pos": Vector3(1.0, 0.5, -2.0), "yaw": 0.25},
		"pos array + eye_height": {"pos": [1.0, 0.5, -2.0], "yaw": 0.25, "eye_height": ClayRig.EYE_HEIGHT},
		"pos + eye": {"pos": [1.0, 0.5, -2.0], "yaw": 0.25, "eye": Vector3(1.0, 0.5 + ClayRig.EYE_HEIGHT, -2.0)},
		"Node3D": n}
	var bad := []
	for k in forms:
		var got: Variant = ClayRig.normalize_subject(forms[k])
		for c in want:
			if got == null or absf(float(got[c]) - float(want[c])) > 1e-6:
				bad.append(k)
				break
	var v: Variant = ClayRig.normalize_subject(Vector3(1.0, 0.5, -2.0))
	chk(bad.is_empty() and v != null and v.x == 1.0 and v.yaw == 0.0 and ClayRig.normalize_subject(null) == null and ClayRig.normalize_subject("x") == null,
		"subjects: %d answer forms give the same subject %s" % [forms.size() + 1, str(bad)])
	n.free()
	var rig := ClayRig.new()
	rig.load_data([{"from": 0, "to": 10, "mode": "follow", "who": "ghost"}, {"from": 10, "to": 20, "mode": "rail", "path": [[0, 0]]}, {"from": 20, "to": 30, "mode": "spin"},
		{"from": 30, "to": 40, "keys": [{"f": 30, "pos": [0, 1, 0], "aim": "ghost"}]}, {"from": 50, "to": 40, "keys": []}])
	var none := 0
	for f in [0, 15, 25, 35, 45]:
		none += 1 if rig.framing_at(f) == null else 0
	for i in rig.blocks.size():
		rig.prepared(i)
	chk(none == 5 and rig.errors.size() == 5, "errors: 5 broken blocks give no framing and 5 messages (%d, %d)" % [none, rig.errors.size()])


func _recorded() -> void:
	var sc := GDScript.new()
	sc.source_code = "extends Node3D\nvar posed := -1\nfunc clay_frame_range() -> Array:\n\treturn [0, 100]\nfunc clay_apply(f: int) -> void:\n\tposed = f\n\t$mover.position = Vector3(0.05 * f, 0.0, -2.0 + 0.01 * f)\n\t$mover.rotation = Vector3(0.0, 0.5, 0.0)\n"
	sc.reload()
	var scene := Node3D.new()
	var mover := Node3D.new()
	mover.name = "mover"
	scene.add_child(mover)
	scene.set_script(sc)
	root.add_child(scene)
	var stage := ClayStage.new()
	stage.setup(scene)
	var blocks := [{"from": 10, "to": 90, "mode": "follow", "who": "mover", "distance": 2.0, "mm": 40},
		{"from": 90, "to": 100, "keys": [{"f": 90, "pos": [0, 1.5, 3], "aim": "mover", "mm": 35}, {"f": 99, "pos": [1, 1.5, 3], "aim": "mover", "mm": 50}]}]
	var rig := ClayRig.new()
	rig.load_data(blocks.duplicate(true))
	stage.bind(rig)
	stage.apply(42)
	var ref := ClayRig.new()
	ref.load_data(blocks.duplicate(true))
	ref.subject_fn = func(id: String, f: int) -> Variant:
		return {"pos": [0.05 * f, 0.0, -2.0 + 0.01 * f], "yaw": 0.5} if id == "mover" else null
	var worst := 0.0
	for f in range(10, 100):
		var p: Array = flat(rig.framing_at(f))
		var q: Array = flat(ref.framing_at(f))
		for c in 7:
			worst = maxf(worst, absf(float(p[c]) - float(q[c])))
	chk(worst < 2e-5, "recorded: a Node3D subject read through clay_apply() == the same path as a function, max abs diff %s (32 bit nodes)" % str(worst))
	chk(int(scene.posed) == 42 and stage.cur == 42, "recorded: after recording, the scene is posed at the frame that was showing (%d)" % int(scene.posed))
	chk(stage.made_camera and stage.cam != null and stage.has_range and stage.last == 100 and scene.has_meta("clay_driven"), "recorded: a scene without a camera gets one; range from clay_frame_range()")
	stage.cam.position = Vector3(9, 9, 9)
	stage.apply(5)
	chk(stage.cam.position.is_equal_approx(Vector3(0.0, 1.6, 5.0)), "recorded: apply() puts the camera back where the scene had it")
	scene.free()


func _animation() -> void:
	var scene := Node3D.new()
	var npc := Node3D.new()
	npc.name = "npc"
	scene.add_child(npc)
	var eye := Node3D.new()
	eye.name = "ClayEye"
	eye.position = Vector3(0.0, 1.2, 0.1)
	npc.add_child(eye)
	var an := Animation.new()
	an.length = 4.0
	var tr := an.add_track(Animation.TYPE_POSITION_3D)
	an.track_set_path(tr, NodePath("npc"))
	an.position_track_insert_key(tr, 0.0, Vector3(0, 0, 0))
	an.position_track_insert_key(tr, 4.0, Vector3(8, 0, 0))
	var lib := AnimationLibrary.new()
	lib.add_animation("walk", an)
	var ap := AnimationPlayer.new()
	scene.add_child(ap)
	ap.add_animation_library("", lib)
	root.add_child(scene)
	var stage := ClayStage.new()
	stage.setup(scene, {"anim": "walk"})
	var s: Variant = stage.subject_at("npc", 48)
	chk(stage.last == 96 and s != null and absf(float(s.x) - 4.0) < 1e-4 and absf(float(s.ey) - 1.2) < 1e-5, "animation: AnimationPlayer scene, npc at f48 = x %s (4.0), eyes from the ClayEye child" % (str(s.x) if s != null else "null"))
	stage.apply(24)
	chk(absf(npc.position.x - 2.0) < 1e-4, "animation: apply(24) seeks the animation (x %s)" % str(npc.position.x))
	chk(stage.subject_at("nobody", 0) == null, "animation: an unknown node name is no subject")
	scene.free()


func _frames() -> void:
	var rig := ClayRig.new()
	rig.load_data([{"from": 0, "to": 96, "keys": [{"f": 0}, {"f": 40}, {"f": 95}]}, {"from": 96, "to": 168, "mode": "follow"}])
	var got := [Cli.parse_frames("3,1,2,2", rig, 0, 200), Cli.parse_frames("0..10:5,20", rig, 0, 200), Cli.parse_frames("blocks", rig, 0, 200),
		Cli.parse_frames("keys", rig, 0, 200), Cli.parse_frames("all", rig, 5, 8), Cli.parse_frames("x", rig, 0, 200)]
	var want := [[1, 2, 3], [0, 5, 10, 20], [0, 47, 95, 96, 131, 167], [0, 40, 95, 96, 167], [5, 6, 7, 8], []]
	chk(got == want, "frames: the CLI's frame specs (%s)" % str(got))


func _files(tmp: String) -> void:
	DirAccess.make_dir_recursive_absolute(tmp)
	var blocks := [
		{"from": 10, "to": 60, "mode": "keys", "anchor": "hero", "interp": "flow", "keys": [{"f": 10, "pos": [40, 1.6, 1.75], "yaw": 0, "pitch": -1.5, "mm": 28}, {"f": 59, "pos": [40.18, 1.52, 0.9], "aim": "hero", "mm": 50, "roll": 3.25}]},
		{"from": 60, "to": 90, "mode": "rail", "path": [[0.3, 1.4, -8.1], [1.2, 1.45, -6.6]], "aim": {"ids": ["hero", "walker"], "dy": -0.1}, "shake": 0.8, "note": "한글 \"따옴표\" 메모"}]
	# a new file
	var p1 := tmp.path_join("new.json")
	var r1: Dictionary = IO.save(p1, blocks)
	var j1: Variant = JSON.parse_string(FileAccess.get_file_as_string(p1))
	chk(r1.ok and j1 is Dictionary and j1.camera.size() == 2 and str(j1.camera[1].note) == "한글 \"따옴표\" 메모", "files: a new file is created as { \"camera\": [...] }")
	# a bare array
	var p2 := tmp.path_join("array.json")
	var f2 := FileAccess.open(p2, FileAccess.WRITE)
	f2.store_string("[]\n")
	f2.close()
	var r2: Dictionary = IO.save(p2, blocks)
	var j2: Variant = JSON.parse_string(FileAccess.get_file_as_string(p2))
	chk(r2.ok and j2 is Array and j2.size() == 2 and FileAccess.get_file_as_string(p2 + ".bak") == "[]\n", "files: a bare array file stays a bare array; .bak keeps the old one")
	# an object with other members: add, add again, remove = the original bytes
	var p3 := tmp.path_join("sheet.json")
	var orig := "{\r\n  \"scene\": \"s01\", \"frames\": [1199, 1478],\r\n  \"note\": \"쉼표, 중괄호 } 와 \\\"따옴표\\\"\",\r\n  \"cast\": {\"hero\": {\"pos\": [40, 0, 0]}}\r\n}\r\n"
	var f3 := FileAccess.open(p3, FileAccess.WRITE)
	f3.store_string(orig)
	f3.close()
	var ok := true
	ok = ok and IO.save(p3, blocks).ok
	var once := FileAccess.get_file_as_string(p3)
	ok = ok and IO.save(p3, blocks).ok
	var twice := FileAccess.get_file_as_string(p3)
	ok = ok and IO.save(p3, []).ok
	var back := FileAccess.get_file_as_string(p3)
	chk(ok and once == twice and once.begins_with(orig.substr(0, orig.length() - 5)) and once.contains("[1199, 1478]") and back == orig and FileAccess.get_file_as_string(p3 + ".bak_camtool0") == orig,
		"files: object file: add, add again (same bytes), remove (the original %d bytes); nothing outside \"camera\" changes" % orig.length())
	var rig := ClayRig.new()
	chk(rig.load_file(p1) and rig.blocks.size() == 2 and int(rig.blocks[0].keys[1].f) == 59, "files: what the tool saves, the engine loads")
