extends RefCounted
## The adult and the child of the stepping stones: which foot is on which stone when, how the bodies lean, and what the hands hold.   License: AGPL-3.0-or-later (godot_clay).
## Heights count from the top of the stones, places are the world's. Frames of the film; rows are [[frame, value], ..].
const Steps := preload("res://demo/cozy/stepping_stones/steps.gd")
const N := 240
const P := 0.6                       # from stone to stone
const LANE := -0.28                  # the adult's way over the stones, and the child's, nearer to the first camera
const LANE2 := 0.2
const SMALL := 0.67
const LID := 0.354                   # the block's top over the stones
const SEAT := Vector3(2.42, 0.0, -0.345)          # where the child stands on it

var a: Steps
var c: Steps
var child := []                      # channels of every frame
var adult := []
var child_body := []                 # [Sk.State]: where the joints are, without the arms
var adult_body := []
var hang := {}                       # how far the carried child's feet swing away from the adult

static func cast() -> Dictionary: return new()._cast()
func _cast() -> Dictionary:
	_adult_steps(); _child_steps()
	for f in N: adult.append(_adult(f)); adult_body.append(_look(a, adult[f], [[0, 26], [96, 32], [102, 30], [108, 14], [113, 0], [144, 0], [147, 12], [150, 42], [153, 74], [156, 90], [164, 93], [172, 92], [179, 100], [190, 100], [198, 93], [204, 96], [239, 96]], [[0, 40], [96, 34], [108, 27], [113, 32], [120, 39], [126, 47], [132, 38], [138, 15], [146, 21], [150, 34], [156, 28], [162, 28], [168, 30], [174, 33], [180, 36], [186, 38], [192, 33], [198, 29], [204, 26], [210, 26], [216, 40], [222, 52], [228, 54], [239, 52]], [[0, -8], [96, -10], [108, -4], [113, 0], [239, 0]], f))
	_nudged()
	for f in N: child.append(_child(f)); child_body.append(_look(c, child[f], [[0, 90], [96, 90], [99, 45], [102, 12], [108, 8], [111, 18], [114, 50], [117, 128], [119, 172], [121, 180], [128, 180]] if f < 128 else child[f].yaw, [[0, 42], [96, 42], [100, 52], [108, 52], [112, 34], [116, 0], [120, -34], [126, -38], [144, -38], [150, -20], [156, -40], [162, -38], [168, -34], [174, -32], [186, -34], [198, -40], [216, -38], [222, -34], [228, 5], [239, 8]], 0.0, f))
	for f in N: adult[f].merge(_adult_arms(f), true); child[f].merge(_child_arms(f), true)
	return {"child": {"size": SMALL, "head": 1.22, "at": [-3 * P, 0.122, LANE2], "yaw": 90, "spec": _spec(child, "crosses before the adult, is lifted, carried and set down")},
		"adult": {"head": 1.2, "at": [-3 * P, 0.122, LANE], "yaw": 90, "spec": _spec(adult, "leads the child over the stones, lifts it, carries it to the block")}}
static func _spec(rows: Array, label: String) -> Dictionary:
	var keys := []
	for f in N:
		var set := {}
		for k: String in rows[f]: var v: Variant = rows[f][k]; set[k] = [snappedf(v.x, 1e-5), snappedf(v.y, 1e-5), snappedf(v.z, 1e-5)] if v is Vector3 else snappedf(v, 1e-4) if v is float else v
		keys.append({"f": f, "set": set})
	return {"frames": N, "label": label, "keys": keys, "flow": {"lag": false, "overlap": false, "headLead": false}, "fix": false, "idle": false}
static func L(rows: Variant, f: float) -> float: return Steps.line(rows, f)
## 0 before f0, 1 after f1.
static func over(f: float, f0: float, f1: float) -> float: return Steps.glide((f - f0) / (f1 - f0))
## The head turned, bowed and tilted so in the world, whatever the back does under it; answers the body.
static func _look(s: Steps, ch: Dictionary, yaw: Variant, pitch: Variant, roll: Variant, f: int) -> Variant:
	var i: int = s.sk.at("Head"); var rest: Basis = s.sk.rest_state().R[i].inverse(); var want := Vector3(L(pitch, f), L(yaw, f), L(roll, f)); var b: Variant
	for n in 5:
		b = s.body(ch); var has: Vector3 = (b.R[i] * rest).orthonormalized().get_euler() * 180.0 / PI
		if n < 4: ch.head_pitch = ch.get("head_pitch", 0.0) + want.x - has.x; ch.head_yaw = ch.get("head_yaw", 0.0) + wrapf(want.y - has.y, -180.0, 180.0); ch.head_roll = ch.get("head_roll", 0.0) + want.z - has.z
	return b
