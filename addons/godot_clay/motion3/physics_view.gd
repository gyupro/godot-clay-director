extends RefCounted
## What there is to draw of the forces in a stored take, as numbers (metres, world, where the take was compiled): the centre of mass and whether it stands over
## the feet, the ground the feet hold, the hips' way through the air beside the parabola gravity asks for, and the path of what swings on a spring. All of it is
## measured by QA's own functions, so a colour made from `state` or `float` is QA's verdict (BALANCE, FLOAT). Every answer is that of the frame asked for.
## Ported from CozyClay 3.3.10 src/motion3/physics-view.js and physics-trail.js (AGPL-3.0-or-later). The drawing itself (src/physics-overlay.js: a ball, tubes,
## dots, their colours) is not here. Ours: marks(), all of it at once.
##
##   var v := PhysicsView.view(take, records); PhysicsView.marks(v, 12)        # keep v: it measures a take once

const V := preload("res://addons/godot_clay/motion3/v64.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Frames := preload("res://addons/godot_clay/motion3/physics_frames.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Ballistic := preload("res://addons/godot_clay/motion3/qa/ballistic.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
## QA judges flights of so many frames or more.
const MIN_RUN := 4
## How many frames a trail reaches back, the one asked for included.
const TRAIL_FRAMES := 24

## {take, motion, checks, limit (m the centre of mass may stand outside the feet)} of a take over the scene's records, or null when there is nothing to measure.
static func view(take: Variant, records: Variant = []) -> Variant:
	var m: Variant = Frames.motion_of(take, records); if m == null: return null
	var checks: Dictionary = m.spec.get("checks", {}) if m.spec.get("checks") is Dictionary else {}; var limit: Variant = JS.field(checks.get("limits"), "balance")
	return {"take": take, "motion": m, "checks": checks, "limit": float(limit if JS.is_num(limit) else Checks.LIMITS.balance)}

static func _frame(v: Dictionary, frame: float) -> int: return clampi(JS.round_i(frame), 0, v.motion.frames.size() - 1) if is_finite(frame) else 0
static func _supports(v: Dictionary) -> Array: return JS.list(v.checks.get("supports"))
static func _balance(v: Dictionary) -> Array:
	if not v.has("balance"): v.balance = Style.balance_frames(v.motion, _supports(v))
	return v.balance

## The centre of mass: {frame, p, ground (the height of the ground under it), state, margin (m inside the feet's edge, null off the ground)}. state: "inside" and
## "outside" the feet by QA's limit, "air" with no foot on the ground, "supported" where a seat or the floor carries the body.
static func com_at(v: Dictionary, frame: float) -> Dictionary:
	var f := _frame(v, frame); var m: Motion = v.motion; var b: Variant = _balance(v)[f]; var on: bool = b is Dictionary; var p: Vector3 = b.com if on else Com.body_centre(m.sk, m.frames[f].s)
	return {"frame": f, "p": p, "ground": Ground.ground_y(m, f, p), "state": ("outside" if -b.margin > v.limit else "inside") if on else "air" if b == null else "supported", "margin": b.margin if on else null}

## The corners of the ground the feet hold, counter-clockwise seen from above, each on the ground its sole point was measured from; [] with no foot down.
static func support_at(v: Dictionary, frame: float) -> PackedVector3Array:
	var f := _frame(v, frame); var b: Variant = _balance(v)[f]; var out := PackedVector3Array()
	if b is String: b = Com.balance_at(v.motion, f)
	if b != null: for p: Vector2 in Com.convex_hull(b.feet): out.append(Vector3(p.x, b.ground[b.feet.find(p)], p.y))
	return out

## Every flight of MIN_RUN frames or more: [{a, b (its frames), from, to (the frames on the ground before and after), float (QA calls it FLOAT), path (the hips from
## `from` to `to`), fit (the parabola over the same frames), worst (the most the parabola is over the hips, m)}]. One that touches an end of the take has none.
static func air_arcs(v: Dictionary) -> Array:
	if v.has("arcs"): return v.arcs
	var m: Motion = v.motion; var hip: int = m.sk.index.Hips; var hips := m.frames.map(func(fr: Dictionary) -> Vector3: return fr.s.P[hip]); var y := PackedFloat64Array(hips.map(func(p: Vector3) -> float: return p.y)); var runs := Style.air_runs(m, _supports(v)); var floats := {}
	for issue: Dictionary in Style.float_checks(m, runs): floats[int(issue.frame)] = true
	v.arcs = []
	for r: Array in runs:
		var arc: Variant = Ballistic.arc(y, r[0], r[1], 9.81 / (m.fps * m.fps), INF) if r[1] - r[0] + 1 >= MIN_RUN else null
		if arc == null: continue
		var path := PackedVector3Array(hips.slice(arc.from, arc.to + 1)); var fit := path.duplicate()
		for i in arc.delta.size(): fit[i + 1].y += arc.delta[i]
		v.arcs.append({"a": r[0], "b": r[1], "from": arc.from, "to": arc.to, "float": range(r[0], r[1] + 1).all(func(f: int) -> bool: return floats.has(f)), "path": path, "fit": fit, "worst": arc.delta[arc.worst - r[0]]})
	return v.arcs

## [{id, local}]: what the take moves on a spring, with its tip: the corner of its boxes farthest from the point it swings about.
static func _tips(v: Dictionary) -> Array:
	if v.has("tips"): return v.tips
	var scene: Dictionary = v.motion.scene; var own: Variant = v.motion.spec.get("objects"); v.tips = []
	for id: String in own if own is Dictionary else {}:
		var rest: Variant = Obj.rest_pose(scene, id); var o: Variant = own[id]; var local := []; var far := 0.0
		if not o is Dictionary or not o.get("spring") or rest == null or JS.field(v.take.get("objects", {}).get(id), "pos") == null: continue
		# in 64 bits: corners as far as each other must not be told apart by their last digits
		var back := V.flip(Scene.rot64(rest)); var from := Scene.pos64(rest)
		for part: String in Obj.parts_of(scene, id):
			var box: Dictionary = scene.objects[part]; var h := Scene.half64(box); var r := Scene.rot64(box)
			for x: int in [-1, 1]: for z0: int in [0, 1, 2, 3]: var c := V.add(Scene.pos64(box), V.apply(r, [x * h[0], (z0 & 2) * h[1], (1 if z0 & 1 else -1) * h[2]])); var q := V.apply(back, V.sub(c, from)); if local.is_empty() or V.ln(q) > far + 1e-9: local = q; far = V.ln(q)
		if local.size(): v.tips.append({"id": id, "local": V.to(local)})
	return v.tips

## [{id, points}]: where the tip of each thing on a spring was, from `length` - 1 frames before `frame` up to it.
static func tip_trails(v: Dictionary, frame: float, length := TRAIL_FRAMES) -> Array:
	var last := _frame(v, frame); var out := []
	for tip: Dictionary in _tips(v):
		var points := PackedVector3Array()
		for f in range(maxi(0, last - length + 1), last + 1): var pose: Variant = Frames.track_pose(v.take.objects[tip.id], f); if pose != null: points.append(pose.pos + pose.R * tip.local)
		out.append({"id": tip.id, "points": points})
	return out

## All there is to draw at a frame. The body's marks (com, support, arcs) belong to the place the take was compiled at and go along when the character is moved;
## the trails are in the world, as the object tracks are.
static func marks(v: Dictionary, frame: float) -> Dictionary: return {"com": com_at(v, frame), "support": support_at(v, frame), "arcs": air_arcs(v), "trails": tip_trails(v, frame)}
