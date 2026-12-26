extends RefCounted
## Is each finger a finger a hand can make: FINGER_ROM (bent back or curled past its range) and FINGER_SELF (two fingers in each other).
## Ported from CozyClay 3.3.10 src/motion3/qa/finger-checks.js (AGPL-3.0-or-later). A rig without finger joints is not judged.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const V := preload("res://addons/godot_clay/motion3/v64.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const PHALANX := 0.009
const PEN := 0.004
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
## Degrees per joint (MCP, PIP, DIP): [most extension, most flexion].
const ROM := [[-45.0, 100.0], [-5.0, 115.0], [-20.0, 90.0]]

## Signed degrees from a to b about unit axis.
static func _turn(a: Vector3, b: Vector3, axis: Vector3) -> float:
	var p := M.norm(a - axis * a.dot(axis)); var q := M.norm(b - axis * b.dot(axis))
	return rad_to_deg(atan2(p.cross(q).dot(axis), p.dot(q)))

## The flexion (degrees) of joints 1..3 of finger f of a hand on pose s; empty when the rig lacks it.
static func finger_flexion(sk: Sk, s: Sk.State, side: String, f: String) -> PackedFloat64Array:
	var j := [1, 2, 3, 4].map(func(i: int) -> int: return sk.at("%sHand%s%d" % [side, f, i])); var out := PackedFloat64Array()
	if j.has(-1): return out
	var ax := L.palm_axes(sk, s, side); var knuckle := ax.y * (-1.0 if side == "Left" else 1.0); var prev := ax.x
	for i in 3: var bone := M.norm(s.P[j[i + 1]] - s.P[j[i]]); out.append(_turn(prev, bone, knuckle)); prev = bone
	return out

static func _hand_issues(sk: Sk, s: Sk.State, side: String, frame: int, push: Callable) -> void:
	for f: String in FINGERS:
		var flex := finger_flexion(sk, s, side, f)
		if flex.is_empty(): return
		for i in 3:
			var bone := "%sHand%s%d" % [side, f, i + 1]
			if flex[i] < ROM[i][0]: push.call("FINGER_ROM", bone + " bent back", frame, -flex[i], -ROM[i][0])
			elif flex[i] > ROM[i][1]: push.call("FINGER_ROM", bone + " curled past range", frame, flex[i], ROM[i][1])
	var k := sk.rig_scale("hand"); var touch := 2.0 * PHALANX * k; var pen := PEN * k
	var at := FINGERS.map(func(f: String) -> Array: return [1, 2, 3, 4].map(func(i: int) -> Vector3: return s.P[sk.index["%sHand%s%d" % [side, f, i]]]))
	for i in 4: for j in range(i + 1, 4):
		var worst := pen; var who := []
		for a in 3: for b in 3:
			var p: Vector3 = at[i][a]; var q: Vector3 = at[j][b]
			if (p - q).length() > touch - worst + 0.12 * k: continue
			var overlap := touch - V.seg_seg(V.of(p), V.of(at[i][a + 1]), V.of(q), V.of(at[j][b + 1]))
			if overlap > worst: worst = overlap; who = [a + 1, b + 1]
		if who.size(): push.call("FINGER_SELF", "%sHand%s%d into %sHand%s%d" % [side, FINGERS[i], who[0], side, FINGERS[j], who[1]], frame, worst, pen)

static func finger_checks(m: Motion) -> Array:
	var issues := []; var push := Sev.pusher(issues)
	for f in m.frames.size(): for side: String in ["Left", "Right"]: if m.sk.index.has(side + "Hand"): _hand_issues(m.sk, m.frames[f].s, side, f, push)
	return issues

static func rom_hint(x: X, g: Dictionary) -> Dictionary: return _hint(x, g, "a joint is past what a finger does (%s); keep the preset weights summing to at most 1 and do not turn a phalanx past its curl")
static func self_hint(x: X, g: Dictionary) -> Dictionary: return _hint(x, g, "two fingers lie in each other (%s); give them one preset so they curl side by side")
static func _hint(x: X, g: Dictionary, say: String) -> Dictionary:
	var ch := "fingers_l" if g.subject.begins_with("Left") else "fingers_r"; return {"cause": x.cause(ch, g.worstFrame), "hint": "%s: %s" % [ch, say % g.subject]}
