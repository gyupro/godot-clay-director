extends SceneTree
## addons/godot_clay/cli/perform_cli.gd: `clay.sh perform`: a capture of filmed people becomes takes (motion3/footage.gd), one file a person.
## License: AGPL-3.0-or-later (godot_clay). Arguments: perform_capture=FILE perform_out=DIR perform_json=FILE [perform_people=FILE] [perform_who=a,b] [perform_shots=1,2] [perform_eyes=0]. Exit code 0 made, 2 refused.
const Footage := preload("res://addons/godot_clay/motion3/footage.gd")

func _init() -> void:
	var a := {}
	for s: String in OS.get_cmdline_user_args():
		var i := s.find("=")
		if i > 0: a[s.left(i)] = s.substr(i + 1)
	var report := {"takes": {}, "notes": [], "warnings": []}; var cap: Variant = _json(str(a.get("perform_capture", ""))); var bad := Footage.check(cap); var people: Variant = {}
	if a.has("perform_people"): people = _json(a.perform_people)
	if bad == "" and not people is Dictionary: bad = "%s is not a JSON object of people" % a.perform_people
	if bad == "":
		var made := Footage.new(cap); var o := {"people": people, "eyes": a.get("perform_eyes", "1") != "0"}
		if a.has("perform_who"): o.who = Array(str(a.perform_who).split(",", false))
		if a.has("perform_shots"): o.shots = Array(str(a.perform_shots).split(",", false))
		var takes := made.run(o); report.notes = Array(made.notes); report.warnings = Array(made.warnings)
		if takes.is_empty(): bad = "nobody is seen well enough to make a take"
		else: bad = Footage.save(takes, str(a.get("perform_out", "user://takes")))
		for id: String in takes: report.takes[id] = {"file": "%s/%s.take" % [a.get("perform_out", "user://takes"), id.validate_filename()], "frames": takes[id].frames, "seen": (takes[id].shown as PackedByteArray).count(1), "height": snappedf(takes[id].scale * 1.809, 0.001)}
	if bad != "": report.error = bad; printerr(bad)
	var f := FileAccess.open(str(a.get("perform_json", "user://perform.json")), FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(report, "  ", false) + "\n"); f.close()
	quit(2 if bad != "" else 0)

func _json(path: String) -> Variant: return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
