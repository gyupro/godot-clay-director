extends RefCounted
## When to stop patching a spec: one note per compile, with a short text when more compiles stopped paying. It never refuses a compile.
##   polish  an earlier compile of this line had no blocking problem: that take is the one to keep
##   cap     REPAIR_CAP tries after the first: report what the best take still fails
##   stuck   the same blocking failures (or more) for STUCK_AFTER tries in a row, neither fewer nor DELTA_STEP less severe: start afresh or try another way
## Only blocking groups count (qa/blocking.gd). A line is one person in one piece of work (`turnId`); the compiles of one call (`callId`) are one try. The line
## keeps its best compile at each place (`at`, the last PLACES of them) with its take, and a note on a compile that put nothing on the person answers
## `install`: the best take here, when the person carries none, or one the watch put on that this one beats. A take somebody chose is never replaced.
## Ported from CozyClay 3.3.10 src/motion3/repair-watch.js (AGPL-3.0-or-later). state() and of() are ours: a watch as plain data, for a tool that is started anew
## for every compile; `take` can then be the path of the take's file.

const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Blocking := preload("res://addons/godot_clay/motion3/qa/blocking.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const STUCK_AFTER := 3
const REPAIR_CAP := 10
const DELTA_STEP := 0.05
const KEPT := 32
const TAKES := 4
const PLACES := 3
const SAY_CODES := 2
const POS := "bound to this position (recompile after a move)"
const ASKED := "done is that take with every visible criterion met and ONE look: verify_result { visual: \"contact_sheet\", frames: \"beats\" } once, checking only that the action reads at a glance (the defining move is there, held poses are locked, contacts look like contacts, effort matches the load). If it does not read, fix that; else stop at once: install that take and report its warnings in one line. Warnings and verify_result physics findings are reported, never a reason to go on; after done, no variants or comparison scripts"

var lines := {}      # "<person>\n<turn>" -> line, the one used last at the end

static func _severity(groups: Array) -> float: return groups.reduce(func(s: float, g: Dictionary) -> float: return s + (float(g.severity) if JS.is_num(g.get("severity")) else 0.0), 0.0)
static func _better(a: Dictionary, b: Dictionary) -> bool: return a.ok if a.ok != b.ok else a.n < b.n if a.n != b.n else a.sev < b.sev if a.sev != b.sev else a.all < b.all
static func _cut(s: String) -> String: return s.left(39) + "~" if s.length() > 40 else s
static func _named(c: Dictionary) -> String: return "%s (%d blocking problem%s)" % [c.specId, c.n, "" if c.n == 1 else "s"]

func _line(key: String) -> Dictionary:
	if lines.has(key): var known: Dictionary = lines[key]; lines.erase(key); lines[key] = known; return known
	# picks: the best compile per place; held: the take the watch put on; mine: the one somebody put on last
	var line := {"steps": 0, "call": null, "last": null, "before": null, "passed": null, "best": null, "picks": {}, "held": null, "mine": null, "noted": false, "depth": {}}
	lines[key] = line
	if lines.size() > KEPT: lines.erase(lines.keys()[0])
	return line

## One compile's note: {say?, polish?, install? {specId, take}}, {} when there is nothing to say. c: {characterId, turnId?, callId?, specId, base? (the spec it
## patched, absent for a whole one), qa {ok, groups}, at? (where it was compiled), take?, installed? (it is on the person now), current? (whose take the person has)}.
func note(c: Dictionary) -> Dictionary:
	var turn: Variant = c.get("turnId"); var call_id: Variant = c.get("callId"); var spec: String = c.specId; var base: Variant = c.get("base"); var at: String = c.at if c.get("at") != null else ""; var installed: bool = c.get("installed") == true; var current: Variant = c.get("current")
	var line := _line("%s\n%s" % [c.characterId, turn if turn != null else ""]); var all: Array = JS.list(c.qa.get("groups")); var groups := Blocking.blocking_of(all); var n := Blocking.blocking_count(c.qa); var fails := {}
	for g: Dictionary in groups: fails[Sev.key_of(g)] = true
	var now := {"specId": spec, "at": at, "ok": n == 0, "fails": fails, "n": n, "sev": _severity(groups), "all": all.size(), "streak": 1, "core": fails}
	# a try: one call (its compiles share callId) or one compile; the streak compares with the last compile of the try before
	var step: bool = not call_id or call_id != line.call
	if step: line.before = line.last
	var prev: Variant = line.before; var fresh: bool = base == null and line.noted
	if prev != null and not fresh and fails.size() and prev.fails.size() and fails.has_all(prev.fails.keys()) and n >= prev.n and now.sev > prev.sev * (1.0 - DELTA_STEP): now.streak = prev.streak + 1; now.core = prev.core
	if step: line.steps += 1
	line.call = call_id
	var depth: int = 0 if base == null else line.depth.get(base, 0) + 1; line.depth[spec] = depth
	var repairs: int = line.steps - 1 if turn else depth; var passed: Variant = line.passed; var best: Variant = line.best
	line.last = now
	if now.ok and line.passed == null: line.passed = spec
	if best == null or _better(now, best): line.best = now
	var pick: Variant = line.picks.get(at)
	if pick == null or _better(now, pick):
		pick = now.duplicate(); if c.get("take") != null: pick["take"] = c.take
		var older := lines.size() - TAKES
		for other: Dictionary in lines.values():
			if older > 0: for p: Dictionary in other.picks.values(): p.erase("take")
			older -= 1
	line.picks.erase(at); line.picks[at] = pick
	if line.picks.size() > PLACES: line.picks.erase(line.picks.keys()[0])
	if installed: line.mine = now
	var past := func(x: Dictionary) -> String: return "; best so far " + _named(best) if best != null and best.specId != x.specId and _better(best, x) else ""
	var kind := "polish" if passed != null and passed != spec else "cap" if repairs >= REPAIR_CAP and not now.ok else "stuck" if now.streak >= STUCK_AFTER else ""
	line.noted = kind != "" and passed == null
	if kind == "": return {}
	# the take to leave on the person: this compile's, or somebody's own, when they carry it; else fill an empty place or better what the watch put on
	var held: Variant = line.held; var mine: bool = line.mine != null and current != null and line.mine.specId == current; var watched: bool = held != null and current != null and held.specId == current
	var keeps: bool = not installed and not mine and watched and held.at == at and not _better(pick, held)
	var fills: bool = not installed and not mine and not keeps and (current == null or watched) and pick.has("take")
	if fills: line.held = pick
	var status: String = "This take is installed%s." % past.call(now) if installed else "Installed the best take here, %s, %s." % [_named(pick), POS] if fills else "Your installed take %s stays%s." % [_named(line.mine), past.call(line.mine)] if mine \
		else "%s stays installed, %s." % [_named(held), POS] if keeps else "The earlier take stays; to replace it, install the best take here, %s." % _named(pick) if current != null and pick.has("take") else "Install the best take here, %s." % _named(pick)
	var tries := "calls" if turn and call_id else "compiles"; var out := {}
	if kind == "polish":
		out["say"] = "%s has 0 blocking problems: %s." % [passed, ASKED] if not fills else "%s has 0 blocking problems and is now installed, %s: %s." % [passed, POS, ASKED] if pick.specId == passed \
			else "%s has 0 blocking problems at another position; the best take here, %s, is installed, %s. Report its problems; %s." % [passed, _named(pick), POS, ASKED]
		out["polish"] = true
	elif kind == "cap": out["say"] = "%d repair %s. %s Report its problems; stop unless asked for more." % [repairs, tries, status]
	else:
		var codes: Array = now.core.keys(); var names := ", ".join(PackedStringArray(codes.slice(0, SAY_CODES).map(_cut))) + (" +%d" % (codes.size() - SAY_CODES) if codes.size() > SAY_CODES else "")
		out["say"] = "%s unchanged over %d %s. Stop patching it or re-applying its hint: start afresh or try another approach. %s If neither helps, report its problems." % [names, now.streak, tries, status]
	if fills: out["install"] = {"specId": pick.specId, "take": pick.take}
	return out

## The watch as plain data (JSON holds it as long as every `take` is a path) and back.
func state() -> Dictionary: return {"schema": "godot_clay.repair_watch.v1", "lines": lines.keys().map(func(k: String) -> Array: return [k, lines[k]])}.duplicate(true)
static func of(data: Variant) -> RefCounted:
	var w := new(); var ints := ["steps", "n", "all", "streak"]
	if not data is Dictionary or data.get("schema") != "godot_clay.repair_watch.v1": return w
	var fix := func(d: Variant) -> void: if d is Dictionary: for k: String in ints: if d.has(k): d[k] = int(d[k])
	for e: Array in data.lines:
		var line: Dictionary = e[1].duplicate(true); w.lines[e[0]] = line; fix.call(line)
		for k: String in ["last", "before", "best", "held", "mine"]: fix.call(line[k])
		for p: Dictionary in line.picks.values(): fix.call(p)
		for k: String in line.depth: line.depth[k] = int(line.depth[k])
	return w
