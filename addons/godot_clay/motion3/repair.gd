extends RefCounted
## Repair: the patches QA offers are tried round by round, and what makes the motion better stays (qa/verdict.gd: a lower sum of severities, no goal lost, no
## more problems, and what got worse costs at most half of what got better). Else a change is undone, so the answer is never worse than the spec as sent.
## A round takes the 3 worst problems that carry a patch, one after the other; when none is kept, the 2 first ones just past their limit get a few small
## changes (repair_tune.gd). A problem of one arm is tried without moving the body first; when the body did have to move, the entry says so (movedBody).
## A round that keeps nothing ends it. No new compile starts after `limitMs`.
## Ported from CozyClay 3.3.10 src/motion3/repair.js and hint-check.js (AGPL-3.0-or-later).
##
##   Repair.repair_spec(spec, {"rounds": 4}, func(s: Dictionary) -> Dictionary: return Pipeline.compile_spec(s, sk, scene))

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Patch := preload("res://addons/godot_clay/motion3/json_patch.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Verdict := preload("res://addons/godot_clay/motion3/qa/verdict.gd")
const Tune := preload("res://addons/godot_clay/motion3/repair_tune.gd")
const Own := preload("res://addons/godot_clay/motion3/repair.gd")
const TRIES := 3
const TUNE_GROUPS := 2
const LIMIT_MS := 100000.0       # 20 s in the original, whose compile is about five times as fast: as many tries here
const CANDIDATES := 4
const CHECKED := 2
const MOVED := "the body moved: no change that keeps it in place fixed this arm's failure"
const ARM_KINDS := ["BODY", "FACE", "COLLIDE", "POP", "ACC", "SPEED", "FLIP"]

static var _arm := RegEx.create_from_string("^(hand|farm|uarm)_[lr]\\b|^(Left|Right)(Arm|ForeArm|Hand)")
static var _miss := RegEx.create_from_string("^arm_miss_[lr]$")
static var _places := RegEx.create_from_string("^/use/\\d+/args(/(at|step|firstStep|to))?$")
static var _root := RegEx.create_from_string("^/keys/\\d+/set/root$")

static func groups_of(r: Dictionary) -> Array: return JS.dict(r.get("qa")).get("groups", [])
static func _group(r: Dictionary, key: String) -> Variant:
	for g: Dictionary in groups_of(r): if Sev.key_of(g) == key: return g
	return null
static func _better(r: Dictionary, than: Dictionary) -> bool: return Verdict.compare(r.qa, than.qa).better
static func _clean(r: Dictionary) -> bool: return Verdict.severity_sum(r.qa) == 0.0 and r.qa.get("goals", []).all(func(g: Dictionary) -> bool: return g.ok)

## A failure of one arm: its reach, wrist or elbow, or a hand, forearm or upper arm into something.
static func arm_local(g: Dictionary) -> bool: return (g.kind == "REACH" and _miss.search(g.subject) != null) or g.kind in ["WRIST", "ELBOW"] or (g.kind in ARM_KINDS and _arm.search(g.subject) != null)
## A patch that moves where the body stands: a stance, a walk's length or end, a root key.
static func moves_body(patch: Array) -> bool:
	return patch.any(func(o: Dictionary) -> bool:
		if _places.search(o.path) != null: return not o.path.ends_with("/args") or ["at", "step", "firstStep", "to"].any(func(k: String) -> bool: return JS.dict(o.get("value")).has(k))
		return _root.search(o.path) != null or (o.path == "/keys/-" and JS.dict(JS.dict(o.get("value")).get("set")).has("root")))

## {spec, result, repair: {rounds, compiles, applied: [{kind, subject, patch, severity: [before, after], movedBody?}], rejected, faced, skipped?, ms,
## limitReached?}} (limitReached is ours: the time ended the search, so the original may have gone on), or result.error when the spec as sent does not compile. opts: rounds 1..8 (4), limitMs, unless (the `faced` of a repair that applied nothing: the same
## problems are not repaired again). compile: spec -> pipeline.gd compile_spec's answer.
static func repair_spec(spec: Dictionary, opts: Variant, compile: Callable) -> Dictionary: var r := Own.new(); r.compile = compile; return r._run(spec, JS.dict(opts))

var compile: Callable; var current: Dictionary; var result: Dictionary; var compiles := 1; var rejected := 0; var applied := []; var limit := LIMIT_MS; var t0 := 0; var refused := {}
func late() -> bool: return Time.get_ticks_msec() - t0 >= limit

## Ours: a repair in one sentence, "" when there was nothing to repair.
static func say(r: Dictionary) -> String:
	if r.faced.is_empty(): return ""
	if r.has("skipped"): return "repair " + r.skipped
	var what: Array = r.applied.map(func(a: Dictionary) -> String: return "%s %s (%.1f -> %.1f)" % [a.kind, a.subject, a.severity[0], a.severity[1]]); var n := what.size()
	return "repair: %d round%s, %d compiles, %.1f s, %s%s; \"repair\": false keeps the spec as sent" % [r.rounds, "" if r.rounds == 1 else "s", r.compiles, r.ms / 1000.0, "%d change%s kept: %s%s" % [n, "" if n == 1 else "s", ", ".join(PackedStringArray(what.slice(0, 4))), "" if n <= 4 else " and %d more" % (n - 4)] if n else "nothing it tried helped",
		", stopped at its time limit (repair.limitMs)" if r.get("limitReached") else ""]

func _run(spec: Dictionary, opts: Dictionary) -> Dictionary:
	t0 = Time.get_ticks_msec(); var ms: Variant = opts.get("limitMs"); limit = ms if JS.is_num(ms) and ms > 0 else LIMIT_MS; var n: Variant = opts.get("rounds", 4); var want := clampi(int(JS.round_to(n, 0)) if JS.is_num(n) and JS.round_to(n, 0) != 0 else 4, 1, 8)
	current = spec; result = compile.call(spec); var rounds := 0
	if result.has("error"): return {"spec": spec, "result": result}
	var faced := groups_of(result).map(Sev.key_of); var known := (opts.get("unless") as Array).duplicate() if opts.get("unless") is Array else []; var mine := faced.duplicate(); known.sort(); mine.sort()
	if faced.size() and opts.get("unless") is Array and mine == known:
		for g: Dictionary in groups_of(result): g.erase("patch")
		return {"spec": spec, "result": result, "repair": {"rounds": 0, "compiles": 1, "applied": [], "rejected": 0, "faced": faced, "skipped": "skipped: the last repair of this character applied nothing to these same %d problem group%s (code and part); send repair: { rounds } to run it anyway" % [faced.size(), "" if faced.size() == 1 else "s"], "ms": Time.get_ticks_msec() - t0}}
	while rounds < want and not late():
		# a patch already tried and not kept is not tried again: the groups after it get their turn
		var keys := groups_of(result).filter(func(g: Dictionary) -> bool: return g.get("patch") != null and not refused.has(JS.json(g.patch))).slice(0, TRIES).map(Sev.key_of)
		var near := groups_of(result).filter(func(g: Dictionary) -> bool: return Tune.candidates(g, current).size() > 0).slice(0, TUNE_GROUPS).map(Sev.key_of); var kept := 0; var deferred := []
		if keys.is_empty() and near.is_empty(): break
		rounds += 1
		for key: String in keys:
			var g: Variant = _group(result, key)
			if g == null or g.get("patch") == null or late(): continue
			# an arm's failure whose patch moves the body waits until nothing else is kept this round
			if arm_local(g) and moves_body(g.patch): deferred.append(key); continue
			if patched(g, key): kept += 1
		if kept == 0: for key: String in near:
			var g: Variant = _group(result, key)
			if g != null and not late() and tune(g): kept += 1; break
		if kept == 0: for key: String in deferred:
			var g: Variant = _group(result, key)
			if g == null or g.get("patch") == null or late(): continue
			if patched(g, key): kept += 1; break
		if kept == 0: break
	var out := {"rounds": rounds, "compiles": compiles, "applied": applied, "rejected": rejected, "faced": faced, "ms": Time.get_ticks_msec() - t0}
	if faced.size() and late(): out.limitReached = true
	return {"spec": current, "result": result, "repair": out}

## The spec with a patch, compiled: {next, r, patch}, or {} (counted as rejected) when the patch or the spec fails.
func attempt(patch: Array) -> Dictionary:
	var next := Patch.apply_patch(current, patch)
	if next.doc == null: rejected += 1; return {}
	compiles += 1; var r: Dictionary = compile.call(next.doc)
	if r.has("error"): rejected += 1; return {}
	return {"next": next.doc, "r": r, "patch": patch}

## A group's patch compiled; of several candidates the one with the lowest summed severity that is better, else the lowest.
func cheapest(g: Dictionary) -> Dictionary:
	var tried := []
	for patch: Array in (g.candidates if g.get("candidates") != null else [g.patch]).slice(0, CANDIDATES):
		if tried.size() and late(): break
		var t := attempt(patch)
		if t.is_empty(): continue
		t.n = tried.size(); t.sum = Verdict.severity_sum(t.r.qa); tried.append(t)
		if _clean(t.r) and _better(t.r, result): break
	if tried.is_empty(): return {}
	tried.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.sum < b.sum if a.sum != b.sum else a.n < b.n); var good := tried.filter(func(t: Dictionary) -> bool: return _better(t.r, result))
	rejected += tried.size() - 1; return good[0] if good.size() else tried[0]

