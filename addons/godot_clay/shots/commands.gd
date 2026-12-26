extends RefCounted
## What is done to the shots of a film, by name: made, cut, moved, their keys and rails set, framed on people.
## Ported from CozyClay 3.3.10: src/commands/shot.js, shot-travel.js, shot-candidates.js, commands/elements.js (shot.set), src/domains/shots.js.
## License: AGPL-3.0-or-later (godot_clay).
##
##   const Do := preload("res://addons/godot_clay/shots/commands.gd")
##   var r := Do.run("shot.frame", state, {"subjectIds": ["char-a"], "framing": {"intent": {"size": "medium shot", "view": "front three-quarter"}}})
##   if r.has("error"): print(r.code, r.error)
##   else: state = r.state
##
## The state given is never changed. It is framing.gd's {characters, objects, shotDocument: {shots}, frame, frameCount, camera, filmback, selectedShotId?} and more, all of it
## optional: activeId; fovDeg and manual (the lens of the shot camera; it was moved by hand); view {pos, yaw, pitch, fovDeg, rollDeg?} (what the shot camera shows now: a
## new key is that; without it the camera is asked); rail_at: func(shot id, frame) -> {camera, head} or null (what a shot's rail shows); sceneId; cameraPresetId.
## An answer: {state, affectedIds, summary, checks?, warnings?}, or a refusal {error, code?}.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const El := preload("res://addons/godot_clay/stage/elements.gd")
const Ids := preload("res://addons/godot_clay/shots/ids.gd")
const Block := preload("res://addons/godot_clay/shots/block.gd")
const Cuts := preload("res://addons/godot_clay/shots/cuts.gd")
const Doc := preload("res://addons/godot_clay/shots/document.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Move := preload("res://addons/godot_clay/shots/move.gd")
const Rail := preload("res://addons/godot_clay/shots/rail_schedule.gd")
const Head := preload("res://addons/godot_clay/shots/rail_head.gd")
const Follow := preload("res://addons/godot_clay/shots/follow.gd")
const Optics := preload("res://addons/godot_clay/shots/optics.gd")
const Review := preload("res://addons/godot_clay/shots/review.gd")
const Direction := preload("res://addons/godot_clay/shots/direction.gd")
const Words := preload("res://addons/godot_clay/shots/words.gd")
const Framing := preload("res://addons/godot_clay/shots/framing.gd")
const Travel := preload("res://addons/godot_clay/shots/travel.gd")
const DEG := PI / 180.0
const FPS := 24.0
const LONGEST := 28800
## Every command: its label, then its arguments and what each must be (? may be left out).
const LIST := {
	"shot.set": ["Set shot fields", {"id": "id?", "set": "record?", "ops": "list?"}],
	"shot.create": ["Add shot", {}],
	"shot.split": ["Split shot", {"shotId": "id"}],
	"shot.duplicate": ["Duplicate shot", {"shotId": "id"}],
	"shot.remove": ["Delete shot", {"shotId": "id"}],
	"shot.setRange": ["Set shot range", {"shotId": "id", "range": "range"}],
	"shot.setCameraRail": ["Set camera rail", {"shotId": "id", "points": "line", "height": "height?", "aim": "aim?", "aimHeight": "0..240 or null?", "focalMm": "10..300 or null?", "rollDeg": "-180..180?"}],
	"shot.clearCameraRail": ["Delete camera rail", {"shotId": "id"}],
	"shot.setCameraMode": ["Set shot camera mode", {"shotId": "id", "mode": "keys|follow|rail"}],
	"shot.rename": ["Rename shot", {"shotId": "id", "name": "text"}],
	"shot.reorder": ["Move shot", {"shotId": "id", "startFrame": "frame"}],
	"shot.setCamera": ["Set camera block", {"shotId": "id", "patch": "record"}],
	"shot.addKey": ["Add camera key", {"shotId": "id", "frame": "frame"}],
	"shot.recordKeys": ["Record camera performance", {"shotId": "id", "keys": "records"}],
	"shot.setOptics": ["Set shot optics", {"shotId": "id", "optics": "record"}],
	"shot.setReview": ["Set shot review", {"shotId": "id", "review": "record"}],
	"shot.setKeyEase": ["Set camera key easing", {"shotId": "id", "keyId": "id", "ease": "easeInOut|linear|easeIn|easeOut or null"}],
	"shot.moveKey": ["Move camera key", {"shotId": "id", "keyId": "id", "frame": "frame"}],
	"shot.removeKey": ["Remove camera key", {"shotId": "id", "keyId": "id"}],
	"shot.clearKeys": ["Clear camera keys", {"shotId": "id"}],
	"shot.setTimeline": ["Set shot timeline", {"frameCount": "length"}],
	"shot.setLens": ["Set camera lens", {"fovDeg": "14..90"}],
	"shot.frame": ["Frame the shot", {"subjectIds": "ids?", "framing": "record?", "shotId": "id?", "keyAtFrame": "frame?", "caption": "text?", "over": "shot|travel?", "preset": "text?", "candidates": "records?", "install": "which?"}],
	"shot.replace": ["Replace shot authoring", {"shots": "records"}],
	"shot.captureCamera": ["Capture camera framing", {"shotId": "id?"}],
	"shot.placeCamera": ["Place camera", {"x": "number?", "y": "number?", "z": "number?", "lookAtX": "number?", "lookAtY": "number?", "lookAtZ": "number?", "focalMm": "number?"}],
}
const SET := ["cameraKeys", "targetModel", "subjectIds"]          # the fields of a shot that shot.set takes

# ---------------------------------------------------------------- what is asked
static func _refuse(code: String, message: String) -> Dictionary: return Framing.fail(code, message)
static func _is_id(v: Variant) -> bool: return v is String and v.length() <= 120 and RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9._:-]*$").search(v) != null
static func _is_frame(v: Variant, least := 0) -> bool: return JS.is_int(v) and v >= least
static func _is_point(v: Variant, axes: Array) -> bool: return v is Dictionary and v.size() == axes.size() and axes.all(func(k: String) -> bool: return JS.is_num(v.get(k)))
static func _within(v: Variant, lo: float, hi: float) -> bool: return JS.is_num(v) and v >= lo and v <= hi
static func _fits(kind: String, v: Variant) -> bool:
	if kind.ends_with(" or null"): return v == null or _fits(kind.trim_suffix(" or null"), v)
	if ".." in kind: var ends := kind.split(".."); return _within(v, float(ends[0]), float(ends[1]))
	if "|" in kind: return v is String and v in kind.split("|")
	match kind:
		"id": return _is_id(v)
		"ids": return v is Array and v.size() > 0 and v.all(_is_id) and range(v.size()).all(func(i: int) -> bool: return v.find(v[i]) == i)
		"text": return v is String and Rec.trim(v) != ""
		"number": return JS.is_num(v)
		"frame": return _is_frame(v)
		"length": return _is_frame(v, 24) and v <= LONGEST
		"record": return v is Dictionary
		"records": return v is Array and v.all(func(x: Variant) -> bool: return x is Dictionary)
		"list": return v is Array and v.size() > 0
		"range": return v is Dictionary and v.size() == 2 and _is_frame(v.get("startFrame")) and _is_frame(v.get("endFrameExclusive"), 1) and v.startFrame < v.endFrameExclusive
		"line": return v is Array and v.size() >= 2 and v.size() <= 512 and v.all(func(p: Variant) -> bool: return _is_point(p, ["x", "z"]))
		"height": return _within(v, 0.1, 240.0) or v is Array and v.size() >= 2 and v.size() <= 8 and v.all(func(m: Variant) -> bool: return _is_point(m, ["t", "height"]) and _within(m.t, 0.0, 1.0) and _within(m.height, 0.1, 240.0))
		"aim": return v == null or _is_point(v, ["x", "y", "z"]) or v is Array and v.size() > 0 and v.size() <= 4 and v.all(_is_id)
		"which": return v is String and v in ["clear", "none"] or _is_frame(v, 1) and v <= 8
	return false
