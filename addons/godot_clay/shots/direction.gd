extends RefCounted
## The cameras of a whole film: whom each shot follows, where that somebody is at every frame, and the follow or rail camera made from it.
## Ported from CozyClay 3.3.10: src/camera-direction.js, shot-subjects.js, use-shot-camera-tracks.js, root-path.js, motion/placement-keys.js.   License: AGPL-3.0-or-later (godot_clay).
## cast: {characters: [{id, model, x, y?, z, rot (degrees), scale?, parent?, placementKeys?, layer?}], objects (things.gd), shots, frameCount, fps, activeId (who is followed
##  when a shot names nobody), take_of: func(character) -> take (motion3/take.gd) or null, carry: func(object id, frame) -> 16 numbers (m4.gd) or null: where a moving thing has
##  taken what stands on it}.   film: {sensorId, aspectRatio}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Way := preload("res://addons/godot_clay/stage/way.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const Rigs := preload("res://addons/godot_clay/motion3/rigs.gd")
const Block := preload("res://addons/godot_clay/shots/block.gd")
const Rail := preload("res://addons/godot_clay/shots/rail_schedule.gd")
const Head := preload("res://addons/godot_clay/shots/rail_head.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Move := preload("res://addons/godot_clay/shots/move.gd")
const Follow := preload("res://addons/godot_clay/shots/follow.gd")
const Hold := preload("res://addons/godot_clay/shots/hold_body.gd")
const Sample := preload("res://addons/godot_clay/shots/sample.gd")
const CHEST := 0.75                 # where an aim sits on a body, as a share of its height ..
const HIPS_TO_CHEST := 0.35         # .. or above the hips of a take
const PROXY := "proxy-figure"             # the stand-in without a rig, which walks its own way points
## How large the drawn body of a model is beside its rig: the clay cube people of the original.
static var look_body := {"x-bot-tpose": 0.943}

static func body_scale(c: Variant) -> float: return Rec.finite(c, "scale", 1.0) * Rec.finite(c, "body", float(look_body.get(JS.field(c, "model"), 1.0)))
static func _wrap(deg: float) -> float: return fmod(fmod(deg, 360.0) + 540.0, 360.0) - 180.0

# ---------------------------------------------------------------- who is where
## Where somebody without a take stands at a frame: {x, z, rot}, by the placement keys or, for a stand-in, by its way points.
static func placed(c: Dictionary, frame: float) -> Dictionary:
	var rows: Array = JS.list(c.get("placementKeys")); var own := {"x": c.x, "z": c.z, "rot": c.get("rot")}
	if rows.size():
		var at := 0
		while at < rows.size() and rows[at].frame < frame: at += 1
		if at == 0 or at == rows.size(): var r: Dictionary = rows[mini(at, rows.size() - 1)]; return {"x": r.x, "z": r.z, "rot": r.rot}
		var a: Dictionary = rows[at - 1]; var b: Dictionary = rows[at]; var t: float = (frame - a.frame) / (b.frame - a.frame); return {"x": a.x + (b.x - a.x) * t, "z": a.z + (b.z - a.z) * t, "rot": a.rot + _wrap(b.rot - a.rot) * t}
	var pins: Array = JS.list(JS.field(c.get("layer"), "waypoints"))
	if c.get("model") != PROXY or pins.is_empty() or frame <= 0: return own
	var was := {"frame": 0.0, "x": c.x, "z": c.z}; var out := own
	for pin: Dictionary in pins:
		var dx: float = pin.x - was.x; var dz: float = pin.z - was.z; var turn: Variant = pin.get("heading")
		if turn == null: turn = atan2(dx, dz) * 180.0 / PI if dx or dz else out.rot
		var w := minf(1.0, (frame / 24.0 - was.frame / 24.0) / (pin.frame / 24.0 - was.frame / 24.0)); out = {"x": was.x + dx * w, "z": was.z + dz * w, "rot": turn}
		if frame <= pin.frame: return out
		was = pin
	return out
## The people a shot is about. Nobody who is hidden or gone becomes somebody else.
static func subjects(shot: Variant, cast: Dictionary) -> Array:
	var people: Array = JS.list(cast.get("characters")); var things: Array = JS.list(cast.get("objects")); var ids: Array = JS.list(JS.field(shot, "subjectIds")); var out := []; var active: Variant = cast.get("activeId")
	if ids.is_empty(): ids = [active] if JS.truthy(active) else []
	for i in ids.size():
		if ids.find(ids[i]) < i: continue
		for c: Dictionary in people: if c.id == ids[i] and not Things.is_hidden(c, things, people): out.append(c); break
	return out
static func _take(c: Dictionary, cast: Dictionary) -> Variant: var f: Variant = cast.get("take_of"); return f.call(c) if f is Callable else null
## How large the body is that a take's numbers are of: one made for a smaller or larger body than its rig's names the size (clay_motion3.gd source.size).
static func _size(take: Variant) -> float: var k: Variant = JS.field(JS.field(take, "source"), "size"); return float(k) if JS.is_num(k) and k > 0.0 else 1.0
static func _carry(c: Dictionary, frame: float, cast: Dictionary) -> Variant: var f: Variant = cast.get("carry"); return f.call(c.parent, frame) if f is Callable and JS.truthy(c.get("parent")) else null
static func _find(rows: Variant, id: Variant) -> Variant:
	for r: Variant in JS.list(rows): if r is Dictionary and r.id == id: return r
	return null
static func _out(c: Dictionary, v: Array) -> Array: var a := float(Rec.opt(c, "rot", 0.0)) * PI / 180.0; var k := body_scale(c); return [c.x + (v[0] * cos(a) + v[2] * sin(a)) * k, float(Rec.opt(c, "y", 0.0)) + v[1] * k, c.z + (-v[0] * sin(a) + v[2] * cos(a)) * k]
## Where a camera looks for somebody or something at a frame, {x, y, z}: the chest, or the middle of a thing on its way; null when there is none of that id.
static func aim_point(id: Variant, frame: float, cast: Dictionary) -> Variant:
	var c: Variant = _find(cast.get("characters"), id)
	if c != null:
		var take: Variant = _take(c, cast)
		if JS.field(take, "hips") != null: var h := Take.hips_at(take, Take.frame_of(take, frame)); var k := _size(take); var p := _out(c, [h.x / k, h.y / k + HIPS_TO_CHEST, h.z / k]); return {"x": p[0], "y": p[1], "z": p[2]}
		var at := placed(c, frame)
		if take is Dictionary: var root: Variant = Sample.at({"frameCount": take.get("frames"), "motion": take}, null, frame).subject; at = root if root != null else at
		return {"x": at.x, "y": float(Rec.opt(c, "y", 0.0)) + CHEST * Move.SUBJECT * body_scale(c), "z": at.z}
	var o: Variant = _find(cast.get("objects"), id)
	if o == null: return null
	var on := Way.sample(o.get("path"), frame, {"frameCount": cast.get("frameCount"), "fps": cast.get("fps")}); var p: Dictionary = on if on.size() else o; return {"x": p.x, "y": p.y + float(Rec.opt(o, "height", 0.0)) * float(Rec.opt(o, "scaleY", 1.0)) / 2.0, "z": p.z}
## The middle of a shot's people at a frame, {x, y, z, rot (of the first)}, or null.
static func center(shot: Variant, frame: float, cast: Dictionary) -> Variant:
	var who := subjects(shot, cast); var sum := [0.0, 0.0, 0.0]
	if who.is_empty(): return null
	for c: Dictionary in who:
		var p: Dictionary = aim_point(c.id, frame, cast); var v := [p.x, float(Rec.opt(c, "y", 0.0)), p.z]; var m: Variant = _carry(c, frame, cast)
		if m != null: v = M4.at(m, v)
		for k in 3: sum[k] += v[k]
	var n := who.size(); return {"x": sum[0] / n, "y": sum[1] / n, "z": sum[2] / n, "rot": float(Rec.opt(placed(who[0], frame), "rot", 0.0))}
## The joints of somebody at a frame in the world, three numbers each, from the take; empty without one.
static func body(c: Dictionary, frame: float, cast: Dictionary) -> PackedFloat64Array:
	var out := PackedFloat64Array(); var take: Variant = _take(c, cast)
	if not take is Dictionary or take.get("hips") == null or take.get("rot") == null or not take.get("bones") is Array: return out
	var sk: Variant = Rigs.skeleton_for(str(Rec.opt(take, "rig", c.get("model"))))
	if sk == null or sk.names.size() != take.bones.size(): return out
	var state: Variant = Take.pose(take, sk, Take.frame_of(take, frame)); var m: Variant = _carry(c, frame, cast); var k := _size(take)
	for j: int in sk.subtree[sk.index.Hips]:
		var q: Vector3 = state.P[j]; var p := _out(c, [q.x / k, q.y / k, q.z / k])
		out.append_array(PackedFloat64Array(M4.at(m, p) if m != null else p))
	return out
## The joints of everybody a shot is about, or null when one of them has none.
static func bodies(frame: float, cast: Dictionary) -> Variant:
	var out := PackedFloat64Array()
	for c: Dictionary in subjects(Cuts.at(cast.get("shots"), frame), cast):
		var own := body(c, frame, cast)
		if own.is_empty(): return null
		out.append_array(own)
	return out if out.size() else null

# ---------------------------------------------------------------- the cameras
static func _aimed(aim: Dictionary, frame: int, o: Dictionary) -> Variant:
	if aim.get("point") != null: return aim.point
	var sum := {"x": 0.0, "y": 0.0, "z": 0.0}
	for id: Variant in aim.ids:
		var p: Variant = o.aim_at.call(id, frame)
		if p == null: return null
		for k: String in sum: sum[k] += p[k]
	for k: String in sum: sum[k] /= aim.ids.size()
	if aim.get("height") != null: sum.y = float(aim.height)
	return sum
static func _held(track: Array, from: int, dolly: bool, o: Dictionary) -> Array: return Hold.hold(track, range(track.size()).map(func(i: int) -> Variant: return o.body_at.call(from + i)), {"fovDeg": o.fov, "aspect": JS.field(o.film, "aspectRatio"), "dolly": dolly, "fps": o.fps})
## One shot before the angle of its rail head: {from, samples, rail (its length in m, 0 without one)} or {}.
static func _one(shot: Dictionary, cam: Dictionary, o: Dictionary) -> Dictionary:
	var start := int(shot.startFrame); var part: Array = o.track.slice(start, mini(o.track.size(), int(shot.endFrame) + 1)); var turn := float(o.yaw_of.call(shot)) * PI / 180.0; var rail: Variant = Follow.rail(cam.get("cameraRail")) if cam.mode == "rail" else null; var film := Move.film_of(o.film); var gaps := part.has(null)
	var lens: Variant = Lens.mm_to_fov(cam.focalMm, film[0], film[1]) * 180.0 / PI if rail != null and JS.truthy(cam.get("focalMm")) else null; var wide: float = film[1] if JS.is_num(film[1]) and film[1] > 0.0 else Lens.ASPECT; var half := tan(float(lens if lens != null else o.fov) * PI / 180.0 / 2.0) * wide
	var p: Dictionary = JS.dict(cam.get("followCam")).merged({"craneHeight": cam.get("craneHeight"), "dollyTiming": cam.get("dollyTiming"), "initialDir": {"x": sin(turn), "z": cos(turn)}}, true)
	if half > 0.0: p["lensHalfTan"] = half
	if rail == null: return {} if part.is_empty() or gaps else {"from": start, "samples": _held(Follow.loose(part, o.fps, p), start, true, o), "rail": 0.0}
	var s := Rail.resolve(cam.get("railFollow"), cam.get("cameraRail"), part.size()); var look: Variant = cam.get("aimTake")
	if s.kind == "too-short" and look != null and JS.field(cam.get("railFollow"), "mode") != "off":
		var last := mini(part.size() - 1, int(look.startFrame) + look.samples.size() - 1)
		if look.startFrame > last: return {}
		s = {"kind": "range", "startFrame": int(look.startFrame), "endFrame": last}
	if not s.kind in ["range", "legacy"]: return {}
	var from: int = start + s.startFrame; var aim: Variant = cam.get("aim"); var follows: bool = JS.field(cam.get("head"), "follow") != false; var points := []
	if aim != null: for i in range(from, start + s.endFrame + 1): points.append(_aimed(aim, i, o))
	var aimed := points.size() > 0 and not points.has(null)
	# a cast picked by hand that lost somebody holds still; one that was not turns to whom the shot follows
	if follows and not aimed and (gaps or JS.truthy(JS.field(aim, "picked"))): return {}
	var track: Array
	if aimed: track = Follow.on_rail(points, o.fps, rail, p.merged({"aimPerFrame": true, "distanceInfluence": 0.0, "pitchOffsetDeg": 0.0}, true))
	elif gaps: track = Follow.on_rail(range(from, start + s.endFrame + 1).map(func(_i: int) -> Dictionary: return {"x": rail.px[0], "z": rail.pz[0]}), o.fps, rail, p.merged({"distanceInfluence": 0.0}, true))
	else: track = Follow.on_rail(part.slice(s.startFrame, s.endFrame + 1), o.fps, rail, p)
	for each: Dictionary in track:
		if lens != null: each["fovDeg"] = lens
		if cam.get("rollDeg"): each["rollDeg"] = cam.rollDeg
	return {"from": from, "samples": track if aimed or not follows else _held(track, from, false, o), "rail": rail.length}
## The follow and rail cameras of all shots, a frame {pos, yaw, pitch, fovDeg?, rollDeg?, s?}; null where a shot has keys or its rail rests.
## o: {shots, track: a frame {x, z} or null, fps, film, fov (degrees), yaw_of: func(shot) -> degrees, aim_at: func(id, frame) -> {x, y, z} or null, body_at: func(frame) -> joints or null}
static func cameras(o: Dictionary) -> Array:
	var out := []; out.resize(o.track.size())
	for shot: Dictionary in o.shots:
		var cam := Block.create(shot.get("camera"))
		if cam.mode == "keys": continue
		var one := _one(shot, cam, o)
		for i in JS.list(one.get("samples")).size(): var s: Dictionary = one.samples[i]; out[one.from + i] = Head.apply(s, cam.get("head"), Head.turn_at(cam.get("craneHeight"), s.s / one.rail)) if one.rail > 0.0 else s
	return out
## Everything Sample.at needs of a film whose shots and people are in `cast`.
static func scene(cast: Dictionary, film := {"sensorId": Lens.FORMAT, "aspectRatio": Lens.ASPECT}, fov := 45.0) -> Dictionary:
	var n := maxi(1, int(cast.get("frameCount", 1))); var shots: Array = JS.list(cast.get("shots")); var track := range(n).map(func(f: int) -> Variant: return center(Cuts.at(shots, f), f, cast)); var active: Variant = _find(cast.get("characters"), cast.get("activeId")); var out := {"frameCount": n, "fps": cast.fps, "fovDeg": fov, "filmback": film, "subject": active, "cameraAnchor": active, "cameraAnchorTrack": track}
	if active != null: out["motion"] = _take(active, cast)
	var yaw := func(shot: Dictionary) -> float: var c: Variant = center(shot, shot.startFrame, cast); return c.rot if c != null else 0.0
	out["cameraTrack"] = cameras({"shots": shots, "track": track, "fps": float(cast.fps), "film": film, "fov": fov, "yaw_of": yaw, "aim_at": func(id: Variant, f: int) -> Variant: return aim_point(id, f, cast), "body_at": func(f: int) -> Variant: return bodies(f, cast)}); return out

# ---------------------------------------------------------------- keys that halt
## The frames of keys where a move stops although it goes on the same way.
static func key_stops(keys: Variant) -> Array:
	var k := JS.list(keys); var steps := []; var out := []
	for i in range(1, k.size()): var a: Dictionary = k[i - 1].framing; var b: Dictionary = k[i].framing; steps.append([b.pos.x - a.pos.x, b.pos.y - a.pos.y, b.pos.z - a.pos.z, Move.arc(a.yaw, b.yaw), b.pitch - a.pitch, (b.fovDeg - a.fovDeg) * PI / 180.0])
	var dot := func(u: Array, v: Array) -> float: return range(6).reduce(func(s: float, i: int) -> float: return s + u[i] * v[i], 0.0)
	for i in range(1, k.size() - 1):
		var u: Array = steps[i - 1]; var v: Array = steps[i]; var lu := sqrt(dot.call(u, u)); var lv := sqrt(dot.call(v, v))
		if not k[i - 1].get("ease") in ["linear", "easeIn"] and not k[i].get("ease") in ["linear", "easeOut"] and lu > 0.02 and lv > 0.02 and dot.call(u, v) > 0.5 * lu * lv: out.append(k[i].frame)
	return out
static func key_warnings(shot: Dictionary) -> Array:
	var stops := key_stops(shot.get("cameraKeys"))
	if stops.is_empty(): return []
	var text := "Camera stops at keys %s%s (keys ease in/out); use a rail (shot.setCameraRail) or 2 keys." % [JS.joined(stops.slice(0, 4), ", "), " +%d" % (stops.size() - 4) if stops.size() > 4 else ""]
	return [{"code": "CAMERA_KEY_STOPS", "id": shot.id, "count": stops.size(), "message": Rec.cut(text, 120)}]
