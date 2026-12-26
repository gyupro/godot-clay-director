extends RefCounted
## What a film shows at one frame: where the subject stands and what the shot's camera sees. A frame is an address: asking twice gives the same twice.
## Ported from CozyClay 3.3.10: src/sample-at.js.   License: AGPL-3.0-or-later (godot_clay).
## scene: {frameCount, fps, fovDeg, filmback: {sensorId, aspectRatio}, cameraTrack (direction.gd), subjectTrack: a frame {x, z}, cameraAnchorTrack: the same for the keys of
##  a camera, cameraAnchor or subject: {x, z} where nothing moves, motion: a take of the old kind {frames, rootPos, anchorFrame, anchorX, anchorZ, rotationDeg}}
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const Move := preload("res://addons/godot_clay/shots/move.gd")
const Block := preload("res://addons/godot_clay/shots/block.gd")
const Rail := preload("res://addons/godot_clay/shots/rail_schedule.gd")

static func _shared(c: Variant, scene: Dictionary) -> Variant:
	if not JS.has_field(c, "pos"): return null
	var film: Dictionary = scene.filmback if scene.get("filmback") is Dictionary else {}; var id: String = Lens.format(Rec.opt(c, "sensorId", Rec.opt(scene, "sensorId", film.get("sensorId")))).id
	var fov: float = c.fovDeg if JS.is_num(c.get("fovDeg")) else scene.fovDeg if JS.is_num(scene.get("fovDeg")) else 45.0; var mm: float = c.focalMm if JS.is_num(c.get("focalMm")) else Lens.fov_to_mm(fov * PI / 180.0, id, film.get("aspectRatio", Lens.ASPECT))
	var out := {"pos": {"x": c.pos.x, "y": c.pos.y, "z": c.pos.z}, "yaw": c.yaw, "pitch": c.pitch, "fovDeg": fov, "focalMm": mm, "sensorId": id}
	if c.get("rollDeg"): out["rollDeg"] = c.rollDeg
	return out
static func on_track(track: Variant, frame: float) -> Variant:
	if not track is Array or track.is_empty(): return null
	var last: int = track.size() - 1; var at := clampf(frame, 0.0, last); var lo := floori(at); var u := at - lo; var a: Variant = track[lo]
	if a == null: return null
	if u == 0.0: return {"x": a.x, "z": a.z}
	var b: Variant = track[mini(lo + 1, last)]; return null if b == null else {"x": a.x + (b.x - a.x) * u, "z": a.z + (b.z - a.z) * u}
static func _root(m: Variant, frame: float) -> Variant:
	if not m is Dictionary or not (m.get("rootPos") is Array or m.get("rootPos") is PackedFloat32Array or m.get("rootPos") is PackedFloat64Array) or not JS.is_num(m.get("frames")) or m.frames < 1: return null
	var last: int = int(m.frames) - 1; var at := clampf(frame, 0.0, last); var from := clampf(Rec.finite(m, "anchorFrame", 0.0), 0.0, last)
	var read := func(f: float, k: int) -> float: var lo := floori(f); var a: float = m.rootPos[lo * 3 + k]; return a + (m.rootPos[mini(lo + 1, last) * 3 + k] - a) * (f - lo)
	var x: float = read.call(at, 0) - read.call(from, 0); var z: float = read.call(at, 2) - read.call(from, 2); var turn := float(Rec.opt(m, "rotationDeg", 0.0)) * PI / 180.0; var c := cos(turn); var s := sin(turn)
	var tidy := func(v: float) -> float: return 0.0 if absf(v) < 1e-12 else v
	return {"x": tidy.call(x * c + z * s) + float(Rec.opt(m, "anchorX", 0.0)), "z": tidy.call(-x * s + z * c) + float(Rec.opt(m, "anchorZ", 0.0))}

## {frame, motionFrame, subject: {x, z} | null, camera: {pos, yaw, pitch, fovDeg, focalMm, sensorId, rollDeg?} | null}
static func at(scene: Variant, shot: Variant, frame: Variant) -> Dictionary:
	var src: Dictionary = scene if scene is Dictionary else {}; var long: int = src.subjectTrack.size() if src.get("subjectTrack") is Array else src.cameraTrack.size() if src.get("cameraTrack") is Array else 1
	var last := maxi(0, (JS.round_i(src.frameCount) if JS.is_num(src.get("frameCount")) else long) - 1); var f := clampf(float(frame) if JS.is_num(frame) else 0.0, 0.0, last); var subject: Variant = on_track(src.get("subjectTrack"), f)
	if subject == null: subject = _root(src.get("motion"), f)
	if subject == null and src.get("subject") is Dictionary: subject = {"x": src.subject.x, "z": src.subject.z}
	var camera: Variant = _camera(src, shot, f, last) if shot is Dictionary else null; var n: Variant = JS.field(src.get("motion"), "frames"); var whole := JS.round_i(f)
	return {"frame": f, "motionFrame": clampi(whole, 0, int(n) - 1) if JS.is_num(n) and n > 0 else whole, "subject": subject, "camera": camera}
static func _camera(src: Dictionary, shot: Dictionary, f: float, last: int) -> Variant:
	var own: Dictionary = shot.camera.duplicate() if shot.get("camera") is Dictionary else {}; var take: Variant = own.get("aimTake"); own.erase("aimTake"); var block := Block.create(own); var track: Variant = src.get("cameraTrack")
	var keyed := func() -> Variant:
		var there: Variant = src.get("cameraAnchor"); if there == null: there = src.get("subject")
		if there == null: there = {"x": 0.0, "z": 0.0}
		if src.get("cameraAnchorTrack") is Array: there = func(at_frame: float) -> Dictionary: var p: Variant = on_track(src.cameraAnchorTrack, at_frame); return p if p != null else {"x": 0.0, "z": 0.0}
		return _shared(Move.at_frame(JS.list(shot.get("cameraKeys")), there, f, src.get("filmback")), src)
	var tracked := func() -> Variant: return _shared(track[clampi(JS.round_i(f), 0, track.size() - 1)], src) if track is Array and track.size() else null
	if block.mode == "keys": return keyed.call()
	if block.mode != "rail": return tracked.call()
	var start := Rec.finite(shot, "startFrame", 0.0); var count: int = maxi(0, JS.round_i(shot.endFrame - start) + 1) if JS.is_num(shot.get("endFrame")) else last + 1; var schedule := Rail.resolve(block.railFollow, block.cameraRail, count); var who := Rail.owner(true, Rail.usable(block.cameraRail), schedule, f - start)
	var out: Variant = keyed.call() if who == "keys" else tracked.call()
	if out == null or take == null or not (who == "rail" or (schedule.kind == "too-short" and JS.field(block.railFollow, "mode") != "off")): return out
	var i: int = JS.round_i(f - start) - int(take.startFrame); var samples: Array = JS.list(take.get("samples"))
	if i >= 0 and i < samples.size(): out["yaw"] = samples[i].yaw; out["pitch"] = samples[i].pitch
	return out
