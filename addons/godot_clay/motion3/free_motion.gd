extends RefCounted
## Objects nobody holds move by keys and fall. Ported from CozyClay 3.3.10 src/motion3/free-motion.js (AGPL-3.0-or-later).
## m is the motion (compiler/motion.gd): its spec, scene and time map.

const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Motion := preload("res://addons/godot_clay/motion3/compiler/motion.gd")
const Carried := preload("res://addons/godot_clay/motion3/carried.gd")
const Curve3 := preload("res://addons/godot_clay/motion3/object_curve.gd")
const Settle := preload("res://addons/godot_clay/motion3/settle.gd")
const Flight := preload("res://addons/godot_clay/motion3/flight.gd")
const Spring := preload("res://addons/godot_clay/motion3/compiler/spring.gd")
const Own := preload("res://addons/godot_clay/motion3/free_motion.gd")
const G := 9.8
const BOUNCE_MAX := 0.03
const BOUNCE := 0.25
const TOUCH := 0.005                # a support's top may sit this far above the lowest point of what rests on it
const HELD := ["prop", "follow", "pivot", "axis", "channel"]

static func is_free(o: Variant) -> bool: return o is Dictionary and not HELD.any(func(k: String) -> bool: return o.has(k)) and (o.has("keys") or o.has("fall"))
static func _falls_of(o: Dictionary) -> Array: return [] if not o.has("fall") else o.fall if o.fall is Array else [o.fall]
static func rest_of(scene: Dictionary, id: String) -> Variant: return scene.objects[id] if scene.objects.has(id) else scene.groups.get(id)
static func _start(rest: Dictionary) -> Dictionary: return {"pos": rest.pos, "R": rest.R}

static func top_of(box: Dictionary) -> float:
	var y := -INF
	for p in Settle.corners(box): y = maxf(y, p.y)
	return y

## Does the vertical through p cross the footprint of box?
static func under(box: Dictionary, p: Vector3) -> bool:
	var r: Basis = box.R; var h: Vector3 = box.half; var q: Vector3 = (Vector3(p.x, box.pos.y + h.y, p.z) - box.pos) * r
	return absf(q.x) <= h.x and absf(q.z) <= h.z

## Bodies a spec.objects entry moves: they hold nothing up.
static func _movers_in(m: Motion) -> Array:
	var own: Dictionary = m.spec.get("objects", {})
	return m.scene.objects.keys().filter(func(id: String) -> bool: return ([id] + m.scene.objects[id].ancestors).any(func(k: String) -> bool: return Carried.moves_record(own.get(k))))

static func _boxes_at_root(m: Motion, id: String, root: Dictionary) -> Array:
	var rest: Dictionary = rest_of(m.scene, id); var out := []
	for p: String in Obj.parts_of(m.scene, id): var b := Carried.compose(root, Carried.relative(rest, m.scene.objects[p])); b.id = p; b.half = m.scene.objects[p].half; out.append(b)
	return out
const Obj := preload("res://addons/godot_clay/motion3/object_pose.gd")

## What `id` lands on from pose start: {support (a body id or null for the floor), top, h (the drop)}.
static func landing_of(m: Motion, id: String, start: Dictionary, onto: Variant = null) -> Dictionary:
	var boxes := _boxes_at_root(m, id, start)
	if boxes.is_empty(): return {"support": null, "top": 0.0, "h": 0.0}
	var low := INF; var c := Vector3.ZERO; var own := boxes.map(func(b: Dictionary) -> String: return b.id); var movers := _movers_in(m)
	for b: Dictionary in boxes: for p in Settle.corners(b): low = minf(low, p.y); c += p
	c /= boxes.size() * 8.0
	var pool: Array = (Obj.parts_of(m.scene, onto) if onto else m.scene.objects.keys()).filter(func(k: String) -> bool: return not k in own and not k in movers); var best := {}
	# below its centre; else, onto a named object that is not right below, that object's highest top
	for below: bool in [true, false]:
		if best.size() or (not below and not onto): break
		for k: String in pool:
			var box: Dictionary = m.scene.objects[k]; var top := top_of(box)
			if (not below or under(box, c)) and top <= low + TOUCH and (best.is_empty() or top > best.top): best = {"support": k, "top": top}
	if best.is_empty(): best = {"support": null, "top": 0.0}
	best.h = maxf(0.0, low - best.top)
	return best

static func _shape_in(m: Motion, id: String) -> Settle.Shape:
	var mine: Dictionary = m.cache.get_or_add("shapes", {})
	if not mine.has(id): mine[id] = Settle.shape_of(_boxes_at_root(m, id, {"pos": Vector3.ZERO, "R": Basis()}))
	return mine[id]

