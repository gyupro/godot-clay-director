extends SceneTree
## Invalid timeline bounds must not start or reuse a walk plan.
## License: AGPL-3.0-or-later (godot_clay).
const Plan := preload("res://addons/godot_clay/motion3/walk_plan.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
var fails := 0
var checks := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("[walk preflight] FAIL ", what)

func spec(frames: Variant, start: Variant = 4) -> Dictionary:
	return {"schema": "cozyclay.motion-spec.v1", "fps": 24, "frames": frames, "use": [
		{"skill": "standIdle", "f0": 0, "args": {"at": [0, 0]}},
		{"skill": "walkTo", "f0": start, "args": {"to": [0.4, 2.2], "arrive": 120}}]}

func plan(s: Dictionary, sk: Object) -> Dictionary:
	var calls := [0]
	var trial := func(_probe: Dictionary) -> Array: calls[0] += 1; return []
	var plans := Plan.plan_walks(s, {"sk": sk, "scene": Scene.read([]), "trial": trial})
	return {"plans": plans, "calls": calls[0]}

func invalid(s: Dictionary, title: String) -> void:
	var r := plan(s, Rigs.new_skeleton(Motion3.MODEL))
	check(r.calls == 0 and r.plans.is_empty(), "%s: %d trials, %d plans" % [title, r.calls, r.plans.size()])

func _init() -> void:
	for f: Variant in [0, -1, 20001, 120.5, "wrong", null, true, INF, NAN, {"range": [120, 240]}]:
		invalid(spec(f), "frames %s" % str(f))
	for start: Variant in [-1, 4.5, 120, 20000]:
		invalid(spec(120, start), "start %s" % str(start))
	var late := spec(120)
	late.use.append({"skill": "standIdle", "f0": 120, "args": {"at": [0, 0]}})
	invalid(late, "a later skill starts past the end")
	for f: Variant in ["auto", 120, 120.0, 20000]:
		var r := plan(spec(f), Rigs.new_skeleton(Motion3.MODEL))
		check(r.calls > 0 and r.plans.size() == 1, "valid frames %s still planned" % str(f))
	var sk := Rigs.new_skeleton(Motion3.MODEL)
	check(plan(spec("auto"), sk).plans.size() == 1, "valid plan may be cached")
	var cached := plan(spec(0), sk)
	check(cached.calls == 0 and cached.plans.is_empty(), "invalid frames cannot reuse a plan")
	for f: Variant in [0, -1, 20001, 120.5, "wrong"]:
		var r := Motion3.compile({"spec": spec(f)})
		check(r.has("error") and "spec.frames must be an integer" in str(r.get("error")), "invalid frame count is named: %s" % str(f))
	for s: Dictionary in [spec(120, 120), late]:
		var r := Motion3.compile({"spec": s})
		var i: int = s.use.size() - 1
		check(r.has("error") and ("use[%d].f0" % i) in str(r.get("error")), "invalid start is named: use[%d]" % i)
	for start: Variant in [-1, 4.5]:
		var r := Motion3.compile({"spec": spec(120, start)})
		check("repair $.args.spec.use[1].f0" in str(r.get("error")), "a bad start still says how to repair it: %s" % str(start))
	var open := spec("auto")
	open.use.append({"skill": "standIdle", "f0": {"range": [160, 180]}, "args": {"at": [0, 0]}})
	check(plan(open, Rigs.new_skeleton(Motion3.MODEL)).plans.size() == 1, "an open start is not rejected")
	var omitted := spec("auto")
	omitted.erase("frames")
	check(plan(omitted, Rigs.new_skeleton(Motion3.MODEL)).plans.size() == 1, "a missing frame count remains automatic")
	var good := Motion3.compile({"spec": spec("auto")})
	check(good.has("take") and not good.has("error"), "valid automatic frame count compiles")
	print("[walk preflight] DONE checks=%d fails=%d" % [checks, fails])
	quit(mini(fails, 100))
