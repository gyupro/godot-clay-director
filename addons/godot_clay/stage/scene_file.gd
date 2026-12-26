extends RefCounted
## A scene as CozyClay 3.3.10 keeps it, opened for its things, light and look, and written back without losing what this stage does not read (people, takes, the workspace).
## Read: a scenes document {version 1..5, activeSceneId, scenes: [{id, name, objects, shotDocument, stage}]}, a project file (.cclayproject, whose pictures, models and HDR maps lie
## inside), or one scene on its own {objects, stage | lighting + keyLight, camera?, files?: {id: path beside this file}, take?}.
## Ported from CozyClay 3.3.10: the reading half of src/scenes.js and src/project.js, as far as things and light go.   License: AGPL-3.0-or-later (godot_clay).
## Not here: moving the frames of documents older than version 4 from 20 to 24 a second, and the people (stage 5); both stay in the file as they are.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Retired := preload("res://addons/godot_clay/stage/retired.gd")
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const Elements := preload("res://addons/godot_clay/stage/elements.gd")
const Facts := preload("res://addons/godot_clay/stage/facts.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const VERSION := 5
const PROJECT_VERSION := 5
const SIZES := {"16:9": [1920, 1080], "2.39:1": [2390, 1000], "9:16": [1080, 1920], "1:1": [1080, 1080], "4:3": [1440, 1080], "12:7": [1536, 896], "fal 480P": [1664, 960]}
const ENDS := {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "model/gltf-binary": "glb", "model/obj": "obj", "model/fbx": "fbx", "image/vnd.radiance": "hdr", "image/x-exr": "exr"}

## {root: the whole file, record: the scene in it, scene: {id, objects, stage, characters} for commands.gd, files: {id: path or bytes}, take, unread: rows that are no thing} or {error: words}.
## name: the scene's id or name, "" for the one that was open.
static func read(path: String, name := "") -> Dictionary:
	if not FileAccess.file_exists(path): return {"error": "no such file: %s" % path}
	return of_text(FileAccess.get_file_as_string(path), path, name)
static func of_text(text: String, path := "the scene", name := "") -> Dictionary:
	if not Rec.is_json(text): return {"error": "%s is not JSON" % path}
	var root: Variant = JS.parse(text); if not root is Dictionary: return {"error": "%s holds no scene" % path}
	var doc: Dictionary = root; var project: bool = root.get("kind") is String and root.kind == "project"
	if project:
		if not JS.is_num(root.get("version")) or not root.get("scenes") is Dictionary: return {"error": "%s: the project file is broken" % path}
		if root.version > PROJECT_VERSION: return {"error": "%s comes from a newer CozyClay (project version %s, this reads up to %d)" % [path, JS.num(root.version), PROJECT_VERSION]}
		doc = root.scenes
	if doc.get("objects") is Array and not doc.get("scenes") is Array: return _opened(root, doc, _beside(path, doc))
	if not doc.get("scenes") is Array or not JS.is_num(doc.get("version")): return {"error": "%s holds no scenes" % path}
	if doc.version > VERSION: return {"error": "%s comes from a newer CozyClay (scenes version %s, this reads up to %d)" % [path, JS.num(doc.version), VERSION]}
	var rows: Array = doc.scenes.filter(func(s: Variant) -> bool: return s is Dictionary and Rec.text(s.get("id")) and s.get("objects") is Array); if rows.is_empty(): return {"error": "%s holds no scene that can be read" % path}
	var record: Variant = null
	for s: Dictionary in rows: if name != "" and (s.id == name or JS.text(s.get("name", "")) == name) or name == "" and JS.same(s.id, doc.get("activeSceneId")): record = s; break
	if record == null and name != "": return {"error": "%s has no scene %s; it has %s" % [path, name, ", ".join(PackedStringArray(rows.map(func(s: Dictionary) -> String: return s.id)))]}
	return _opened(root, record if record != null else rows[0], _inside(root) if project else _beside(path, doc), JS.dict(doc.get("stage")) if not project or doc.version < 3 else {})
## shared: the one stage of a file so old that its scenes had none of their own.
static func _opened(root: Dictionary, record: Dictionary, files: Dictionary, shared := {}) -> Dictionary:
	var objects := []; var seen := {}; var unread := []
	for raw: Variant in record.objects:
		if not raw is Dictionary: continue
		var o: Variant = Things.normalize(Retired.retire(raw)); if o == null or seen.has(o.id): unread.append(raw); continue
		seen[o.id] = true; objects.append(o)
	var stage := JS.dict(record.get("stage")).duplicate() if record.get("stage") is Dictionary else shared.duplicate(); if not record.get("stage") is Dictionary: for k: String in ["lighting", "keyLight"]: if record.has(k): stage[k] = record[k]
	return {"root": root, "record": record, "scene": {"id": record.get("id", "scene-1"), "objects": objects, "stage": stage.merged(Commands.stage(stage), true), "characters": JS.list(stage.get("characters"))}, "files": files, "take": JS.dict(record.get("take")), "unread": unread}
static func _beside(path: String, doc: Dictionary) -> Dictionary:
	var out := {}; var files := JS.dict(doc.get("files")); for id: String in files: var p := str(files[id]); out[id] = p if p.is_absolute_path() else path.get_base_dir().path_join(p)
	return out
## What a project file carries: pictures and models as bytes, an HDR map as a file under user://, since it is read by path.
static func _inside(root: Dictionary) -> Dictionary:
	var out := {}
	for a: Variant in JS.list(JS.field(root.get("resources"), "assets") if root.version >= 4 else root.get("assets")):
		if not a is Dictionary or not Rec.text(a.get("id")) or not a.get("bytes") is String or out.has(a.id): continue
		var bytes := Marshalls.base64_to_raw(a.bytes); if bytes.is_empty(): continue
		out[a.id] = bytes; if not str(a.id).begins_with("hdr-"): continue
		DirAccess.make_dir_recursive_absolute("user://clay_hdr"); var to := "user://clay_hdr/%s.%s" % [str(a.id).validate_filename(), ENDS.get(a.get("type"), "png")]; out[a.id] = to
		if not FileAccess.file_exists(to): var f := FileAccess.open(to, FileAccess.WRITE); f.store_buffer(bytes); f.close()
	return out
## What asset.import brought in: inside a project file, else as a file beside the scene that its `files` names (a browser keeps them in a store of its own, which a file has not).
static func _keep(path: String, opened: Dictionary) -> void:
	var root: Dictionary = opened.root; var fresh := JS.dict(opened.scene.get("kept")); if fresh.is_empty(): return
	if root.get("kind") is String and root.kind == "project":
		var to: Dictionary = root.get_or_add("resources", {}) if root.version >= 4 else root; if not to.get("assets") is Array: to.assets = []
		for id: String in fresh:
			var a: Dictionary = fresh[id]; var row := {"id": id, "type": a.type, "bytes": Marshalls.raw_to_base64(a.bytes), "name": a.name}; if a.has("width"): row.width = a.width; row.height = a.height
			if not to.assets.any(func(r: Variant) -> bool: return JS.same(JS.field(r, "id"), id)): to.assets.append(row)
		return
	for id: String in fresh:
		var file := "%s.%s" % [id, ENDS.get(fresh[id].type, "bin")]; var there := path.get_base_dir().path_join(file); root.get_or_add("files", {})[id] = file
		if not FileAccess.file_exists(there): var f := FileAccess.open(there, FileAccess.WRITE); f.store_buffer(fresh[id].bytes); f.close()
## The changed things and look put back into the file they came from; everything else in it stays word for word.
static func write(path: String, opened: Dictionary) -> bool:
	_keep(path, opened)
	var record: Dictionary = opened.record; record.objects = opened.scene.objects + opened.unread          # what this version cannot read is kept
	if record.get("stage") is Dictionary or not record.has("lighting") and not record.has("keyLight"): record.stage = opened.scene.stage
	else: record.lighting = opened.scene.stage.lighting; record.keyLight = opened.scene.stage.keyLight
	var f := FileAccess.open(path, FileAccess.WRITE); if f == null: return false
	f.store_string(Rec.json(opened.root)); f.close(); return true

## The pixels of the scene's own picture.
static func size_of(stage: Dictionary) -> Vector2i: var s: Array = SIZES[Commands.stage(stage).shotAspect]; return Vector2i(s[0], s[1])
## How the scene is looked at on a frame: {pos, look_at, fov (degrees, upright), from: "camera" | "shot" | "things"}. boxes: AABB of what stands there, for a scene that names no camera.
static func view(opened: Dictionary, frame: float, boxes := []) -> Dictionary:
	var record: Dictionary = opened.record; var stage := Commands.stage(opened.scene.stage); var size := size_of(stage); var aspect := float(size.x) / size.y; var c := JS.dict(record.get("camera"))
	var at: Variant = c.get("pos", c.get("position")); var to: Variant = c.get("look_at", c.get("lookAt"))
	if at != null and to != null: return {"pos": Facts.xyz(at), "look_at": Facts.xyz(to), "fov": float(c.fov) if JS.is_num(c.get("fov")) else rad_to_deg(Facts.fov_of(float(c.get("focalMm", 35.0)), stage.sensorId, aspect)), "from": "camera"}
	var shots: Variant = record.get("shotDocument"); var shot: Variant = Facts.shot_at({"shotDocument": shots}, frame); if shot == null and JS.list(JS.field(shots, "shots")).size(): shot = shots.shots[0]
	var framing: Variant = Facts._first_framing(shot) if shot != null else null
	if framing != null:
		var seen: Dictionary = Facts.shot_camera(shot, {"shotDocument": shots}); return {"pos": Facts.xyz(seen.position), "look_at": Facts.xyz(seen.lookAt), "fov": float(framing.fov) if JS.is_num(framing.get("fov")) else 40.0, "from": "shot"}
	var all := AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 1.8, 2.0)); if boxes.size(): all = boxes[0]; for b: AABB in boxes: all = all.merge(b)
	var middle := all.get_center(); var up := deg_to_rad(30.0); var far := maxf(all.size.length() * 0.5, 0.5) / sin(minf(up, 2.0 * atan(tan(up * 0.5) * aspect)) * 0.5); var eye := middle + Vector3(0.45, 0.32, 1.0).normalized() * far
	return {"pos": [eye.x, maxf(eye.y, 0.1), eye.z], "look_at": [middle.x, middle.y, middle.z], "fov": 30.0, "from": "things"}
