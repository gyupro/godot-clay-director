extends RefCounted
## What goes with the blurred clip to a video model that takes one as a reference: what every shot's picture holds (who, where, how large, when it comes and
## goes, which way it moves), read from the scene through the shot's own camera, and the prompt that says it.
## Ported from CozyClay 3.3.10: src/ai-reference-scene.js, -prompt.js, -export.js, -beats.js (which frames), -pack.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Hold := preload("res://addons/godot_clay/shots/hold_body.gd")
const Words := preload("res://addons/godot_clay/shots/words.gd")
const Direction := preload("res://addons/godot_clay/shots/direction.gd")
const Sample := preload("res://addons/godot_clay/shots/sample.gd")
const Otio := preload("res://addons/godot_clay/export/otio.gd")
const Prompt := preload("res://addons/godot_clay/export/prompt.gd")
const ZIP := "cozyclay-ai-reference.zip"
const VIDEO := "reference.mp4"
const LONGEST := 30.0          # seconds a model takes as a reference
const CYCLE := 4          # of so many frames ..
const ON := 1          # .. so many are a light mosaic, the others a heavy blur
const LEAST := 0.05          # the share of the picture's height from which a thing is named
const PER_SECOND := 6.0
const MOVED := 0.3          # metres within a shot
const TOWARD := 0.75

static func _hundredth(v: float) -> float: return JS.round_i(v * 100.0) / 100.0
static func seconds(v: float) -> String: return JS.num(JS.round_i(v * 10.0) / 10.0)
static func _third(x: float) -> String: return "left" if x < -1.0 / 3.0 else "right" if x > 1.0 / 3.0 else "centre"

# ---------------------------------------------------------------- what a shot's picture holds
static func _seen(cam: Variant, points: PackedFloat64Array, aspect: float) -> Dictionary:
	if cam == null or points.is_empty(): return {}
	var b := Hold.box([cam.pos.x, cam.pos.y, cam.pos.z, cam.yaw, cam.pitch], points, tan(float(Rec.opt(cam, "fovDeg", 45.0)) * PI / 360.0), aspect)
	if b.is_empty(): return {}
	var x0 := clampf(b[0], -1.0, 1.0); var x1 := clampf(b[1], -1.0, 1.0); var y0 := clampf(b[2], -1.0, 1.0); var y1 := clampf(b[3], -1.0, 1.0); var c := [0.0, 0.0, 0.0]
	for i in points.size(): c[i % 3] += points[i]
	for k in 3: c[k] /= points.size() / 3
	var x: float = c[0] - cam.pos.x; var y: float = c[1] - cam.pos.y; var z: float = c[2] - cam.pos.z
	return {"share": (y1 - y0) / 2.0 if x1 > x0 and y1 > y0 else 0.0, "x": (x0 + x1) / 2.0, "raw_x": (b[0] + b[1]) / 2.0, "raw_y": (b[2] + b[3]) / 2.0, "far": sqrt(x * x + y * y + z * z), "c": c}
# the edge of the picture past which a thing is, or `other` when it was behind the lens
static func _edge(s: Dictionary, other: String) -> String:
	if s.is_empty(): return other
	return ("left" if s.raw_x < 0.0 else "right") if absf(s.raw_x) >= absf(s.raw_y) else "bottom" if s.raw_y < 0.0 else "top"
