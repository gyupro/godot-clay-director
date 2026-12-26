extends "res://tests/motion3/lib.gd"
## physics_view.gd and physics_frames.gd against CozyClay 3.3.10, over the very takes the original measured (ref_physics.mjs): on every frame the centre of mass,
## its state and margin, the ground the feet hold, the boxes as the take moves them; the flights with their parabola; the paths of what swings on a spring; what
## a cast's takes move. The ground held is compared as an outline: a sole has three points on one line, and the last digits of the original's own numbers decide
## whether the middle one is a corner. Then takes of our own, from the spec on: against the original's readings, and on a body of another size.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const PhysicsView := preload("res://addons/godot_clay/motion3/physics_view.gd")
const Frames := preload("res://addons/godot_clay/motion3/physics_frames.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const POS := 1e-4
var takes := []; var views := []; var took := []

static func vec(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
static func bytes(t: Dictionary) -> Variant: var raw := Marshalls.base64_to_raw(t.d); return raw.to_float32_array() if t.t == "Float32Array" else raw
func same(group: String, a: Variant, b: Variant, what: String) -> void: seen(group, "v", 0.0 if a == b else 1.0, 0.5, "%s: %s, want %s" % [what, a, b])
func path(group: String, got: PackedVector3Array, want: Array, what: String) -> void:
	same(group, got.size(), want.size(), what + " how many points")
	for i in mini(got.size(), want.size()): seen(group, "p", got[i].distance_to(vec(want[i])), POS, "%s %d" % [what, i])

func read(c: Dictionary) -> Dictionary:
	var t: Dictionary = c.take.duplicate(); t.rot = Marshalls.base64_to_raw(t.rot).to_float32_array(); t.hips = Marshalls.base64_to_raw(t.hips).to_float32_array(); t.spec = JS.parse(t.spec); var own := {}
	for id: String in t.objects: own[id] = {}; for k: String in t.objects[id]: own[id][k] = bytes(t.objects[id][k])
	t.objects = own; t.frameCount = int(t.frameCount); return t
## The original's records say size and place in their own words: footprint and height, x y z.
static func records(list: Array) -> Array: return list.map(func(o: Dictionary) -> Dictionary: return o.merged({"size": [o.footprint.width, o.height, o.footprint.depth]}) if o.has("footprint") else o)

func work(i: int) -> void:
	var t0 := Time.get_ticks_msec(); var v: Variant = PhysicsView.view(takes[i], records(JS.parse(refs[i].records))); views[i] = v
	if v != null: PhysicsView.marks(v, 0)
	took[i] = Time.get_ticks_msec() - t0
var refs := []

func compare(c: Dictionary, v: Variant) -> void:
	same("takes", v != null, true, c.name + " has a view"); if v == null: return
	var m: Object = v.motion; var x: Dictionary = m.sk.index; seen("takes", "v", absf(v.limit - c.limit), 1e-9, c.name + " limit"); same("takes", m.frames.size(), c.rows.size(), c.name + " frames")
	for f in c.rows.size():
		var w: Dictionary = c.rows[f]; var com := PhysicsView.com_at(v, f); var at := "%s f%d" % [c.name, f]; same("centre of mass", [com.state, com.frame, com.margin == null], [w.com.state, int(w.com.frame), w.com.margin == null], at)
		seen("centre of mass", "p", com.p.distance_to(vec(w.com.p)), POS, at); seen("centre of mass", "p", absf(com.ground - w.com.ground), POS, at + " ground"); if com.margin != null and w.com.margin != null: seen("centre of mass", "p", absf(com.margin - w.com.margin), POS, at + " margin")
		outline("ground held", PhysicsView.support_at(v, f), w.support, at); for j: Array in [["Head", w.head], ["LeftHand", w.hand]]: seen("joints", "p", (m.frames[f].s.P[x[j[0]]] as Vector3).distance_to(vec(j[1])), POS, "%s %s" % [at, j[0]])
		if w.trails != null: trails(at, PhysicsView.tip_trails(v, f), w.trails)
		if w.boxes == null: continue
		var boxes: Dictionary = m.bake.tracks.kept[f]; same("boxes", boxes.keys().size(), w.boxes.size(), at + " how many")
		for id: String in w.boxes:
			same("boxes", boxes.has(id), true, "%s %s" % [at, id]); if not boxes.has(id): continue
			seen("boxes", "p", boxes[id].pos.distance_to(vec(w.boxes[id].pos)), POS, "%s %s" % [at, id]); for r in 3: for k in 3: seen("boxes", "r", absf(boxes[id].R[k][r] - w.boxes[id].R[r][k]), 1e-4, "%s %s" % [at, id])
	trails(c.name + " short", PhysicsView.tip_trails(v, 12, 5), c.short); same("takes", [-5.0, 3.5, 1e9, NAN].map(func(f: float) -> int: return PhysicsView.com_at(v, f).frame), c.odd.map(func(f: float) -> int: return int(f)), c.name + " frames past the ends")
	var arcs := PhysicsView.air_arcs(v); same("flights", arcs.map(func(a: Dictionary) -> Array: return [a.a, a.b, a.from, a.to, a.float]), c.arcs.map(func(a: Dictionary) -> Array: return [int(a.a), int(a.b), int(a.from), int(a.to), a.float]), c.name)
	for i in mini(arcs.size(), c.arcs.size()): path("flights", arcs[i].path, c.arcs[i].path, c.name + " path"); path("flights", arcs[i].fit, c.arcs[i].fit, c.name + " parabola"); seen("flights", "p", absf(arcs[i].worst - c.arcs[i].worst), POS, c.name + " worst")
## Every corner of either outline lies on the other one.
func outline(group: String, got: PackedVector3Array, want: Array, what: String) -> void:
	var b := PackedVector3Array(want.map(vec)); same(group, got.is_empty(), b.is_empty(), what + " feet down")
	if got.size() and b.size(): for p in got: seen(group, "p", off_line(p, b), POS, what + " a corner of ours")
	if got.size() and b.size(): for p in b: seen(group, "p", off_line(p, got), POS, what + " a corner of the original's")
static func off_line(p: Vector3, line: PackedVector3Array) -> float:
	var best := INF; for i in line.size(): best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, line[i], line[(i + 1) % line.size()])))
	return best
