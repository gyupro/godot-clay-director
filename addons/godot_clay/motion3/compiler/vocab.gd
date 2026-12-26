extends RefCounted
## The motion spec's channel vocabulary, its grasps and "did you mean". Ported from CozyClay 3.3.10 src/motion3/compiler/vocab.js
## (AGPL-3.0-or-later). Degrees for angles, metres for points.

const VEC_CHANNELS := ["root", "foot_l", "foot_r", "knee_l", "knee_r", "hand_l", "hand_r", "elbow_l", "elbow_r"]
const POLE_CHANNELS := ["knee_l", "knee_r", "elbow_l", "elbow_r"]
const NUM_CHANNELS := ["yaw", "pitch", "roll", "spine_yaw", "spine_pitch", "spine_roll", "head_yaw", "head_pitch", "head_roll", "arm_rest", "arm_hang",
	"fyaw_l", "fyaw_r", "fpitch_l", "fpitch_r", "armw_l", "armw_r", "wtwist_l", "wtwist_r", "wflex_l", "wflex_r", "aswing_l", "aswing_r", "abend_l", "abend_r"]
const MAP_CHANNELS := ["fingers_l", "fingers_r"]
const SKILL_CHANNELS := ["arm_hang"]
const FINGER_PRESETS := ["relaxed", "fist", "grip", "cigarette", "point", "spherical", "flat", "hook", "rest"]
const GRASPS := ["power", "pinch", "hook", "palm", "spherical", "support"]
## The finger preset a grasp closes the hand to.
const GRASP_FINGERS := {"power": "grip", "pinch": "cigarette", "hook": "grip", "palm": "flat", "spherical": "spherical", "support": "hook"}
const CARRY_GRASPS := ["power", "pinch", "hook", "palm", "spherical"]
const PALM_GRASPS := ["palm", "support"]
## Where the held thing sits in the hand, [d, l, n] on the palm axes from the finger middles.
const GRASP_POINTS := {"power": [0.0, 0.0, 0.02], "hook": [0.0, 0.0, 0.02], "pinch": [0.025, 0.0, 0.01], "palm": [-0.045, 0.0, 0.015], "spherical": [-0.015, 0.0, 0.035], "support": [-0.045, 0.0, 0.015]}

# [families, sided, min, max, convention]
const RANGES := [
	[["armw"], true, 0, 1, "0 FK, 1 IK to the hand target"],
	[["arm_hang"], false, 0, 1, "1 = a free FK forearm hangs plumb"],
	[["w_"], true, 0, 1, "hand-target weight; a hand's sum <= 1"],
	[["wtwist"], true, -85, 85, "twist about the forearm, deg"],
	[["wflex"], true, -70, 70, "flex about the knuckle line, deg"],
	[["fpitch"], true, -60, 90, "toe-down pitch, deg: + lifts the heel (toes flat), - lifts the toes"],
	[["spine_pitch", "head_pitch"], false, -120, 120, "deg, + bends forward"],
	[["spine_roll", "head_roll"], false, -90, 90, "degrees"],
]

const CONVENTIONS := {
	"yaw": "yaw 0 faces +Z and + turns toward +X",
	"fyaw": "foot heading, as yaw",
	"pole": "body-frame direction (root yaw): +z forward, +x its left, +y up",
	"foot": "ANKLE target, world m (standing 0.087 X Bot, 0.105 Y Bot)",
	"hand": "WRIST target, world m",
	"root": "hips joint, world m (standing 1.03 X Bot, 0.99 Y Bot)",
}
const CHANNEL_DOCS := {
	"root": "hips joint, world m (standing 1.03 X Bot, 0.99 Y Bot)", "yaw": "deg; yaw 0 faces +Z and + turns toward +X", "pitch": "degrees", "roll": "degrees",
	"spine_yaw": "degrees", "spine_pitch": "deg, + bends forward", "spine_roll": "degrees", "head_yaw": "degrees", "head_pitch": "degrees, + looks down", "head_roll": "degrees",
	"arm_rest": "FK arms down, deg, default 72", "arm_hang": "1 = a free FK forearm hangs plumb (standIdle and walks key it)", "foot": "ANKLE target, world m (standing 0.087 X Bot, 0.105 Y Bot)", "fyaw": "foot heading, as yaw", "fpitch": "toe-down pitch, degrees, + heel up",
	"knee": "knee pole, body-frame direction (root yaw): +z forward, +x its left, +y up", "armw": "0 = FK arm, 1 = IK to hand_* / the anchors", "hand": "WRIST target, world m", "elbow": "elbow pole, body-frame direction (root yaw): +z forward, +x its left, +y up",
	"wtwist": "wrist twist, degrees", "wflex": "wrist flex, degrees", "aswing": "FK arm swing, deg, + forward", "abend": "FK elbow bend, deg",
	"fingers": "{ preset: weight 0..1 }",
}
const FIELD_ALIASES := [[["frames", "when", "range", "f", "from", "within", "during", "at"], ["when", "frames", "at", "f"]], [["max", "maxDist", "distance", "tolerance", "limit"], ["tol", "min"]]]

static func is_sided(ch: String) -> bool: return ch.ends_with("_l") or ch.ends_with("_r")
static func family(ch: String) -> String: return ch.left(-2) if is_sided(ch) else ch

## [min, max, convention] of a channel whose values have a hard range, or null.
static func range_of(ch: String) -> Variant:
	for r: Array in RANGES:
		if r[1] != is_sided(ch): continue
		if family(ch) in r[0] or (r[0][0] == "w_" and ch.begins_with("w_") and ch.length() > 4): return [r[2], r[3], r[4]]
	return null

static func suggest_field(name: String, fields: Array) -> String:
	for a: Array in FIELD_ALIASES: if name in a[0]: for t: String in a[1]: if t in fields and t != name: return "; did you mean \"%s\"?" % t
	return did_you_mean(name, fields, maxi(2, name.length() / 3))

static func _edit_distance(a: String, b: String) -> int:
	var row := range(b.length() + 1)
	for i in range(1, a.length() + 1):
		var next := [i]
		for j in range(1, b.length() + 1): next.append(mini(mini(row[j] + 1, next[j - 1] + 1), row[j - 1] + (0 if a[i - 1] == b[j - 1] else 1)))
		row = next
	return row[b.length()]

static func did_you_mean(name: String, options: Array, most := -1) -> String:
	var best := ""; var best_d := 1 << 30; var cap := maxi(3, name.length() / 3) if most < 0 else most
	for o: String in options:
		var d := _edit_distance(name, o)
		if d < best_d: best = o; best_d = d
	return "; did you mean \"%s\"?" % best if best != "" and best_d <= cap else ""
