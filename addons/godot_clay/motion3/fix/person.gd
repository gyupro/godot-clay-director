extends RefCounted
## An arm inside another character (scene.people) moves its wrist target out by the depth and a margin, eased, back the side the hand
## came from: a normal against that side, or against the last frame's, is replaced by the last one, so a hand past their axis is pulled
## back the way it came. No depth limit; an intended touch (checks.allow on person:<id>) may go that deep.
## Ported from CozyClay 3.3.10 src/motion3/fix/person.js (AGPL-3.0-or-later).

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const People := preload("res://addons/godot_clay/motion3/qa/people_checks.gd")
const Ease := preload("res://addons/godot_clay/motion3/fix/ease.gd")
const Push := preload("res://addons/godot_clay/motion3/fix/push.gd")
const EASE := 4
const MARGIN := 0.004
const PASSES := 6

## The closest points of p-q (sampled as geometry.gd seg_dist does) and c-d: [a, b, distance].
static func _closest(p: Vector3, q: Vector3, c: Vector3, d: Vector3) -> Array:
	var d2 := d - c; var dd := d2.dot(d2); var best := [p, c, INF]
	for a in G.seg_points(p, q):
		var b := c + d2 * (0.0 if dd < 1e-12 else clampf((a - c).dot(d2) / dd, 0.0, 1.0)); var l := (a - b).length()
		if l < best[2]: best = [a, b, l]
	return best

## The escape per frame of side k (Vector3 or null), summed over the people.
static func _needs(m: Motion, k: String, people: Array, least: float, allow: Variant, stats: Dictionary) -> Array:
	var out := []; var prev := {}; var arm := G.capsules_for(m.sk).filter(func(c: Array) -> bool: return c[0] in ["uarm_" + k, "farm_" + k, "hand_" + k])
	for i in m.frames.size():
		var s: Sk.State = m.frames[i].s; var sum: Variant = null; var mine := s.P[m.sk.index.Hips]
		for id: String in people:
			var p: Dictionary = m.scene.people[id]; var theirs := People.person_capsules(p, i + m.f0); var hips := Vector3.ZERO
			for t: Array in theirs: if t[0] == "hips": hips = t[1]
			if (mine - hips).length() > People.apart_of(p): continue
			var need := -INF; var hit := []
			for c: Array in arm:
				var own: Variant = Checks.allowance(allow, c[0], "person:" + id); var meant: float = own if own != null else 0.0; var lim: float = own if own != null else least
				for t: Array in theirs:
					var h := _closest(s.P[m.sk.index[c[1]]], s.P[m.sk.index[c[2]]], t[1], t[2]); var depth: float = c[3] + t[3] - h[2]
					if depth > lim and depth - meant > need: need = depth - meant; hit = h
			if hit.is_empty(): continue
			var side := Vector3(mine.x - hips.x, 0, mine.z - hips.z); side = side / side.length() if side.length() > 1e-6 else Vector3.ZERO
			var ref: Vector3 = prev.get(id, side); var n: Vector3 = (hit[0] - hit[1]) / hit[2] if hit[2] > 1e-6 else ref
			if n.dot(ref) < 0 or n.dot(side) < 0: n = ref
			prev[id] = n; sum = (sum if sum != null else Vector3.ZERO) + n * (need + MARGIN)
		if sum != null and not m.frames[i].c.get("armw_" + k, 0.0) > 1e-4: stats.skipped += 1; sum = null
		out.append(sum)
	return out

static func person_out(m: Motion) -> Variant:
	var all: Dictionary = m.scene.get("people", {}); var people := all.keys().filter(func(id: String) -> bool: return People.whole(all[id])); people.sort()
	if people.is_empty(): return null
	var checks: Dictionary = m.spec.get("checks", {}); var least: float = Checks.limits_of(checks).allow; var stats := {"skipped": 0}; var hit := {}; var most := 0.0; var passes := 0
	for p in PASSES:
		stats.skipped = 0; var touched := {}
		for k: String in ["l", "r"]: most = maxf(most, Push.add_eased(m, k, _needs(m, k, people, least, checks.get("allow"), stats), EASE, hit, touched))
		if touched.is_empty(): break
		passes += 1; Compile.solve(m, touched.keys())
	if hit.is_empty() and stats.skipped == 0: return null
	return {"frames": hit.size(), "max": Ease.round4(most), "passes": passes, "skipped": stats.skipped, "how": "hand pushed out of the other person, back the way it came"}
