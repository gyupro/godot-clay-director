extends RefCounted
## What posture.gd says of a take's arms, as hints beside the QA: ours, not CozyClay's, whose QA lets these arms pass. Nothing in the take changes.
## The one with a sure remedy: "armw_*" alone switched between 0 and 1 takes the hand straight through its shoulder and the arm folds up halfway. One key in the
## middle of the switch, with armw_* 1 and the hand in front of the chest, leads it round; the hint names the frame and the point, `key` is ready for spec.keys.
## License: AGPL-3.0-or-later (godot_clay).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Posture := preload("res://addons/godot_clay/motion3/posture.gd")
const OFF := 0.02
const AT := Vector3(0.27, -0.4, 0.6)      # the point from the shoulder, in arm lengths: out, up, ahead

static func _weight(m: Motion, k: String, f: int) -> float: var v: Variant = Ch.channels_at(m.baked, f).get("armw_" + k); return clampf(v, 0.0, 1.0) if v is float or v is int else 0.0

## The key frame of the spec that frame f of the take shows.
static func _spec_frame(m: Motion, f: int) -> int:
	if m.time_map == null: return f
	var best := 0
	for g in m.frame_count: if absf(m.mapped(g) - f) < absf(m.mapped(best) - f): best = g
	return best

## The switch of armw_k that frames a..b lie in, [last frame before, first after], or [] when the weight stands still there.
static func _switch(m: Motion, k: String, a: int, b: int) -> Array:
	var part := func(f: int) -> bool: var w := _weight(m, k, f); return w > OFF and w < 1.0 - OFF
	var f := a
	while f <= b and not part.call(f): f += 1
	if f > b: return []
	var from := f; var to := f
	while from > 0 and part.call(from): from -= 1
	while to < m.frame_count - 1 and part.call(to): to += 1
	return [from, to]

## A point in front of the chest for the hand of `side`, on pose s.
static func _in_front(sk: Sk, s: Sk.State, side: String) -> Vector3:
	var p := func(j: String) -> Vector3: return s.P[sk.index[j]]
	var up: Vector3 = (p.call("Neck") - p.call("Hips")).normalized(); var l: Vector3 = p.call("LeftArm") - p.call("RightArm"); l = (l - up * l.dot(up)).normalized(); var ahead := l.cross(up).normalized()
	var sh: Vector3 = p.call(side + "Arm"); var arm: float = (p.call(side + "ForeArm") - sh).length() + (p.call(side + "Hand") - p.call(side + "ForeArm")).length()
	return sh + ((l if side == "Left" else -l) * AT.x + up * AT.y + ahead * AT.z) * arm

## [{side, what ("folded", "lifted" or "turned out"), from, to, says, hint?, key?}], empty when the arms look like a person's. size: the body's.
static func of(m: Motion, size := 1.0) -> Array:
	var n := m.frames.size(); var joints := m.sk.names.size(); var all := PackedVector3Array(); var out := []
	for f in n: var P: PackedVector3Array = m.frames[f].s.P; for j in joints: all.append(P[j] / size)      # (posture.gd's lengths are a grown body's)
	for r: Dictionary in Posture.check(m.sk, all, joints):
		var k: String = "l" if r.side == "Left" else "r"; var h := {"side": k, "what": r.what, "from": r.first, "to": r.last, "says": Posture.line(r)}; var turn := _switch(m, k, r.first, r.last) if r.what == "folded" and n == m.frame_count else []
		if turn.size():
			var mid: int = (turn[0] + turn[1]) / 2; var at := _in_front(m.sk, m.frames[mid].s, r.side); var f := _spec_frame(m, mid)
			h.key = {"f": f, "set": {"armw_" + k: 1, "hand_" + k: [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]}}
			h.hint = "armw_%s alone changes over f%d-f%d, so the hand goes straight past its shoulder and the arm folds up; lead it round in front of the chest with one key: %s" % [k, turn[0], turn[1], JS.json(h.key)]
		out.append(h)
	return out
