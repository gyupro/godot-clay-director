extends "res://tests/motion3/lib.gd"
## The tools for a finished motion (spans.gd, thin.gd, key_edit.gd, edit_carry.gd, patch_guard.gd, repair_watch.gd) against CozyClay 3.3.10. Thinning must try the
## same specs in the same order and leave the same one; the rest must answer the same numbers and the same text. Then what only this side has: the watch as
## plain data between two compiles, thinning with a limit on how far the motion may move, and all of it through clay_motion3.gd. Whole jobs: a compile that is
## kept thins its keys as the original's (compile-job.js), one that only measures does not, and posing by hand never comes near it.
## License: AGPL-3.0-or-later (godot_clay).
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Spans := preload("res://addons/godot_clay/motion3/spans.gd")
const Thin := preload("res://addons/godot_clay/motion3/thin.gd")
const KeyEdit := preload("res://addons/godot_clay/motion3/key_edit.gd")
const EditCarry := preload("res://addons/godot_clay/motion3/edit_carry.gd")
const Guard := preload("res://addons/godot_clay/motion3/patch_guard.gd")
const Watch3 := preload("res://addons/godot_clay/motion3/repair_watch.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
var thins := []; var made := []; var jobs := []; var done_jobs := []

func same(group: String, got: String, want: String, what: String) -> void:
	var at := 0
	while at < mini(got.length(), want.length()) and got[at] == want[at]: at += 1
	seen(group, "v", 0.0 if got == want else 1.0, 0.5, "%s: got ...%s  want ...%s" % [what, got.substr(maxi(0, at - 30), 160), want.substr(maxi(0, at - 30), 160)])

func thin_one(i: int) -> void:
	var c: Dictionary = thins[i]; var sk := Rigs.skeleton_at(c.rig, 1.0); var scene := Scene.from_json(JS.parse(c.scene)); var spec: Dictionary = JS.parse(c.spec); var tried := []
	var compile := func(s: Dictionary) -> Dictionary: tried.append(" ".join(PackedStringArray(JS.list(s.get("keys")).map(func(k: Dictionary) -> String: return JS.num(k.f))))); return Pipe.compile_spec(s.duplicate(true), sk, scene)
	var first := Pipe.compile_spec(spec.duplicate(true), sk, scene)
	if first.has("error"): made[i] = {"error": first.error}; return
	var kind := "".join(PackedStringArray(Spans.classify(first.spec, first.motion.baked, first.motion.frame_count).kind.map(func(k: String) -> String: return {"free": "f", "flight": "j", "contact": "c"}[k])))
	var res: Variant = Thin.thin_spec(first.spec, first, compile, {"protect": c.protect, "limitMs": 1e9}); var best: Dictionary = res.result if res != null else first
	made[i] = {"kind": kind, "tried": tried.duplicate(), "removed": res.thinned.removed if res != null else null, "before": res.thinned.before if res != null else null, "after": res.thinned.after if res != null else null, "less": JS.json(res.spec) if res != null else null, "groups": best.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count])}
	if c.name.begins_with("swing"): # ours: the motion may move by so much and no more
		var tight: Variant = Thin.thin_spec(first.spec, first, compile, {"limitMs": 1e9, "within": 0.02}); made[i].tight = 0.0 if tight == null else Thin.rms(first, tight.result); made[i].loose = Thin.rms(first, best); made[i].tight_removed = 0 if tight == null else tight.thinned.removed.size()

## A job of the original as a request here: installing -> install, ifCleanOver -> "ifClean" and `over`.
func job(i: int) -> void:
	var c: Dictionary = jobs[i]; var way: Dictionary = c.way; var req := {"spec": JS.parse(c.spec), "scene": JS.parse(c.scene), "model": "x-bot-tpose"}
	if way.get("installing"): req.install = "ifClean" if way.has("ifCleanOver") else true; req.repair = false
	if way.has("ifCleanOver"): req.over = way.ifCleanOver
	for k: String in ["thin", "lenient", "repair"]: if way.has(k): req[k] = way[k]
	if way.get("installing") and way.get("thin", true): req.thin = {"limitMs": 1e9}
	done_jobs[i] = Motion3.compile(req)

