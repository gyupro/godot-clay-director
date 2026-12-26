extends RefCounted
## Car skills. The choreography is written in a template car's frame: centred on the origin facing +Z, its driver door on +X, the seat base at
## y 0.4. The skills place it from the scene: the seat gives the car's position and yaw, the door its hinge, side "r" mirrors everything. Seated
## heights are the template's, standing heights follow the rig.
## Ported from CozyClay 3.3.10 src/motion3/skills/car.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const SEAT_REF := [0.54, 0.4, -0.075]
const FLOOR := 0.4
const X_HIPS := 1.0427487182617188
const THIGHS := {"lthigh": "rthigh", "rthigh": "lthigh"}
## The hands on the thighs, pushing to stand up: letting go as the thighs turn under them, the palms and forearms sweep a few centimetres into
## them for a few frames; the hands, both on the thighs over knees close together, touch.
const THIGH_CONTACT := [{"part": "hand", "object": "thigh*", "depth": 0.07}, {"part": "farm", "object": "thigh*", "depth": 0.07}, {"part": "hand", "object": "hips", "depth": 0.07},
	{"part": "farm", "object": "hips", "depth": 0.07}, {"part": "hand_l", "object": "hand_r", "depth": 0.035}]

## Seat, door and handle ids from args ({car: "Car"} fills the template's names).
static func _car_ids(args: Dictionary, side := "l") -> Dictionary:
	var car: Variant = args.get("car"); var out := {}
	for n: Array in [["seat", "_Seat_Driver"], ["seatBack", "_Seat_Driver_Back"], ["door", "_Door_" + side.to_upper()], ["handle", "_Door_Handle"], ["wheel", "_Steering_Wheel"]]:
		out[n[0]] = args[n[0]] if args.get(n[0]) != null else str(car) + n[1] if car else car
	return out

## sitInSeat({car | seat (+ seatBack, wheel), offset = [0, 0.17, 0.02], floor}): seated, the hands forward at the wheel.
static func sit_in_seat(ctx: Dictionary) -> Dictionary:
	var args: Dictionary = ctx.args; var sk: Sk = ctx.sk; var ids := _car_ids(args); var wrong := Book.no_box(ctx, "seat", ids.seat)
	if wrong.size(): return wrong
	var box: Dictionary = ctx.scene.objects[ids.seat]; var r := Scene.rot64(box); var y := Book.yaw_of(r); var a: float = sk.rest64[sk.index.LeftFoot][1]
	var off: Array = args.offset if args.get("offset") != null else [0.0, 0.17, 0.02]; var ground: float = args.floor if args.get("floor") != null else Scene.pos64(box)[1]
	var root := V.add(V.add(Scene.pos64(box), V.apply(r, [0.0, 2.0 * Scene.half64(box)[1], 0.0])), V.ry(y, off))
	var foot := func(x: float) -> Array: var p := V.add(root, V.ry(y, [x, 0.0, 0.452])); p[1] = ground + a; return p
	var hand := func(x: float) -> Array: return V.add(root, V.ry(y, [x, 0.348, 0.324]))
	var pose := {"root": root, "yaw": y, "pitch": 0.0, "spine_pitch": -12.0, "spine_yaw": 0.0, "spine_roll": 0.0, "head_yaw": 0.0, "head_pitch": 10.0,
		"foot_l": foot.call(0.17), "foot_r": foot.call(-0.17), "fyaw_l": y, "fyaw_r": y, "fpitch_l": 0.0, "fpitch_r": 0.0, "knee_l": [0.15, 0.2, 1.0], "knee_r": [-0.15, 0.2, 1.0],
		"armw_l": 1.0, "armw_r": 1.0, "hand_l": hand.call(0.22), "hand_r": hand.call(-0.22), "elbow_l": [0.6, -1.0, -0.3], "elbow_r": [-0.6, -1.0, -0.3],
		"aswing_l": 0.0, "aswing_r": 0.0, "abend_l": 0.0, "abend_r": 0.0, "wtwist_l": 0.0, "wtwist_r": 0.0, "wflex_l": 0.0, "wflex_r": 0.0}
	var allow := [{"part": "torso_lo", "object": ids.seat, "depth": 0.04}, {"part": "hips", "object": ids.seat, "depth": 0.04}, {"part": "thigh", "object": ids.seat, "depth": 0.045}]
	if ids.seatBack and ctx.scene.objects.has(ids.seatBack): allow.append({"part": "torso", "object": ids.seatBack, "depth": 0.03})
	if ids.wheel and ctx.scene.objects.has(ids.wheel): allow.append({"part": "hand", "object": ids.wheel, "depth": 0.05})
	return {"keys": [{"f": ctx.f0, "set": pose}], "checks": {"supports": [{"object": ids.seat, "part": "hips", "tol": 0.04}], "allow": allow}, "end": ctx.f0}

