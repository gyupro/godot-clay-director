extends RefCounted
## A camera that goes from key to key: round the subject instead of through it, the lens in millimetres as a zoom ring turns, each key with a pace of its own.
## Ported from CozyClay 3.3.10: src/camera-move.js (what names a move is in words.gd).   License: AGPL-3.0-or-later (godot_clay).
## A framing: {pos: {x, y, z}, yaw, pitch (radians; yaw to the left and pitch up are positive), fovDeg, rollDeg?}.  film: {sensorId, aspectRatio} (lens.gd)
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const Lens := preload("res://addons/godot_clay/shots/lens.gd")
const PIVOT_Y := 1.3          # a framing's distance goes to the middle of a body
const SUBJECT := 1.8
const PRESETS := {"mocapLocomotion": {"id": "mocapLocomotion", "label": "Mocap: locomotion", "azimuthDeg": 45.0, "height": 2.4, "focalMm": 80.0, "subjectFraction": 0.55},
	"mocapInteraction": {"id": "mocapInteraction", "label": "Mocap: interaction", "azimuthDeg": 45.0, "height": 2.4, "focalMm": 38.0, "subjectFraction": 0.35}}

static func film_of(film: Variant) -> Array: return [film.get("sensorId", Lens.FORMAT), film.get("aspectRatio", Lens.ASPECT)] if film is Dictionary else [Lens.FORMAT, Lens.ASPECT]
## [yaw, pitch] from one place to another.
static func aim(from: Dictionary, to: Dictionary) -> Array:
	var x: float = to.x - from.x; var y: float = to.y - from.y; var z: float = to.z - from.z; return [V64.at2(-x, -z), V64.at2(y, maxf(V64.hyp(x, z), 1e-6))]
static func arc(a: float, b: float) -> float:
	var d := fmod(b - a, TAU)
	if d > PI: d -= TAU
	if d <= -PI: d += TAU
	return d
static func pace(name: Variant, t: float) -> float:
	match name:
		"linear": return t
		"easeIn": return t * t * t
		"easeOut": return 1.0 - V64.pw(1.0 - t, 3.0)
	return 4.0 * t * t * t if t < 0.5 else 1.0 - V64.pw(-2.0 * t + 2.0, 3.0) / 2.0

## A framing as its place about the subject: distance and direction on the floor, height, what it looks at and the lens in mm.
static func about(g: Dictionary, at: Dictionary, film: Variant = null) -> Dictionary:
	var x: float = g.pos.x - at.x; var z: float = g.pos.z - at.z; var r := maxf(V64.hyp(x, z), 1e-6); var h: float = g.pos.y - PIVOT_Y; var far := maxf(V64.hyp(r, h), 1e-6); var cp := V64.cs(g.pitch); var f := film_of(film)
	return {"r": r, "azimuth": V64.at2(x, z), "height": g.pos.y, "aim": {"x": g.pos.x - V64.sn(g.yaw) * cp * far, "y": g.pos.y + V64.sn(g.pitch) * far, "z": g.pos.z - V64.cs(g.yaw) * cp * far}, "focalMm": Lens.fov_to_mm(g.fovDeg * PI / 180.0, f[0], f[1])}
## Between two framings, t 0..1. at: where the subject stands {x, z}, or {from, to} at the two keys.
static func between(a: Dictionary, b: Dictionary, at: Dictionary, t: float, ease_name: Variant = "easeInOut", film: Variant = null) -> Dictionary:
	var k := pace(ease_name, clampf(t, 0.0, 1.0)); var from: Dictionary = at.get("from", at); var to: Dictionary = at.get("to", at); var A := about(a, from, film); var B := about(b, to, film); var r := lerpf(A.r, B.r, k); var az: float = A.azimuth + arc(A.azimuth, B.azimuth) * k
	var pos := {"x": from.x + (to.x - from.x) * k + r * V64.sn(az), "y": A.height + (B.height - A.height) * k, "z": from.z + (to.z - from.z) * k + r * V64.cs(az)}; var look := {}; var f := film_of(film)
	for c: String in ["x", "y", "z"]: look[c] = A.aim[c] + (B.aim[c] - A.aim[c]) * k
	# straight up or down there is no direction to read the yaw from
	var turn: Array = [a.yaw + arc(a.yaw, b.yaw) * k, a.pitch + (b.pitch - a.pitch) * k] if absf(V64.cs(a.pitch)) < 1e-10 or absf(V64.cs(b.pitch)) < 1e-10 else aim(pos, look)
	var out := {"pos": pos, "yaw": turn[0], "pitch": turn[1], "fovDeg": Lens.mm_to_fov(A.focalMm + (B.focalMm - A.focalMm) * k, f[0], f[1]) * 180.0 / PI}; var roll := float(a.get("rollDeg", 0.0)); roll += (float(b.get("rollDeg", 0.0)) - roll) * k
	if roll: out["rollDeg"] = roll
	return out
## The camera at a frame, null without keys. subject: {x, z}, or func(frame) -> {x, z}: then a move rides along with somebody who walks.
static func at_frame(keys: Array, subject: Variant, frame: float, film: Variant = null) -> Variant:
	if keys.is_empty(): return null
	if frame <= keys[0].frame: return keys[0].framing
	if frame >= keys[-1].frame: return keys[-1].framing
	var i := 0
	while frame > keys[i + 1].frame: i += 1
	var a: Dictionary = keys[i]; var b: Dictionary = keys[i + 1]; var at: Dictionary = {"from": subject.call(a.frame), "to": subject.call(b.frame)} if subject is Callable else subject
	return between(a.framing, b.framing, at, (frame - a.frame) / (b.frame - a.frame), a.get("ease"), film)

static func capture(g: Dictionary) -> Dictionary:
	var out := {"pos": {"x": g.pos.x, "y": g.pos.y, "z": g.pos.z}, "yaw": g.yaw, "pitch": g.pitch, "fovDeg": g.fovDeg}
	if g.get("rollDeg"): out["rollDeg"] = g.rollDeg
	return out
## A framing that can be made again round anybody, or null for a name there is none of.
static func preset(id: Variant, subject := {}, film: Variant = null) -> Variant:
	if not id is String or not PRESETS.has(id): return null
	var p: Dictionary = PRESETS[id]; var n := func(k: String, other: float) -> float: return float(subject[k]) if JS.is_num(subject.get(k)) else other
	var x: float = n.call("x", 0.0); var z: float = n.call("z", 0.0); var tall: float = n.call("height", SUBJECT); var f := film_of(film); var fov := Lens.mm_to_fov(p.focalMm, f[0], f[1]) * 180.0 / PI; var far: float = tall / (2.0 * p.subjectFraction * V64.tn(fov * PI / 360.0)); var az: float = p.azimuthDeg * PI / 180.0
	var pos := {"x": x + far * V64.sn(az), "y": p.height, "z": z + far * V64.cs(az)}; var turn := aim(pos, {"x": x, "y": tall * 0.52, "z": z}); return {"id": id, "pos": pos, "yaw": turn[0], "pitch": turn[1], "fovDeg": fov, "focalMm": p.focalMm}
