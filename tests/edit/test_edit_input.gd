extends SceneTree
## Exercise input through the viewport, not by calling editor handlers directly.
const Editor := preload("res://addons/godot_clay/edit/live_editor.tscn")
var checks := 0
var fails := 0

func chk(v: bool, label: String) -> void:
	checks += 1
	if not v:
		fails += 1
		printerr("[edit_input] FAIL ", label)

func _initialize() -> void:
	call_deferred("_run")

func click(pos: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)

func key(code: Key, ctrl := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		event.ctrl_pressed = ctrl
		root.push_input(event, true)

func _run() -> void:
	var folder := "user://test_edit_input_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := ProjectSettings.globalize_path(folder.path_join("scene.json"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"objects":[{"id":"crate","renderer":"cube","x":0,"y":0,"z":0}],"stage":{}}))
	file.close()
	var editor := Editor.instantiate()
	editor.args["scene"] = path
	root.add_child(editor)
	for _i in 8: await process_frame
	editor.size = Vector2(1280, 720)
	editor._layout()
	var pic: Control = editor.ui.pic
	var ratio := Vector2(editor.vp.size)
	chk(absf(pic.size.x / pic.size.y - ratio.x / ratio.y) < 0.005, "picture geometry matches rendered viewport aspect")
	var pixel: Vector2 = editor.cam.unproject_position(Vector3(0, 0.5, 0))
	var pos := pic.position + (pixel / ratio) * pic.size
	click(pos)
	await process_frame
	chk(editor.session.selected_id == "crate", "viewport mouse input selects cube")
	key(KEY_R)
	chk(editor.session.tool_mode == "resize", "keyboard mode shortcut")
	var prompt: LineEdit = editor.ui.prompt_input
	click(prompt.get_global_rect().get_center())
	chk(prompt.has_focus(), "prompt receives focus through mouse input")
	prompt.text = "make it bigger"
	key(KEY_ENTER)
	await process_frame
	chk(absf(float(editor.session.find_target("crate").record.get("scaleX", 1.0)) - 1.35) < 0.001, "prompt submission changes selected cube")
	click(pos)
	await process_frame
	key(KEY_Z, true)
	await process_frame
	chk(absf(float(editor.session.find_target("crate").record.get("scaleX", 1.0)) - 1.0) < 0.001, "keyboard undo restores cube")
	key(KEY_Y, true)
	await process_frame
	chk(absf(float(editor.session.find_target("crate").record.get("scaleX", 1.0)) - 1.35) < 0.001, "keyboard redo restores edit")
	key(KEY_M)
	chk(editor.session.tool_mode == "mark", "mark shortcut")
	click(pos)
	await process_frame
	chk(editor.session.annotations.size() == 1, "viewport mouse input stores mark")
	editor.queue_free()
	await process_frame
	print("[edit_input] DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails else 0)