func whole_jobs() -> void:
	for i in jobs.size():
		var c: Dictionary = jobs[i]; var r: Dictionary = done_jobs[i]; seen("whole jobs", "v", 1.0 if r.has("error") or r.get("thinned", {}).has("limitReached") else 0.0, 0.5, "%s: %s" % [c.name, str(r.get("error", "the time limit")).left(300)]); if r.has("error"): continue
		var t: Variant = r.get("thinned"); same("whole jobs", JS.json(t.removed if t != null else null), JS.json(c.removed), c.name + " removed"); same("whole jobs", JS.json([t.kept, t.before, t.after] if t != null else null), JS.json(c.counts), c.name + " counts")
		same("whole jobs", JS.json(r.spec), c.stored, c.name + " spec"); same("whole jobs", JS.json(r.qa.groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count])), JS.json(c.groups), c.name + " QA")
		for k in c.P.size(): for j in c.P[k].size(): var p: Array = c.P[k][j]; seen("whole jobs", "p", (r.motion.frames[k * 8].s.P[j] - Vector3(p[0], p[1], p[2])).length(), 1e-4, "%s f%d %s" % [c.name, k * 8, r.motion.sk.names[j]])
		# ours: whoever asked hears which keys went, what that did to the motion and how to keep them
		if t != null: seen("told", "v", 0.0 if t.moved > 0.0 and "f%d" % t.removed[0] in t.note and "\"thin\": false" in t.note and t.note in Motion3.summary(r) and Motion3.report(r).thinned.moved == t.moved else 1.0, 0.5, c.name + ": " + str(t.note)); if c.way.size() == 1: print("[m3 tools] ", c.name, ": ", t.note)

func bytes(path: String) -> int: return FileAccess.get_file_as_bytes(path).size() if FileAccess.file_exists(path) else -1

func kept_takes() -> void:
	var one: Array = jobs.filter(func(c: Dictionary) -> bool: return c.name == "line, kept"); var miss: Array = jobs.filter(func(c: Dictionary) -> bool: return c.name == "missed, kept"); if one.is_empty() or miss.is_empty(): return
	var good := {"spec": JS.parse(one[0].spec), "repair": false}; var bad := {"spec": JS.parse(miss[0].spec), "repair": false}; var to := "user://m3_tools_test.take"; if FileAccess.file_exists(to): DirAccess.remove_absolute(to)
	var n := func(r: Dictionary) -> int: return r.spec["keys"].size() if not r.has("error") else -1
	var told := func(what: String, ok: bool, more: Variant = "") -> void: seen("kept takes", "v", 0.0 if ok else 1.0, 0.5, "%s %s" % [what, str(more).left(200)])
	var a := Motion3.store(to, bad.merged({"install": "ifClean"})); told.call("the first take goes on, whatever QA says", a.get("stored", false) and Motion3.load_take(to).source.spec["keys"].size() == n.call(a) and n.call(a) < 6, a.get("error", n.call(a)))
	var size := bytes(to); var same_again := Motion3.store(to, bad.merged({"install": "ifClean"})); told.call("no better than what is there: not stored, not thinned", not same_again.get("stored", true) and not same_again.has("thinned") and bytes(to) == size and "not stored" in Motion3.summary(same_again), same_again.get("error", ""))
	var b := Motion3.store(to, good.merged({"install": "ifClean"})); told.call("a clean one goes on", b.get("stored", false) and b.thinned.removed.size() > 0 and Motion3.load_take(to).source.spec["keys"].size() == n.call(b), b.get("error", ""))
	var c := Motion3.store(to, good.merged({"thin": false})); told.call("thin: false keeps every key", c.get("stored", false) and n.call(c) == 6 and not c.has("thinned") and Motion3.load_take(to).source.spec["keys"].size() == 6, c.get("error", ""))
	var worse := Motion3.compile(bad.merged({"install": true, "over": to, "thin": false})); told.call("a worse one that goes on all the same says so", "INSTALL_WORSE" in str(worse.get("installs", {}).get("note", "")), worse.get("installs", worse.get("error")))
	var none := Motion3.store(to, bad.merged({"install": "ifClean", "over": "user://no_such.take", "thin": false})); told.call("over a file that is not there: the first one, no note", none.get("stored", false) and not none.installs.has("note"), none.get("installs", none.get("error")))
	var f := FileAccess.open(to, FileAccess.WRITE); f.store_string("no take"); f.close(); var junk := Motion3.store(to, bad.merged({"install": "ifClean", "thin": false})); told.call("over a file nobody can read: goes on, with a note", junk.get("stored", false) and "could not be measured" in str(junk.installs.get("note", "")), junk.get("installs", junk.get("error")))
	var hurried := Motion3.compile(good.merged({"install": true, "thin": {"limitMs": 0}})); told.call("the time limit is named", hurried.get("thinned", {}).get("limitReached", false) and n.call(hurried) == 6 and "limit of 0 s" in hurried.thinned.note, hurried.get("thinned", hurried.get("error")))
	var held := Motion3.compile(good.merged({"thin": {"within": 0.0}})); told.call("within 0: nothing goes", n.call(held) == 6 and not held.has("thinned"), held.get("thinned", held.get("error")))
	var spared := Motion3.compile(good.merged({"install": true, "thin": {"protect": [16, 32, 48, 64]}})); told.call("protected frames stay", n.call(spared) == 6, spared.get("thinned", spared.get("error")))
	for odd: Dictionary in [{"install": "yes"}, {"install": 1}, {"thin": "no"}, {"thin": {"witin": 0.02}}, {"thin": {"within": "2 cm"}}, {"thin": {"within": -1}}, {"thin": {"protect": 24}}]: told.call("refused: %s" % JS.json(odd), Motion3.compile(good.merged(odd)).has("error"))
	told.call("a place nobody can write to is an error", Motion3.store("user://no/such/folder/x.take", good.merged({"thin": false})).has("error")); DirAccess.remove_absolute(to)

