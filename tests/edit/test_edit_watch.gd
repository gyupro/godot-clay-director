extends SceneTree
## Headless regression checks for addons/godot_clay/edit/edit_watch.gd (Item 3: live scene reload & corrupt-write resilience).
## License: AGPL-3.0-or-later (godot_clay).

const Watch := preload("res://addons/godot_clay/edit/edit_watch.gd")

var fails := 0
var checks := 0


func chk(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("[edit_watch] FAIL ", msg)


func _init() -> void:
	var dir := ProjectSettings.globalize_path("user://test_edit_watch")
	DirAccess.make_dir_recursive_absolute(dir)
	var scene_file := dir.path_join("live_scene.json")
	var f := FileAccess.open(scene_file, FileAccess.WRITE)
	f.store_string('{"objects":[{"id":"crate","name":"Crate","renderer":"cube","x":1.0,"y":0.0,"z":2.0}],"stage":{}}\n')
	f.close()

	var w := Watch.new()
	var r0 := w.open(scene_file)
	chk(bool(r0.get("ok", false)), "initial open succeeds")
	chk(w.opened.scene.objects.size() == 1, "initial scene has 1 object")
	var rev0 := w.revision

	var p0 := w.poll(false)
	chk(not bool(p0.get("changed", true)) and bool(p0.get("ok", false)), "unchanged file does not trigger reload")

	# External edit adds a second object and moves crate
	var f2 := FileAccess.open(scene_file, FileAccess.WRITE)
	var two_objs := '{"objects":[{"id":"crate","name":"Crate","renderer":"cube","x":3.5,"y":0.0,"z":2.0},'
	two_objs += '{"id":"lamp1","name":"Lamp","renderer":"point-light","x":0,"y":2,"z":0}],"stage":{}}\n'
	f2.store_string(two_objs)
	f2.close()
	var p1 := w.poll(false)
	chk(bool(p1.get("changed", false)) and bool(p1.get("ok", false)), "external valid edit triggers immediate reload")
	chk(w.revision != rev0 and w.reload_count == 2, "revision hash and reload count advance")
	chk(w.opened.scene.objects.size() == 2 and absf(float(w.opened.scene.objects[0].x) - 3.5) < 1e-4, "new objects and coordinates reflected immediately")

	# Half-written / corrupt JSON keeps the last valid scene alive
	var f3 := FileAccess.open(scene_file, FileAccess.WRITE)
	f3.store_string('{"objects": [broken_json')
	f3.close()
	var p2 := w.poll(false)
	chk(not bool(p2.get("ok", true)) and str(p2.get("error", "")) != "", "corrupt external write reports error")
	chk(w.opened.scene.objects.size() == 2, "last valid scene stays intact during corrupt write")

	# Next valid write recovers cleanly
	var f4 := FileAccess.open(scene_file, FileAccess.WRITE)
	f4.store_string('{"objects":[{"id":"crate","name":"Crate","renderer":"cube","x":-1.0,"y":0.0,"z":0.5}],"stage":{}}\n')
	f4.close()
	var p3 := w.poll(false)
	chk(bool(p3.get("ok", false)) and w.last_error == "", "valid write clears error and recovers")
	chk(w.opened.scene.objects.size() == 1 and absf(float(w.opened.scene.objects[0].x) + 1.0) < 1e-4, "recovered scene reflects latest state")

	DirAccess.remove_absolute(scene_file)
	print("[edit_watch] DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails > 0 else 0)
