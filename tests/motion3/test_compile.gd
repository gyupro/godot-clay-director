extends "res://tests/motion3/lib.gd"
## Whole specs compiled with the fixes off against CozyClay's own frames (ref_compile.mjs), and single frames against the whole.
## License: AGPL-3.0-or-later. Specs compile side by side on threads.   only=name,name  threads=n
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
var cases := []; var results := []; var rigs := {}; var jobs := []
## The search for the easiest roll of an aim key ends on steps of 15 deg * 0.618^12 (key-aim.js golden). The original itself lands a step
## aside when its keys move by a tenth of a micron, so a spec with such a key is held to one step instead of the common 1.7e-4.
const AIM_STEP := 15.0 * 0.0031056

static func pose_off(p: Vector3, r: Basis, wp: Array, wr: Array, at := 0) -> Vector2:
	var d := (p - Vector3(wp[at * 3], wp[at * 3 + 1], wp[at * 3 + 2])).length(); var e := 0.0; var k := at * 9
	for i in 3: for j in 3: e = maxf(e, absf(r[j][i] - wr[k + i * 3 + j]))
	return Vector2(d, e)

## The largest difference between diagnostics (a number within 1e-3 of its size counts as its share), and where.
static func diag_off(got: Variant, want: Variant, where: String) -> Array:
	if want is float:
		if not (got is float or got is int): return [INF, "%s got %s want %s" % [where, got, want]]
		return [absf(got - want) / maxf(1.0, absf(want) / 10.0), "%s got %s want %s" % [where, got, want]]
	if want is String or want is bool: return [0.0 if got == want else INF, "%s got %s want %s" % [where, got, want]]
	if got is Vector3: got = [got.x, got.y, got.z]
	elif got is Basis: got = [0, 1, 2].map(func(i: int) -> Array: return [got.x[i], got.y[i], got.z[i]])
	var worst := [0.0, ""]
	if want is Array:
		if not got is Array or got.size() != want.size(): return [INF, "%s got %s want %s" % [where, got, want]]
		for i in want.size(): var d := diag_off(got[i], want[i], where); if d[0] > worst[0]: worst = d
	elif want is Dictionary:
		if not got is Dictionary: return [INF, "%s got %s want %s" % [where, got, want]]
		for k: String in want: if k != "touched": var d := diag_off(got.get(k), want[k], where + "." + k); if d[0] > worst[0]: worst = d
		if want.has("touched"): return diag_off(got, want.touched, where)
		for k: String in got: if not want.has(k) and not k in ["axes", "rel"]: return [INF, "%s extra %s" % [where, k]]
	return worst

func run(i: int) -> void:
	var c: Dictionary = cases[i]; var sk := Sk.new(rigs[c.rig]); var t0 := Time.get_ticks_usec(); var m := Compile.compile_motion(c.spec, sk, Scene.from_json(c.scene), {"fixes": false}); var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var out := {"p": 0.0, "r": 0.0, "op": 0.0, "or": 0.0, "v": 0.0, "at": "", "ob": "", "dg": "", "ms": ms, "error": m.error, "bad": 0, "tied": 0}; results[i] = out
	if m.error != "": return
	for f in c.frames.size():
		var want: Dictionary = c.frames[f]; var got: Dictionary = m.frames[f]; var s: Sk.State = got.s; var bad := false
		if want.has("ties"): # a finger the original itself lays a step aside: the pose of its own that is nearest
			var least := INF; var near: Dictionary = want
			for t: Dictionary in [want] + want.ties:
				var e := 0.0
				for b in sk.names.size(): e += pose_off(s.P[b], s.R[b], t.P, t.R, b).y
				if e < least: least = e; near = t
			if not is_same(near, want): out.tied += 1; want = want.merged(near, true)
		for b in sk.names.size():
			var d := pose_off(s.P[b], s.R[b], want.P, want.R, b); bad = bad or d.x > 1e-4 or d.y > 1.7e-4
			if d.x > out.p or d.y > out.r: out.at = "f%d %s %s" % [f, sk.names[b], d]
			out.p = maxf(out.p, d.x); out.r = maxf(out.r, d.y)
		for id: String in want.obj:
			var at: Dictionary = Obj.object_pose_at(m, id, f); var d := pose_off(at.pos, at.R, want.obj[id].pos, want.obj[id].R)
			if d.x > out.op or d.y > out["or"]: out.ob = "f%d %s %s" % [f, id, d]
			out.op = maxf(out.op, d.x); out["or"] = maxf(out["or"], d.y)
		var v := diag_off(got.diag, want.diag, "f%d" % f)
		if v[0] > out.v: out.v = v[0]; out.dg = v[1]
		var names := []; for id: String in c.scene.objects.keys().slice(0, 2): names.append_array(["object:%s.top" % id, "object:%s.rim" % id])
		for j in names.size(): out.op = maxf(out.op, (Refs.ref_point(m, f, names[j]) - M.v3(want.refs[j])).length())
		for x: float in want.dist: out.op = maxf(out.op, absf(Refs.ref_distance(m, f, "joint:RightHand", "object:" + want.obj.keys()[0]) - x))
		if bad: out.bad += 1
		if bad and arg("bones") != "" and out.bad <= int(arg("bones")):
			var off := []; for b in sk.names.size(): var d := pose_off(s.P[b], s.R[b], want.P, want.R, b); if d.x > 2e-5 or d.y > 5e-5: off.append("%s %.6f %.6f" % [sk.names[b], d.x, d.y])
			print("[bones] %s %s f%d: %s" % [c.name, c.rig[0], f, ", ".join(off)])