## exitCar({car | seat + door + handle, side = "l", channel = "door"}): reach the inner handle, pull and push the door, let it swing open, swivel,
## legs out, stand up with the hands on the thighs, two steps away; ends at f0 + 246 on a walk's start stance heading the car's yaw + 125.
static func exit_car(ctx: Dictionary) -> Dictionary:
	var side: Variant = ctx.args.side if ctx.args.get("side") != null else "l"
	if not (side is String and side in ["l", "r"]): return Book.refuse(ctx.tag, "args.side must be \"l\" or \"r\", got %s" % JS.json(side))
	var ids := _car_ids(ctx.args, side); var ch: String = ctx.args.channel if ctx.args.get("channel") != null else "door"; var wrong := Book.no_box(ctx, "seat", ids.seat)
	if wrong.size(): return wrong
	var seat: Dictionary = ctx.scene.objects[ids.seat]; var at := Scene.pos64(seat)
	if absf(at[1] - FLOOR) > 0.05: return Book.refuse(ctx.tag, "seat \"%s\" stands at y %s; the car skills are tuned for a seat base at y %s (a car on the ground)" % [ids.seat, JS.num(at[1]), JS.num(FLOOR)])
	var fr := Book.Frame.new(); fr.yaw = Book.yaw_of(Scene.rot64(seat)); fr.mirror = side == "r"
	var o := V.sub(at, V.ry(fr.yaw, fr.dir(SEAT_REF))); fr.origin = [o[0], 0.0, o[2]]; fr.names = THIGHS
	for arg: String in ["door", "handle"]:
		wrong = Book.no_box(ctx, arg, ids[arg])
		if wrong.size(): return wrong
	fr.negate = [ch]
	var defaults := {ch: 0.0, "w_handle_l": 0.0, "w_lthigh_l": 0.0, "w_rthigh_r": 0.0, "fingers_l": {"grip": 0.0, "fist": 0.0}}; var fresh := {}
	var k := Book.Book.new(ctx.state, ctx.f0, fr)
	for c: String in defaults: if not ctx.state.has(fr.channel(c)): fresh[c] = defaults[c]
	if fresh.size(): k.at(0, fresh)
	_choreography(k, ch, ctx.sk)
	var door: Dictionary = ctx.scene.objects[ids.door]; var half := Scene.half64(door); var hx: float = -half[0] if fr.mirror else half[0]
	var hinge := {"pivot": V.add(Scene.pos64(door), V.apply(Scene.rot64(door), [hx, 0.0, half[2]])), "axis": [0.0, 1.0, 0.0], "channel": ch}
	var own := func(s: String) -> String: return Book.swap_side(s) if fr.mirror else s
	var seg := func(s: String, reach: String) -> Dictionary: return {"kind": "segment", "from": own.call(s + "UpLeg"), "to": own.call(s + "Leg"), "t": 0.45, "tMin": 0.15, "offset": [0.0, 0.07, 0.0], "reach": ("r" if reach == "l" else "l") if fr.mirror else reach}
	var hand := "r" if fr.mirror else "l"
	return {
		"keys": k.keys, "objects": {ids.door: hinge, ids.handle: hinge.duplicate(true)},
		"anchors": {"handle": {"kind": "object", "object": ids.handle, "local": fr.dir([-0.005, 0.015, 0.0])}, "rthigh" if fr.mirror else "lthigh": seg.call("Left", "l"), "lthigh" if fr.mirror else "rthigh": seg.call("Right", "r")},
		"props": {"grip": {"hand": hand, "origin": [own.call("LeftHandIndex2"), own.call("LeftHandMiddle2")], "points": {"fingers": [0.0, 0.0, 0.0]}}},
		"fits": [{"side": hand, "anchor": "handle", "effector": {"prop": "grip", "point": "fingers"}}],
		"checks": {
			"contacts": [{"name": "fingers on the door handle", "point": "prop:grip.fingers", "target": "anchor:handle", "tol": 0.04, "when": "w_handle_" + hand}],
			"allow": [{"part": "hand", "object": ids.door, "depth": 0.03}, {"part": "hand", "object": ids.handle, "depth": 0.04}] + THIGH_CONTACT.duplicate(true)},
		"end": ctx.f0 + 246}

