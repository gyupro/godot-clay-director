extends SceneTree
## tests/edit/test_edit_notes.gd — verifies Item 6 error spot marking & annotations (frame, joint, viewpoint, target ID).
## License: AGPL-3.0-or-later (godot_clay).

const Session := preload("res://addons/godot_clay/edit/edit_session.gd")
const Notes := preload("res://addons/godot_clay/edit/edit_notes.gd")
const Pick := preload("res://addons/godot_clay/edit/edit_pick.gd")

var fails := 0


func check(ok: bool, msg: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: %s" % msg)


func _init() -> void:
	var dir := "user://test_edit_notes_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(dir)
	var scene_path := ProjectSettings.globalize_path(dir.path_join("scene.json"))
	var doc := {
		"objects": [
			{"id": "floor", "renderer": "plane", "x": 0.0, "y": 0.0, "z": 0.0, "footprint": {"width": 10.0, "depth": 10.0}},
			{
				"id": "clay_mug",
				"renderer": "sculpt",
				"x": -1.4, "y": 0.0, "z": 0.0, "height": 0.4,
				"footprint": {"width": 0.4, "depth": 0.4},
				"recipe": {
					"parts": [
						{"id": "cup_body", "shape": "cylinder", "size": [0.32, 0.36, 0.32], "position": [0.0, 0.18, 0.0]},
						{"id": "mug_handle", "shape": "torus", "size": [0.24, 0.24, 0.05], "position": [-0.24, 0.20, 0.0]},
					],
				},
			},
		],
		"stage": {
			"characters": [
				{"id": "hero", "model": "x-bot-tpose", "x": 0.0, "y": 0.0, "z": 0.0, "rot": 0.0, "body": 1.0},
			],
		},
		"take": {"fps": 24, "frameCount": 120},
	}
	var f := FileAccess.open(scene_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc, "  ") + "\n")
	f.close()

	var s := Session.new()
	s.open(scene_path)
	s.frame = 24

	# 1. Front camera marking hero's outstretched LeftHand (+0.713, 1.441, -0.055)
	var cam_front := {"pos": [0.0, 1.35, 3.8], "look_at": [0.0, 1.1, 0.0], "fov": 40.0, "aspect": 16.0 / 9.0}
	var lh_uv: Vector2 = Pick.project_point(Vector3(0.713, 1.441, -0.055), cam_front).uv
	var r1 := Notes.add_mark(s, lh_uv, 0.05, "왼손 손목 꺾임 오류", cam_front)
	check(bool(r1.get("ok", false)), "add_mark on LeftHand succeeds")
	var a1: Dictionary = r1.get("annotation", {})
	check(int(a1.get("frame", -1)) == 24, "annotation captures frame 24")
	check(str(a1.get("target_id", "")) == "hero", "annotation links target_id 'hero'")
	check(str(a1.get("target_kind", "")) == "character", "annotation links target_kind 'character'")
	check(a1.get("joint") is Dictionary and str(a1.joint.get("name", "")) == "LeftHand", "annotation resolves LeftHand joint")
	check(str((a1.get("view", {}) as Dictionary).get("side", "")) == "front", "front camera resolves side == 'front'")

	# 2. Right-side camera (-X is anatomical right of character facing +Z) marking Head at frame 48
	s.frame = 48
	var cam_right := {"pos": [-3.6, 1.55, 0.0], "look_at": [0.0, 1.3, 0.0], "fov": 38.0, "aspect": 16.0 / 9.0}
	var head_uv: Vector2 = Pick.project_point(Vector3(0.0, 1.599, -0.015), cam_right).uv
	var r2 := Notes.add_mark(s, head_uv, 0.04, "측면 시선 각도 어색함", cam_right)
	var a2: Dictionary = r2.get("annotation", {})
	check(int(a2.get("frame", -1)) == 48, "second annotation captures frame 48")
	check(a2.get("joint") is Dictionary and str(a2.joint.get("name", "")) == "Head", "second annotation resolves Head joint")
	check(str((a2.get("view", {}) as Dictionary).get("side", "")) == "right", "right camera resolves side == 'right'")

	# 3. Sculpt object part resolution (mug_handle vs cup_body)
	var handle_uv: Vector2 = Pick.project_point(Vector3(-1.64, 0.20, 0.0), cam_front).uv
	var r3 := Notes.add_mark(s, handle_uv, 0.04, "머그잔 손잡이 두께 부족", cam_front)
	var a3: Dictionary = r3.get("annotation", {})
	check(str(a3.get("target_id", "")) == "clay_mug", "sculpt mark links target_id 'clay_mug'")
	check(str(a3.get("part", "")) == "mug_handle", "sculpt mark resolves part 'mug_handle'")

	# 4. Restart recovery & filtering & resolution
	var s2 := Session.new()
	s2.open(scene_path)
	check(s2.annotations.size() == 3, "all 3 annotations persist across session restart")
	var by_joint := Notes.list_notes(s2, {"target_id": "hero", "joint": "LeftHand"})
	check(int(by_joint.get("count", 0)) == 1, "list_notes filters by target_id and joint")
	var res := Notes.resolve_note(s2, "note-1", "wrist curve smoothed")
	check(bool(res.get("ok", false)) and str(res.annotation.get("status", "")) == "resolved", "resolve_note marks status resolved")
	var open_only := Notes.list_notes(s2, {"status": "open"})
	check(int(open_only.get("count", 0)) == 2, "2 open annotations remain after resolving note-1")

	if fails == 0:
		print("PASS test_edit_notes (14 checks)")
	quit(1 if fails > 0 else 0)
