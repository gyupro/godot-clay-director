extends RefCounted
## The leap from one pillar to the other as a motion spec: the centre of mass goes first (stand, crouch, push, a parabola under gravity seen in slow motion, a stop in the knees, the rise) and the hips are
## put where that takes them; feet stand, roll over the ball and reach out; trunk, arms and head are curves through a few poses.   License: AGPL-3.0-or-later (godot_clay).
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Com := preload("res://addons/godot_clay/motion3/qa/com.gd")
const FRAMES := 425
const OFF := 148                    # the toes leave the first pillar
const ON := 243                     # they touch the second
const AIR := 0.52                   # seconds that takes in life: the leap is shown 7.6 times slower
const ANKLE := 0.0873
const TOE := Vector3(0, -0.0873, 0.1071)     # from the ankle to the ball of the foot
const X := -0.16                    # a little to his right of the pillars' middle, as in the original
## Curves: [[frame, value], ..], a slope that runs through every pose without overshooting it.
const CURVES := {
	"pitch": [[0, 0], [4, 2], [20, 40], [60, 42], [80, 43], [95, 50], [108, 50], [120, 42], [134, 31], [148, 27], [166, 22], [190, 15], [212, 13], [243, 14], [262, 32], [286, 43], [310, 42], [345, 41], [362, 44], [372, 38], [382, 24], [394, 7], [404, 2], [414, 1]],
	"spine_pitch": [[0, 0], [5, 6], [20, 36], [60, 38], [80, 37], [95, 30], [110, 18], [126, 0], [148, -8], [170, 2], [192, 20], [214, 30], [232, 28], [246, 20], [268, 28], [290, 38], [345, 37], [366, 38], [380, 26], [396, 6], [408, 2], [416, 3]],
	"head_pitch": [[0, 3], [8, 10], [22, -30], [60, -33], [80, -30], [95, -44], [112, -34], [132, -14], [148, -6], [172, 2], [200, 14], [222, 14], [243, 8], [262, -6], [288, -26], [330, -22], [350, -26], [366, -12], [380, 0], [396, 6], [410, 9]],
	"aswing": [[0, 0], [6, 6], [22, 86], [50, 88], [72, 82], [95, -34], [110, 36], [124, 118], [138, 150], [156, 157], [178, 144], [200, 98], [222, 40], [238, 22], [252, 34], [274, 84], [294, 98], [325, 92], [354, 92], [372, 52], [388, 18], [402, 2], [412, 0]],
	"abend": [[0, 12], [6, 14], [22, 38], [50, 34], [72, 32], [95, 18], [110, 34], [124, 28], [140, 14], [158, 10], [180, 18], [200, 40], [222, 40], [238, 30], [252, 34], [274, 40], [294, 32], [330, 36], [354, 40], [374, 34], [394, 16], [408, 12]],
	"arm_rest": [[0, 77], [22, 70], [80, 70], [95, 74], [140, 78], [200, 74], [243, 66], [274, 56], [354, 56], [372, 60], [396, 74], [408, 77]]}
const HEEL := [[104, 0], [118, 7], [133, 30], [146, 52], [148, 54]]            # how far the heels are up before he goes
const LOW := 0.60
const COM_Y := [[0, 1.078], [3, 1.074], [21, 0.70], [44, 0.69], [66, 0.68]]          # over the first pillar; from here the push takes over

static func curve(keys: Array, f: float) -> float:
	var n := keys.size(); if f <= keys[0][0]: return keys[0][1]
	if f >= keys[n - 1][0]: return keys[n - 1][1]
	var i := 0
	while f >= keys[i + 1][0]: i += 1
	var s := func(a: int) -> float: return (keys[a + 1][1] - keys[a][1]) / float(keys[a + 1][0] - keys[a][0])
	var m := func(a: int) -> float:
		if a == 0 or a == n - 1: return 0.0
		var l: float = s.call(a - 1); var r: float = s.call(a); return 0.0 if l * r <= 0 else 3.0 * (keys[a + 1][0] - keys[a - 1][0]) / ((2.0 * keys[a + 1][0] - keys[a][0] - keys[a - 1][0]) / l + (keys[a + 1][0] + keys[a][0] - 2.0 * keys[a - 1][0]) / r)
	var h := float(keys[i + 1][0] - keys[i][0]); return hermite(keys[i][1], m.call(i) * h, keys[i + 1][1], m.call(i + 1) * h, (f - keys[i][0]) / h)
