extends RefCounted
## Where a standing body stands (standIdle): clear of the scene's bodies, and within reach of what it reaches for. The body is the rest pose's
## legs, feet and hips as capsules with the arms hanging; a body whose top is under SUPPORT m (a floor, a mat, a low step) is stood on.
## Ported from CozyClay 3.3.10 src/motion3/skills/stance.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const MARGIN := 0.01
const SUPPORT := 0.12
const COMFORT := 0.8
const SLIDE := 0.6
const STEP := 0.01
const NEAREST := 0.15
const HANG := 0.62
## [from, to, radius] of the standing body, as in qa/geometry.gd CAPSULES (the foot: ankle to the toe tip).
const PARTS := [["LeftUpLeg", "LeftLeg", 0.07], ["LeftLeg", "LeftFoot", 0.05], ["LeftFoot", "LeftToeBase", 0.045], ["LeftToeBase", "LeftToe_End", 0.04],
	["RightUpLeg", "RightLeg", 0.07], ["RightLeg", "RightFoot", 0.05], ["RightFoot", "RightToeBase", 0.045], ["RightToeBase", "RightToe_End", 0.04],
	["LeftUpLeg", "RightUpLeg", 0.095], ["Hips", "Spine2", 0.12]]
const DIRS := [[0.0, -1.0], [1.0, 0.0], [-1.0, 0.0], [sqrt(0.5), -sqrt(0.5)], [-sqrt(0.5), -sqrt(0.5)]]

## The standing body's sample points [p, r] at ground point c = [x, z] facing heading h: legs, feet, hips and the arms at the sides.
static func _body_points(sk: Sk, c: Array, h: float) -> Array:
	var x := sk.index; var p := sk.rest64; var hip: Array = p[x.Hips]; var out := []
	var at := func(q: Array) -> Array: return V.add([c[0], 0.0, c[1]], V.ry(h, [q[0] - hip[0], q[1], q[2] - hip[2]]))
	var seg := func(a: Array, b: Array, r: float) -> void: for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]: out.append([V.add(a, V.scale(V.sub(b, a), t)), r])
	for q: Array in PARTS: if x.has(q[0]) and x.has(q[1]): seg.call(at.call(p[x[q[0]]]), at.call(p[x[q[1]]]), q[2])
	for side: String in ["Left", "Right"]:
		var sh: Array = p[x[side + "Arm"]]; seg.call(at.call(sh), at.call([sh[0] + signf(sh[0] - hip[0]) * 0.04, sh[1] - HANG * sk.rig_scale("arm"), sh[2]]), 0.045)
	return out

## The bodies a stance must stay clear of: every scene body whose top is above SUPPORT m, but those in `skip`.
static func _obstacles(scene: Dictionary, skip := {}) -> Array:
	return scene.objects.keys().filter(func(id: String) -> bool: return not skip.has(id) and top_of(scene.objects[id]) > SUPPORT).map(func(id: String) -> Dictionary: return scene.objects[id])
static func top_of(o: Dictionary) -> float: return Scene.pos64(o)[1] + 2.0 * Scene.half64(o)[1] * Scene.rot64(o)[4]

## How far the body at c, h is clear of the boxes (m, past MARGIN; negative inside one by that much).
static func _clearance(sk: Sk, boxes: Array, c: Array, h: float) -> float:
	var worst := INF
	for q: Array in _body_points(sk, c, h): for b: Dictionary in boxes: worst = minf(worst, Scene.distance64(q[0], b) - q[1] - MARGIN)
	return worst

## A stance at c ([x, z]) facing h moved the least distance out of the scene's bodies, straight back first, then sideways, then the diagonals:
## {at, moved}, or null when it is clear or nothing within SLIDE is.
static func clear_stance(sk: Sk, scene: Dictionary, c: Array, h: float) -> Variant:
	var boxes := _obstacles(scene)
	if boxes.is_empty() or _clearance(sk, boxes, c, h) >= 0: return null
	var d := STEP
	while d <= SLIDE + 1e-9:
		for dir: Array in DIRS:
			var v := V.ry(h, [dir[0] * d, 0.0, dir[1] * d]); var at := [c[0] + v[0], c[1] + v[2]]
			if _clearance(sk, boxes, at, h) >= 0: return {"at": at.map(four), "moved": JS.fixed(d, 2).to_float()}
		d += STEP
	return null
