extends SceneTree
## Live-editor headless scene construction and external reloading; window/GPU input remains a manual test.
## License: AGPL-3.0-or-later (godot_clay).
const Editor := preload("res://addons/godot_clay/edit/live_editor.tscn")

var checks := 0
var fails := 0


func chk(value: bool, label: String) -> void:
	checks += 1
	if not value: fails += 1; printerr("[edit_live] FAIL ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "user://test_edit_live_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := ProjectSettings.globalize_path(folder.path_join("scene.json"))
	var scene := {"objects": [{"id": "crate", "renderer": "cube", "x": 0.0, "y": 0.0, "z": 0.0}],
		"stage": {"characters": [{"id": "hero", "model": "x-bot-tpose", "x": -2.0, "y": 0.0, "z": 0.0}]}}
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
	editor.queue_free()
	await process_frame
	print("[edit_live] DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails else 0)
