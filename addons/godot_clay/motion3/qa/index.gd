extends RefCounted
## Motion QA: the general checks of every take, the checks the spec declares, the objects it moves, gravity and spin, the other people, its
## goals and the style checks it opted into. Ported from CozyClay 3.3.10 src/motion3/qa/index.js (AGPL-3.0-or-later).
## total counts issues (one per failing frame), problems the groups; warnings never fail a take.

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Load := preload("res://addons/godot_clay/motion3/load.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Flight := preload("res://addons/godot_clay/motion3/qa/flight_checks.gd")
const Spec := preload("res://addons/godot_clay/motion3/qa/spec_checks.gd")
const Objects := preload("res://addons/godot_clay/motion3/qa/object_checks.gd")
const Grasp := preload("res://addons/godot_clay/motion3/qa/grasp_checks.gd")
const Finger := preload("res://addons/godot_clay/motion3/qa/finger_checks.gd")
const Goals := preload("res://addons/godot_clay/motion3/qa/goals.gd")
const Wrist := preload("res://addons/godot_clay/motion3/qa/wrist_checks.gd")
const People := preload("res://addons/godot_clay/motion3/qa/people_checks.gd")
const Arm := preload("res://addons/godot_clay/motion3/qa/arm_checks.gd")
const Drift := preload("res://addons/godot_clay/motion3/qa/held_drift.gd")
const Reach := preload("res://addons/godot_clay/motion3/qa/key_reach.gd")
const Explain := preload("res://addons/godot_clay/motion3/qa/explain.gd")

## {ok, total, problems, goals?, groups, warnings?}; frames are absolute. opts.issues adds the ungrouped issues; opts.explain (on unless false) gives
## the groups cause and hint, and a patch on opts.user_spec, the spec as sent.
static func run_motion_qa(m: Motion, spec: Dictionary, opts := {}) -> Dictionary:
	var checks: Dictionary = spec.get("checks", {}); var goals := Goals.goal_checks(m, spec.get("goals", [])); var runs := Style.air_runs(m, checks.get("supports", []))
	var issues: Array = Flight.contact_pops(m, Checks.general_checks(m, checks)) + Spec.spec_checks(m, checks) + Objects.object_checks(m, checks) + Grasp.grasp_checks(m) + Finger.finger_checks(m) + Load.load_checks(m) \
		+ Style.float_checks(m, runs) + Flight.flight_checks(m, runs) + Style.style_checks(m, checks, Checks.limits_of(checks)) + Wrist.wrist_issues(m) + People.people_checks(m, checks) + Drift.held_drift_issues(m) + Reach.key_reach_issues(m, spec) + goals.issues
	if m.f0: for i: Dictionary in issues: i.frame += m.f0
	var groups := Sev.summarize(issues)
	if opts.get("explain", true): Explain.explain_groups(m, spec, groups, opts.get("user_spec"))
	var warnings := Arm.arm_warnings(m); var out := {"ok": issues.is_empty(), "total": issues.size(), "problems": groups.size(), "groups": groups}
	if spec.has("goals"): out.goals = goals.results
	if warnings.size(): out.warnings = warnings
	if opts.get("issues"): out.issues = issues
	return out
