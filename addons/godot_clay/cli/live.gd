extends RefCounted
## Scripts of a film, or of whoever writes scenes as scripts, in a Godot that stays open (stay.gd): they are changed all the time, and Godot keeps a script as it read it first.
## Each job reads its own copies, so they are as they are now and remember nothing of the job before.   License: AGPL-3.0-or-later (godot_clay).
##   load(Live.path("res://demo/cozy/park/film.gd"))     everywhere else the path comes back as it is
const ENGINE: Array[String] = ["res://addons/", "res://demo/cozy/kit/"]          # these are read once: when one of them changes, Godot starts anew
static var room := ""          # the folder of this job's copies, "res://out/.stay/numbers/live_12/"; "" in a Godot that ends after its job
static var read := {}          # {file: when it was changed last}: of scenes, whose scripts stay as they were read; when one changes, Godot starts anew
static var _named := RegEx.create_from_string("res://[^\"'\\s]+\\.(?:gd|gdshader|gdshaderinc|tscn)\\b")

static func path(from: String) -> String:
	if room == "" or _is_engine(from): return from
	var texts := _all(from); if texts.is_empty(): return from
	for p: String in texts:
		var text: String = texts[p]; var out := ""; var at := 0
		for m in _named.search_all(text): if texts.has(m.get_string()): out += text.substr(at, m.get_start() - at) + room + m.get_string().substr(6); at = m.get_end()
		var to := room + p.substr(6); DirAccess.make_dir_recursive_absolute(to.get_base_dir()); var f := FileAccess.open(to, FileAccess.WRITE); f.store_string(out + text.substr(at)); f.close()
	return room + from.substr(6)
## A scene (.tscn) is used as it is. false: it cannot be shown here, its scripts ask for the command line, and that is not theirs.
static func scene(from: String) -> bool:
	if room == "": return true
	var texts := _all(from); for p: String in texts: read[p] = FileAccess.get_modified_time(p)
	return not texts.values().any(func(s: String) -> bool: return "OS.get_cmdline" in s)
## {file: its text} of a file and all that it names
static func _all(from: String) -> Dictionary:
	var texts := {}; var todo := [from]
	while todo.size():
		var p: String = todo.pop_back(); if texts.has(p) or not FileAccess.file_exists(p): continue
		texts[p] = FileAccess.get_file_as_string(p)
		for m in _named.search_all(texts[p]): if not _is_engine(m.get_string()): todo.append(m.get_string())
	return texts
static func _is_engine(p: String) -> bool: return ENGINE.any(func(e: String) -> bool: return p.begins_with(e))
