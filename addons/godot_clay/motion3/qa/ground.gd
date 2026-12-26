extends RefCounted
## The ground under a foot: the floor (y 0) or the top of a scene obstacle the sole stands on. Every ground measurement reads sole
## heights from here. Ported from CozyClay 3.3.10 src/motion3/qa/ground.js (AGPL-3.0-or-later). i is an index of m.frames.

const Native := preload("res://addons/godot_clay/native/native.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")
const G := preload("res://addons/godot_clay/motion3/qa/geometry.gd")
const SINK := 0.05                # a top up to this far above a sole point is still the ground under it

## The bodies the character can bump into at index i: {id: {pos, R, half, ...}}.
static func objects(m: Motion, i: int) -> Dictionary: return Obj.obstacles_at(m, m.f0 + i)

## The same as [{id, box, c (centre), r (bounding radius)}], those with a body only, once per frame and bake.
static func spheres(m: Motion, i: int) -> Array:
	var objs := objects(m, i)
	if not m.bake.has("spheres"): m.bake.spheres = {}
	var known: Dictionary = m.bake.spheres; var had: Variant = known.get(i)
	if had != null and is_same(had[0], objs): return had[1]
	# a scene in which nothing moves has one record for all frames
	had = known.get("last")
	if had != null and is_same(had[0], objs): known[i] = had; return had[1]
	var out := []
	for id: String in objs:
		var b: Dictionary = objs[id]
		if b.get("half") != null and not b.get("ignore"): out.append({"id": id, "box": b, "c": b.pos + b.R * Vector3(0, b.half.y, 0), "r": (b.half as Vector3).length()})
	known[i] = [objs, out]; known.last = known[i]
	return out

## Those bodies as the compiled part takes them (native/clay_rs/src/touch.rs Bx), seven vectors each.
static func pack(bodies: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for b: Dictionary in bodies: var r: Basis = b.box.R; out.append_array([b.box.pos, r.x, r.y, r.z, b.box.half, b.c, Vector3(b.r, 0, 0)])
	return out
## All of spheres(m, i), packed once.
static func packed(m: Motion, i: int) -> PackedVector3Array:
	var bodies := spheres(m, i); var had: Array = m.bake.spheres[i]
	if had.size() < 3: had.append(pack(bodies))
	return had[2]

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
## Read by many: kept as long as the frame has that pose and those bodies are around it.
static func ground_sole(m: Motion, i: int, side: String) -> Dictionary:
	var s: Sk.State = m.frames[i].s; var bodies := spheres(m, i); var foot := i * 2 + int(side == "Right")
	if not m.bake.has("soles"): m.bake.soles = {}
	var had: Variant = m.bake.soles.get(foot)
	if had != null and had[0] == s and is_same(had[1], bodies): return had[2]
	var sp := G.sole_points(m.sk, s, side); var ground := {"heel": 0.0, "ball": 0.0, "tip": 0.0}; var core := Native.core()
	m.bake.soles[foot] = [s, bodies, sp]
	if bodies.size():
		var got: PackedFloat64Array = core.grounds(PackedVector3Array([sp.heel, sp.ball, sp.tip]), packed(m, i)) if core else PackedFloat64Array([ground_y(m, i, sp.heel), ground_y(m, i, sp.ball), ground_y(m, i, sp.tip)]); var at := 0
		for key: String in ground: ground[key] = got[at]; sp[key].y -= got[at]; at += 1
	sp.ground = ground
	return sp
