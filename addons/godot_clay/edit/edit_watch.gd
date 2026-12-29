extends RefCounted
## addons/godot_clay/edit/edit_watch.gd — watches a CozyClay scene file and updates a live 3D stage whenever the file changes.
## Keeps the last valid scene standing when an external writer leaves half-written JSON, and recovers on the next valid write.
## License: AGPL-3.0-or-later (godot_clay).

const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Lights := preload("res://addons/godot_clay/stage/build/lights.gd")

var scene_path := ""
var scene_name := ""
var opened := {}
var revision := ""
var last_mtime := -1
var last_error := ""
var reload_count := 0


static func digest_of_text(text: String) -> String:
	return text.sha256_text().left(16)


func open(path: String, name: String = "") -> Dictionary:
	scene_path = path
	scene_name = name
	if not FileAccess.file_exists(path):
		last_error = "no such file: %s" % path
		return {"error": last_error}
	var raw := FileAccess.get_file_as_string(path)
	var got := SceneFile.of_text(raw, path, name)
	if got.has("error"):
		last_error = str(got.error)
		return {"error": last_error}
	opened = got
	revision = digest_of_text(raw)
	last_mtime = int(FileAccess.get_modified_time(path))
	last_error = ""
	reload_count = 1
	return {"ok": true, "revision": revision, "scene": opened.scene.id}


## Checks whether the scene file changed on disk; reloads immediately when content differs.
func poll(force: bool = false) -> Dictionary:
	if scene_path == "":
		return {"changed": false, "ok": false, "error": "no scene is open", "revision": ""}
	if not FileAccess.file_exists(scene_path):
		last_error = "scene file disappeared: %s" % scene_path
		return {"changed": false, "ok": false, "error": last_error, "revision": revision}
	var mtime := int(FileAccess.get_modified_time(scene_path))
	var raw := FileAccess.get_file_as_string(scene_path)
	var next_rev := digest_of_text(raw)
	if not force and next_rev == revision and last_error == "":
		last_mtime = mtime
		return {"changed": false, "ok": true, "error": "", "revision": revision}
	last_mtime = mtime
	var got := SceneFile.of_text(raw, scene_path, scene_name)
	if got.has("error"):
		last_error = str(got.error)
		return {"changed": false, "ok": false, "error": last_error, "revision": revision}
	var was_rev := revision
	opened = got
	revision = next_rev
	last_error = ""
	reload_count += 1
	return {"changed": next_rev != was_rev or force, "ok": true, "error": "", "revision": revision}


## Marks an in-process write so the watcher recognizes our own save without double-reloading.
func note_saved() -> void:
	if scene_path != "" and FileAccess.file_exists(scene_path):
		revision = digest_of_text(FileAccess.get_file_as_string(scene_path))
		last_mtime = int(FileAccess.get_modified_time(scene_path))
		last_error = ""


func summary() -> Dictionary:
	if opened.is_empty():
		return {"ok": false, "file": scene_path, "error": last_error}
	var scene: Dictionary = opened.scene
	var lamps := Lights.pick(scene.objects)
	var rows := []
	for o: Dictionary in scene.objects:
		rows.append({
			"id": o.id,
			"name": o.name,
			"kind": o.renderer,
			"at": [Rec.tidy(o.x), Rec.tidy(o.y), Rec.tidy(o.z)],
			"hidden": Things.is_hidden(o, scene.objects, scene.characters),
		})
	var chars := []
	for c: Variant in scene.get("characters", []):
		if c is Dictionary:
			chars.append({
				"id": str(c.get("id", "")),
				"name": str(c.get("name", c.get("id", ""))),
				"model": str(c.get("model", "x-bot-tpose")),
				"at": [float(c.get("x", 0.0)), float(c.get("y", 0.0)), float(c.get("z", 0.0))],
			})
	return {
		"ok": last_error == "",
		"file": scene_path,
		"scene": scene.id,
		"revision": revision,
		"reloads": reload_count,
		"error": last_error,
		"things": rows,
		"characters": chars,
		"lamps": {"drawn": lamps.drawn, "shadows": lamps.shadows},
	}


