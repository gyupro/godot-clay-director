extends Node
## addons/godot_clay/cli/edit_cli.gd — headless entrypoint for `clay.sh edit --op ...` (status / watch / session operations).
## License: AGPL-3.0-or-later (godot_clay).

const Watch := preload("res://addons/godot_clay/edit/edit_watch.gd")

var args := {}
var report := {}


func run(given: PackedStringArray) -> int:
	for s: String in given:
		var i := s.find("=")
		if i > 0:
			args[s.left(i)] = s.substr(i + 1)
	var code := _dispatch()
	var text := JSON.stringify(report, "  ", false) + "\n"
	var to := str(args.get("edit_json", ""))
	if to == "":
		print(text)
	else:
		var f := FileAccess.open(to, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()
	return code


func _dispatch() -> int:
	var path := str(args.get("edit_scene", ""))
	if path == "":
		report = {"ok": false, "error": "edit_scene=FILE is required"}
		printerr("edit: ", report.error)
		return 2
	var op := str(args.get("edit_op", "status"))
	if op == "watch_status":
		var w := Watch.new()
		var opened := w.open(path, str(args.get("edit_name", "")))
		if opened.has("error"):
			report = {"ok": false, "error": opened.error}
			printerr("edit: ", report.error)
			return 2
		report = w.summary()
		return 0
	var session_path := "res://addons/godot_clay/edit/edit_session.gd"
	if FileAccess.file_exists(session_path):
		var session_mod: GDScript = load(session_path)
		var out: Dictionary = session_mod.cli_run(args)
		report = out
		if not bool(out.get("ok", false)):
			printerr("edit: ", str(out.get("error", "command failed")))
			return 2
		return 0
	var w2 := Watch.new()
	var r2 := w2.open(path, str(args.get("edit_name", "")))
	if r2.has("error"):
		report = {"ok": false, "error": r2.error}
		printerr("edit: ", report.error)
		return 2
	report = w2.summary()
	return 0
