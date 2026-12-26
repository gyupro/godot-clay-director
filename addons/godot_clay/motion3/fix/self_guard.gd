extends RefCounted
## What one move of the self repair must not do to its arm around the frames it moved, read as QA reads it: add or harden a POP of the
## elbow or wrist, or add a FLIP of the elbow's bend plane. And the hand keys the repair is weighed against.
## Ported from CozyClay 3.3.10 src/motion3/fix/self-guard.js (AGPL-3.0-or-later). lo..hi are indexes of m.frames.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Pose := preload("res://addons/godot_clay/motion3/compiler/pose.gd")
const Body := preload("res://addons/godot_clay/motion3/body.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Hits := preload("res://addons/godot_clay/motion3/fix/self_hits.gd")
const FLIP_BEND := 20.0
const POP_REACH := 3
const LOOK := 8
const POP_EPS := 1e-7             # what 32-bit positions read apart where the original's are equal
const FLIP_EPS := 1e-3

static var _written := RegEx.create_from_string("^keys\\[\\d+\\]$")

## QA's acceleration of joint b over lo..hi and POP_REACH frames either side: {a, A}.
static func _kin(m: Motion, b: int, lo: int, hi: int) -> Dictionary:
	var n := m.frames.size(); var a := PackedFloat64Array(); var acc := PackedVector3Array(); a.resize(n); acc.resize(n)
	for f in range(maxi(2, lo - POP_REACH), mini(n - 1, hi + POP_REACH) + 1):
		var x: Vector3 = m.frames[f - 1].s.P[b]; acc[f] = (m.frames[f].s.P[b] - x) - (x - m.frames[f - 2].s.P[b]); a[f] = acc[f].length()
	return {"a": a, "A": acc}

## Side k over lo..hi: pops [elbow, wrist] per index (0: none), turns: the bend plane's turn, deg a frame from the last bent frame.
static func arm_motion(m: Motion, k: String, lo: int, hi: int) -> Dictionary:
	var n := m.frames.size(); var side: String = Pose.SIDES[k]; var x := m.sk.index; var s: int = x[side + "Arm"]; var e: int = x[side + "ForeArm"]; var w: int = x[side + "Hand"]; var turns := PackedFloat64Array(); turns.resize(n); lo = maxi(0, lo); hi = mini(n - 1, hi)
	var pops := [e, w].map(func(b: int) -> PackedFloat64Array:
		var kin := _kin(m, b, lo, hi); var p := PackedFloat64Array(); p.resize(n)
		for f in range(maxi(2, lo), hi + 1): if Style.is_pop(kin, f, Checks.LIMITS.accLimb): p[f] = kin.a[f]
		return p)
	var prev := Vector3.ZERO; var at := -1; var bent := sin(deg_to_rad(FLIP_BEND))
	for f in range(maxi(0, lo - LOOK), hi + 1):
		var p: PackedVector3Array = m.frames[f].s.P; var up := p[e] - p[s]; var down := p[w] - p[e]; var nv := up.cross(down)
		if nv.length() < bent * up.length() * down.length(): continue
		var u := M.norm(nv)
		if at >= 0 and f >= lo: turns[f] = M.angle(u, prev) / (f - at)
		prev = u; at = f
	return {"pops": pops, "turns": turns, "lo": lo, "hi": hi}

## Each joint's hardest pop outside lo..hi in arm_motion `whole`.
static func pops_outside(whole: Dictionary, lo: int, hi: int) -> Array:
	return whole.pops.map(func(p: PackedFloat64Array) -> float:
		var most := 0.0
		for f in p.size(): if (f < lo or f > hi) and p[f] > most: most = p[f]
		return most)

## Why the arm moves worse in `next` than in `prev` over the same frames, or "". rest: pops_outside those frames.
static func move_worse(prev: Dictionary, next: Dictionary, rest: Array) -> String:
	for j in 2:
		var n := [0, 0]; var most := [rest[j], rest[j]]
		for f in range(next.lo, next.hi + 1): for i in 2: var v: float = [prev, next][i].pops[j][f]; if v > 0: n[i] += 1; most[i] = maxf(most[i], v)
		if n[1] > n[0] or most[1] > most[0] + POP_EPS: return "a pop"
	for f in range(next.lo, next.hi + 1): if next.turns[f] > Checks.LIMITS.flip and next.turns[f] > prev.turns[f] + FLIP_EPS: return "a flip"
	return ""

## The keys the author wrote that set a free IK hand to a target outside the skin: [{j, k, t, b, d0: how far the wrist is from it now}].
static func keyed_hands(m: Motion, body: Body.Body) -> Array:
	var list := []
	for key: Dictionary in m.keys:
		var src: Variant = key.get("src")
		if (src != null and _written.search(str(src)) == null) or key.get("fill"): continue
		for k: String in ["r", "l"]:
			var at: float = key.f - m.f0; var j := int(at); var ch := "hand_" + k; var b: int = m.sk.index[Pose.SIDES[k] + "Hand"]
			if at != floorf(at) or j < 0 or j >= m.frames.size() or not key.get("set", {}).has(ch): continue
			var fr: Dictionary = m.frames[j]; var t: Variant = fr.c.get(ch)
			if not t is Vector3 or fr.c.get("armw_" + k, 0.0) < 0.5 or Hits.hand_hold(m.spec, fr, m.f0 + j, k, Hits.clasp_at(m, j)).hold != "": continue
			if Body.body_distance(body, fr.s, t, body.skip[b]).x >= 0 and not list.any(func(x: Dictionary) -> bool: return x.j == j and x.k == k): list.append({"j": j, "k": k, "t": t, "b": b, "d0": (fr.s.P[b] - t).length()})
	return list

## How far each keyed hand on a..b is from its key now, m.
static func key_off(m: Motion, keyed: Array, a: int, b: int) -> Array:
	return keyed.filter(func(x: Dictionary) -> bool: return x.j >= a and x.j <= b).map(func(x: Dictionary) -> Dictionary: return x.merged({"d": (m.frames[x.j].s.P[x.b] - x.t).length()}))
