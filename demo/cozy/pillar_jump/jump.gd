extends RefCounted
## The leap from one pillar to the other as a motion spec, a key at every frame. The poses below are curves through what is seen in the original's frames; in the air the hips are put where a centre of
## mass on a parabola wants them (slow motion: gravity counts 11 times slower), on the ground the feet stand, roll over the ball and settle.   License: AGPL-3.0-or-later (godot_clay).
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const FRAMES := 425
const OFF := 133                    # the toes leave the first pillar
const ON := 243                     # they touch the second
const FALL := 1.348e-4              # what gravity takes, metres per frame per frame, when the slow motion has set in: 1/11 of life's speed
const SLOW := 164                   # by then; before, time runs faster, 1.9 times at the take-off
const ANKLE := 0.0873
const TOE := Vector3(0, -0.0873, 0.1071)     # from the ankle to the ball of the foot
## Hips: frame, height over the pillar's top, z over the middle of the pillar he is on (before OFF the first one, from ON the second; in between over the second, only its shape counts).
const HIPS := [[-4, 1.02, 0.045], [4, 0.965, 0.05], [18, 0.735, 0.02], [36, 0.735, 0.05], [60, 0.745, 0.10], [80, 0.735, 0.14], [100, 0.705, 0.23], [112, 0.745, 0.34], [124, 0.83, 0.515]]
const LAND := [[252, 0.755, -0.665], [262, 0.685, -0.59], [271, 0.59, -0.52], [285, 0.51, -0.465], [300, 0.465, -0.455], [342, 0.49, -0.44], [360, 0.585, -0.43], [378, 0.845, -0.42], [394, 0.995, -0.37], [424, 1.0, -0.37]]
const SEEN := [[160, 1.09, -1.36], [185, 1.08, -1.24], [210, 1.035, -1.05], [230, 0.90, -0.92]]
## Trunk: frame, hips' lean, the spine's bend, the head's.
const TRUNK := [[-4, 3, 1, 1], [4, 17, 4, -2], [18, 58, 22, -30], [36, 58, 24, -30], [60, 57, 27, -26], [80, 50, 24, -30], [100, 43, 18, -32], [112, 38, 8, -18], [125, 35, -5, 4], [140, 24, -3, 8], [160, 20, 0, 8], [185, 22, 20, -28], [210, 22, 30, -20], [230, 31, 22, -26], [250, 33, 22, -26],
	[270, 41, 25, -28], [300, 41, 22, -20], [342, 42, 21, -20], [360, 45, 12, -24], [378, 15, 6, 10], [394, 0, 1, 4], [408, -2, 0, 2], [424, -2, 0, 2]]
## Arms from the shoulder: frame, how far down from the side, swing (forward +), turn about the upper arm (elbow out -), elbow.
const LEFT := [[-4, 77, 0, 0, 16], [4, 74, -8, 0, 30], [18, 66, -50, 0, 62], [36, 70, -14, 0, 82], [60, 72, -2, 8, 92], [90, 74, -2, 6, 88], [108, 72, -8, 4, 88], [124, 54, -16, 62, 105], [140, 30, -54, 118, 130], [160, 34, -64, 122, 138], [172, 40, -68, 118, 132], [185, 54, -62, 96, 112], [198, 60, -36, 24, 90], [210, 67, -13, 4, 80], [230, 64, -5, 24, 60], [246, 62, 24, 16, 48],
	[270, 58, 84, 4, 40], [300, 65, 96, 5, 38], [342, 66, 91, 2, 28], [360, 67, 80, -4, 28], [378, 57, 8, -76, 38], [394, 71, -5, -46, 27], [424, 71, -5, -46, 26]]