func patched(g: Dictionary, key: String) -> bool:
	var t := cheapest(g)
	if t.size() and _better(t.r, result): keep(g, key, t); return true
	refused[JS.json(g.patch)] = true; rejected += 1 if t.size() else 0; return false

func keep(g: Dictionary, key: String, t: Dictionary) -> void:
	var left: Variant = _group(t.r, key); var row := {"kind": g.kind, "subject": g.subject, "patch": t.patch, "severity": [g.severity, left.severity if left != null else 0.0]}
	if arm_local(g) and moves_body(t.patch): row.movedBody = MOVED
	applied.append(row); current = t.next; result = t.r

## The best of the patches for a group; true when one is kept.
func best(g: Dictionary, patches: Array) -> bool:
	var top := {}
	for patch: Array in patches:
		if late(): break
		var t := attempt(patch)
		if t.is_empty(): continue
		if _better(t.r, top.r if top.size() else result): rejected += 1 if top.size() else 0; top = t
		else: rejected += 1
		if top.size() and _clean(top.r): break
	if top.size(): keep(g, Sev.key_of(g), top)
	return top.size() > 0
## An arm's failure tries what keeps the body in place first.
func tune(g: Dictionary) -> bool:
	var all := Tune.candidates(g, current)
	return best(g, all) if not arm_local(g) else best(g, all.filter(func(p: Array) -> bool: return not moves_body(p))) or best(g, all.filter(moves_body))

