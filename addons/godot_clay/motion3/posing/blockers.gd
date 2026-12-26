extends RefCounted
## What stands in a posed body's way, as capsules.gd takes it: the other characters as they stand (a capsule per body part, no fingers) and the things of the
## scene (a box each). And how a dragged hand is kept out of the others: the handle stops on their skin, on the side it came from; they are never pushed.
## Ported from CozyClay 3.3.10 src/motion/collision-blockers.js and contact-project.js (AGPL-3.0-or-later).
##
##   var shapes := Blockers.people({"anna": body_a, "ben": body_b}, "anna") + Blockers.things(records)

const PoseRig := preload("res://addons/godot_clay/motion3/posing/pose_rig.gd")
const Capsules := preload("res://addons/godot_clay/motion3/posing/capsules.gd")

## The other bodies ({id: PoseRig, as they stand now}) but `active` and those in `skip`: ids "char:<id>:<part>". A rig short of a bone is left out.
static func people(bodies: Dictionary, active := "", skip := []) -> Array:
	var out := []
	for id: String in bodies:
		if bodies[id] == null or id == active or id in skip: continue
		for c: Capsules.Capsule in Capsules.build(bodies[id]).get("list", []): if c.hand == "": out.append({"id": "char:%s:%s" % [id, c.id], "kind": "capsule", "a": c.a, "b": c.b, "radius": c.radius})
	return out
## The character a "char:" shape belongs to, "": none.
static func person_of(id: String) -> String: return id.trim_prefix("char:").rsplit(":", true, 1)[0] if id.begins_with("char:") and id.count(":") > 1 else ""

## Scene records (scene.gd: pos or x / y / z, size, rot) as boxes: ids "obj:<id>". Not the hidden ones, what is held (its numbers are the hand's), groups,
## and flat things (the floor has its own rule). A tilted thing blocks as if it stood upright.
static func things(records: Array, skip := []) -> Array:
	var by := {}; var out := []
	for o: Variant in records: if o is Dictionary and o.get("id") is String and o.id != "": by[o.id] = o
	for id: String in by:
		var o: Dictionary = by[id]; var up: Variant = o; var hidden := false; var seen := []; var size: Variant = o.get("size")
		while up != null and not up in seen: hidden = hidden or up.get("hidden") == true; seen.append(up); up = by.get(up.get("parent"))
		if hidden or id in skip or o.get("attach") or not size is Array or size.size() != 3 or not size.all(func(v: Variant) -> bool: return (v is float or v is int) and v > 0) or o.get("renderer") == "empty": continue
		var p: Array = o.pos if o.get("pos") is Array else [o.get("x", 0.0), o.get("y", 0.0), o.get("z", 0.0)]
		out.append({"id": "obj:" + id, "kind": "box", "center": Vector3(p[0], p[1] + size[1] / 2.0, p[2]), "half": Vector3(size[0], size[1], size[2]) / 2.0, "yaw": deg_to_rad(float(o.get("rot", 0.0)))})
	return out

## Keeps a dragged place out of capsules (`people`). probe.call(place) -> the limb's capsules ([Capsules.Capsule]) with its handle there.
class Projector:
	var blockers := []; var allow := Callable()    # allow.call(own part, blocker id) -> m it may go in
	var margin := 0.004; var passes := 4; var most_steps := 32
	var thinnest := 0.005; var depth := 0.0; var reach := 0.0; var on_probe := Vector3.ZERO; var on_blocker := Vector3.ZERO
	func _init(shapes: Array, may := Callable()) -> void:
		blockers = shapes; allow = may
		if shapes.size(): thinnest = maxf(0.005, shapes.map(func(b: Dictionary) -> float: return b.radius).min())

	func deepest(caps: Array) -> bool:
		depth = 0.0
		for c: Capsules.Capsule in caps: for b: Dictionary in blockers:
			var r: float = c.radius + b.radius - (maxf(0.0, allow.call(c.id, b.id)) if allow.is_valid() else 0.0); var n := Capsules.closest(c.a, c.b, b.a, b.b); var d := (n[0] as Vector3).distance_to(n[1])
			if r - d > depth: depth = r - d; reach = r; on_probe = n[0]; on_blocker = n[1]
		return depth > 0.0

	## Along the way from the handle as shown: [place, the clean place before it] of the first touch; place null: none; empty: never clean.
	func _first_touch(target: Vector3, probe: Callable, from: Dictionary) -> Array:
		var steps := mini(most_steps, maxi(1, ceili((from.at as Vector3).distance_to(target) / thinnest))); var was := not deepest(from.capsules); var clean: Vector3 = from.at
		for k in range(1, steps + 1):
			var at := target if k == steps else (from.at as Vector3).lerp(target, float(k) / steps)
			if not deepest(probe.call(at)): was = true; clean = at
			elif was: return [at, clean]
		return [null, clean] if was else []

	## {target, contact, depth (m left inside, 0: clean)}. last: the last clean place of this drag (null: none), the side to stay on. from: {at, capsules} as shown.
	func project(target: Vector3, probe: Callable, last: Variant = null, from := {}) -> Dictionary:
		if blockers.is_empty(): return {"target": target, "contact": false, "depth": 0.0}
		var out := target; var touched := false; var hit := _first_touch(target, probe, from if from.size() else {"at": last, "capsules": probe.call(last)}) if last != null else []
		if hit.size() and hit[0] == null: return {"target": target, "contact": false, "depth": 0.0}
		if hit.size(): out = hit[0]
		var keep: Variant = hit[1] if hit.size() else last
		for i in passes:
			if not deepest(probe.call(out)): return {"target": out, "contact": touched, "depth": 0.0}
			touched = true; var w := on_probe - on_blocker; var dir := w
			if keep != null: var side: Vector3 = keep - on_blocker; if side.length_squared() > 1e-9 and (dir.length_squared() <= 1e-9 or dir.dot(side) < 0.0): dir = side
			dir = Vector3.UP if dir.length_squared() <= 1e-9 else dir.normalized(); var r := reach + margin; var along := w.dot(dir)
			out += dir * (-along + sqrt(maxf(0.0, along * along - (w.length_squared() - r * r))))
		var left := depth if deepest(probe.call(out)) else 0.0
		return {"target": hit[1], "contact": true, "depth": 0.0} if left > 0.0 and hit.size() else {"target": out, "contact": touched, "depth": left}