## A wrist no farther from its shoulder than the arm is long.
static func near(at: Vector3, shoulder: Vector3, most: float) -> Vector3: return shoulder + (at - shoulder).limit_length(most)
## The same rows once more for each of the three stones of the wide shot.
static func thrice(row: Array, rest: Array) -> Array:
	var out := []
	for i in 3: for r: Array in row: out.append([r[0] + 30 * i, r[1]])
	return out + rest

# ------------------------------------------------------------------ the adult
func _adult_steps() -> void:
	a = Steps.new({"frames": N, "toe": 0.07, "yaw": 90, "l": [-3 * P - 0.05, LANE - 0.082], "r": [-3 * P - 0.05, LANE + 0.082], "soft": 2.6, "soft_y": 2.2, "sway": [[0, 0.75], [96, 0.6], [108, 0.4], [150, 0.4], [160, 0.8], [200, 0.7], [208, 0.3]],
		"knee": thrice([[0, 45], [6, 48], [12, 40], [18, 44], [24, 47]], [[96, 50], [108, 54], [114, 50], [119, 66], [124, 74], [128, 74], [132, 58], [135, 38], [138, 8], [144, 5], [150, 10], [156, 12], [162, 12], [168, 24], [200, 22], [210, 16], [218, 20], [227, 36], [234, 40], [239, 40]]),
		"aside": [[98, 0.0], [108, 0.03], [112, 0.05], [118, 0.015], [124, 0.0], [134, 0.0], [140, 0.015], [146, 0.02], [151, 0.0]], "sink": thrice([[0, 0.01], [6, 0.02], [10, 0.06], [14, 0.105], [18, 0.055], [24, 0.01]], [[96, 0.0], [138, 0.0], [141, 0.0], [144, 0.03], [147, 0.08], [151, 0.03], [156, 0.0], [161, 0.01], [164, 0.09], [167, 0.145], [170, 0.07], [174, 0.03], [177, 0.12], [180, 0.25], [183, 0.13], [186, 0.03], [189, 0.12], [192, 0.25], [195, 0.13], [198, 0.02], [239, 0.0]]),
		"ahead": thrice([[0, -0.06], [6, 0.02], [12, 0.09], [18, 0.03], [24, -0.02]], [[96, -0.03], [102, 0.0], [108, 0.04], [114, 0.0], [124, -0.1], [130, -0.08], [138, -0.02], [144, -0.01], [150, -0.01], [156, -0.03], [162, -0.04], [167, -0.055], [171, -0.09], [176, -0.02], [180, 0.03], [186, 0.1], [192, 0.09], [198, -0.04], [204, -0.04], [210, -0.02], [216, -0.01], [222, -0.04], [228, -0.05], [239, -0.05]])})
	for i in 3: var x := (i - 2) * P; a.go("l", 5 + 30 * i, 13 + 30 * i, [x - (0.07 if i < 2 else 0.03), LANE - 0.082], {"lift": 0.1}); a.go("r", 16 + 30 * i, 26 + 30 * i, [x - 0.05, LANE + 0.082], {"lift": 0.1, "off": 60.0, "pre": 6})
	var turn := {"lift": 0.05, "strike": 0.0, "pre": 2, "flat": 1}; var w := {"yaw": 90, "lift": 0.07, "off": 36.0, "strike": 9.0, "pre": 2, "flat": 1}
	a.go("r", 102, 108, [-0.09, LANE + 0.02], turn.merged({"yaw": 0, "off": 18.0})); a.go("l", 109, 113, [0.085, LANE], turn.merged({"yaw": 0, "off": 14.0}))
	a.go("l", 142, 146, [0.03, LANE - 0.07], turn.merged({"yaw": 72, "off": 10.0, "lift": 0.04})); a.go("r", 147, 151, [0.0, LANE + 0.08], turn.merged({"yaw": 90, "off": 12.0, "lift": 0.03}))
	var stride := w.merged({"pre": 8, "off": 50.0, "flat": 3}, true)
	a.go("l", 158, 167, [P - 0.11, LANE - 0.08], w.merged({"pre": 2, "off": 30.0}, true)); a.go("r", 171, 180, [2 * P - 0.14, LANE + 0.08], stride); a.go("l", 183, 192, [3 * P - 0.02, LANE - 0.08], stride); a.go("r", 195, 203, [3 * P - 0.02, LANE + 0.08], stride)