## What is wrong with the arguments of a command, "" for nothing.
static func _wrong(id: String, args: Dictionary) -> String:
	var takes: Dictionary = LIST[id][1]
	for k: Variant in args: if not takes.has(k): return "$.args.%s: %s takes %s." % [k, id, JS.joined(takes.keys(), ", ") if takes.size() else "no arguments"]
	for k: String in takes:
		var kind: String = takes[k]; var free := kind.ends_with("?"); kind = kind.trim_suffix("?")
		if not args.has(k): if free: continue
		else: return "$.args: missing required field \"%s\"." % k
		if kind == "range" and args[k] is Dictionary and args[k].size() == 2 and _is_frame(args[k].get("startFrame")) and _is_frame(args[k].get("endFrameExclusive"), 1): if not _fits(kind, args[k]): return "Frame range must be nonempty and half-open."
		if not _fits(kind, args[k]): return "$.args.%s: must be %s." % [k, {"id": "an id", "ids": "a list of different ids", "frame": "a frame, 0 or more", "length": "a number of frames, 24 to %d" % LONGEST, "record": "a record", "records": "a list of records", "range": "{startFrame, endFrameExclusive}", "line": "a list of 2 to 512 points {x, z}",
			"height": "a height of 0.1 to 240 m or 2 to 8 marks {t, height}", "aim": "a list of 1 to 4 ids, a point {x, y, z} or null", "which": "the number of a candidate, \"clear\" or \"none\""}.get(kind, "one of %s" % kind.replace("|", ", ") if "|" in kind else kind)]
	return ""
## The arguments as they are declared, from another spelling: a range as [from, to] or as two fields, the words of a crew.
static func _read(id: String, args: Dictionary) -> Dictionary:
	if id == "shot.frame": return Words.filled(Words.frame_args(args))
	if id != "shot.setRange": return args
	var flat := Block.only(args, ["startFrame", "endFrameExclusive"]); var rest := args.duplicate(); rest.erase("startFrame"); rest.erase("endFrameExclusive"); var r: Variant = args.get("range")
	if r is Array and r.size() == 2 and flat.is_empty(): return rest.merged({"range": {"startFrame": r[0], "endFrameExclusive": r[1]}}, true)
	return rest.merged({"range": flat}, true) if not args.has("range") and flat.size() else args

# ---------------------------------------------------------------- the document
static func shots_of(st: Dictionary) -> Array: return JS.list(JS.field(st.get("shotDocument"), "shots"))
## The state with these shots, repaired as a file is when it is read, and with every rail's frames inside its shot (a shot too short for a rail keeps
## them; the original's store refuses every edit of a list with such a shot in it).
static func with_shots(st: Dictionary, shots: Array, count: Variant = null) -> Dictionary:
	var d := Doc.create({"shots": shots, "frameCount": count if count != null else st.frameCount}); var out := st.duplicate()
	var fitted: Array = d.shots.map(func(s: Dictionary) -> Dictionary:
		var r: Variant = s.camera.railFollow
		if JS.field(r, "mode") != "range": return s
		var now: Variant = Rail.clamped(r, s.endFrame - s.startFrame + 1); return s.merged({"camera": Block.update(s.camera, {"railFollow": r.merged(now, true)})}, true) if now != null else s)
	out["shotDocument"] = JS.dict(st.get("shotDocument")).merged({"shots": fitted}, true); out["frameCount"] = d.frameCount if d.frameCount != null else 120; return out
static func _shot(st: Dictionary, id: Variant) -> Variant: return Rec.find(shots_of(st), id)
static func _gone(id: Variant) -> Dictionary: return _refuse("STALE_TARGET", "Shot %s is not in this scene." % JS.text(id))
static func _patched(st: Dictionary, id: Variant, change: Callable) -> Dictionary: return with_shots(st, shots_of(st).map(func(s: Dictionary) -> Dictionary: return change.call(s) if s.id == id else s))
static func label(s: Dictionary) -> String: return "%s [%d, %d)" % [s.name, s.startFrame, s.endFrame + 1]
static func _many(n: int, what: String) -> String: return "%d %s%s" % [n, what, "" if n == 1 else "s"]
static func _hundredth(v: float) -> float: return JS.parse_number(JS.fixed(v, 2))

