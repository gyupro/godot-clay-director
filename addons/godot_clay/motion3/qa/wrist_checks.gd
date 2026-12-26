extends RefCounted
## WRIST: a holding wrist past its anatomical limit is broken whatever the motion is for. A keyed carry is read before its clamp.
## Ported from CozyClay 3.3.10 src/motion3/qa/wrist-checks.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const AO := preload("res://addons/godot_clay/motion3/compiler/arm_orient.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Obs := preload("res://addons/godot_clay/motion3/qa/wrist_obs.gd")
const X := preload("res://addons/godot_clay/motion3/qa/hint_context.gd")
const AT := 0.5
const HELD := 0.5
const WORDS := {"flex": ["flex", "extension"], "dev": ["radial deviation", "ulnar deviation"], "twist": ["twist", "twist"]}

static func wrist_issues(m: Motion) -> Array:
	var issues := []
	for k: String in ["l", "r"]: for i in m.frames.size():
		if not Obs.holding(m, k, i): continue
		var diag: Dictionary = m.frames[i].diag; var need: Dictionary = diag["hold_" + k] if Obs.weight_in(diag, "hold_" + k) > HELD else Obs.shown_need(m.sk, m.frames[i].s, k); var axis := ""; var past := -INF
		for n: String in Obs.AXES:
			var v: float = need[n]; var p: float = v - AO.WRIST_LIMITS[n][1] if v >= 0 else AO.WRIST_LIMITS[n][0] - v
			if p > past: past = p; axis = n
		if past <= AT: continue
		var v: float = need[axis]; var limit := absf(AO.WRIST_LIMITS[axis][1 if v >= 0 else 0])
		issues.append({"kind": "WRIST", "msg": "hand_%s %s %ddeg (limit %d)" % [k, WORDS[axis][0 if v >= 0 else 1], JS.round_i(absf(v)), JS.round_i(limit)], "frame": i, "value": JS.round_to(absf(v), 2), "limit": limit})
	return issues

## What bends the wrist: the self repair's elbow turn, or where the body stands (repair tries leans of the upper body).
static func wrist_hint(x: X, g: Dictionary) -> Variant:
	var k: String = g.subject.substr(5, 1); var f: int = g.worstFrame
	if not g.subject.begins_with("hand_") or not k in ["l", "r"]: return null
	var where := "at f%d%s" % [f, " (f%d-f%d, %d frames)" % [g.first, g.last, g.count] if g.count > 1 else ""]; var turn := JS.round_i(x.m.swivel[k].get(f, 0.0)); var held := ""
	if absi(turn) >= 1: return {"cause": "fix.self elbow turn %ddeg at f%d" % [turn, f], "hint": "%s %s: fix.self turned the elbow %d deg to keep the arm out of the body and the hand kept its turn, so the wrist took it; key elbow_%s (the elbow pole) or the hand's target so the arm clears the body without the turn" % [g.subject, where, turn, k]}
	if Obs.weight_in(x.fr(f).diag, "hold_" + k) > HELD: for id: String in x.objects(): if x.hand_of(x.objects()[id].get("prop")) == k: held = id; break
	var lean: float = x.fr(f).c.get("spine_pitch", 0.0)
	return {"cause": "objects.%s.keys near f%d" % [held, f] if held != "" else x.cause("armw_" + k, f), "hint": "%s %s: the arm cannot turn the hand that far from where the body stands; lean the upper body over the hand (spine_pitch %d at f%d: try %d) or bring the body to it (root), %s; repair: { rounds } tries leans of 10-30 deg here and keeps one that helps"
		% [g.subject, where, JS.round_i(lean), f, JS.round_i(lean + 20.0), "or key %s so the hand need not bend that far (its aim or pos)" % held if held != "" else "or move what the hand reaches"]}
