extends RefCounted
## Shallow penetration push-out (spec.fix.penetration = the depth in metres past the allowance): a hand or forearm in a scene box moves
## its wrist target out along the box normal, eased over neighbouring frames. Deeper hits stay for QA; an arm on FK cannot be pushed.
## Ported from CozyClay 3.3.10 src/motion3/fix/push.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const Ground := preload("res://addons/godot_clay/motion3/qa/ground.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const EASE := 4
const MARGIN := 0.002
const PASSES := 3

## The needed exit per frame of side k (Vector3 or null), summed over the boxes.
static func _needs(m: Motion, k: String, max_depth: float, allow: Variant, stats: Dictionary) -> Array:
	var out := []; var arm := G.capsules_for(m.sk).filter(func(c: Array) -> bool: return c[0] == "hand_" + k or c[0] == "farm_" + k)
	for i in m.frames.size():
		var s: Sk.State = m.frames[i].s; var sum: Variant = null
		for b: Dictionary in Ground.spheres(m, i):
			var most := -INF; var at := Vector3.ZERO
			for c: Array in arm:
				var own: Variant = Checks.allowance(allow, c[0], b.id); var lim: float = own if own != null else Checks.LIMITS.allow; var near := INF; var where := Vector3.ZERO
				for p in G.seg_points(s.P[m.sk.index[c[1]]], s.P[m.sk.index[c[2]]]): var d := G.sd_box(p, b.box); if d < near: near = d; where = p
				var excess: float = c[3] - near - lim
				if excess <= 0: continue
				if excess > max_depth: stats.deep += 1; continue
				if excess > most: most = excess; at = where
			if most > -INF: sum = (sum if sum != null else Vector3.ZERO) + G.box_normal(at, b.box) * (most + MARGIN)
		if sum != null and not m.frames[i].c.get("armw_" + k, 0.0) > 1e-4: stats.skipped += 1; sum = null
		out.append(sum)
	return out

## Adds the needed exits to m.push, eased: {hit, touched, most} grow with it.
static func add_eased(m: Motion, k: String, v: Array, ease: int, hit: Dictionary, touched: Dictionary) -> float:
	var eased := Ease.spread(v, ease); var most := 0.0
	for i in v.size(): if v[i] != null: hit["%s%d" % [k, i]] = true
	for i in v.size():
		if eased[i] == null: continue
		var f := m.f0 + i; var next: Vector3 = m.push[k].get(f, Vector3.ZERO) + eased[i]; m.push[k][f] = next; most = maxf(most, next.length()); touched[f] = true
	return most

static func push_out(m: Motion, max_depth: float) -> Variant:
	var allow: Variant = m.spec.get("checks", {}).get("allow"); var stats := {"deep": 0, "skipped": 0}; var hit := {}; var most := 0.0
	for p in PASSES:
		stats.deep = 0; stats.skipped = 0; var touched := {}
		for k: String in ["l", "r"]: most = maxf(most, add_eased(m, k, _needs(m, k, max_depth, allow, stats), EASE, hit, touched))
		if touched.is_empty(): break
		Compile.solve(m, touched.keys())
	if hit.is_empty() and stats.skipped == 0: return null
	return {"frames": hit.size(), "max": Ease.round4(most), "skipped": stats.skipped, "tooDeep": stats.deep, "how": "hand pushed out along the box normal"}