# ---------------------------------------------------------------- the camera of the moment
static func _look(from: Dictionary, to: Dictionary) -> Dictionary: var a := Move.aim(from, to); return {"yaw": a[0], "pitch": a[1]}
## What the shot camera shows now, as a camera key holds it; null without a camera.
static func view_of(st: Dictionary) -> Variant:
	if st.get("view") is Dictionary: return Move.capture(st.view)
	var c: Variant = st.get("camera")
	if c == null: return null
	var a := _look(c.position, c.lookAt); return Move.capture({"pos": c.position, "yaw": a.yaw, "pitch": a.pitch, "fovDeg": st.fovDeg if JS.is_num(st.get("fovDeg")) else Lens.mm_to_fov(c.focalMm, st.filmback.sensorId, st.filmback.aspectRatio) / DEG})
## The state with this camera on it, or a refusal for a lens the editor does not have.
static func _with_camera(st: Dictionary, camera: Dictionary, manual := true) -> Dictionary:
	var fov := Lens.mm_to_fov(camera.focalMm, st.filmback.sensorId, st.filmback.aspectRatio) * 180.0 / PI
	return _refuse("INVALID_ARGUMENT", "focalMm is outside the editor lens range") if fov < 14.0 or fov > 90.0 else _moved(st, {"camera": camera, "manual": manual, "fovDeg": fov})
## The shot camera stands where the state's camera is from now on, level: what it showed before (`view`) is gone.
static func _moved(st: Dictionary, now: Dictionary) -> Dictionary:
	var out := st.merged(now, true)
	if out.get("camera") != null and ["camera", "manual", "fovDeg"].any(func(k: String) -> bool: return not Rec.same(st.get(k), out.get(k))): out.erase("view")
	return out
static func _preset_mark(st: Dictionary, id: Variant) -> Array:
	if not st.has("cameraPresetId") or st.cameraPresetId == id: return [st, []]
	return [st.merged({"cameraPresetId": id}, true), [st.get("sceneId", "scene")]]
static func _seen_on_rail(st: Dictionary, shot: Dictionary) -> Variant:
	var cam := Block.create(shot.get("camera")); var local: int = st.frame - shot.startFrame
	if cam.mode != "rail" or cam.cameraRail == null or not Rail.active_at(Rail.resolve(cam.railFollow, cam.cameraRail, shot.endFrame - shot.startFrame + 1), local): return null
	var take: Variant = cam.get("aimTake")
	if take != null and local >= take.startFrame and local - take.startFrame < take.samples.size(): return null
	var shown: Variant = st.rail_at.call(shot.id, st.frame) if st.get("rail_at") is Callable else null; return shown if JS.field(shown, "camera") != null else null
## The camera as the hand left it, kept in a shot: a rail that was only turned gets the turn on its head, everything else the distance, height and side it follows from.
static func _captured(st: Dictionary, id: Variant) -> Dictionary:
	var v: Variant = view_of(st)
	if v == null: return st
	var at: Dictionary = v.pos; var mm := Lens.fov_to_mm(v.fovDeg * PI / 180.0, st.filmback.sensorId, st.filmback.aspectRatio); var cam := {"position": at, "lookAt": {"x": at.x - sin(v.yaw) * cos(v.pitch), "y": at.y + sin(v.pitch), "z": at.z - cos(v.yaw) * cos(v.pitch)}, "focalMm": mm, "sensorId": st.filmback.sensorId, "slate": "Shot camera"}
	var turn: Variant = null; var shot: Variant = _shot(st, id); var rows := shots_of(st); var last: Variant = st.get("camera") if JS.truthy(st.get("manual")) else null
	if shot != null:
		var shown: Variant = _seen_on_rail(st, shot); var left: Variant = {"position": last.position}.merged(_look(last.position, last.lookAt)) if last != null else null; var next: Variant = null
		turn = Head.hand_turn(shown, at, {"yaw": v.yaw, "pitch": v.pitch}, left) if shown != null else null
		if turn != null: next = {"head": turn.head} if turn.has("head") else null
		else:
			var c: Variant = Direction.center(shot, st.frame, st)
			if c != null:
				var b := Block.create(shot.get("camera")); var f: Dictionary = b.followCam; var a: float = float(Rec.opt(c, "rot", 0.0)) * PI / 180.0; var got := Follow.from_camera(at, v.pitch, c, Rec.opt(f, "aimHeight", 1.35), {"x": sin(a), "z": cos(a)}); var h: Variant = b.get("head")
				if shown != null and h != null: got["pitchOffsetDeg"] = f.pitchOffsetDeg if h.get("follow") is bool and h.follow == false else JS.round_i((got.pitchOffsetDeg - h.pitchDeg) * 10.0) / 10.0
				next = {"followCam": f.merged(got, true)}
		if next != null: rows = rows.map(func(s: Dictionary) -> Dictionary: return s.merged({"camera": Block.update(s.get("camera"), next)}, true) if s.id == id else s)
	return _with_camera(with_shots(st, rows), cam, turn.hold if turn != null else true)
static func _placed(st: Dictionary, args: Dictionary) -> Dictionary:
	var was: Variant = st.get("camera")
	if was == null: return _refuse("TARGET_NOT_READY", Framing.NOT_READY)
	var aim := ["lookAtX", "lookAtY", "lookAtZ"].filter(func(k: String) -> bool: return args.has(k)); var at: Dictionary = was.position.merged(Block.only(args, ["x", "y", "z"]), true)
	if aim.size() and aim.size() != 3: return _refuse("INVALID_ARGUMENT", "Supply all three lookAt coordinates.")
	var to := {"x": args.lookAtX, "y": args.lookAtY, "z": args.lookAtZ} if aim.size() else {"x": at.x + was.lookAt.x - was.position.x, "y": at.y + was.lookAt.y - was.position.y, "z": at.z + was.lookAt.z - was.position.z}
	var out := _with_camera(st, was.merged({"position": at, "lookAt": to, "focalMm": args.get("focalMm", was.focalMm)}, true)); return out if out.has("error") else _preset_mark(out, null)[0]
static func _lensed(st: Dictionary, fov: float) -> Dictionary:
	var mm := Lens.fov_to_mm(fov * PI / 180.0, st.filmback.sensorId, st.filmback.aspectRatio); var rows := shots_of(st); var on: Variant = Cuts.at(rows, st.frame); var out := with_shots(st, rows.map(func(s: Dictionary) -> Dictionary: return Doc.with_lens(s, st.frame, fov, mm) if on != null and s.id == on.id else s)); var now := {"fovDeg": fov}
	if st.get("camera") != null: now["camera"] = st.camera.merged({"focalMm": mm}, true)
	elif st.get("view") is Dictionary: now["view"] = st.view.merged({"fovDeg": fov}, true)
	return _moved(out, now)

