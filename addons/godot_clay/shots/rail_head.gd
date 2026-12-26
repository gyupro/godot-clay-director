extends RefCounted
## The head of a camera on rails: whether it turns to what the shot follows, the angle a hand gave it, and the turns at the marks of a crane.
## Ported from CozyClay 3.3.10: src/camera-rail-head.js.   License: AGPL-3.0-or-later (godot_clay).
## head: null (turns to its subject) | {yawDeg, pitchDeg} (and that much more) | {follow: false, yawDeg, pitchDeg} (holds this angle). Yaw to the left and pitch
## up are positive; samples carry them in radians.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const Cam := preload("res://addons/godot_clay/cam_math.gd")
const DEG := PI / 180.0
const PITCH := 85.0
const PITCH_MORE := 170.0

static func _tenth(v: float) -> float: var r := JS.round_to(v, 1); return 0.0 if r == 0.0 else r
static func wrap_deg(v: float) -> float: var w := fmod(fmod(v + 180.0, 360.0) + 360.0, 360.0) - 180.0; return 180.0 if w == -180.0 and v > 0.0 else w
static func clone(v: Variant) -> Variant:
	if not (v is Dictionary or v is Array): return null
	var d := JS.dict(v); var follow: bool = not (d.get("follow") is bool and d.follow == false); var most := PITCH_MORE if follow else PITCH
	var yaw := _tenth(wrap_deg(d.yawDeg)) if JS.is_num(d.get("yawDeg")) else 0.0; var pitch := _tenth(clampf(d.pitchDeg, -most, most)) if JS.is_num(d.get("pitchDeg")) else 0.0
	if follow: return {"yawDeg": yaw, "pitchDeg": pitch} if yaw or pitch else null
	return {"follow": false, "yawDeg": yaw, "pitchDeg": pitch}
## The turn of a crane's mark; what is zero is left out.
static func mark_turn(p: Variant) -> Dictionary:
	var out := {}; var yaw := _tenth(wrap_deg(p.yawDeg)) if p is Dictionary and JS.is_num(p.get("yawDeg")) else 0.0; var pitch := _tenth(clampf(p.pitchDeg, -PITCH, PITCH)) if p is Dictionary and JS.is_num(p.get("pitchDeg")) else 0.0
	if yaw: out["yawDeg"] = yaw
	if pitch: out["pitchDeg"] = pitch
	return out
## What the marks turn the head by at this share of the rail, or null when none does.
static func turn_at(crane: Variant, progress: float) -> Variant:
	var points: Variant = JS.field(crane, "points")
	if not points is Array or not points.any(func(p: Dictionary) -> bool: return JS.truthy(p.get("yawDeg")) or JS.truthy(p.get("pitchDeg"))): return null
	var at := func(key: String) -> float: return Cam.monotone_cubic(points.map(func(p: Dictionary) -> Array: return [p.t, Rec.opt(p, key, 0.0)]), clampf(progress, 0.0, 1.0))
	return {"yawDeg": at.call("yawDeg"), "pitchDeg": at.call("pitchDeg")}
## Where the camera looks as it passes this share of the rail: the frame of the shot nearest to it, or null.
static func view_at(track: Variant, shot: Variant, rail: Variant, t: Variant) -> Variant:
	if not track is Array or not shot is Dictionary or not JS.has_field(rail, "length") or not JS.is_num(t): return null
	var best: Variant = null; var least := INF
	for f in range(int(shot.startFrame), int(shot.endFrame) + 1):
		var s: Variant = track[f] if f >= 0 and f < track.size() else null
		if not s is Dictionary or not JS.is_num(s.get("s")): continue
		var d := absf(s.s / rail.length - t)
		if d < least: least = d; best = {"yaw": s.yaw, "pitch": s.pitch}
	return best
static func apply(sample: Variant, head: Variant, turn: Variant = null) -> Variant:
	if sample == null or (head == null and turn == null): return sample
	var own: bool = head is Dictionary and head.get("follow") is bool and head.follow == false; var h: Dictionary = head if head is Dictionary else {}; var t: Dictionary = turn if turn is Dictionary else {}; var out: Dictionary = sample.duplicate()
	out["yaw"] = (0.0 if own else float(sample.yaw)) + (float(Rec.opt(h, "yawDeg", 0.0)) + float(Rec.opt(t, "yawDeg", 0.0))) * DEG
	out["pitch"] = clampf((0.0 if own else float(sample.pitch)) + (float(Rec.opt(h, "pitchDeg", 0.0)) + float(Rec.opt(t, "pitchDeg", 0.0))) * DEG, -PITCH * DEG, PITCH * DEG); return out
## The head that turns a camera shown as `sample` to `look`.
static func from_look(head: Variant, sample: Dictionary, look: Dictionary) -> Variant:
	var h: Dictionary = head if head is Dictionary else {}; var out := {}
	if h.get("follow") is bool and h.follow == false: out["follow"] = false
	out["yawDeg"] = float(Rec.opt(h, "yawDeg", 0.0)) + wrap_deg((look.yaw - sample.yaw) / DEG); out["pitchDeg"] = float(Rec.opt(h, "pitchDeg", 0.0)) + (look.pitch - sample.pitch) / DEG; return clone(out)
static func _same_place(a: Dictionary, b: Dictionary) -> bool: return ["x", "y", "z"].all(func(k: String) -> bool: return absf(a[k] - b[k]) < 1e-3)
## How a change by hand reads: {hold: false, head} it was turned; {hold: true, head?} it stands where the last move by hand (`left`) put it; null: it was moved.
static func hand_turn(shown: Dictionary, position: Dictionary, look: Dictionary, left: Variant) -> Variant:
	if _same_place(position, shown.camera.pos): return {"hold": false, "head": from_look(shown.get("head"), shown.camera, look)}
	if left == null or not _same_place(position, left.position): return null
	if absf(left.yaw - look.yaw) > 1e-6 or absf(left.pitch - look.pitch) > 1e-6: return {"hold": true, "head": from_look(shown.get("head"), shown.camera, look)}
	return {"hold": true}
static func shown_pitch(camera: Variant, follow_pitch := 0.0) -> float:
	var head: Variant = JS.field(camera, "head"); var own := float(Rec.opt(head, "pitchDeg", 0.0)) if head is Dictionary else 0.0
	return own if head is Dictionary and head.get("follow") is bool and head.follow == false else own + (0.0 if JS.has_field(camera, "aim") else follow_pitch)
static func toggle_follow(head: Variant, shown: Dictionary) -> Variant: return null if head is Dictionary and head.get("follow") is bool and head.follow == false else clone({"follow": false, "yawDeg": shown.yaw / DEG, "pitchDeg": shown.pitch / DEG})