const RIGHT := [[-4, 77, 0, 0, 16], [4, 75, -6, 0, 28], [18, 66, -48, 0, 60], [36, 71, -8, 0, 78], [60, 74, 6, 0, 80], [78, 76, 34, 0, 62], [90, 78, 88, 0, 36], [100, 80, 113, 0, 20], [112, 83, 128, 0, 12], [125, 86, 138, -60, 24], [140, 86, 140, -100, 32], [160, 78, 152, -100, 32], [185, 72, 168, -80, 28], [198, 70, 146, -30, 26], [212, 68, 86, 4, 58], [230, 70, 32, 4, 34], [246, 65, 24, 0, 36],
	[270, 64, 56, 0, 42], [300, 65, 80, 0, 42], [342, 67, 78, 0, 32], [360, 64, 68, -10, 32], [378, 57, 8, -76, 38], [394, 71, -5, -46, 28], [424, 71, -5, -46, 27]]
## Feet: ankles on the tops (x, z from the pillars' middles) and the way they point; in the air frame, x, height over the second top, z, how far the toes hang.
const TWIST := {"l": 1.0, "r": -1.0}
const PRONE := [[225, 0], [262, 65], [424, 65]]          # how far the backs of the hands are turned to the front
const FROM := {"l": [0.072, -0.01, 14], "r": [-0.188, -0.07, -10]}
const TO := {"l": [0.017, -0.345, 22], "r": [-0.363, -0.41, -6]}
const HEEL := [[102, 0], [114, 5], [124, 22], [133, 62]]            # how far the heels are up before he goes
const LEGS := {"l": [[140, -0.08, 0.20, -2.035, 66], [160, -0.07, 0.505, -1.865, 72], [185, -0.055, 0.65, -1.47, 74], [198, -0.05, 0.52, -1.24, 56], [212, -0.04, 0.29, -0.98, 36], [230, -0.01, 0.165, -0.585, 30], [237, 0.012, 0.155, -0.43, 15]],
	"r": [[140, -0.29, 0.21, -2.045, 66], [160, -0.29, 0.515, -1.855, 72], [185, -0.29, 0.64, -1.51, 74], [198, -0.31, 0.50, -1.29, 56], [212, -0.33, 0.27, -1.03, 36], [230, -0.35, 0.15, -0.645, 28], [237, -0.36, 0.15, -0.49, 14]]}
const KNEE := [[0, 0.12], [150, 0.10], [225, 0.20], [250, 0.24], [360, 0.24], [395, 0.12]]

## Value i of the rows of `keys` at frame f: a slope that runs through every pose without overshooting it. ends: the slopes per frame at the two ends.
static func curve(keys: Array, f: float, i := 1, ends := [0.0, 0.0]) -> float:
	var n := keys.size(); if f <= keys[0][0]: return keys[0][i]
	if f >= keys[n - 1][0]: return keys[n - 1][i]
	var k := 0
	while f >= keys[k + 1][0]: k += 1
	var s := func(a: int) -> float: return (keys[a + 1][i] - keys[a][i]) / float(keys[a + 1][0] - keys[a][0])
	var m := func(a: int) -> float:
		if a == 0 or a == n - 1: return ends[0 if a == 0 else 1]
		var l: float = s.call(a - 1); var r: float = s.call(a); return 0.0 if l * r <= 0 else 3.0 * (keys[a + 1][0] - keys[a - 1][0]) / ((2.0 * keys[a + 1][0] - keys[a][0] - keys[a - 1][0]) / l + (keys[a + 1][0] + keys[a][0] - 2.0 * keys[a - 1][0]) / r)
	var h := float(keys[k + 1][0] - keys[k][0]); var t: float = (f - keys[k][0]) / h; var u := t * t
	return keys[k][i] * (2 * u * t - 3 * u + 1) + m.call(k) * h * (u * t - 2 * u + t) + keys[k + 1][i] * (3 * u - 2 * u * t) + m.call(k + 1) * h * (u * t - u)

