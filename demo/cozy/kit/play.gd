extends RefCounted
## A film as data, and where everybody and everything of it is at a frame. It draws nothing (film.gd does); the words of a film are told in README.md.
## License: AGPL-3.0-or-later (godot_clay). Motions are compiled by motion3, things move as tracks of stage/travel.gd, cameras and cuts are shots/ (its follow and rail cameras) and, for keys
## that go straight and look at somebody, the function _free() below.
const Town := preload("res://demo/cozy/kit/town.gd")
const Sketch := preload("res://demo/cozy/kit/sketch.gd")
const Live := preload("res://addons/godot_clay/cli/live.gd")
const Figure := preload("res://demo/cozy/kit/cube_figure.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs/index.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const Attach := preload("res://addons/godot_clay/stage/attach.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const Light := preload("res://addons/godot_clay/stage/stage_light.gd")
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Move := preload("res://addons/godot_clay/shots/move.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Sample := preload("res://addons/godot_clay/shots/sample.gd")
const Direction := preload("res://addons/godot_clay/shots/direction.gd")
const Document := preload("res://addons/godot_clay/shots/document.gd")
const Rig := preload("res://addons/godot_clay/cam_rig.gd")
const CamMath := preload("res://addons/godot_clay/cam_math.gd")
const HOME := "res://demo/cozy/"
const OUT := "res://out/cc/"
const KNOWN := ["name", "frames", "fps", "size", "look", "light", "lighting", "keyLight", "floor", "theme", "scene", "set", "cast", "move", "levels", "show", "shots", "ref", "shadow_distance", "far", "note", "repair", "exposure"]
const ACTOR := ["figure", "size", "head", "colour", "ink_colour", "joints", "paint", "ink", "eyes", "hands", "wear", "at", "yaw", "spec", "acts", "pose", "poses", "hips", "with", "touch", "solid", "people", "show", "repair", "note", "blend", "floor"]

var name := ""
var film := {}
var frames := 0
var fps := 24.0
var set_of: Town                     # the set and its records
var things := {}                     # {id: record}
var take := {}                       # {frameCount, fps, objects}: every track of the film, as the engine's nodes and lamps read it
var cast := {}                       # {id: {take, place, with, ..}} of those who have a motion
var stage := {}
var said := []                       # what is wrong or worth knowing
var report := []                     # a line for each motion
var _poses := {}
var _shots := []                     # the engine's shots document
var _engine := {}                    # what Sample.at needs, made when a shot of the engine is first asked for

# ------------------------------------------------------------------ reading
## "" or what is wrong. other: words that hold instead of the film's own. The folder holds film.gd (static func film(s) -> Dictionary, s being the set builder) or film.json (the same with the set as rows).
func open(film_name: String, other := {}) -> String:
	name = film_name; var folder := HOME + name + "/"; set_of = Town.new()
	if FileAccess.file_exists(folder + "film.gd"):
		var code: GDScript = load(Live.path(folder + "film.gd")); if code == null or not code.can_instantiate(): return "film.gd of %s does not compile" % name
		var made: Variant = code.new().draw(set_of) if code.get_base_script() == Sketch else code.call("film", set_of); if not made is Dictionary: return "film.gd of %s: film(s) must give a Dictionary" % name
		film = made
	elif FileAccess.file_exists(folder + "film.json"):
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "film.json")); if not read is Dictionary: return "film.json of %s is not JSON" % name
		film = read
	else: return "no film.gd or film.json in %s" % folder
	film = set_of.lit.merged(film, true).merged(other, true)
	for k: String in film: if not k in KNOWN: said.append("film.%s is not a word of a film (%s)" % [k, ", ".join(PackedStringArray(KNOWN))])
	frames = int(film.get("frames", 0)); fps = float(film.get("fps", 24)); if frames < 1: return "film.frames is missing"
	if film.has("scene"):
		var got := SceneFile.read(_path(film.scene)); if got.has("error"): return got.error
		set_of.scene = got.scene; for o: Dictionary in got.scene.objects: set_of._ids[o.id] = true
	for row: Array in film.get("set", []):
		if not set_of.has_method(row[0]): return "set: no piece called '%s'" % row[0]
		set_of.callv(row[0], row.slice(1))
	said.append_array(set_of.said); things = Travel.by_id(set_of.scene.objects); stage = _stage(); take = {"frameCount": frames, "fps": fps, "objects": {}}
	for id: String in film.get("cast", {}): for k: String in film.cast[id]: if not k in ACTOR: said.append("cast.%s.%s is not a word of an actor (%s)" % [id, k, ", ".join(PackedStringArray(ACTOR))])
	set_of.scene.characters = film.get("cast", {}).keys().map(func(id: String) -> Dictionary: return {"id": id, "model": Motion3.MODEL}); return _moves()
func _path(p: String) -> String: return p if p.is_absolute_path() or p.begins_with("res://") else HOME + name + "/" + p
## light: a preset's name or {preset, and any field of lighting}; keyLight: {x, y, z, intensity, color} over the preset's.
func _stage() -> Dictionary:
	var own: Dictionary = set_of.scene.get("stage", {}); var l: Variant = film.get("light", "" if own.size() else "day"); var out := own.duplicate(true); if l is String and l != "" or l is Dictionary: out = Light.apply_recipe(own, l if l is String else l.get("preset", "day"))
	if out.is_empty() and own.is_empty(): said.append("light: no preset called %s (%s)" % [str(l), ", ".join(PackedStringArray(Light.PRESETS))]); out = Light.apply_recipe({}, "day")
	if l is Dictionary: out.lighting = (out.lighting as Dictionary).merged(l, true)
	if film.has("lighting"): out.lighting = (out.get("lighting", {}) as Dictionary).merged(film.lighting, true)
	if film.has("keyLight"): out.keyLight = (out.get("keyLight", {}) as Dictionary).merged(film.keyLight, true)
	return out

