extends RefCounted
## Does an arm look like a person's arm? For every frame: where the elbow is on the circle it can turn on between shoulder and wrist, against
## where a relaxed elbow hangs; how far it folds; how high it is lifted. Not in CozyClay: its arm warnings only advise, this one fails.
## License: AGPL-3.0-or-later (godot_clay).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const TURN := 50.0      # deg the elbow may be turned away from where it hangs
const BENT := 35.0      # a straighter arm has no elbow direction to judge
const FOLD := 112.0     # deg of elbow fold, unless the hand is at the head or the own shoulder
const LIFT := 92.0      # deg of the upper arm from hanging while the elbow is folded more than FOLDED
const FOLDED := 70.0
const MIN := 3          # frames in a row

## {turn, fold, lift, near_head} of side ("Left"/"Right") on joint positions P (rig m) from index `at`.
static func arm(sk: Sk, P: PackedVector3Array, at: int, side: String) -> Dictionary:
	var p := func(j: String) -> Vector3: return P[at + sk.index[j]]
	var up: Vector3 = (p.call("Neck") - p.call("Hips")).normalized(); var l: Vector3 = p.call("LeftArm") - p.call("RightArm"); l = (l - up * l.dot(up)).normalized(); var ahead := l.cross(up).normalized(); var out := l if side == "Left" else -l
	var s: Vector3 = p.call(side + "Arm"); var e: Vector3 = p.call(side + "ForeArm"); var w: Vector3 = p.call(side + "Hand"); var a := (e - s).normalized(); var b := (w - e).normalized(); var axis := (w - s).normalized()
	# a relaxed elbow hangs: down the world, a little out and back; when the hand is up in front it comes forward under it
	var hang := (Vector3.DOWN + out * 0.45 - ahead * 0.35); hang = hang - axis * hang.dot(axis); var is_at := (e - s) - axis * (e - s).dot(axis); var turn := 0.0
	if hang.length() > 0.12 and is_at.length() > 0.02: turn = rad_to_deg(hang.angle_to(is_at)) * smoothstep(0.12, 0.45, hang.length())
	return {"turn": turn, "fold": rad_to_deg(a.angle_to(b)), "lift": rad_to_deg(acos(clampf(-a.dot(up), -1.0, 1.0))), "near": minf((w - p.call("Head")).length(), (w - s).length())}

## What reads wrong on that arm, "" when nothing does.
static func wrong(m: Dictionary) -> String:
	if m.fold > FOLD and m.near > 0.27: return "folded"
	if m.fold > FOLDED and m.lift > LIFT and m.near > 0.27: return "lifted"
	if m.fold > BENT and m.turn > TURN: return "turned out"
	return ""

## Runs of frames that read wrong in a whole take: [{side, what, first, last, worst, m}].
static func check(sk: Sk, P: PackedVector3Array, joints: int) -> Array:
	var out := []; var n := P.size() / joints
	for side: String in ["Left", "Right"]:
		var run := {}
		for f in n + 1:
			var m := arm(sk, P, f * joints, side) if f < n else {}; var w := wrong(m) if f < n else ""
			if w != "" and not run.is_empty() and run.what == w:
				run.last = f
				if m.fold + m.turn + m.lift > run.m.fold + run.m.turn + run.m.lift: run.m = m; run.worst = f
			else:
				if not run.is_empty() and run.last - run.first + 1 >= MIN: out.append(run)
				run = {} if w == "" else {"side": side, "what": w, "first": f, "last": f, "worst": f, "m": m}
	return out

static func line(r: Dictionary) -> String: return "ARM %s %s f%d-%d (worst f%d: folded %d, lifted %d, elbow turned %d deg)" % [r.side.to_lower(), r.what, r.first, r.last, r.worst, roundi(r.m.fold), roundi(r.m.lift), roundi(r.m.turn)]
