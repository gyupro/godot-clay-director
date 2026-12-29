extends RefCounted
## addons/godot_clay/edit/edit_journal.gd — atomic scene auto-save (.bak + temp rename) and restart recovery journal I/O.
## License: AGPL-3.0-or-later (godot_clay).

const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")

const SCHEMA := "godot_clay.edit_session.v1"


static func default_path(scene_path: String) -> String:
	return scene_path + ".clay_edit.json"


## Write only the semantic record changes back into the raw file, preserving
## unrelated rows, fields (including unknown ones), stage metadata and ordering.
static func _delta(raw: Dictionary, before: Dictionary, after: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	for key: Variant in before:
		if not after.has(key): out.erase(key)
	for key: Variant in after:
		if not before.has(key) or not Rec.same(before[key], after[key]):
			out[key] = after[key]
	return out


static func _objects(raw: Array, before: Array, after: Array) -> Array:
	var old := Rec.by_id(before); var now := Rec.by_id(after); var seen := {}
	var rows: Array = []
	for row: Variant in raw:
		if not row is Dictionary or not old.has(row.get("id")):
			rows.append(row); continue
		var id: Variant = row.id
		if seen.has(id): rows.append(row); continue
		seen[id] = true
		if now.has(id): rows.append(_delta(row, old[id], now[id]))
	for row: Dictionary in after:
		if not seen.has(row.id): rows.append(row)
	return rows


## Atomically writes edited scene records, creating an original .bak once.
static func autosave_scene(scene_path: String, opened: Dictionary, make_backup: bool, expected_rev: String = "", scene_name: String = "") -> String:
	if scene_path == "" or opened.is_empty():
		return "no scene open to save"
	var original := FileAccess.get_file_as_string(scene_path)
	if expected_rev != "" and original.sha256_text().left(16) != expected_rev:
		return "scene changed on disk; reload before saving"
	var disk := SceneFile.of_text(original, scene_path, scene_name)
	if disk.has("error"): return str(disk.error)
	var record: Dictionary = disk.record
	record.objects = _objects(record.objects, disk.scene.objects, opened.scene.objects)
	if not Rec.same(disk.scene.stage, opened.scene.stage):
		var raw_stage: Dictionary = record.get("stage", {}) if record.get("stage") is Dictionary else {}
		for key: String in ["lighting", "keyLight"]:
			if not raw_stage.has(key) and record.has(key): raw_stage[key] = record[key]
		record.stage = _delta(raw_stage, disk.scene.stage, opened.scene.stage)
	if make_backup and not FileAccess.file_exists(scene_path + ".bak"):
		var bf := FileAccess.open(scene_path + ".bak", FileAccess.WRITE)
		if bf == null: return "cannot create original backup"
		bf.store_string(original); bf.close()
	var tmp := "%s.tmp_%d" % [scene_path, OS.get_process_id()]
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return "cannot write temporary scene"
	f.store_string(Rec.json(disk.root)); f.close()
	if DirAccess.rename_absolute(tmp, scene_path) != OK:
		DirAccess.remove_absolute(tmp)
		return "cannot atomically replace scene"
	opened.root = disk.root; opened.record = record
	return ""


static func write_journal(path: String, payload: Dictionary) -> bool:
	if path == "":
		return false
	var body := payload.merged({"schema": SCHEMA}, true)
	var tmp := "%s.tmp_%d" % [path, OS.get_process_id()]
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(body, "  ", false) + "\n")
	f.close()
	if DirAccess.rename_absolute(tmp, path) != OK:
		var t := FileAccess.get_file_as_string(tmp)
		DirAccess.remove_absolute(tmp)
		var f2 := FileAccess.open(path, FileAccess.WRITE)
		if f2 == null:
			return false
		f2.store_string(t)
		f2.close()
	return true


static func read_journal(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or str(parsed.get("schema", "")) != SCHEMA:
		return {}
	return parsed
