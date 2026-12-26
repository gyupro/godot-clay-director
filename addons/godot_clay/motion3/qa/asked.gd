extends RefCounted
## Measured, not judged (observations.asked): what the spec asked against what the take did, one line per skill, contact and goal.
## Ported from CozyClay 3.3.10 src/motion3/qa/asked.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Refs := preload("res://addons/godot_clay/motion3/refs.gd")
const Spec := preload("res://addons/godot_clay/motion3/qa/spec_checks.gd")
const Grasp := preload("res://addons/godot_clay/motion3/qa/grasp_checks.gd")
const Goals := preload("res://addons/godot_clay/motion3/qa/goals.gd")
const MAX_SKILLS := 8
const MAX_CONTACTS := 6
const MAX_GOALS := 8
const OFF := 0.05
const YAW_OFF := 5.0
const MEANING := {"top": " (box top)", "base": " (box base)", "center": " (box centre)", "rim": " (opening)"}

static func _m3(x: float) -> String: return JS.num(JS.round_to(x, 3))
static func _list(v: Array) -> String: return "[%s]" % ", ".join(PackedStringArray(v.map(_m3)))
static func _cm(v: float) -> String: return JS.num(JS.round_to(v * 100.0, 1))
static func _wrap(d: float) -> float: return fmod(fmod(d, 360.0) + 540.0, 360.0) - 180.0

## A ref with what an object point is: "object:cup.top (box top)".
static func _named(ref: String, bare: bool) -> String:
	if not ref.begins_with("object:") or ref.length() < 8: return ref
	var hit := Goals._point.search(ref)
	return ref + (MEANING[hit.get_string(2)] if hit != null else " (surface)" if bare else MEANING.center)

## The feet's midpoint (x, z) and the heading at timeline frame f, or null outside the compiled window.
static func _stand_at(m: Motion, f: int) -> Variant:
	var fr: Variant = m.own_frame(f)
	if fr == null: return null
	var c: Vector3 = (fr.s.P[m.sk.index.LeftFoot] + fr.s.P[m.sk.index.RightFoot]) / 2.0
	return {"at": Vector2(c.x, c.z), "yaw": fr.c.get("yaw", 0.0)}

static func _skill_line(m: Motion, u: Dictionary, i: int, use: Variant) -> String:
	var at := func(f: float) -> int: return clampi(JS.round_i(m.mapped(f)), 0, m.frame_count - 1)
	var a: int = at.call(u.f0); var b: int = at.call(u.end if u.get("end") != null else u.f0); var end: Variant = _stand_at(m, b); var args: Dictionary = use.get("args", {}) if use is Dictionary else {}
	if end == null: return ""
	var line := "use[%d] %s%s%s f%d-%d: at %s yaw %d" % [i, u.skill, " " + str(args.side) if args.get("side") else "", " " + str(args.anchor) if args.get("anchor") else "", a, b, _list([end.at.x, end.at.y]), JS.round_i(_wrap(end.yaw))]
	var heading: Variant = args.get("heading")
	if heading is Array: heading = heading[-1] if heading.size() else null
	if JS.is_num(heading) and absf(_wrap(end.yaw - heading)) > YAW_OFF: line += " (asked %s)" % JS.num(heading)
	var to: bool = args.get("to") is Array; var goal: Variant = Vector2(args.to[0], args.to[-1]) if to else Vector2(args.at[0], args.at[-1]) if args.get("at") is Array and not u.get("placed") else null
	if goal == null: return line
	var d: Vector2 = end.at - goal; var off := d.length()
	if off <= OFF: return line
	var start: Variant = _stand_at(m, a) if args.get("to") else null; var how := _m3(off) + " m off"
	if start != null and (goal - start.at).length() > 1e-6:
		var dir: Vector2 = (goal - start.at).normalized(); var along := d.dot(dir); var aside := absf(d.x * dir.y - d.y * dir.x)
		how = "%s m %s%s" % [_m3(absf(along)), "short" if along < 0 else "past", ", %s m aside" % _m3(aside) if aside > OFF else ""]
	return line + "; %s %s: %s%s" % ["to" if args.get("to") else "at", _list([goal.x, goal.y]), how, ", args.steps set the distance (to only aims)" if args.get("to") and args.has("steps") else ""]

