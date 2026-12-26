extends RefCounted
## Somebody carries a parcel over the square and up three steps to the baker in the door, hands it over, opens the arms, turns and comes down again; the baker steps back with it.
## Frames are the film's; heights are over the pavement.   License: AGPL-3.0-or-later (godot_clay).
const Steps := preload("res://demo/cozy/stepping_stones/steps.gd")
const Place := preload("res://demo/cozy/town/place.gd")
const G := Place.G
const N := 289
const P := 12          # the motions begin this much before the film
const HALL := 0.56
const SIZE := [0.48, 0.33, 0.36]          # the parcel
const MEET := Vector3(7.41, 1.6, -0.07)          # where both have it in their hands
const TREADS := [1.206, 0.824, 0.477]
## The baker's hat and apron: what hangs before chest and lap is one stiff cloth each.
const CLOTH := "#f4f4f2"
const WHITES := [{"bone": "Head", "at": [0, 0, 0], "parts": [{"id": "hat", "shape": "loft", "size": [0.315, 0.225, 0.315], "position": [0, 0.24, 0], "color": CLOTH, "sections": [{"y": 0, "w": 0.8, "d": 0.8, "roundness": 0.35}, {"y": 0.16, "w": 0.93, "d": 0.93, "roundness": 0.4}, {"y": 0.7, "w": 1, "d": 1, "roundness": 0.4}, {"y": 0.93, "w": 0.94, "d": 0.94, "roundness": 0.45}, {"y": 1, "w": 0.8, "d": 0.8, "roundness": 0.5}]}, {"id": "brim", "shape": "box", "size": [0.262, 0.1, 0.25], "position": [0, 0.085, 0], "color": CLOTH, "roundness": 0}]},
	{"bone": "Spine2", "at": [0, 0, 0], "parts": [{"id": "bib", "shape": "box", "size": [0.33, 0.38, 0.014], "position": [0, -0.145, 0.112], "color": CLOTH, "roundness": 0}]},
	{"bone": "Hips", "at": [0, -0.25, 0.135], "parts": [{"id": "skirt", "shape": "box", "size": [0.48, 0.56, 0.014], "position": [0, 0, 0], "color": CLOTH, "roundness": 0, "rotation": [-3, 0, 0]}, {"id": "hem", "shape": "box", "size": [0.5, 0.025, 0.024], "position": [0, 0.275, -0.014], "color": CLOTH, "roundness": 0}, {"id": "pocket", "shape": "box", "size": [0.19, 0.135, 0.012], "position": [-0.02, 0.075, 0.01], "color": "#d6d3cf", "roundness": 0, "rotation": [-3, 0, 0]}, {"id": "slit", "shape": "box", "size": [0.01, 0.14, 0.012], "position": [0.1, 0.075, 0.004], "color": "#4a4644", "roundness": 0, "rotation": [-3, 0, 0]}]}]
var walk: Steps
var wait: Steps

func _init() -> void: walk = _walk(); wait = _wait(); _reach(walk); _reach(wait)
## Rows in frames of the film.
static func at(list: Array) -> Array: return list.map(func(r: Array) -> Array: return [r[0] + P, r[1]])
static func _go(w: Steps, list: Array) -> void: for s: Array in list: w.go(s[0], s[1] + P, s[2] + P, [s[3], s[4]], s[5] if s.size() > 5 else {})
## The hips come down as far as both legs reach.
static func _reach(w: Steps) -> void:
	w.work_out(); var hip := w._rest("LeftUpLeg") - w._rest("Hips"); var leg := (w._rest("LeftLeg") - w._rest("LeftUpLeg")).length() + (w._rest("LeftFoot") - w._rest("LeftLeg")).length() - 0.02; var cap := PackedFloat64Array(); var low := PackedFloat64Array()
	for f in w.n:
		var top := 99.0; var side := Basis(Vector3.UP, deg_to_rad(w.turns[f])) * Vector3(hip.x, 0, 0)
		for k: String in Steps.SIDES: var a: Vector3 = w.foot(k, f).at; var h: Vector3 = w.roots[f] + side * (1.0 if k == "l" else -1.0); top = minf(top, a.y + sqrt(maxf(0.04, leg * leg - Vector2(h.x - a.x, h.z - a.z).length_squared())) - hip.y)
		cap.append(minf(top, w.roots[f].y))
	for f in w.n:
		var least := 99.0; for i in range(-2, 3): least = minf(least, cap[clampi(f + i, 0, w.n - 1)])
		low.append(least)
	low = Steps.smooth_numbers(low, 1.8); for f in w.n: w.roots[f].y = low[f]
