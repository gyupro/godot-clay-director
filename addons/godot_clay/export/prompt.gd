extends RefCounted
## The words that go with a picture or a clip to an AI image or video model: a list of lines about one shot, and the paragraph for its first frame.
## Ported from CozyClay 3.3.10: src/shot-prompt.js, prompt-cast.js, workflow/shot-prompt-node.js, the prompt of App.jsx.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Block := preload("res://addons/godot_clay/shots/block.gd")
const Words := preload("res://addons/godot_clay/shots/words.gd")
const Direction := preload("res://addons/godot_clay/shots/direction.gd")
const Sample := preload("res://addons/godot_clay/shots/sample.gd")
const Meta := preload("res://addons/godot_clay/export/shot_meta.gd")
const STANDING := "standing relaxed with arms hanging naturally at their sides"
const SIDES := ["front", "front right", "right", "back right", "back", "back left", "left", "front left"]

static func lens_word(mm: Variant) -> String: return "normal" if not JS.is_num(mm) or mm <= 0.0 else "wide" if mm < 35.0 else "normal" if mm <= 50.0 else "long"
static func lens_word_of_fov(fov: Variant, sensor: Variant = Lens.FORMAT, aspect: Variant = Lens.ASPECT) -> String: return lens_word(JS.round_i(Lens.fov_to_mm(fov * PI / 180.0, sensor, aspect) * 10.0) / 10.0) if JS.is_num(fov) and fov > 0.0 else "normal"
static func _light(l: Variant) -> String:
	if not JS.truthy(l): return "no key light, ambient fill"
	var up: Variant = JS.field(l, "elevationDeg"); var a: Variant = JS.field(l, "azimuthDeg"); var strong: Variant = JS.field(l, "intensity"); var from := []
	if JS.is_num(up): from.append("high" if up >= 50.0 else "low" if up <= 10.0 else "level")
	if JS.is_num(a): from.append(SIDES[JS.round_i(fmod(fmod(a, 360.0) + 360.0, 360.0) / 45.0) % 8])
	return "%s key light, %s" % [" ".join(PackedStringArray(from)) if from.size() else "even", "moderate" if not JS.is_num(strong) else "strong" if strong >= 0.8 else "moderate" if strong >= 0.35 else "dim"]
## The lines SHOT, LENS, CAMERA, LIGHT, CAST, LOOK and for a video MOTION. meta: shot_meta.gd's, and intent (the look in words); by_reference: the clip that goes with
## it already shows what the camera does.
static func shot(meta: Dictionary, target: Variant = "image", by_reference := true) -> String:
	var r: Variant = meta.get("frameRange"); var long := maxf(0.0, float(Rec.opt(r, "end", 0.0)) - float(Rec.opt(r, "start", 0.0)) + 1.0) / (float(meta.fps) if JS.truthy(meta.get("fps")) else 24.0); var mm: Variant = meta.get("focalMm"); var look := Rec.trim(meta.intent) if meta.get("intent") is String else ""; var by: Dictionary = JS.dict(meta.get("cameraMove"))
	var moves := [["dolly", "smooth dolly move"], ["crane", "gentle crane move"], ["rail", "sliding rail move"]].filter(func(m: Array) -> bool: return JS.truthy(by.get(m[0]))).map(func(m: Array) -> String: return m[1]); var cast := JS.joined(JS.list(meta.get("cast")).map(func(c: Variant) -> Variant: return JS.field(c, "name")), ", ")
	var lens := lens_word(mm) if JS.is_num(mm) and mm > 0.0 else lens_word_of_fov(meta.get("fovDeg"), meta.get("sensorId"), Lens.aspect_ratio(meta.get("aspect"))); var or_else := func(v: Variant, other: String) -> String: return JS.text(v) if JS.truthy(v) else other
	var out := [("SHOT: %s, %ss, %s" % [or_else.call(meta.get("shotTitle"), "untitled shot"), JS.num(JS.parse_number(JS.fixed(long, 2))), or_else.call(meta.get("aspect"), "")]).rstrip(Rec.BLANK), "LENS: %smm, %s shot" % [JS.text(mm) if meta.has("focalMm") else "undefined", lens],
		"CAMERA: " + ("follow the reference clip's framing and camera motion exactly" if by_reference else "; ".join(PackedStringArray(moves)) if moves.size() else "locked-off camera, no move"), "LIGHT: " + _light(meta.get("keyLight")), "CAST: " + (cast if cast != "" else "none"), "LOOK: " + (look if look != "" else "clay previs, neutral look")]
	if target is String and target == "video": out.append("MOTION: motion and blocking come from the reference; keep timing")
	return "\n".join(PackedStringArray(out))