# ---------------------------------------------------------------- a rail
static func _marks(cam: Dictionary) -> int: return JS.list(JS.field(cam.get("craneHeight"), "points")).filter(func(p: Dictionary) -> bool: return JS.truthy(p.get("yawDeg")) or JS.truthy(p.get("pitchDeg"))).size()
static func _aim_of(aim: Variant, args: Dictionary) -> Variant:
	if not args.has("aimHeight") or JS.field(aim, "ids") == null: return aim
	return {"ids": aim.ids} if args.aimHeight == null else aim.merged({"height": args.aimHeight}, true)
## The frames of a shot that a rail laid now would ride: [first, last, railFollow].
static func _span(shot: Dictionary) -> Array:
	var r: Variant = Rail.for_new_rail(JS.field(shot.get("camera"), "railFollow"), shot.endFrame - shot.startFrame + 1); return [shot.startFrame + r.startFrame, shot.startFrame + r.endFrame, r] if JS.field(r, "mode") == "range" else [shot.startFrame, shot.endFrame, r]
## Rails for a shot; the keys on the frames they own go. {state, note}: the note tells the move it makes.
static func _railed(st: Dictionary, args: Dictionary) -> Dictionary:
	var shot: Variant = _shot(st, args.shotId)
	if shot == null: return _gone(args.shotId)
	for id: Variant in JS.list(args.get("aim")): if Framing.entity(st, id) == null: return _refuse("STALE_TARGET", "Aim %s is not a character or object in this scene." % id)
	var span := _span(shot); var was := Block.create(shot.get("camera")); var aim: Variant = args.get("aim"); var same: bool = was.dollyTiming != null and Rec.same(was.cameraRail, args.points.map(func(p: Dictionary) -> Dictionary: return {"x": p.x, "z": p.z})); var patch := {"cameraRail": args.points, "mode": "rail", "railFollow": span[2]}
	if was.dollyTiming != null and not same: patch["dollyTiming"] = null          # its speeds were pinned to places along the old rail
	patch.merge(Block.only(args, ["focalMm", "rollDeg"]), true)
	if args.has("height"): patch["craneHeight"] = {"points": [{"t": 0, "height": args.height}, {"t": 1, "height": args.height}] if JS.is_num(args.height) else args.height}
	if args.has("aim") or args.has("aimHeight"): patch["aim"] = _aim_of(was.get("aim") if not args.has("aim") else {"ids": aim} if aim is Array else {"point": aim} if aim != null else null, args)
	if aim != null and JS.field(was.get("head"), "follow") is bool and was.head.follow == false: patch["head"] = null          # whom it names it turns to again
	var kept: Array = shot.cameraKeys.filter(func(k: Dictionary) -> bool: return k.frame < span[0] or k.frame > span[1]); var out := _patched(st, shot.id, func(s: Dictionary) -> Dictionary: return s.merged({"cameraKeys": kept, "camera": Block.update(s.get("camera"), patch)}, true))
	var cam := Block.create(_shot(out, shot.id).camera); var line: Variant = Follow.rail(cam.cameraRail); var metres: float = line.length if line != null else 0.0; var seconds: float = (span[1] - span[0]) / FPS; var speed := metres / seconds if seconds > 0.0 else 0.0
	var h: Array = cam.craneHeight.points.map(func(p: Dictionary) -> float: return p.height) if cam.craneHeight != null else [cam.followCam.height]; var ends := [h[0]] if h[0] == h[-1] else [h[0], h[-1]]; var turned: Variant = cam.get("head"); var rests: bool = JS.field(turned, "follow") is bool and turned.follow == false; var to: Variant = cam.get("aim"); var at := "the follow subject"
	if rests: at = "nothing (held at yaw %s°, pitch %s° set by hand)" % [JS.num(turned.yawDeg), JS.num(turned.pitchDeg)]
	elif JS.field(to, "ids") != null: at = JS.joined(to.ids, ", ") + (" at %s m" % JS.fixed(to.height, 2) if to.has("height") else "")
	elif to != null: at = "(%s)" % JS.joined(["x", "y", "z"].map(func(k: String) -> String: return JS.fixed(to.point[k], 2)), ", ")
	var hand := _marks(cam); var note := "%s m over %s s (%s m/s), height %s m, aim %s" % [JS.fixed(metres, 1), JS.fixed(seconds, 1), JS.fixed(speed, 2), "-".join(PackedStringArray(ends.map(func(v: float) -> String: return JS.fixed(v, 2)))), at]
	if turned != null and not rests: note += " turned yaw %s°, pitch %s° by hand" % [JS.num(turned.yawDeg), JS.num(turned.pitchDeg)]
	if hand: note += ", turned by hand at %s along the rail" % _many(hand, "crane mark")
	note += ", %s mm" % JS.num(cam.focalMm) if JS.truthy(cam.get("focalMm")) else ", scene lens"
	if shot.cameraKeys.size() > kept.size(): note += "; %d camera keys removed" % (shot.cameraKeys.size() - kept.size())
	if _marks(was) > hand: note += "; the hand turn of %s removed" % _many(_marks(was) - hand, "crane mark")
	if was.dollyTiming != null: note += "; its speed curve %s" % ("kept" if same else "removed")
	return {"state": out, "note": note + "."}

# ---------------------------------------------------------------- one thing done
static func _keyed(st: Dictionary, shot: Dictionary, frame: int) -> Dictionary:
	var at := mini(st.frameCount - 1, frame); var g: Variant = view_of(st)
	if at < shot.startFrame or at > shot.endFrame: return {"state": st}
	if g == null: return _refuse("TARGET_NOT_READY", Framing.NOT_READY)
	var i := _on(shot.cameraKeys, at); var old: Dictionary = shot.cameraKeys[i] if i >= 0 else {"id": Ids.make("camera-key")}; var keys: Array = shot.cameraKeys.filter(func(k: Dictionary) -> bool: return k.frame != at) + [old.merged({"frame": at, "framing": g}, true)]
	return {"state": _patched(st, shot.id, func(s: Dictionary) -> Dictionary: return s.merged({"cameraKeys": JS.sorted_by(keys, func(k: Dictionary) -> float: return k.frame)}, true))}
