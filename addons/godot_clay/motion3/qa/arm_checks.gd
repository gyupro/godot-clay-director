extends RefCounted
## ARM warnings (qa.warnings, never a failure): an elbow that reads awkward while the hand works: over the head, high, or flared out.
## Ported from CozyClay 3.3.10 src/motion3/qa/arm-checks.js (AGPL-3.0-or-later).

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const L := preload("res://addons/godot_clay/motion3/compiler/limbs.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Keys := preload("res://addons/godot_clay/motion3/object_keys.gd")
const Lean := preload("res://addons/godot_clay/motion3/face_lean.gd")
const Obs := preload("res://addons/godot_clay/motion3/qa/wrist_obs.gd")
const HIGH := 105.0
const WING := 75.0
const NEAR := 0.3
const OVERHEAD := 0.1
const MIN := 4
const GAP := 6
const LINES := 2
const WORKS := 0.5
const SIDES := {"l": "Left", "r": "Right"}
const ORDER := {"over the head": 0, "high": 1, "wing": 2}
const WORDS := {"over the head": "upper arm wraps over the head", "high": "elbow over the shoulder", "wing": "elbow flared out to the side"}

static func _chest(sk: Sk) -> int: return sk.at("Spine2") if sk.at("Spine2") >= 0 else sk.index.Hips

## What the arm of side k reads like on frame {s, diag, c}: {kind, deg, held}, or null (not working, or natural).
static func arm_pose(sk: Sk, fr: Dictionary, k: String) -> Variant:
	var held: bool = Obs.weight_in(fr.diag, "hold_" + k) > WORKS and not fr.diag["hold_" + k].get("second")
	if not held and not fr.c.get("armw_" + k, 0.0) > WORKS: return null
	var s: Sk.State = fr.s; var sh := s.P[sk.index[SIDES[k] + "Arm"]]; var e := s.P[sk.index[SIDES[k] + "ForeArm"]]; var w := s.P[sk.index[SIDES[k] + "Hand"]]; var chest := _chest(sk)
	var up := L.carried(sk, s, chest, Vector3.UP); var out := L.carried(sk, s, chest, Vector3.RIGHT) * (1.0 if k == "l" else -1.0); var head := Sk.bone_point(s, sk.index.Head, sk.landmarks.head_centre)
	if (w - head).dot(up) > sk.landmarks.head_radii.y + OVERHEAD: return null
	var v := e - sh; var el := rad_to_deg(acos(clampf(-v.dot(up) / v.length(), -1.0, 1.0))); var flare := rad_to_deg(atan2(v.dot(out), -v.dot(up)))
	if (e - head).dot(up) > 0: return {"kind": "over the head", "deg": el, "held": held}
	if el > HIGH: return {"kind": "high", "deg": el, "held": held}
	var axis := w - s.P[sk.index.Spine]
	return {"kind": "wing", "deg": flare, "held": held} if flare > WING and (axis - up * axis.dot(up)).length() < NEAR else null

## The keyed carry hand k holds and its keys within timeline frames f0..f1, else the one nearest f: {id, picks: [[index, key]]}, or null.
static func _carry_at(m: Motion, k: String, f0: int, f1: int, f: int) -> Variant:
	for id: String in Keys.keyed(m.spec):
		if m.spec.get("props", {}).get(m.spec.objects[id].prop, {}).get("hand") != k: continue
		var keys: Array = (m.hold.entry(m, id) if m.hold != null else m.spec.objects[id]).keys; var within := []; var near := 0
		for i in keys.size():
			var at := m.mapped(keys[i].f)
			if at >= f0 and at <= f1: within.append([i, keys[i]])
			if absf(at - f) < absf(m.mapped(keys[near].f) - f): near = i
		return {"id": id, "picks": within if within.size() else [[near, keys[near]]]}
	return null

static func _r2(v: float) -> String: return JS.num(JS.round_to(v, 2))
static func _listed(id: String, picks: Array) -> String: return ", ".join(PackedStringArray(picks.map(func(p: Array) -> String: return "objects.%s.keys[%d] (f%s)" % [id, p[0], JS.num(p[1].f)])))

## The spec change that fixes run g.
static func _fix_for(m: Motion, g: Dictionary) -> String:
	var sx := 1.0 if g.k == "l" else -1.0; var c: Variant = _carry_at(m, g.k, g.first, g.last, g.worst) if g.held else null; var sk := m.sk
	if c != null:
		var lean: Array = c.picks.filter(func(p: Array) -> bool: return p[1].get("aim") and not p[1].get("lean", -INF) >= Lean.FACE_LEAN)
		if lean.size(): return "give %s lean %s (tips the aim to the hand's side, the elbow stays down)" % [_listed(c.id, lean), JS.num(Lean.FACE_LEAN)]
		var s: Sk.State = m.frames[clampi(g.worst - m.f0, 0, m.frames.size() - 1)].s; var to := s.P[_chest(sk)] - M.v3(c.picks[0][1].pos); var h := Vector2(to.x, to.z).length()
		if h == 0: h = 1.0
		return "move %s pos by [%s, -0.08, %s] (lower, nearer the chest)" % [_listed(c.id, c.picks), _r2(0.05 * to.x / h), _r2(0.05 * to.z / h)]
	var wing: bool = g.kind == "wing"; var pole := [_r2((0.1 if wing else 0.3) * sx), "-1", "0.2" if wing else "0.35" if g.mouth else "-0.2"]
	return "key elbow_%s [%s] from f%d to f%d (down%s%s)" % [g.k, ", ".join(PackedStringArray(pole)), g.first, g.last, " and in" if wing else " and a little out", ", in front of the chest" if g.mouth else ""]

## The worst LINES runs of awkward frames, worst first.
static func arm_warnings(m: Motion) -> Array:
	var runs := []; var sk := m.sk
	for k: String in ["l", "r"]:
		var run: Variant = null
		for i in m.frames.size():
			var fr: Dictionary = m.frames[i]; var a: Variant = arm_pose(sk, fr, k); var f := i + m.f0
			if run != null and (f - run.last > GAP or (a != null and a.held != run.held)):
				if run.n >= MIN: runs.append(run)
				run = null
			if a == null: continue
			var mouth: bool = (fr.s.P[sk.index[SIDES[k] + "Hand"]] - Sk.bone_point(fr.s, sk.index.Head, sk.landmarks.mouth)).length() < 0.25
			if run == null: run = {"k": k, "kind": a.kind, "held": a.held, "first": f, "last": f, "worst": f, "deg": a.deg, "n": 0, "mouth": false}
			run.last = f; run.n += 1; run.mouth = run.mouth or mouth
			if ORDER[a.kind] < ORDER[run.kind] or (a.kind == run.kind and a.deg > run.deg): run.kind = a.kind; run.deg = a.deg; run.worst = f
		if run != null and run.n >= MIN: runs.append(run)
	runs = JS.sorted_by(runs, func(g: Dictionary) -> float: return ORDER[g.kind] * 1e6 - g.n)
	return runs.slice(0, LINES).map(func(g: Dictionary) -> String: return "ARM arm_%s %s f%d-f%d (worst f%d, upper arm %ddeg %s): %s" % [g.k, WORDS[g.kind], g.first, g.last, g.worst, JS.round_i(g.deg), "out" if g.kind == "wing" else "up", _fix_for(m, g)])
