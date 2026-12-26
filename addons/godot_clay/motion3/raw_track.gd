extends RefCounted
## CozyClay's encoded raw track (cozyclay.raw-track.v1): a motion that was written joint by joint and not compiled from keys, as a project file keeps it at
## motionTake.spec.raw: every bone's local quaternion and the world hips per frame, and the tracks of what the character moves, as little-endian Float32 in
## base64. scale (1 when left out): the track is of a body of that scale, its numbers in that body's units; object tracks are world metres.
##   decode(encoded, sk)            a raw track {schema, fps, frameCount, rig, bones, rot, hips, objects, placement, spec, scale?}, or {error}
##   encode(raw)                    the same written back
##   placed(raw, placement, meta)   the take (take.gd) of a character placed there, on the unit body, with `scale` when it is not 1
## Ported from CozyClay 3.3.10 src/motion-v4/track/codec.js and literal.js placedTake (AGPL-3.0-or-later).

const JS := preload("res://addons/godot_clay/motion3/js.gd")
const M := preload("res://addons/godot_clay/motion3/compiler/math.gd")
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const SCHEMA := "cozyclay.raw-track.v1"
const SPEC_SCHEMA := "cozyclay.motion-spec.v1"
const FPS := 24

static func _bad(reason: String) -> Dictionary: return {"error": "RAW_TRACK_INVALID: " + reason}

## base64 -> bytes, or a String that says what is wrong.
static func _bytes(text: Variant, what: String) -> Variant:
	if not text is String or text.length() % 4 or RegEx.create_from_string("^[A-Za-z0-9+/]*={0,2}$").search(text) == null: return "%s is not base64" % what
	return Marshalls.base64_to_raw(text) if text != "" else PackedByteArray()

## base64 -> exactly `count` finite numbers, or a String.
static func _floats(text: Variant, count: int, what: String) -> Variant:
	var bytes: Variant = _bytes(text, what); if bytes is String: return bytes
	if bytes.size() != count * 4: return "%s has %d bytes; %d floats need %d" % [what, bytes.size(), count, count * 4]
	var out: PackedFloat32Array = bytes.to_float32_array()
	for i in count: if not is_finite(out[i]): return "%s[%d] is not a finite number" % [what, i]
	return out

static func encode(raw: Dictionary) -> Dictionary:
	var objects := {}; var text := func(a: PackedFloat32Array) -> String: return Marshalls.raw_to_base64(a.to_byte_array())
	for id: String in raw.get("objects", {}):
		var t: Dictionary = raw.objects[id]; objects[id] = {"pos": text.call(t.pos), "quat": text.call(t.quat)} if t.get("pos") != null else {}
		if t.get("vis") != null: objects[id].vis = Marshalls.raw_to_base64(t.vis)
	var out := {"schema": SCHEMA, "rig": raw.rig, "fps": FPS, "frames": int(raw.frameCount), "bones": Array(raw.bones).duplicate(), "rot": text.call(raw.rot), "hips": text.call(raw.hips), "objects": objects}
	if raw.get("scale", 1.0) != 1.0: out.scale = raw.scale
	return out