## The spec, for pillars whose tops have their middles at `a` and `b` (he looks along +Z).
static func spec(a: Vector3, b: Vector3) -> Dictionary:
	var sk: Sk = Rigs.skeleton_at("x-bot-tpose", 1.0); var c := {}; var step := {}; var keys := []; var legs := {}; var roots := {}
	var top := func(o: Vector3, r: Array) -> Vector3: return o + Vector3(r[0], ANKLE, r[1])
	for k: String in ["l", "r"]:          # the feet in the air, from the last roll over the ball to the first touch of the toes
		var up := _roll(top.call(a, FROM[k]), FROM[k][2], 62.0) - b; var down := _roll(top.call(b, TO[k]), TO[k][2], 10.0) - b
		legs[k] = [[OFF, up.x, up.y, up.z, 62]] + LEGS[k] + [[ON, down.x, down.y, down.z, 10]]
	var dress := func(f: float) -> void:          # everything but the hips
		c.pitch = curve(TRUNK, f, 1) + 0.5 * sin(f * TAU / 88.0) * smoothstep(5, 30, f); c.spine_pitch = curve(TRUNK, f, 2) + 0.8 * sin(f * TAU / 80.0 + 1.0); c.head_pitch = curve(TRUNK, f, 3); c.head_yaw = 2.0 * sin(f * TAU / 210.0); c.yaw = 0.0
		for k: String in ["l", "r"]:
			var flat: Vector3; var yaw: float; var fp: float
			if f <= OFF: yaw = FROM[k][2]; fp = curve(HEEL, f); flat = _roll(top.call(a, FROM[k]), yaw, fp)
			elif f >= ON: yaw = TO[k][2]; fp = curve([[ON, 10], [ON + 9, 0]], f); flat = _roll(top.call(b, TO[k]), yaw, fp)
			else: yaw = lerpf(FROM[k][2], TO[k][2], smoothstep(OFF + 10, ON - 10, f)); fp = curve(legs[k], f, 4); flat = b + Vector3(curve(legs[k], f, 1), curve(legs[k], f, 2, [0.010, -0.009]), curve(legs[k], f, 3, [0.014, 0.010]))
			c["foot_" + k] = flat; c["fpitch_" + k] = fp; c["fyaw_" + k] = yaw; c["knee_" + k] = Vector3(curve(KNEE, f) * (1 if k == "l" else -1), 0, 1); c["fingers_" + k] = {"rest": curve([[366, 0.7], [380, 0.0]], f), "flat": curve([[366, 0.0], [380, 0.8]], f)}; c["wtwist_" + k] = curve(PRONE, f) * TWIST[k]
	var centre := func(f: float, at: Vector3) -> Vector3: dress.call(f); c.root = at; _arms(sk, c, f); return Com.body_centre(sk, Pose.pose(sk, c, _hooks(c)).s)
	var y := []; var z := []
	for r: Array in SEEN: var p: Vector3 = centre.call(float(r[0]), b + Vector3(0, r[1], r[2])); var t := _even(r[0]); y.append([t, p.y + FALL * t * t / 2.0]); z.append([t, p.z])
	var ly := _line(y); var lz := _line(z); print("leap: up %.4f m, on %.4f m a frame, in life %.2f and %.2f m/s" % [ly[1], lz[1], ly[1] / sqrt(FALL / 9.81), lz[1] / sqrt(FALL / 9.81)])
	for f in range(OFF, ON + 1):
		var t := _even(f); var goal := Vector3(0, ly[0] + ly[1] * t - FALL * t * t / 2.0, lz[0] + lz[1] * t); var at: Vector3 = roots.get(f - 1, goal); at.x = _x(f, a, b)
		for i in 5: var got: Vector3 = centre.call(float(f), at); at += Vector3(0, goal.y - got.y, goal.z - got.z) * 0.95
		roots[f] = at
	var go: Vector3 = roots[OFF]; var come: Vector3 = roots[ON]; var v0: Vector3 = roots[OFF + 1] - go; var v1: Vector3 = come - roots[ON - 1]
	var before := HIPS + [[OFF, go.y - a.y, go.z - a.z]]; var after := [[ON, come.y - b.y, come.z - b.z]] + LAND
	for f in FRAMES:
		var at: Vector3 = roots[f] if roots.has(f) else Vector3(_x(f, a, b), a.y + curve(before, f, 1, [0.0, v0.y]), a.z + curve(before, f, 2, [0.0, v0.z])) if f < OFF else Vector3(_x(f, a, b), b.y + curve(after, f, 1, [v1.y, 0.0]), b.z + curve(after, f, 2, [v1.z, 0.0]))
		dress.call(float(f)); c.root = at; _arms(sk, c, f); step = {}
		for ch: String in c: var v: Variant = c[ch]; step[ch] = [snappedf(v.x, 1e-5), snappedf(v.y, 1e-5), snappedf(v.z, 1e-5)] if v is Vector3 else v if v is Dictionary else snappedf(v, 1e-3)
		keys.append({"f": f, "set": step})
	return {"frames": FRAMES, "label": "leaps from pillar to pillar", "keys": keys, "flow": false, "auto": false, "idle": false, "fix": false, "checks": {"allow": [{"part": "thigh", "object": "goal", "depth": 0.01}]}}