static func _on(keys: Array, frame: Variant) -> int:
	for i in keys.size(): if keys[i].frame == frame: return i
	return -1
static func _shortened(st: Dictionary, count: int) -> Dictionary:
	var before := shots_of(st); var out := with_shots(st, before, count); var after := shots_of(out); var gone := before.filter(func(s: Dictionary) -> bool: return Rec.find(after, s.id) == null); var moved := after.filter(func(s: Dictionary) -> bool: var b: Variant = Rec.find(before, s.id); return b != null and (b.startFrame != s.startFrame or b.endFrame != s.endFrame)).size(); var note := "the timeline is %d frames (%s s)" % [out.frameCount, JS.fixed(out.frameCount / FPS, 2)]
	if gone.size(): note += "; %s left without a frame removed (%s%s)" % [_many(gone.size(), "shot"), JS.joined(gone.slice(0, 3).map(func(s: Dictionary) -> String: return s.name), ", "), ", ..." if gone.size() > 3 else ""]
	if moved: note += "; %s cut or moved to fit inside it" % _many(moved, "shot")
	return {"state": out, "note": note + "."}
static func _made(st: Dictionary) -> Dictionary:
	var rows := shots_of(st); var g: Variant = view_of(st); var next := Cuts.add_at(rows, st.frame, st.frameCount, g)
	if next.size() != rows.size(): return {"state": with_shots(st, next)}
	var grown: Variant = Cuts.append_growing(rows, st.frameCount, g, LONGEST)
	if grown == null: return _refuse("INVALID_ARGUMENT", "The take is at its longest (%d frames); shorten or remove a shot first." % LONGEST)
	var out := with_shots(st, grown.shots, grown.frameCount); var fresh := shots_of(out).filter(func(s: Dictionary) -> bool: return Rec.find(rows, s.id) == null)
	if fresh.size(): out["frame"] = fresh[0].startFrame; out["selectedShotId"] = fresh[0].id
	return {"state": out}
static func _copied(st: Dictionary, shot: Dictionary) -> Dictionary:
	var rows := shots_of(st); var next: Variant = Cuts.copy_of(rows, shot.id, st.frameCount); var more := {}
	if next is Dictionary: return next
	for k: String in ["subjectIds", "optics", "review"]: if JS.truthy(shot.get(k)) and not (shot[k] is Array and shot[k].is_empty()): more[k] = shot[k].duplicate(true)
	return {"state": with_shots(st, next.map(func(s: Dictionary) -> Dictionary: return s if Rec.find(rows, s.id) != null else s.merged(more, true)))}
static func _ranged(st: Dictionary, shot: Dictionary, r: Dictionary) -> Dictionary:
	var a := ["start", r.startFrame]; var b := ["end", r.endFrameExclusive - 1]; var rows: Variant = shots_of(st)
	for edge: Array in ([b, a] if r.startFrame > shot.endFrame else [a, b]): rows = Cuts.resize(rows, shot.id, edge[0], edge[1], st.frameCount)
	return {"state": with_shots(st, rows)}
static func _recorded(st: Dictionary, shot: Dictionary, keys: Array) -> Dictionary:
	if keys.is_empty(): return _refuse("INVALID_ARGUMENT", "A recording must contain at least one camera key.")
	var next := keys.map(func(k: Dictionary) -> Dictionary: var i := _on(shot.cameraKeys, k.get("frame")); var old: Dictionary = shot.cameraKeys[i] if i >= 0 else {"id": Ids.make("camera-key")}; return old.merged(Block.only(k, ["frame", "framing", "ease"]), true))
	return {"state": _patched(st, shot.id, func(s: Dictionary) -> Dictionary: return s.merged({"camera": Block.update(s.get("camera"), {"mode": "keys"}), "cameraKeys": next}, true))}
