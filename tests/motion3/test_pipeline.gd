extends "res://tests/motion3/lib.gd"
## Whole compiles against CozyClay's own (ref_pipeline.mjs): the joints of every frame, the groups QA reads, its goals, the fixes, observations, timeline,
## probes, search, notes, skills and the spec's id, or the refusal word for word with what was corrected before it. The original makes each take four times
## more with its joints 1 micron off (`others`), and a take here ends as one of three kinds, counted apart in the last line (test_fix.gd says why):
##   exact     the original's take: joints within POS, every reading the same. Nothing is let off.
##   other     the take the original makes under one of those four noises, exact in the same way.
##   unstable  joints no further off than the original's own takes are from each other, and a reading differs only where theirs do (`loose`).
## EXPECTED names each take of the last two kinds, an unstable one with how far off it is (m, rounded up): one that is not on it, is of another kind, or
## has come to be further off than it says there fails.
## License: AGPL-3.0-or-later (godot_clay).   only=name,name  show=6  times=1  long=1 (with the takes over LONGEST)
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Pipe := preload("res://addons/godot_clay/motion3/pipeline.gd")
const Store := preload("res://addons/godot_clay/motion3/spec_store.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const JOINTS := ["Hips", "Spine2", "Head", "LeftArm", "LeftForeArm", "LeftHand", "LeftHandMiddle3", "LeftLeg", "LeftFoot", "LeftToeBase", "RightArm", "RightForeArm", "RightHand", "RightHandMiddle3", "RightLeg", "RightFoot", "RightToeBase"]
const POS := 1e-4                 # m a joint may be off in an exact take
const ALIKE := 1e-5               # m: an unstable take this near is the original's, with another frame named as the highest or lowest of a flat curve
const WRITTEN := 1e-6             # m: the last digit of a length in the reference
const LONGEST := 30000.0          # ms: a take the original itself needs longer for is left out and named: here it takes five times that on one thread
const EXPECTED := {
	"other": [],
	"unstable": {
		"arrive x": 0.00001, "cartwheel x": 0.00001, "cartwheel y": 0.00001, "example2 x": 0.00001, "example2 y": 0.00001, "example3 x": 0.00001,
		"example3 y": 0.00001, "example4 x": 0.00001, "example4 y": 0.00001, "exit x": 0.00016, "exit y": 0.00055, "exitTurned x": 0.00017,
		"exitTurned y": 0.00003, "flipBack x": 0.00001, "flipBack y": 0.00001, "flipFront x": 0.00001, "flipFront y": 0.00001, "good ball y": 0.00001,
		"good carry y": 0.00001, "good cup y": 0.00001, "good limbs y": 0.00001, "good pickup y": 0.00001, "grip y": 0.00001, "gripBoth x": 0.00001, "gripBoth y": 0.00001,
		"idle x": 0.00001, "idle y": 0.00001, "idleBody x": 0.00001, "idleBody y": 0.00001, "kneesWorld x": 0.00001, "kneesWorld y": 0.00001,
		"names x": 0.00001, "names y": 0.00001, "open x": 0.00001, "open y": 0.00001, "openKey x": 0.00001, "openKey y": 0.00001, "placed x": 0.00001,
		"placed y": 0.00001, "smoke y": 0.00001, "smokeKit y": 0.00001, "smokeShort y": 0.00001, "stray x": 0.00001, "stray y": 0.00001, "tempo x": 0.00001, "tempo y": 0.00001,
		"throw x": 0.00001, "throwHigh y": 0.00002, "twoWalks y": 0.00001, "walkInto x": 0.00001, "walkInto y": 0.00001},
}
# A gap that is nothing at all (the flame rides the cigarette's tip: 6.1e-8 m on every frame, in the original too): the frame named as its farthest is
# picked by the last bit of that number. In these takes, at this place, the texts are compared without the frame of a "0 cm"; the rest must be the same.
const LAST_BIT := {"smoke x": "observations.asked[3]", "smoke y": "observations.asked[3]", "smokeKit x": "observations.asked[3]", "smokeKit y": "observations.asked[3]"}
const TOL := 0.0011               # of a reading, a share for those over 1
var rigs := {}; var refs := []; var results := []; var no_frame := RegEx.create_from_string("\\b0 cm f\\d+")

static func by_group(groups: Array) -> Dictionary:
	var out := {}
	for g: Variant in groups:
		var x: Array = g if g is Array else [g.kind, g.subject, g.count, g.severity]; var had: Array = out.get_or_add(Sev.group_key(x[0], x[1]), [0.0, 0.0]); had[0] += x[2]; had[1] += x[3]
	return out
static func same_group(a: Variant, b: Variant) -> bool: return a != null and b != null and a[0] == b[0] and absf(a[1] - b[1]) <= 0.05 + 0.02 * b[1]
static func off(p: Array, q: Array) -> float:
	var most := 0.0
	if p.size() != q.size(): return INF
	for f in p.size(): for j in p[f].size(): most = maxf(most, sqrt(pow(p[f][j][0] - q[f][j][0], 2) + pow(p[f][j][1] - q[f][j][1], 2) + pow(p[f][j][2] - q[f][j][2], 2)))
	return most

func task(i: int) -> void:
	_run(i)
	if arg("times") != "": print("[time] %s %s %d ms (original %d)" % [refs[i].name, refs[i].rig[0], results[i].ms, refs[i].ms])

func _run(i: int) -> void:
	var c: Dictionary = refs[i]; var sent: Variant = JS.parse(c.sent); var sk := Sk.new(rigs[c.rig])
	if c.others.is_empty() and sent is Dictionary: sent.probes = [{"position": "no such bone"}] # a wrong spec: only its refusal is asked for
	var t0 := Time.get_ticks_msec(); var r := Pipe.compile_spec(sent, sk, Scene.from_json(JS.parse(c.scene))); var ms := Time.get_ticks_msec() - t0; var out := {"kind": "take", "bad": [], "p": 0.0, "ms": ms, "own": 0}; results[i] = out
	if c.has("crash"): out.kind = "crash"; out.bad = [] if r.has("error") else ["taken, and the original breaks on it: %s" % c.crash]; return
	if sent is Array and r.has("error"): out.kind = "refused"; out.bad = [] if r.error == "MOTION_SPEC_INVALID: spec must be an object" else [r.error]; return # (test_spec.gd LIST)
	if c.has("error"): out.kind = "refused"; out.bad = ["taken, want: " + c.error] if not r.has("error") else [] if r.error == c.error else [parted(r.error, c.error)]; return
	if r.has("error"): out.bad = ["refused: " + r.error]; return
	var takes: Array = [c] + c.others.filter(func(o: Dictionary) -> bool: return o.has("read")); var strict := []; var best := {}
	for loose: bool in [false, true]:
		for k in takes.size():
			var got := compare(r, sk, c, takes, k, loose)
			if k == 0 and not loose: strict = got.bad; best = got
			if got.bad.is_empty(): out.p = got.p; out.own = k; out.kept = "unstable" if loose else "other" if k else "exact"; out.why = strict; return
			if loose and k == 0: best = got
	out.bad = best.bad; out.p = best.p

func compare(r: Dictionary, sk: Sk, c: Dictionary, takes: Array, k: int, slack: bool) -> Dictionary:
	var want: Dictionary = takes[k]; var bad := []; var most := 0.0; var m: Object = r.motion; var pos := POS; var loose: Array = c.loose if slack else []
	var bit: String = LAST_BIT.get("%s %s" % [c.name, c.rig[0]], "")
	if bit != "":
		loose = loose + [bit]; var at := int(bit.get_slice("[", 1)); var says := [r.observations.asked, want.read.observations.asked].map(func(a: Array) -> String: return no_frame.sub(str(a[at]) if at < a.size() else "nothing", "0 cm", true))
		if says[0] != says[1]: bad.append("%s says %s, want %s" % [bit, says[0], says[1]])
	if slack: for o in takes.size(): if o != k: var far := off(want.P, takes[o].P); if far < INF: pos = maxf(pos, far + WRITTEN)
	var first := ""
	if m.frames.size() != want.P.size(): return {"bad": ["%d frames, want %d" % [m.frames.size(), want.P.size()]], "p": INF}
	for f in want.P.size(): for j in JOINTS.size():
		var p: Array = want.P[f][j]; var d: float = (m.frames[f].s.P[sk.index[JOINTS[j]]] - Vector3(p[0], p[1], p[2])).length(); most = maxf(most, d)
		if d > pos and first == "": first = "f%d %s off by %.6f m" % [f, JOINTS[j], d]
	if first != "": bad.append(first + ", at most %.6f (%.6f allowed)" % [most, pos])
	var a := by_group(r.qa.groups); var b := by_group(want.groups); var own: Array = takes.map(func(t: Dictionary) -> Dictionary: return by_group(t.groups)) if slack else []
	for g: String in a.merged(b): if not same_group(a.get(g), b.get(g)) and not own.any(func(o: Dictionary) -> bool: return same_group(a.get(g), o.get(g)) or (not a.has(g) and not o.has(g))): bad.append("group %s: %s, want %s" % [g, a.get(g), b.get(g)])
	var qa: Dictionary = r.qa.duplicate(); qa.erase("groups"); var search: Variant = r.search
	if search != null: search = search.merged({"ms": 0.0}, true)
	var read := {"qa": qa, "fixed": r.fixed, "observations": r.observations, "timeline": r.timeline, "probes": r.get("probes"), "notes": r.get("notes"), "search": search, "used": r.used}
	for key: String in read: for d in all_differ(read[key], want.read[key], key, loose): bad.append(d)
	if "search" not in ",".join(PackedStringArray(loose)) and Store.spec_id(r.spec) != want.id: bad.append("id %s, want %s" % [Store.spec_id(r.spec), want.id])
	return {"bad": bad, "p": most}

## Every branch of an answer that differs, not only the first.
static func all_differ(got: Variant, want: Variant, where: String, loose: Array) -> Array:
	if want is Dictionary and got is Dictionary:
		var out := []
		for k: String in want: if where + "." + k not in loose: out.append_array(["%s has no %s (%s)" % [where, k, want[k]]] if not got.has(k) else all_differ(got[k], want[k], where + "." + k, loose))
		for k: String in got: if not want.has(k) and where + "." + k not in loose: out.append("%s has a %s of its own (%s)" % [where, k, got[k]])
		return out
	var d := differs(got, want, TOL, where, loose); return [d] if d != "" else []

func parted(a: String, b: String) -> String:
	var x := a.split("\n"); var y := b.split("\n")
	for i in maxi(x.size(), y.size()): if i >= x.size() or i >= y.size() or x[i] != y[i]: return "line %d of %d/%d\n         got  %s\n         want %s" % [i, x.size(), y.size(), x[i] if i < x.size() else "-", y[i] if i < y.size() else "-"]
	return "the same"

func _init() -> void:
	for n: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[n] = load_json("res://addons/godot_clay/motion3/rigs/%s.json" % n)
	var only := arg("only").split(",", false); for c: Dictionary in load_json(arg("ref")): if only.is_empty() or c.name in only: refs.append(c)
	var left := refs.filter(func(c: Dictionary) -> bool: return c.ms > LONGEST and only.is_empty() and arg("long") == ""); refs = refs.filter(func(c: Dictionary) -> bool: return not c in left)
	if left.size() and arg("part") in ["", "1/8"]: print("[m3 pipeline] left out, over %d s in the original itself: %s" % [int(LONGEST / 1000.0), ", ".join(PackedStringArray(left.map(func(c: Dictionary) -> String: return "%s %s (%d s)" % [c.name, c.rig[0], int(c.ms / 1000.0)])))])
	refs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms); refs = share(refs); results.resize(refs.size()); var t0 := Time.get_ticks_msec(); var show := int(arg("show")) if arg("show") != "" else 4; var ms := 0; var ref_ms := 0.0; var bad := 0; var count := {"exact": 0, "other": 0, "unstable": 0}; var far := 0.0; var alike := 0; var lines := []; var fresh := PackedStringArray()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, refs.size(), threads(), true))
	for i in refs.size():
		var x: Dictionary = results[i]; var name := "%s %s" % [refs[i].name, refs[i].rig[0]]; ms += x.ms; ref_ms += refs[i].ms; seen(x.kind, "p", x.p if x.p < INF else 1e9, INF, "")
		if x.has("kept"):
			var listed: String = "other" if name in EXPECTED.other else "unstable" if name in EXPECTED.unstable else "exact"; count[x.kept] += 1
			if x.kept == "unstable": far = maxf(far, x.p); alike += 1 if x.p <= ALIKE else 0
			if x.kept != "exact": lines.append("%s  %s: %.6f m off%s; %s" % [x.kept, name, x.p, " its take of noise seed %d" % x.own if x.own else "", "; ".join(PackedStringArray(x.why)).left(300)])
			if x.kept == "exact" and listed != "exact": fresh.append(name)
			elif listed != x.kept: x.bad = ["%s, and EXPECTED has it as %s" % [x.kept, listed]] + x.why
			elif x.kept == "unstable" and x.p > EXPECTED.unstable[name]: x.bad = ["%.6f m off, worse than the %s m EXPECTED has" % [x.p, EXPECTED.unstable[name]]] + x.why
		seen(x.kind, "v", x.bad.size(), 0.0, name)
		if x.bad.size(): bad += 1; if bad <= 40: print("[m3 pipeline] %s: %d differences%s" % [name, x.bad.size(), "".join(x.bad.slice(0, show).map(func(b: String) -> String: return "\n      " + b.left(700)))])
	print("[m3 pipeline] %d specs, %d differ; thread time %.1f s (original %.1f s), %.1f s" % [refs.size(), bad, ms / 1000.0, ref_ms / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0])
	lines.sort(); for l: String in lines: print("[m3 pipeline] ", l)
	if fresh.size(): print("[m3 pipeline] exact now, to be taken off EXPECTED: ", ", ".join(fresh))
	done("m3 pipeline", "   pipeline: %d takes, exact %d, other take of the original %d, unstable in the original %d (largest difference %.4f m; %d of them to 0.01 mm, only another frame named), fails %d" % [count.exact + count.other + count.unstable, count.exact, count.other, count.unstable, far, alike, bad])
