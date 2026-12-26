extends RefCounted
## Where the things of a scene stand at a frame: each on its own way or as a take moves it, with everything above it that travels taking it along.
## Ported from CozyClay 3.3.10: src/object-travel.js, src/route-owner.js.   License: AGPL-3.0-or-later (godot_clay).
## A parent takes along what is under it by its motion alone: where it is now against where it was put. Its size never goes along. An empty without a way of its
## own rides the thing under it that has one, so that the handle of a car stays on the car. What hangs on somebody is left to its bone.
## take: {frameCount, fps, objects?}, `objects` being a take's tracks {id: {pos?, quat?, vis?, lvl?, hold?, world?, frameCount?}} (motion3/take.gd, tracks_of). A matrix is 16 numbers (m4.gd), [] for none.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Way := preload("res://addons/godot_clay/stage/way.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")

static func _n(o: Dictionary, key: String, other := 0.0) -> float: var v: Variant = o.get(key); return other if v == null else float(v)
static func by_id(objects: Array) -> Dictionary:
	var out := {}
	for o: Variant in objects: if JS.field(o, "id") is String: out[o.id] = o
	return out
static func _size(o: Dictionary) -> Array: return [_n(o, "scaleX", 1.0), _n(o, "scaleY", 1.0), _n(o, "scaleZ", 1.0)]
## A thing's own numbers as a matrix: in the world, or in the frame of the bone it hangs on.
static func authored(o: Dictionary) -> Array: return M4.compose([_n(o, "x"), _n(o, "y"), _n(o, "z")], Things.turn_of(o), _size(o))

# ------------------------------------------------------------- the tracks ---

static func _track(take: Dictionary, id: String) -> Dictionary: return take.get("objects", {}).get(id, {})
## A track is as long as the take it comes from, which need not be as long as the scene.
static func _at(t: Dictionary, frame: float, take: Dictionary) -> int: return clampi(JS.round_i(frame), 0, int(t.get("frameCount", take.get("frameCount", 1))) - 1)
## The tracks of the takes that play in a scene, the later take's where two move one thing (motion3/object-tracks.js).
static func tracks_of(takes: Array) -> Dictionary:
	var out := {}
	for take: Dictionary in takes: for id: String in take.get("objects", {}): out[id] = {"frameCount": take.frameCount}.merged(take.objects[id], true)
	return out
static func _vis(id: String, frame: float, take: Dictionary) -> Variant: var t := _track(take, id); return t.vis[_at(t, frame, take)] == 1 if t.has("vis") else null
## Whether a take shows a thing at a frame: not while it, or what it is under, is put away; what is only there in a take (a flame, a puff) is shown by one alone.
static func shown(id: String, frame: float, take: Dictionary, things: Dictionary) -> bool:
	var own: Variant = _vis(id, frame, take); if own == false: return false
	var driven: bool = own == true; var o: Dictionary = things.get(id, {})
	if take.get("objects", {}).size():
		var seen := {id: true}; var up: Variant = o.get("parent")
		while up is String and not seen.has(up):
			seen[up] = true; var v: Variant = _vis(up, frame, take); var above: Dictionary = things.get(up, {})
			if v == false or v == null and above.get("showOnlyInTake") == true: return false
			driven = driven or v == true; up = above.get("parent")
	return driven or o.get("showOnlyInTake") != true
## How strongly a take has a light or a glow at a frame: 0 out, 1 as it was made, up to 4.
static func level(id: String, frame: float, take: Dictionary) -> float: var t := _track(take, id); return clampf(t.lvl[_at(t, frame, take)], 0.0, 4.0) if t.has("lvl") and is_finite(t.lvl[_at(t, frame, take)]) else 1.0
## In a hand, or let go of on a body that moves: its track is where it is then, whatever it stood on.
static func _held(id: String, frame: float, take: Dictionary) -> bool:
	var t := _track(take, id); if t.is_empty(): return false
	var f := _at(t, frame, take); return t.has("hold") and t.hold[f] == 1 or t.has("world") and t.world[f] == 1

# ------------------------------------------------------------- the motion ---

## The angles of a thing on its way, in the order YXZ: the way's heading, and its lean on top of the thing's own.
static func _on_way(o: Dictionary, at: Dictionary) -> Array:
	return M4.compose([at.x, at.y, at.z], M4.quat_yxz((_n(o, "rotX") - at.pitch) * M4.DEG, (at.yaw if at.yaw != null else _n(o, "rot")) * M4.DEG, (_n(o, "rotZ") + at.bank) * M4.DEG), _size(o))
static func _own(o: Dictionary, frame: float, take: Dictionary) -> Array:
	var t := _track(take, o.id)
	if t.has("pos"): var f := _at(t, frame, take); return M4.compose([t.pos[f * 3], t.pos[f * 3 + 1], t.pos[f * 3 + 2]], [t.quat[f * 4], t.quat[f * 4 + 1], t.quat[f * 4 + 2], t.quat[f * 4 + 3]], _size(o))
	if o.get("path") == null: return []
	var at := Way.sample(o.path, frame, take); return [] if at.is_empty() else _on_way(o, at)
static func _above(things: Dictionary, o: Dictionary) -> Array:
	var chain := []; var seen := {o.id: true}; var up: Variant = o.get("parent")
	while up is String and not seen.has(up):
		seen[up] = true; if not things.has(up) or things[up].get("attach") != null: break
		chain.append(things[up]); up = things[up].get("parent")
	return chain