# ------------------------------------------------------------------ things that move
static func pace(kind: Variant, t: float) -> float: return Move.pace(kind if kind is String else "easeInOut", clampf(t, 0.0, 1.0))
## Which two keys a frame lies between and how far: [i, j, share]. Keys are Dictionaries with "f" or rows [f, ..]; the ease is the first key's own (or the kind given).
static func _between(keys: Array, f: float, kind := "easeInOut") -> Array:
	var at := func(k: Variant) -> float: return float(k.f if k is Dictionary else k[0])
	if f <= at.call(keys[0]): return [0, 0, 0.0]
	for i in keys.size() - 1: if f < at.call(keys[i + 1]): var own: Variant = keys[i].get("ease", kind) if keys[i] is Dictionary else keys[i][2] if keys[i].size() > 2 else kind; return [i, i + 1, 0.0 if own == "hold" else pace(own, (f - at.call(keys[i])) / maxf(1e-6, at.call(keys[i + 1]) - at.call(keys[i])))]
	return [keys.size() - 1, keys.size() - 1, 0.0]
## A number by rows [[frame, value, ease?], ..]: linear unless a row says easeInOut, easeIn, easeOut or hold.
static func number(keys: Array, f: float) -> float: var b := _between(keys, f, "linear"); return lerpf(float(keys[b[0]][1]), float(keys[b[1]][1]), b[2])
static func _turn(v: Variant) -> Quaternion: var e: Vector3 = Vector3(v[0], v[1], v[2]) if v is Array else Vector3(0, float(v), 0); return Basis.from_euler(e * PI / 180.0, EULER_ORDER_XYZ).get_rotation_quaternion()
static func _xform(m: Array) -> Transform3D: return M4.to_transform(m)
func _authored(id: String) -> Transform3D: var t := _xform(Travel.authored(things[id])); return Transform3D(t.basis.orthonormalized(), t.origin)

func _moves() -> String:
	var rows: Dictionary = film.get("move", {}); var later := []
	for id: String in rows:
		if not things.has(id): return "move: no thing called '%s' in the set" % id
		if rows[id].has("roll"): later.append(id); continue
		var bad := _move(id, rows[id]); if bad != "": return "move.%s: %s" % [id, bad]
	for id: String in later: var bad := _wheel(id, rows[id]); if bad != "": return "move.%s: %s" % [id, bad]
	for id: String in film.get("levels", {}):
		if not things.has(id): return "levels: no thing called '%s' in the set" % id
		var l := PackedFloat32Array()
		for f in frames: l.append(clampf(number(film.levels[id], f), 0.0, 4.0))
		(take.objects.get_or_add(id, {"frameCount": frames}) as Dictionary).lvl = l
	for id: String in film.get("show", {}):
		if not things.has(id): return "show: no thing called '%s' in the set" % id
		(take.objects.get_or_add(id, {"frameCount": frames}) as Dictionary).vis = _shown(film.show[id])
	return ""
func _shown(spans: Array) -> PackedByteArray:
	var v := PackedByteArray()
	for f in frames: v.append(1 if spans.any(func(s: Array) -> bool: return f >= s[0] and f <= s[1]) else 0)
	return v
func _track(id: String, at: Callable, world := false) -> void:
	var pos := PackedFloat32Array(); var quat := PackedFloat32Array()
	for f in frames: var a: Transform3D = at.call(f); var q := a.basis.get_rotation_quaternion(); pos.append_array([a.origin.x, a.origin.y, a.origin.z]); quat.append_array([q.x, q.y, q.z, q.w])
	var t: Dictionary = take.objects.get_or_add(id, {"frameCount": frames}); t.pos = pos; t.quat = quat
	if world: var w := PackedByteArray(); w.resize(frames); w.fill(1); t.world = w
