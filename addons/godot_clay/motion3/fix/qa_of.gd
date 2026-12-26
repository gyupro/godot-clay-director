extends RefCounted
## QA of a take inside the fix pass, its frame ranges following the time map: what a fix that must not make QA worse measures with.
## Ported from CozyClay 3.3.10 src/motion3/fix/qa-of.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const QA := preload("res://addons/godot_clay/motion3/qa/index.gd")

## The checks of `checks` with their frame ranges on the final timeline.
static func warped(m: Motion, checks: Dictionary) -> Dictionary:
	if m.time_map == null: return checks
	var c := checks.duplicate(true); var w := func(r: Variant) -> Variant: return [JS.round_i(m.time_map.call(r[0])), JS.round_i(m.time_map.call(r[1]))] if r is Array else r
	for name: String in ["contacts", "orient", "below"]: for k: Dictionary in c.get(name, []): if k.has("when"): k.when = w.call(k.when)
	for k: Dictionary in c.get("clearance", []): if k.has("frames"): k.frames = w.call(k.frames)
	return c

static func qa_of(m: Motion) -> Dictionary:
	var spec := m.spec.duplicate(); spec.checks = warped(m, m.spec.get("checks", {}))
	return QA.run_motion_qa(m, spec, {"explain": false})