## o: {startFrame, endFrame, fps, aspect, camera_at: func(frame) -> {pos, yaw, pitch, fovDeg} or null, entities: [{id, name, kind: "character" | "object", points_at: func(frame) ->
## points that bound it, three numbers each}]}. One row for each thing that shows, people first, then the largest: {id, name, kind, peak, spans}.
static func scene(o: Dictionary) -> Array:
	var fps: float = o.get("fps", 24.0); var last: int = o.endFrame; var frames := range(int(o.startFrame), last, maxi(1, JS.round_i(fps / PER_SECOND))) + [last]; var cams := frames.map(o.camera_at); var out := []; var n := frames.size()
	for e: Dictionary in o.get("entities", []):
		var at := range(n).map(func(i: int) -> Dictionary: return _seen(cams[i], Hold.joints(e.points_at.call(frames[i])), o.get("aspect", 16.0 / 9.0))); var on := []; var spans := []; var peak := 0.0
		# large enough to read it counts, and it goes on counting while any of it is still in the picture: somebody who crouches has not left
		for i in n: on.append(not at[i].is_empty() and (at[i].share >= LEAST or i > 0 and on[i - 1] and at[i].share > 0.0)); peak = maxf(peak, at[i].get("share", 0.0))
		var i := 0
		while i < n:
			if not on[i]: i += 1; continue
			var j := i; var most: float = at[i].share
			while j + 1 < n and on[j + 1]: j += 1; most = maxf(most, at[j].share)
			var a: Dictionary = at[i]; var b: Dictionary = at[j]; var moving := sqrt(pow(b.c[0] - a.c[0], 2.0) + pow(b.c[2] - a.c[2], 2.0)) >= MOVED; var nearer: float = b.far / a.far if a.far > 1e-6 else 1.0; var from := _third(a.x); var to := _third(b.x); var across: Variant = null; var depth: Variant = null
			if moving and from != "centre" and to != "centre" and from != to: across = "left-to-right" if b.x > a.x else "right-to-left"
			if moving: depth = "toward" if nearer <= TOWARD else "away" if nearer >= 1.0 / TOWARD else null
			spans.append({"fromS": _hundredth(frames[i] / fps), "toS": _hundredth((frames[j + 1] if j + 1 < n else last + 1) / fps), "enters": _edge(at[i - 1], "appears") if i > 0 else null, "leaves": _edge(at[j + 1], "disappears") if j + 1 < n else null, "from": from, "to": to,
				"size": "large" if most >= 0.5 else "mid-size" if most >= 0.2 else "small", "moving": moving, "across": across, "depth": depth}); i = j + 1
		if spans.size(): out.append({"id": e.id, "name": e.name, "kind": e.kind, "peak": _hundredth(peak), "spans": spans})
	return JS.sorted_by(out, func(r: Dictionary) -> float: return (0.0 if r.kind == "character" else 10.0) - r.peak)
static func _clause(name: String, s: Dictionary, whole: bool) -> String:
	var said := []
	if s.enters != null: said.append("appears at %s s" % seconds(s.fromS) if s.enters == "appears" else "enters from the %s at %s s" % [s.enters, seconds(s.fromS)])
	if s.across != null: said.append("moves across the frame from " + ("left to right" if s.across == "left-to-right" else "right to left"))
	elif s.moving and s.from != s.to: said.append("moves from the %s to the %s of the frame" % [s.from, s.to])
	elif s.enters == null: said.append("is %s%s" % ["in the centre of the frame" if s.from == "centre" else "on the %s of the frame" % s.from, ", %s in frame, for the whole shot" % s.size if whole and not s.moving else ""])
	if s.depth != null: said.append("comes toward the camera" if s.depth == "toward" else "moves away from the camera")
	if s.leaves != null: said.append("is gone at %s s" % seconds(s.toS) if s.leaves == "disappears" else "leaves on the %s at %s s" % [s.leaves, seconds(s.toS)])
	var last: String = said.pop_back(); return "%s %s" % [name, "%s and %s" % [", ".join(PackedStringArray(said)), last] if said.size() else last]
## The same in sentences: one for everybody and everything that moves, comes or goes; what only stands there is named once at the end.
static func scene_text(rows: Array) -> String:
	var out := []; var still := []
	for r: Dictionary in rows:
		var one: Dictionary = r.spans[0]; var whole: bool = r.spans.size() == 1 and one.enters == null and one.leaves == null
		if r.kind == "object" and whole and not one.moving:
			if not r.name in still: still.append(r.name)
			continue
		for s: Dictionary in r.spans: var t := _clause(r.name, s, whole); out.append(t.left(1).to_upper() + t.substr(1) + ".")
	if still.size(): out.append("Also in frame: %s." % ", ".join(PackedStringArray(still)))
	return " ".join(PackedStringArray(out))

