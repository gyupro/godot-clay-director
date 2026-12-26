extends RefCounted
## The ground under a foot: the floor (y 0) or the top of a scene obstacle the sole stands on. Every ground measurement reads sole
## heights from here. Ported from CozyClay 3.3.10 src/motion3/qa/ground.js (AGPL-3.0-or-later). i is an index of m.frames.

const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const SINK := 0.05                # a top up to this far above a sole point is still the ground under it

## The bodies the character can bump into at index i: {id: {pos, R, half, ...}}.
static func objects(m: Motion, i: int) -> Dictionary: return Obj.obstacles_at(m, m.f0 + i)

## The same as [{id, box, c (centre), r (bounding radius)}], those with a body only, once per frame and bake.
static func spheres(m: Motion, i: int) -> Array:
	var objs := objects(m, i); var known: Dictionary = m.bake.get_or_add("spheres", {}); var had: Variant = known.get(i)
	if had != null and is_same(had[0], objs): return had[1]
	var out := []
	for id: String in objs:
		var b: Dictionary = objs[id]
		if b.get("half") != null and not b.get("ignore"): out.append({"id": id, "box": b, "c": b.pos + b.R * Vector3(0, b.half.y, 0), "r": (b.half as Vector3).length()})
	known[i] = [objs, out]
	return out

## Height of the box's top on the vertical line through p, or NAN when the line misses it.
static func _top_over(b: Dictionary, p: Vector3) -> float:
	if Vector2(p.x - b.c.x, p.z - b.c.z).length() > b.r: return NAN
	var r: Basis = b.box.R; var q: Vector3 = (p - b.c) * r; var half: Vector3 = b.box.half; var lo := -INF; var hi := INF; var up := Vector3(r.x.y, r.y.y, r.z.y)
	for k in 3:
		var d := up[k]; var h := half[k]
		# along a face the line misses the slab or crosses it nowhere (32 bits leave about 1e-8 of a zero slope)
		if absf(d) < 1e-7:
			if absf(q[k]) > h: return NAN
			continue
		var t1 := (-h - q[k]) / d; var t2 := (h - q[k]) / d; lo = maxf(lo, minf(t1, t2)); hi = minf(hi, maxf(t1, t2))
	return p.y + hi if lo <= hi else NAN

## World height of the ground under p at index i.
static func ground_y(m: Motion, i: int, p: Vector3) -> float:
	var g := 0.0
	for b: Dictionary in spheres(m, i): var top := _top_over(b, p); if top <= p.y + SINK and top > g: g = top
	return g

## sole_points with y the height above the ground under each point, and ground {heel, ball, tip}: the heights they were measured from.
static func ground_sole(m: Motion, i: int, side: String) -> Dictionary:
	var sp := G.sole_points(m.sk, m.frames[i].s, side); var ground := {}
	for key: String in ["heel", "ball", "tip"]: ground[key] = ground_y(m, i, sp[key]); sp[key].y -= ground[key]
	sp.ground = ground
	return sp