## The patches left on an answer, each compiled once: it stays only when its own problem and the whole get better, and says so (patchChecked), else it goes
## and patchTried says what it did. Only the first two are looked at. compile: spec -> the answer, or null when there is no time left.
static func check_hints(spec: Dictionary, qa: Dictionary, compile: Callable) -> void:
	var n := 0; var r2 := func(x: float) -> float: return JS.round_to(x, 2)
	for g: Dictionary in qa.get("groups", []):
		if g.get("patch") == null: continue
		var patch: Array = g.patch; g.erase("patch"); n += 1
		if n > CHECKED: continue
		var key := Sev.key_of(g); var next := Patch.apply_patch(spec, patch); var r: Variant = {"error": next.error} if next.doc == null else compile.call(next.doc); var tried := ", ".join(PackedStringArray(patch.map(func(o: Dictionary) -> String: return "%s %s" % [o.op, o.path])))
		if r == null: g.patchTried = tried + ": not compiled (the compile had used its time)"; continue
		if r.has("error"): g.patchTried = "%s: does not compile (%s)" % [tried, str(r.error).left(160)]; continue
		var own := [r2.call(Verdict.severity_in(qa, key)), r2.call(Verdict.severity_in(r.qa, key))]; var v := Verdict.compare(r.qa, qa)
		if own[1] < own[0] and v.better: g.patch = patch; g.patchChecked = {"severity": own, "total": v.sev, "problems": v.problems}; continue
		var why: String = v.why if own[1] < own[0] else "this group %s -> %s" % [JS.num(own[0]), JS.num(own[1])]
		g.patchTried = "%s: compiled, did not help (%s%s)" % [tried, why, "" if why.begins_with("problems") else "; problems %d -> %d" % v.problems]
