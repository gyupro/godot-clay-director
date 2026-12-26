extends SceneTree
## What scripts keep from one job to the next in a Godot that stays open (addons/godot_clay/cli/stay.gd): every `static var` of the engine must either begin anew or be known to be harmless.
## godot --headless --path . -s res://tests/test_stay.gd
const Stay := preload("res://addons/godot_clay/cli/stay.gd")
const Live := preload("res://addons/godot_clay/cli/live.gd")
var fails := 0
var checks := 0

func _initialize() -> void:
	var files := []; var todo: Array = Live.ENGINE.map(func(s: String) -> String: return s.trim_suffix("/"))
	while todo.size():
		var d: String = todo.pop_back(); for x in DirAccess.get_directories_at(d): todo.append(d + "/" + x)
		for f in DirAccess.get_files_at(d): if f.ends_with(".gd"): files.append(d + "/" + f)
	var n := 0
	for p: String in files:
		var text := FileAccess.get_file_as_string(p); var said := RegEx.create_from_string("(?m)^(?!\\s*#)[^\"#]*?static var ").search_all(text).size(); if said == 0: continue
		var odd := []; var rows := Stay.kept_of(p, odd); n += rows.size(); ok(odd.is_empty(), "%s keeps %s from job to job: does it begin anew (BEGINS in cli/stay.gd) or is it harmless (KEPT)?" % [p, ", ".join(odd)])
		var code: GDScript = load(p); for row: Array in rows:
			var first: Variant = code.get(row[0]); code.set(row[0], row[1]); ok(typeof(code.get(row[0])) == typeof(first), "%s: %s cannot be put back to %s" % [p, row[0], row[1]])
			ok(var_to_str(first) == var_to_str(code.get(row[0])), "%s: %s began with %s, not with %s" % [p, row[0], var_to_str(first).left(60), var_to_str(row[1]).left(60)])
	for table: Dictionary in [Stay.KEPT, Stay.BEGINS]:
		for f: String in table:
			var p: Array = files.filter(func(q: String) -> bool: return q.ends_with("/" + f)); ok(p.size() == 1, "stay.gd names %s, %d files are called that" % [f, p.size()])
			for v: String in table[f]: ok(p.size() == 1 and "static var %s" % v in FileAccess.get_file_as_string(p[0]), "stay.gd names %s of %s, which is not there" % [v, f])
	print("stay: %d checks, %d fails, %d values begin anew" % [checks, fails, n]); quit(1 if fails else 0)
func ok(good: bool, what: String) -> void: checks += 1; if not good: fails += 1; print("FAIL ", what)
