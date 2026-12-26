extends RefCounted
## What changed between the QA of two takes, and whether a new take goes on over the one that is on.
## of(base_groups, groups, base) answers {base, resolved, new, worse, better, keys: {resolved, new, worse}}: groups match by qa/severity.gd's key (kind and
## subject with the numbers as "#"), those that share one are summed; worse and better from 5 % of the base severity on; `keys` lists the six heaviest.
## verdict(on, qa) answers {wanted, note?} for "install only if clean": on {groups} of the take that is on (groups null: not measurable), or null when none is.
## installs(on, qa) is the same question for the take itself: only blocking groups count there (qa/blocking.gd). worse(on, qa): a note when a take with fewer
## blocking problems was replaced, "" otherwise.
## Ported from CozyClay 3.3.10 src/motion3/delta.js and install-verdict.js, and verdict and worse of src/commands/motion3-installed.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Severity := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Blocking := preload("res://addons/godot_clay/motion3/qa/blocking.gd")
const STEP := 0.05
const KEYS := 6
const UNMEASURED := "the installed take's QA could not be measured (it carries no spec, or its spec no longer compiles), so install: \"ifClean\" installed this take"

static func _by_key(groups: Variant) -> Dictionary:
	var m := {}
	for g: Dictionary in JS.list(groups): var k := Severity.key_of(g); m[k] = m.get(k, 0.0) + (g.severity if JS.is_num(g.get("severity")) else Severity.severity_of(g))
	return m

## The first KEYS keys of [key, weight] rows, the heaviest first (ties keep their order).
static func _top(rows: Array) -> Array: return JS.sorted_by(rows, func(r: Array) -> float: return -r[1]).slice(0, KEYS).map(func(r: Array) -> String: return r[0])

static func of(base_groups: Variant, groups: Variant, base: Variant) -> Dictionary:
	var before := _by_key(base_groups); var after := _by_key(groups); var resolved := []; var added := []; var worse := []; var better := 0
	for k: String in before: if not after.has(k): resolved.append([k, before[k]])
	for k: String in after:
		if not before.has(k): added.append([k, after[k]]); continue
		var b: float = before[k]; var s: float = after[k]; var step := STEP * maxf(absf(b), 0.01)
		if s - b >= step - 1e-9: worse.append([k, s - b])
		elif b - s >= step - 1e-9: better += 1
	return {"base": base, "resolved": resolved.size(), "new": added.size(), "worse": worse.size(), "better": better, "keys": {"resolved": _top(resolved), "new": _top(added), "worse": _top(worse)}}

static func _issues(groups: Array) -> int: return groups.reduce(func(n: int, g: Dictionary) -> int: return n + int(g.get("count", 1)), 0)

static func verdict(on: Variant, qa: Dictionary) -> Dictionary:
	if qa.ok or on == null: return {"wanted": true}
	if on.get("groups") == null: return {"wanted": true, "note": UNMEASURED}
	var was: Array = on.groups; return {"wanted": qa.groups.size() < was.size() or (qa.groups.size() == was.size() and _issues(qa.groups) < _issues(was))}

static func installs(on: Variant, qa: Dictionary) -> Dictionary:
	var clean := Blocking.blocking_count(qa) == 0
	if clean or on == null or on.get("groups") == null: return verdict(on, qa.merged({"ok": clean}, true))
	return verdict({"groups": Blocking.blocking_of(on.groups)}, {"ok": false, "groups": Blocking.blocking_of(qa.groups)})

static func worse(on: Variant, qa: Dictionary) -> String:
	if on == null or on.get("groups") == null: return ""
	var before := Blocking.blocking_count({"groups": on.groups, "ok": on.groups.is_empty()}); var now := Blocking.blocking_count(qa)
	return "INSTALL_WORSE: replaced the installed take %s (%d blocking problem%s) with this one (%d); install: \"ifClean\" keeps the better take" % [JS.said(on, "id"), before, "" if before == 1 else "s", now] if before < now else ""
