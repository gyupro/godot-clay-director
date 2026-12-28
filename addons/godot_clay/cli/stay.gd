extends SceneTree
## Runs the jobs of clay.sh and demo/cozy/run.sh. A job is a script that extends Node and has   func run(given: PackedStringArray) -> int   (the exit code).
## License: AGPL-3.0-or-later (godot_clay).
##   godot .. -s res://addons/godot_clay/cli/stay.gd -- res://addons/godot_clay/cli/stage_cli.gd stage_scene=..      one job, then Godot ends
##   godot .. -s res://addons/godot_clay/cli/stay.gd -- stay=C:/project/out/.stay/numbers idle=600                 stays open: reading all the scripts takes longer than most jobs
## Who hands it jobs is bin/stay.sh; what lies in the folder is told there. After each job everything is as in a Godot just started: what scripts keep, what hangs in the tree,
## the renderer's settings. It ends by itself: after `idle` seconds without a job, when a file of the engine has changed, when nobody waits for its job any more, after MOST jobs.
const Live := preload("res://addons/godot_clay/cli/live.gd")
const MOST := 200
const MEMORY := 2_000_000_000          # bytes
const GONE := 15          # seconds without a sign of who gave the job
const ALONE := 75          # the exit code of a job that needs a Godot of its own; bin/stay.sh starts one
## What scripts may keep from job to job: made of nothing but the engine's own files, or found again by all that it was made from.
const KEPT := {
	"cli/live.gd": ["room", "read"], "cli/card.gd": ["_packs"], "look/clay_effects.gd": ["_atlas"], "look/clay_look.gd": ["_shaders", "_globals_ready", "_room", "_dfg"], "look/clay_patterns.gd": ["_textures"], "motion3/correct.gd": ["_sides"], "motion3/figure/joints.gd": ["_read"],
	"motion3/qa/floor.gd": ["_regions"], "motion3/v64.gd": ["_bits", "_trig", "_exps", "_tans", "_pows"], "stage/commands.gd": ["_schemas", "sheet_url"],
	"motion3/object_pose.gd": ["_compile"], "motion3/rigs/adapt.gd": ["_x_bot", "_ref"], "motion3/rigs/templates.gd": ["_all", "_names"], "native/native.gd": ["on", "_core", "_asked"], "stage/attach.gd": ["_take"], "build/sculpt_node.gd": ["_kept", "_points"], "build/shape_store.gd": ["on", "_code"],
	"stage/build/stage_set.gd": ["_far"], "stage/build/thing_nodes.gd": ["_see_through"], "stage/kits.gd": ["_kits"], "stage/nfc.gd": ["_dec", "_comp", "_ccc"], "stage/schema.gd": ["_patterns"],
	"kit/mannequin.gd": ["_ball", "_made"]}
## What a script begins with when that is more than an empty list or a plain number.
const BEGINS := {"shots/direction.gd": {"look_body": {"x-bot-tpose": 0.943}}, "shots/ids.gd": {"maker": Callable()}, "stage/elements.gd": {"world_name": "room", "world": "WORLDS.room"}}
var folder := ""
var _files := {}          # {engine file: when it was changed last}
var _kept := {}          # {script: [[name, what it began with], ..]}
var _signals := {}
var _nodes := []
var _job := ""          # the one that runs
var _seen := ["", 0]          # the last sign of who gave it, and when it came
var _env := {}
var _beating := Thread.new()
var _over := false

func _initialize() -> void:
	var given := OS.get_cmdline_user_args(); var opts := {}
	if given.is_empty(): printerr("stay.gd: which job? -- res://..job.gd [key=value ..]"); quit(2); return
	if not given[0].begins_with("stay="): await process_frame; quit(await _do(given[0], given.slice(1))); return
	for s in given: opts[s.get_slice("=", 0)] = s.substr(s.find("=") + 1)
	folder = opts.stay; await process_frame; await _stay(float(opts.get("idle", "600")))
	DirAccess.remove_absolute(folder + "/ready"); _over = true; _beating.wait_to_finish(); quit()

func _do(path: String, given: PackedStringArray) -> int:
	var code := load(path) as GDScript; if code == null or not code.can_instantiate(): printerr("stay.gd: %s does not compile" % path); return 1
	var job: Node = code.new(); root.add_child(job); var r: int = await job.run(given); job.free(); return r