## Everybody who shows, as words.gd compose takes them; nobody shows: only `other`.
static func subjects(people: Array, other: Variant = null) -> Array:
	var shown := people.filter(func(c: Variant) -> bool: return not (JS.field(c, "hidden") is bool and c.hidden)); var one := func(c: Variant) -> Dictionary: var p: Variant = JS.field(c, "pose"); return {"description": Meta.described(JS.field(c, "subject")), "posePhrase": STANDING if p == null else Rec.opt(p, "prompt", "")}
	return (shown if shown.size() else [other]).map(one)
## What the camera of a shot does from key to key, as words.gd move tells it. cast: direction.gd's.
static func moves(shot: Dictionary, cast: Dictionary, film: Variant, fps := 24.0) -> Array:
	var keys: Array = JS.list(shot.get("cameraKeys")); var out := []
	for i in keys.size() - 1: var who: Variant = Direction.center(shot, keys[i].frame, cast); out.append(Words.move(keys[i].framing, keys[i + 1].framing, who if who != null else {"x": 0.0, "z": 0.0, "rot": 0.0}, (keys[i + 1].frame - keys[i].frame) / fps, 1.8, film))
	return out
## The paragraph for a shot. o: {shot, scene (sample.gd's, for a camera that follows or rides), cast (direction.gd's), film, mode, model, environment, style, cameraMove, customMove, hasCharSheet, hasEnvSheet, aspect, active (who
## is described when nobody shows)}: the picture is the one of its first key or frame, and in a video the move is what the keys do.
static func paragraph(o: Dictionary) -> String:
	var shot: Dictionary = o.shot; var cast: Dictionary = o.cast; var film: Variant = o.get("film"); var video: bool = o.get("mode", "image") == "video"; var mode: String = Block.create(shot.get("camera")).mode; var keys: Array = JS.list(shot.get("cameraKeys")); var said := moves(shot, cast, film, cast.get("fps", 24.0)) if video and mode == "keys" and keys.size() > 1 else []
	var g: Variant = null if mode == "keys" else Sample.at(o.get("scene"), shot, shot.startFrame).camera; var who: Variant = Direction.center(shot, shot.startFrame, cast)
	if mode == "keys" and keys.size(): g = keys[0].framing
	var out := Block.only(o, ["mode", "model", "environment", "style", "cameraMove", "customMove", "hasCharSheet", "hasEnvSheet", "aspect"]); out["subjects"] = subjects(JS.list(cast.get("characters")), o.get("active"))
	if said.size(): out["shot"] = said[0].from; out["customMove"] = Words.move_phrase(said)
	else: out["shot"] = Words.picture(g.pos, who if who != null else {"x": 0.0, "z": 0.0, "rot": 0.0}, g.fovDeg * PI / 180.0, 1.8, film) if g != null else o.get("picture")
	if video and mode != "keys": out["customMove"] = "a continuous rail tracking move following the subject" if mode == "rail" else "a continuous follow-camera move maintaining the authored framing"
	if said.size() or video and mode != "keys": out["cameraMove"] = Words.CUSTOM
	return Words.compose(out)
