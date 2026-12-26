extends RefCounted
## What a flight fix may not do: put a part deeper into something than the keyed flight did, lose a goal it met, or add a hard POP on the
## flight's push-off or impact frames. A fix that does gives the flight its frames back and says so.
## Ported from CozyClay 3.3.10 src/motion3/fix/flight-gate.js (AGPL-3.0-or-later). Runs are [a, b] indexes of m.frames.

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Objects := preload("res://addons/godot_clay/motion3/qa/object_checks.gd")
const People := preload("res://addons/godot_clay/motion3/qa/people_checks.gd")
const Goals := preload("res://addons/godot_clay/motion3/qa/goals.gd")
const Flight := preload("res://addons/godot_clay/motion3/qa/flight_checks.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const TOL := 0.001                # deeper than before by less than this is the same depth
const KINDS := ["COLLIDE", "REACH", "PERSON"]

var _keyed := {}                  # run start -> its reading before any flight fix
var _met := {}
var _pops := {}

## "<index> <subject>" -> [subject, value] over the frames a..b.
static func _reading(m: Motion, a: int, b: int) -> Dictionary:
	var checks: Dictionary = m.spec.get("checks", {}); var limits := Checks.limits_of(checks); var at := {}
	var push := func(_kind: String, msg: String, f: int, value: float, _limit := 0.0) -> void:
		var key := "%d %s" % [f, msg]
		if not at.has(key) or at[key][1] < value: at[key] = [msg, value]
	for f in range(a, b + 1): Checks.world_checks(m.sk, m.frames[f], f, Ground.spheres(m, f), limits, checks.get("allow"), push)
	for i: Dictionary in Objects.object_checks(m, checks) + People.people_checks(m, checks, a, b): if i.kind in KINDS and i.frame >= a and i.frame <= b: push.call(i.kind, i.msg, i.frame, i.value)
	return at

static func _goals_met(m: Motion) -> Dictionary:
	var out := {}; var goals: Array = m.spec.get("goals", [])
	if goals.size(): for r: Dictionary in Goals.goal_checks(m, goals).results: if r.ok: out[r.name] = true
	return out

static func make(m: Motion, runs: Array, pops: Dictionary) -> RefCounted:
	var g := new(); g._met = _goals_met(m); g._pops = pops
	for r: Array in runs: g._keyed[r[0]] = _reading(m, r[0], r[1])
	return g

## What the move of run [a, b] did wrong: {into: [subjects], depth, lost?: [goals], pops?: ["<joint> f<frame>"]}, or null.
func hit(m: Motion, a: int, b: int) -> Variant:
	var was: Dictionary = _keyed[a]; var into := {}; var depth := 0.0; var now := _reading(m, a, b)
	for key: String in now: if now[key][1] > (was[key][1] if was.has(key) else 0.0) + TOL: into[now[key][0]] = true; depth = maxf(depth, now[key][1])
	var met := _goals_met(m) if _met.size() else _met; var lost := _met.keys().filter(func(g: String) -> bool: return not met.has(g)); var added := []; var at := Flight.contact_frames(a, b); var pops := Flight.pops_of(m)
	for key: String in pops: var i: Dictionary = pops[key]; if i.frame in at and i.value > Flight.POP_HARD and not _pops.has(key): added.append("%s f%d" % [key.get_slice(" ", 0), i.frame + m.f0])
	if into.is_empty() and lost.is_empty() and added.is_empty(): return null
	var out := {"into": into.keys(), "depth": Ease.round4(depth)}
	if lost.size(): out.lost = lost
	if added.size(): out.pops = added
	return out

## "enter <subjects> by <depth> m" and / or "lose goal <names>".
static func says(h: Dictionary) -> String:
	var out := []
	if h.into.size(): out.append("enter %s by %s m" % [", ".join(h.into), JS.num(h.depth)])
	if h.has("lost"): out.append("lose goal " + ", ".join(h.lost))
	if h.has("pops"): out.append("add a POP over %d cm/f^2 (%s)" % [JS.round_i(Flight.POP_HARD * 100.0), ", ".join(h.pops)])
	return " and ".join(out)