## One fall: t0, land and end in frames, h, support, top, at(f) and the pose it rests in.
class Plan extends RefCounted:
	var t0: float; var land: float; var end: float; var h: float; var support: Variant; var top: float; var rest: Dictionary; var start: Dictionary; var fps: float
	var air: Settle.Air; var path: Dictionary; var v0: Vector3; var tl: float; var vb: float; var tb: float; var thrown: bool
	func at(f: float) -> Dictionary:
		var t := (f - t0) / fps
		if t <= 0: return start
		if air: return air.at(t) if t <= air.tl else Settle.settled_at(path, t - air.tl)
		var dy := (v0.y * t if thrown else 0.0) - 0.5 * G * t * t if t <= tl else -h + vb * (t - tl) - 0.5 * G * (t - tl) * (t - tl) if t <= tl + tb else -h
		return {"pos": start.pos + Flight.drift(v0, t, tl) + Vector3(0, dy if thrown else minf(0.0, dy), 0), "R": start.R}

## A fall from root pose start at (mapped) frame t0; before is its pose a frame earlier (a release from the hand).
static func _fall_plan(m: Motion, id: String, start: Dictionary, t0: float, fall: Dictionary, before: Variant = null) -> Plan:
	var fps: float = m.spec.get("fps", 30); var v0 := Flight.fall_velocity(fall, start, before, fps); var p := Plan.new(); p.thrown = v0 != Vector3.ZERO; p.v0 = v0; p.t0 = t0; p.start = start; p.fps = fps
	var land_at := func(pose: Dictionary) -> Dictionary: return Own.landing_of(m, id, pose, fall.get("onto"))
	var land: Dictionary = Flight.landing_with(land_at, start, v0, G, m.scene.objects.values().map(top_of)) if p.thrown else land_at.call(start)
	p.h = land.h; p.support = land.support; p.top = land.top; var tumble: Variant = fall.get("tumble")
	var shape: Settle.Shape = null if tumble is bool and tumble == false else _shape_in(m, id)
	if shape:
		var spin := Settle.spin_of(before.R, start.R, fps) if before != null else Vector3.ZERO; var air := Settle.air_path(shape, start, spin, land.top, fps, v0)
		# a spin tips it the way its top moves (spin x up)
		var path := Settle.settle_path(shape, air.at(air.tl), land.top, Settle.TIP * land.h + Settle.spin_energy(shape, spin), Vector3(-spin.z, 0, spin.x))
		if path.steps.size() or spin != Vector3.ZERO or p.thrown:
			p.air = air; p.path = path; p.land = t0 + air.tl * fps; p.end = t0 + (air.tl + path.time) * fps; p.rest = path.rest
			return p
	p.tl = Flight.flight_time(p.h, v0.y, G) if p.thrown else sqrt(2.0 * p.h / G); var e := clampf(fall.get("bounce", BOUNCE), 0.0, 0.6)
	p.vb = minf(e * G * p.tl, sqrt(2.0 * G * BOUNCE_MAX)); p.tb = 2.0 * p.vb / G; p.land = t0 + p.tl * fps; p.end = t0 + (p.tl + p.tb) * fps
	p.rest = {"pos": start.pos + Flight.drift(v0, INF, p.tl) - Vector3(0, p.h, 0), "R": start.R}
	return p

## An entry's falls and key runs in frame order: [{run} | {fall, t}].
static func _events_of(m: Motion, o: Dictionary, from := -INF, to := INF) -> Array:
	# a carry's keys pose it in hand; only its falls are free
	var keys := [] if Carried.is_carried(o) else JS.sorted_by(o.get("keys", []), func(k: Dictionary) -> float: return k.f)
	var falls := _falls_of(o).map(func(fl: Dictionary) -> Dictionary: return {"fall": fl, "t": m.mapped(fl.at)}).filter(func(e: Dictionary) -> bool: return e.t >= from and e.t < to)
	falls = JS.sorted_by(falls, func(e: Dictionary) -> float: return e.t); var events := []; var run := []; var i := 0
	for k: Dictionary in keys:
		while i < falls.size() and falls[i].t < m.mapped(k.f):
			if run.size(): events.append({"run": run}); run = []
			events.append(falls[i]); i += 1
		run.append(k)
	if run.size(): events.append({"run": run})
	return events + falls.slice(i)

## The pose the events give at mapped frame f from `start`, and whether it rests on a landing no key has lifted it from since.
static func _walk_landed(events: Array, f: float, start: Dictionary, plan: Callable, keep := true) -> Dictionary:
	var pose := start; var landed := false
	for e: Dictionary in events:
		if e.has("run"):
			var c: Curve3 = e.curve; var last: float = c.t[-1]
			if f < c.t[0]: break
			if f <= last: return {"pose": c.at(f), "landed": false}
			pose = c.at(last); landed = false
		else:
			if f < e.t: break
			var p: Plan = e.get("plan")
			if p == null:
				p = plan.call(pose, e.fall, e.t)
				if keep: e.plan = p
			if f < p.end: return {"pose": p.at(f), "landed": f >= p.land}
			pose = p.rest; landed = true
	return {"pose": pose, "landed": landed}

