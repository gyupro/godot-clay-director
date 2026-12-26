extends RefCounted
## Is one compile's QA better than another's: the one rule a repair keeps a change by. Ported from CozyClay 3.3.10
## src/motion3/qa/verdict.js (AGPL-3.0-or-later).
## Better: the summed severity drops, no goal is lost, no more groups than before (unless a HARD one is gone and every new one is SMALL),
## and what got worse costs at most TRADE of what got better.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const TRADE := 0.5
const HARD := ["LOAD"]
const SMALL := 5.0

static func _groups(qa: Dictionary) -> Array: return qa.get("groups", [])
static func severity_sum(qa: Dictionary) -> float:
	var sum := 0.0
	for g: Dictionary in _groups(qa): sum += g.get("severity", 0.0)
	return sum
static func _held(qa: Dictionary) -> Array: return qa.get("goals", []).filter(func(g: Dictionary) -> bool: return g.ok).map(func(g: Dictionary) -> String: return g.name)
static func _failed(qa: Dictionary) -> int: return qa.get("goals", []).filter(func(g: Dictionary) -> bool: return not g.ok).size()

static func _by_key(qa: Dictionary) -> Dictionary:
	var out := {}
	for g: Dictionary in _groups(qa): var k := Sev.key_of(g); out[k] = out.get(k, 0.0) + g.get("severity", 0.0)
	return out

## {better, why, sev: [base, next], problems: [base, next], worse: [{key, severity: [a, b]}]}; why is the first rule that failed.
static func compare(next: Dictionary, base: Dictionary) -> Dictionary:
	var a := _by_key(base); var b := _by_key(next); var rise := 0.0; var drop := 0.0; var worse := []
	for k: String in b:
		var was: float = a.get(k, 0.0); var v: float = b[k]
		if v > was + 1e-9: rise += v - was; worse.append({"key": k, "severity": [JS.round_to(was, 2), JS.round_to(v, 2)]})
		else: drop += was - v
	for k: String in a: if not b.has(k): drop += a[k]
	worse = JS.sorted_by(worse, func(x: Dictionary) -> float: return -(x.severity[1] - x.severity[0]))
	var sev := [JS.round_to(severity_sum(base), 2), JS.round_to(severity_sum(next), 2)]; var problems := [_groups(base).size(), _groups(next).size()]
	var held := _held(next); var lost := _held(base).filter(func(n: String) -> bool: return not n in held)
	var ends := _groups(base).any(func(g: Dictionary) -> bool: return g.kind in HARD and not b.has(Sev.key_of(g))) and b.keys().all(func(k: String) -> bool: return a.has(k) or b[k] <= SMALL)
	var why := ""
	if not severity_sum(next) < severity_sum(base) - 1e-9: why = "summed severity %s -> %s" % [JS.num(sev[0]), JS.num(sev[1])]
	elif _failed(next) > _failed(base) or lost.size(): why = "goal " + ("\"%s\" no longer holds" % lost[0] if lost.size() else "failures rose")
	elif problems[1] > problems[0] and not ends: why = "problems %d -> %d" % problems
	elif rise > TRADE * drop + 1e-9: why = "%s got worse (%s -> %s)" % [worse[0].key, JS.num(worse[0].severity[0]), JS.num(worse[0].severity[1])]
	return {"better": why == "", "why": why, "sev": sev, "problems": problems, "worse": worse.slice(0, 3)}

## next has no more problems (at as many, no higher summed severity), no more failed goals, and keeps every goal that held.
static func no_worse(next: Dictionary, base: Dictionary) -> bool:
	var n := _groups(next).size(); var was := _groups(base).size(); var held := _held(next)
	return (n < was or (n == was and severity_sum(next) <= severity_sum(base) + 1e-9)) and _failed(next) <= _failed(base) and _held(base).all(func(g: String) -> bool: return g in held)

static func severity_in(qa: Dictionary, key: String) -> float: return _by_key(qa).get(key, 0.0)
