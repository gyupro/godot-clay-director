extends "res://tests/export/lib.gd"
## Moves between keys, follow and rail cameras, bodies held in the picture and the cameras of whole films against CozyClay 3.3.10 (ref_camera.mjs).
## License: AGPL-3.0-or-later (godot_clay).
const Move := preload("res://addons/godot_clay/shots/move.gd")
const Follow := preload("res://addons/godot_clay/shots/follow.gd")
const Hold := preload("res://addons/godot_clay/shots/hold_body.gd")
const Direction := preload("res://addons/godot_clay/shots/direction.gd")
const Sample := preload("res://addons/godot_clay/shots/sample.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
var far := {}

## Two views of a camera: places in m and angles in radians, an angle also the other way round.
func views(group: String, what: String, got: Variant, want: Variant, tol_m: float, tol_rad: float) -> void:
	var w: Dictionary = worst.get_or_add(group, {"n": 0, "p": 0.0, "r": 0.0, "v": 0.0, "bad": []}); w.n += 1; var bad := ""
	if got == null or want == null: bad = "" if got == null and want == null else "got %s want %s" % [got, want]
	elif not got.has_all(want.keys()) or got.size() != want.size(): bad = "keys %s want %s" % [got.keys(), want.keys()]
	else:
		for k: String in want:
			var d := 0.0; var most := tol_m
			if k == "pos": for c: String in want.pos: d = maxf(d, absf(got.pos[c] - want.pos[c]))
			elif k in ["yaw", "pitch"]: d = absf(wrapf(got[k] - want[k], -PI, PI)); most = tol_rad
			elif want[k] is String: d = 0.0 if got[k] == want[k] else INF
			else: d = absf(got[k] - want[k]); most = maxf(tol_m, 1e-9 * absf(want[k]))
			w["p" if k == "pos" else "r" if k in ["yaw", "pitch"] else "v"] = maxf(w["p" if k == "pos" else "r" if k in ["yaw", "pitch"] else "v"], d)
			if not d <= most and bad == "": bad = "%s off by %s: got %s want %s" % [k, d, got[k], want[k]]
	if bad != "": w.bad.append(what + " " + bad.left(300)); if w.bad.size() > 4: w.bad.pop_back(); w.more = w.get("more", 0) + 1
func tracks(group: String, what: String, got: Array, want: Array, tol_m := 1e-9, tol_rad := 1e-9) -> void:
	if got.size() != want.size(): check(group, what + " length", got.size(), want.size()); return
	for i in want.size(): views(group, "%s frame %d" % [what, i], got[i], want[i], tol_m, tol_rad)

func _initialize() -> void:
	var ref := reference()
	for i in ref.moves.size():
		var r: Dictionary = ref.moves[i]; var who: Variant = (func(f: float) -> Dictionary: return r.way[int(f)]) if r.way != null else r.still
		for k in r.frames.size(): views("move", "%d at %s" % [i, r.frames[k]], Move.at_frame(r.keys, who, r.frames[k], r.film), r.want[k], 1e-9, 1e-7)
	for r: Dictionary in ref.presets: check("preset", str(r.id), Move.preset(r.id, r.who, r.film), r.want, 1e-9, false)
	for i in ref.follows.size(): var r: Dictionary = ref.follows[i]; tracks("follow", "%d" % i, Follow.loose(r.who, r.fps, r.p), r.want)
	for i in ref.rails.size():
		var r: Dictionary = ref.rails[i]; var rail: Variant = Follow.rail(r.points); check("rail", "%d" % i, rail.length if rail != null else null, r.rail); tracks("rail camera", "%d" % i, Follow.on_rail(r.who, r.fps, rail, r.p), r.want)
		if rail != null: for k in 4: check("rail", "%d.%d" % [i, k], Follow.rail_point(rail, rail.length * (k * 0.4 - 0.1)), r.on[k])
	for i in ref.stiff.size():          # ours alone: the original runs away here
		var r: Dictionary = ref.stiff[i]; var high := 0.0; var off := 0.0
		for c: Dictionary in Follow.on_rail(r.who, r.fps, Follow.rail(r.points), r.p): high = maxf(high, absf(c.pos.y))
		var held := Follow.loose(r.who, r.fps, r.p); var far: float = r.p.get("distance", 3.0)
		for f in held.size(): high = maxf(high, absf(held[f].pos.y)); off = maxf(off, absf(Vector2(held[f].pos.x - r.who[f].x, held[f].pos.z - r.who[f].z).length() - far))
		seen("quick answers stay near", "p", maxf(maxf(0.0, high - 6.0), off), 1e-4, "%d" % i)
	for r: Dictionary in ref.cranes: var h := Follow.crane_height(r.crane, r.t); check("crane", str(r.crane), null if is_nan(h) else h, r.want)
	for r: Dictionary in ref.hands: check("by hand", str(r.pos), Follow.from_camera(r.pos, r.pitch, r.who, r.high, r.way), r.want)
	for i in ref.strokes.size(): var r: Dictionary = ref.strokes[i]; check("line", "%d" % i, Follow.simplify(r.pts, r.off if r.off != null else 0.12), r.want)
	for i in ref.bends.size(): var r: Dictionary = ref.bends[i]; check("bend", "%d" % i, Follow.bend(r.pts, r.base, r.marks, int(r.index), int(r.most) if r.most != null else 1 << 30), r.want)
	for i in ref.holds.size(): var r: Dictionary = ref.holds[i]; tracks("body held", "%d" % i, Hold.hold(r.track, r.bodies, r.o), r.want, 1e-7, 1e-7)
	for r: Dictionary in ref.loose: check("frame", str(r.f), Sample.at(r.scene, r.s, r.f), r.want, 1e-9, false)
	for i in ref.stops.size(): var r: Dictionary = ref.stops[i]; check("halts", "%d" % i, Direction.key_stops(r.keys), r.want); letters("halts", "%d said" % i, Rec.json(Direction.key_warnings({"id": "shot-1", "cameraKeys": r.keys})), r.said)
	for t: Dictionary in ref.takes: t.rot = PackedFloat32Array(t.rot); t.hips = PackedFloat32Array(t.hips); t.frameCount = int(t.frameCount)
	for i in ref.films.size(): _film(i, ref.films[i], ref.takes)
	finish("camera")

func _film(i: int, r: Dictionary, takes: Array) -> void:
	var cast: Dictionary = r.cast; var clips: Dictionary = r.clips; var ways: Dictionary = r.carry
	cast["take_of"] = func(c: Dictionary) -> Variant: var v: Variant = clips.get(c.id); return takes[int(v)] if v is float or v is int else v
	cast["carry"] = func(id: String, f: float) -> Variant: return ways[id][int(f)] if ways.has(id) else null
	var scene := Direction.scene(cast, r.film, r.fov); var w := "film %d" % i
	for f in r.track.size(): check("subject", "%s frame %d" % [w, f], scene.cameraAnchorTrack[f], r.track[f], 1e-5)
	for a: Array in r.aims: check("aim", "%s %s at %s" % [w, a[0], a[1]], Direction.aim_point(a[0], a[1], cast), a[2], 1e-5)
	tracks("camera of a film", w, scene.cameraTrack, r.cameras, 1e-4, 1.7e-4)
	for k in r.frames.size():
		var f: float = r.frames[k]; var got := Sample.at(scene, Cuts.at(cast.shots, f), f); var want: Dictionary = r.seen[k]; views("picture", "%s at %s" % [w, f], got.camera, want.camera, 1e-4, 1.7e-4); got.erase("camera"); want.erase("camera"); check("frame", "%s at %s" % [w, f], got, want, 1e-5)
	for k in r.warned.size(): check("halts", "%s shot %d" % [w, k], Direction.key_warnings(cast.shots[k]), r.warned[k])