func _adult(f: int) -> Dictionary:
	var out := a.channels(f, {
		"pitch": thrice([[0, 9], [6, 11], [12, 8], [18, 4], [24, 8]], [[96, 9], [102, 10], [108, 10], [114, 6], [124, 24], [130, 20], [138, 2], [144, 0], [156, -1], [162, 4], [168, 2], [174, 2], [180, 6], [186, 4], [192, 4], [198, 4], [204, 1], [214, 3], [222, 17], [228, 23], [239, 19]]),
		"spine_pitch": thrice([[0, 7], [6, 11], [12, 10], [18, 5], [24, 5]], [[96, 10], [102, 9], [108, 8], [114, 4], [124, 16], [130, 14], [138, 2], [144, 0], [156, 2], [162, 5], [170, 6], [186, 7], [198, 6], [204, 3], [214, 5], [222, 21], [229, 29], [239, 26]]),
		"arm_hang": 0.6})
	if f > 98 and f < 172: out.yaw = lerpf(L([[98, 90], [104, 88], [108, 74], [110, 46], [112, 16], [115, 0], [144, 0], [147, 10], [150, 40], [153, 76], [156, 89], [160, 90]], f), out.yaw, over(f, 157, 172))
	return out
## The hands: on the child's shoulders, hanging, at its hips, under its seat, at its hips again.
func _adult_arms(f: int) -> Dictionary:
	var out := {}; var b: Variant = child_body[f]; var hips: Vector3 = c.joint(b, "Hips"); var R: Basis = Basis(Vector3.UP, deg_to_rad(child[f].yaw)); var chest: Vector3 = c.joint(b, "Neck")
	for k: String in ["l", "r"]:
		var s := 1.0 if k == "l" else -1.0          # the adult's left is the child's right when they face each other
		var top: Vector3 = a.joint(adult_body[f], "LeftArm" if k == "l" else "RightArm")
		var lead: Vector3 = top + (Vector3(0.14, -0.5, 0.12) if k == "r" else Vector3(0.14, -0.5, -0.06))
		var side: Vector3 = top + Basis(Vector3.UP, deg_to_rad(adult[f].yaw)) * Vector3(s * (0.12 if k == "r" else 0.1), -0.53, 0.05)
		var hip: Vector3 = hips + R * Vector3(-s * 0.13, 0.0, 0.1); var seat: Vector3 = hips + R * Vector3(-s * L([[146, 0.145], [152, 0.165], [198, 0.165], [206, 0.145]], f), L([[146, 0.04], [153, 0.1]], f), L([[146, 0.07], [156, 0.05], [168, 0.08], [198, 0.08], [206, 0.05]], f) - (0.035 * (over(f, 146, 152) - over(f, 198, 208)) if k == "l" else 0.0)); var waist: Vector3 = hips + R * Vector3(-s * 0.175, L([[228, 0.04], [231, 0.0], [235, -0.12], [239, -0.14]], f), L([[229, 0.0], [235, 0.07]], f))
		var at := lead.lerp(side, over(f, 104, 112)); at = at.lerp(hip, over(f, 117, 125)); at = at.lerp(seat, over(f, 133, 147)); at = at.lerp(waist, over(f, 221, 229))
		out["hand_" + k] = near(at, top, 0.553); out["armw_" + k] = 1.0; out["elbow_" + k] = Vector3(s * 0.25, -0.7, -0.6).lerp(Vector3(-0.35, -0.25, -1.0) if k == "r" else Vector3(1.0, -0.35, -0.5), over(f, 146, 156) - over(f, 198, 208))
		out["fingers_" + k] = {"relaxed": 1.0}
	return out