static func hermite(a: float, ta: float, b: float, tb: float, t: float) -> float: return a * (2 * t * t * t - 3 * t * t + 1) + ta * (t * t * t - 2 * t * t + t) + b * (3 * t * t - 2 * t * t * t) + tb * (t * t * t - t * t)
static func along(a: Vector3, va: Vector3, b: Vector3, vb: Vector3, t: float, n: float) -> Vector3: return Vector3(hermite(a.x, va.x * n, b.x, vb.x * n, t), hermite(a.y, va.y * n, b.y, vb.y * n, t), hermite(a.z, va.z * n, b.z, vb.z * n, t))

## The spec, for pillars whose tops have their middles at `a` and `b` (he looks along +Z).
static func spec(a: Vector3, b: Vector3) -> Dictionary:
	var sk: Sk = Rigs.skeleton_at("x-bot-tpose", 1.0); var keys := []; var step := 1.0 / float(ON - OFF) * AIR; var g := 9.81 * step * step          # metres per frame, per frame
	var from := a + Vector3(X, 0, 0.15); var to := b + Vector3(X - 0.02, 0, -0.38)                       # between the ankles, on the tops
	var stand := {"l": from + Vector3(0.105, ANKLE, 0), "r": from + Vector3(-0.105, ANKLE, 0)}; var land := {"l": to + Vector3(0.17, ANKLE, 0.015), "r": to + Vector3(-0.17, ANKLE, -0.015)}; var out := {"l": 1.0, "r": -1.0}
	var leave := from + Vector3(0, 1.0, 0.56); var meet := to + Vector3(0, 0.99, -0.13); var n := float(ON - OFF); var v0 := (meet - leave) / n + Vector3(0, g * n / 2.0, 0); var v1 := v0 - Vector3(0, g * n, 0)
	var low := to + Vector3(0, 0.575, 0.075); var up := to + Vector3(0, 1.074, 0.045); var t_push := (leave.y - from.y - LOW) * 2.0 / v0.y; var t_lean := (leave.z - from.z - 0.07) * 2.0 / v0.z; var t_stop := (meet.y - low.y) * 2.0 / -v1.y; print("leap: up %.2f m/s, on %.2f m/s, down %.2f m/s, push %.0f frames, lean %.0f, stop %.0f" % [v0.y / step, v0.z / step, v1.y / step, t_push, t_lean, t_stop])
	var com := func(f: float) -> Vector3:
		if f >= OFF and f <= ON: var t := f - OFF; return leave + v0 * t - Vector3(0, g * t * t / 2.0, 0)
		if f < OFF:
			var y: float = curve(COM_Y + [[OFF - t_push, LOW]], f) if f < OFF - t_push else LOW + v0.y / t_push * pow(f - OFF + t_push, 2) / 2.0; var z: float = 0.045 + 0.025 * smoothstep(2, 22, f) + (v0.z / t_lean * pow(f - OFF + t_lean, 2) / 2.0 if f > OFF - t_lean else 0.0); return from + Vector3(0, y, z)
		var t := f - ON; var y := low.y if t > t_stop else meet.y + v1.y * t - v1.y / t_stop * t * t / 2.0
		y += 0.03 * smoothstep(t_stop, t_stop + 34, t) - 0.008 * smoothstep(t_stop + 34, t_stop + 60, t) + (up.y - low.y - 0.022) * smoothstep(350, 392, f)          # a little back up, the wait, the rise
		var z := along(meet, v1, low, Vector3.ZERO, minf(t / 38.0, 1.0), 38.0).z + (up.z - low.z) * smoothstep(350, 392, f); return Vector3(to.x, y, z)
	var hips := from + Vector3(0, 1.03, 0); var rest := {}
	for f in FRAMES:
		var c := {"yaw": 0.0}; var air := f > OFF and f < ON; var u := (f - OFF) / n
		for ch: String in ["pitch", "spine_pitch", "head_pitch", "arm_rest"]: c[ch] = curve(CURVES[ch], f)
		c.pitch += 0.5 * sin(f * TAU / 88.0) * smoothstep(0, 25, f) * (1 - smoothstep(75, 95, f)); c.spine_pitch += 0.9 * sin(f * TAU / 80.0 + 1.0) * (1 - smoothstep(90, 100, f) + smoothstep(290, 320, f)); c.head_yaw = 2.0 * sin(f * TAU / 210.0)
		for k: String in ["l", "r"]:
			var late := 0.0 if k == "l" else 1.5; c["aswing_" + k] = curve(CURVES.aswing, f - late) + (3.0 if k == "l" else 0.0); c["abend_" + k] = curve(CURVES.abend, f - late * 2.0)
			c["fyaw_" + k] = out[k] * lerpf(11.0, 19.0, smoothstep(OFF + 20, ON - 20, f)); c["knee_" + k] = Vector3(out[k] * lerpf(0.16, 0.30, smoothstep(OFF, ON, f)), 0, 1); c["fingers_" + k] = {"rest": 0.7}
		var pose := func(at: Vector3) -> Dictionary:
			c.root = at
			for k: String in ["l", "r"]:
				var foot: Vector3; var fp := 0.0; var yaw: float = c["fyaw_" + k]
				if f <= OFF: fp = curve(HEEL, f); foot = _roll(stand[k], yaw, fp)
				elif f >= ON: fp = curve([[ON, 24], [ON + 13, 0]], f); foot = _roll(land[k], yaw, fp)
				else:          # in the air: legs that trail, fold and reach, held by the hips
					var a0: Vector3 = rest[k] - rest.hips; var a1: Vector3 = _roll(land[k], out[k] * 19.0, 24.0) - rest.meet; var mid := Vector3(out[k] * 0.12, -0.60, -0.27 if k == "l" else -0.31); var reach := Vector3(out[k] * 0.15, -0.70, 0.12 if k == "l" else 0.08); fp = curve([[OFF, 54], [OFF + 12, 62], [OFF + 36, 48], [OFF + 66, 14], [ON - 8, 16], [ON, 24]], f)
					var o := along(a0, -v0, mid, Vector3(0, -0.001, 0.007), u / 0.42, 0.42 * n) if u < 0.42 else along(mid, Vector3(0, -0.001, 0.007), reach, Vector3(0, -0.004, 0.004), (u - 0.42) / 0.36, 0.36 * n) if u < 0.78 else along(reach, Vector3(0, -0.004, 0.004), a1, Vector3(0, 0.003, -0.006), (u - 0.78) / 0.22, 0.22 * n); foot = at + o
				c["foot_" + k] = foot; c["fpitch_" + k] = fp
			return Pose.pose(sk, c)
		if f == OFF + 1: rest.meet = _hips_at(sk, c, com.call(ON), land, out)
		for i in 6: var got: Vector3 = Com.body_centre(sk, pose.call(hips).s); hips += (com.call(float(f)) - got) * 0.9
		hips.x = lerpf(from.x, to.x, smoothstep(OFF, ON, f)); pose.call(hips); if f == OFF: rest = {"hips": hips, "l": c.foot_l, "r": c.foot_r}
		var set := {}
		for ch: String in c: var v: Variant = c[ch]; set[ch] = [snappedf(v.x, 1e-5), snappedf(v.y, 1e-5), snappedf(v.z, 1e-5)] if v is Vector3 else v if v is Dictionary else snappedf(v, 1e-3)
		keys.append({"f": f, "set": set})
	return {"frames": FRAMES, "label": "leaps from pillar to pillar", "keys": keys, "flow": false, "auto": false, "idle": false, "fix": false, "checks": {"allow": [{"part": "thigh", "object": "goal", "depth": 0.01}]}}
## The ankle of a foot that stands at `flat` when its heel is lifted by fp degrees over the ball.
static func _roll(flat: Vector3, yaw: float, fp: float) -> Vector3: var b := Basis(Vector3.UP, deg_to_rad(yaw)); return flat + b * TOE - b * (Basis(Vector3.RIGHT, deg_to_rad(fp)) * TOE)
## Where the hips are when he touches down: solved before the flight, so that the feet know where they reach.
static func _hips_at(sk: Sk, now: Dictionary, com: Vector3, land: Dictionary, out: Dictionary) -> Vector3:
	var c := now.duplicate(); for ch: String in ["pitch", "spine_pitch", "head_pitch", "arm_rest"]: c[ch] = curve(CURVES[ch], ON)
	for k: String in ["l", "r"]: c["aswing_" + k] = curve(CURVES.aswing, ON); c["abend_" + k] = curve(CURVES.abend, ON); c["foot_" + k] = _roll(land[k], out[k] * 19.0, 24.0); c["fpitch_" + k] = 24.0
	var at := com - Vector3(0, 0.05, 0)
	for i in 12: c.root = at; at += (com - Com.body_centre(sk, Pose.pose(sk, c).s)) * 0.9
	return at
