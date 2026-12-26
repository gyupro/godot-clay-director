extends RefCounted
## smokeCigarette from any posture, and dressed with kits. args.kit = {cig, lighter, exhale?}: the kits' group ids ride the props cig and lighter at
## the grip and their lit parts switch with the skill's channels. A part is found by what it is, not by its name: under the cigarette a glowing
## body and a light (the ember) and an effect (the tip's smoke); under the lighter a glowing body and a light (the flame). exhale follows the
## mouth, facing forward, and shows while the exhale channel is on. Squatting (the hips keyed low before f0) the cigarette rests over the right
## knee and the hand leaves the lips straight ahead first (anchor mouthOut).
## Ported from CozyClay 3.3.10 src/motion3/skills/smoke-kit.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const KIT_FIELDS := ["cig", "lighter", "exhale"]
const KIT_OF := {"cig": "cigarette", "lighter": "lighter"}
const EXHALE := {"follow": "landmark:mouth", "aim": "face", "visible": "exhale"}
const SQUAT_HIPS := 0.7
const OVER_KNEE := [-0.05, 0.07, 0.1]
const REST_REACH := 0.88
const OUT_AHEAD := 0.2
const SIDE_POCKET := [0.245, 0.08, 0.02]
## The pockets on the standing body (body frame: left +x), where the hands fetch the kit.
const POCKET := {"l": [0.13, -0.035, 0.08], "r": [-0.13, -0.035, 0.08]}
const POCKET_DEPTH := {"cig": 0.03, "lighter": 0.045}
const SQUAT_POCKET := 0.07
const POCKET_TOUCH := 0.04

## [id, entry, whether it is a body] of every record under group `root`.
static func _parts_under(scene: Dictionary, root: String) -> Array:
	var out := []
	for id: String in scene.objects: if root in scene.objects[id].get("ancestors", []): out.append([id, scene.objects[id], true])
	for id: String in scene.get("others", {}): if root in scene.others[id].get("ancestors", []): out.append([id, scene.others[id], false])
	return out

## The spec.objects entries args.kit asks for and the pocket allowances: {objects, allow}, {} without a kit, {error} for a wrong one.
## at: absolute frames cig, lit, unlit (the cigarette and the lighter appear, the lighter goes back) and squat: the squat's pockets.
static func kit_objects(ctx: Dictionary, at: Dictionary) -> Dictionary:
	if not ctx.args.has("kit"): return {}
	var kit: Variant = ctx.args.kit; var scene: Dictionary = ctx.scene
	if not kit is Dictionary: return Book.refuse(ctx.tag, "args.kit must be { cig, lighter, exhale? } (kit root ids), got %s" % JS.json(kit))
	for f: String in kit: if not f in KIT_FIELDS: return Book.refuse(ctx.tag, "args.kit has unknown field \"%s\"; fields: %s" % [f, ", ".join(KIT_FIELDS)])
	for role: String in KIT_OF: if not kit.get(role) is String or not scene.groups.has(kit[role]): return Book.refuse(ctx.tag, "args.kit.%s %s is not a group in the scene; object.createKit { kit: \"%s\" } answers its rootId" % [role, JS.json(kit[role]) if kit.has(role) else "undefined", KIT_OF[role]])
	var cig: String = kit.cig; var lighter: String = kit.lighter
	var objects := {cig: {"prop": "cig", "grab": at.cig, "at": [0.0, 0.0, 0.0], "along": [0.0, 0.0, 1.0], "visible": "cig_vis"},
		lighter: {"prop": "lighter", "grab": at.lit, "release": at.unlit, "at": [0.0, 0.0, 0.0], "along": [0.0, 1.0, 0.0], "visible": "lit_vis"}}
	for p: Array in _parts_under(scene, cig):
		if (p[2] and p[1].get("glow")) or (not p[2] and p[1].get("renderer") == "light"): objects[p[0]] = {"visible": "ember_vis", "level": "ember"}
		elif not p[2] and p[1].get("renderer") == "effect": objects[p[0]] = {"visible": "ember_vis"}
	for p: Array in _parts_under(scene, lighter): if (p[2] and p[1].get("glow")) or (not p[2] and p[1].get("renderer") == "light"): objects[p[0]] = {"visible": "flame_vis"}
	if kit.has("exhale"):
		var ex: Variant = kit.exhale
		if not ex is String or not (scene.get("others", {}).has(ex) or scene.objects.has(ex) or scene.groups.has(ex)): return Book.refuse(ctx.tag, "args.kit.exhale %s is not a scene object; object.createKit { kit: \"exhale\" } answers its rootId (it follows the mouth)" % JS.json(ex))
		objects[ex] = EXHALE.duplicate()
	var dc: float = SQUAT_POCKET if at.squat else POCKET_DEPTH.cig; var dl: float = SQUAT_POCKET if at.squat else POCKET_DEPTH.lighter
	var rows := [["thigh_r", cig, dc], ["thigh_l", lighter, dl], ["hips", cig, dc], ["hips", lighter, dl]]
	if at.squat: rows += [["shin", cig, SQUAT_POCKET], ["shin", lighter, SQUAT_POCKET], ["hand_l", "thigh_l", POCKET_TOUCH], ["hand_r", "thigh_r", POCKET_TOUCH], ["hand", "hips", POCKET_TOUCH]]
	return {"objects": objects, "allow": rows.map(func(q: Array) -> Dictionary: return {"part": q[0], "object": q[1], "depth": q[2]})}

## For a squat keyed before f0, the body-frame anchors {hold, mouthOut, lpocket, rpocket}: the resting hand over the right knee, the point the
## hand leaves the lips toward, the side pockets; {} when the pose is not a squat.
static func squat_anchors(ctx: Dictionary) -> Dictionary:
	var sk: Sk = ctx.sk; var state: Dictionary = ctx.state; var x := sk.index; var p := sk.rest64
	if not state.root[1] < SQUAT_HIPS * p[x.Hips][1]: return {}
	var s: Sk.State = Pose.pose(sk, state).s; var yaw: float = state.yaw if state.get("yaw") != null else 0.0; var shoulder := V.of(s.P[x.RightArm])
	var body := func(q: Array) -> Array: return V.ry(-yaw, V.sub(q, state.root))
	var arm := V.ln(V.sub(p[x.RightForeArm], p[x.RightArm])) + V.ln(V.sub(p[x.RightHand], p[x.RightForeArm]))
	var over := V.add(V.of(s.P[x.RightLeg]), V.ry(yaw, OVER_KNEE)); var far := V.ln(V.sub(over, shoulder))
	var hold: Array = body.call(V.add(shoulder, V.scale(V.sub(over, shoulder), REST_REACH * arm / far)) if far > REST_REACH * arm else over)
	var out := V.add(body.call(V.of(Sk.bone_point(s, x.Head, sk.landmarks.mouth))), [0.0, 0.0, OUT_AHEAD]); var skin: Variant = Body.wrist_body(sk)
	# squatting, the front pockets fold into the hip crease under the thighs: the hands go to the side pockets, kept off the skin
	var pocket := func(sg: float) -> Array:
		var at := V.add(state.root, V.ry(yaw, [sg * SIDE_POCKET[0], SIDE_POCKET[1], SIDE_POCKET[2]]))
		return body.call(V.of(Body.keep_out(skin.body, sk, s, V.to(at), Body.HAND_CLEAR, skin.skip)) if skin != null else at)
	return {"hold": hold.map(r3), "mouthOut": out.map(r3), "lpocket": pocket.call(1.0).map(r3), "rpocket": pocket.call(-1.0).map(r3)}
static func r3(v: float) -> float: return JS.round_to(v, 3)
