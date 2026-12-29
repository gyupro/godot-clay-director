extends SceneTree
## Headless regression checks for Item 5: target-locked NL prompt & command guard, pre/post state verification,
## and strict prevention of mutations on non-selected objects, grouped children, or stage settings.
## License: AGPL-3.0-or-later (godot_clay).

const Session := preload("res://addons/godot_clay/edit/edit_session.gd")
const Guard := preload("res://addons/godot_clay/edit/edit_guard.gd")

var fails := 0
var checks := 0


func chk(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("[edit_guard] FAIL ", msg)


func _init() -> void:
	var dir := ProjectSettings.globalize_path("user://test_edit_guard")
	DirAccess.make_dir_recursive_absolute(dir)
	var scene_file := dir.path_join("guard_scene.json")
	var journal_file := dir.path_join("guard_scene.json.clay_edit.json")
	var initial := {
		"objects": [
			{"id": "crate", "name": "Crate", "renderer": "cube", "x": 0.0, "y": 0.0, "z": 0.0, "color": "#c2c6c8"},
			{"id": "door", "name": "Door", "renderer": "cube", "x": 3.0, "y": 0.0, "z": 0.0, "color": "#8d8a83"},
			{"id": "tray", "name": "Tray", "renderer": "cube", "x": -2.0, "y": 0.0, "z": 0.0},
			{"id": "cup", "name": "Cup", "renderer": "cylinder", "x": -2.0, "y": 1.0, "z": 0.0, "parent": "tray"},
		],
		"stage": {},
	}
	var f := FileAccess.open(scene_file, FileAccess.WRITE)
	f.store_string(JSON.stringify(initial, "  ") + "\n")
	f.close()

	var s := Session.new()
	s.open(scene_file, journal_file)

	# 1. Refused when nothing is selected
	var no_sel := Guard.apply_prompt(s, "더 크게")
	chk(not bool(no_sel.get("ok", true)) and str(no_sel.get("code", "")) == "NO_SELECTION", "refuses edit without selection")

	# 2. Select crate; refuse mismatched target ID
	s.select("crate")
	var mismatch := Guard.apply_prompt(s, "make it bigger", "door")
	chk(not bool(mismatch.get("ok", true)) and str(mismatch.get("code", "")) == "SELECTION_MISMATCH", "refuses mismatched expected_target_id")

	# 3. Refuse commands addressing another object, removing an object, or mutating stage lighting
	var wrong_obj := Guard.apply_commands(s, [{"do": "object.set", "args": {"id": "door", "set": {"x": 9.0}}}], "crate")
	chk(not bool(wrong_obj.get("ok", true)) and str(wrong_obj.get("code", "")) == "FORBIDDEN_NON_TARGET_OP", "refuses command targeting non-selected door")

	var bad_stage := Guard.apply_commands(s, [{"do": "stage.applyLighting", "args": {"preset": "night"}}], "crate")
	chk(not bool(bad_stage.get("ok", true)) and str(bad_stage.get("code", "")) == "FORBIDDEN_NON_TARGET_OP", "refuses stage-wide mutation during target edit")

	# 4. Valid Korean & English prompts on crate verify before/after diff and leave door/tray/cup untouched
	var bigger := Guard.apply_prompt(s, "더 크게", "crate")
	chk(bool(bigger.get("ok", false)) and bigger.changed_fields.has("scaleX"), "Korean bigger prompt scales selected crate")
	chk(absf(float(s.find_target("door").record.x) - 3.0) < 1e-5, "door stays untouched")

	var beside := Guard.apply_prompt(s, "put it beside Door", "crate")
	chk(bool(beside.get("ok", false)) and float(s.find_target("crate").record.x) > 3.5, "arrange prompt places crate beside Door")
	chk(absf(float(s.find_target("door").record.x) - 3.0) < 1e-5, "Door itself did not move")

	var paint := Guard.apply_prompt(s, "빨간색으로 바꿔", "crate")
	chk(bool(paint.get("ok", false)) and str(s.find_target("crate").record.color) == "#d94a4a", "Korean color prompt paints crate red")

	# 5. Post-execution cross-object guard catches indirect child mutation when moving a parent group
	s.select("tray")
	var carry_attempt := Guard.apply_commands(s, [{"do": "object.set", "args": {"id": "tray", "set": {"position": {"x": 5.0, "y": 0.0, "z": 0.0}}}}], "tray")
	var bad_code := str(carry_attempt.get("code", "")) == "UNAUTHORIZED_OTHER_OBJECT_CHANGE"
	chk(not bool(carry_attempt.get("ok", true)) and bad_code, "blocks parent edit that carries child cup")
	var tray_ok := absf(float(s.find_target("tray").record.x) + 2.0) < 1e-5
	var cup_ok := absf(float(s.find_target("cup").record.x) + 2.0) < 1e-5
	chk(tray_ok and cup_ok, "rolled back completely on cross-object leak")

	DirAccess.remove_absolute(scene_file)
	if FileAccess.file_exists(scene_file + ".bak"):
		DirAccess.remove_absolute(scene_file + ".bak")
	if FileAccess.file_exists(journal_file):
		DirAccess.remove_absolute(journal_file)
	print("[edit_guard] DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails > 0 else 0)
