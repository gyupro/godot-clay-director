extends RefCounted
## Body measurements and landmarks of an adapted rig (adapt.gd), from its canonical bind joints J (m, floor at y 0) and frames R. The landmarks are the
## X Bot's, carried by the head and scaled by the head's size, unless the source sent its own; the sole and the proportions the compiler reads in place of
## X Bot constants: sole.ball / tip (cm the sole lies below those joints), sole.heel ([back, up] of the heel from the ankle), scale {foot, hand, arm, hips,
## girth} over the X Bot's. Ported from CozyClay 3.3.10 src/motion3/rigs/adapt-measure.js (AGPL-3.0-or-later).

const V := preload("res://addons/godot_clay/motion3/rigs/exact.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Pose := preload("res://addons/godot_clay/motion3/rigs/adapt_pose.gd")
const CM := 100.0
const TIP_UP := 0.6

static func _r4(v: float) -> float: return JS.round_to(v, 4)
static func _mean(f: Callable) -> float: return (f.call("Left") + f.call("Right")) / 2.0

## report.measured: the rig's body in metres. r: adapt_pose.gd ratios.
static func measure(ref: Pose.Ref, J: Dictionary, r: Dictionary, extra: Dictionary) -> Dictionary:
	var ln := func(a: String, b: String) -> float: return V.dist(J[a], J[b])
	var two := func(a: String, b: String, c: String) -> float: return _r4(_mean(func(s: String) -> float: return ln.call(s + a, s + b) + ln.call(s + b, s + c)))
	var ref_foot := _mean(func(s: String) -> float: return V.dist(ref.at(s + "Foot"), ref.at(s + "ToeBase")))
	return {"heightM": _r4(J.HeadTop_End[1]), "hipsHeightM": _r4(J.Hips[1]), "ankleHeightM": _r4(_mean(func(s: String) -> float: return J[s + "Foot"][1])),
		"legLengthM": two.call("UpLeg", "Leg", "Foot"), "armLengthM": two.call("Arm", "ForeArm", "Hand"), "handLengthM": two.call("Hand", "HandMiddle1", "HandMiddle4"), "footLengthM": two.call("Foot", "ToeBase", "Toe_End"),
		"ballHeightM": _r4(_mean(func(s: String) -> float: return J[s + "ToeBase"][1])), "shoulderWidthM": _r4(ln.call("LeftArm", "RightArm")), "hipWidthM": _r4(ln.call("LeftUpLeg", "RightUpLeg")),
		"trunkLengthM": _r4(ln.call("Hips", "Neck")), "headScale": _r4(r.head), "bodyScale": _r4(r.body), "footScale": _r4(_mean(func(s: String) -> float: return ln.call(s + "Foot", s + "ToeBase")) / ref_foot)}.merged(extra)

static func _proportions(ref: Pose.Ref, J: Dictionary, r: Dictionary) -> Dictionary:
	var side := func(part: String) -> float: return _r4(_mean(func(s: String) -> float: return r[part][s]))
	return {"foot": side.call("foot"), "hand": side.call("hand"), "arm": side.call("arm"), "hips": _r4(V.dist(J.LeftUpLeg, J.RightUpLeg) / V.dist(ref.at("LeftUpLeg"), ref.at("RightUpLeg"))), "girth": _r4(J.HeadTop_End[1] / ref.at("HeadTop_End")[1])}

## Rig landmarks (cm, world at bind). l: the X Bot's; own: the source's in canonical metres ({mouth, headEllipsoid: {centre, radii}, sole: {ball, tip}},
## each may be missing).
static func landmarks_for(ref: Pose.Ref, l: Dictionary, J: Dictionary, R: Dictionary, r: Dictionary, own: Dictionary) -> Dictionary:
	var h: int = ref.index.Head; var carry := func(p: Array) -> Array: return V.scale(V.add(J.Head, V.apply(R.Head, V.scale(V.apply(V.flip(ref.R[h]), V.sub(V.scale(p, 0.01), ref.P[h])), r.head))), CM)
	var ball := _mean(func(s: String) -> float: return J[s + "ToeBase"][1]) * CM; var tip := _mean(func(s: String) -> float: return J[s + "Toe_End"][1]) * CM - TIP_UP; var sole: Dictionary = own.get("sole", {}); var e: Dictionary = own.get("headEllipsoid", {})
	return {"mouth": V.scale(own.mouth, CM) if own.has("mouth") else carry.call(l.mouth),
		"headEllipsoid": {"centre": V.scale(e.centre, CM), "radii": V.scale(e.radii, CM)} if e.size() else {"centre": carry.call(l.headEllipsoid.centre), "radii": V.scale(l.headEllipsoid.radii, r.head)},
		"headJoint": V.scale(J.Head, CM), "headTop": V.scale(J.HeadTop_End, CM),
		"sole": {"ball": _r4(sole.ball * CM if sole.has("ball") else ball), "tip": _r4(sole.tip * CM if sole.has("tip") else tip), "heel": [_r4(4.5 * _mean(func(s: String) -> float: return r.foot[s])), 0.5]},
		"scale": _proportions(ref, J, r)}
