extends RefCounted
## What a recipe's shapes came out as, kept in a file, so that the next Godot need not work them out again.   License: AGPL-3.0-or-later (godot_clay).
## The files lie in res://.godot/clay_shapes (never in a repository, may be deleted at any time). Their names hold the recipe and all code that shapes it: when one of the two changes, the old file is not found any more.
## Only for a Godot that runs from the project's folder; an exported game shapes everything itself.
const DIR := "res://.godot/clay_shapes/"
const CODE := ["res://addons/godot_clay/look", "res://addons/godot_clay/stage", "res://addons/godot_clay/stage/build", "res://addons/godot_clay/native"]
const MOST := 3000                 # files; when there are more all are thrown away
static var on := OS.has_feature("editor") and OS.get_environment("CLAY_SHAPES") != "0"
static var _code := ""
static func _sign() -> String:
	if _code == "":
		var h := HashingContext.new(); h.start(HashingContext.HASH_MD5); h.update(Engine.get_version_info().string.to_utf8_buffer())
		for d: String in CODE: for f in DirAccess.get_files_at(d): if f.get_extension() in ["gd", "txt"]: h.update((f + FileAccess.get_md5(d.path_join(f))).to_utf8_buffer())
		_code = h.finish().hex_encode(); DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR)); var all := DirAccess.get_files_at(DIR); if all.size() > MOST: for f in all: DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + f))
	return _code
static func _file(key: String) -> String: return DIR + (_sign() + key).md5_text() + ".bin"
## What was kept under a key, or null.
static func read(key: String) -> Variant:
	if not on: return null
	var f := FileAccess.open(_file(key), FileAccess.READ); if f == null: return null
	var v: Variant = f.get_var(); return v[1] if v is Array and v.size() == 2 and v[0] == key else null
## Written beside its place and then moved there: another Godot never reads half a file.
static func write(key: String, value: Variant) -> void:
	if not on: return
	var to := ProjectSettings.globalize_path(_file(key)); var by := "%s.%d" % [to, OS.get_process_id()]; var f := FileAccess.open(by, FileAccess.WRITE); if f == null: return
	f.store_var([key, value]); f.close(); if DirAccess.rename_absolute(by, to) != OK: DirAccess.remove_absolute(by)