## The events of entry o, cached with their key curves until the time map changes.
static func _timeline_of(m: Motion, id: String, o: Dictionary, part: String, from := -INF, to := INF) -> Array:
	var mine: Dictionary = m.cache.get_or_add("timelines", {}); var key := "%s|%s|%s|%s" % [id, part, from, to]; var had: Variant = mine.get(key)
	if had != null and had.map == m.time_map: return had.events
	var rest: Dictionary = rest_of(m.scene, id); var events := _events_of(m, o, from, to)
	for e: Dictionary in events: if e.has("run"): e.curve = Curve3.make({"keys": e.run}, m.mapped, func(_t: float) -> Quaternion: return M.quat_from_mat(rest.R))
	mine[key] = {"map": m.time_map, "events": events}
	return events

static func _planner(m: Motion, id: String) -> Callable: return func(start: Dictionary, fall: Dictionary, t: float) -> Plan: return Own._fall_plan(m, id, start, t, fall)

static func _free_walk(m: Motion, id: String, f: float) -> Dictionary: return _walk_landed(_timeline_of(m, id, m.spec.objects[id], "all"), f, _start(rest_of(m.scene, id)), _planner(m, id))

## World pose of the root of free entry `id` at frame f, or null for an id the scene does not know.
static func free_pose_at(m: Motion, id: String, f: float) -> Variant:
	return null if rest_of(m.scene, id) == null or not m.spec.get("objects", {}).has(id) else _free_walk(m, id, f).pose

## free_pose_at swung by the entry's spring, which stops dead on a landing.
static func free_swung_at(m: Motion, id: String, f: int) -> Variant:
	var pose: Variant = free_pose_at(m, id, f); var o: Dictionary = m.spec.get("objects", {}).get(id, {})
	if pose == null or not o.get("spring"): return pose
	var mine: Dictionary = m.cache.get_or_add("swings", {}); var c: Variant = mine.get(id)
	if c == null or c.map != m.time_map:
		var pts := PackedVector3Array()
		for p: String in Obj.parts_of(m.scene, id): pts.append_array(Settle.corners(m.scene.objects[p]))
		c = {"map": m.time_map, "states": [], "length": Spring.length_of(pts)}; mine[id] = c
	var opts := Spring.options(o.spring, m.spec.get("fps", 30), c.length)
	for k in range(c.states.size(), f + 1):
		var at := _free_walk(m, id, k); var s := Spring.step(c.states[k - 1] if k else Spring.rest(), at.pose.pos, opts)
		if at.landed: s.th = Vector2.ZERO; s.w = Vector2.ZERO
		c.states.append(s)
	return Spring.swung(pose, Spring.swing_of(c.states[f]))

## Where a carry is before its grab: its scene pose, or where a fall before the grab left it.
static func before_grab(m: Motion, id: String, o: Dictionary, f: float, grab: float) -> Variant:
	var rest: Variant = rest_of(m.scene, id)
	if rest == null or _falls_of(o).is_empty(): return null if rest == null else _start(rest)
	return _walk_landed(_timeline_of(m, id, o, "before", -INF, grab), f, _start(rest), _planner(m, id)).pose

## Where a carry is after its release through the falls from then on: {pose, landed}, or null without one.
static func release_fall(m: Motion, id: String, o: Dictionary, f: float, release: float, release_pose: Dictionary, before_pose: Variant = null) -> Variant:
	var events := _timeline_of(m, id, o, "after", release, INF) if _falls_of(o).size() else []
	# the release pose comes from the solved body, which a rebake changes: these falls are planned afresh
	var plan := func(start: Dictionary, fall: Dictionary, t: float) -> Plan: return Own._fall_plan(m, id, start, t, fall, before_pose if t <= release + 1 else null)
	return _walk_landed(events, f, release_pose, plan, false) if events.size() else null

static func falls_after(m: Motion, o: Dictionary, release: float) -> bool: return _falls_of(o).any(func(fl: Dictionary) -> bool: return m.mapped(fl.at) >= release)

## The falls of a free entry as planned: [{t0, land, end, h, support, top}].
static func fall_plans(m: Motion, id: String) -> Array:
	if not is_free(m.spec.get("objects", {}).get(id)): return []
	free_pose_at(m, id, INF)
	return _timeline_of(m, id, m.spec.objects[id], "all").filter(func(e: Dictionary) -> bool: return e.has("plan")).map(func(e: Dictionary) -> Dictionary: var p: Plan = e.plan; return {"t0": p.t0, "land": p.land, "end": p.end, "h": p.h, "support": p.support, "top": p.top})