## Rebuilds the 3D stage under `root` from `opened` and places everything deterministically at `frame`.
static func rebuild_stage(root: Node3D, p_opened: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var stage_set_mod: GDScript = load("res://addons/godot_clay/stage/build/stage_set.gd")
	var nodes_mod: GDScript = load("res://addons/godot_clay/stage/build/thing_nodes.gd")
	var lights_mod: GDScript = load("res://addons/godot_clay/stage/build/lights.gd")
	stage_set_mod.remove(root)
	for child in root.get_children():
		root.remove_child(child)
		child.free()
	var scene: Dictionary = p_opened.scene
	var nodes: Dictionary = nodes_mod.build(root, scene.objects, p_opened.files)
	var lamps: Dictionary = lights_mod.build(root, scene.objects, nodes)
	var people_nodes := _build_characters(root, scene.get("characters", []))
	stage_set_mod.build(root, scene.stage, {
		"theme": str(opts.get("theme", "dark")),
		"deck": scene.stage.get("floor", true) != false,
		"maps": p_opened.files,
	})
	if str(opts.get("finish", "")) == "toon":
		(load("res://addons/godot_clay/stage/build/finish.gd") as GDScript).dress(root)
	return {"nodes": nodes, "lamps": lamps, "characters": people_nodes}


static func _build_characters(root: Node3D, characters: Array) -> Dictionary:
	var out := {}
	if characters.is_empty():
		return out
	var rig_model_mod: GDScript = load("res://addons/godot_clay/motion3/rig_model.gd")
	for c: Variant in characters:
		if not (c is Dictionary) or str(c.get("id", "")) == "":
			continue
		var cid := str(c.id)
		var size := float(c.get("body", c.get("scale", 1.0)))
		var fig: Node3D = rig_model_mod.build(str(c.get("model", "x-bot-tpose")), {"look": str(c.get("figure", "cube")), "size": maxf(size, 0.1), "name": cid})
		if fig == null:
			fig = Node3D.new()
			fig.name = cid.validate_node_name()
		fig.set_meta("clay_id", cid)
		fig.set_meta("clay_kind", "character")
		fig.position = Vector3(float(c.get("x", 0.0)), float(c.get("y", 0.0)), float(c.get("z", 0.0)))
		fig.rotation.y = deg_to_rad(float(c.get("rot", c.get("yaw", 0.0))))
		fig.set_meta("clay_size", maxf(size, 0.1))
		var take: Variant = c.get("take")
		if take is Dictionary and fig.get_child_count() > 0:
			var player: RefCounted = (load("res://addons/godot_clay/motion3/player.gd") as GDScript).new()
			player.keep_place = true
			if player.setup(take, fig) == "": fig.set_meta("clay_player", player)
			else: push_warning("edit: %s stands still: %s" % [cid, player.error])
		root.add_child(fig)
		out[cid] = fig
	return out


## Pure frame placement (`CODING.md` 2.1): depends on `frame` alone.
static func place_frame(built: Dictionary, p_opened: Dictionary, frame: int) -> void:
	if p_opened.is_empty() or built.is_empty():
		return
	var nodes_mod: GDScript = load("res://addons/godot_clay/stage/build/thing_nodes.gd")
	var lights_mod: GDScript = load("res://addons/godot_clay/stage/build/lights.gd")
	var scene: Dictionary = p_opened.scene
	nodes_mod.place(built.get("nodes", {}), scene.objects, float(frame), p_opened.take, {}, scene.characters)
	lights_mod.place(built.get("lamps", {}), scene.objects, float(frame), p_opened.take, {}, scene.characters)
	var char_nodes: Dictionary = built.get("characters", {})
	for c: Variant in scene.get("characters", []):
		if c is Dictionary and char_nodes.has(str(c.get("id", ""))):
			var fig: Node3D = char_nodes[str(c.id)]
			fig.visible = not bool(c.get("hidden", false))
			fig.scale = Vector3.ONE * maxf(float(c.get("body", c.get("scale", 1.0))), 0.1) / float(fig.get_meta("clay_size", 1.0))
			if fig.has_meta("clay_player"): fig.get_meta("clay_player").apply(frame)
			fig.position = Vector3(float(c.get("x", 0.0)), float(c.get("y", 0.0)), float(c.get("z", 0.0)))
			fig.rotation = Vector3(deg_to_rad(float(c.get("rotX", 0.0))), deg_to_rad(float(c.get("rot", c.get("yaw", 0.0)))), deg_to_rad(float(c.get("rotZ", 0.0))))
