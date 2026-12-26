extends SceneTree
## The compiled part of the movement (native/clay_rs) against the same calculation in GDScript: every take is made twice, once with each, and has to be the same
## to the last bit: bodies, checks, notes. Tells how long each took.   License: AGPL-3.0-or-later (godot_clay).
##   godot --headless --path . -s res://tests/motion3/test_native.gd -- [moves] [cases[:3/8]] [whole[:3/8]] [threads] [film:truck ...] [only=name] [size=0.8]
## cases: poses alone; whole: the same with their fixes and checks (both after run.sh refs compile); threads: many takes at once, a body for each; size: of the bodies in moves
const Native := preload("res://addons/godot_clay/native/native.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const MOVES := ["demo/motion3_demo.json", "demo/moves/walk_turn.json", "demo/moves/sit_stand.json", "demo/moves/arms_up.json", "demo/moves/turn_on_spot.json", "demo/moves/take_hold.json"]
var fails := 0
var sum := [0.0, 0.0]

func _initialize() -> void:
	var sets := []; var only := ""; var size := 1.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("only="): only = a.substr(5)
		elif a.begins_with("size="): size = float(a.substr(5))
		else: sets.append(a)
	if Native.core() == null: print("[native] no library: bash native/build.sh"); quit(1); return
	for s: String in sets if sets.size() else ["moves"]:
		if s == "moves":
			for f: String in MOVES:
				if only != "" and not only in f: continue
				var d: Dictionary = JS.parse(FileAccess.get_file_as_string("res://" + f)); _both(f.get_file().get_basename(), _whole.bind(d.spec, Rigs.model_at(d.get("model", "x-bot-tpose"), size), d.get("scene")))
		elif s.begins_with("cases") or s.begins_with("whole"): _cases(s.substr(6), only, s.begins_with("whole"))
		elif s == "threads": _threads()
		elif s.begins_with("film:"): _film(s.substr(5))
	if sum[0] == 0.0: fails += 1; print("[native] nothing was compared")
	print("[native] DONE fails=%d   %.1f s in GDScript, %.1f s compiled: %.1f times" % [fails, sum[0], sum[1], sum[0] / maxf(sum[1], 1e-3)]); Native._core = null; quit(1 if fails else 0)

func _whole(spec: Dictionary, model: String, scene: Variant, own := false) -> Variant:
	var r: Dictionary = Pipe.compile_spec(spec.duplicate(true), Rigs.new_skeleton(model) if own else Rigs.skeleton_for(model), Scene.read(scene.duplicate(true) if scene != null else null)); if not r.get("motion"): return r
	return {"frames": _bodies(r.motion.frames), "rest": r.keys().filter(func(k: String) -> bool: return not k in ["motion", "spec", "ms"]).map(func(k: String) -> Array: return [k, _plain(r[k])])}
static func _bodies(frames: Array) -> Array: return frames.map(func(f: Dictionary) -> Array: return [f.s.P, f.s.R])
## The same without what has no value of its own (objects, functions).
static func _plain(v: Variant) -> Variant:
	if v is Object or v is Callable: return null
	if v is Dictionary: var out := {}; for k: Variant in v: out[k] = _plain(v[k]); return out
	return v.map(_plain) if v is Array else v
## Every move on two threads, all at once and each with a body of its own, against the scripts one after the other.
func _threads() -> void:
	var jobs := MOVES.map(func(f: String) -> Callable: var d: Dictionary = JS.parse(FileAccess.get_file_as_string("res://" + f)); return _whole.bind(d.spec, d.get("model", "x-bot-tpose"), d.get("scene"), true)); jobs += jobs
	_both("%d threads" % jobs.size(), func() -> Variant:
		if not Native.on: return jobs.map(func(j: Callable) -> Variant: return j.call())
		return jobs.map(func(j: Callable) -> Thread: var t := Thread.new(); t.start(j); return t).map(func(t: Thread) -> Variant: return t.wait_to_finish()))
func _cases(part: String, only: String, whole := false) -> void:
	var file := "res://out/test/motion3/compile.json"
	if not FileAccess.file_exists(file): print("[native] no cases to compare: bash tests/motion3/run.sh refs compile"); fails += 1; return
	var all: Array = JS.load_file(ProjectSettings.globalize_path(file)); var p := part.split("/") if part != "" else PackedStringArray(["1", "1"])
	for i in all.size():
		var c: Dictionary = all[i]; if i % int(p[1]) != int(p[0]) - 1 or only != "" and not only in c.name: continue
		if whole: _both("%s %s, whole" % [c.rig, c.name], _whole.bind(c.spec, c.rig, c.scene)); continue
		_both("%s %s" % [c.rig, c.name], func() -> Variant: var m: Object = Compile.compile_motion(c.spec.duplicate(true), Rigs.skeleton_for(c.rig), Scene.from_json(c.scene.duplicate(true)), {"fixes": false}); return {"error": m.error, "frames": _bodies(m.frames), "diag": m.frames.map(func(f: Dictionary) -> Variant: return _plain(f.get("diag")))})
func _film(film: String) -> void:
	var play: GDScript = load("res://demo/cozy/kit/play.gd")
	_both("film " + film, func() -> Variant:
		var p: Object = play.new(); var why: String = p.open(film); if why == "": why = p.rehearse(true)
		var secs := RegEx.create_from_string(", [\\d.]+ s$"); return {"why": why, "report": p.report.map(func(t: String) -> String: return secs.sub(t, "")), "takes": p.cast.keys().map(func(id: String) -> Array: return [id, p.cast[id].take.rot, p.cast[id].take.hips, _plain(p.cast[id].take.objects)])})
func _both(name: String, make: Callable) -> void:
	var t0 := Time.get_ticks_usec(); Native.on = false; var a: Variant = make.call(); var t1 := Time.get_ticks_usec(); Native.on = true; var b: Variant = make.call(); var t2 := Time.get_ticks_usec()
	var off := [0.0, "", 0]; _differ(a, b, "", off); if off[2]: fails += 1
	sum[0] += (t1 - t0) / 1e6; sum[1] += (t2 - t1) / 1e6
	print("[native] %s %-34s %7.2f s -> %6.2f s   %s" % ["ok  " if off[2] == 0 else "FAIL", name.left(34), (t1 - t0) / 1e6, (t2 - t1) / 1e6, "the same" if off[2] == 0 else "%d values differ, most %s at %s" % [off[2], str(off[0]), str(off[1]).left(150)]])
static func _differ(a: Variant, b: Variant, at: String, off: Array) -> void:
	if typeof(a) != typeof(b): _note(INF, "%s: %s | %s" % [at, str(a).left(50), str(b).left(50)], off); return
	if a is Dictionary:
		if a.keys() != b.keys(): _note(INF, "%s keys" % at, off); return
		for k: Variant in a: _differ(a[k], b[k], "%s.%s" % [at, k], off)
	elif a is Array or a is PackedVector3Array or a is PackedFloat32Array or a is PackedFloat64Array:
		if a.size() != b.size(): _note(INF, "%s: %d | %d long" % [at, a.size(), b.size()], off); return
		if not a is Array and a.to_byte_array() == b.to_byte_array(): return
		for i in a.size(): _differ(a[i], b[i], "%s[%d]" % [at, i], off)
	elif var_to_bytes(a) != var_to_bytes(b):
		if is_same(a, b) or a is float and is_nan(a) and is_nan(b) or (a is float or a is Vector3) and a == b: return          # -0.0 and 0.0 are one number
		var d: float = absf(a - b) if a is float or a is int else (a - b).length() if a is Vector3 else maxf((a.x - b.x).length(), maxf((a.y - b.y).length(), (a.z - b.z).length())) if a is Basis else INF
		if d > 0.0 or not (a is Basis): _note(d, "%s: %s | %s" % [at, str(a).left(50), str(b).left(50)], off)
static func _note(d: float, text: String, off: Array) -> void:
	off[2] += 1
	if d > off[0] or off[1] == "": off[0] = d; off[1] = text
