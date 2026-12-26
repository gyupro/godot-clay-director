extends "res://tests/motion3/lib.gd"
## The texts and the measuring (describe.gd, report.gd, delta.gd, beats.gd, sightline.gd, shot_framing.gd) against CozyClay 3.3.10. Texts must be the same letter
## by letter, cameras stand within 0.1 mm, frames and ids must be the same. Then what only this side has: describe says what this port added, and the examples it
## gives compile.   License: AGPL-3.0-or-later (godot_clay).
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Describe := preload("res://addons/godot_clay/motion3/describe.gd")
const Topics := preload("res://addons/godot_clay/motion3/schema/topics.gd")
const Report := preload("res://addons/godot_clay/motion3/report.gd")
const Delta := preload("res://addons/godot_clay/motion3/delta.gd")
const Beats := preload("res://addons/godot_clay/motion3/beats.gd")
const Sight := preload("res://addons/godot_clay/motion3/sightline.gd")
const Framing := preload("res://addons/godot_clay/motion3/shot_framing.gd")
var takes := []; var made := []

func same(group: String, got: String, want: String, what: String) -> void:
	var at := 0
	while at < mini(got.length(), want.length()) and got[at] == want[at]: at += 1
	seen(group, "v", 0.0 if got == want else 1.0, 0.5, "%s: got ...%s  want ...%s" % [what, got.substr(maxi(0, at - 40), 160), want.substr(maxi(0, at - 40), 160)])

func said(r: Dictionary) -> String: return "error: " + str(r.error) if r.has("error") else JS.json(r)
func vec(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])

func texts(d: Dictionary) -> void:
	for c: Dictionary in d.describe: same("describe", said(Describe.describe(c.ask.get("topic"), c.ask.get("name"), false)), c.text, JS.json(c.ask))
	for c: Dictionary in d.many: same("several topics", said(Describe.describe_many(JS.parse(c.list), false)), c.text, c.list)
	same("describe", JS.json(Topics.ACTIONS), d.docs, "what each action takes")
	for i in d.fits.size():
		var c: Dictionary = d.fits[i]; var a: Dictionary = JS.parse(c.a); var before := JS.json(a); same("answers", JS.json(Report.brief_of(a)), c.brief, "brief %d" % i)
		same("answers", JS.json(Report.fit_flagged(a, int(c.budget)) if c.flag else Report.fit(a, int(c.budget))), c.text, "%d to %d bytes" % [i, c.budget]); same("answers", JS.json(a), before, "%d: the answer it was given stays as it was" % i)
	for i in d.pages.size(): var c: Dictionary = d.pages[i]; same("pages", JS.json(Report.page(JS.parse(c.parts), "s", c.part, int(c.from), int(c.budget))), c.text, "%d %s from %d" % [i, c.part, c.from])
	for i in d.deltas.size(): same("delta", JS.json(Delta.of(JS.parse(d.deltas[i].a), JS.parse(d.deltas[i].b), "base")), d.deltas[i].text, str(i))
	for c: Dictionary in d.verdicts: same("verdict", JS.json(Delta.verdict(JS.parse(c.on), JS.parse(c.qa))), c.text, c.on.left(80))

func work(i: int) -> void:
	var c: Dictionary = takes[i]; made[i] = Pipe.compile_spec(JS.parse(c.spec), Rigs.skeleton_at("x-bot-tpose", 1.0), Scene.from_json(JS.parse(c.scene)))

func camera(what: String, got: Dictionary, want: Dictionary) -> void:
	for k: String in ["eye", "lookAt"]: seen("held camera", "p", (got[k] - vec(want[k])).length(), 1e-4, "%s %s" % [what, k])
	seen("held camera", "r", absf(got.chosen - want.chosen), 0.01, what + " angle"); seen("held camera", "v", absf(got.lensFactor - want.lensFactor), 0.0, what + " lens"); missed(what, got, want)
func missed(what: String, got: Dictionary, want: Dictionary) -> void: for k: String in ["hidden", "outOfFrame"]: same("what it misses", JS.json(got[k]), JS.json(want[k]), "%s %s" % [what, k])

