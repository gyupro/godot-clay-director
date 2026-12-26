extends "res://tests/stage/lib.gd"
## Ways, what travels on them, copies, things on a bone and effects that move (stage/way.gd, travel.gd, copies.gd, attach.gd) against CozyClay's own.
##   godot --headless --path . -s res://tests/stage/test_travel.gd -- ref=out/stage/travel.json      License: AGPL-3.0-or-later (godot_clay).
const Way := preload("res://addons/godot_clay/stage/way.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Copies := preload("res://addons/godot_clay/stage/copies.gd")
const Attach := preload("res://addons/godot_clay/stage/attach.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Cam := preload("res://addons/godot_clay/cam_math.gd")
const Fx := preload("res://addons/godot_clay/look/clay_effects.gd")
const NEAR := 1e-4           # metres

func nothing(d: Dictionary) -> Variant: return null if d.is_empty() else d
func ids(objects: Array) -> Array: return objects.map(func(o: Dictionary) -> String: return o.id)
## Somebody's camera, as the reference has it: a point higher than 1.8 m is out of the picture.
func view(q: Array) -> Variant: return null if q[1] > 1.8 else [q[0] + 0.3 * q[1], q[2]]
func at_frame(way: Dictionary, frame: float, take: Dictionary) -> Variant:
	var s := Way.sample(way, frame, take); return null if s.is_empty() else [s.x, s.y, s.z, s.yaw, s.bank, s.pitch, Way.progress(way, frame, take)]
func run(name: String, a: Array) -> Variant:
	match name:
		"way": return Way.create(a[0])
		"sample": return a[1].map(func(f: float) -> Variant: return at_frame(a[0], f, a[2]))
		"from_stroke": return Way.from_stroke(a[0], int(a[1]), a[2])
		"moved": return Way.moved(a[0], a[1], a[2], a[3])
		"marks": return Way.mark_fractions(a[0])
		"insert_mark": return nothing(Way.insert_mark(a[0], a[1]))
		"lean": return Way.lean(a[0], a[1])
		"point_at": return Way.point_at(a[0], a[1])
		"point_between": return Way.point_between(a[0], a[1], a[2])
		"nearest": return Way.nearest(a[0], view, a[1], a[2])
		"timing": return {"progress": Cam.timing_progress(a[0], a[1]), "cut": Way.insert_cut(a[0], a[1]), "removed": Way.remove_cut(a[0], 0), "dragged": Way.envelope_drag(a[0].envelopes[0], a[2], a[3])}
		"scene_at": return a[1].map(func(f: float) -> Array: return Travel.scene_at(a[0], f, a[2]))
		"matrices": return a[1].map(func(f: float) -> Array: return ids(a[0]).map(func(id: String) -> Array: return Travel.matrix_at(Travel.by_id(a[0]), id, f, a[2])))
		"shown": return a[1].map(func(f: float) -> Array: return ids(a[0]).map(func(id: String) -> Array: return [Travel.shown(id, f, a[2], Travel.by_id(a[0])), Travel.level(id, f, a[2])]))
		"owners": return ids(a[0]).map(func(id: String) -> Variant: return Travel.route_owner(Travel.by_id(a[0]), id).get("id"))
		"carried_point": return Travel.carried_point(Travel.by_id(a[0]), a[1], a[2], a[3], a[4])
		"copies":
			var r := Copies.make(a[0], a[1], a[2]); if r.has("error"): return r
			r.objects = r.objects.slice(a[0].size()); return r
	return "no such call: " + name

## The largest distance between the places two frames give and the largest angle (degrees) between their turns.
func apart(got: Array, want: Array) -> Array:
	var d := M4.decompose(got); var e := M4.decompose(want); var p := Vector3(d[0][0] - e[0][0], d[0][1] - e[0][1], d[0][2] - e[0][2]).length()
	var q := M4.quat_mul(M4.quat_inv(d[1]), e[1]); return [p, rad_to_deg(2.0 * atan2(sqrt(q[0] ** 2 + q[1] ** 2 + q[2] ** 2), absf(q[3])))]
func beside(group: String, what: String, got: Transform3D, want: Array) -> void:
	var d := apart(M4.from_transform(got), want); var row: Dictionary = worst.get_or_add(group, {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}); row.n += 1; row.p = maxf(row.p, d[0]); row.r = maxf(row.r, d[1])
	if d[0] > NEAR or d[1] > 0.01: row.bad.append("%s: %.6f m, %.4f degrees apart" % [what, d[0], d[1]])

func _initialize() -> void:
	var ref := reference()
	for name: String in ref.calls: for i in ref.calls[name].size(): var c: Array = ref.calls[name][i]; var got: Variant = run(name, c[0]); check(name, "#%d %s: " % [i, JS.json(c[0]).left(200)], same_half(got, c[1]) if name == "scene_at" else got, c[1], 1e-7 if name in ["scene_at", "matrices", "sample"] else 1e-9)
	for w: Dictionary in ref.attach:
		w.take.rot = PackedFloat32Array(w.take.rot); w.take.hips = PackedFloat32Array(w.take.hips)
		for row: Dictionary in w.rows:
			beside("a bone at the frame shown", "%s" % row.bone, Attach.at(w.take, row.bone, w.now), row.live)
			for i in w.frames.size(): beside("a bone at another frame", "%s at %d" % [row.bone, w.frames[i]], Attach.at(w.take, row.bone, w.frames[i]), row.root[i] if row.bone == null else row.at[i])
		for t: Array in w.turnOver: check("a thing put on a bone", "%s: " % t[0], Attach.placement(w.world, M4.from_transform(Attach.at(w.take, t[0], w.now))), t[1], 2e-3, false)
		check("a thing taken off a bone", "", Attach.placement(w.world), w.off, 1e-9, false)
	for e: Dictionary in ref.effects:
		var got := Fx.evaluate(e.records, e.frame, 24.0, Attach.emitters(e.records, e.take, {"a": {"take": ref.attach[e.who].take}}, e.frame)); var index: Array = got.emitters; var what := "%s at %d" % [ref.attach[e.who].take.rig, e.frame]
		check("effects: how many", what, [got.particle_count, got.segment_count], [e.particles.size(), e.ribbons.size()])
		for id: String in e.emitters: check("effects: where they come out", what + " " + id, got.stats[id].emitter, e.emitters[id], NEAR)
		if got.particle_count != e.particles.size() or got.segment_count != e.ribbons.size(): continue
		for i in e.particles.size(): var o: int = i * Fx.PSTRIDE; var p: PackedFloat64Array = got.particles; check("effects: particles", "%s, %d of %s" % [what, i, index[e.particles[i][5]]], [p[o], p[o + 1], p[o + 2], p[o + 3], p[o + 10]], e.particles[i].slice(0, 5), NEAR)
		for i in e.ribbons.size(): var o: int = i * Fx.SSTRIDE; check("effects: ribbons", "%s, %d" % [what, i], Array(got.segments.slice(o, o + 14)), e.ribbons[i].slice(0, 14), NEAR)
	finish("travel")
