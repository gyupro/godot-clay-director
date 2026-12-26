extends RefCounted
## The list of shots as an OpenTimelineIO timeline, for an editing program: a clip a shot, a gap where there is none, and in each clip what its camera is at its first
## frame, the lens, the range and where everybody and everything stands.   Ported from CozyClay 3.3.10: src/otio.js.   License: AGPL-3.0-or-later (godot_clay).
## scene: sample.gd's, and name, characters, objects, activeCharacterId, blocking (where everybody stands, when the caller knows it).
## A refusal: {error}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Sample := preload("res://addons/godot_clay/shots/sample.gd")
const FPS := 24

static func _time(v: float) -> Dictionary: return {"OTIO_SCHEMA": "RationalTime.1", "rate": FPS, "value": v}
static func _range(long: float) -> Dictionary: return {"OTIO_SCHEMA": "TimeRange.1", "duration": _time(long), "start_time": _time(0)}          # an item lies where the ones before it end
static func _word(v: Variant) -> Variant: return v if v is String else null
static func _filled(v: Variant, other: Variant) -> Variant: return Rec.trim(v) if v is String and Rec.trim(v) != "" else other
static func _called(shot: Dictionary, other: Variant) -> String: return JS.text(Rec.opt(shot, "name", Rec.opt(shot, "id", other)))
static func _wrong(shot: Variant, n: int) -> String:
	if not shot is Dictionary or not JS.is_int(shot.get("startFrame")) or not JS.is_int(shot.get("endFrame")): return "Shot %d needs integer startFrame/endFrame" % n
	return "Shot %d has an invalid frame range" % n if shot.startFrame < 0 or shot.endFrame < shot.startFrame else ""

static func _people(scene: Dictionary) -> Array:
	if scene.get("characters") is Array: return scene.characters
	return JS.list(JS.field(scene.get("stage"), "characters"))
## Where everybody and everything stands at a frame.
static func blocking(scene: Dictionary, frame: float) -> Array:
	if scene.get("blocking") is Array: return scene.blocking.duplicate(true)
	var all := _people(scene); var who := all.filter(func(c: Variant) -> bool: return JS.truthy(c) and not (JS.field(c, "hidden") is bool and c.hidden)); var things: Array = JS.list(scene.get("objects")); var out := []
	var on := 0
	if scene.get("activeCharacterId") is String: on = -1; for i in who.size(): if on < 0 and JS.field(who[i], "id") is String and who[i].id == scene.activeCharacterId: on = i
	for i in who.size():
		var c: Dictionary = who[i]; var track: Variant = Rec.opt(c, "subjectTrack", scene.get("subjectTrack") if i == on else null); var motion: Variant = Rec.opt(c, "sessionMotion", Rec.opt(c, "motion", scene.get("motion") if i == on else null))
		var at: Variant = Sample.at({"subject": c, "subjectTrack": track, "motion": motion}.merged({"frameCount": scene.frameCount} if scene.has("frameCount") else {}), null, frame).subject; var known: bool = at != null and JS.is_num(at.x) and JS.is_num(at.z)
		out.append({"kind": "character", "id": c.id if c.get("id") is String else "character-%d" % (i + 1), "model": _word(c.get("model")), "subject": _word(c.get("subject")), "pos": {"x": at.x if known else Rec.finite(c, "x", 0.0), "y": Rec.finite(c, "y", 0.0), "z": at.z if known else Rec.finite(c, "z", 0.0)}, "yawDeg": Rec.finite(c, "rot", 0.0), "scale": Rec.finite(c, "scale", 1.0)})
	var shown := things.filter(func(o: Variant) -> bool: return JS.truthy(o) and not Things.is_hidden(o, things, all))
	for i in shown.size():
		var o: Dictionary = shown[i]; out.append({"kind": "object", "id": o.id if o.get("id") is String else "object-%d" % (i + 1), "name": _word(o.get("name")), "renderer": _word(o.get("renderer")), "pos": {"x": Rec.finite(o, "x", 0.0), "y": Rec.finite(o, "y", 0.0), "z": Rec.finite(o, "z", 0.0)},
			"rotationDeg": {"x": Rec.finite(o, "rotX", 0.0), "y": Rec.finite(o, "rot", 0.0), "z": Rec.finite(o, "rotZ", 0.0)}, "scale": {"x": Rec.finite(o, "scaleX", 1.0), "y": Rec.finite(o, "scaleY", 1.0), "z": Rec.finite(o, "scaleZ", 1.0)}})
	return out