# ---------------------------------------------------------------- the prompt
## o: {shots ({name, startFrame, endFrame, caption}), fps, cast (names, in the order of their pictures), shotCameras ({phrase, focalMm} a shot), setting (the place in words), shotScenes (`scene` a shot)}
static func facts(o: Dictionary) -> Dictionary:
	var fps: float = o.get("fps", 24.0); var shots: Array = JS.list(o.get("shots")); var cams: Array = JS.list(o.get("shotCameras")); var seen: Array = JS.list(o.get("shotScenes")); var rows := []; var place: Variant = o.get("setting")
	for i: int in JS.sorted_by(range(shots.size()), func(k: int) -> float: return shots[k].startFrame):
		var s: Dictionary = shots[i]; var cam: Dictionary = JS.dict(cams[i]) if i < cams.size() else {}; var mm: Variant = cam.get("focalMm") if JS.is_num(cam.get("focalMm")) else null; var said: String = cam.phrase if cam.get("phrase") is String else ""; var name: Variant = s.get("name"); var does: Variant = s.get("caption")
		rows.append({"index": rows.size() + 1, "title": name if name is String else "Shot %d" % (rows.size() + 1), "startS": _hundredth(s.startFrame / fps), "endS": _hundredth((s.endFrame + 1) / fps), "focalMm": JS.round_i(mm) if mm != null else null, "lens": Prompt.lens_word(mm) if mm != null else null,
			"camera": said if said != "" else "static, locked-off shot", "moving": said != "" and not said.begins_with("static"), "action": Rec.trim(does) if does is String else "", "inFrame": JS.list(seen[i]) if i < seen.size() else []})
	return {"fps": fps, "durationS": rows[-1].endS if rows.size() else 0, "cuts": rows.slice(1).map(func(r: Dictionary) -> float: return r.startS), "cast": JS.list(o.get("cast")).filter(func(n: Variant) -> bool: return n is String and Rec.trim(n) != "").map(Rec.trim), "setting": Rec.trim(place) if place is String else "", "shots": rows}
static func _sentence(t: String) -> String: var s := Rec.trim(t); return s if s == "" or s.right(1) in [".", "!", "?"] else s + "."
static func _filled(list: Array, by: String) -> String: return by.join(PackedStringArray(list.filter(func(t: String) -> bool: return t != "")))
static func text(f: Dictionary) -> String:
	var moving: bool = f.shots.any(func(s: Dictionary) -> bool: return s.moving); var many: int = f.shots.size(); var out := []; var shape := ""; var lines := []
	if f.cast.size(): out.append("%s Use these images only for faces and clothes, not their poses or backgrounds." % " ".join(PackedStringArray(range(f.cast.size()).map(func(i: int) -> String: return "@img%d is %s." % [i + 1, f.cast[i]]))))
	out.append("@vid1 is a badly compressed low-resolution copy of the film. Its square pixel blocks and blur are compression damage, not part of the scene. Recover the original film behind it: same camera moves, same cuts, same timing, and the same actions of the people and vehicles. The damage also wiped out most of the place around them, so the buildings, walls and objects in the copy are only rough placeholders; fill the place in fully as a real, lived-in location.")
	if many > 1: shape = "The film has %d shots%s." % [many, ", and the camera keeps moving inside each one" if moving else ""]
	elif moving: shape = "The film is one shot, and the camera keeps moving."
	out.append(_filled([_sentence(f.setting), shape], " "))
	for s: Dictionary in f.shots:
		var head := "%s %d (%s-%s s)%s, %s%s." % ["Cut to shot" if lines.size() else "Shot", s.index, seconds(s.startS), seconds(s.endS), ", %smm" % JS.num(s.focalMm) if JS.truthy(s.focalMm) else "", "one continuous move: " if s.moving else "", s.camera]; lines.append(_filled([head, _sentence(s.action), scene_text(s.inFrame)], " "))
	return _filled(out + [" ".join(PackedStringArray(lines)), "Real live-action footage shot on 35mm film, natural light, visible film grain. No on-screen text."], "\n\n")

