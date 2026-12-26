extends RefCounted
## Which QA groups block a take (what a viewer sees, or what breaks the request) and which are warnings.
## Ported from CozyClay 3.3.10 src/motion3/qa/blocking.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const DEEP := 0.05
const POP_HARD := 0.25
const REACH_GAP := 0.03
const NEAR := 0.05
const REST_SHARE := 0.5           # a FLOAT run rests when this share of its frames has a body part within NEAR of a surface
const ALWAYS := ["GOAL", "KEY", "CONTACT", "LOAD", "TELEPORT", "FLIP", "GRAB", "CATCH"]
const DEPTH := ["COLLIDE", "BODY", "SELF", "FACE", "PERSON", "OBJECT"]
const TIPS := ["Thumb4", "Index4", "Middle4", "Ring4", "Pinky4"]
const HEAD_R := 0.09
const TIP_R := 0.008
const LEGS := {"thighs overlap": ["UpLeg", "Leg"], "shins touch": ["Leg", "Foot"]}
static var _hands := RegEx.create_from_string("^(fingers|thumb|palm|hand|tips)(_[lr])?$")
static var _floor_parts := RegEx.create_from_string("^(hips|torso_lo|torso_hi|neck|shoulder(_[lr])?|head|thigh_[lr]|shin_[lr]|foot_[lr]|(Left|Right) sole)$")
static var _miss := RegEx.create_from_string("^(arm|leg)_miss_([lr])$")
static var _accel := RegEx.create_from_string("accel ([\\d.]+) cm/f\\^2")
static var _anchor := RegEx.create_from_string("\\banchor\\b")

## The worst value of g, from the subject when the group carries none; null when neither says.
static func _worst_of(g: Dictionary) -> Variant:
	if JS.is_num(g.get("worst")): return g.worst
	var pop := _accel.search(g.get("subject", "")) if g.get("kind") == "POP" else null
	return pop.get_string(1).to_float() / 100.0 if pop != null else null

## seen is what the take measured for g (measure_group): {rests}, {on_surface} or {depth}; without it those block.
static func is_blocking(g: Dictionary, seen := {}) -> bool:
	var kind: String = g.get("kind", ""); var subject: String = g.get("subject", ""); var worst: Variant = _worst_of(g)
	if kind in ALWAYS: return true
	if kind == "POP": return worst == null or worst > POP_HARD
	if kind == "FLOAT": return not seen.get("rests", false)
	if kind == "REACH":
		if _miss.search(subject) == null or (worst != null and worst <= REACH_GAP): return false
		return _anchor.search(g.get("cause", "")) != null or seen.get("on_surface", true)
	if kind == "GROUND": var at := subject.find(" below floor"); return at > 0 and _floor_parts.search(subject.left(at)) != null and (worst == null or worst > DEEP)
	if not kind in DEPTH: return false
	if kind == "COLLIDE" and " x " in subject and _hands.search(subject.get_slice(" x ", 0)) != null: return false
	var depth: Variant = seen.get("depth") if LEGS.has(subject) else worst
	return depth == null or depth > DEEP

## The end of a limb: a hand's wrist, knuckles and fingertips, or a foot's sole, as [point, skin radius].
static func _limb_points(sk: Sk, s: Sk.State, limb: String, side: String) -> Array:
	if limb == "leg": return G.sole_points(sk, s, side).values().map(func(p: Vector3) -> Array: return [p, 0.0])
	return (["Hand", "HandMiddle1"] + TIPS.map(func(t: String) -> String: return "Hand" + t)).map(func(j: String) -> int: return sk.at(side + j)).filter(func(b: int) -> bool: return b >= 0).map(func(b: int) -> Array: return [s.P[b], TIP_R])

static func _body_points(sk: Sk, s: Sk.State) -> Array:
	var pts := []; var x := sk.index
	for c: Array in G.capsules_for(sk): for p in G.seg_points(s.P[x[c[1]]], s.P[x[c[2]]], 3): pts.append([p, c[3]])
	if x.has("HeadTop_End"): for p in G.seg_points(s.P[x.Head], s.P[x.HeadTop_End], 3): pts.append([p, HEAD_R])
	for side: String in ["Left", "Right"]: pts.append_array(_limb_points(sk, s, "arm", side)); pts.append_array(_limb_points(sk, s, "leg", side))
	return pts

