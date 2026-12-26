extends RefCounted
## KEY: an authored key the take never reaches, and a hand the self repair took off its key. TELEPORT: the hips jump in one frame.
## Ported from CozyClay 3.3.10 src/motion3/qa/key-reach.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Ch := preload("res://addons/godot_clay/motion3/compiler/channels.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const KEY_MISS := 0.15
const TELEPORT := 0.3
const RETIME_SLACK := 3
const HAND_PULL := 0.02
const CHANNELS := ["root", "foot_l", "foot_r"]

## Issues for the authored keys of `spec` (no src: fill and skill keys are generated) the take misses, and for hips that jump.
static func key_reach_issues(m: Motion, spec: Dictionary) -> Array:
	var issues := []; var n := m.frames.size(); var hips: int = m.sk.index.Hips
	for k: Dictionary in spec.get("keys", []):
		if k.has("src") or not JS.is_num(k.get("f")) or k.f != floor(k.f) or k.f < m.f0 or k.f - m.f0 >= n: continue
		for ch: String in CHANNELS:
			var want: Variant = k.get("set", {}).get(ch); var d := INF
			if not want is Array or not m.baked.has(ch): continue
			# the flight fixes move the body off its keys on purpose: the key is read before them
			for f in range(maxi(0, int(k.f) - RETIME_SLACK), mini(m.frame_count - 1, int(k.f) + RETIME_SLACK) + 1):
				d = minf(d, (M.v3(want) - Ch.vec_at(m.baked, ch, f) + m.flight_moved.get(ch, {}).get(f, Vector3.ZERO)).length())
			if is_finite(d) and d > KEY_MISS: issues.append(Sev.issue("KEY", "%s %.1f cm off its key at f%d" % [ch, d * 100.0, k.f], int(k.f) - m.f0, d, KEY_MISS))
	for x: Dictionary in m.self_keys:
		var d: float = (m.frames[x.j].s.P[m.sk.index.LeftHand if x.k == "l" else m.sk.index.RightHand] - x.t).length() if x.j < n else 0.0; var now: float = x.get("d1", d)
		if now > x.d0 + HAND_PULL: var i := Sev.issue("KEY", "hand_%s off its key (fix.self)" % x.k, x.j, now - x.d0, HAND_PULL); i.off = d; issues.append(i)
	var step := func(f: int) -> float: return (m.frames[f].s.P[hips] - m.frames[f - 1].s.P[hips]).length() if f >= 1 and f < n else 0.0
	for f in range(1, n):
		var d: float = step.call(f)
		if d > TELEPORT and d > 3.0 * maxf(step.call(f - 1), step.call(f + 1)): issues.append(Sev.issue("TELEPORT", "Hips %.1f m/s in one frame" % (d * m.fps), f, d, TELEPORT))
	return issues

static var _missed := RegEx.create_from_string("^(\\w+) [\\d.]+ cm off its key at f(\\d+)$")

## What to change for a missed key or a hand the self repair took off its key.
static func key_hint(x: X, g: Dictionary) -> Dictionary:
	var hand: String = g.subject.get_slice(" ", 0); var f0 := x.m.f0; var at: int = g.worstFrame + f0; var off := ""
	if g.subject == hand + " off its key (fix.self)":
		for y: Dictionary in x.m.self_keys: if "hand_" + y.k == hand and y.j == g.worstFrame: off = " (the wrist %s cm off it before the repair, %s after)" % [JS.fixed(y.d0 * 100.0, 1), JS.fixed(y.get("d1", y.d0) * 100.0, 1)]; break
		return {"cause": x.cause(hand, at), "hint": "fix.self moved this arm out of the body and with it the hand up to %s cm farther off its keys, most at f%d%s: key the hand where the arm reaches it without going through the body, turn the elbow (%s), or turn fix.self off for the take" % [JS.fixed(g.worst * 100.0, 1), at, off, hand.replace("hand", "elbow")]}
	var hit := _missed.search(g.subject); var ch := hit.get_string(1) if hit != null else "root"; var f := int(hit.get_string(2)) if hit != null else int(g.worstFrame)
	return {"cause": x.cause(ch, f), "hint": "the take never reaches this key: a planted foot held through it (the slide fix) or the limb cannot reach it. Give the move more frames before f%d, move the key nearer the pose before it, or key the foot lifting on its way" % f}

static func teleport_hint(x: X, g: Dictionary) -> Dictionary:
	return {"cause": x.cause("root", g.worstFrame), "hint": "the hips jump in one frame at f%d: two keys around it disagree about the root, or a fill key does; remove or move the key at f%d, or re-fill the gap around it (motion.fill with base and at)" % [g.worstFrame, g.worstFrame]}