## {"keys": [{f, pos | by, rot, ease}]}, {"way": [[x, z] or [x, y, z], ..], "at": [[frame, share 0..1 or metres with "metres": true, ease], ..], "face": true, "turn": 0}, {"spin": [x, y, z] degrees a second, "from", "to"}, or {"fn": Callable(frame) -> Transform3D}.
func _move(id: String, m: Dictionary) -> String:
	var home := _authored(id)
	if m.has("fn"): _track(id, m.fn); return ""
	if m.has("keys"):
		var keys: Array = m.keys.map(func(k: Dictionary) -> Dictionary: return k.merged({"_p": home.origin + Town.v3(k.by) if k.has("by") else Town.v3(k.pos) if k.has("pos") else null, "_q": _turn(k.rot) if k.has("rot") else home.basis.get_rotation_quaternion()}))
		for i in keys.size():
			if keys[i]._p == null: keys[i]._p = keys[i - 1]._p if i else home.origin
			elif not m.keys[i].has("by") and m.keys[i].pos.size() == 2: keys[i]._p.y = home.origin.y
		for i in range(1, keys.size()): if not m.keys[i].has("rot"): keys[i]._q = keys[i - 1]._q
		_track(id, func(f: int) -> Transform3D: var b := _between(keys, f, m.get("ease", "easeInOut")); return Transform3D(Basis((keys[b[0]]._q as Quaternion).slerp(keys[b[1]]._q, b[2])), (keys[b[0]]._p as Vector3).lerp(keys[b[1]]._p, b[2]))); return ""
	if m.has("way"):
		var c := Curve3D.new(); c.bake_interval = 0.05; var pts: Array = m.way.map(func(p: Array) -> Vector3: var v := Town.v3(p); return Vector3(v.x, home.origin.y if p.size() == 2 else v.y, v.z))
		for i in pts.size(): var a: Vector3 = pts[maxi(i - 1, 0)]; var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]; var d := (b - a).normalized(); c.add_point(pts[i], -d * pts[i].distance_to(a) / 3.0, d * pts[i].distance_to(b) / 3.0)
		var long := c.get_baked_length(); var at: Array = m.get("at", [[0, 0.0], [frames - 1, 1.0]]); var turn := Basis(Vector3.UP, deg_to_rad(float(m.get("turn", 0.0))))
		_track(id, func(f: int) -> Transform3D:
			var s := number(at, f) * (1.0 if m.get("metres", false) else long); var p := c.sample_baked(s, true); if not m.get("face", true): return Transform3D(home.basis, p)
			var d := c.sample_baked(minf(s + 0.15, long), true) - c.sample_baked(maxf(s - 0.15, 0.0), true); d.y = 0.0 if not m.get("climb", false) else d.y
			return Transform3D((Basis.looking_at(-d.normalized()) if d.length() > 1e-5 else home.basis) * turn, p)); return ""
	if m.has("spin"):
		var e := Town.v3(m.spin); var a := int(m.get("from", 0)); var z := int(m.get("to", frames)); _track(id, func(f: int) -> Transform3D: var s := clampf(f, a, z) - a; return Transform3D(home.basis * Basis.from_euler(e * PI / 180.0 * (s / fps), EULER_ORDER_XYZ), home.origin)); return ""
	return "says nothing of how: keys, way, spin, roll or fn"
## A wheel that turns by the way it is taken: {"roll": its radius, "steer": [[frame, degrees], ..], "axle": "x" (or "z"), "skid": [[from, to], ..] (does not turn then), "spin": [[frame, turns a second], ..] on top}.
func _wheel(id: String, m: Dictionary) -> String:
	var home := _authored(id); var axle := Vector3.BACK if m.get("axle") == "z" else Vector3.RIGHT; var ahead := Vector3.BACK if axle == Vector3.RIGHT else Vector3.LEFT; var gone := 0.0; var turns := [0.0]; var was := _drawn(id, 0)
	for f in range(1, frames):
		var now := _drawn(id, f); var skids: bool = m.get("skid", []).any(func(s: Array) -> bool: return f >= s[0] and f <= s[1])
		if not skids: gone += (now.origin - was.origin).dot((now.basis * ahead).normalized()) / float(m.roll)
		if m.has("spin"): gone += number(m.spin, f) * TAU / fps
		turns.append(gone); was = now
	_track(id, func(f: int) -> Transform3D: return Transform3D(home.basis * Basis(Vector3.UP, deg_to_rad(number(m.steer, f) if m.has("steer") else 0.0)) * Basis(axle, turns[f]), home.origin)); return ""
func _drawn(id: String, f: float) -> Transform3D: var m := Travel.matrix_at(things, id, f, take); return _xform(m if m.size() else Travel.authored(things[id]))
## How far a thing has taken what stands on it: where it is now against where it was put.
func carry(id: Variant, f: float) -> Transform3D:
	if not id is String or not things.has(id): return Transform3D()
	var m := Travel.carry_at(things, id, f, take); return _xform(m) if m.size() else Transform3D()

# ------------------------------------------------------------------ people
## The things a motion may touch and must not go through, as motion3 reads them; a group's name takes all under it.
func motion_scene(who: Dictionary, floor := 0.0) -> Array:
	var ids := {}
	for id: String in who.get("touch", []):
		if not things.has(id): said.append("touch: no thing called '%s'" % id); continue
		ids[id] = true; for o: Dictionary in Things.descendants(set_of.scene.objects, id): ids[o.id] = true
	for id: String in _named(who.get("spec", {})): if things.has(id): ids[id] = true; for o: Dictionary in Things.descendants(set_of.scene.objects, id): ids[o.id] = true
	var out := []
	for id: String in ids:
		var up: Variant = things[id].get("parent")
		while up is String and things.has(up): ids[up] = true; up = things[up].get("parent")
	for o: Dictionary in set_of.scene.objects:
		if not ids.has(o.id): continue
		var s := Things.size_of(o); var kind: String = o.get("renderer", "cube")
		if kind in ["light", "effect", "text"]: kind = "empty"
		var r := {"id": o.id, "name": o.get("name", o.id), "renderer": kind if kind in ["cube", "sphere", "cylinder", "cone", "capsule", "plane", "empty"] else "cube", "pos": [o.get("x", 0.0), float(o.get("y", 0.0)) - floor, o.get("z", 0.0)], "size": [s.width, s.height, s.depth]}
		for k: String in ["rot", "rotX", "rotZ"]: if o.get(k): r[k] = o[k]
		if o.get("parent") is String: r.parent = o.parent
		if o.get("grasp"): r.grasp = o.grasp
		if o.get("glow") != null: r.glow = true
		if r.renderer == "empty": r.size = [1, 1, 1]
		out.append(r)
	return out + who.get("solid", []).map(func(o: Dictionary) -> Dictionary: return o.merged({"pos": [o.pos[0], o.pos[1] - floor, o.pos[2]]}, true) if o.has("pos") else o)
