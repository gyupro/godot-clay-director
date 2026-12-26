extends SceneTree
## Shared by the motion3 tests: args, JSON, comparison and the exit code (the number of failed groups).   License: AGPL-3.0-or-later.
var fails := 0
const THREADS := 7

## A script error ends the test's own code without quitting: stop there instead of waiting for the time limit. keep=1 goes on and counts them, to see
## every one in a run; such a run fails all the same.
class Watch extends Logger:
	static var errors := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_SCRIPT: return
		errors += 1
		if not "keep=1" in OS.get_cmdline_user_args(): OS.kill(OS.get_process_id())

func _initialize() -> void: pass
static func _static_init() -> void: OS.add_logger(Watch.new())
var worst: Dictionary = {}     # group -> {n, p, r, v, bad}

func arg(key: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with(key + "="): return a.substr(key.length() + 1)
	return ""

## How many threads to run takes on: past about THREADS Godot's editor build waits on its own memory counters and gets slower.
func threads() -> int: return clampi(int(arg("threads")) if arg("threads") != "" else THREADS, 1, maxi(1, OS.get_processor_count() - 2))

## part=2/4: the second of four like shares of a long set (every fourth from the second on; the lists are sorted by how long each takes), so that no single
## run holds the machine for long. Without it the whole list.
func share(list: Array) -> Array:
	var p := arg("part").split("/", false)
	if p.size() != 2: return list
	var n := maxi(1, int(p[1])); return range(int(p[0]) - 1, list.size(), n).map(func(i: int) -> Variant: return list[i])

func load_json(path: String) -> Variant:
	var t := FileAccess.get_file_as_string(path); assert(t != "", "no such file: " + path)
	return JSON.parse_string(t)

## Largest difference of kind "p" (m), "r" (rotation matrix element) or "v" (a returned value) seen by a group.
func seen(group: String, kind: String, diff: float, tol: float, what: String) -> void:
	var w: Dictionary = worst.get_or_add(group, {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []})
	if is_nan(diff): diff = INF
	w[kind] = maxf(w[kind], diff); w.read = w.get("read", 0) + 1
	if diff > tol and w.bad.size() < (int(arg("most")) if arg("most") != "" else 4): w.bad.append("%s %s off by %s" % [what, kind, String.num_scientific(diff)])

func done(tag: String, note := "") -> void:
	if Watch.errors: print("[%s] FAIL %d script errors" % [tag, Watch.errors]); fails += 1
	for g: String in worst:
		var w: Dictionary = worst[g]; var ok: bool = w.bad.is_empty(); fails += 0 if ok else 1
		print("[%s] %s %-14s %4d %s  pos %.7f m  rot %.7f  value %.7f%s" % [tag, "ok  " if ok else "FAIL", g, w.n if w.n else w.get("read", 0), "cases" if w.n else "readings", w.p, w.r, w.v, "" if ok else "   " + "; ".join(PackedStringArray(w.bad))])
	print("[%s] DONE fails=%d%s" % [tag, fails, note]); quit(mini(fails, 100))

const DEGREES := ["WRIST", "KNEE", "ELBOW", "FLIP", "FINGER_ROM"]
const RATIOS := ["DROP", "FLOAT", "SPIN", "LOAD"]
static var _number := RegEx.create_from_string("-?\\d+(\\.\\d+)?")

## How far a value of this kind may be off: 0.1 mm of the body's own tolerance and the rounding to 4 decimals on top.
static func tol_of(kind: String) -> float: return 0.06 if kind in DEGREES else 0.01 if kind in RATIOS else 2.5e-4

## True when two texts say the same, each number within one unit of its last digit.
static func same_text(a: String, b: String) -> bool:
	if a == b: return true
	var x := _number.search_all(a); var y := _number.search_all(b)
	if x.size() != y.size() or _number.sub(a, "#", true) != _number.sub(b, "#", true): return false
	for i in x.size():
		var p := x[i].get_string(); var q := y[i].get_string(); var digits := maxi(p.length() - p.find(".") - 1 if "." in p else 0, q.length() - q.find(".") - 1 if "." in q else 0)
		if absf(p.to_float() - q.to_float()) > 1.01 * pow(10.0, -digits): return false
	return true

## Where got differs from want past tol (a share for numbers over 1), or "". loose: the readings the original itself has as ties.
static func differs(got: Variant, want: Variant, tol: float, where: String, loose := []) -> String:
	if where in loose: return ""
	if want == null: return "" if got == null else "%s got %s want null" % [where, got]
	if want is String: return "" if got is String and same_text(got, want) else "%s got %s want %s" % [where, got, want]
	if want is bool: return "" if got is bool and got == want else "%s got %s want %s" % [where, got, want]
	if want is int or (want is float and got is int): return "" if (got is int or got is float) and got == want else "%s got %s want %s" % [where, got, want]
	if want is float: return "" if (got is float or got is int) and absf(got - want) <= tol * maxf(1.0, absf(want)) else "%s got %s want %s" % [where, got, want]
	if want is Array:
		if got is Array and got.size() != want.size() and want.size() > 4:
			var i := 0
			while i < mini(got.size(), want.size()) and differs(got[i], want[i], tol, "", loose) == "": i += 1
			return "%s has %d entries, want %d; they part at %d: got %s want %s" % [where, got.size(), want.size(), i, got[i] if i < got.size() else "nothing", want[i] if i < want.size() else "nothing"]
		if not got is Array or got.size() != want.size(): return "%s got %s want %s" % [where, got, want]
		for i in want.size(): var d := differs(got[i], want[i], tol, "%s[%d]" % [where, i], loose); if d != "": return d
		return ""
	if not got is Dictionary: return "%s got %s want %s" % [where, got, want]
	for k: String in want: if not got.has(k): return "%s has no %s (%s)" % [where, k, want[k]]
	for k: String in got: if not want.has(k): return "%s has a %s of its own (%s)" % [where, k, got[k]]
	for k: String in want: var d := differs(got[k], want[k], tol, where + "." + k, loose); if d != "": return d
	return ""
