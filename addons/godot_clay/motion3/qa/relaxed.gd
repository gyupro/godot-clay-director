extends RefCounted
## What a spec relaxes in QA, one line each: limits raised past their defaults, declared supports that carry nothing true.
## Ported from CozyClay 3.3.10 src/motion3/qa/relaxed.js (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Floor := preload("res://addons/godot_clay/motion3/qa/floor.gd")
const Support := preload("res://addons/godot_clay/motion3/qa/support.gd")
const Style := preload("res://addons/godot_clay/motion3/qa/style.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const NOT_RELAXED := ["plantH", "self", "speedCore", "speedLimb", "knee", "balance"]
const HIDES := {"allow": "COLLIDE", "groundAllow": "GROUND", "reach": "REACH", "slide": "SLIDE", "accCore": "POP, ACC", "accLimb": "POP, ACC", "flip": "FLIP",
	"headAllow": "FACE", "body": "BODY", "skin": "BODY", "hands": "SELF", "object": "OBJECT", "grab": "GRAB"}
const SKIN_OUT := 0.1             # a capsule's skin lies within this outside its surface
const SUPPORT_TOL := 0.04
const LINES := 5
const LISTED := 4

static func _r3(v: float) -> String: return JS.num(JS.round_to(v, 3))
static func _listed(items: Array) -> String: return ", ".join(PackedStringArray(items.slice(0, LISTED))) + (" (+%d more)" % (items.size() - LISTED) if items.size() > LISTED else "")

static func _limits_line(limits: Dictionary) -> String:
	var up := limits.keys().filter(func(k: String) -> bool: return JS.is_num(limits[k]) and Checks.LIMITS.has(k) and limits[k] > Checks.LIMITS[k] and not k in NOT_RELAXED)
	if up.is_empty(): return ""
	var kinds := []
	for k: String in up: for x: String in HIDES.get(k, k).split(", "): if not x in kinds: kinds.append(x)
	return "checks.limits above the defaults: %s: %s under them go unreported; fix the motion, not the limit" % [", ".join(PackedStringArray(up.map(func(k: String) -> String: return "%s %s (default %s)" % [k, JS.num(limits[k]), JS.num(Checks.LIMITS[k])]))), ", ".join(PackedStringArray(kinds))]

## Per frame whether entry sp's capsule test carries the body, and how near its part's skin comes to the object.
static func _read_support(m: Motion, sp: Dictionary) -> Dictionary:
	var part: String = sp.get("part", "hips"); var tol: float = sp.get("tol", SUPPORT_TOL); var out := {"part": part, "tol": tol, "nearest": INF, "ever": false, "seen": false, "frames": []}
	var hand := part in ["hand_l", "hand_r"]; var keep := func(p: String) -> bool: return p == part or (hand and p == "fingers_" + part.right(1))
	var core := Floor.core_skin(m.sk, Floor.COARSE); var parts := PackedInt32Array(); var sides := PackedInt32Array()
	if core:
		var skin: Array = Floor.body_skin(m.sk, Floor.COARSE)
		for i in skin.size(): if keep.call(skin[i].part): parts.append(i)
		for i in 2: if keep.call(["fingers_l", "fingers_r"][i]): sides.append(i)
	for i in m.frames.size():
		var box: Variant = Ground.objects(m, i).get(sp.object)
		if box == null or box.get("half") == null: continue
		out.seen = true
		var gap := Style.capsule_gap(m, i, part, box); var claimed := gap < tol
		if not claimed and (out.ever or gap > Support.NEAR + SKIN_OUT): continue
		var d := [INF]; var near: bool; var s := m.frames[i].s as Sk.State
		if core: d[0] = core.gap(s.P, s.R, parts, sides, Ground.pack([{"box": box, "c": Vector3.ZERO, "r": 0.0}]), Support.NEAR); near = d[0] < Support.NEAR
		else: near = Floor.visit_skin(m.sk, s, func(_p: String, p: Vector3, r: float) -> bool: d[0] = minf(d[0], G.sd_box(p, box) - r); return d[0] < Support.NEAR, keep)
		out.nearest = minf(out.nearest, d[0]); out.ever = out.ever or near
		if claimed: out.frames.append({"f": i, "near": near, "d": d[0]})
	return out

## Frame indexes as absolute runs, at most 3: "f65-66, f122-137".
static func _span(fs: Array, f0: int) -> String:
	var runs := []
	for f: int in fs:
		if runs.size() and f == runs[-1][1] + 1: runs[-1][1] = f
		else: runs.append([f, f])
	return ", ".join(PackedStringArray(runs.slice(0, 3).map(func(r: Array) -> String: return "f%d" % (r[0] + f0) + ("-%d" % (r[1] + f0) if r[1] > r[0] else "")))) + (", ..." if runs.size() > 3 else "")
static func _nearest(r: Dictionary) -> String: return "not a scene body QA reads" if not r.seen else "nearest %s m" % _r3(r.nearest) if is_finite(r.nearest) else "nearest over %s m" % _r3(Support.NEAR + SKIN_OUT)

static func relaxed_checks(m: Motion, checks := {}) -> Array:
	var lines := []; var first := _limits_line(checks.get("limits", {})); var unknown := []; var never := []; var redundant := []; var carried := {}; var parts := G.CAPSULES.map(func(c: Array) -> String: return c[0]); var supports: Array = checks.get("supports", [])
	var carries := func(f: int) -> bool:
		if not carried.has(f): carried[f] = Support.skin_carries(m, f)
		return carried[f]
	if first != "": lines.append(first)
	for i in supports.size():
		var sp: Dictionary = supports[i]
		if not sp.get("part", "hips") in parts: if not sp.part in unknown: unknown.append(sp.part)
		if not sp.get("part", "hips") in parts: continue
		var r := _read_support(m, sp); var at := "checks.supports[%d] %s on %s" % [i, r.part, sp.object]; var frames := func(list: Array) -> Array: return list.map(func(x: Dictionary) -> int: return x.f)
		var off: Array = r.frames.filter(func(x: Dictionary) -> bool: return not x.near and not carries.call(x.f)) if r.ever else []
		if not r.ever and r.frames.size(): lines.append("%s: %s never comes within %s m of %s (%s), yet tol %s carries %s" % [at, r.part, JS.num(Support.NEAR), sp.object, _nearest(r), JS.num(r.tol), _span(frames.call(r.frames), m.f0)])
		elif not r.ever: never.append("[%d] %s on %s (%s)" % [i, r.part, sp.object, _nearest(r)])
		elif off.size(): lines.append("%s: tol %s alone carries %s, %s up to %s m off %s" % [at, JS.num(r.tol), _span(frames.call(off), m.f0), r.part, _r3(off.map(func(x: Dictionary) -> float: return x.d).max()), sp.object])
		elif r.frames.all(func(x: Dictionary) -> bool: return carries.call(x.f)): redundant.append("[%d] %s" % [i, r.part])
	if unknown.size(): lines.append("checks.supports part %s: no such part (sides: thigh_l, thigh_r, ...; parts: %s): those entries carry nothing" % [_listed(unknown), ", ".join(PackedStringArray(parts.filter(func(p: String) -> bool: return not p.ends_with("_r"))))])
	if never.size(): lines.append("checks.supports %s: never within %s m of it: a support the body does not touch carries nothing true" % [_listed(never), JS.num(Support.NEAR)])
	if redundant.size(): lines.append("checks.supports %s: the skin on the floor or a hand on a body carries it wherever they do: not needed" % _listed(redundant))
	return lines.slice(0, LINES - 1) + ["%d more relaxed checks" % (lines.size() - LINES + 1)] if lines.size() > LINES else lines