## Every word of a spec that could be a thing's id: "lantern", "object:lantern".
static func _named(v: Variant) -> Array:
	if v is String: return [v.get_slice(":", 1).get_slice(".", 0)] if v.begins_with("object:") else [v]
	var out := []
	if v is Array: for q: Variant in v: out.append_array(_named(q))
	elif v is Dictionary: for k: Variant in v: out.append(str(k)); out.append_array(_named(v[k]))
	return out
## Compiles what each does (or takes the saved motion when nothing of it changed) and joins the acts of each into one take as long as the film. "" or what is wrong.
func rehearse(again := false, only := "") -> String:
	var order := []; var all: Dictionary = film.get("cast", {}); var rest := all.keys()
	while rest.size():
		var free := rest.filter(func(id: String) -> bool: return not all[id].get("people", []).any(func(p: String) -> bool: return p in rest))
		if free.is_empty(): return "cast: %s wait for each other's motion (people)" % ", ".join(PackedStringArray(rest))
		order.append_array(free); rest = rest.filter(func(id: String) -> bool: return not id in free)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + name + "/takes"))
	for id: String in order:
		var who: Dictionary = all[id]; var place := {"position": _three(who.get("at", [0, 0, 0])), "yaw": float(who.get("yaw", 0.0))}; var acts := []; var size := float(who.get("size", 1.0)); var list: Array = who.acts if who.has("acts") else [{"spec": who.spec}] if who.has("spec") else []
		for i in list.size():
			var act: Dictionary = list[i]; var from := int(act.get("from", 0)); var got := _act(id, i, who, act, place, size, from, again and (only == "" or only == id)); if got.has("error"): return "%s, act %d: %s" % [id, i, got.error]
			acts.append({"take": got.take, "from": from, "blend": int(act.get("blend", who.get("blend", 6)))})
		var mine := {"id": id, "with": who.get("with"), "place": place, "size": size, "take": _join(acts, place, size) if acts.size() else _posed(who, place, size), "vis": _shown(who.show) if who.has("show") else PackedByteArray()}
		cast[id] = mine
		_bake_tracks(mine)
	return ""
## Somebody without a motion: one pose, or poses at frames.
func _posed(who: Dictionary, place: Dictionary, size: float) -> Dictionary: return Figure.pose_take(who.get("poses", [{"pose": who.get("pose", Figure.EASY), "hips": who.get("hips", [0, 0, 0])}]), frames, fps, size, pace).merged({"placement": place}, true)
static func _three(v: Variant) -> Array: var p := Town.v3(v); return [p.x, p.y, p.z]
func _act(id: String, i: int, who: Dictionary, act: Dictionary, place: Dictionary, size: float, from: int, again: bool) -> Dictionary:
	if act.has("take"): var had := Motion3.load_take(_path(act.take)); return {"take": had} if had.size() else {"error": "no take in %s" % act.take}
	var spec: Variant = act.get("spec")
	if spec is String: spec = JSON.parse_string(FileAccess.get_file_as_string(_path(spec)))
	if spec == null: return {"error": "no spec in %s" % str(act.get("spec"))}
	if spec is Dictionary and spec.get("spec") is Dictionary: spec = spec.spec
	if not spec is Dictionary: return {"error": "a spec must be a Dictionary or the name of its file"}
	spec = {"schema": "cozyclay.motion-spec.v1", "fps": fps}.merged(spec, true)
	var at: Array = _three(act.at) if act.has("at") else place.position; var floor := float(act.get("floor", who.get("floor", at[1])))          # the spec's height 0 is the ground the actor stands on
	var ask := {"spec": spec, "scene": motion_scene(who.merged(act, true), floor), "size": size, "placement": {"position": [at[0], at[1] - floor, at[2]], "yaw": float(act.get("yaw", place.yaw))}, "id": id}
	var fix: Variant = act.get("repair", who.get("repair", film.get("repair"))); if fix != null: ask.repair = fix
	var near := []
	for p: String in act.get("people", who.get("people", [])): if cast.has(p): near.append({"id": p, "name": p, "take": _cut(cast[p].take, from), "position": [cast[p].place.position[0], cast[p].place.position[1] - floor, cast[p].place.position[2]], "yaw": cast[p].place.yaw})
	if near.size(): ask.people = near
	var key := JS.json(JSON.parse_string(JSON.stringify([ask.merged({"people": near.map(func(p: Dictionary) -> Array: return [p.id, p.position, p.yaw, hash(p.take.rot), hash(p.take.hips)])}, true)]))).sha256_text().left(12); var file := OUT + "%s/takes/%s_%d.take" % [name, id, i]; var head := "%s act %d (from %d)" % [id, i, from]
	var had := Motion3.load_take(file) if FileAccess.file_exists(file) and not again else {}
	if had.get("cozy_key") == key: report.append("%s: %s (saved)" % [head, had.cozy_say]); return {"take": had}
	var t0 := Time.get_ticks_msec(); var r := Motion3.compile(ask); if r.has("error"): return {"error": r.error}
	r.take.placement = {"position": [at[0], at[1], at[2]], "yaw": ask.placement.yaw}
	for o: Dictionary in r.take.objects.values(): if o.has("pos"): o.pos = _lifted(o.pos, floor)
	var say := Motion3.summary(r); r.take.cozy_key = key; r.take.cozy_say = say; Motion3.save_take(ProjectSettings.globalize_path(file), r.take); report.append("%s: %s, %.1f s" % [head, say, (Time.get_ticks_msec() - t0) / 1000.0])
	for g: Dictionary in r.qa.get("goals", []): if not g.ok: report.append("    goal missed: %s" % str(g).left(260))
	for g: Dictionary in r.qa.groups.slice(0, 8): report.append("    %s" % _group(g))
	for n: Variant in r.get("notes", []).slice(0, 5): report.append("    note: %s" % str(n).left(260))
	return {"take": r.take}