## The line through points [t, v] with the least squares: [value at 0, slope].
static func _line(p: Array) -> Array:
	var n := float(p.size()); var t := 0.0; var v := 0.0; var tt := 0.0; var tv := 0.0
	for q: Array in p: t += q[0]; v += q[1]; tt += q[0] * q[0]; tv += q[0] * q[1]
	var s := (n * tv - t * v) / (n * tt - t * t); return [(v - s * t) / n, s]
## Frames of even slow motion since SLOW, at frame f.
static func _even(f: float) -> float: return f - SLOW - 0.01736 * pow(maxf(0.0, SLOW - f), 2)
static func _x(f: float, a: Vector3, b: Vector3) -> float: return lerpf(a.x - 0.055, b.x - 0.172, smoothstep(OFF - 10, ON, f)) + 0.03 * smoothstep(360, 390, f)
static func _hooks(c: Dictionary) -> Dictionary: return {"hand_target": func(k: String, _s: Sk.State, _d: Dictionary) -> Vector3: return c["hand_" + k]}
## The ankle of a foot that stands at `flat` when its heel is lifted by fp degrees over the ball.
static func _roll(flat: Vector3, yaw: float, fp: float) -> Vector3: var b := Basis(Vector3.UP, deg_to_rad(yaw)); return flat + b * TOE - b * (Basis(Vector3.RIGHT, deg_to_rad(fp)) * TOE)
## Wrists and elbows from the arms' angles, in the frame of the chest.
static func _arms(sk: Sk, c: Dictionary, f: float) -> void:
	for k: String in ["l", "r"]: c["armw_" + k] = 0.0
	var s: Sk.State = Pose.pose(sk, c).s; var tilt: Variant = Pose.tilt_frame(c.yaw, c.pitch, 0.0); var body: Basis = tilt.R if tilt != null else M.ry(c.yaw); var chest: Basis = s.R[sk.index.Spine2] * sk.rest_world_rot[sk.index.Spine2].transposed()
	for k: String in ["l", "r"]:
		var t := LEFT if k == "l" else RIGHT; var g := 1.0 if k == "l" else -1.0; var side := "Left" if k == "l" else "Right"; var p := sk.rest_world_pos; var arm: int = sk.index[side + "Arm"]; var fore: int = sk.index[side + "ForeArm"]
		var hang := M.rz(-g * curve(t, f, 1)); var along: Vector3 = hang * (p[fore] - p[arm]); var turn := chest * M.rx(-curve(t, f, 2)) * M.axis_rot(along, -g * curve(t, f, 3)); var bend := deg_to_rad(curve(t, f, 4)); var low: Vector3 = (along.normalized() * cos(bend) + Vector3(0, 0, sin(bend))) * p[fore].distance_to(p[sk.index[side + "Hand"]])
		c["hand_" + k] = s.P[arm] + turn * (along + low); c["elbow_" + k] = body.transposed() * (turn * Vector3(0, 0, -1)); c["armw_" + k] = 1.0
