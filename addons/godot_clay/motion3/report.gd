extends RefCounted
## An answer about a take cut to a size. brief_of(answer) says it in a few lines of fixed shape:
##   "<specId> qa ok|<problems> problems (<total> issues)[, installed|not installed]"
##   "goals <n ok>/<n>[; MISS <name> <value> f<at> (<= or >= need)]...[; <n> more]"   (when the spec has goals; 3 misses)
##   "<KIND> <subject> x<count> f<first>-<last>"                                       (the first 2 groups past the GOAL ones)
## fit(answer, budget) keeps the most useful parts within so many bytes of JSON and says in `more` what it cut: first the head with observations, the first four
## groups in full, probes, timeline, the other groups as one line each, warnings, then fixed, search, skills, ms; what room is left makes one-liners full again.
## fit_flagged does the same for an answer whose groups say whether they block (qa/blocking.gd).
## page(parts, spec_id, part, from) pages through a whole part.
## Ported from CozyClay 3.3.10 src/motion3/report.js and qa/blocking.js fitFlagged (AGPL-3.0-or-later). A key that is missing here is `undefined` there; null is null.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Blocking := preload("res://addons/godot_clay/motion3/qa/blocking.gd")
const BUDGET := 6000
const MIN_FULL := 4
const BRIEF_GROUPS := 2
const BRIEF_MISSES := 3
const BRIEF_SUBJECT := 48
const AT_MOST := ["near", "still"]
const UNITS_SEEN := "as in the base's answer"

static func size_of(v: Variant) -> int: return JS.json(v).to_utf8_buffer().size()
static func _one_line(g: Dictionary) -> Dictionary:
	var out := {}; for k: String in ["kind", "subject", "count", "severity", "first", "last"]: if g.has(k): out[k] = g[k]
	return out
static func _with(a: Dictionary, b: Dictionary) -> Dictionary: var out := a.duplicate(); out.merge(b, true); return out

static func brief_of(answer: Dictionary) -> Variant:
	var qa: Variant = answer.get("qa"); if qa == null: return null
	var id: Variant = answer.get("specId"); var problems: Variant = qa.get("problems"); if problems == null: problems = JS.list(qa.get("groups")).size()
	var out := ["%s qa %s%s" % ["spec" if id == null else JS.text(id), "ok" if qa.ok else "%s problems (%s issues)" % [JS.text(problems), JS.said(qa, "total")], "" if not answer.has("installed") else ", installed" if JS.truthy(answer.installed) else ", not installed"]]
	var goals := JS.list(qa.get("goals")); var failed := goals.filter(func(g: Dictionary) -> bool: return not g.ok); var line := "goals %d/%d" % [goals.size() - failed.size(), goals.size()]
	for g: Dictionary in failed.slice(0, BRIEF_MISSES): line += "; MISS %s %s%s (%s %s)" % [g.name, "never" if g.get("value") == null else JS.text(g.value), "" if g.has("at") and g.at == null else " f" + JS.said(g, "at"), "<=" if g.get("kind") in AT_MOST else ">=", JS.said(g, "need")]
	if failed.size() > BRIEF_MISSES: line += "; %d more" % (failed.size() - BRIEF_MISSES)
	if goals.size(): out.append(line)
	for g: Dictionary in JS.list(qa.get("groups")).filter(func(x: Dictionary) -> bool: return x.kind != "GOAL").slice(0, BRIEF_GROUPS): out.append("%s %s x%s f%s-%s" % [g.kind, str(g.subject).left(BRIEF_SUBJECT), JS.said(g, "count"), JS.said(g, "first"), JS.said(g, "last")])
	return out