static func _lifted(pos: PackedFloat32Array, by: float) -> PackedFloat32Array:
	for k in range(1, pos.size(), 3): pos[k] += by
	return pos
static func _group(g: Dictionary) -> String: return "%s %s x%s f%s: %s" % [g.get("kind", ""), g.get("subject", ""), str(g.get("count", 1)), str(g.get("frames", g.get("frame", ""))).left(40), str(g.get("message", g.get("worst", g.get("text", "")))).left(220)]
## A take from its own frame `from` on.
static func _cut(t: Dictionary, from: int) -> Dictionary:
	var n := maxi(1, int(t.frameCount) - from); var b: int = t.bones.size() * 4; var out := t.duplicate(); from = mini(from, int(t.frameCount) - 1); out.frameCount = n; out.rot = (t.rot as PackedFloat32Array).slice(from * b, (from + n) * b); out.hips = (t.hips as PackedFloat32Array).slice(from * 3, (from + n) * 3); out.objects = {}; return out
static func _base(p: Dictionary) -> Transform3D: return Transform3D(Basis(Vector3.UP, deg_to_rad(float(p.yaw))), Vector3(p.position[0], p.position[1], p.position[2]))
## The acts one after the other on the film's frames: each from its own frame on, blended out of the one before over `blend` frames, the last pose held after the last.
func _join(acts: Array, place: Dictionary, size: float) -> Dictionary:
	acts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.from < b.from); var one: Dictionary = acts[0].take; var B: int = one.bones.size(); var rot := PackedFloat32Array(); var hips := PackedFloat32Array(); rot.resize(frames * B * 4); hips.resize(frames * 3); var root: int = one.bones.find("Hips"); var back := _base(place).affine_inverse()
	var moved := acts.map(func(a: Dictionary) -> Transform3D: return back * _base(a.take.placement))
	for f in frames:
		var i := 0
		while i + 1 < acts.size() and f >= acts[i + 1].from: i += 1
		var t: Dictionary = acts[i].take; var k := clampi(f - int(acts[i].from), 0, int(t.frameCount) - 1); var w := 1.0; var was := {}; var kw := 0
		if i > 0 and f - acts[i].from < acts[i].blend: was = acts[i - 1].take; kw = clampi(f - int(acts[i - 1].from), 0, int(was.frameCount) - 1); w = smoothstep(0.0, 1.0, (f - acts[i].from + 1.0) / (acts[i].blend + 1.0))
		var h: Vector3 = moved[i] * Take.hips_at(t, k)
		if was.size(): h = (moved[i - 1] * Take.hips_at(was, kw)).lerp(h, w)
		hips[f * 3] = h.x; hips[f * 3 + 1] = h.y; hips[f * 3 + 2] = h.z
		for b in B:
			var q := Take.quat_at(t, k, b).normalized()
			if b == root: q = moved[i].basis.get_rotation_quaternion() * q
			if was.size(): var p := Take.quat_at(was, kw, b).normalized(); q = (moved[i - 1].basis.get_rotation_quaternion() * p if b == root else p).slerp(q, w)
			var o := (f * B + b) * 4; rot[o] = q.x; rot[o + 1] = q.y; rot[o + 2] = q.z; rot[o + 3] = q.w
	var out := {"schema": Take.SCHEMA, "fps": fps, "frameCount": frames, "rig": one.rig, "bones": one.bones, "rot": rot, "hips": hips, "objects": {}, "placement": place, "source": {"model": Motion3.MODEL, "size": size}}; out.objects = _join_objects(acts, out); return out
## The things of all acts: each act moves its own; what is in a hand rides it while two acts blend, and stays in it through later acts that do not name the thing.
func _join_objects(acts: Array, joined: Dictionary) -> Dictionary:
	var out := {}; var ids := {}; var sk := Rigs.skeleton_of(joined)
	for a: Dictionary in acts: for id: String in a.take.objects: ids[id] = true
	for id: String in ids:
		var mine := acts.filter(func(a: Dictionary) -> bool: return a.take.objects.has(id)); var t := {"frameCount": frames}
		for part: Array in [["pos", 3], ["quat", 4], ["vis", 1], ["lvl", 1], ["hold", 1], ["world", 1]]:
			var have := mine.filter(func(a: Dictionary) -> bool: return a.take.objects[id].has(part[0])); if have.is_empty(): continue
			var n: int = part[1]; var from: Variant = have[0].take.objects[id][part[0]]; var row: Variant = PackedByteArray() if from is PackedByteArray else PackedFloat32Array()
			row.resize(frames * n)
			for f in frames:
				var i := 0
				while i + 1 < have.size() and f >= have[i + 1].from: i += 1
				var k := clampi(f - int(have[i].from), 0, int(have[i].take.frameCount) - 1)
				for c in n: row[f * n + c] = have[i].take.objects[id][part[0]][k * n + c]
			t[part[0]] = row
		if acts.size() > 1 and t.has("pos") and t.has("quat") and t.has("hold"):
			var grip := {}          # which hand has it, and how it lies in it
			for f in frames:
				var i := 0
				while i + 1 < acts.size() and f >= acts[i + 1].from: i += 1
				var a: Dictionary = acts[i]; var k := f - int(a.from); var own: bool = a.take.objects.has(id) and a.take.objects[id].has("hold") and k >= 0
				if own and k < int(a.take.frameCount):
					if a.take.objects[id].hold[k] != 1: grip = {}; continue
					var blends: bool = i > 0 and k <= a.blend; if blends or grip.is_empty() or k == int(a.take.frameCount) - 1 or i + 1 < acts.size() and f + 1 == int(acts[i + 1].from): grip = _grip(a.take, id, k, sk)
					if not blends: continue
				if grip.is_empty(): continue
				var hand := _base(joined.placement) * _hand(joined, sk, f, grip.hand); var x: Transform3D = hand * grip.lies; var q := x.basis.get_rotation_quaternion()
				t.pos[f * 3] = x.origin.x; t.pos[f * 3 + 1] = x.origin.y; t.pos[f * 3 + 2] = x.origin.z; t.quat[f * 4] = q.x; t.quat[f * 4 + 1] = q.y; t.quat[f * 4 + 2] = q.z; t.quat[f * 4 + 3] = q.w; t.hold[f] = 1
		out[id] = t
	return out
