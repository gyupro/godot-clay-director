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
## careful: a field that no longer holds what `before` says was changed by somebody else since, and stays.
static func _delta(raw: Dictionary, before: Dictionary, after: Dictionary, careful := false) -> Dictionary:
	var out := raw.duplicate(true)
	for key: Variant in before:
		if not after.has(key) and (not careful or Rec.same(raw.get(key), before[key])): out.erase(key)
	for key: Variant in after:
		if before.has(key) and Rec.same(before[key], after[key]): continue
		if careful and not (Rec.same(raw.get(key), before[key]) if before.has(key) else not raw.has(key)): continue
		out[key] = after[key]
	return out


static func _objects(raw: Array, before: Array, after: Array, careful := false) -> Array:
	var old := Rec.by_id(before); var now := Rec.by_id(after); var seen := {}
	var rows: Array = []
	for row: Variant in raw:
		if not row is Dictionary or not old.has(row.get("id")):
			rows.append(row); continue
		var id: Variant = row.id
		if seen.has(id): rows.append(row); continue
		seen[id] = true
		if now.has(id): rows.append(_delta(row, old[id], now[id], careful))
	for row: Dictionary in after:
		if not seen.has(row.id) and not old.has(row.id): rows.append(row)     # one that was taken out of the file meanwhile stays out
	return rows


## What an edit changed, {from, to}, each {objects, characters, stage}: only the rows and the stage fields that differ. {} when nothing does.
static func changes(before: Dictionary, after: Dictionary) -> Dictionary:
	var from := {"objects": [], "characters": [], "stage": {}}; var to := {"objects": [], "characters": [], "stage": {}}
	for part: String in ["objects", "characters"]:
		var old := Rec.by_id(before.get(part, [])); var now := Rec.by_id(after.get(part, []))
		for id: String in old:
			if now.has(id) and Rec.same(old[id], now[id]): continue
			from[part].append(old[id])
			if now.has(id): to[part].append(now[id])
		for id: String in now:
			if not old.has(id): to[part].append(now[id])
	var was: Dictionary = before.get("stage", {}); var is_now: Dictionary = after.get("stage", {})
	for key: Variant in was.keys() + is_now.keys():
		if str(key) == "characters" or Rec.same(was.get(key), is_now.get(key)): continue
		if was.has(key): from.stage[key] = was[key]
		if is_now.has(key): to.stage[key] = is_now[key]
	var none: bool = [from, to].all(func(d: Dictionary) -> bool: return d.objects.is_empty() and d.characters.is_empty() and d.stage.is_empty())
	return {} if none else {"from": from, "to": to}.duplicate(true)


## The file as it is now with one edit taken back (from: its `to`, to: its `from`) or made again: {text, changed} or {error}. What others wrote since stays.
static func replay(text: String, path: String, scene_name: String, from: Dictionary, to: Dictionary) -> Dictionary:
	var disk := SceneFile.of_text(text, path, scene_name)
	if disk.has("error"): return {"error": str(disk.error)}
	var record: Dictionary = disk.record; var was := record.duplicate(true)
	record.objects = _objects(record.objects, from.objects, to.objects, true)
	if record.get("stage") is Dictionary:
		var stage := _delta(record.stage, from.stage, to.stage, true)
		if stage.get("characters") is Array: stage.characters = _objects(stage.characters, from.characters, to.characters, true)
		record.stage = stage
	return {"text": Rec.json(disk.root), "changed": not Rec.same(was, record)}


## The file is there whole or not at all, never half written.
static func replace_file(path: String, text: String) -> String:
	var tmp := "%s.tmp_%d" % [path, OS.get_process_id()]
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return "cannot write temporary scene"
	f.store_string(text); f.close()
	if DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		return "cannot atomically replace scene"
	return ""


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
	var failed := replace_file(scene_path, Rec.json(disk.root))
	if failed != "": return failed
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
