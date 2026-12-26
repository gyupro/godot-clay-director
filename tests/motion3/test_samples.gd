extends "res://tests/motion3/lib.gd"
## The sample motions (sample_motions.gd) against CozyClay 3.3.10: the same spec for every place, and every joint of every frame of the takes.
## License: AGPL-3.0-or-later (godot_clay).
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Samples := preload("res://addons/godot_clay/motion3/sample_motions.gd")
var refs := []; var made := []

func work(i: int) -> void: made[i] = Motion3.compile({"spec": Samples.spec_of(refs[i].id, refs[i].place), "model": refs[i].model})

func _init() -> void:
	var d: Dictionary = JS.load_file(arg("ref")); refs = d.takes; made.resize(refs.size()); for m: String in ["x-bot-tpose", "y-bot-tpose"]: Rigs.skeleton_at(m, 1.0)
	seen("specs", "v", 0.0 if JS.json(Samples.SAMPLES) == d.list else 1.0, 0.5, "their names")
	for c: Dictionary in d.specs: var s := JS.json(Samples.spec_of(c.id, c.place)); seen("specs", "v", 0.0 if s == c.text else 1.0, 0.5, "%s %s: %s for %s" % [c.id, c.place, s, c.text])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, refs.size(), threads(), true))
	for i in refs.size():
		var c: Dictionary = refs[i]; var r: Dictionary = made[i]; seen("takes", "v", 1.0 if r.has("error") else 0.0, 0.5, "%s %s" % [c.name, str(r.get("error", "")).left(300)]); if r.has("error"): continue
		seen("takes", "v", absf(r.motion.frames.size() - c.P.size()), 0.0, c.name + " frames"); var far := 0.0
		for f in mini(r.motion.frames.size(), c.P.size()): for j in c.P[f].size(): var p: Array = c.P[f][j]; var x: float = (r.motion.frames[f].s.P[j] - Vector3(p[0], p[1], p[2])).length(); far = maxf(far, x); seen("takes", "p", x, 1e-4, "%s f%d %s" % [c.name, f, r.motion.sk.names[j]])
		var got: Array = r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count]); seen("QA", "v", 0.0 if JS.json(got) == JS.json(c.groups) else 1.0, 0.5, "%s: %s for %s" % [c.name, JS.json(got), JS.json(c.groups)]); print("[m3 samples] %-36s %d frames, %.4f mm, %d issues" % [c.name, r.motion.frames.size(), far * 1000, r.qa.total])
	done("m3 samples")
