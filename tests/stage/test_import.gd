extends "res://tests/stage/lib.gd"
## Pictures and models brought into a scene (stage/bring_in.gd, commands.gd asset.import) against CozyClay 3.3.10's own (ref_import.mjs); then the same from a file of this computer and back out of the written scene.      License: AGPL-3.0-or-later (godot_clay).
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")

func _init() -> void:
	var ref := reference(); check("what the command takes", "the schema", JS.load_file(Commands.SCHEMAS)["asset.import"], ref.schema); var dir := arg("ref").get_base_dir().path_join("import"); DirAccess.make_dir_recursive_absolute(dir); var i := 0
	for c: Array in ref.cases:
		var what := "%d %s %s " % [i, c[2].get("name"), c[2].get("placeAs")]; var want: Dictionary = c[3]; Made.hold(Made.new_ledger(c[0])); Made.working = null
		var scene := {"id": "s", "objects": c[0].duplicate(true), "stage": {}, "characters": []}; if c[1] != null: scene.camera = c[1]
		var got := Commands.run(scene, "asset.import", c[2].duplicate(true)); i += 1
		if want.has("refused"):
			var net: bool = "cross-origin" in want.message; check("refused", what, [got.get("code"), "" if net else got.get("message")], [want.refused, "" if net else want.message]); check("then nothing is changed", what, scene.objects, c[0]); continue
		if not got.ok: check("brought in", what, got, want.answer); continue
		got.erase("ok"); check("the answer", what, got, want.answer, 1e-9, false); check("what stands there", what, same_half(scene.objects[-1], want.object), want.object, 1e-6, false)
		var kept: Dictionary = scene.kept[want.asset.id]; check("what is kept", what, {"id": kept.id, "type": kept.type, "name": kept.name, "size": kept.bytes.size()}.merged({"width": kept.width, "height": kept.height} if kept.has("width") else {}), want.asset, 1e-9, false)
		# from a file, written, read again
		var ending: String = {"model/gltf-binary": "glb", "model/obj": "obj", "model/fbx": "fbx"}.get(want.asset.type, "png"); var file := dir.path_join("thing_%d.%s" % [i, ending]); var f := FileAccess.open(file, FileAccess.WRITE); f.store_buffer(kept.bytes); f.close()
		for whole: Dictionary in [{"objects": []}, {"kind": "project", "version": 5, "scenes": {"version": 5, "activeSceneId": "s", "scenes": [{"id": "s", "name": "S", "objects": []}]}, "resources": {"assets": []}}]:
			var opened := SceneFile.of_text(JSON.stringify(whole), dir.path_join("scene.json")); opened.scene.files = opened.files; var said := Commands.run(opened.scene, "asset.import", {"file": file, "placeAs": c[2].placeAs}); var tag := what + ("project" if whole.has("kind") else "scene")
			if not said.ok: check("from a file", tag, said, {}); continue
			SceneFile.write(dir.path_join("scene.json"), opened); var again := SceneFile.read(dir.path_join("scene.json")); var id: String = said.output.assetId; var there: Variant = again.files.get(id); var bytes: PackedByteArray = there if there is PackedByteArray else FileAccess.get_file_as_bytes(str(there))
			check("from a file", tag, id, want.asset.id); check("there again when the scene is read", tag, [again.scene.objects.size(), again.scene.objects[-1].assetId, bytes == kept.bytes], [1, id, true])
			again.scene.files = again.files; var twice := Commands.run(again.scene, "asset.import", {"assetId": id, "placeAs": c[2].placeAs, "placement": {"x": 1.0, "z": 2.0}})
			if twice.ok: var o: Dictionary = again.scene.objects[-1]; check("stood up once more", tag, [o.assetId, o.x, o.z, again.scene.has("kept")], [id, 1.0, 2.0, false])
			else: check("stood up once more", tag, twice, {})
	finish("import", "%d files" % i)