## One frame compiled alone against the original's own frame compiled alone.
func alone(i: int, x: Dictionary) -> void:
	var c: Dictionary = cases[i]; var sk := Sk.new(rigs[c.rig]); var w := Compile.compile_motion(c.spec, sk, Scene.from_json(c.scene), {"window": [x.f, x.f], "fixes": false}); var e := 0.0
	for b in sk.names.size(): e = maxf(e, (w.frames[0].s.P[b] - Vector3(x.P[b * 3], x.P[b * 3 + 1], x.P[b * 3 + 2])).length()) if w.error == "" else INF
	x.off = e

func task(i: int) -> void:
	if jobs[i][1] == null: run(jobs[i][0])
	else: alone(jobs[i][0], jobs[i][1])

func _init() -> void:
	for n: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[n] = load_json("res://addons/godot_clay/motion3/rigs/%s.json" % n)
	var only := arg("only").split(",", false); cases = load_json(arg("ref")).filter(func(c: Dictionary) -> bool: return only.is_empty() or c.name in only); results.resize(cases.size())
	# the slowest specs first, so no thread is left with one at the end
	cases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms); cases = share(cases); results.resize(cases.size())
	var t0 := Time.get_ticks_msec(); var n := threads()
	for i in cases.size():
		jobs.append([i, null]); for x: Dictionary in cases[i].alone: jobs.append([i, x])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, jobs.size(), n, true))
	var ms := 0.0; var frames := 0; var ref_ms := 0.0; var tied := 0
	for i in cases.size():
		var c: Dictionary = cases[i]; var x: Dictionary = results[i]; var g: String = c.name; var what := "%s fix %s" % [c.rig, c.spec.get("fix")]; ms += x.ms; ref_ms += c.ms; frames += c.frames.size(); tied += x.tied
		if x.error != "": seen(g, "v", INF, 0, what + " " + x.error); continue
		var aims: bool = c.spec.get("objects", {}).values().any(func(o: Dictionary) -> bool: return o.get("keys", []).any(func(k: Dictionary) -> bool: return k.has("aim") and not k.has("roll")))
		var rt := deg_to_rad(AIM_STEP) if aims else 1.7e-4; var vt := AIM_STEP if aims else 0.01
		seen(g, "p", x.p, 1e-4, "%s %s (%d frames off)" % [what, x.at, x.bad]); seen(g, "r", x.r, rt, what + " " + x.at); seen(g, "p", x.op, 1e-4, what + " object " + x.ob); seen(g, "r", x["or"], rt, what + " object " + x.ob)
		seen(g, "v", x.v, vt, what + " " + x.dg); for y: Dictionary in c.alone: seen(g, "p", y.off, 1e-4, "%s f%d alone" % [what, y.f])
		worst[g].n += c.frames.size()
	if arg("times") != "": for i in cases.size(): print("[time] %s %s %d ms, original %d" % [cases[i].name, cases[i].rig[0], results[i].ms, cases[i].ms])
	print("[m3 compile] %d frames have a finger on the other side of a tie than the original's first answer (the original's own other pose, to the same tolerances)" % tied)
	print("[m3 compile] %d frames compiled in %.1f s of thread time (original %.1f s), %.1f s on %d threads" % [frames, ms / 1000.0, ref_ms / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0, n])
	done("m3 compile")