func trails(what: String, got: Array, want: Array) -> void:
	same("trails", got.map(func(t: Dictionary) -> String: return t.id), want.map(func(t: Dictionary) -> String: return t.id), what); for i in mini(got.size(), want.size()): path("trails", got[i].points, want[i].points, "%s %s" % [what, want[i].id])

func _init() -> void:
	var d: Dictionary = load_json(arg("ref")); refs = d.takes; for c: Dictionary in refs: takes.append(read(c))
	views.resize(takes.size()); took.resize(takes.size()); for model: String in ["x-bot-tpose", "y-bot-tpose"]: Frames.Rigs.skeleton_at(model, 1.0)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, takes.size(), threads(), true)); print("[m3 physics] a view made in %d to %d ms, for %d to %d frames" % [took.min(), took.max(), refs.map(func(c: Dictionary) -> int: return c.rows.size()).min(), refs.map(func(c: Dictionary) -> int: return c.rows.size()).max()])
	for i in takes.size(): compare(refs[i], views[i])
	var cast := {}; for i: float in d.cast: cast[str(int(i))] = takes[int(i)]
	cast.none = null; cast.old = {"schema": "cozyclay.take.v2", "objects": {"x": {}}}; var tracks := Frames.object_tracks(cast)
	same("tracks", tracks.keys().map(func(id: String) -> Array: var k: Array = tracks[id].keys(); k.sort(); return [id, tracks[id].characterId, int(tracks[id].frameCount), k]), d.tracks.map(func(t: Array) -> Array: return [t[0], t[1], int(t[2]), t[3]]), "what the cast moves")
	for t: Variant in [null, {}, {"schema": "cozyclay.take.v3", "frameCount": 0}, {"schema": "cozyclay.take.v2", "frameCount": 3}, "take", {"schema": "cozyclay.take.v3", "frameCount": 2, "rig": "no such body"}]: same("takes", PhysicsView.view(t), null, "no view of %s" % [t])
	# ours: takes of our own keep their spec under `source`, and are measured from the scene as a person writes it
	for c: Dictionary in refs.slice(0, 3):
		var move: Dictionary = JS.parse(FileAccess.get_file_as_string("res://demo/moves/%s.json" % c.name)); if c.take.placement.position != [0.0, 0.0, 0.0]: move.placement = c.take.placement
		var r := Motion3.compile({"spec": move.spec, "scene": move.scene, "placement": move.get("placement")}); same("ours", r.get("error", ""), "", c.name); if r.has("error"): continue
		var v: Variant = PhysicsView.view(r.take, move.scene); same("ours", v != null, true, c.name + " has a view"); if v == null: continue
		var states := range(v.motion.frames.size()).map(func(f: int) -> String: return PhysicsView.marks(v, f).com.state); var want: Array = c.rows.map(func(w: Dictionary) -> String: return w.com.state); same("ours", states, want, c.name + " states")
		for f in mini(states.size(), want.size()): seen("ours", "p", PhysicsView.com_at(v, f).p.distance_to(vec(c.rows[f].com.p)), POS, "%s f%d" % [c.name, f])
	var small := {"spec": {"schema": "cozyclay.motion-spec.v1", "label": "stand", "frames": 24, "fps": 24}, "size": 0.7}; var whole := small.merged({"size": 1.0}, true); var h := []
	for q: Dictionary in [small, whole]: var r := Motion3.compile(q); same("ours", r.get("error", ""), "", "size %s" % q.size); var v: Variant = PhysicsView.view(r.get("take"), null); same("ours", v != null, true, "size %s has a view" % q.size); h.append(PhysicsView.com_at(v, 5).p.y if v != null else NAN)
	print("[m3 physics] centre of mass at size 0.7: %.3f m, at 1: %.3f m" % h); same("ours", absf(h[0] / h[1] - 0.7) < 0.03, true, "a body of 0.7 has its centre of mass 0.7 times as high")
	done("m3 physics")
