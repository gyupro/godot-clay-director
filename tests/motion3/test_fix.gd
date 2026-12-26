extends "res://tests/motion3/lib.gd"
## The auto-fixes against CozyClay's own (ref_fix.mjs): each spec with every fix on and with each fix that did something alone: the report,
## the time map, the joints of every frame, the flights and the groups QA reads after them. A take ends as one of three kinds, counted apart in the last line:
##   exact     the original's take: joints within POS, the time map within MAP, every reading the same. Nothing is let off.
##   other     the original's OTHER take of the same spec, exact in the same way: the one it makes itself when its joints move by 1 micron (`forks`).
##   unstable  not exact, and no further off than the original is from itself when its keys move by 2 microns (0.0002 deg): the joints and the time map at
##             most as far as it moved in this very take (`slack`), a reading within what it read itself (`slack`, `shaken`, `forks`).
## Why the last two exist: the fixes choose between moves (an elbow turned to one side or the other, a wrist twisted by +8.01 or -8.02 deg) and repeat on
## their own result. Where two moves cost the same to a millionth, the last bits of a float decide, and Godot's Vector3 has 32 bits where JavaScript has 64.
## The original has no single answer there, so the port cannot equal it. EXPECTED names each such take, an unstable one with how far off it
## is (m, rounded up): a take that is not on it, is of another kind, or has come to be further off than it says there fails.
## License: AGPL-3.0-or-later. Takes run side by side on threads.   only=name,name  runs=all,reach  times=1  show=3  long=1  dump=file.json (the takes that fail)
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Names := preload("res://addons/godot_clay/motion3/qa/check_names.gd")
const QaOf := preload("res://addons/godot_clay/motion3/fix/qa_of.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const JOINTS := ["Hips", "Spine2", "Head", "LeftArm", "LeftForeArm", "LeftHand", "LeftHandMiddle3", "LeftLeg", "LeftFoot", "LeftToeBase", "RightArm", "RightForeArm", "RightHand", "RightHandMiddle3", "RightLeg", "RightFoot", "RightToeBase"]
const POS := 1e-4                 # m a joint may be off in an exact take
const MAP := 0.002                # frames a retimed key may be off in an exact take
const WRITTEN := 1e-6             # m: the last digit of a length in the reference
const NO_MAP := 1e8               # `slack` says so where the original makes a time map in one take and none in the other
# A take that alone runs for two to three minutes on its one thread, longer than a part may hold a machine others wait for: left out and named, unless long=1.
const LONG := ["chaos6 y all"]
const EXPECTED := {
	"other": ["arms x self", "arms y all", "arms y self", "chaos6 y all", "door y retime"],
	"unstable": {
		"arms x all": 0.00529, "box y retime": 0.00064, "chaos1 x all": 0.00005, "chaos1 y all": 0.00018, "chaos1 y self": 0.0013, "chaos2 x all": 0.00001,
		"chaos3 x retime": 0.00016, "chaos3 y all": 0.00104, "chaos3 y ballistic": 0.00001, "chaos3 y clear": 0.00001, "chaos3 y penetration": 0.00001,
		"chaos3 y self": 0.00801, "chaos3 y slide": 0.00001, "chaos4 y all": 0.00011, "chaos4 y clear": 0.00001, "chaos4 y penetration": 0.00001,
		"chaos4 y self": 0.00001, "chaos4 y slide": 0.00001, "chaos5 y all": 0.00975, "chaos6 x all": 0.00014, "chaos6 x retime": 0.00031, "crate2 y all": 0.00055,
		"crate2 y reach": 0.00011, "drift x retime": 0.00099, "leaps2 x retime": 0.00001, "leaps2 x spin": 0.00001, "leaps3 x all": 0.03644,
		"leaps3 x ballistic": 0.00001, "leaps3 x retime": 0.21836, "leaps3 x self": 0.00001, "leaps3 x spin": 0.00001, "limbs y all": 0.00011,
		"people y all": 0.00089, "sink x reach": 0.00001, "sink x self": 0.00001, "sink y reach": 0.00001, "sink y retime": 0.00007, "sink y self": 0.00001,
		"sink y slide": 0.00001, "sockets y all": 0.00037, "sockets y retime": 0.00084, "tote x all": 0.00011, "tote y all": 0.00017,
		"twins x retime": 0.00012, "wrists y all": 0.00065},
}
var takes := []; var results := []; var rigs := {}; var fail_takes := 0

## The groups of a QA by kind and subject: [count, severity], what fell on one key summed.
static func by_group(groups: Array) -> Dictionary:
	var out := {}
	for g: Variant in groups:
		var x: Array = g if g is Array else [g.kind, g.subject, g.count, g.severity]; var had: Array = out.get_or_add(Sev.group_key(x[0], x[1]), [0.0, 0.0]); had[0] += x[2]; had[1] += x[3]
	return out

## Whether two groups read as the same: as many, as bad.
static func same_group(a: Variant, b: Variant) -> bool: return a != null and b != null and a[0] == b[0] and absf(a[1] - b[1]) <= 0.05 + 0.02 * b[1]

## Whether a value lies within what the original read itself: numbers between its smallest and largest, all else as one of them.
static func within(got: Variant, own: Array, tol: float) -> bool:
	if own.any(func(v: Variant) -> bool: return differs(got, v, tol, "") == ""): return true
	if got is String:
		# a text with numbers in it ("severity 927.99 -> 935.67"): the same words, each number between the original's own
		var alike := own.filter(func(v: Variant) -> bool: return v is String and _number.sub(v, "#", true) == _number.sub(got, "#", true)); var nums := func(s: String) -> Array: return _number.search_all(s).map(func(x: RegExMatch) -> float: return x.get_string().to_float())
		return alike.size() > 1 and within(nums.call(got), alike.map(nums), tol)
	# a dictionary or a list: of the original's own answers those of the same shape, each value between theirs
	if got is Dictionary: var like := own.filter(func(v: Variant) -> bool: return v is Dictionary and v.has_all(got.keys()) and got.has_all(v.keys())); return like.size() > 1 and got.keys().all(func(k: String) -> bool: return within(got[k], like.map(func(v: Dictionary) -> Variant: return v[k]), tol))
	if got is Array: var like := own.filter(func(v: Variant) -> bool: return v is Array and v.size() == got.size()); return like.size() > 1 and range(got.size()).all(func(i: int) -> bool: return within(got[i], like.map(func(v: Array) -> Variant: return v[i]), tol))
	if not (got is float or got is int) or not own.all(func(v: Variant) -> bool: return v is float or v is int): return false
	return got >= own.min() - tol * maxf(1.0, absf(own.min())) and got <= own.max() + tol * maxf(1.0, absf(own.max()))

func task(i: int) -> void:
	var c: Dictionary = takes[i].c; var want: Dictionary = takes[i].want; var sk := Sk.new(rigs[c.rig]); var raw: Dictionary = c.spec.duplicate(); raw.fix = want.fix; var spec := Names.name_checks(raw)
	var t0 := Time.get_ticks_usec(); var m := Compile.compile_motion(spec, sk, Scene.from_json(c.scene)); var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var out := compare(m, sk, want, false); out.kind = "exact"; var strict: Array = out.bad
	for k in want.get("forks", []).size(): if out.bad.size(): out = compare(m, sk, want.merged(want.forks[k], true), false); out.kind = "other"; out.fork = k + 1
	if out.bad.size(): out = compare(m, sk, want, true); out.kind = "unstable"; out.why = strict
	for k in want.get("forks", []).size(): if out.bad.size(): out = compare(m, sk, want.merged(want.forks[k], true), true); out.kind = "unstable"; out.why = strict; out.fork = k + 1
	if out.bad.size() and arg("dump") != "": out.dump = {"name": c.name, "rig": c.rig, "run": takes[i].k, "fixed": m.fixed, "P": m.frames.map(func(f: Variant) -> Array: return JOINTS.map(func(j: String) -> Array: var q: Vector3 = f.s.P[sk.index[j]]; return [q.x, q.y, q.z])), "groups": QaOf.qa_of(m).groups.map(func(g: Dictionary) -> Array: return [g.kind, g.subject, g.count, g.severity])}
	results[i] = out; results[i].ms = ms

## What differs. loose: against what the original makes of the take itself when its keys or joints move by microns.
func compare(m: Compile.Motion, sk: Sk, want: Dictionary, loose: bool) -> Dictionary:
	var out := {"bad": [], "p": 0.0, "own": 0.0, "ms": 0.0}; var bad: Array = out.bad
	if m.error != "": bad.append(m.error); return out
	var pos := POS; var map := MAP; var slack: Array = want.get("slack", []) if loose else []; var others: Array = slack + (want.get("forks", []) if loose else []); var unmapped := false
	for x: Dictionary in slack:
		pos = maxf(pos, x.p + WRITTEN); out.own = maxf(out.own, x.p)
		if x.map >= NO_MAP: unmapped = true
		else: map = maxf(map, x.map)
	for k: String in want.fixed.merged(m.fixed):
		var d := differs(m.fixed.get(k), want.fixed.get(k), 0.0011, k)
		if d != "" and not (loose and within(m.fixed.get(k), [want.fixed.get(k)] + others.map(func(x: Dictionary) -> Variant: return x.fixed.get(k)), 0.0011)): bad.append(d)
	if (want.map == null) != (m.time_map == null):
		if not unmapped: bad.append("time map %s" % m.time_map)
	elif want.map != null: for f in want.map.size(): var x: float = m.time_map.call(float(f)); if absf(x - want.map[f]) > map: bad.append("time map f%d %.4f, want %.4f (%.4f allowed)" % [f, x, want.map[f], map]); break
	var first := ""
	for f in want.P.size(): for j in JOINTS.size():
		var p: Array = want.P[f][j]; var off: float = (m.frames[f].s.P[sk.index[JOINTS[j]]] - Vector3(p[0], p[1], p[2])).length(); out.p = maxf(out.p, off)
		if off > pos and first == "": first = "f%d %s off by %.6f m" % [f, JOINTS[j], off]
	if first != "": bad.append(first + ", at most %.6f (%.6f allowed)" % [out.p, pos])
	if want.groups == null: return out
	var moved := {}; for k: String in m.flight_moved: moved[k] = m.flight_moved[k].size()
	for x: Array in [["moved", moved], ["runs", m.flight_runs]]: if not within(x[1], [want[x[0]]] + others.map(func(s: Dictionary) -> Variant: return s[x[0]]), 0): bad.append("flight %s %s, want %s" % [x[0], x[1], want[x[0]]])
	var a := by_group(QaOf.qa_of(m).groups); var b := by_group(want.groups); var own: Array = (others.map(func(x: Dictionary) -> Dictionary: return by_group(x.groups)) + want.get("shaken", []).map(by_group)) if loose else []
	for k: String in a.merged(b):
		if same_group(a.get(k), b.get(k)): continue
		var read: Array = ([b] + own).map(func(x: Dictionary) -> Array: return x.get(k, [0.0, 0.0])); var got: Array = a.get(k, [0.0, 0.0])
		var lows := [read.map(func(x: Array) -> float: return x[0]), read.map(func(x: Array) -> float: return x[1])]
		if not loose or got[0] < lows[0].min() or got[0] > lows[0].max() or got[1] < lows[1].min() * 0.98 - 0.05 or got[1] > lows[1].max() * 1.02 + 0.05: bad.append("group %s: %s, want %s%s" % [k, a.get(k), b.get(k), ", the original itself %s" % [read] if loose else ""])
	return out

static func _named(t: Dictionary) -> String: return "%s %s %s" % [t.c.name, t.c.rig[0], t.k]

func _init() -> void:
	for n: String in ["x-bot-tpose", "y-bot-tpose"]: rigs[n] = load_json("res://addons/godot_clay/motion3/rigs/%s.json" % n)
	var only := arg("only").split(",", false); var kinds := arg("runs").split(",", false); var shown := int(arg("show")) if arg("show") != "" else 3
	for c: Dictionary in load_json(arg("ref")): if only.is_empty() or c.name in only: for k: String in c.runs: if kinds.is_empty() or k in kinds: takes.append({"c": c, "k": k, "want": c.runs[k]})
	var left := takes.filter(func(t: Dictionary) -> bool: return _named(t) in LONG and only.is_empty() and arg("long") == ""); takes = takes.filter(func(t: Dictionary) -> bool: return not t in left)
	if left.size() and (arg("part") == "" or arg("part").begins_with("1/")): print("[m3 fix] left out, minutes on one thread each (long=1 runs them): ", ", ".join(PackedStringArray(left.map(_named))))
	takes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.want.ms > b.want.ms); takes = share(takes); results.resize(takes.size())
	var t0 := Time.get_ticks_msec(); var n := threads(); var ms := 0.0; var ref_ms := 0.0; var count := {"exact": 0, "other": 0, "unstable": 0}; var far := 0.0; var lines := {"other": [], "unstable": []}; var fresh := PackedStringArray()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, takes.size(), n, true))
	for i in takes.size():
		var t: Dictionary = takes[i]; var x: Dictionary = results[i]; var name := "%s %s %s" % [t.c.name, t.c.rig[0], t.k]; ms += x.ms; ref_ms += t.want.ms; seen(t.k, "p", x.p, INF, ""); worst[t.k].n += 1
		var listed: String = "other" if name in EXPECTED.other else "unstable" if name in EXPECTED.unstable else "exact"
		if x.bad.is_empty() and x.kind != "exact":
			count[x.kind] += 1
			if x.kind == "unstable": far = maxf(far, x.p)
			lines[x.kind].append("%s: %s" % [name, "noise seed %d, %.6f m off it" % [t.want.forks[x.fork - 1].seed, x.p] if x.kind == "other" else "%.6f m off%s, the original from itself %.6f m; %s" % [x.p, " its take of noise seed %d" % t.want.forks[x.fork - 1].seed if x.has("fork") else "", x.own, "; ".join(PackedStringArray(x.why)).left(160)]])
			if listed != x.kind: x.bad = ["%s, and EXPECTED has it as %s" % ["the original's other take" if x.kind == "other" else "unstable", listed]] + x.get("why", [])
			elif x.kind == "unstable" and x.p > EXPECTED.unstable[name]: x.bad = ["%.6f m off, worse than the %s m EXPECTED has" % [x.p, EXPECTED.unstable[name]]] + x.get("why", [])
		elif x.bad.is_empty():
			count.exact += 1
			if listed != "exact": fresh.append(name)
		if x.bad.size(): worst[t.k].bad.append("\n   %s: %d differences" % [name, x.bad.size()] + "".join(x.bad.slice(0, shown).map(func(b: String) -> String: return "\n      " + b.left(500)))); fail_takes += 1
		if arg("times") != "": print("[time] %s %d ms (original %d)" % [name, x.ms, t.want.ms])
	for k: String in lines: lines[k].sort(); for l: String in lines[k]: print("[m3 fix] %s  %s" % [k, l])
	if arg("dump") != "": FileAccess.open(arg("dump"), FileAccess.WRITE).store_string(JSON.stringify(results.filter(func(x: Dictionary) -> bool: return x.has("dump")).map(func(x: Dictionary) -> Dictionary: return x.dump)))
	if fresh.size(): print("[m3 fix] exact now, to be taken off EXPECTED: ", ", ".join(fresh))
	print("[m3 fix] thread time %.1f s (original %.1f s), %.1f s on %d threads" % [ms / 1000.0, ref_ms / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0, n])
	done("m3 fix", "   fix: %d takes, exact %d, other take of the original %d, unstable in the original %d (largest difference %.4f m), fails %d" % [takes.size(), count.exact, count.other, count.unstable, far, fail_takes])
