extends RefCounted
## What a picture of a shot says about the shot it comes from: lens, shape, who is in it, what moves the camera, the frames; and what somebody is called.
## Ported from CozyClay 3.3.10: src/shot-meta.js, character-name.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
## What a body is called as long as nobody has written who it is.
const BODIES := {"y-bot-tpose": "Y Bot (old)", "x-bot-tpose": "Cube figure", "proxy-figure": "Capsule figure"}

## A person's name: who it is as it was written (`subject`), else its body and the end of its id.
static func name_of(c: Variant) -> String:
	var who: Variant = JS.field(c, "subject"); var said := Rec.trim(who) if who is String else ""
	if said != "": return said
	var id: String = c.id if JS.field(c, "id") is String else ""; var model: Variant = JS.field(c, "model"); var body: Variant = BODIES[model] if model is String and BODIES.has(model) else Rec.opt(JS.dict(JS.field(c, "rigImport")), "name", "Character")
	return Rec.trim("%s %s" % [body, RegEx.create_from_string("^(char|character)-").sub(id, "")])
## A person as a prompt describes them.
static func described(who: Variant) -> String: return who if who is String and Rec.trim(who) != "" else "a person"
static func _num(v: Variant) -> Variant: return v if JS.is_num(v) else null
static func _first(a: Variant, b: Variant) -> Variant: return a if JS.is_num(a) else _num(b)
static func _filled(v: Variant) -> Variant: return v if v is String and v != "" else null

## o: {shot, stage: {keyLight}, cast (people), fps, aspectKey ("16:9"), size: {width, height}, frame, shotIndex, lens: {focalMm, fovDeg} (for a shot whose camera has none)}, all of it optional.
static func of(o := {}) -> Dictionary:
	var shot: Variant = o.get("shot"); var cam: Variant = JS.field(shot, "camera"); var lens: Variant = o.get("lens"); var size: Variant = o.get("size"); var i: Variant = o.get("shotIndex"); var rail: Variant = JS.field(cam, "railFollow")
	return {"focalMm": _first(JS.field(cam, "focalMm"), JS.field(lens, "focalMm")), "fovDeg": _first(JS.field(cam, "fovDeg"), JS.field(lens, "fovDeg")), "aspect": _filled(o.get("aspectKey")), "size": {"width": _num(JS.field(size, "width")), "height": _num(JS.field(size, "height"))},
		"cameraMove": {"dolly": JS.truthy(JS.field(cam, "dollyTiming")), "crane": JS.truthy(JS.field(cam, "craneHeight")), "rail": JS.truthy(rail) and not (JS.field(rail, "mode") is String and rail.mode == "off")}, "keyLight": JS.field(o.get("stage"), "keyLight"),
		"cast": JS.list(o.get("cast")).map(func(c: Variant) -> Dictionary: return {"name": Rec.opt(JS.dict(c), "name", name_of(c) if JS.truthy(c) else null), "model": JS.field(c, "model")}),
		"frameRange": {"start": _num(JS.field(shot, "startFrame")), "end": _num(JS.field(shot, "endFrame"))}, "fps": _num(o.get("fps")), "shotIndex": i if JS.is_int(i) and i >= 0 else null, "shotTitle": _filled(JS.field(shot, "name")), "targetModel": JS.field(shot, "targetModel"), "frame": _num(o.get("frame"))}