## Posing by hand must never lose a key unasked: nothing in posing/ reaches the compiler's door or the thinning, over any number of preloads.
func posing_stays_clear() -> void:
	var seen_files := {}; var next := []; var find := RegEx.create_from_string("res://[\\w./-]+\\.gd")
	for f: String in DirAccess.get_files_at("res://addons/godot_clay/motion3/posing"): if f.ends_with(".gd"): next.append("res://addons/godot_clay/motion3/posing/" + f)
	seen("posing", "v", 0.0 if next.size() > 5 else 1.0, 0.5, "%d files of posing/" % next.size())
	while next.size():
		var f: String = next.pop_back(); if seen_files.has(f): continue
		seen_files[f] = true; for m: RegExMatch in find.search_all(FileAccess.get_file_as_string(f)): next.append(m.get_string())
	for f: String in ["thin.gd", "clay_motion3.gd"]: seen("posing", "v", 1.0 if seen_files.has("res://addons/godot_clay/motion3/" + f) else 0.0, 0.5, "posing/ reaches " + f)

func keys(d: Dictionary) -> void:
	var stored: Dictionary = JS.parse(d.stored); var scene := Scene.from_json(JS.parse(d.scene)); var skills: Dictionary = JS.parse(d.skillObjects); var before := JS.json(stored)
	for c: Dictionary in d["keys"]:
		var r := KeyEdit.key_object(stored, scene, JS.parse(c.args), skills); same("object keys", r.get("error", JS.json(r)), c.get("error", c.get("text", "")), c.args)
	same("object keys", JS.json(stored), before, "the spec it was given stays as it was"); same("object keys", KeyEdit.key_object({"frames": 10}, {}, {"objectId": "x", "frame": 1}).get("error", ""), d.bare.error, "nothing at all")
	for a: Dictionary in [{"objectId": "cup", "frame": 33, "pos": [0, 1], "aim": [0, 1, 0]}, {"objectId": "cup", "frame": 33, "pos": [0, "1", 0], "aim": [0, 1, 0]}, {"objectId": "cup", "frame": 33, "pos": [0, 1, 0], "rot": [0, 0, 1]}, {"objectId": "gate", "frame": 33, "rot": [0, 1]}, {"objectId": null, "frame": 1}, {"frame": "x", "objectId": "cup"}]:
		seen("odd input", "v", 0.0 if KeyEdit.key_object(stored, scene, a, skills).has("error") else 1.0, 0.5, JS.json(a))

func watches(list: Array) -> void:
	for n in list.size():
		var w: RefCounted = Watch3.new(); var stored: RefCounted = Watch3.new()
		for k in list[n].size():
			var c: Dictionary = JS.parse(list[n][k][0]); same("notes", JS.json(w.note(c)), list[n][k][1], "line %d compile %d" % [n, k])
			if n % 4 == 0: stored = Watch3.of(JS.parse(JS.json(stored.state()))); same("notes from a file", JS.json(stored.note(c)), list[n][k][1], "line %d compile %d" % [n, k])
	seen("notes from a file", "v", Watch3.of("junk").lines.size() + Watch3.of(null).lines.size(), 0.0, "junk is an empty watch")