# ------------------------------------------------------------------ staying open
func _stay(idle: float) -> void:
	for f in DirAccess.get_directories_at(folder): _sweep(folder + "/" + f)
	for d in Live.ENGINE + ["res://project.godot"]: _look(d.trim_suffix("/"))
	for s in get_signal_list(): _signals[s.name] = get_signal_connection_list(s.name)
	_nodes = root.get_children(); _beating.start(_beat); _rest(true); _write("ready", str(OS.get_process_id())); var free_since := Time.get_ticks_msec(); var n := 0
	while Time.get_ticks_msec() - free_since < idle * 1000.0:
		await create_timer(0.02).timeout
		var text := FileAccess.get_file_as_string(folder + "/job") if FileAccess.file_exists(folder + "/job") else ""; if not text.ends_with("\nend\n"): continue
		# its name; x,y of the window; names and values of the environment up to an empty line; the job's script; its arguments; end
		var rows := text.split("\n").slice(0, -2); var id := rows[0]; DirAccess.remove_absolute(folder + "/job"); _write("taken", id)
		if _changed(): DirAccess.remove_absolute(folder + "/ready"); _write("done", id + " again"); return
		var i := rows.find("", 2); _surround(rows.slice(2, i)); n += 1; Live.room = "res://out/.stay/%s/live_%d/" % [folder.get_file(), n]; _rest(false, rows[1])
		var log := folder + "/log"; var from := _length(log); _seen = ["", Time.get_ticks_msec()]; _job = id; process_frame.connect(_is_wanted)
		var code := await _do(rows[i + 1], rows.slice(i + 2)); process_frame.disconnect(_is_wanted); _job = ""; _forget(); await process_frame; _rest(true)
		_write("said", _piece(log, from).replace(Live.room, "res://")); var last := n >= MOST or OS.get_static_memory_usage() > MEMORY
		if last: DirAccess.remove_absolute(folder + "/ready")
		DirAccess.remove_absolute(folder + "/lock"); _write("done", "%s %s" % [id, "alone" if code == ALONE else str(code)]); if last: return
		if DirAccess.dir_exists_absolute(folder + "/live_%d" % n): _sweep(folder + "/live_%d" % n)
		free_since = Time.get_ticks_msec()
## The environment of who asked: what scenes and figures read from it.
func _surround(rows: PackedStringArray) -> void:
	var now := {}; for s in rows: now[s.get_slice("=", 0)] = s.substr(s.find("=") + 1)
	for k: String in _env: if not now.has(k): OS.unset_environment(k)
	for k: String in now: OS.set_environment(k, now[k])
	_env = now
## Between two jobs the window is out of sight and nothing is drawn.
func _rest(yes: bool, at := "") -> void:
	OS.low_processor_usage_mode = yes; if DisplayServer.get_name() == "headless": return
	var p := at.split(","); DisplayServer.window_set_position(Vector2i(int(p[0]), int(p[1])) if p.size() == 2 else Vector2i(-32000, -32000))
## A thread of its own: it lives also while a job computes for minutes, and ends the program when it is told to.
func _beat() -> void:
	var n := 0
	while not _over:
		n += 1; if n % 10 == 1: _write("beat", str(n))
		var stop := FileAccess.get_file_as_string(folder + "/stop").strip_edges() if FileAccess.file_exists(folder + "/stop") else ""
		if stop != "" and (stop == "all" or stop == _job): _end()
		OS.delay_msec(100)
func _is_wanted() -> void:
	var now := Time.get_ticks_msec(); if now - int(_seen[1]) < 1000: return
	var sign := FileAccess.get_file_as_string(folder + "/here"); if sign.begins_with(_job) and sign != _seen[0]: _seen = [sign, now]
	elif now - int(_seen[1]) > GONE * 1000: _end()
func _end() -> void: DirAccess.remove_absolute(folder + "/ready"); DirAccess.remove_absolute(folder + "/stop"); OS.kill(OS.get_process_id())