## How far the nearest skin of these points is from the floor, a top under it or a scene body at index i (< 0: in it).
static func _gap_at(m: Motion, i: int, pts: Array) -> float:
	var gap := INF; var boxes := Ground.spheres(m, i)
	for q: Array in pts:
		gap = minf(gap, q[0].y - Ground.ground_y(m, i, q[0]) - q[1])
		for b: Dictionary in boxes: if (q[0] - b.c).length() - b.r - q[1] < gap: gap = minf(gap, G.sd_box(q[0], b.box) - q[1])
	return gap

## At most n items spread over the list.
static func _spread(list: Array, n := 48) -> Array: return list if list.size() <= n else range(n).map(func(k: int) -> Variant: return list[JS.round_i(k * (list.size() - 1) / float(n - 1))])

static func _measured(g: Dictionary) -> bool:
	return g.kind == "FLOAT" or (g.kind == "REACH" and _miss.search(g.subject) != null and _anchor.search(g.get("cause", "")) == null) or (g.kind == "SELF" and LEGS.has(g.subject))

## What the take shows for group g ({} when its kind needs nothing); group frames are absolute.
static func measure_group(m: Motion, g: Dictionary) -> Dictionary:
	var n := m.frames.size(); var sk := m.sk
	if n == 0: return {}
	var at := func(f: int) -> int: return clampi(f - m.f0, 0, n - 1)
	var first: int = at.call(g.get("first", 0)); var span := range(first, maxi(first, at.call(g.get("last", g.get("first", 0)))) + 1)
	if g.kind == "FLOAT":
		# one group holds every float run of the take: each run must rest on something
		var air := {}; var runs := []
		for i: Dictionary in Style.float_checks(m, Style.air_runs(m, m.spec.get("checks", {}).get("supports", []))): air[i.frame] = true
		var list: Array = air.keys() if air.size() else span; list.sort()
		for i: int in list:
			if runs.size() and i == runs[-1][-1] + 1: runs[-1].append(i)
			else: runs.append([i])
		return {"rests": runs.all(func(run: Array) -> bool: var some := _spread(run, 24); return some.filter(func(i: int) -> bool: return _gap_at(m, i, _body_points(sk, m.frames[i].s)) <= NEAR).size() >= REST_SHARE * some.size())}
	var miss := _miss.search(g.subject) if g.kind == "REACH" else null
	if miss != null:
		var i: int = at.call(g.get("worstFrame", g.get("first", 0))); var worst: Variant = _worst_of(g)
		return {"on_surface": _gap_at(m, i, _limb_points(sk, m.frames[i].s, miss.get_string(1), "Left" if miss.get_string(2) == "l" else "Right")) <= (worst if worst != null else 0.0) + NEAR}
	if g.kind == "SELF" and LEGS.has(g.subject):
		var a: String = LEGS[g.subject][0]; var b: String = LEGS[g.subject][1]; var touch: float = g.limit if JS.is_num(g.get("limit")) else G.leg_gap(sk, g.subject); var depth := -INF
		for i: int in _spread(span): var p: PackedVector3Array = m.frames[i].s.P; depth = maxf(depth, touch - G.seg_dist(p[sk.index["Left" + a]], p[sk.index["Left" + b]], p[sk.index["Right" + a]], p[sk.index["Right" + b]]))
		return {"depth": depth}
	return {}

## The groups with `blocking` set, the blocking ones first. m: the take to measure on, or null.
static func mark_blocking(groups: Array, m: Motion = null) -> Array:
	var on := []; var off := []
	for g: Dictionary in groups:
		var c := g.duplicate(); c.blocking = is_blocking(g, measure_group(m, g) if m != null and _measured(g) else {})
		(on if c.blocking else off).append(c)
	return on + off

static func blocking_of(groups: Array) -> Array: return groups.filter(func(g: Dictionary) -> bool: return g.blocking if g.get("blocking") is bool else is_blocking(g))

## Blocking problems in a QA result; a failed one without groups counts its problems.
static func blocking_count(qa: Dictionary) -> int:
	if qa.get("ok"): return 0
	var groups: Array = qa.get("groups", [])
	return blocking_of(groups).size() if groups.size() else maxi(1, qa.get("problems", qa.get("total", 1)))

## "1 blocking, 2 warnings".
static func blocking_say(qa: Dictionary) -> String:
	var b := blocking_count(qa); var w := maxi(0, qa.get("groups", []).size() - b)
	return "%d blocking, %d warning%s" % [b, w, "" if w == 1 else "s"]