static func stairs(x: float, z: float) -> Array:
	if x < 6.25 or x > 8.5: return [0.0, 0.0]
	for i in [2, 1, 0]: if z < TREADS[i]: return [Place.STEP[i], 0.0]
	return [0.0, 0.0]

# ------------------------------------------------------------------ feet
static func _walk() -> Steps:
	var w := Steps.new({"frames": N + P, "yaw": 163, "l": [5.05, 10.60], "r": [5.24, 10.54], "ground": stairs, "soft": 2.6, "soft_y": 2.2, "sway": at([[0, 0.15], [140, 0.15], [150, 0.5], [186, 0.5], [200, 0.2], [226, 0.2], [234, 0.6], [246, 0.5], [262, 0.2]]),
		"knee": at([[0, 9], [150, 8], [160, 10], [172, 9], [186, 9], [196, 6], [220, 6], [230, 9], [244, 6], [256, 6], [276, 8], [284, 5]]), "ahead": at([[0, 0.0], [10, 0.04], [130, 0.04], [150, -0.02], [160, -0.05], [172, 0.0], [190, 0.0]])})
	var y := {"yaw": 164.0, "lift": 0.07, "off": 27.0, "pre": 6, "strike": 6.0}; var up := {"yaw": 180, "lift": 0.13, "off": 22, "strike": 2}
	_go(w, [["r", 3, 13, 5.44, 9.98, y], ["l", 14, 24, 5.41, 9.28, y], ["r", 25, 35, 5.80, 8.55, y], ["l", 36, 46, 5.91, 7.82, y], ["r", 47, 57, 6.27, 7.08, y], ["l", 57, 68, 6.36, 6.33, y], ["r", 68, 78, 6.67, 5.60, y], ["l", 79, 89, 6.76, 4.85, y], ["r", 90, 100, 7.08, 4.10, y], ["l", 100, 110, 7.11, 3.37, y], ["r", 111, 121, 7.42, 2.62, y]])
	_go(w, [["l", 122, 134, 7.30, 1.62, {"yaw": 174}], ["r", 137, 148, 7.47, 1.40, {"yaw": 180, "off": 26}], ["l", 151, 160, 7.31, 1.03, up], ["r", 160, 169, 7.50, 0.73, up.merged({"lift": 0.13}, true)], ["l", 169, 178, 7.31, 0.38, up], ["r", 179, 187, 7.50, 0.33, up.merged({"yaw": 178, "lift": 0.1}, true)]])
	# round over the right shoulder and down
	var turn := {"lift": 0.05, "off": 12, "strike": 0, "pre": 3, "flat": 2}; var down := {"yaw": 0, "lift": 0.06, "off": 24, "strike": -10}
	_go(w, [["r", 231, 236, 7.52, 0.43, turn.merged({"yaw": 112})], ["l", 235, 241, 7.55, 0.18, turn.merged({"yaw": 35})], ["r", 240, 247, 7.34, 0.26, turn.merged({"yaw": 8, "lift": 0.03, "flat": 5})], ["l", 249, 256, 7.51, 0.60, down.merged({"pre": 5})], ["r", 252, 260, 7.31, 1.02, down], ["l", 260, 268, 7.50, 1.30, {"yaw": 0, "lift": 0.05, "off": 24, "strike": 2, "pre": 4}], ["r", 265, 274, 7.31, 1.73, {"yaw": 0, "lift": 0.05, "off": 24, "pre": 4, "strike": 4}], ["l", 276, 285, 7.49, 1.83, {"yaw": 0, "lift": 0.05, "off": 24, "strike": 2, "pre": 6}]]); return w
static func _wait() -> Steps:
	var w := Steps.new({"frames": N + P, "yaw": -14, "l": [7.467, -0.592], "r": [7.317, -0.63], "soft": 3.5, "sway": 0.6, "knee": at([[0, 32], [196, 32], [206, 24], [226, 22], [240, 30], [256, 30]])})
	_go(w, [["l", 227, 236, 7.49, -0.96, {"lift": 0.05, "off": 14, "strike": -8, "yaw": 2}], ["r", 236, 246, 7.28, -1.16, {"lift": 0.12, "off": 12, "strike": -8, "yaw": -2}], ["l", 245, 253, 7.48, -1.18, {"lift": 0.04, "off": 10, "strike": -6, "yaw": 2}]]); return w