static func _hand(t: Dictionary, sk: Sk, f: int, which: String) -> Transform3D: var s: Variant = Take.pose(t, sk, f); var j: int = sk.at(which); return Transform3D(s.R[j], s.P[j])
static func _grip(t: Dictionary, id: String, k: int, sk: Sk) -> Dictionary:
	var o: Dictionary = t.objects[id]; var x := Transform3D(Basis(Quaternion(o.quat[k * 4], o.quat[k * 4 + 1], o.quat[k * 4 + 2], o.quat[k * 4 + 3]).normalized()), Vector3(o.pos[k * 3], o.pos[k * 3 + 1], o.pos[k * 3 + 2])); var l := _base(t.placement) * _hand(t, sk, k, "LeftHand"); var r := _base(t.placement) * _hand(t, sk, k, "RightHand")
	var left := l.origin.distance_to(x.origin) < r.origin.distance_to(x.origin); return {"hand": "LeftHand" if left else "RightHand", "lies": (l if left else r).affine_inverse() * x}
## What a motion moves goes into the film's tracks: in the world, taken along by what the actor rides.
func _bake_tracks(who: Dictionary) -> void:
	for id: String in who.take.objects:
		var t: Dictionary = who.take.objects[id].duplicate(); var had: Dictionary = take.objects.get(id, {})
		if t.has("pos") and who.with is String:
			var pos: PackedFloat32Array = t.pos.duplicate(); var quat: PackedFloat32Array = t.quat.duplicate()
			for f in frames: var c := carry(who.with, f); var p := c * Vector3(pos[f * 3], pos[f * 3 + 1], pos[f * 3 + 2]); var q := c.basis.get_rotation_quaternion() * Quaternion(quat[f * 4], quat[f * 4 + 1], quat[f * 4 + 2], quat[f * 4 + 3]).normalized(); pos[f * 3] = p.x; pos[f * 3 + 1] = p.y; pos[f * 3 + 2] = p.z; quat[f * 4] = q.x; quat[f * 4 + 1] = q.y; quat[f * 4 + 2] = q.z; quat[f * 4 + 3] = q.w
			t.pos = pos; t.quat = quat; var w := PackedByteArray(); w.resize(frames); w.fill(1); t.world = w
		take.objects[id] = had.merged(t, true)

## Where a body stands at a frame: its placement, taken along by what it rides.
func body(id: String, f: float) -> Transform3D: return carry(cast[id].with, f) * _base(cast[id].place)
func here(id: String, f: int) -> bool: var v: PackedByteArray = cast[id].vis; return v.is_empty() or v[clampi(f, 0, frames - 1)] == 1
## A bone's place in the world at a frame; bone: the rig's name (Head, LeftHand ..), the engine's (head, leftHand ..), "" or null the hips facing where the body faces.
func bone(id: String, which: Variant, f: float) -> Transform3D:
	var who: Dictionary = cast[id]; var up := body(id, f); var b: String = "Hips" if which == null or which == "" else Attach.BONES.get(which, which)
	var k := clampi(roundi(f), 0, frames - 1); var key := "%s|%d" % [id, k]; var sk := Rigs.skeleton_of(who.take)
	if not _poses.has(key):
		if _poses.size() > 900: _poses.clear()
		_poses[key] = Take.pose(who.take, sk, k)
	var s: Variant = _poses[key]; var j: int = sk.at(b); return up * Transform3D(s.R[j] if which else Basis(), s.P[j])
const THIN := 0.1                    # m: a hand closes round what is no thicker than this in two of its three sizes; a crate it holds flat
## Whether the left and the right hand hold something thin at a frame.
func fists(id: String, f: int) -> Array:
	var out := [false, false]; var mine: Dictionary = cast[id].take.objects
	for o: String in mine:
		var t: Dictionary = mine[o]; if not t.has("hold") or f >= t.hold.size() or t.hold[f] == 0 or not things.has(o): continue
		var size := _size(o); if size[1] > THIN: continue
		var at: Vector3 = _xform(Nodes.world(things, things[o], f, take, people())).origin; var far := [bone(id, "LeftHand", f).origin.distance_to(at), bone(id, "RightHand", f).origin.distance_to(at)]
		for i in 2: if far[i] < 0.16 + size[2] / 2.0 and far[i] < far[1 - i] + 0.05: out[i] = true
	return out