static func four(x: float) -> float: return JS.fixed(x, 4).to_float()

## The standing body at c facing h: its least distance to the bodies not in `skip` (m, negative inside).
static func stand_clearance(sk: Sk, scene: Dictionary, c: Array, h: float, skip := {}) -> float:
	var boxes := _obstacles(scene, skip); return _clearance(sk, boxes, c, h) if boxes.size() else INF

## The world point an anchor definition names on the still scene: world p; an object's (or a group's) `local` point, its base without one; with
## `grasp` and no `local` the centre of its parts. Null for any other kind.
static func _anchor_point(scene: Dictionary, a: Variant) -> Variant:
	if not a is Dictionary: return null
	if a.get("kind") == "world" and a.get("p") is Array: return a.p
	if a.get("kind") != "object": return null
	var o: Variant = Obj.rest_pose(scene, str(a.get("object")))
	if o == null: return null
	if not a.get("grasp") or a.get("local"): return V.add(Scene.pos64(o), V.apply(Scene.rot64(o), a.local if a.get("local") is Array else [0.0, 0.0, 0.0]))
	var sum := [0.0, 0.0, 0.0]; var parts := Obj.parts_of(scene, a.object)
	for id: String in parts: var p: Dictionary = scene.objects[id]; sum = V.add(sum, V.scale(V.add(Scene.pos64(p), V.apply(Scene.rot64(p), [0.0, Scene.half64(p)[1], 0.0])), 1.0 / parts.size()))
	return sum

## The stance for a standIdle with no `at`: it keeps its facing and steps up to the anchor of the first reachGrip after it in `use`, the reaching
## shoulder in line with it and COMFORT of the arm's length away (NEAREST m ahead at least), then straight back out of any body in the way.
## {at, heading, anchor, moved}, or null when no reachGrip follows or its anchor has no still point.
static func reach_stance(ctx: Dictionary) -> Variant:
	var sk: Sk = ctx.sk; var next: Variant = null; var use: Array = ctx.get("use", [])
	for i in range(int(ctx.get("index", -1)) + 1, use.size()): if use[i] is Dictionary and use[i].get("skill") == "reachGrip": next = use[i]; break
	if next == null: return null
	var args: Dictionary = next.args if next.get("args") is Dictionary else {}; var t: Variant = _anchor_point(ctx.scene, args.define if args.get("define") != null else ctx.get("anchors", {}).get(args.get("anchor")))
	if t == null: return null
	var x := sk.index; var p := sk.rest64; var side := "Left" if args.get("side") == "l" else "Right"; var hip: Array = p[x.Hips]; var sh: Array = p[x[side + "Arm"]]
	var arm := V.ln(V.sub(p[x[side + "ForeArm"]], sh)) + V.ln(V.sub(p[x[side + "Hand"]], p[x[side + "ForeArm"]])) + V.ln(V.sub(p[x[side + "HandMiddle2"]], p[x[side + "Hand"]]))
	var dy: float = sh[1] - t[1]; var ahead := maxf(NEAREST, sqrt(maxf(0.0, (COMFORT * arm) * (COMFORT * arm) - dy * dy)))
	var h: float = ctx.args.heading if ctx.args.get("heading") != null else ctx.state.get("yaw", 0.0); var boxes := _obstacles(ctx.scene)
	var off := V.ry(h, [sh[0] - hip[0], 0.0, sh[2] - hip[2] + ahead]); var c0 := [t[0] - off[0], t[2] - off[2]]; var c := c0; var moved := 0.0
	while moved <= SLIDE + 1e-9 and boxes.size() and _clearance(sk, boxes, c, h) < 0:
		var back := V.ry(h, [0.0, 0.0, -(moved + STEP)]); c = [c0[0] + back[0], c0[1] + back[2]]; moved += STEP
	return {"at": c.map(four), "heading": h, "anchor": args.get("anchor"), "moved": JS.fixed(moved, 2).to_float()}