static func fit(answer: Dictionary, budget := BUDGET) -> Dictionary:
	var brief: Variant = brief_of(answer); var full: Dictionary = _with({"brief": brief}, answer) if brief != null else answer
	if size_of(full) <= budget: return full
	var out := {}; for k: String in full: if not k in ["qa", "observations", "probes", "timeline", "fixed", "search", "skills", "ms"]: out[k] = full[k]
	var qa: Variant = full.get("qa"); var groups: Array = JS.list(qa.get("groups")) if qa != null else []; var warnings: Array = JS.list(qa.get("warnings")) if qa != null else []
	var more := {}; if full.has("specId"): more.specId = full.specId
	more.merge({"groups": 0, "timeline": 0, "probes": 0}); var n_full := mini(MIN_FULL, groups.size())
	if qa != null: out.qa = qa.duplicate(); out.qa.erase("warnings"); out.qa.groups = []
	# an answer to base + patch leaves out the units the base's answer gave
	if full.get("observations") != null: out.observations = _with(full.observations, {"units": UNITS_SEEN}) if JS.has_field(full.observations, "units") and JS.has_field(full, "delta") else full.observations
	# the counts in `more` may still grow by a digit or two after a check
	var fits := func(extra: Dictionary) -> bool: return size_of(_with(_with(out, extra), {"more": more})) <= budget - 32
	if qa != null: out.qa.groups = groups.slice(0, n_full)
	if full.get("probes") != null:
		var kept := {}
		for k: String in full.probes: if fits.call({"probes": _with(kept, {k: full.probes[k]})}): kept[k] = full.probes[k]
		out.probes = kept; more.probes = full.probes.size() - kept.size()
	if full.get("timeline") != null:
		var lean: bool = not fits.call({"timeline": full.timeline}); var list: Array = full.timeline
		if lean: list = list.map(func(e: Dictionary) -> Dictionary: var x := e.duplicate(); x.erase("planted"); return x)
		var n := list.size(); while n > 0 and not fits.call({"timeline": list.slice(0, n)}): n -= 1
		out.timeline = list.slice(0, n); more.timeline = full.timeline.size() - (0 if lean else n)
	for i in range(n_full, groups.size()):
		if not fits.call({"qa": _with(out.qa, {"groups": out.qa.groups + [_one_line(groups[i])]})}): break
		out.qa.groups.append(_one_line(groups[i]))
	for n in range(warnings.size(), 0, -1):
		if fits.call({"qa": _with(out.qa, {"warnings": warnings.slice(0, n)})}): out.qa.warnings = warnings.slice(0, n); break
	for k: String in ["fixed", "search", "skills", "ms"]: if full.has(k): if fits.call({k: full[k]}): out[k] = full[k]
	for i in range(n_full, out.qa.groups.size() if qa != null else 0):
		var so: Array = out.qa.groups.duplicate(); so[i] = groups[i]
		if not fits.call({"qa": _with(out.qa, {"groups": so})}): break
		out.qa.groups[i] = groups[i]
	# last resort (huge hints): observations.asked loses its goal and contact lines from the end, the brief its group lines, then full groups become one-liners
	# from the end, then asked loses its skill lines
	var asked: Variant = out.observations.get("asked") if out.has("observations") else null
	var cut := func(keep: int) -> void: while out.observations.asked.size() > keep and not fits.call({}): out.observations.asked.pop_back()
	if asked != null: out.observations = _with(out.observations, {"asked": asked.duplicate()}); cut.call(asked.filter(func(l: String) -> bool: return l.begins_with("use[")).size())
	while JS.list(out.get("brief")).size() > 1 and not str(out.brief[-1]).begins_with("goals ") and not fits.call({}): out.brief = out.brief.slice(0, -1)
	for i in range(n_full - 1, -1, -1): if not fits.call({}): out.qa.groups[i] = _one_line(groups[i])
	# a long repair (each applied patch in full) keeps its newest changes; the stored spec holds them all
	var applied: Variant = JS.field(out.get("repair"), "applied")
	if applied is Array and not fits.call({}):
		var n: int = applied.size(); while n > 0 and not fits.call({"repair": _with(out.repair, {"applied": applied.slice(applied.size() - n)})}): n -= 1
		out.repair = _with(out.repair, {"applied": applied.slice(applied.size() - n)}); more.repair = applied.size() - n
	if asked != null:
		cut.call(0)
		if out.observations.asked.is_empty(): out.observations.erase("asked")
	more.groups = groups.size() - (out.qa.groups.filter(func(g: Dictionary) -> bool: return g.has("worst")).size() if qa != null else 0)
	out.more = more; return out

static func _flagged(out: Dictionary, groups: Array, lines: Array, say: String) -> Dictionary:
	out = out.duplicate(); var brief: Array = JS.list(out.get("brief")).duplicate(); var at := 2 if brief.size() > 1 and str(brief[1]).begins_with("goals ") else 1
	for k in brief.size():
		if k == 0: brief[0] = RegEx.create_from_string(" qa \\d+ problems \\(").sub(brief[0], " qa %s (" % say)
		elif k >= at and k - at < lines.size() and JS.same(lines[k - at].get("blocking"), false): brief[k] += " (warning)"
	if out.has("brief"): out.brief = brief
	if JS.has_field(out.get("qa"), "groups"):
		out.qa = out.qa.duplicate(); out.qa.groups = range(out.qa.groups.size()).map(func(i: int) -> Dictionary:
			var g: Dictionary = out.qa.groups[i]; if g.get("blocking") is bool or i >= groups.size() or groups[i].kind != g.kind: return g
			return _with({"kind": g.kind, "blocking": JS.truthy(groups[i].get("blocking"))}, g))
	return out

## A group cut to one line keeps its flag, the brief says "<b> blocking, <w> warnings" where it said "<n> problems", and a warning's line ends "(warning)".
## While the flags push the answer past the budget it is fitted again with the room they took.
static func fit_flagged(answer: Dictionary, budget := BUDGET) -> Dictionary:
	var groups := JS.list(JS.field(answer.get("qa"), "groups")); var lines := groups.filter(func(g: Dictionary) -> bool: return g.kind != "GOAL"); var say := Blocking.blocking_say(JS.dict(answer.get("qa")))
	var room := budget; var plain := fit(answer, room); var out := _flagged(plain, groups, lines, say)
	for k in 4:
		if size_of(out) <= budget: break
		room -= size_of(out) - mini(budget, size_of(plain)); plain = fit(answer, room); out = _flagged(plain, groups, lines, say)
	# one-liners go from the end, warnings first, so a flag never adds bytes to an answer that is already over
	while size_of(out) > budget and JS.list(JS.field(out.get("qa"), "groups")).size() and not out.qa.groups[-1].has("worst"): out.qa.groups.pop_back()
	return out

## Items of a whole part from index `from` on, as many as fit the budget (at least one). parts: {groups: [], timeline: [], probes: {name: result}}.
static func page(parts: Variant, spec_id: String, part: String, from := 0, budget := BUDGET) -> Dictionary:
	var all := []; var probes: Dictionary = JS.dict(JS.field(parts, "probes"))
	if part != "probes": all = JS.list(JS.field(parts, part))
	else: for name: String in probes: all.append(_with({"name": name}, probes[name]))
	var out := {"specId": spec_id, "part": part, "from": from, "items": [], "next": null}
	for i in range(from, all.size()):
		if out.items.size() and size_of(_with(out, {"items": out.items + [all[i]], "next": i + 1})) > budget: out.next = i; break
		out.items.append(all[i])
	return out