## The three sizes of a thing with all that hangs on it, the smallest first.
func _size(id: String) -> Array:
	if not _sizes.has(id):
		var box := AABB(); var first := true
		for o: Dictionary in [things[id]] + Things.descendants(set_of.scene.objects, id):
			if o.get("renderer") in ["group", "empty", "light", "effect"]: continue
			var w := _xform(Nodes.world(things, o, 0, {}, {})); var foot: Dictionary = o.get("footprint", {}); var one := w * AABB(Vector3(-float(foot.get("width", 0.0)) / 2, 0, -float(foot.get("depth", 0.0)) / 2), Vector3(foot.get("width", 0.0), o.get("height", 0.0), foot.get("depth", 0.0))); box = one if first else box.merge(one); first = false
		var s := [box.size.x, box.size.y, box.size.z]; s.sort(); _sizes[id] = s
	return _sizes[id]
var _sizes := {}
## People as the engine's nodes and lamps ask for them.
func people() -> Dictionary:
	var out := {}
	for id: String in cast: out[id] = {"at": func(b: Variant, f: float) -> Transform3D: return bone(id, b, f)}
	return out

# ------------------------------------------------------------------ cameras
## A place: [x, y, z]; "who" (the chest), "who:Bone", "thing" (its middle), "a+b" (between them); or {"of": one of these, "add": [x, y, z], "lag": frames it is smoothed over}. rides: what the numbers ride on.
func point(v: Variant, f: float, rides: Variant = null) -> Vector3:
	if v is Array: return carry(rides, f) * Town.v3(v)
	if v is Dictionary:
		var lag := int(v.get("lag", 0)); var sum := Vector3.ZERO; var n := 0; var add := Town.v3(v.get("add", [0, 0, 0]))
		for k in range(-lag, lag + 1, maxi(1, lag / 4)): sum += point(v.get("of", [0, 0, 0]), clampf(f + k, 0, frames - 1), rides); n += 1
		return sum / n + (carry(rides, f).basis if rides != null else Basis()) * add
	var names: PackedStringArray = str(v).split("+"); var sum := Vector3.ZERO
	for one: String in names:
		var p := one.strip_edges().split(":"); if cast.has(p[0]): sum += bone(p[0], p[1], f).origin if p.size() > 1 else bone(p[0], "Spine2", f).origin
		elif things.has(p[0]): var m := Nodes.world(things, things[p[0]], f, take, people()); sum += _xform(m) * Vector3(0, float(things[p[0]].get("height", 0.0)) / 2.0, 0)
		elif not "camera: nobody and nothing is called '%s'" % p[0] in said: said.append("camera: nobody and nothing is called '%s'" % p[0])
	return sum / names.size()
func shot_index(f: float) -> int:
	var list: Array = film.get("shots", []); var out := 0
	for i in list.size(): if f >= int(list[i].get("from", 0)): out = i
	return out
## {pos, basis, fov (degrees, upright)} at a frame.
func camera(f: float) -> Dictionary:
	var list: Array = film.get("shots", []); if list.is_empty(): return _look([4, 2.2, 6], [0, 0.9, 0], 35.0, 0.0, f)
	var i := shot_index(f); var s: Dictionary = list[i]; var out := _engine_camera(i, f) if s.has("follow") or s.has("rail") or s.has("camera") or s.has("cameraKeys") else _free(s, f)
	if s.has("shake"):          # the hand that holds the camera; the engine's shots have no word for it, cam_rig.gd has the function
		var e: Vector3 = out.basis.get_euler(EULER_ORDER_YXZ); var fr := {"x": out.pos.x, "y": out.pos.y, "z": out.pos.z, "yaw": e.y, "pitch": e.x, "roll": e.z}; var hand := Rig.new(); hand.fps = fps; hand._shake(fr, s.shake, int(f)); out.pos = Vector3(fr.x, fr.y, fr.z); out.basis = CamMath.basis_of(fr)
	out.shift = Vector2(s.shift[0], s.shift[1]) if s.has("shift") else Vector2.ZERO; return out
static func fov_of(k: Dictionary, other := 35.0) -> float: return float(k.fov) if k.has("fov") else rad_to_deg(Lens.mm_to_fov(float(k.get("mm", other))))
func _look(pos: Variant, aim: Variant, mm: float, roll: float, f: float) -> Dictionary: return _frame(point(pos, f), point(aim, f), rad_to_deg(Lens.mm_to_fov(mm)), roll)
static func _frame(p: Vector3, to: Vector3, fov: float, roll: float) -> Dictionary:
	var d := to - p if to.distance_to(p) > 1e-4 else Vector3.FORWARD
	return {"pos": p, "basis": Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.999 else Vector3.FORWARD) * Basis(Vector3.BACK, deg_to_rad(roll)), "fov": fov}