func through_the_door() -> void:
	var req: Dictionary = JS.load_file("res://demo/moves/take_hold.json"); var r := Motion3.compile(req); var to := [-0.3, 1.15, 0.4]
	var e := Motion3.key_object(req, r, {"objectId": "tumbler", "frame": 78, "pos": to, "aim": [0, 1, 0]}); seen("from code", "v", 1.0 if e.has("error") else 0.0, 0.5, str(e.get("error", "")))
	if e.has("error"): return
	var after := Motion3.compile(e.request); seen("from code", "v", 1.0 if after.has("error") else 0.0, 0.5, str(after.get("error", "")).left(300))
	if after.has("error"): return
	var pose: Variant = Obj.object_pose_at(after.motion, "tumbler", 78); seen("from code", "p", (pose.pos - Vector3(to[0], to[1], to[2])).length(), 1e-4, "the tumbler is where its new key says at f78, and %d issues" % after.qa.total)
	seen("from code", "v", float(after.qa.total), 0.0, "take_hold with one key moved by hand: %s" % JS.json(after.qa.groups).left(300))
	var bad := Motion3.key_object(req, r, {"objectId": "counter", "frame": 78, "angle": 3}); seen("from code", "v", 0.0 if "counter" in str(bad.get("error", "")) else 1.0, 0.5, "the counter is refused")
	var cut: Dictionary = r.take.duplicate(); cut["edit"] = [{"id": "a", "sourceStart": 0, "sourceEnd": 60, "speed": 2.0}, {"id": "b", "sourceStart": 61, "sourceEnd": int(cut.frameCount) - 1, "speed": 1.0}]
	var on := EditCarry.onto(cut, after.take); seen("from code", "v", 0.0 if JS.same(on.take.edit, cut.edit) and "kept the timing edit" in on.note and not after.take.has("edit") else 1.0, 0.5, "the timing edit goes onto the next take")
	seen("from code", "v", 0.0 if JS.same(EditCarry.onto(r.take, after.take), {"take": after.take}) else 1.0, 0.5, "no edit, no change")
	var swing := thins.filter(func(c: Dictionary) -> bool: return c.name == "line x"); if swing.size():
		var plain := {"spec": JS.parse(swing[0].spec)}; var whole := Motion3.compile(plain); var t := Motion3.compile(plain.merged({"install": true})); seen("from code", "v", 0.0 if not whole.has("thinned") and t.has("thinned") and t.thinned.after < t.thinned.before and t.qa.problems <= whole.qa.problems and Motion3.report(t).has("thinned") and Motion3.report(t).spec["keys"].size() == t.thinned.after else 1.0, 0.5, "a compile to be kept: %s" % JS.json(t.get("thinned", t.get("error"))))

func _init() -> void:
	var d: Dictionary = load_json(arg("ref")); thins = d.thin; made.resize(thins.size()); jobs = d.jobs; done_jobs.resize(jobs.size()); for c: Dictionary in thins: Rigs.skeleton_at(c.rig, 1.0)
	keys(d); for c: Dictionary in d.carry: same("timing edit", JS.json(EditCarry.carry(JS.parse(c.edit), int(c.from), int(c.to))), c.text, "%s to %d" % [c.edit.left(200), c.to])
	for c: Dictionary in d.patch: same("patches", JS.json(Guard.too_broad(JS.parse(c.patch))), JS.json(c.broad), c.patch.left(200))
	for c: Dictionary in d.small: seen("patches", "v", 1.0 if Guard.small_key(JS.parse(c.before), JS.parse(c.after)) != c.small else 0.0, 0.5, "small " + c.after.left(300)); same("patches", JS.json(Guard.kept_fill(JS.parse(c.before), JS.parse(c.after))), c.kept, c.after.left(200))
	seen("odd input", "v", 1.0 if Guard.small_key({"keys": 3}, {"keys": 3}) or Guard.kept_fill(null, {"keys": 3}) != null else 0.0, 0.5, "keys that are no list"); watches(d.watch)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(thin_one, thins.size(), threads(), true))
	for i in thins.size():
		var c: Dictionary = thins[i]; var m: Dictionary = made[i]; seen("thinning", "v", 1.0 if m.has("error") else 0.0, 0.5, "%s %s" % [c.name, str(m.get("error", ""))]); if m.has("error"): continue
		for k: String in ["kind", "tried", "removed", "before", "after", "groups"]: same("thinning", JS.json(m[k]), JS.json(c[k]), "%s %s" % [c.name, k])
		same("thinning", str(m.less), str(c.less), c.name + " spec")
		if m.has("tight"): seen("within", "p", m.tight, 0.02, "%s: %d keys go, the motion moves %.0f mm (all that QA lets go: %d keys, %.0f mm)" % [c.name, m.tight_removed, m.tight * 1000, m.removed.size(), m.loose * 1000]); print("[m3 tools] ", c.name, ": %d keys within 20 mm: %.0f mm; all QA lets go: %d keys, %.0f mm" % [m.tight_removed, m.tight * 1000, m.removed.size(), m.loose * 1000])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, jobs.size(), threads(), true)); whole_jobs(); kept_takes(); posing_stays_clear()
	through_the_door(); done("m3 tools")