# ---------------------------------------------------------------- read from a scene
static func _name(c: Dictionary, i: int) -> String: var who: Variant = c.get("subject"); var said := Rec.trim(who) if who is String else ""; return said if said != "" else "Character %d" % (i + 1)
static func _box(x: float, z: float, w: float, y0: float, y1: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for sx: float in [-w, w]: for sz: float in [-w, w]: for y: float in [y0, y1]: out.append_array(PackedFloat64Array([x + sx, y, z + sz]))
	return out
## "N_Seoul_Tower" -> "N Seoul Tower", "TurbineVent 3" -> "Turbine Vent"
static func spoken(name: String) -> String:
	var t := name.replace("_", " ")
	for r: Array in [["([a-z])([A-Z])", "$1 $2"], ["[\\s\\x{00a0}\\x{feff}]+\\d+$", ""], ["[\\s\\x{00a0}\\x{feff}]+", " "]]: t = RegEx.create_from_string(r[0]).sub(t, r[1], true)
	return Rec.trim(t)
# still called what the menu calls its shape, with or without a number
static func _by_menu(name: String) -> bool: return RegEx.create_from_string("[\\s\\x{00a0}\\x{feff}]+\\d+$").sub(Rec.trim(name), "") in Things.menu().map(func(e: Dictionary) -> String: return e.label) + ["Cutout", "Model", "Sculpt"]
## What can be named in a picture: everybody who is not hidden with the joints of the take (or a box as tall), and every thing or group of things that somebody has given a
## name of its own. cast: direction.gd's.
static func entities(cast: Dictionary) -> Array:
	var things: Array = JS.list(cast.get("objects")); var people: Array = JS.list(cast.get("characters")); var out := []; var by_id := {}; var groups := {}
	for o: Dictionary in things: by_id[o.id] = o
	for i in people.size():
		var c: Dictionary = people[i]
		if Things.is_hidden(c, things, people): continue
		out.append({"id": c.id, "name": Rec.trim(_name(c, i).get_slice(",", 0)), "kind": "character", "points_at": func(f: float) -> PackedFloat64Array:
			var joints := Direction.body(c, f, cast); var at: Variant = Direction.aim_point(c.id, f, cast) if joints.is_empty() else null; var k := Direction.body_scale(c); var y := float(Rec.opt(c, "y", 0.0)); return joints if at == null else _box(at.x, at.z, 0.25 * k, y, y + 1.8 * k)})
	for o: Dictionary in things:
		if Things.is_empty(o) or o.get("renderer") is String and o.renderer == "text" or Things.is_hidden(o, things, people): continue
		var root := o
		for guard in 64: if JS.truthy(root.get("parent")) and by_id.has(root.parent): root = by_id[root.parent]
		groups.get_or_add(root.id, {"root": root, "parts": []}).parts.append(o)
	for g: Dictionary in groups.values():
		if not g.root.get("name") is String or _by_menu(g.root.name) or spoken(g.root.name) == "": continue
		var parts: Array = g.parts; out.append({"id": g.root.id, "name": spoken(g.root.name), "kind": "object", "points_at": func(f: float) -> PackedFloat64Array:
			var points := PackedFloat64Array()
			for o: Dictionary in parts:
				var at: Variant = Direction.aim_point(o.id, f, cast); var size := Things.size_of(o)
				if at != null: points.append_array(_box(at.x, at.z, maxf(size.width, size.depth) / 2.0, at.y - size.height / 2.0, at.y + size.height / 2.0))
			return points})
	return out
## What the camera of a shot does, in words, and its first lens: from key to key, or for one without two keys from its first frame to its last.
static func camera_of(shot: Dictionary, cast: Dictionary, view_at: Callable, film: Dictionary, fps := 24.0) -> Dictionary:
	var keys: Array = JS.list(shot.get("cameraKeys")); var keyed := keys.size() >= 2; var frames := keys.map(func(k: Dictionary) -> float: return k.frame) if keyed else [shot.startFrame, shot.endFrame]; var views := keys.map(func(k: Dictionary) -> Variant: return k.framing) if keyed else frames.map(func(f: float) -> Variant: return view_at.call(shot, f))
	var fov: Variant = JS.field(views[0], "fovDeg"); var mm: Variant = Lens.fov_to_mm(fov * PI / 180.0, film.sensorId, film.aspectRatio) if JS.is_num(fov) else null; var said := []
	if views.has(null) or frames[-1] <= frames[0]: return {"phrase": "", "focalMm": mm}
	for i in views.size() - 1:
		if frames[i + 1] <= frames[i]: continue
		var who: Variant = Direction.center(shot, frames[i], cast); said.append(Words.move(views[i], views[i + 1], who if who != null else {"x": 0.0, "z": 0.0, "rot": 0.0}, (frames[i + 1] - frames[i]) / fps, 1.8, film))
	var moving := said.filter(func(m: Dictionary) -> bool: return m.id != "static"); return {"phrase": Words.move_phrase(moving) if moving.size() else said[0].phrase if said.size() else "", "focalMm": mm}
## The facts of a whole film. o: {shots, scene (sample.gd's) or view_at: func(shot, frame) -> {pos, yaw, pitch, fovDeg}, cast (direction.gd's), film: {sensorId, aspectRatio}, output: {width, height}, fps, setting, actions (what happens in a shot, in
## words, instead of its caption)}
static func of_film(o: Dictionary) -> Dictionary:
	var cast: Dictionary = o.cast; var fps: float = o.get("fps", 24.0); var size: Dictionary = JS.dict(o.get("output")); var aspect: float = float(size.width) / size.height if size.get("width", 0) > 0 and size.get("height", 0) > 0 else 16.0 / 9.0; var acts: Array = JS.list(o.get("actions")); var all := entities(cast)
	var view_at: Callable = o.view_at if o.get("view_at") is Callable else func(s: Dictionary, f: float) -> Variant: return Sample.at(o.scene, s, f).camera
	var shots: Array = range(o.shots.size()).map(func(i: int) -> Dictionary: var s: Dictionary = o.shots[i]; return s.merged({"caption": Rec.trim(acts[i])}, true) if i < acts.size() and acts[i] is String and Rec.trim(acts[i]) != "" else s); var people: Array = JS.list(cast.get("characters"))
	return facts({"shots": shots, "fps": fps, "setting": o.get("setting"), "cast": range(people.size()).map(func(i: int) -> String: return _name(people[i], i)), "shotCameras": shots.map(func(s: Dictionary) -> Dictionary: return camera_of(s, cast, view_at, o.film, fps)),
		"shotScenes": shots.map(func(s: Dictionary) -> Array: return scene({"startFrame": s.startFrame, "endFrame": s.endFrame, "fps": fps, "aspect": aspect, "entities": all, "camera_at": func(f: float) -> Variant: return view_at.call(s, f)}) if all.size() else [])})

# ---------------------------------------------------------------- the pack
## The frames to look at for who writes down what happens: each shot from its first to its last, a step apart, at most `most`: [{shotIndex, frame, atS}].
static func beat_frames(shots: Array, fps: float, step_s := 0.5, most := 30) -> Array:
	var all := []; var step := maxi(1, JS.round_i(step_s * fps))
	for i in shots.size(): for f: int in range(int(shots[i].startFrame), int(shots[i].endFrame), step) + [int(shots[i].endFrame)]: all.append({"shotIndex": i + 1, "frame": f, "atS": _hundredth(f / fps)})
	return all if all.size() <= most else range(most).map(func(i: int) -> Dictionary: return all[JS.round_i(float(i * (all.size() - 1)) / (most - 1))])
static func readme(long: float, shots: int, width: int, height: int, with_prompt := false) -> String:
	var out := ["CozyClay AI video reference", "%d shot%s, %s s, %dx%d." % [shots, "" if shots == 1 else "s", JS.fixed(long, 2), width, height], "", "- %s: put this in your video tool's Video Reference slot" % VIDEO, "  (Seedance 2.5 on Krea, Artlist, fal, BytePlus...). It is your previs", "  with most detail taken out on purpose:",
		"  in every %d frames, %d frame is a light mosaic and the rest keep playing" % [CYCLE, ON], "  under a heavy blur. The model keeps the camera, the cuts and the", "  blocking, and fills the look and the in-between motion itself, so the", "  grey mannequins and their stiff poses do not come back.", "",
		"Do not sharpen or replace it with the plain previs export: the model", "copies whatever the reference shows frame by frame."]
	if with_prompt: out += ["", "- prompt.txt: paste it as the prompt. It names each shot's camera move,", "  the cuts and the cast, and who and what is in frame: where, how big,", "  when it enters or leaves and which way it moves, all read from your", "  scene. Objects still named after their shape (Box 3) are left out, so",
		"  name the ones that matter (Bus stop, Red truck). @vid1 is this video and", "  @img1, @img2... are your character images in the order listed; swap in", "  your tool's own reference tags (Krea: @vid-1, @img-1). It calls the", "  video a damaged copy on purpose: that keeps the blocks and blur out of", "  the result. Say it once; do not add more mentions of the video.",
		"- scene-facts.json: the same facts as data (cuts, camera, cast and what is in frame per shot)."]
	if long > LONGEST: out += ["", "Note: the timeline is longer than 30 s, the Seedance 2.5 reference limit. Trim it before uploading."]
	return "\n".join(PackedStringArray(out)) + "\n"
## The files of the pack, [{name, data}]: the clip, prompt.txt and scene-facts.json when the film's facts are given, README.txt.
static func entries(video: PackedByteArray, fps: float, frames: int, shots: int, size: Dictionary, of: Variant = null) -> Array:
	var out: Array = [{"name": VIDEO, "data": video}]
	if of != null: out += [{"name": "prompt.txt", "data": text(of) + "\n"}, {"name": "scene-facts.json", "data": Otio.lines(of) + "\n"}]
	return out + [{"name": "README.txt", "data": readme(frames / fps, shots, int(size.width), int(size.height), of != null)}]