## The hand and object of a power grip a contact's target anchor takes: [k, id], or [].
static func _power_grip(m: Motion, k: Dictionary) -> Array:
	var target: String = k.get("target", ""); var point: String = k.get("point", ""); var a: Variant = m.spec.get("anchors", {}).get(target.substr(7)) if target.begins_with("anchor:") else null
	var hand: Variant = m.spec.get("props", {}).get(point.substr(5).get_slice(".", 0), {}).get("hand") if point.begins_with("prop:") and "." in point else null
	return [hand, a.object] if a != null and a.get("kind") == "object" and a.get("grasp") == "power" and hand in ["l", "r"] else []

static func _contact_line(m: Motion, k: Dictionary) -> String:
	var grip := _power_grip(m, k); var lo: Variant = null; var hi: Variant = null; var first := -1; var last := -1; var palm: Variant = null
	for i in m.frames.size():
		if not Spec.active(m, i, k.get("when")): continue
		var f := i + m.f0; last = f
		if first < 0: first = f
		var p: Variant = Grasp.palm_gap_at(m, grip[0], grip[1], f) if grip.size() else null
		if p != null: palm = [minf(palm[0], p), maxf(palm[1], p)] if palm != null else [p, p]
		var e: Variant = Spec.contact_gap(m, i, k)
		if e == null: continue
		if lo == null or e < lo[0]: lo = [e, f]
		if hi == null or e > hi[0]: hi = [e, f]
	if first < 0: return "%s: never on%s" % [k.name, " (%s never > 0.99)" % k.when if k.get("when") is String else ""]
	return "%s f%d-%d: gap %s (tol %s)%s" % [k.name, first, last, "%s cm f%d .. %s cm f%d" % [_cm(lo[0]), lo[1], _cm(hi[0]), hi[1]] if lo != null else "unknown", _cm(k.get("tol", 0.01)), "; palm centre %s .. %s cm (needs <= 4)" % [_cm(palm[0]), _cm(palm[1])] if palm != null else ""]

static func _goal_line(m: Motion, g: Dictionary, i: int, result: Variant) -> String:
	var kinds := Goals.kinds_of(g); var kind: String = kinds[0] if kinds.size() else ""
	if result == null or result.at == null or not (kind in ["near", "above"] or (not result.ok and kind in ["moved", "still"])): return ""
	var refs: Array = g[kind] if g[kind] is Array else [Goals.moved_ref(g[kind] if ":" in g[kind] else "object:" + g[kind])]; var pts := refs.map(func(r: String) -> Variant: return Refs.ref_point(m, result.at, r))
	if pts.has(null): return ""
	var line := "goal %s f%d: %s" % [Goals.name_of(g, i), result.at, ", ".join(PackedStringArray(range(refs.size()).map(func(j: int) -> String: return "%s %s" % [_named(refs[j], kind == "near"), _list([pts[j].x, pts[j].y, pts[j].z])])))]
	if kind == "near" and g.at is Array and g.at[0] != g.at[1] and g.get("mode", "all") == "all":
		var best: Variant = null
		for f in range(maxi(int(g.at[0]), m.f0), mini(int(g.at[1]), m.f0 + m.frames.size() - 1) + 1): var d: Variant = Refs.ref_distance(m, f, g.near[0], g.near[1]); if d != null and (best == null or d < best[0]): best = [d, f]
		if best != null and best[1] != result.at: line += "; best %s f%d" % [_m3(best[0]), best[1]]
	return line

## Lines for used (the skills run: {skill, f0, end?, placed?}), use (the spec's own entries), checks, goals and their results; or null.
static func observe_asked(m: Motion, ask: Dictionary) -> Variant:
	var lines := []; var results := {}; var use: Array = ask.get("use", []); var used: Array = ask.get("used", []); var goals: Array = ask.get("goals", []); var said := 0
	for r: Dictionary in ask.get("results", []): results[r.name] = r
	for i in mini(MAX_SKILLS, used.size()): lines.append(_skill_line(m, used[i], i, use[i] if i < use.size() else null))
	for k: Dictionary in ask.get("checks", {}).get("contacts", []).slice(0, MAX_CONTACTS): lines.append(_contact_line(m, k))
	for i in goals.size(): var line := _goal_line(m, goals[i], i, results.get(Goals.name_of(goals[i], i))); if line != "" and said < MAX_GOALS: lines.append(line); said += 1
	lines = lines.filter(func(l: String) -> bool: return l != "")
	return lines if lines.size() else null