static func _choreography(k: Book.Book, door: String, sk: Sk) -> void:
	var a: float = sk.rest64[sk.index.LeftFoot][1]; var h := func(y: float) -> float: return y + (sk.rest64[sk.index.Hips][1] - X_HIPS)
	# 1. reach for the inner handle, pull, push the door a little (f12-50)
	k.hold(12, ["w_handle_l", "fingers_l", "head_yaw", "spine_yaw", "spine_roll", "elbow_l", "hand_l"])
	k.at(32, {"w_handle_l": 1.0, "fingers_l": {"grip": 1.0, "fist": 0.0}, "head_yaw": 35.0, "spine_yaw": 10.0, "spine_roll": -8.0, "elbow_l": [0.3, -1.0, -0.6], "hand_l": [1.0, 0.96, 0.06]})
	k.hold(32, [door])
	k.at(38, {door: -3.0})
	k.at(50, {door: -10.0, "spine_roll": -16.0, "spine_yaw": 14.0})
	# 2. let go (the door holds still), then it swings open; hands rest on the thighs (f54-84)
	k.hold(54, ["w_handle_l", "fingers_l", "w_lthigh_l", "elbow_l", door])
	k.at(66, {"w_handle_l": 0.0, "fingers_l": {"grip": 0.0, "fist": 0.0}, door: -10.0})
	k.at(70, {"w_lthigh_l": 1.0, "elbow_l": [0.5, -0.3, -1.0], "spine_roll": -3.0, "spine_yaw": 6.0})
	k.at(84, {door: -68.0, "head_yaw": 40.0})
	k.hold(64, ["w_rthigh_r", "elbow_r", "spine_pitch"])
	k.at(80, {"w_rthigh_r": 1.0, "elbow_r": [-0.5, -0.3, -1.0], "spine_roll": 0.0, "spine_yaw": 0.0, "spine_pitch": 0.0})
	# 3. swivel; the left leg goes out over the sill and down to the ground (f84-118)
	k.hold(84, ["yaw", "root", "foot_l", "foot_r", "fyaw_l", "fyaw_r", "knee_l", "knee_r"])
	k.at(92, {"foot_r": [0.4, FLOOR + a + 0.03, 0.36], "fyaw_r": 15.0})
	k.at(97, {"foot_l": [0.96, FLOOR + 0.22, 0.32], "fyaw_l": 40.0, "knee_l": [0.5, 0.4, 1.0], "yaw": 30.0, "root": [0.64, 0.915, -0.06]})
	k.at(101, {"foot_r": [0.56, FLOOR + a, 0.34], "fyaw_r": 35.0})
	k.at(105, {"foot_l": [1.18, FLOOR + 0.1, 0.1], "fyaw_l": 60.0})
	k.at(116, {"foot_l": [1.28, a, -0.12], "fyaw_l": 75.0, "knee_l": [0.4, 0.5, 1.0], "yaw": 62.0, "root": [0.82, 0.9, -0.06], "head_yaw": 20.0, "knee_r": [0.1, 0.6, 1.0], "spine_pitch": 10.0})
	# 4. right leg out (f120-144)
	k.hold(120, ["foot_r", "fyaw_r"])
	k.at(129, {"foot_r": [0.94, FLOOR + 0.24, 0.36], "fyaw_r": 65.0, "knee_r": [0.0, 0.5, 1.0], "yaw": 80.0, "root": [0.86, 0.9, -0.03]})
	k.at(135, {"foot_r": [1.18, FLOOR + 0.1, 0.26], "fyaw_r": 85.0})
	k.hold(142, ["foot_l", "fyaw_l"])
	k.at(144, {"foot_r": [1.29, a, 0.22], "fyaw_r": 90.0, "knee_r": [-0.1, 0.4, 1.0], "yaw": 90.0, "root": [0.88, 0.9, 0.02], "head_yaw": 0.0, "knee_l": [0.1, 0.4, 1.0], "spine_pitch": 16.0})
	# 5. lean the weight over the feet with the hands pushing on the thighs, stand up (f144-196)
	k.hold(144, ["head_pitch", "pitch", "elbow_l", "elbow_r"])
	k.at(152, {"spine_pitch": 28.0, "head_pitch": -8.0, "root": [0.91, 0.9, 0.02], "elbow_l": [0.6, -0.2, -1.0], "elbow_r": [-0.6, -0.2, -1.0]})
	k.at(162, {"spine_pitch": 50.0, "pitch": 22.0, "head_pitch": -36.0, "root": [0.99, 0.91, 0.02]})
	k.at(174, {"root": [1.09, 0.96, 0.02], "spine_pitch": 36.0, "pitch": 12.0, "head_pitch": -24.0})
	k.hold(166, ["armw_l", "armw_r"])
	k.at(186, {"root": [1.19, h.call(1.0), 0.02], "spine_pitch": 12.0, "pitch": 3.0, "head_pitch": -8.0, "armw_l": 0.0, "armw_r": 0.0})
	k.hold(187, ["w_lthigh_l", "w_rthigh_r"])
	k.at(190, {"w_lthigh_l": 0.0, "w_rthigh_r": 0.0})
	k.at(196, {"root": [1.21, h.call(1.005), 0.02], "spine_pitch": 0.0, "pitch": 0.0, "head_pitch": 0.0})
	# 6. two steps away from the car with a weight shift (f196-246), onto the walk's start stance
	k.at(205, {"root": [1.26, h.call(0.985), 0.165]})
	k.hold(208, ["foot_l", "fyaw_l"])
	k.at(212, {"root": [1.3, h.call(0.985), 0.16]})
	k.at(214, {"foot_l": [1.4, a + 0.06, -0.12]})
	k.at(220, {"foot_l": [1.535, a, -0.132], "fyaw_l": 110.0, "root": [1.38, h.call(0.98), 0.05]})
	k.at(230, {"root": [1.5, h.call(0.975), -0.08]})
	k.hold(232, ["foot_r", "fyaw_r"])
	k.at(236, {"root": [1.52, h.call(0.975), -0.085]})
	k.at(239, {"foot_r": [1.53, a + 0.07, 0.09]})
	k.at(246, {"foot_r": [1.765, a, -0.048], "fyaw_r": 125.0, "yaw": 110.0, "root": [1.62, h.call(0.98), -0.08]})
