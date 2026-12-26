extends RefCounted
## smokeCigarette: the right hand takes a cigarette from the right pocket to the lips, the left hand brings a lighter from the left pocket under the
## tip, lights it, puts it back; exhale, look around, a second drag, hold until `until`. Everything is relative to the body (pockets, holding
## point) or measured (mouth), so it works wherever the character stands and from any pose keyed before f0 (a squat). Channels exhale (1 while
## breathing out) and ember (the tip's level: 0.6 idle, 2 on a drag) drive kits. It runs 265 frames from f0; a shorter span down to 75% of that
## paces every beat to fit. Ported from CozyClay 3.3.10 src/motion3/skills/smoke.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Book := preload("res://addons/godot_clay/motion3/skills/book.gd")
const Kit := preload("res://addons/godot_clay/motion3/skills/smoke_kit.gd")
# wrist twist and flex per hand pose (deg): mouth, hold, light
const TW_M := 40.0
const TW_H := 0.0
const FX_H := 10.0
const TW_L := -80.0
const FX_L := -50.0
## The wrist's bend at the mouth: none, with fix.self standing, and squatting over the leaning chest.
const FX_M := [0.0, 15.0, 20.0]
const LIGHTING := [{"part": "hand_l", "object": "hand_r", "depth": 0.045}, {"part": "hand_r", "object": "hand_l", "depth": 0.045}, {"part": "farm_r", "object": "hand_l", "depth": 0.02}, {"part": "hand_l", "object": "farm_r", "depth": 0.02}]
const EL_MOUTH_R := [0.4, -1.0, 0.6]
const EL_HOLD_R := [-0.4, -1.0, -0.3]
const EL_LIGHT_L := [0.9, -0.6, 0.3]
const ALL := ["armw_r", "armw_l", "w_rpocket_r", "w_lpocket_l", "w_hold_r", "w_mouth_r", "w_flame_l", "elbow_r", "elbow_l", "wtwist_r", "wflex_r", "wtwist_l", "wflex_l", "head_pitch", "head_yaw", "spine_pitch", "root",
	"fingers_l", "fingers_r", "cig_vis", "lit_vis", "flame_vis", "ember_vis", "exhale", "ember"]
const NOMINAL := 264
const PACE_MIN := 0.75
const MIN_SPAN := 198
const DEFAULTS := {"armw_r": 0.0, "armw_l": 0.0, "w_rpocket_r": 0.0, "w_lpocket_l": 0.0, "w_hold_r": 0.0, "w_mouth_r": 0.0, "w_flame_l": 0.0, "elbow_r": [-0.5, -0.4, -1.0], "elbow_l": [0.5, -0.4, -1.0],
	"wtwist_r": 0.0, "wflex_r": 0.0, "wtwist_l": 0.0, "wflex_l": 0.0, "head_pitch": 0.0, "head_yaw": 0.0, "spine_pitch": 0.0, "fingers_l": {"grip": 0.0, "fist": 0.0}, "fingers_r": {"cigarette": 0.0},
	"cig_vis": 0.0, "lit_vis": 0.0, "flame_vis": 0.0, "ember_vis": 0.0, "exhale": 0.0, "ember": 0.0}

static func _secs(n: int) -> String: return JS.fixed(n / 24.0, 1)

