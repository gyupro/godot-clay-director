extends "res://tests/stage/lib.gd"
## Scene documents and project files (stage/scene_file.gd) against CozyClay 3.3.10's own readers (ref_files.mjs); and written back: read again they are the same, and what is not understood is still there.      License: AGPL-3.0-or-later (godot_clay).
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")

func _init() -> void:
	var ref: Array = JS.load_file(arg("ref")); var i := 0; var to := "user://clay_test_scene.json"
	for row: Array in ref:
		var what := "%d %s " % [i, row[2]]; i += 1; var got := SceneFile.of_text(row[0]); check("read or refused", what, got.has("error"), row[1] == null); if row[1] == null or got.has("error"): continue
		check("which scene", what, got.scene.id, row[1].id); check("its things", what, same_half(got.scene.objects, row[1].objects), row[1].objects, 1e-9, false); check("its look", what, Commands.stage(got.scene.stage), row[1].stage, 1e-9, false)
		if i % 4: continue
		var before: Dictionary = got.scene.duplicate(true); var extra: Variant = got.scene.stage.get("wind"); SceneFile.write(to, got); var again := SceneFile.read(to); check("written and read again", what, same_half(again.get("scene"), before), before); check("what is not understood stays", what, [again.scene.stage.get("wind"), again.unread.size()], [extra, got.unread.size()])
	DirAccess.remove_absolute(to); finish("files", "%d files" % ref.size())