## The thing whose way a thing stands for: its own, or the nearest one's under it; {} for none. What hangs on somebody does not travel.
static func route_owner(things: Dictionary, id: String) -> Dictionary:
	if not things.has(id): return {}
	if things[id].get("path") != null: return things[id]
	var any := false          # most scenes move by a take alone, and this is asked for each thing at each frame
	for o: Dictionary in things.values(): if o.get("path") != null: any = true; break
	if not any: return {}
	var level_now := {id: true}; var seen := {id: true}
	while level_now.size():
		var next := {}
		for o: Dictionary in things.values(): if o.get("parent") is String and level_now.has(o.parent) and not seen.has(o.id): seen[o.id] = true; next[o.id] = o
		for o: Dictionary in next.values(): if o.get("attach") == null and o.get("path") != null: return o
		level_now = next
	return {}
static func _ridden(things: Dictionary, o: Dictionary) -> Dictionary: return {} if o.get("path") != null or o.get("attach") != null or o.get("renderer") != Things.EMPTY else route_owner(things, o.id)

## The matrix a thing is drawn with at a frame, or [] when nothing moves it: then its own numbers hold.
static func matrix_at(things: Dictionary, id: String, frame: float, take := {}) -> Array:
	var o: Dictionary = things.get(id, {}); if o.is_empty() or o.get("attach") != null: return []
	var owner := _ridden(things, o)
	if owner: var ride := carry_at(things, owner.id, frame, take); if ride: return M4.mul(ride, authored(o))
	var chain := _above(things, o); var motion: Array = M4.IDENTITY; var moved := false; chain.reverse()
	for up: Dictionary in chain:
		var m := _own(up, frame, take); if m.is_empty(): continue
		motion = M4.mul(M4.mul(M4.IDENTITY if _held(up.id, frame, take) else motion, m), M4.inverse(authored(up))); moved = true
	var own := _own(o, frame, take)
	if own.is_empty(): return M4.mul(motion, authored(o)) if moved else []
	return own if _held(id, frame, take) else M4.mul(motion, own)
## The motion a thing hands on to what rides it: where it is drawn against where it was put.
static func carry_at(things: Dictionary, id: String, frame: float, take := {}) -> Array: var m := matrix_at(things, id, frame, take); return M4.mul(m, M4.inverse(authored(things[id]))) if m else m
## Where a point on a thing is at a frame: {x, y, z}; y only when the point had one.
static func carried_point(things: Dictionary, id: Variant, point: Dictionary, frame: float, take := {}) -> Dictionary:
	var m: Array = carry_at(things, id, frame, take) if id is String else []; if m.is_empty(): return point
	var p := M4.at(m, [point.x, _n(point, "y"), point.z]); return {"x": p[0], "y": p[1], "z": p[2]} if point.get("y") != null else {"x": p[0], "z": p[2]}

## A record for a pose given as a matrix. A plain turn about the vertical reads back as one yaw.
static func _record(o: Dictionary, m: Array) -> Dictionary:
	var d := M4.decompose(m); var q: Array = d[1]; var up := {"x": d[0][0], "y": d[0][1], "z": d[0][2]}
	if _n(o, "rotX") == 0.0 and _n(o, "rotZ") == 0.0 and absf(q[0]) < 1e-9 and absf(q[2]) < 1e-9: var w := Things.El.wrap_angle(2.0 * V64.at2(q[1], q[3]) / M4.DEG); up.rot = 180.0 if w == -180.0 else w
	else: var e := M4.euler_quat(q); up.rotX = e[0] / M4.DEG; up.rot = e[1] / M4.DEG; up.rotZ = e[2] / M4.DEG
	return o.merged(up, true)
## The records as they stand at a frame. What nothing moves is the record itself, and the list too when nothing moves at all.
static func scene_at(objects: Array, frame: float, take := {}) -> Array:
	var tracks: Dictionary = take.get("objects", {})
	if not objects.any(func(o: Dictionary) -> bool: return o.get("path") != null or o.get("showOnlyInTake") == true or tracks.has(o.id)): return objects
	var things := by_id(objects)
	return objects.map(func(o: Dictionary) -> Dictionary: var r := _placed(o, things, frame, take); return r if shown(o.id, frame, take, things) else r.merged({"hidden": true}, true))
## One of them, and the record itself when nothing moves it.
static func record_at(things: Dictionary, id: String, frame: float, take := {}) -> Dictionary: return _placed(things[id], things, frame, take)
static func _placed(o: Dictionary, things: Dictionary, frame: float, take: Dictionary) -> Dictionary:
	var moves := func(r: Dictionary) -> bool: return _track(take, r.id).has("pos")
	if o.get("attach") == null and (moves.call(o) or _above(things, o).any(func(r: Dictionary) -> bool: return r.get("path") != null or moves.call(r)) or _ridden(things, o)):
		var m := matrix_at(things, o.id, frame, take); return _record(o, m) if m else o
	var at := Way.sample(o.get("path"), frame, take); if at.is_empty(): return o
	if at.bank == 0.0 and at.pitch == 0.0 and _n(o, "rotX") == 0.0 and _n(o, "rotZ") == 0.0: return o.merged({"x": at.x, "y": at.y, "z": at.z, "rot": at.yaw if at.yaw != null else o.get("rot")}, true)
	return _record(o, _on_way(o, at))
