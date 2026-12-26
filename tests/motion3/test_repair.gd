extends "res://tests/motion3/lib.gd"
## The repair loop against CozyClay's own (ref_repair.mjs): which patches are tried and kept, in which order, what is left of the problems, what the hints'
## patches did (word for word, or as the original says it under a micron of noise: named then); and the small changes for made-up problems on every spec.   License: AGPL-3.0-or-later (godot_clay).   only=name,name  times=1
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Tune := preload("res://addons/godot_clay/motion3/repair_tune.gd")
const Repair := preload("res://addons/godot_clay/motion3/repair.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const TOL := 0.0011               # of a number, a share for those over 1
var takes := []; var results := []

func same(group: String, name: String, got: Variant, want: Variant, tol := 1e-9) -> void: var d := differs(got, want, tol, name); seen(group, "v", 0.0 if d == "" else 1.0, 0.5, d.left(500))
## The problems as [kind, subject, count, severity], a severity within 2 in a hundred as in test_fix.gd.
func groups(name: String, got: Array, want: Array) -> void:
	var row := func(g: Array) -> String: return "%s %s x%d" % [g[0], g[1], int(g[2])]
	same("problems", name, got.map(row), want.map(row))
	if got.size() == want.size(): for i in got.size(): seen("problems", "v", absf(got[i][3] - want[i][3]), 0.05 + 0.02 * absf(want[i][3]), "%s severity of %s: %s, want %s" % [name, row.call(want[i]), got[i][3], want[i][3]])

func task(i: int) -> void:
	var c: Dictionary = takes[i]; var t0 := Time.get_ticks_msec()
	results[i] = Motion3.compile_on(JS.parse(c.sent), Sk.new(load_json("res://addons/godot_clay/motion3/rigs/%s.json" % c.rig)), Scene.from_json(JS.parse(c.scene)), {}, {"rounds": 2, "limitMs": 1e9, "hintLimitMs": 1e9}); results[i].took = Time.get_ticks_msec() - t0

func _init() -> void:
	var ref: Dictionary = load_json(arg("ref")); var only := arg("only").split(",", false)
	if only.is_empty() and arg("part") in ["", "1/2"]: for t: Dictionary in ref.tunes:
		var spec: Dictionary = JS.parse(t.spec)
		for r: Array in t.rows: same("small changes", "%s %s %s" % [t.name, r[0].kind, r[0].get("cause")], Tune.candidates(r[0], spec), r[1]); worst["small changes"].n += 1
	for c: Dictionary in ref.takes: if only.is_empty() or c.name in only: takes.append(c)
	takes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms); takes = share(takes); results.resize(takes.size()); WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, takes.size(), threads(), true))
	for i in takes.size():
		var c: Dictionary = takes[i]; var r: Dictionary = results[i]
		if arg("times") != "": print("[time] %s %d ms (original %d)" % [c.name, r.took, c.ms])
		if r.has("error"): seen("repairs", "v", 1.0, 0.5, "%s: %s" % [c.name, str(r.error).left(300)]); continue
		var a: Dictionary = r.repair; var b: Dictionary = c.repair; same("repairs", c.name, [a.rounds, a.compiles, a.rejected, a.faced], [b.rounds, b.compiles, b.rejected, b.faced]); same("repairs", c.name + " kept", a.applied, b.applied, TOL); same("repairs", c.name + " spec", r.repaired, c.spec, TOL); worst.repairs.n += 1
		groups(c.name, r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count, g.severity]), c.after.groups); var says: Array = r.qa.groups.map(func(g: Dictionary) -> Array: return [g.get("patch"), g.get("patchTried"), g.get("patchChecked")]); worst.get_or_add("hints", {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}).n += 1
		# word for word the original's, or word for word what it writes with its joints 1 micron off
		if differs(says, c.after.patches, 0.02, c.name) != "" and c.others.any(func(o: Array) -> bool: return differs(says, o, 0.02, c.name) == ""): print("[m3 repair] %s: a hint as the original writes it with its joints 1 micron off: %s" % [c.name, differs(says, c.after.patches, 0.02, "")]); continue
		same("hints", c.name, says, c.after.patches, 0.02)
	# what a person could give that is not right
	var idle := {"spec": {"schema": "cozyclay.motion-spec.v1", "fps": 24, "frames": 6, "keys": [{"f": 0, "set": {"root": [0, 1.0, 0]}}]}}
	for x: Variant in [true, {}, {"rounds": "many"}, {"rounds": -3}, {"limitMs": NAN}, {"unless": "x"}, {"rounds": 99, "limitMs": 1}]: var r := Motion3.compile(idle.merged({"repair": x})); seen("odd requests", "v", 0.0 if r.has("repair") else 1.0, 0.5, "%s: %s" % [x, str(r.get("error", "no repair")).left(200)])
	for x: Variant in [false, null, {"rounds": 0}, 5]: seen("odd requests", "v", 0.0 if not Motion3.compile(idle.merged({"repair": x})).has("repair") else 1.0, 0.5, "%s repairs" % [x])
	seen("odd requests", "v", 0.0 if Motion3.compile({"spec": 5, "repair": true}).has("error") else 1.0, 0.5, "no spec"); done("m3 repair")