## What a program needs to know of a shot: {camera (at its first frame), lens, range, blocking}.
static func facts(scene: Dictionary, shot: Variant) -> Dictionary:
	var bad := _wrong(shot, 1)
	if bad != "": return {"error": bad}
	var camera: Variant = Sample.at(scene, shot, shot.startFrame).camera
	if camera == null: return {"error": "Shot %s has no camera at frame %s" % [_called(shot, 1), JS.num(shot.startFrame)]}
	return {"camera": camera, "lens": {"focalMm": camera.focalMm, "sensorId": camera.sensorId, "verticalApertureMm": Lens.used_height(camera.sensorId, JS.field(scene.get("filmback"), "aspectRatio"))}, "range": {"startFrame": shot.startFrame, "endFrame": shot.endFrame, "fps": FPS}, "blocking": blocking(scene, shot.startFrame)}

## The timeline as a record.
static func timeline(scene: Dictionary, shots: Variant, name: Variant = null) -> Dictionary:
	var list: Array = JS.list(shots); var items := []; var reached := 0
	for i in list.size():
		var bad := _wrong(list[i], i + 1)
		if bad != "": return {"error": bad}
	for shot: Dictionary in JS.sorted_by(list, func(s: Dictionary) -> float: return s.startFrame):
		if shot.startFrame < reached: return {"error": "Shot %s overlaps an earlier shot" % _called(shot, "?")}
		if shot.startFrame > reached: items.append({"OTIO_SCHEMA": "Gap.1", "effects": [], "markers": [], "enabled": true, "metadata": {}, "name": "Gap %d-%d" % [reached, shot.startFrame - 1], "source_range": _range(shot.startFrame - reached)})
		var of := facts(scene, shot)
		if of.has("error"): return of
		items.append({"OTIO_SCHEMA": "Clip.1", "effects": [], "markers": [], "enabled": true, "media_reference": {"OTIO_SCHEMA": "MissingReference.1", "available_range": null, "metadata": {}, "name": null}, "metadata": {"cozyclay": of}, "name": _filled(shot.get("name"), "Shot"), "source_range": _range(shot.endFrame - shot.startFrame + 1)})
		reached = int(shot.endFrame) + 1
	var track := {"OTIO_SCHEMA": "Track.1", "children": items, "effects": [], "kind": "Video", "markers": [], "enabled": true, "metadata": {}, "name": "Shots", "source_range": null}
	return {"OTIO_SCHEMA": "Timeline.1", "metadata": {"cozyclay": {"metersPerUnit": 1, "upAxis": "Y", "fps": FPS, "startTimecode": "00:00:00:00"}}, "name": _filled(name, _filled(scene.get("name"), "CozyClay Cut List")), "global_start_time": _time(0),
		"tracks": {"OTIO_SCHEMA": "Stack.1", "children": [track], "effects": [], "markers": [], "enabled": true, "metadata": {}, "name": "tracks", "source_range": null}}
## A record as JSON over several lines, two spaces a step.
static func lines(v: Variant, before := "") -> String:
	var more := before + "  "
	if v is Array and v.size(): return "[\n%s\n%s]" % [",\n".join(PackedStringArray(v.map(func(x: Variant) -> String: return more + lines(x, more)))), before]
	if v is Dictionary and v.size(): return "{\n%s\n%s}" % [",\n".join(PackedStringArray(v.keys().map(func(k: Variant) -> String: return "%s%s: %s" % [more, Rec.quote(str(k)), lines(v[k], more)]))), before]
	return Rec.json(v)
## The .otio file, or {error}.
static func text(scene: Dictionary, shots: Variant, name: Variant = null) -> Variant: var t := timeline(scene, shots, name); return t if t.has("error") else lines(t) + "\n"