static func smoke_cigarette(ctx: Dictionary) -> Dictionary:
	var f0: int = ctx.f0; var state: Dictionary = ctx.state; var asked: Variant = ctx.args.get("until"); var until: int = asked if asked != null else f0 + NOMINAL if ctx.get("auto", false) else ctx.frames - 1; var span := until - f0
	if span < MIN_SPAN:
		return Book.refuse(ctx.tag, "needs frames f%d..f%d at least: %d frames, %s s at 24 fps, paced %s (%d frames, %s s, at its own pace); it has f%d..f%d, %s" % [f0, f0 + MIN_SPAN, MIN_SPAN + 1, _secs(MIN_SPAN + 1), JS.num(PACE_MIN), NOMINAL + 1, _secs(NOMINAL + 1), f0, until,
			"so set frames >= %d or frames: \"auto\"" % (f0 + MIN_SPAN + 1) if asked == null else "so set args.until >= %d" % (f0 + MIN_SPAN)])
	if not state.get("root") is Array: return Book.refuse(ctx.tag, "needs a pose keyed before f0 (root): standing or squatting")
	for c: String in DEFAULTS: if not state.has(c): state[c] = Book.clone(DEFAULTS[c])
	state.head_yaw = 0.0
	# the pose before f0 stays: the head pitches from its own angle, the right arm's poles lean with the torso
	var head0: float = state.head_pitch; var lean: float = state.get("pitch", 0.0) + state.spine_pitch; var el_mouth := V.rx(lean, EL_MOUTH_R) if lean else EL_MOUTH_R; var el_hold := V.rx(lean, EL_HOLD_R) if lean else EL_HOLD_R
	var squat := Kit.squat_anchors(ctx); var low := squat.size() > 0; var fx_m: float = (FX_M[2] if low else FX_M[1]) if ctx.self else FX_M[0]
	if low: state.w_mouthOut_r = 0.0
	# a short span scales every beat's frame: rounding keeps the keys in order, and each switch still happens with the hand where the checks want it
	var pace := float(span) / NOMINAL if span < NOMINAL else 1.0; var k := Book.Book.new(state, f0); k.pace = pace
	var root0: Array = state.root.duplicate(); var yaw: float = state.get("yaw", 0.0); var out_too := ["w_mouthOut_r"] if low else []
	# the hand from the lips to the rest, and back; in a squat through mouthOut
	var raise := func(a: int, b: int) -> void:
		k.hold(a, ["w_mouth_r", "w_hold_r", "wtwist_r", "wflex_r", "elbow_r", "head_pitch", "root"] + out_too)
		if low: k.at(JS.round_i((a + b) / 2.0), {"w_hold_r": 0.0, "w_mouthOut_r": 1.0, "w_mouth_r": 0.0})
		var to := {"w_mouth_r": 1.0, "w_hold_r": 0.0}
		if low: to.w_mouthOut_r = 0.0
		to.merge({"wtwist_r": TW_M, "wflex_r": fx_m, "elbow_r": el_mouth, "head_pitch": 6.0 + head0, "root": root0}); k.at(b, to)
	var lower := func(a: int, b: int) -> void:
		k.hold(a, ["w_mouth_r", "w_hold_r", "wtwist_r", "wflex_r", "elbow_r", "head_pitch"] + out_too)
		if low: k.at(JS.round_i((a + b) / 2.0), {"w_mouth_r": 0.0, "w_mouthOut_r": 1.0, "w_hold_r": 0.0})
		var to := {"w_mouth_r": 0.0, "w_hold_r": 1.0}
		if low: to.w_mouthOut_r = 0.0
		to.merge({"wtwist_r": TW_H, "wflex_r": FX_H, "elbow_r": el_hold, "head_pitch": head0}); k.at(b, to)
	k.hold(0, ALL)
	# right hand: pocket -> the cigarette appears -> mouth
	k.at(2, {"w_rpocket_r": 1.0, "elbow_r": [-0.5, -0.4, -1.0]})
	k.hold(6, ["armw_r", "w_rpocket_r", "elbow_r", "fingers_r"])
	k.at(20, {"armw_r": 1.0})
	k.at(28, {"fingers_r": {"cigarette": 1.0}})
	k.step(28, "cig_vis", 1.0)
	k.hold(36, ["w_rpocket_r", "w_mouth_r", "wtwist_r", "wflex_r", "elbow_r", "head_pitch"])
	k.at(58, {"w_rpocket_r": 0.0, "w_mouth_r": 1.0, "wtwist_r": TW_M, "wflex_r": fx_m, "elbow_r": el_mouth, "head_pitch": 6.0 + head0})
	# left hand: pocket -> the lighter appears -> under the cigarette tip
	k.at(2, {"w_lpocket_l": 1.0, "elbow_l": [0.5, -0.4, -1.0]})
	k.hold(12, ["armw_l", "w_lpocket_l", "elbow_l", "fingers_l"])
	k.at(26, {"armw_l": 1.0})
	k.at(34, {"fingers_l": {"grip": 0.0, "fist": 1.0}})
	k.step(35, "lit_vis", 1.0)
	k.hold(44, ["w_lpocket_l", "w_flame_l", "wtwist_l", "wflex_l", "elbow_l"])
	# leave the folded thigh before turning the palm and elbow toward the cigarette
	if low and ctx.self: k.hold(52, ["wtwist_l", "wflex_l", "elbow_l"])
	k.at(60, {"w_lpocket_l": 0.0, "w_flame_l": 1.0, "wtwist_l": TW_L, "wflex_l": FX_L, "elbow_l": EL_LIGHT_L})
	# light it: flame on, the ember appears, inhale; it catches, glows up while the smoker draws and settles to 0.6; two breaths out
	k.step(63, "flame_vis", 1.0)
	k.step(73, "ember_vis", 1.0)
	k.step(79, "flame_vis", 0.0)
	k.step(73, "ember", 1.0)
	k.at(80, {"ember": 2.0})
	k.hold(90, ["ember"])
	k.at(104, {"ember": 0.6})
	k.hold(194, ["ember"])
	k.at(200, {"ember": 2.0})
	k.hold(212, ["ember"])
	k.at(224, {"ember": 0.6})
	k.step(116, "exhale", 1.0)
	k.step(138, "exhale", 0.0)
	k.step(238, "exhale", 1.0)
	k.step(260, "exhale", 0.0)
	# the left hand puts the lighter back and drops; from a squat a little slower
	k.hold(80, ["w_flame_l", "w_lpocket_l", "wtwist_l", "wflex_l", "elbow_l"])
	var back := 8 if low and ctx.self else 0
	k.at(96 + back if back else 100 if low else 96, {"w_flame_l": 0.0, "w_lpocket_l": 1.0, "wtwist_l": 0.0, "wflex_l": 0.0, "elbow_l": [0.5, -0.4, -1.0]})
	k.hold(101 + back, ["fingers_l"])
	k.step(102 + back, "lit_vis", 0.0)
	k.hold(104 + back, ["armw_l", "w_lpocket_l"])
	k.at(112, {"fingers_l": {"grip": 0.0, "fist": 0.0}})
	k.at(120, {"armw_l": 0.0, "w_lpocket_l": 1.0})
	k.at(123, {"w_lpocket_l": 0.0})
	# the right hand lowers to the holding position; exhale with the head up
	lower.call(92, 114)
	k.at(124, {"head_pitch": -14.0 + head0})
	k.at(140, {"head_pitch": head0})
	# idle: weight onto the left leg, look around
	var lv := [V.cs(yaw * PI / 180.0), 0.0, -V.sn(yaw * PI / 180.0)]
	k.hold(120, ["root", "head_yaw"])
	k.at(146, {"root": [root0[0] + 0.03 * lv[0], root0[1] + 0.03 * lv[1] - 0.005, root0[2] + 0.03 * lv[2]], "head_yaw": -22.0})
	k.at(168, {"head_yaw": 0.0})
	# second drag
	raise.call(170, 194)
	lower.call(212, 236)
	k.at(246, {"head_pitch": -14.0 + head0})
	k.at(264, {"head_pitch": head0})
	k.pace = 1.0; k.hold(span, ALL + out_too)
	var t := func(f: float) -> int: return JS.round_i(f * pace)
	var side: bool = low and ctx.self; var kit := Kit.kit_objects(ctx, {"cig": f0 + t.call(28), "lit": f0 + t.call(35), "unlit": f0 + t.call(110 if side else 102), "squat": side})
	if kit.has("error"): return kit
	var out := {"keys": k.keys, "end": until, "channels": ["exhale", "ember"],
		"anchors": {"lpocket": {"kind": "body", "p": squat.lpocket if side else Kit.POCKET.l}, "rpocket": {"kind": "body", "p": squat.rpocket if side else Kit.POCKET.r}, "hold": {"kind": "body", "p": squat.hold if low else [-0.24, 0.03, 0.06]}},
		"props": {
			"cig": {"hand": "r", "origin": ["RightHandIndex2", "RightHandMiddle2"], "points": {"filter": [0.0, 0.0, -0.026], "tip": [0.0, 0.0, 0.058]}},
			"lighter": {"hand": "l", "origin": ["LeftHand", "LeftHandMiddle1"], "points": {"body": [0.01, 0.0, 0.0], "flame": [0.01, 0.036, 0.0]}}},
		"fits": [{"side": "r", "anchor": "mouth", "effector": {"prop": "cig", "point": "filter"}}, {"side": "l", "anchor": "flame", "effector": {"prop": "lighter", "point": "flame"}}],
		"checks": {
			"contacts": [{"name": "filter on the lips", "point": "prop:cig.filter", "target": "anchor:mouth", "tol": 0.01, "when": "w_mouth_r"}, {"name": "flame under the cigarette tip", "point": "prop:lighter.flame", "target": "anchor:flame", "tol": 0.01, "when": "flame_vis"}],
			"orient": [{"name": "lit end points away from the face", "from": "prop:cig.filter", "to": "prop:cig.tip", "along": "face", "minCos": 0.64, "when": "w_mouth_r"},
				{"name": "lighter upright", "from": "prop:lighter.body", "to": "prop:lighter.flame", "along": "up", "minCos": 0.85, "when": "flame_vis"}],
			"below": [{"name": "no chicken-wing elbow", "joint": "RightForeArm", "ref": "RightArm", "min": 0.08, "when": "w_mouth_r"}],
			"appear": [{"name": "cigarette from the right pocket", "channel": "cig_vis", "joint": "RightHand", "anchor": "rpocket", "tol": 0.035}, {"name": "lighter from the left pocket", "channel": "lit_vis", "joint": "LeftHand", "anchor": "lpocket", "tol": 0.035}],
			"mouthPoints": ["cig.filter"], "allow": kit.get("allow", []) + LIGHTING.duplicate(true)}}
	if low: out.anchors.mouthOut = {"kind": "body", "p": squat.mouthOut}
	out.anchors.merge({"mouth": {"kind": "landmark", "name": "mouth"}, "flame": {"kind": "prop", "prop": "cig", "point": "tip", "offset": [0.0, -0.02, 0.0]}})
	if pace < 1: out.paced = floorf(pace * 100.0) / 100.0
	if kit.size(): out.objects = kit.objects
	return out