func measure(c: Dictionary, r: Dictionary) -> void:
	seen("takes", "v", 1.0 if r.has("error") else 0.0, 0.5, "%s %s" % [c.name, str(r.get("error", "")).left(200)]); if r.has("error"): return
	var m: Variant = r.motion
	for a: Dictionary in c.actions: same("beats", JS.json(Beats.action_frames(m, a.range[0], a.range[1])), a.text, c.name + " actions")
	for b: Dictionary in c.beats: same("beats", JS.json(Beats.beat_frames(JS.parse(b.at))), b.text, c.name + " frames")
	for t: Dictionary in c.trace:
		var want: Dictionary = JS.parse(t.text); var got := Beats.trace_series(m, JS.parse(c.full), t.range[0], t.range[1]); same("curves", JS.json([got.range, got.series.map(func(s: Dictionary) -> Array: return [s.name, s.color, s.unit])]), JS.json([want.range, want.series.map(func(s: Dictionary) -> Array: return [s.name, s.color, s.unit])]), c.name)
		# both are rounded to 1 mm: a value that lies on the edge may go the other way
		for i in mini(got.series.size(), want.series.size()): for f in want.series[i]["values"].size():
			var x: Variant = got.series[i]["values"][f]; var y: Variant = want.series[i]["values"][f]; seen("curves", "p", absf(x - y) if x != null and y != null else 0.0 if x == y else 1.0, 0.00101, "%s %s %d" % [c.name, want.series[i].name, f])
	for e: Dictionary in c.cams: var b := Sight.blockers_at(m, vec(e.eye), int(e.f), e.focus.map(func(w: Dictionary) -> Dictionary: return {"p": vec(w.p), "own": w.own})); same("sight", JS.json([b.share, b.by]), JS.json([e.share, e.by]), "%s f%d" % [c.name, e.f])
	for i in c.held.size():
		var h: Dictionary = c.held[i]; var joints: Variant = Framing.placed_joints(m, {"position": [0, 0, 0], "yaw": 0}, h.who) if h.who != null else null; var got: Variant = Framing.fit_held(m, h.frames, h.opts, joints); camera("%s %d" % [c.name, i], got, h.cam)
		missed("%s %d moved" % [c.name, i], Framing.held_issues(m, {"eye": vec(h.cam.eye) + Vector3(0.8, 0, 0), "lookAt": vec(h.cam.lookAt)}, h.frames, h.opts, joints), h.off)

## Ours: describe names what this port added, its examples are specs that compile, and the frames of a sheet come straight from an answer.
func ours(d: Dictionary) -> void:
	var ms := func(what: String, run: Callable) -> void: var t0 := Time.get_ticks_usec(); run.call(); print("[m3 texts] %-28s %.0f ms" % [what, (Time.get_ticks_usec() - t0) / 1000.0])
	var some: Dictionary = made[0]; var held: Dictionary = takes[0].held[0]
	ms.call("describe essentials", func() -> void: Describe.describe("essentials")); ms.call("describe objects", func() -> void: Describe.describe("objects")); ms.call("six frames of a take", func() -> void: Beats.of(some)); ms.call("one line of sight", func() -> void: Sight.blockers_at(some.motion, vec(takes[0].cams[0].eye), int(takes[0].cams[0].f), takes[0].cams[0].focus.map(func(w: Dictionary) -> Dictionary: return {"p": vec(w.p), "own": w.own})))
	ms.call("a camera that stands still", func() -> void: Framing.fit_held(some.motion, held.frames, held.opts, null))
	for w: Array in [["fix", "easeGrip"], ["essentials", "turnFrom"], ["essentials", "easeGrip"], ["channels", "\"rest\""], ["spec", "turnFrom"]]: seen("ours", "v", 0.0 if w[1] in JS.json(Describe.describe(w[0])) and not w[1] in JS.json(Describe.describe(w[0], null, false)) else 1.0, 0.5, "describe %s says %s" % w)
	for i in d.examples.size():
		var e: Dictionary = d.examples[i]; var r := Pipe.compile_spec(Topics.SPEC_EXAMPLES[i].spec.duplicate(true), Rigs.skeleton_at("x-bot-tpose", 1.0), Scene.from_json(JS.parse(e.scene))); seen("examples", "v", 1.0 if r.has("error") else 0.0, 0.5, "%s: %s" % [e.name, str(r.get("error", "")).left(300)]); if r.has("error"): continue
		same("examples", JS.json(r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count])), e.groups, e.name);
		var b := Beats.of(r); seen("ours", "v", absf(b.frames.size() - 6), 0.0, "%s: six frames, %s" % [e.name, JS.json(b.picks)]); print("[m3 texts] %s: %s; frames %s" % [e.name, " / ".join(PackedStringArray(Report.brief_of({"qa": r.qa}))), JS.json(b.frames)])

func _init() -> void:
	var t0 := Time.get_ticks_msec(); var mark := func(what: String) -> void: print("[m3 texts] %5.1f s  %s" % [(Time.get_ticks_msec() - t0) / 1000.0, what])
	var d: Dictionary = load_json(arg("ref")); takes = d.takes; made.resize(takes.size()); Rigs.skeleton_at("x-bot-tpose", 1.0)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, takes.size(), threads(), true)); mark.call("takes compiled"); texts(d); mark.call("texts")
	for i in takes.size(): measure(takes[i], made[i])
	mark.call("measured"); ours(d); mark.call("ours"); done("m3 texts")
