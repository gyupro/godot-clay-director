extends RefCounted
## PERSON: the compiled body against the other people in the scene, capsule against capsule, as "<part> x person:<id>".
## Ported from CozyClay 3.3.10 src/motion3/qa/people-checks.js (AGPL-3.0-or-later).

const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const Sev := preload("res://addons/godot_clay/motion3/qa/severity.gd")
const Checks := preload("res://addons/godot_clay/motion3/qa/checks.gd")
const APART := 2.2                # two bodies whose hips are this far apart cannot touch

static func apart_of(p: Dictionary) -> float: return APART * maxf(1.0, p.get("scale", 1.0))
static func whole(p: Dictionary) -> bool: return G.CAPSULES.all(func(c: Array) -> bool: return c[1] in p.names and c[2] in p.names)

## The person's capsules at timeline frame f, [part, a, b, radius].
static func person_capsules(p: Dictionary, f: int) -> Array:
	var at: int = clampi(f, 0, p.frames - 1) * p.names.size(); var k: float = p.get("scale", 1.0); var pos: PackedFloat64Array = p.P
	var joint := func(name: String) -> Vector3: var i: int = (at + p.names.find(name)) * 3; return Vector3(pos[i], pos[i + 1], pos[i + 2])
	return G.CAPSULES.map(func(c: Array) -> Array: return [c[0], joint.call(c[1]), joint.call(c[2]), c[3] * k])

## Issues over the frame indexes from..to (all by default).
static func people_checks(m: Motion, checks := {}, from := 0, to := -1) -> Array:
	var people: Dictionary = m.scene.get("people", {}); var issues := []; var least: float = Checks.limits_of(checks).allow; var x := m.sk.index
	if people.is_empty(): return issues
	for i in range(from, m.frames.size() if to < 0 else to + 1):
		var s: PackedVector3Array = m.frames[i].s.P
		for id: String in people:
			var p: Dictionary = people[id]
			# a take kept only for its anchors has no body to collide with
			if not whole(p): continue
			var theirs := person_capsules(p, i + m.f0); var hips: Vector3
			for c: Array in theirs: if c[0] == "hips": hips = c[1]
			if (s[x.Hips] - hips).length() > apart_of(p): continue
			for c: Array in G.capsules_for(m.sk):
				var depth := -INF; var a := s[x[c[1]]]; var b := s[x[c[2]]]; var mid := (a + b) * 0.5; var half := (b - a).length() / 2.0; var own: Variant = Checks.allowance(checks.get("allow", []), c[0], "person:" + id); var most: float = own if own != null else least
				for t: Array in theirs:
					# capsules whose bounding spheres are apart by more cannot be the deepest past the limit
					if ((t[1] + t[2]) * 0.5 - mid).length() - half - (t[2] - t[1]).length() / 2.0 > c[3] + t[3] - most: continue
					depth = maxf(depth, c[3] + t[3] - G.seg_dist(a, b, t[1], t[2]))
				if depth > most: issues.append(Sev.issue("PERSON", "%s x person:%s" % [c[0], id], i, depth, most))
	return issues
