extends SceneTree
## addons/godot_clay/cli/motion_cli.gd: `clay.sh motion` without a picture: compiles a motion request and writes what came out of it as JSON.
## License: AGPL-3.0-or-later (godot_clay). Arguments: motion_spec=FILE motion_json=FILE [motion_take=FILE] [motion_install=1] [motion_repair=ROUNDS]. Exit code 0 compiled, 2 refused.
## motion_install=1: the take is one somebody keeps, compiled as CozyClay installs one, so its keys are thinned ("thin": false in the request keeps them all).
## Without it the take is written as it was compiled, every frame a key; clay.sh does that for its own stills.

const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")

func _init() -> void:
	var a := {}
	for s: String in OS.get_cmdline_user_args(): var i := s.find("="); if i > 0: a[s.left(i)] = s.substr(i + 1)
	var path := str(a.get("motion_spec", "")); var more := {"repair": {"rounds": int(a.motion_repair)}} if a.has("motion_repair") else {}; var asked: Variant = Motion3.read_json(path); var to := str(a.get("motion_take", ""))
	var keep := to != "" and str(a.get("motion_install", "")) == "1"
	var r := Motion3.store(to, Motion3.request_of(asked).merged(more, true)) if keep and asked != null else Motion3.compile_file(path, more); var bad: bool = r.has("error"); var f := FileAccess.open(str(a.get("motion_json", "user://motion.json")), FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(Motion3.report(r), "  ", false) + "\n"); f.close()
	if bad: printerr(r.error)
	elif to != "" and not keep and not Motion3.save_take(to, r.take): printerr("cannot write ", to); bad = true
	elif keep: print(Motion3.summary(r))
	quit(2 if bad else 0)