## A foot leaves the ground without a jerk: its way round the frame it lifts off, evened out.
static func _foot(w: Steps, k: String, m: int) -> Dictionary:
	var near := 0.0; for s: Dictionary in w.feet[k]: near = maxf(near, 1.0 - absf(m - s.f0 - 1.5) / 4.5)
	var on := w.foot(k, m); var sum := Vector3.ZERO; var tip := 0.0; var all := 0.0
	for i in range(-3, 4): var q := w.foot(k, m + i); var by := 4.0 - absi(i); sum += q.at * by; tip += q.pitch * by; all += by
	return {"at": on.at.lerp(sum / all, Steps.glide(near)), "pitch": lerpf(on.pitch, tip / all, Steps.glide(near))}
static func _feet(w: Steps) -> Dictionary:
	var out := {}
	for k: String in Steps.SIDES: out["foot_" + k] = func(m: int) -> Array: var p: Vector3 = _foot(w, k, m).at; return [p.x, p.y, p.z]; out["fpitch_" + k] = func(m: int) -> float: return _foot(w, k, m).pitch
	return out

# ------------------------------------------------------------------ the parcel
## Its middle, over the pavement: before the chest, down between the two, then before the baker's.
func parcel(f: int) -> Transform3D:
	var i := clampi(f + P, 0, N + P - 1); var yaw: float = walk.turns[i]; var h: Vector3 = walk.roots[i]; var level := Steps.line([[0, 0.94], [150, 0.94], [160, 0.99], [170, 1.13], [180, 1.36], [188, 1.44], [200, 1.45]], f); var ahead := Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(0, 0, 0.42)
	var held := Vector3(h.x, lerpf(level, h.y, 0.35) + 0.325, h.z) + ahead; var b: Vector3 = wait.roots[i]; var far := Vector3(b.x + 0.02, 1.69, b.z + 0.38); var to := Steps.glide((f - 187.0) / 13.0); var off := Steps.glide((f - 226.0) / 15.0)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(lerpf(yaw, 180.0, maxf(to, Steps.glide((f - 140.0) / 12.0))))), held.lerp(MEET, to).lerp(far, off))
func _keys_of(down: float) -> Array:
	var out := []
	for f in N + P: var t := parcel(f - P); var q := t.basis.get_rotation_quaternion(); out.append({"f": f, "pos": [t.origin.x, t.origin.y - down, t.origin.z], "rot": [q.x, q.y, q.z, q.w]})
	return out

# ------------------------------------------------------------------ the two
## A palm on a side of the parcel. on: how high and how far along it, from its middle.
static func _palm(name: String, side: String, from: int, to: int, x: float, on: Array, elbow: Array, reach := 8) -> Dictionary:
	return {"skill": "reachGrip", "f0": from + P, "args": {"anchor": name, "side": side, "reach": reach, "hold": to - from - reach, "release": 8, "elbow": elbow, "define": {"kind": "object", "object": "parcel", "grasp": "palm", "local": [x * (SIZE[0] / 2 + (0.0086 if from < 0 else 0.0089)), on[0], on[1]]}}}
