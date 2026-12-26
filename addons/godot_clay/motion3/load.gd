extends RefCounted
## What a hand holds weighs on its arm: its mass, the sag of the wrist under it, the N m on the shoulder and QA's LOAD.
## Ported from CozyClay 3.3.10 src/motion3/load.js and mass.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Shapes := preload("res://addons/godot_clay/motion3/shapes.gd")
const Seat := preload("res://addons/godot_clay/motion3/seat.gd")
const Anchors := preload("res://addons/godot_clay/motion3/compiler/anchors.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const LOAD_UNITS := "load: what each hand carries, kg, and its most N m (mass x 9.81 x the shoulder-to-wrist distance across) at f; frames [first, last] held"
const BALL := 0.15
const BALL_SIZE := 0.12
const DENSITY := 400.0
const G := 9.81
const LIGHT := 2.0
const SAG_MAX := 0.06
const SAG_PER_KG := 0.006
const ONE_HAND := 25.0
const SECOND := 0.5
const SIDES := {"l": "Left", "r": "Right"}

static func _volume(e: Dictionary) -> float:
	var s := Shapes.shape_of(e)
	return 4.0 / 3.0 * PI * s.r * s.r * s.r if s.kind == "sphere" else PI * s.r * s.r * s.h if s.kind == "cylinder" else 8.0 * e.half.x * e.half.y * e.half.z

## What id weighs (kg): what the spec says, a small ball's 0.15, else its parts' volumes as wood.
static func mass_of(spec: Dictionary, scene: Dictionary, id: String) -> float:
	var o: Variant = spec.get("objects", {}).get(id); var given: Variant = o.get("mass") if o is Dictionary else null
	if JS.is_num(given): return given
	var parts := Obj.parts_of(scene, id); var kg := 0.0
	if parts.size() == 1: var s := Shapes.shape_of(scene.objects[parts[0]]); if s.kind == "sphere" and 2.0 * JS.f64(s.r) < BALL_SIZE: return BALL
	for p: String in parts: kg += _volume(scene.objects[p]) * DENSITY
	return clampf(kg, 0.02, 60.0)

static func _ease(t: float) -> float: var u := clampf(t, 0.0, 1.0); return u * u * (3.0 - 2.0 * u)

## [id, entry, hand] of each carry.
static func _carries(spec: Dictionary) -> Array:
	var out := []; var own: Dictionary = spec.get("objects", {})
	for id: String in own: if Carried.is_carried(own[id]) and spec.get("props", {}).has(own[id].prop): out.append([id, own[id], spec.props[own[id].prop].hand])
	return out

## The world offset the wrist target of hand k takes at frame f for what it carries, or null; free is the arm's share on a plain target.
static func sag_of(m: Motion, k: String, f: int, s: Sk.State, target: Vector3, free: float) -> Variant:
	if not free > 1e-3 or not m.spec.has("objects") or not Seat.grasp_on(m.spec): return null
	for c: Array in _carries(m.spec):
		if c[2] != k or c[1].get("keys"): continue
		var mass := mass_of(m.spec, m.scene, c[0]); var span := Obj.span_of(m, c[1])
		if f < span[0] or f > span[1] or mass * G * Anchors.arm_reach(m.sk, k) < LIGHT: continue
		var drop := minf(SAG_MAX, SAG_PER_KG * mass) * _ease(float(f - span[0]) / Seat.SETTLE) * _ease(float(span[1] - f) / Seat.SETTLE) * free
		if not drop > 0: return null
		var to := s.P[m.sk.index[SIDES[k] + "Arm"]] - target; to.y = 0
		return Vector3(0, -drop, 0) + (M.norm(to) * drop if to.length() > 1e-6 else Vector3.ZERO)
	return null

## Calls fn(id, entry, hand, mass, f, nm) for each carry on each solved frame its hand holds it.
static func _each_held(m: Motion, fn: Callable) -> void:
	if not Seat.grasp_on(m.spec): return
	for c: Array in _carries(m.spec):
		var mass := mass_of(m.spec, m.scene, c[0])
		for i in m.frames.size():
			var f := m.f0 + i
			if Obj.hand_of(m, c[0], f) != c[2]: continue
			var s: Sk.State = m.frames[i].s; var d := s.P[m.sk.index[SIDES[c[2]] + "Hand"]] - s.P[m.sk.index[SIDES[c[2]] + "Arm"]]
			fn.call(c[0], c[1], c[2], mass, f, mass * G * Vector2(d.x, d.z).length())

## {hand_l?, hand_r?}, each {object, mass, maxNm, at, frames: [first, last]}; empty when nothing is carried.
static func observe_load(m: Motion) -> Dictionary:
	var out := {}
	_each_held(m, func(id: String, _o: Dictionary, k: String, mass: float, f: int, nm: float) -> void:
		var row: Dictionary = out.get_or_add("hand_" + k, {"object": id, "mass": JS.round_to(mass, 3), "maxNm": 0.0, "at": f, "frames": [f, f]})
		if nm > row.maxNm: row.maxNm = nm; row.at = f
		row.frames[1] = maxi(row.frames[1], f))
	for k: String in out: out[k].maxNm = JS.round_to(out[k].maxNm, 1)
	return out

## True when the other hand is on carry id at f, by an object anchor on it or an anchor on its prop.
static func _second_on(m: Motion, id: String, o: Dictionary, k: String, f: int) -> bool:
	var j := "l" if k == "r" else "r"; var parts: Array = [id] + Obj.parts_of(m.scene, id); var anchors: Dictionary = m.spec.get("anchors", {})
	for name: String in anchors:
		var a: Dictionary = anchors[name]
		if Ch.num_at(m.baked, "w_%s_%s" % [name, j], f) > SECOND and ((a.get("kind") == "object" and a.object in parts) or (a.get("kind") == "prop" and a.prop == o.prop)): return true
	return false

## QA LOAD issues: a hand carrying past ONE_HAND N m with no second hand on the object, in frame order (indexes of m.frames).
static func load_checks(m: Motion) -> Array:
	var issues := []
	_each_held(m, func(id: String, o: Dictionary, k: String, _mass: float, f: int, nm: float) -> void:
		if nm > ONE_HAND and not _second_on(m, id, o, k, f): issues.append({"kind": "LOAD", "msg": "%s holds %s at %.0f N m" % [SIDES[k].to_lower(), id, nm], "frame": f - m.f0, "value": JS.round_to(nm, 1), "limit": ONE_HAND}))
	return JS.sorted_by(issues, func(i: Dictionary) -> float: return i.frame)

const REACH := 10
const STANDOFF := 0.022           # the left palm's axis this far out of the face: its skin is on it, not its bone
const FACES := 4

## Object-local points for the left hand on carry id at frame f, nearest the left shoulder first: the centres of the faces other than the
## bottom and the one the right palm is on, each STANDOFF out. Which is cheapest the distance does not tell, so repair compiles them all.
static func _other_faces(m: Motion, id: String, f: int) -> Array:
	var i := f - m.f0; var pose: Variant = Obj.object_pose_at(m, id, f); var rest: Dictionary = Obj.rest_pose(m.scene, id); var parts := Obj.parts_of(m.scene, id); var part: Variant = m.scene.objects.get(parts[0] if parts.size() else id); var faces := []
	if i < 0 or i >= m.frames.size() or pose == null or part == null or part.get("half") == null: return []
	var s: Sk.State = m.frames[i].s; var x := m.sk.index; var to_local := func(p: Vector3) -> Vector3: return (p - pose.pos) * (pose.R as Basis)
	var c: Vector3 = (part.pos + part.R * Vector3(0, part.half.y, 0) - rest.pos) * (rest.R as Basis); var palm: Vector3 = to_local.call((s.P[x.RightHand] + s.P[x.RightHandMiddle1]) * 0.5); var shoulder: Vector3 = to_local.call(s.P[x.LeftArm]); var on := {}
	for a in 3: for sg: float in [-1.0, 1.0]:
		if a == 1 and sg < 0: continue
		var p := c; p[a] += sg * part.half[a]; faces.append({"p": p, "a": a, "sg": sg})
	for q: Dictionary in faces: if on.is_empty() or absf(palm[q.a] - q.p[q.a]) < absf(palm[on.a] - on.p[on.a]): on = q
	return JS.sorted_by(faces.filter(func(q: Dictionary) -> bool: return not is_same(q, on)), func(q: Dictionary) -> float: return (q.p - shoulder).length()).slice(0, FACES).map(func(q: Dictionary) -> Array:
		return [0, 1, 2].map(func(j: int) -> float: return JS.round_to(q.p[j] + (q.sg * STANDOFF if j == q.a else 0.0), 3)))

## The second hand on a heavy carry; a patch when the right hand holds, with the other faces as candidates.
static func load_hint(x: X, g: Dictionary) -> Variant:
	var side: String = g.subject.get_slice(" ", 0); var id: String = g.subject.get_slice(" ", 2); var o: Variant = x.objects().get(id)
	if o == null: return null
	var span := Obj.span_of(x.m, o); var grab := span[0]; var kg := JS.fixed(mass_of(x.spec, x.m.scene, id), 1)
	var plain := {"cause": "objects.%s (%s kg)" % [id, kg], "hint": "%s weighs %s kg: %s N m on the %s arm at f%d (one hand holds %d); put the %s hand on it too (a reachGrip on an object anchor on %s from f%d), or carry it closer to the body" % [id, kg, JS.fixed(g.worst, 0), side, g.worstFrame, ONE_HAND, "right" if side == "left" else "left", id, grab]}
	var faces := _other_faces(x.m, id, maxi(grab, mini(g.worstFrame, span[1]))) if side == "right" else []
	if faces.is_empty(): return plain
	var name := id + "Other"
	# a big face takes the flat palm against it: a power grip's thumb would go into the box
	var ops := func(local: Array) -> Callable: return func(user: Dictionary) -> Array:
		var anchor := {"kind": "object", "object": id, "local": local, "grasp": "palm"}
		return [{"op": "add", "path": "/anchors/" + name, "value": anchor} if user.get("anchors") is Dictionary else {"op": "add", "path": "/anchors", "value": {name: anchor}},
			{"op": "add", "path": "/use/-", "value": {"skill": "reachGrip", "f0": maxi(0, grab - REACH), "args": {"anchor": name, "side": "l", "reach": mini(REACH, grab) if grab else 1, "hold": maxi(1, span[1] - grab), "release": 1, "fingers": "relaxed"}}}]
	plain.fix = {"ops": ops.call(faces[0]), "candidates": faces.map(ops)}
	return plain