static func _merged(a: Variant, patch: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate() if a is Dictionary else {}
	for k: Variant in patch: out[k] = _merged(out.get(k), patch[k]) if patch[k] is Dictionary else patch[k]
	return out
static func _set_fields(st: Dictionary, args: Dictionary) -> Dictionary:
	var ops: Array = args.ops if args.has("ops") else [args]; var rows := shots_of(st); var warnings := []; var ids := {}
	if args.has("ops") == (args.has("id") or args.has("set")): return _refuse("INVALID_ARGUMENT", "$.args: give {id, set} or {ops: [{id, set}, ...]}.")
	for op: Variant in ops:
		if not op is Dictionary or not _is_id(op.get("id")) or not op.get("set") is Dictionary: return _refuse("INVALID_ARGUMENT", "$.args: every edit is {id, set}.")
		for k: Variant in op.set: if not k in SET: return _refuse("INVALID_ARGUMENT", "$.args.set.%s: a shot takes %s." % [k, JS.joined(SET, ", ")])
		var was: Variant = Rec.find(rows, op.id)
		if was == null: return _refuse("TARGET_NOT_READY", "Unknown shot id: %s" % op.id)
		var got := _merged(was, op.set); var next: Dictionary = Doc.create({"shots": [got], "frameCount": maxi(24, int(got.endFrame) + 1)}).shots[0].merged({"id": op.id}, true); ids[op.id] = true; rows = rows.map(func(s: Dictionary) -> Dictionary: return next if s.id == op.id else s)
		if op.set.has("cameraKeys"): warnings += Direction.key_warnings(next)
	return {"state": with_shots(st, rows) if not Rec.same(rows, shots_of(st)) else st, "ids": ids.keys(), "summary": "Updated shot.", "warnings": warnings}

# ---------------------------------------------------------------- framed on people
## framing.gd draft's answer to these arguments (or to a camera preset's), and with `keep` the state with its camera on it.
static func _drafted(args: Dictionary, st: Dictionary, keep := true) -> Dictionary:
	var preset: Variant = Framing.preset_args(args.preset, st) if args.has("preset") else null
	if JS.has_field(preset, "error"): return preset
	var plan := Framing.draft(preset.args if preset != null else args, st)
	if plan.has("error") or not keep: return plan
	var rows: Array = plan.draft.shotDocument.shots; var named: Variant = JS.field(preset, "namedSubjectIds")
	if named is Array and named.size(): rows = rows.map(func(s: Dictionary) -> Dictionary: return s.merged({"subjectIds": named.duplicate()}, true) if s.id == plan.details.shotId else s)
	var next := _with_camera(with_shots(st, rows), plan.draft.camera, plan.draft.manual)
	if next.has("error"): return next
	var mark := _preset_mark(next, args.get("preset")); plan["state"] = mark[0]; plan["affectedIds"] = plan.affectedIds + mark[1]; return plan
static func _framed(args: Dictionary, st: Dictionary) -> Dictionary:
	if args.get("over") == "travel": return _travelled(args, st)
	var asked := Travel.resolve(args, st)
	if asked.has("error"): return asked
	var plan := _drafted(asked.args, st)
	if plan.has("error"): return plan
	var shot: Dictionary = _shot(plan.state, plan.details.shotId); var miss := Travel.missed(plan, shot, plan.state, asked.get("held")); var checks: Dictionary = plan.checks.duplicate(); var warnings: Array = plan.warnings.duplicate()
	if miss.has("held"): checks["held"] = miss.held
	if miss.has("warning"): warnings.append(miss.warning)
	if Block.create(JS.field(_shot(st, shot.id), "camera")).mode == "rail": warnings.append({"code": "RAIL_REPLACED", "id": shot.id, "message": "This shot is back on camera keys; its rail is kept, and shot.setCameraMode { mode: \"rail\" } rides it again."})
	return {"state": plan.state, "affectedIds": plan.affectedIds, "summary": Rec.cut("Framed %s: %s at frame %s, %s." % [label(shot), plan.checks.derivedSize, JS.num(plan.details.frame), _many(shot.cameraKeys.size(), "camera key")], 240), "checks": checks, "warnings": warnings + Direction.key_warnings(shot)}
static func _travelled(args: Dictionary, st: Dictionary) -> Dictionary:
	var intent: Variant = JS.field(args.get("framing"), "intent"); var film: Dictionary = st.filmback
	if intent == null: return _refuse("INVALID_ARGUMENT", "over: \"travel\" lays a rail for the framing intent; framing.exact already names one camera.")
	if args.get("keyAtFrame") != null: return _refuse("INVALID_ARGUMENT", "over: \"travel\" lays one rail for the whole shot; keyAtFrame adds a key at one frame.")
	var shot: Variant = _shot(st, args.shotId) if args.has("shotId") else Cuts.at(shots_of(st), st.frame)
	if args.has("shotId") and shot == null: return _gone(args.shotId)
	var all := Travel.crowd(JS.list(args.get("subjectIds")), st)
	if all.is_empty(): return _refuse("TARGET_NOT_READY", "over: \"travel\" reads every named subject's installed take; install one for each first, or frame one pose without over.")
	var made: bool = shot == null
	if made:          # no shot under the playhead: the framing makes one, and the rail goes on it
		var plan := _drafted({"subjectIds": args.subjectIds, "framing": args.framing}, st)
		if plan.has("error"): return plan
		st = plan.state; shot = _shot(st, plan.details.shotId)
	var span := _span(shot); var frames := range(int(span[0]), int(span[1]) + 1); var mm := float(JS.round_i(Travel._focal(intent, st))); var fov := Lens.mm_to_fov(mm, film.sensorId, film.aspectRatio); var aim: Array = args.subjectIds.slice(0, 4); var m: Object = all.motion; var bodies := {"solids": JS.dict(st.get("solids"))}
	var middle := func(f: int) -> Variant:
		var sum := {"x": 0.0, "y": 0.0, "z": 0.0}
		for id: Variant in aim:
			var p: Variant = Direction.aim_point(id, f, st)
			if p == null: return null
			for k: String in sum: sum[k] += p[k]
		for k: String in sum: sum[k] /= aim.size()
		return sum
	var plan := Travel.plan(m, frames, {"tanV": tan(fov / 2.0), "aspect": film.aspectRatio, "fraction": Framing.FRACTIONS[intent.size], "levelShare": Framing.LEVELS[intent.level], "turnDeg": (-1.0 if intent.side == "right" else 1.0) * Framing.ANGLES[intent.view], "state": bodies, "limit": El.world.position, "maxHeight": El.world.railHeight, "aim_at": middle})
	if plan.is_empty(): return _refuse("TARGET_NOT_READY", "The subjects' takes have no compiled frame in this shot.")
	if not plan.travels:
		var still := _framed(args.merged({"shotId": shot.id, "over": "shot"}, true), st)
		if not still.has("error"): still.warnings = [{"code": "NOT_TRAVELLING", "id": shot.id, "message": "Subjects' middle stays within %s m, under half the width of a held %s (%s m): held, no rail." % [JS.fixed(plan.extentM, 1), intent.size, JS.fixed(plan.holdsM, 1)]}] + still.warnings
		return still
	var was := Block.create(shot.get("camera")); var laid := _railed(st, {"shotId": shot.id, "points": plan.points, "height": plan.height, "aim": aim, "focalMm": mm})
	if laid.has("error"): return laid
	st = _patched(laid.state, shot.id, func(s: Dictionary) -> Dictionary: return s.merged({"camera": Block.update(s.camera, {"dollyTiming": plan.dollyTiming, "head": null, "aimTake": null})}, true)); var now: Dictionary = _shot(st, shot.id)
	var seen := Travel.shows(m, Travel.track(now, st.merged({"shots": shots_of(st), "fps": FPS}, true), film, fov / DEG), {"aspect": film.aspectRatio, "state": bodies}); var middle_share: float = seen.middle; var hides: int = seen.hiddenFrames; var sampled: int = seen.sampled
	for k: String in ["middle", "hiddenFrames", "sampled"]: seen.erase(k)
	var line: Variant = Follow.rail(Block.create(now.camera).cameraRail); var metres: float = line.length if line != null else 0.0; var seconds: float = (span[1] - span[0]) / FPS; var speed := metres / seconds if seconds > 0.0 else 0.0; var lost: int = 0 if made else shot.cameraKeys.size() - now.cameraKeys.size(); var swapped := []; var warnings := []; var asks: float = Framing.FRACTIONS[intent.size]; var warn := func(code: String, message: String) -> void: warnings.append({"code": code, "id": shot.id, "message": message})
	if lost: swapped.append("%s removed" % _many(lost, "camera key"))
	if was.cameraRail != null: swapped.append("the earlier rail replaced")
	if was.get("head") != null: swapped.append("its hand turn removed")
	if was.get("aimTake") != null: swapped.append("its recorded aim removed")
	if plan.nearerM > 0.05: warn.call("TRAVEL_WALLS", "Walls: camera up to %s m nearer at frames %s, subjects larger there." % [JS.fixed(plan.nearerM, 1), "%d-%d" % plan.nearerFrames])
	if plan.clamped: warn.call("TRAVEL_BOUNDS", "Part of the rail is kept inside the world's bounds; the camera is nearer there.")
	if seen.inPicture < seen.frames: warn.call("TRAVEL_CLIPPED", "Out of the picture at %d of %d frames, from frame %d (checks.travel)." % [seen.frames - seen.inPicture, seen.frames, seen.clipped[0]])
	if seen.screenFraction[1] < 0.8 * asks: warn.call("TRAVEL_SIZE", "Whole bodies kept in the picture: %s of its height at most, asked %s (%s)." % [JS.num(seen.screenFraction[1]), JS.num(asks), intent.size])
	if hides: warn.call("TRAVEL_HIDDEN", "Hidden by the set at %d of %d sampled frames, from frame %d; another view or side may clear it." % [hides, sampled, seen.hidden[0]])
	var checks := {"derivedSize": seen.derivedSize, "screenFraction": middle_share, "clipped": seen.clipped.size() > 0, "behindCamera": seen.behindCamera.size() > 0, "occluded": seen.hidden.size() > 0}
	checks["travel"] = seen.merged({"railM": _hundredth(metres), "speedMps": _hundredth(speed), "distanceM": _hundredth(plan.distanceM), "points": plan.points.size()})
	return {"state": st, "affectedIds": [shot.id], "summary": Rec.cut("Framed %s on a rail with %s: %s m over %s s (%s m/s), %s, %d/%d frames with every joint in the picture%s." % [label(now), JS.joined(args.subjectIds, ", "), JS.fixed(metres, 1), JS.fixed(seconds, 1), JS.fixed(speed, 2), seen.derivedSize, seen.inPicture, seen.frames, "; " + JS.joined(swapped, ", ") if swapped.size() else ""], 240), "checks": checks, "warnings": warnings}

## Up to eight framings measured on one state, nothing kept; then the one that is asked for framed as any other: its number, "clear" (the first that nothing is wrong with) or none.
static func _chosen(args: Dictionary, st: Dictionary) -> Dictionary:
	if not args.has("candidates") and not args.has("framing") and not args.has("preset"): return _refuse("INVALID_ARGUMENT", "$.args: missing required field \"framing\".")
	if not args.has("candidates"): return _framed(args, st)
	var base := args.duplicate(); base.erase("candidates"); base.erase("install"); var rows := []; var bad := []; var asked: Variant = args.get("install", "none"); var n: int = args.candidates.size()
	if n < 2 or n > 8: return _refuse("INVALID_ARGUMENT", "$.args.candidates: 2 to 8 framings, got %d." % n)
	for i in n:
		var one := base.merged({"framing": args.candidates[i]}, true); var r := Travel.resolve(one.merged({"over": "shot"}, true) if one.get("over") == "travel" else one, st); var plan: Dictionary = r if r.has("error") else _drafted(r.args, st, false)
		if plan.has("error"): bad.append(plan); rows.append({"n": i + 1, "refused": Rec.cut("%s: %s" % [plan.code, plan.error], 160)}); continue
		var row := {"n": i + 1, "derivedSize": plan.checks.derivedSize, "screenFraction": JS.round_i(plan.checks.screenFraction * 1000.0) / 1000.0, "clipped": plan.checks.clipped, "occluded": plan.checks.occluded}; var by: Array = plan.warnings.map(Rec.id_of)
		if by.size(): row["occludedBy"] = by
		row["behindCamera"] = plan.checks.behindCamera; rows.append(row)
	if bad.size() == n: return bad[0]          # what refuses every candidate is wrong with the call itself
	var good := rows.filter(func(r: Dictionary) -> bool: return not (r.has("refused") or r.clipped or r.occluded or r.behindCamera)); var pick: int = asked if JS.is_num(asked) else good[0].n if asked == "clear" and good.size() else 0; var head := "Measured %d candidates (checks.candidates)." % n
	if pick > n: return _refuse("INVALID_ARGUMENT", "install %d: there are %d candidates." % [pick, n])
	if pick == 0: return {"state": st, "affectedIds": [], "summary": "%s None framed%s." % [head, ": no candidate is clear" if asked is String and asked == "clear" else ""], "checks": {"candidates": rows}}
	if rows[pick - 1].has("refused"): return _refuse("INVALID_ARGUMENT", "install %d: that candidate was refused (%s)." % [pick, rows[pick - 1].refused])
	var done := _framed(base.merged({"framing": args.candidates[pick - 1]}, true), st)
	if done.has("error"): return done
	done.summary = Rec.cut("%s %s" % [head, "Framed %d:%s" % [pick, done.summary.trim_prefix("Framed")]], 240); done.checks = done.checks.merged({"candidates": rows}, true); return done

# ---------------------------------------------------------------- by name
## "" when the command can be used on this state, else why not.
static func available(id: String, st: Dictionary) -> String:
	var rows := shots_of(st)
	match id:
		"shot.create": return "" if Cuts.add_at(rows, st.frame, st.frameCount, null).size() != rows.size() or Cuts.append_growing(rows, st.frameCount, null, LONGEST) != null else "The take is at its longest (%d frames); shorten or remove a shot first." % LONGEST
		"shot.split": return "" if rows.any(func(s: Dictionary) -> bool: return st.frame > s.startFrame and st.frame <= s.endFrame) else "The playhead (frame %d) is not inside a shot after its first frame; move it with operate_studio { frame }." % st.frame
		"shot.clearCameraRail": return "" if rows.any(func(s: Dictionary) -> bool: return Block.create(s.get("camera")).cameraRail != null) else "No shot has a camera rail; lay one with shot.setCameraRail."
		"shot.duplicate", "shot.remove", "shot.setRange", "shot.setCameraRail", "shot.setCameraMode", "shot.rename", "shot.reorder": return "" if rows.size() else "There are no shots yet; add one with shot.create."
	return ""
static func _done(id: String, st: Dictionary, args: Dictionary) -> Dictionary:
	var shot: Variant = null; var rows := shots_of(st); var to: Variant = args.get("shotId")
	if args.has("shotId") and id != "shot.captureCamera":
		shot = Rec.find(rows, to)
		if shot == null: return _gone(to)
	match id:
		"shot.create": return _made(st)
		"shot.duplicate": return _copied(st, shot)
		"shot.setCameraRail": return _railed(st, args)
		"shot.setRange": return _ranged(st, shot, args.range)
		"shot.recordKeys": return _recorded(st, shot, args.keys)
		"shot.addKey": return _keyed(st, shot, args.frame)
		"shot.setTimeline": return _shortened(st, args.frameCount)
		"shot.setLens": return {"state": _lensed(st, args.fovDeg)}
		"shot.replace": return {"state": with_shots(st, args.shots)}
		"shot.captureCamera": return {"state": _captured(st, to)}
		"shot.placeCamera": return {"state": _placed(st, args)}
		"shot.split":
			if st.frame <= shot.startFrame or st.frame > shot.endFrame: return _refuse("TARGET_NOT_READY", "The playhead (frame %d) is not inside %s after its first frame." % [st.frame, shot.name])
			return {"rows": Cuts.cut_at(rows, to, st.frame, view_of(st))}
		"shot.remove": return {"rows": Cuts.remove(rows, to)}
		"shot.reorder": return {"rows": Cuts.reorder(rows, to, args.startFrame, st.frameCount)}
		"shot.rename": return {"rows": Cuts.rename(rows, to, args.name)}
		"shot.clearCameraRail":
			if Block.create(shot.get("camera")).cameraRail == null: return _refuse("TARGET_NOT_READY", "%s has no camera rail." % (shot.name if shot.name else to))
			return {"with": {"camera": Block.without_rail(shot.get("camera"))}}
		"shot.setCameraMode":
			if args.mode == "rail" and Block.create(shot.get("camera")).cameraRail == null: return _refuse("TARGET_NOT_READY", "%s has no camera rail; lay one with shot.setCameraRail." % (shot.name if shot.name else to))
			return {"with": {"camera": Block.update(shot.get("camera"), {"mode": args.mode})}}
		"shot.setCamera": return {"with": {"camera": Block.update(shot.get("camera"), args.patch)}}
		"shot.setOptics": return {"with": {"optics": Optics.repair(args.optics)}}
		"shot.setReview": return {"with": {"review": Review.repair(args.review, shot.startFrame, shot.endFrame)}}
		"shot.clearKeys": return {"with": {"cameraKeys": []}}
		"shot.removeKey": return {"keys": Cuts.remove_key(shot.cameraKeys, args.keyId)}
		"shot.moveKey": return {"keys": Cuts.move_key(shot.cameraKeys, args.keyId, clampi(args.frame, shot.startFrame, shot.endFrame))}
		"shot.setKeyEase": return {"keys": Ids.update(shot.cameraKeys, args.keyId, func(k: Dictionary) -> Dictionary: var n := k.duplicate(); n.erase("ease"); return n if args.ease == null else k.merged({"ease": args.ease}, true), "cameraKeys")}
	return _refuse("INVALID_ARGUMENT", "Unknown shot command \"%s\"." % id)
## One command on a state: {state, affectedIds, summary, checks?, warnings?} or {error, code?}.
static func run(id: String, st: Dictionary, given: Variant = {}) -> Dictionary:
	if not LIST.has(id): return _refuse("INVALID_ARGUMENT", "Unknown shot command \"%s\". Known: %s." % [id.left(64), JS.joined(LIST.keys(), ", ")])
	if not (given == null or given is Dictionary): return _refuse("INVALID_ARGUMENT", "$.args: must be a record.")
	var args := _read(id, given if given != null else {}); var wrong := _wrong(id, args)
	if wrong != "": return _refuse("INVALID_ARGUMENT", wrong)
	var off := available(id, st)
	if off != "": return _refuse("TARGET_NOT_READY", off)
	if id == "shot.frame":
		var own: bool = not st.get("kept") is Dictionary; var framed := _chosen(args, st.merged({"kept": {}}, true) if own else st)          # travel.gd: motions are compiled once a command
		if own and framed.get("state") is Dictionary: framed.state.erase("kept")
		if framed.has("warnings") and framed.warnings.is_empty(): framed.erase("warnings")
		return framed
	var got := _set_fields(st, args) if id == "shot.set" else _done(id, st, args); var to: Variant = args.get("shotId")
	if got.has("with"): var more: Dictionary = got.with; got = {"state": _patched(st, to, func(s: Dictionary) -> Dictionary: return s.merged(more, true))}
	if got.has("keys"): var keys: Variant = got.keys; got = keys if keys is Dictionary else {"state": _patched(st, to, func(s: Dictionary) -> Dictionary: return s.merged({"cameraKeys": keys}, true))}
	if got.has("rows"): got = got.rows if got.rows is Dictionary else {"state": with_shots(st, got.rows)}
	if got.has("error"): return got
	var next: Dictionary = got.state
	if next.has("error"): return next
	if id == "shot.set": return {"state": next, "affectedIds": got.ids, "summary": got.summary}.merged({"warnings": got.warnings} if got.warnings.size() else {})
	var before := shots_of(st); var after := shots_of(next); var changed := after.filter(func(s: Dictionary) -> bool: var b: Variant = Rec.find(before, s.id); return b == null or not Rec.same(b, s)).map(Rec.id_of) + before.filter(func(s: Dictionary) -> bool: return Rec.find(after, s.id) == null).map(Rec.id_of); changed = changed.slice(0, 100)
	var said: String = LIST[id][0]; var summary := said + "."
	if changed.size(): summary = "%s: %s." % [said, "; ".join(PackedStringArray(changed.map(func(i: String) -> Variant: return Rec.find(after, i)).filter(func(s: Variant) -> bool: return s != null).map(label)))]
	if got.has("note"): summary = Rec.cut("%s: %s" % [summary.trim_suffix("."), got.note], 240)
	return {"state": next, "affectedIds": changed if changed.size() else [to if to != null else st.get("sceneId", "scene")], "summary": summary}