static func decode(encoded: Variant, sk: Sk) -> Dictionary:
	if not encoded is Dictionary or not JS.same(encoded.get("schema"), SCHEMA): return _bad("schema must be \"%s\"" % SCHEMA)
	if not JS.same(encoded.get("rig"), sk.model): return _bad("rig is %s; the character's rig is %s" % [JS.raw(encoded, "rig"), sk.model])
	if not JS.is_num(encoded.get("fps")) or encoded.fps != FPS: return _bad("fps must be %d" % FPS)
	var frames: Variant = encoded.get("frames"); var B := sk.names.size(); var bones: Variant = encoded.get("bones")
	if not JS.is_int(frames) or frames < 1: return _bad("frames must be a positive integer")
	if not bones is Array or bones.size() != B or range(B).any(func(i: int) -> bool: return not JS.same(bones[i], sk.names[i])): return _bad("bones must be the %d %s bones in rig order" % [B, sk.model])
	if encoded.has("objects") and not encoded.objects is Dictionary: return _bad("objects must be an object")
	if encoded.has("scale") and not (JS.is_num(encoded.scale) and encoded.scale > 0): return _bad("scale must be a number over 0")
	var F := int(frames); var objects := {}; var rot: Variant = _floats(encoded.get("rot"), F * B * 4, "rot"); if rot is String: return _bad(rot)
	var hips: Variant = _floats(encoded.get("hips"), F * 3, "hips"); if hips is String: return _bad(hips)
	for id: String in encoded.get("objects", {}):
		var track: Variant = encoded.objects[id]; if not track is Dictionary or not (track.has("vis") or track.has("pos")): return _bad("objects.%s must be { pos, quat, vis? } or { vis }" % id)
		var out := {}; var vis: Variant = _bytes(track.vis, "objects.%s.vis" % id) if track.has("vis") else null; if vis is String: return _bad(vis)
		if vis != null and (vis.size() != F or Array(vis).any(func(v: int) -> bool: return v > 1)): return _bad("objects.%s.vis must be %d bytes of 0 or 1" % [id, F])
		if track.has("pos"):
			var pos: Variant = _floats(track.pos, F * 3, "objects.%s.pos" % id); if pos is String: return _bad(pos)
			var quat: Variant = _floats(track.get("quat"), F * 4, "objects.%s.quat" % id); if quat is String: return _bad(quat)
			out = {"pos": pos, "quat": quat}
		if vis != null: out.vis = vis
		objects[id] = out
	var raw := {"schema": Take.SCHEMA, "fps": FPS, "frameCount": F, "rig": sk.model, "bones": sk.names.duplicate(), "rot": rot, "hips": hips, "objects": objects, "placement": {"position": [0.0, 0.0, 0.0], "yaw": 0.0}, "spec": {"schema": SPEC_SCHEMA, "fps": FPS, "frames": F}}
	if encoded.get("scale", 1.0) != 1.0: raw.scale = float(encoded.scale)
	return raw

static func placed(raw: Dictionary, placement: Variant = null, meta := {}) -> Dictionary:
	var F: int = raw.frameCount; var B: int = raw.bones.size(); var h: int = raw.bones.find("Hips"); var yaw := float(JS.field(placement, "yaw")) if JS.is_num(JS.field(placement, "yaw")) else 0.0; var at := JS.list(JS.field(placement, "position"))
	at = range(3).map(func(i: int) -> float: return float(at[i]) if i < at.size() and JS.is_num(at[i]) else 0.0)
	# a track of a body of another scale is in units of that body: so is the placement it is taken from
	var s: float = raw.get("scale", 1.0); var origin := Vector3(at[0], at[1], at[2]) / s; var back := M.ry(-yaw); var rot: PackedFloat32Array = raw.rot.duplicate(); var hips := PackedFloat32Array(); hips.resize(F * 3); var objects := {}
	for f in F:
		var i := (f * B + h) * 4
		if yaw != 0.0: var q := M.quat_from_mat(back * Basis(Quaternion(rot[i], rot[i + 1], rot[i + 2], rot[i + 3]).normalized())); rot[i] = q.x; rot[i + 1] = q.y; rot[i + 2] = q.z; rot[i + 3] = q.w
		var p := back * (Vector3(raw.hips[f * 3], raw.hips[f * 3 + 1], raw.hips[f * 3 + 2]) - origin); for k in 3: hips[f * 3 + k] = p[k]
	for id: String in raw.objects:
		var t: Dictionary = raw.objects[id].duplicate(); if t.has("pos"): var world := PackedByteArray(); world.resize(F); world.fill(1); t.world = world
		objects[id] = t
	var out := {"schema": Take.SCHEMA, "fps": raw.get("fps", FPS), "frameCount": F, "rig": raw.rig, "bones": raw.bones.duplicate(), "rot": rot, "hips": hips, "objects": objects, "placement": {"position": at, "yaw": yaw}}
	if s != 1.0: out.scale = s
	out.merge(meta, true); return out