# ------------------------------------------------------------------ the child
func _child_steps() -> void:
	c = Steps.new({"frames": N, "toe": 0.07, "size": SMALL, "yaw": 90, "l": [-3 * P, LANE2 - 0.05], "r": [-3 * P - 0.03, LANE2 + 0.05], "soft": 2.2, "knee": 8, "sway": 0.6, "ahead": 0.0, "sink": thrice([[1, 0.03], [5, 0.055], [9, 0.075], [13, 0.08], [17, 0.15], [20, 0.08], [24, 0.02], [29, 0.03]], [[98, 0.03], [102, 0.08], [112, 0.1], [119, 0.045], [122, 0.0]])})
	for i in 3:          # to the edge, over, the other foot after it
		var x := (i - 2) * P; c.go("l", 1 + 30 * i, 7 + 30 * i, [x - P + 0.12, LANE2 - 0.05], {"lift": 0.03, "off": 14.0, "pre": 1, "strike": 3.0, "flat": 1})
		c.go("r", 10 + 30 * i, 17 + 30 * i, [x - 0.03, LANE2 + 0.05], {"lift": 0.07, "off": 36.0, "pre": 2}); c.go("l", 19 + 30 * i, 27 + 30 * i, [x, LANE2 - 0.05], {"lift": 0.06, "off": 40.0, "pre": 4})
	c.go("r", 95, 101, [0.0, LANE2 + 0.21], {"yaw": 12, "lift": 0.04, "off": 14.0, "strike": 0.0, "pre": 3}); c.go("l", 102, 105, [0.02, LANE2 + 0.04], {"yaw": 14, "lift": 0.03, "off": 12.0, "strike": 0.0, "pre": 1, "flat": 1}); c.go("l", 112, 115, [-0.05, LANE2], {"yaw": 100, "lift": 0.03, "off": 10.0, "strike": 0.0, "pre": 1, "flat": 1})
	c.go("r", 115, 118, [0.055, LANE2 + 0.02], {"yaw": 180, "lift": 0.04, "off": 12.0, "strike": 0.0, "pre": 1, "flat": 1}); c.go("l", 118, 121, [-0.055, LANE2 + 0.03], {"yaw": 180, "lift": 0.03, "off": 10.0, "strike": 0.0, "pre": 1, "flat": 1})
## Where the child is held: side, height over the stones, before the adult.
func _held(f: int) -> Transform3D:
	var yaw: float = adult[f].yaw; var B := Basis(Vector3.UP, deg_to_rad(yaw)); var r: Vector3 = a.roots[f]; var p := B * Vector3(-L([[144, 0.0], [150, 0.1], [156, 0.12], [196, 0.12], [204, 0.06], [214, 0.0]], f), 0, L([[128, 0.46], [134, 0.42], [138, 0.34], [144, 0.24], [150, 0.205], [156, 0.26], [166, 0.235], [198, 0.22], [204, 0.26], [210, 0.28], [216, 0.36], [226, 0.52]], f))
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw + 180.0)), Vector3(r.x + p.x, L([[128, 0.68], [131, 0.735], [134, 0.81], [138, 0.915], [144, 1.005], [150, 1.0], [156, 0.97], [168, 0.965], [204, 0.97], [213, 0.975], [219, 1.05], [226, 1.045]], f), r.z + p.z))
func _child(f: int) -> Dictionary:
	var out := c.channels(f, {"pitch": 2.0, "spine_pitch": 2.0,
	 "arm_hang": 0.6, "abend_r": [[0, 14], [96, 14], [101, 82], [113, 82], [120, 20]], "abend_l": [[0, 14], [96, 14], [101, 40], [113, 40], [120, 14], [130, 14], [138, 60], [212, 60], [224, 14]]})
	if f > 93 and f < 126: out.yaw = lerpf(out.yaw, L([[94, 90], [98, 60], [102, 20], [108, 12], [111, 14], [114, 40], [117, 112], [119, 164], [121, 180]], f), over(f, 93, 97))
	var w := over(f, 125, 134)
	if w > 0.0:
		var down := over(f, 217, 226); var h := _held(f); var stand := Vector3(SEAT.x - 0.0, LID + 0.685, SEAT.z); var root: Vector3 = (out.root as Vector3).lerp(h.origin, w).lerp(stand, down); var R := h.basis
		out.root = root; for ch: String in ["roll", "spine_roll", "pitch", "spine_pitch"]: out[ch] = lerpf(out.get(ch, 0.0), 0.0, w)
		out.yaw = lerpf(180.0, adult[f].yaw + 180.0, w)
		for k: String in ["l", "r"]:
			var s := 1.0 if k == "l" else -1.0; var free: Vector3 = root + R * Vector3(s * 0.06, -sqrt(0.37 - hang[k][f] * hang[k][f]), -hang[k][f]); var on := SEAT + R * Vector3(s * 0.052, 0, 0) + Vector3(0, LID + 0.055, 0)
			out["foot_" + k] = (out["foot_" + k] as Vector3).lerp(free, over(f, 129, 133)).lerp(on, over(f, 218, 225)); out["fyaw_" + k] = lerpf(out["fyaw_" + k], out.yaw + s * 8.0 * (1.0 - down), over(f, 129, 133)); out["fpitch_" + k] = 14.0 * sin(PI * clampf((f - 129) / 12.0, 0.0, 1.0))
	return out
