extends RefCounted
## The knee's stop in the hints: an ankle target nearer the hip than the knee folds leaves the ankle farther out, so REACH, GROUND and KNEE say
## the same thing: the hips are lower than the legs fold. Ported from CozyClay 3.3.10 src/motion3/qa/hints-knee.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const F := preload("res://addons/godot_clay/motion3/qa/fmt.gd")

static func knee_why(lead: String, asked: float) -> String: return " (%sthe knee would fold %sdeg; it bends to %ddeg and stops at %ddeg)" % [lead, F.whole(asked), L.KNEE_FOLD, L.KNEE_STOP]

## The hint for leg k at frame f whose ankle point t is nearer the hip than the knee folds: the root up when t is under the hip, else the foot
## out from the hip.
static func knee_fold_hint(x: X, k: String, f: int, why: String, t: Vector3) -> Dictionary:
	var side: String = X.SIDES[k]; var h := x.joint(f, side + "UpLeg"); var kn := x.joint(f, side + "Leg"); var a := x.joint(f, side + "Foot"); var foot := "foot_" + k
	var v := t - h; var r := L.reach_at((kn - h).length(), (a - kn).length(), L.KNEE_FOLD) + 0.002; var out := M.norm(v) * maxf(0.0, r - v.length())
	# the hips up by d leave the target r from the hip, the root above the target
	var d := v.y + sqrt(maxf(0.0, v.y * v.y - v.dot(v) + r * r))
	if v.y < 0: return {"cause": x.cause("root", f), "hint": "root: raise %s m at f%d%s, or key %s farther from the hip (wider or more forward)" % [F.m3(d), f, why, foot], "fix": {"channel": "root", "f": f, "delta": Vector3(0, d, 0)}}
	return {"cause": x.cause(foot, f), "hint": "%s: move %s m out from the hip at f%d%s, or raise root %s m" % [foot, F.vec(out), f, why, F.m3(d)], "fix": {"channel": foot, "f": f, "delta": out}}
