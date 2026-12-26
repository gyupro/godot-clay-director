extends RefCounted
## The keyframe pack of a shot for tools that take several references: first and last frame, the clip, the camera, the prompt and a note that says what each file is for.
## Ported from CozyClay 3.3.10: src/keyframe-pack.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Names := preload("res://addons/godot_clay/export/names.gd")
const Zip := preload("res://addons/godot_clay/export/zip.gd")
const Otio := preload("res://addons/godot_clay/export/otio.gd")

static func _slug(shot: Dictionary) -> String: return Names.slug(JS.text(shot.title) if shot.get("title") != null else "", "shot")
static func file(shot: Dictionary) -> String: return "cozyclay-shot-%s-%s.zip" % [JS.text(shot.index), _slug(shot)]
static func _note(shot: Dictionary, fps: float, last: bool, clip: bool, ext: String) -> String:
	var l := ["CozyClay keyframe pack - shot %s: %s" % [JS.text(shot.index), JS.said(shot, "title")], "Frame range %s-%s at %s fps." % [JS.text(shot.startFrame), JS.text(shot.endFrame), JS.num(fps)], "",
		"This pack is a multi-reference bundle for Seedance-style tools.", "Each file plays a distinct reference role:", "", "- first.png: identity reference. The first frame defines what the", "  subject and scene must look like when the shot begins."]
	l += ["- last.png: motion endpoint reference. The final frame pins where", "  the motion should land, constraining the generated trajectory."] if last else ["- last.png: not included. Without an endpoint the tool is free to", "  choose how the motion resolves."]
	l += ["- clip.%s: motion reference. The source clip carries the movement" % ext, "  the generated video should follow."] if clip else ["- clip.%s: not included. Without a motion clip the tool must" % ext, "  invent the movement from the frames and prompt alone."]
	l += ["- camera.json: camera reference. The recorded camera move, fps, and", "  frame range to reproduce the framing over time.", "- prompt.txt: the text prompt describing the intended action.",
		"", "Not in this pack: the shot-wide depth video (blocking-depth.mp4) is a", "separate export - use Depth (mp4) in the export menu."]
	return "\n".join(PackedStringArray(l)) + "\n"
## o: {shot: {title, index, startFrame, endFrame}, fps, first, last (PNG bytes, last may be null), clip: {data, ext} or null, camera, prompt, folder?} -> [{name, data}]
static func entries(o: Dictionary) -> Array:
	var shot: Dictionary = o.shot; var last: Variant = o.get("last"); var clip: Variant = o.get("clip"); var dir: String = o.folder if o.get("folder") != null else "%s-%s" % [JS.text(shot.index), _slug(shot)]; var out := [{"name": dir + "/first.png", "data": o.first}]
	if last != null: out.append({"name": dir + "/last.png", "data": last})
	if clip != null: out.append({"name": "%s/clip.%s" % [dir, clip.ext], "data": clip.data})
	var camera: Dictionary = JS.dict(o.get("camera")).duplicate(); camera.merge({"fps": o.fps, "startFrame": shot.startFrame, "endFrame": shot.endFrame}, true)
	return out + [{"name": dir + "/camera.json", "data": Otio.lines(camera) + "\n"}, {"name": dir + "/prompt.txt", "data": JS.text(o.prompt) + "\n"}, {"name": dir + "/README.txt", "data": _note(shot, o.fps, last != null, clip != null, clip.ext if clip != null else "mp4")}]
static func build(o: Dictionary) -> PackedByteArray: return Zip.build(entries(o))