## The adult's shins push the hanging feet on as it walks.
func _nudged() -> void:
	for k: String in ["l", "r"]:
		var far := PackedFloat64Array(); var s := 0.06 if k == "l" else -0.06
		for f in N:
			var v := L([[141, 0.0], [147, 0.08], [198, 0.08], [207, 0.03], [214, 0.0]], f)
			if f > 145 and f < 212:
				var h := _held(f)
				for leg: String in ["Left", "Right"]:
					var knee: Vector3 = a.joint(adult_body[f], leg + "Leg"); var ankle: Vector3 = a.joint(adult_body[f], leg + "Foot")
					for low: float in [0.55, 0.36]:
						var q: Vector3 = h.basis.inverse() * (knee.lerp(ankle, clampf((knee.y - h.origin.y + low) / maxf(0.05, knee.y - ankle.y), 0.0, 1.0)) - h.origin)
						v = maxf(v, ((0.235 if low > 0.5 else 0.15) - q.z) / (1.0 if low > 0.5 else 0.6) * Steps.glide((0.16 - absf(q.x - s)) / 0.04))
				v = minf(v, 0.36 if f > 155 else 0.2)
			far.append(v)
		hang[k] = Steps.smooth_numbers(far, 2.5)
## Its arms hang, reach for the adult's, lie round the adult's neck, hang again.
func _child_arms(f: int) -> Dictionary:
	var out := {}; var b: Variant = adult_body[f]; var mine: Variant = child_body[f]; var R := Basis(Vector3.UP, deg_to_rad(child[f].yaw)); var i: int = a.sk.at("Spine2"); var turn: Basis = b.R[i] * a.sk.rest_state().R[i].inverse(); var chest: Vector3 = c.joint(mine, "Neck")
	for k: String in ["l", "r"]:
		var s := 1.0 if k == "l" else -1.0; var low: Vector3 = c.joint(mine, "Hips") + R * Vector3(s * 0.1, -0.08, 0.125); var reach := (c.joint(mine, "Hips") + R * Vector3(0.18, 0.09, 0.1)).lerp(chest + R * Vector3(0.14, -0.2, 0.12), over(f, 126, 136)) if k == "l" else (c.joint(mine, "Hips") + R * Vector3(0.07, 0.1, 0.14)).lerp(chest + R * Vector3(-0.28, L([[120, -0.2], [134, -0.1]], f), 0.14), over(f, 113, 121)); var neck: Vector3 = b.P[i] + turn * (Vector3(-s * 0.165, 1.52, -0.045) - a.sk.rest_world_pos[i])
		out["hand_" + k] = near((reach.lerp(neck, over(f, 131, 145)) + R * Vector3(s * 0.08, 0, -0.08) * sin(PI * over(f, 131, 145))).lerp(low, over(f, 212, 231)) - R * Vector3(s * 0.02, 0, 0.14) * sin(PI * over(f, 212, 229)), c.joint(mine, "LeftArm" if k == "l" else "RightArm"), 0.553 * SMALL); out["armw_" + k] = over(f, 96, 102) if k == "r" else over(f, 113, 122); out["elbow_" + k] = (Vector3(-0.8, -0.5, -0.1) if k == "r" else Vector3(0.45, -0.5, -0.6)).lerp(Vector3(s * 0.5, -0.7, 0.0), over(f, 134, 144)).lerp(Vector3(s * 0.1, -0.5, -0.8), over(f, 216, 226)); out["fingers_" + k] = {"relaxed": 1.0}
	return out
