extends SceneTree
## Headless regression checks for Item 4: click ray-picking, move/turn/resize, atomic auto-save, undo/redo, and restart recovery.
## License: AGPL-3.0-or-later (godot_clay).

const Session := preload("res://addons/godot_clay/edit/edit_session.gd")
const Pick := preload("res://addons/godot_clay/edit/edit_pick.gd")

var fails := 0
var checks := 0


func chk(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("[edit_session] FAIL ", msg)


func _init() -> void:
	var dir := ProjectSettings.globalize_path("user://test_edit_session")
	DirAccess.make_dir_recursive_absolute(dir)
	var scene_file := dir.path_join("shot_edit.json")
	var journal_file := dir.path_join("shot_edit.json.clay_edit.json")
	var initial := {
		"objects": [
			{"id": "crate", "name": "Crate", "renderer": "cube", "x": 0.0, "y": 0.0, "z": 0.0},
			{"id": "pillar", "name": "Pillar", "renderer": "cylinder", "x": 2.2, "y": 0.0, "z": 0.0},
		],
		"stage": {
			"characters": [
				{"id": "hero", "name": "Hero", "model": "x-bot-tpose", "x": -1.8, "y": 0.0, "z": 0.0, "rot": 0.0, "body": 1.0},
			],
		},
		"customMeta": "preserved_verbatim",
	}
	var f := FileAccess.open(scene_file, FileAccess.WRITE)
	f.store_string(JSON.stringify(initial, "  ") + "\n")
	f.close()
	if FileAccess.file_exists(journal_file):
		DirAccess.remove_absolute(journal_file)
	if FileAccess.file_exists(scene_file + ".bak"):
		DirAccess.remove_absolute(scene_file + ".bak")

	var s := Session.new()
	var st := s.open(scene_file, journal_file)
	chk(bool(st.get("ok", false)), "session opens scene")

	var cam := {"pos": [0.0, 1.4, 5.0], "look_at": [0.0, 0.5, 0.0], "fov": 35.0, "aspect": 16.0 / 9.0}
	var center_uv: Vector2 = Pick.project_point(Vector3(0.0, 0.5, 0.0), cam).uv
	var picked_obj := s.pick_at(center_uv, cam)
	chk(bool(picked_obj.get("hit", false)) and s.selected_id == "crate" and s.selected_kind == "object", "click picks center crate object")

	var hero_uv: Vector2 = Pick.project_point(Vector3(-1.8, 0.9, 0.0), cam).uv
	var picked_char := s.pick_at(hero_uv, cam)
	chk(bool(picked_char.get("hit", false)) and s.selected_id == "hero" and s.selected_kind == "character", "click picks character hero")

	# Re-select crate and apply move -> turn -> resize with auto-save
	s.select("crate")
	var m1 := s.transform_selected("move", {"x": 1.25, "y": 0.0, "z": -0.75})
	chk(bool(m1.get("ok", false)) and FileAccess.file_exists(scene_file + ".bak"), "move auto-saved and created .bak backup")
	var t1 := s.transform_selected("turn", {"rot": 45.0})
	chk(bool(t1.get("ok", false)) and absf(float(t1.target.rot) - 45.0) < 1e-3, "turn updated yaw to 45 deg")
	var z1 := s.transform_selected("resize", {"factor": 1.5})
	chk(bool(z1.get("ok", false)) and absf(float(z1.target.scaleX) - 1.5) < 1e-3, "resize scaled crate to 1.5x")

	var on_disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(scene_file))
	chk(on_disk is Dictionary and str(on_disk.get("customMeta", "")) == "preserved_verbatim", "auto-save preserves unrelated root fields")

	# Restart recovery: open a brand-new Session instance from disk
	var s2 := Session.new()
	s2.open(scene_file, journal_file)
	chk(s2.selected_id == "crate" and s2.undo_stack.size() == 3, "restarted session recovers selected_id and 3 undo steps")

	var u1 := s2.undo()
	chk(bool(u1.get("ok", false)) and absf(float(s2.find_target("crate").record.scaleX) - 1.0) < 1e-3, "post-restart undo reverts resize")
	var u2 := s2.undo()
	chk(bool(u2.get("ok", false)) and absf(float(s2.find_target("crate").record.rot)) < 1e-3, "second undo reverts turn")
	var r1 := s2.redo()
	chk(bool(r1.get("ok", false)) and absf(float(s2.find_target("crate").record.rot) - 45.0) < 1e-3, "redo restores 45 deg turn")

	# Save must not overwrite a newer external edit, or leave phantom edits in memory.
	var external: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(scene_file))
	external.customMeta = "external edit"
	var writer := FileAccess.open(scene_file, FileAccess.WRITE)
	writer.store_string(JSON.stringify(external)); writer.close()
	var refused := s2.transform_selected("move", {"x": 99.0})
	chk(not bool(refused.get("ok", true)) and refused.get("code") == "SAVE_FAILED", "stale save is refused")
	chk(JSON.parse_string(FileAccess.get_file_as_string(scene_file)) == external, "external scene remains intact")
	chk(absf(float(s2.find_target("crate").record.x) - 1.25) < 1e-3, "failed save reloads actual external scene")

	# What somebody else wrote after an edit stays when the edit is undone and made again.
	s2.select("crate"); s2.transform_selected("move", {"x": 4.0})
	s2.select("hero"); s2.transform_selected("move", {"x": -3.0})
	external = JSON.parse_string(FileAccess.get_file_as_string(scene_file))
	external.objects.append({"id": "lamp", "name": "Lamp", "renderer": "cube", "x": 7.0, "y": 0.0, "z": 0.0})
	external.objects[0].color = "#4a7bd9"; external.stage.characters[0].name = "Renamed"
	writer = FileAccess.open(scene_file, FileAccess.WRITE); writer.store_string(JSON.stringify(external)); writer.close()
	s2.poll_external()
	var back1 := s2.undo(); var hero: Dictionary = s2.find_target("hero").record
	chk(bool(back1.ok) and float(hero.x) == -1.8 and hero.name == "Renamed", "undo of a person keeps their new name")
	var back2 := s2.undo(); var crate: Dictionary = s2.find_target("crate").record
	chk(bool(back2.ok) and float(crate.x) == 1.25 and crate.color == "#4a7bd9", "undo of a thing keeps its new colour")
	chk(not s2.find_target("lamp").is_empty(), "undo keeps a thing added outside")
	var again := s2.redo()
	chk(bool(again.ok) and float(s2.find_target("crate").record.x) == 4.0 and not s2.find_target("lamp").is_empty(), "redo keeps it too")
	external = JSON.parse_string(FileAccess.get_file_as_string(scene_file)); external.objects[0].x = 9.0
	writer = FileAccess.open(scene_file, FileAccess.WRITE); writer.store_string(JSON.stringify(external)); writer.close(); s2.poll_external()
	var late := s2.undo()
	chk(late.get("code") == "CHANGED_ELSEWHERE" and float(s2.find_target("crate").record.x) == 9.0, "undo does not take back somebody else's move")
	writer = FileAccess.open(scene_file, FileAccess.WRITE); writer.store_string("{broken"); writer.close()
	var steps := s2.undo_stack.size(); var broken := s2.undo()
	chk(broken.get("code") == "SCENE_UNREADABLE" and s2.undo_stack.size() == steps, "a half-written file loses no undo step")

	DirAccess.remove_absolute(scene_file)
	if FileAccess.file_exists(scene_file + ".bak"):
		DirAccess.remove_absolute(scene_file + ".bak")
	if FileAccess.file_exists(journal_file):
		DirAccess.remove_absolute(journal_file)
	print("[edit_session] DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails > 0 else 0)