## The fingers bend a little, so that their tips lie on it too.
static func _lie(keys: Array, frames: Array) -> void: for i in 3: keys.append({"f": frames[i] + P, "set": {"fingers_l": {"flat": 0.88, "grip": 0.12} if i else {"flat": 1.0}, "fingers_r": {"flat": 0.88, "grip": 0.12} if i else {"flat": 1.0}}})
func _deliverer() -> Dictionary:
	# where the free hands go, from the hips: out to the sides, to the thighs, and to and fro on the way down. rows: aside, up, ahead
	var free := {"l": [[[214, 0.33], [223, 0.55], [231, 0.59], [240, 0.27], [246, 0.2]], [[214, 0.16], [223, 0.08], [231, 0.03], [240, -0.1], [246, -0.16]], [[214, 0.3], [223, 0.1], [231, 0.02], [242, 0.05], [259, 0.15], [270, 0.0], [284, 0.12]]],
		"r": [[[214, 0.33], [223, 0.57], [231, 0.61], [240, 0.27], [246, 0.2]], [[214, 0.16], [223, 0.08], [231, 0.03], [240, -0.1], [246, -0.16]], [[214, 0.3], [223, 0.16], [231, 0.1], [242, 0.05], [259, -0.02], [270, 0.14], [284, 0.12]]]}
	var open := func(k: String) -> Callable: return func(m: int) -> Array: var v: Array = free[k].map(func(rows: Array) -> float: return Steps.line(rows, m - P)); var p: Vector3 = walk.roots[m] + Basis(Vector3.UP, deg_to_rad(walk.turns[m])) * Vector3(v[0] * (1.0 if k == "l" else -1.0), v[1], v[2]); return [p.x, p.y, p.z]
	var keys := walk.keys(_feet(walk).merged({"spine_pitch": at([[0, -1], [20, 1], [140, 1], [156, 2], [180, 2], [192, 0], [206, 3], [222, 2], [230, 0], [242, -1], [256, 0], [270, 2], [284, 0]]), "pitch": at([[0, 0], [16, 3], [130, 3], [150, 1], [160, 2], [180, 2], [192, 0], [208, 1], [228, 1], [240, 0], [256, 0], [270, 2], [284, 0]]),
		"head_pitch": at([[0, 2], [40, 0], [130, 2], [150, 4], [176, 3], [190, -2], [206, 3], [222, 1], [230, -2], [242, 0], [250, 8], [262, 6], [276, 2], [284, 0]]), "head_yaw": at([[0, 0], [229, 0], [235, -30], [241, -8], [250, -6], [288, 0]]), "spine_yaw": at([[0, 0], [230, 0], [236, -12], [243, 0]]),
		"hand_l": open.call("l"), "hand_r": open.call("r"), "elbow_l": [2.2, -0.1, -0.4], "elbow_r": [-2.2, -0.1, -0.4], "armw_l": 1.0, "armw_r": 1.0}))
	_lie(keys, [-P + 8, -P + 10, 216])
	return _spec("brings a parcel, hands it over, goes", keys, [_palm("box", "l", -P, 217, 1.0, [0, 0.03], [2.2, -0.15, -0.4]), _palm("boxr", "r", -P, 217, -1.0, [0, 0.03], [-2.2, -0.15, -0.4])], 0.0)
func _baker() -> Dictionary:
	var hang := func(side: float) -> Callable: return func(m: int) -> Array: var p: Vector3 = wait.roots[m] + Basis(Vector3.UP, deg_to_rad(wait.turns[m])) * Vector3(side * Steps.line([[186, 0.195], [197, 0.34]], m - P), Steps.line([[186, -0.14], [197, -0.02]], m - P), 0.05); return [p.x, p.y, p.z]
	var keys := wait.keys(_feet(wait).merged({"spine_pitch": at([[0, 0], [190, 0], [204, 6], [224, 5], [238, -3], [256, -2]]), "head_pitch": at([[0, 2], [100, 2], [150, 5], [190, 2], [204, 10], [220, 3], [240, -1], [288, 1]]), "head_yaw": at([[0, 2], [90, 2], [130, 0], [288, 0]]), "spine_yaw": at([[188, 0], [204, 12], [230, 11], [246, 0]]), "hand_l": hang.call(1.0), "hand_r": hang.call(-1.0), "elbow_l": [2.2, -0.1, -0.4], "elbow_r": [-2.2, -0.1, -0.4], "armw_l": 1.0, "armw_r": 1.0}))
	_lie(keys, [208, 212, 288]); return _spec("takes the parcel in the door", keys, [_palm("box", "l", 190, 340, -1.0, [0, 0.10], [2.0, -0.2, -0.5], 15), _palm("boxr", "r", 191, 340, 1.0, [0, 0.10], [-2.0, -0.2, -0.5], 15)], HALL)
func _spec(label: String, keys: Array, use: Array, down: float) -> Dictionary: return {"frames": N + P, "label": label, "keys": keys, "use": use, "objects": {"parcel": {"keys": _keys_of(down)}}, "flow": {"lag": false, "overlap": false, "headLead": false}, "fix": {"retime": false}, "idle": false}
func cast() -> Dictionary: return {"deliverer": {"at": [5.15, G, 10.57], "yaw": 163, "touch": ["step", "step-2", "step-3"], "acts": [{"from": -P, "spec": _deliverer()}]}, "baker": {"at": [7.39, G + HALL, -0.61], "yaw": -14, "wear": WHITES, "acts": [{"from": -P, "spec": _baker()}]}}
func move() -> Dictionary: return {"parcel": {"fn": func(f: int) -> Transform3D: var t := parcel(f); t.origin.y += G; return t}}
## The parcel as it stands at the first frame.
func put(s) -> void:
	var o := parcel(0).origin + Vector3.UP * G; var card: String = "#a08154"; s.sculpt("parcel", [o.x, o.y, o.z], [s.part("card", "box", SIZE, [0, 0, 0], card, {"roundness": 0.02}), s.part("tape", "box", [0.07, SIZE[1] + 0.003, SIZE[2] + 0.003], [0, 0, 0], "#c0a27c")])
