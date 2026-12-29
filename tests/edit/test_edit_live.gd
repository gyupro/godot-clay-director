extends SceneTree
## Live-editor headless scene construction and external reloading; window/GPU input remains a manual test.
## License: AGPL-3.0-or-later (godot_clay).
const Editor := preload("res://addons/godot_clay/edit/live_editor.tscn")
const Notes := preload("res://addons/godot_clay/edit/edit_notes.gd")
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")

var checks := 0
var fails := 0


func chk(value: bool, label: String) -> void:
	checks += 1
	if not value: fails += 1; printerr("[edit_live] FAIL ", label)


func _initialize() -> void:
	call_deferred("_run")


## Two frames: the T-pose, then the left arm turned down.
func _take() -> Dictionary:
	var bones := RigModel.skeleton_node(Rigs.skeleton_for("x-bot-tpose")); var names := []; var rot := []; var hips := []
	for f in 2:
		for i in bones.get_bone_count():
			var rest := bones.get_bone_rest(i); var q := rest.basis.get_rotation_quaternion(); var n := bones.get_bone_name(i)
			if f == 0: names.append(n)
			if f == 1 and n == "LeftArm": q *= Quaternion(Vector3.RIGHT, 1.0)
			rot.append_array([q.x, q.y, q.z, q.w])
			if n == "Hips": hips.append_array([rest.origin.x, rest.origin.y, rest.origin.z])
	bones.free()
	return {"schema": "cozyclay.take.v3", "fps": 24, "frameCount": 2, "rig": "x-bot-tpose", "bones": names, "rot": rot, "hips": hips, "objects": {},
		"placement": {"position": [0.0, 0.0, 0.0], "yaw": 0.0}}


func _hand(editor: Control) -> Vector3:
	var figure: Node3D = editor.built.characters.hero; var bones: Skeleton3D = figure.get_node("Skeleton")
	return figure.transform * bones.get_bone_global_pose(bones.find_bone("LeftHand")).origin


func _run() -> void:
	var folder := "user://test_edit_live_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := ProjectSettings.globalize_path(folder.path_join("scene.json"))
	var scene := {"objects": [{"id": "crate", "renderer": "cube", "x": 0.0, "y": 0.0, "z": 0.0}],
		"stage": {"characters": [{"id": "hero", "model": "x-bot-tpose", "x": -2.0, "y": 0.0, "z": 0.0, "rot": 30.0, "body": 1.2, "take": _take()}]}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(scene)); file.close()
	var editor := Editor.instantiate()
	editor.args["scene"] = path
	root.add_child(editor)
	for _i in 5: await process_frame
	chk(not editor.session.watcher.opened.is_empty(), "live session opened")
	chk(editor.built.get("nodes", {}).has("crate"), "live stage built")
	chk(editor.built.get("characters", {}).has("hero"), "character node built")
	editor.session.select("crate")
	editor._on_prompt_submitted("make it bigger")
	chk(absf(float(editor.session.find_target("crate").record.scaleX) - 1.35) < 1e-3, "local prompt updates live selection")
	scene = JSON.parse_string(FileAccess.get_file_as_string(path))
	scene.objects.append({"id": "door", "renderer": "cube", "x": 3.0, "y": 0.0, "z": 0.0})
	file = FileAccess.open(path, FileAccess.WRITE); file.store_string(JSON.stringify(scene)); file.close()
	for _i in 20: await process_frame
	chk(editor.built.get("nodes", {}).has("door"), "external edit reflected in live stage")
	chk(editor.session.selected_id == "crate", "selection kept")
	# the figure moves as its take says, and a mark reads the joint where it is drawn
	var hands := []
	for f in 2:
		editor._apply_frame(f); hands.append(_hand(editor))
		var joints := Notes.character_joints(editor.session.find_target("hero").record, f, editor.camera_dict())
		var said: Vector3 = joints.filter(func(j: Dictionary) -> bool: return j.name == "LeftHand")[0].world
		chk(said.distance_to(hands[f]) < 0.002, "hand of a note and of the picture on frame %d: %s %s" % [f, said, hands[f]])
	chk((hands[0] as Vector3).distance_to(hands[1]) > 0.1, "the arm moves with the frame")
	# a click that moves nothing writes nothing
	editor.size = Vector2(1280, 720); editor._layout(); editor._set_mode("move")
	var uv: Vector2 = editor.cam.unproject_position(Vector3(0, 0.3, 0)) / Vector2(editor.vp.size)
	var before := FileAccess.get_file_as_string(path); var steps: int = editor.session.undo_stack.size()
	editor._on_left_press(uv, false); editor._on_left_release(uv)
	chk(editor.session.selected_id == "crate" and FileAccess.get_file_as_string(path) == before and editor.session.undo_stack.size() == steps, "a click alone saves nothing")
	# dragging places the same nodes, it does not build the stage anew
	var node: Node3D = editor.built.nodes.crate
	editor._on_left_press(uv, false); editor._on_left_drag(uv + Vector2(0.1, 0.0))
	chk(editor.built.nodes.crate == node and absf(node.position.x) > 0.1, "a drag moves the thing that stands there")
	# the file changes during the drag: refused, said, and drawn where the file has it
	scene = JSON.parse_string(before); scene.note = "outside"
	file = FileAccess.open(path, FileAccess.WRITE); file.store_string(JSON.stringify(scene)); file.close()
	editor._on_left_release(uv + Vector2(0.1, 0.0))
	chk(absf((editor.built.nodes.crate as Node3D).position.x) < 1e-4 and editor.ui.lbl_error.text.begins_with("Not saved"), "a refused drag goes back and says so")
	editor._on_left_press(uv, false); editor._on_left_drag(uv + Vector2(0.1, 0.0)); editor._on_left_release(uv + Vector2(0.1, 0.0))
	chk(absf(float(editor.session.find_target("crate").record.x)) > 0.1 and editor.session.undo_stack.size() == steps + 1, "a real drag is saved with one undo step")
	editor.queue_free()
	await process_frame
	print("[edit_live] DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails else 0)
