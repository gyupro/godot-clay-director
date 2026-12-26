extends "res://tests/stage/lib.gd"
## The commands on things, light and look (stage/commands.gd) against CozyClay 3.3.10's own (ref_commands.mjs): a dozen in a row on each scene; after every one the answer and the whole scene.      License: AGPL-3.0-or-later (godot_clay).
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")

func _init() -> void:
	var ref: Array = JS.load_file(arg("ref")); var ms := Time.get_ticks_msec(); var n := 0; var ids := 0
	check("what a command takes", "the schemas", JS.load_file(Commands.SCHEMAS), JS.load_file(arg("ref").get_base_dir().path_join("command_schemas.json")))
	check("what a command takes", "the kits", JS.load_file(Commands.Kits.DATA), JS.load_file(arg("ref").get_base_dir().path_join("kits.json")))
	for i in ref.size():
		var scene: Dictionary = ref[i][0].duplicate(true); var bones: Dictionary = scene.frames
		scene.frame_of = func(who: String, bone: Variant) -> Variant: return bones.get(who, {}).get(bone if bone != null else "root")
		if scene.has("boxes"): var boxes: Dictionary = scene.boxes; scene.bounds = func(e: Dictionary, _state: Dictionary) -> Variant: return boxes.get(e.id)
		Made.hold(Made.new_ledger(scene.objects)); Made.working = null; var k := 0
		for step: Array in ref[i][1]:
			var id: String = step[0]; var want: Dictionary = step[3]; var what := "%d.%d %s " % [i, k, id]; k += 1; n += 1
			if arg("only") != "" and arg("only") != id: scene.objects = step[4].duplicate(true); scene.stage = step[5].duplicate(true); continue
			var args: Dictionary = step[1].duplicate(true); var got := Commands.run(scene, id, args, step[2])
			if want.has("crash"): check("an answer where the original has none", what, got.has("ok"), true); scene.objects = step[4].duplicate(true); scene.stage = step[5].duplicate(true); continue
			if want.has("refused"):
				check(id + " refused", what, [got.get("code"), got.get("message")], [want.refused, want.message])
				if want.path != null: check(id + " where", what, got.get("path"), want.path)
			else: got.erase("ok"); check(id, what, got, want, 1e-9, false)
			check("scene after " + id, what, same_half(scene.objects, step[4]), step[4], 1e-9, false); check("stage after " + id, what, scene.stage, step[5], 1e-9, false)
			if arg("on") == "": scene.objects = step[4].duplicate(true); scene.stage = step[5].duplicate(true)          # a difference counts once, not in all that follows
	finish(arg("ref").get_file().get_basename(), "%d commands on %d scenes in %d ms" % [n, ref.size(), Time.get_ticks_msec() - ms])
