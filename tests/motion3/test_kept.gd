extends "res://tests/motion3/lib.gd"
## A take that is kept is repaired and then thinned without being asked, as motion.compile does it (ref_kept.mjs): the same character stored three times in a row
## and once with repair: false, through store() and the file it leaves. The rounds, what was tried and kept, what is skipped the next time, the keys that went,
## the stored spec and what is left of the problems must be the original's (or what it answers with its joints a micron off: named then).
## License: AGPL-3.0-or-later (godot_clay).   only=name,name   long=1 (LONG=1 for run.sh): also the two characters whose compiles take minutes
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const LONG := ["good limbs y", "tempo y"]
const TOL := 0.0011               # of a number, a share for those over 1: as in test_repair.gd
var takes := []; var results := []

func path_of(i: int) -> String: return "user://m3_kept_%d.take" % i
func drop(path: String) -> void: if FileAccess.file_exists(path): DirAccess.remove_absolute(path)

func task(i: int) -> void:
	var c: Dictionary = takes[i]; drop(path_of(i)); var out := []
	for more: Dictionary in [{}, {}, {}, {"repair": false}]:
		var t0 := Time.get_ticks_msec(); var r := Motion3.store(path_of(i), {"spec": JS.parse(c.sent), "scene": JS.parse(c.scene), "model": c.rig, "thin": {"limitMs": 1e9}}.merged(more)); r.took = Time.get_ticks_msec() - t0; out.append(r)
	out.append(Motion3.load_take(path_of(i))); drop(path_of(i)); results[i] = out

func row(r: Dictionary) -> Dictionary:
	var a: Variant = r.get("repair"); return {"repair": [a.rounds, a.compiles, a.rejected, a.faced, a.applied.map(func(p: Dictionary) -> Array: return [p.kind, p.subject, p.patch]), a.get("skipped")] if a != null else null,
		"removed": r.thinned.removed if r.has("thinned") else null, "stored": r.spec, "groups": r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count])}

func told(what: String, ok: bool, more: Variant = "") -> void: seen("told", "v", 0.0 if ok else 1.0, 0.5, "%s %s" % [what, str(more).left(300)])

func _init() -> void:
	var only := arg("only").split(",", false); for c: Dictionary in load_json(arg("ref")): if only.is_empty() or c.name in only: takes.append(c)
	if only.is_empty() and arg("long") != "1": takes = takes.filter(func(c: Dictionary) -> bool: return not c.name in LONG); print("[m3 kept] left out, minutes long (LONG=1): ", ", ".join(PackedStringArray(LONG)))
	takes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms); takes = share(takes); results.resize(takes.size()); for c: Dictionary in takes: Rigs.skeleton_at(c.rig, 1.0)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, takes.size(), threads(), true))
	for i in takes.size():
		var c: Dictionary = takes[i]; var said := []
		for k in 4:
			var r: Dictionary = results[i][k]; var what := "%s, time %d" % [c.name, k + 1]; if r.has("error"): seen("kept", "v", 1.0, 0.5, "%s: %s" % [what, str(r.error).left(300)]); continue
			var a: Variant = r.get("repair"); told(what + ": ended by the clock, not comparable", not (a != null and a.get("limitReached", false) or r.get("thinned", {}).has("limitReached")))
			var got := row(r); var want: Dictionary = c.steps[k]; want.erase("asked"); var d := differs(got, want, TOL, what)
			if d != "": for n in c.others.size():
				var o: Dictionary = c.others[n][k]; o.erase("asked"); if differs(got, o, TOL, what) == "": print("[m3 kept] %s: as the original answers with its joints 1 micron off: %s" % [what, d.left(200)]); d = ""; break
			seen("kept", "v", 0.0 if d == "" else 1.0, 0.5, d.left(500)); said.append("%.1f s" % (r.took / 1000.0))
			# ours: the answer says what repair did and how long it took
			var line := Motion3.summary(r); if a == null: told(what + ": repair: false is silent", not "repair" in line, line); continue
			told(what + ": says it", a.has("ms") and (a.faced.is_empty() or ("nothing it tried helped" in line or "skipped" in line) and a.applied.is_empty() or "%d change" % a.applied.size() in line and " s, " in line), line)
			if k == 0: print("[m3 kept] ", c.name, ": ", line.left(400))
		var last: Dictionary = results[i][4]; var third: Dictionary = results[i][2]; if third.has("repair"): told(c.name + ": what nothing helped against is in the file", last.has("fruitless") == (third.repair.applied.is_empty() and third.repair.faced.size() > 0))
		print("[m3 kept] %-16s stored four times in %s" % [c.name, ", ".join(PackedStringArray(said))])
	if only.size() or takes.is_empty(): done("m3 kept"); return
	var quick: Dictionary = takes[-1]; var plain := {"spec": JS.parse(quick.sent), "scene": JS.parse(quick.scene), "model": quick.rig}
	for quiet: Dictionary in [{}, {"install": false}, {"install": "never"}, {"install": true, "lenient": true, "thin": false}]: var r := Motion3.compile(plain.merged(quiet)); told("no repair for %s" % JS.json(quiet), not r.has("error") and not r.has("repair"), r.get("error", ""))
	var asked := Motion3.compile(plain.merged({"install": true, "thin": false, "repair": {"rounds": 1}})); told("asked rounds win over the default", asked.has("repair") and asked.repair.rounds <= 1, asked.get("error", "")); told("repair: \"no\" is refused", Motion3.compile(plain.merged({"repair": "no"})).has("error"))
	done("m3 kept")