## Everything as it was before the first job.
func _forget() -> void:
	for c in root.get_children(): if not c in _nodes: c.free()
	for s: String in _signals: for c: Dictionary in get_signal_connection_list(s): if not c.callable in _signals[s].map(func(k: Dictionary) -> Callable: return k.callable): disconnect(s, c.callable)
	for p: String in _files:
		if not p.ends_with(".gd") or not ResourceLoader.has_cached(p): continue
		if not _kept.has(p): _kept[p] = kept_of(p)
		for row: Array in _kept[p]: (load(p) as GDScript).set(row[0], row[1].duplicate() if row[1] is Array or row[1] is Dictionary else row[1])
	if ResourceLoader.has_cached("res://addons/godot_clay/look/clay_look.gd"): load("res://addons/godot_clay/look/clay_look.gd").ensure_globals(true)
	var q := "rendering/lights_and_shadows/"; var get := func(k: String) -> Variant: return ProjectSettings.get_setting_with_override(q + k)
	RenderingServer.directional_shadow_atlas_set_size(get.call("directional_shadow/size"), get.call("directional_shadow/16_bits")); RenderingServer.directional_soft_shadow_filter_set_quality(get.call("directional_shadow/soft_shadow_filter_quality")); RenderingServer.positional_soft_shadow_filter_set_quality(get.call("positional_shadow/soft_shadow_filter_quality"))
	Engine.max_fps = 0; Engine.time_scale = 1.0; paused = false
## The names a script keeps between two calls that have to begin anew, with what they begin with. What is worked out once and never changes (searches, tables) stays: `odd` gets the names of
## all the others that begin with something this cannot read; tests/test_stay.gd looks through them.
static func kept_of(p: String, odd := []) -> Array:
	var out := []; var said: Array = []; var own := {}; for k: String in KEPT: if p.ends_with("/" + k): said = KEPT[k]
	for k: String in BEGINS: if p.ends_with("/" + k): own = BEGINS[k]
	for m in RegEx.create_from_string("(?m)(?:^|; )static var (\\w+)\\s*(:\\s*[\\w.\\[\\], ]+)?(?::?=\\s*(.*?))?\\s*(?:##?\\s.*)?(?:$|(?=; static var))").search_all(FileAccess.get_file_as_string(p)):
		var name := m.get_string(1); var v := m.get_string(3)
		if name in said: continue
		if own.has(name): out.append([name, (load(p) as GDScript).get_script_constant_map()[own[name].get_slice(".", 0)][own[name].get_slice(".", 1)] if own[name] is String and "." in own[name] else own[name]])
		elif v == "": out.append([name, null])
		elif v in ["{}", "[]", "null", "true", "false", "\"\""] or v.is_valid_float(): out.append([name, str_to_var(v)])
		elif not v.begins_with("RegEx.create_from_string(") and v != "Mutex.new()": odd.append(name)
	return out

# ------------------------------------------------------------------ files
func _look(p: String) -> void:
	if not DirAccess.dir_exists_absolute(p): _files[p] = FileAccess.get_modified_time(p); return
	for f in DirAccess.get_files_at(p): _files[p + "/" + f] = FileAccess.get_modified_time(p + "/" + f)
	for d in DirAccess.get_directories_at(p): _look(p + "/" + d)
## A file that was read has changed. What Godot has not read yet it reads as it is then.
func _changed() -> bool:
	for p: String in Live.read: if FileAccess.get_modified_time(p) != Live.read[p]: return true
	for p: String in _files: if (not p.get_extension() in ["gd", "gdshader", "gdshaderinc", "tscn", "tres", "uid", "md", "sh"] or ResourceLoader.has_cached(p)) and FileAccess.get_modified_time(p) != _files[p]: return true
	return false
func _write(name: String, text: String) -> void:
	var to := folder + "/" + name; var f := FileAccess.open(to + ".new", FileAccess.WRITE); if f == null: return
	f.store_string(text); f.close()
	for i in 100:
		if DirAccess.rename_absolute(to + ".new", to) == OK: return
		OS.delay_msec(5)          # somebody reads it just now
func _length(p: String) -> int:
	var f := FileAccess.open(p, FileAccess.READ); return f.get_length() if f != null else 0
func _piece(p: String, from: int) -> String:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null: return ""
	f.seek(from); return f.get_buffer(f.get_length() - from).get_string_from_utf8()
func _sweep(p: String) -> void:
	for d in DirAccess.get_directories_at(p): _sweep(p + "/" + d)
	for f in DirAccess.get_files_at(p): DirAccess.remove_absolute(p + "/" + f)
	DirAccess.remove_absolute(p)