## Keys that go straight from one to the next: [{f, pos, aim, mm | fov, roll, ease}], or the same words on the shot itself when nothing changes. "smooth": true: one curve through all keys, without a halt at each.
func _free(s: Dictionary, f: float) -> Dictionary:
	var keys: Array = s.get("keys", [{"f": s.get("from", 0)}]).map(func(k: Dictionary) -> Dictionary: return s.merged(k, true))
	for i in range(1, keys.size()): for w: String in ["pos", "aim", "mm", "fov", "roll"]: if not s.keys[i].has(w) and keys[i - 1].has(w): keys[i][w] = keys[i - 1][w]
	var ride: Variant = s.get("with"); var at := func(k: Dictionary) -> Array: return [point(k.get("pos", [4, 2.2, 6]), f, ride), point(k.get("aim", [0, 0.9, 0]), f, ride), fov_of(k), float(k.get("roll", 0.0))]
	var b := _between(keys, f, s.get("ease", "easeInOut")); var u: Array = at.call(keys[b[0]]); var v: Array = u if b[0] == b[1] else at.call(keys[b[1]]); var w: float = b[2]; var out := []
	if s.get("smooth", false) and b[0] != b[1]:
		var t: float = (f - keys[b[0]].f) / float(keys[b[1]].f - keys[b[0]].f); var n := keys.size(); var i: int = b[0]; var before: Array = at.call(keys[maxi(i - 1, 0)]); var after: Array = at.call(keys[mini(i + 2, n - 1)]); var span := float(keys[i + 1].f - keys[i].f); var t0 := -float(keys[i].f - keys[maxi(i - 1, 0)].f); var t3 := float(keys[mini(i + 2, n - 1)].f - keys[i].f)
		for c in 4: out.append(u[c].cubic_interpolate_in_time(v[c], before[c], after[c], t, span, minf(t0, -1e-3), maxf(t3, span + 1e-3)) if u[c] is Vector3 else cubic_interpolate_in_time(u[c], v[c], before[c], after[c], t, span, minf(t0, -1e-3), maxf(t3, span + 1e-3)))
	else: for c in 4: out.append(u[c].lerp(v[c], w) if u[c] is Vector3 else lerpf(u[c], v[c], w))
	return _frame(out[0], out[1], out[2], out[3])
## The engine's own cameras: "follow": {who, distance, height, response, lead, orbit, pitch, mm}, "rail": {points [[x, z], ..], height | heights [[share, height], ..], aim (an id or [x, y, z]), who, mm, roll}, or `camera` / `cameraKeys` as a shots document has them.
func _engine_camera(i: int, f: float) -> Dictionary:
	if _engine.is_empty(): _direct()
	var got := Sample.at(_engine.scene, Cuts.at(_engine.shots, f), f); var c: Variant = got.camera
	if c == null: said.append("shot %d: the engine's camera has nothing to show at frame %d" % [i, int(f)]); return _look([4, 2.2, 6], [0, 0.9, 0], 35.0, 0.0, f)
	var o: Dictionary = film.shots[i].get("follow", {}); var mm: Variant = o.get("mm"); var up: float = cast[o.get("who", cast.keys()[0])].place.position[1] if film.shots[i].has("follow") else 0.0          # the engine's follows a walk on the floor of the world; here the heights count from the ground they walk on
	return {"pos": Vector3(c.pos.x, c.pos.y + up, c.pos.z), "basis": Basis.from_euler(Vector3(c.pitch, c.yaw, deg_to_rad(float(c.get("rollDeg", 0.0)))), EULER_ORDER_YXZ), "fov": rad_to_deg(Lens.mm_to_fov(float(mm))) if mm != null else c.fovDeg}
func _direct() -> void:
	var rows := []; var list: Array = film.shots; var chars := []
	for i in list.size():
		var s: Dictionary = list[i]; var end: int = int(s.to) if s.has("to") else int(list[i + 1].from) - 1 if i + 1 < list.size() else frames - 1; var row := {"id": "shot-%d" % (i + 1), "name": s.get("name", "Shot %d" % (i + 1)), "startFrame": int(s.get("from", 0)), "endFrame": end, "cameraKeys": s.get("cameraKeys", []), "camera": s.get("camera", {"mode": "keys"})}
		if s.has("follow"): var o: Dictionary = s.follow; row.subjectIds = [o.get("who", cast.keys()[0])]; row.camera = {"mode": "follow", "followCam": {"distance": o.get("distance", 3.0), "height": o.get("height", 1.6), "response": o.get("response", 0.7), "lead": o.get("lead", 0.25), "orbitOffsetDeg": o.get("orbit", 0.0), "pitchOffsetDeg": o.get("pitch", 0.0)}}
		if s.has("rail"):
			var o: Dictionary = s.rail; row.subjectIds = [o.get("who", cast.keys()[0] if cast.size() else "")]; var hs: Array = o.get("heights", [[0.0, o.get("height", 1.5)], [1.0, o.get("height", 1.5)]]); row.camera = {"mode": "rail", "cameraRail": o.points.map(func(p: Array) -> Dictionary: return {"x": p[0], "z": p[-1]}), "craneHeight": {"points": hs.map(func(h: Array) -> Dictionary: return {"t": h[0], "height": h[1]})}, "focalMm": o.get("mm", 35.0), "railFollow": {"mode": "range", "startFrame": 0, "endFrame": end - row.startFrame}}
			if o.has("aim"): row.camera.aim = {"point": Town.xyz(Town.v3(o.aim))} if o.aim is Array else {"ids": [o.aim], "picked": true}
			if o.has("roll"): row.camera.rollDeg = o.roll
			if o.has("timing"): row.camera.dollyTiming = o.timing
		rows.append(row)
	var doc := Document.create({"frameCount": frames, "shots": rows})
	for id: String in cast: var p: Dictionary = cast[id].place; chars.append({"id": id, "model": Motion3.MODEL, "body": cast[id].size, "x": p.position[0], "y": p.position[1], "z": p.position[2], "rot": p.yaw, "parent": cast[id].with})
	var c := {"characters": chars, "objects": set_of.scene.objects, "shots": doc.shots, "frameCount": frames, "fps": fps, "activeId": cast.keys()[0] if cast.size() else null, "take_of": func(who: Dictionary) -> Variant: return cast[who.id].take, "carry": func(id: Variant, f: float) -> Variant: var m := Travel.carry_at(things, id, f, take); return m if m.size() else null}
	_engine = {"shots": doc.shots, "scene": Direction.scene(c)}
