extends RefCounted
## What a shot's lens does besides its length: the picture shifted across the film (uprights stay upright), and whom it is focused on.
## Ported from CozyClay 3.3.10: src/camera-optics.js.   License: AGPL-3.0-or-later (godot_clay).
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")

## {shiftX, shiftY: shares of the picture, focusTargetId}, or null when all of it is at rest.
static func repair(v: Variant) -> Variant:
	if not v is Dictionary: return null
	var x := clampf(Rec.finite(v, "shiftX", 0.0), -0.5, 0.5); var y := clampf(Rec.finite(v, "shiftY", 0.0), -0.5, 0.5); var id: Variant = Rec.trim(v.focusTargetId) if v.get("focusTargetId") is String else ""
	return {"shiftX": x, "shiftY": y, "focusTargetId": id if id != "" else null} if x or y or id != "" else null

## The lens on a camera of Godot. Without a shift it stays an ordinary one; with one Camera3D needs the size of its near plane and how far its middle lies off.
static func apply(cam: Camera3D, fov_deg: float, optics: Variant, aspect: float) -> void:
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	if optics == null or not (optics.shiftX or optics.shiftY): cam.set_perspective(fov_deg, cam.near, cam.far); return
	var f := frustum(fov_deg, aspect, cam.near, optics); cam.set_frustum(f.size, f.offset, cam.near, cam.far)
static func frustum(fov_deg: float, aspect: float, near: float, optics: Dictionary) -> Dictionary:
	var h := 2.0 * near * tan(deg_to_rad(fov_deg) / 2.0); return {"size": h, "offset": Vector2(-float(optics.shiftX) * h * aspect, -float(optics.shiftY) * h)}

static func focus_distance(from: Variant, to: Variant) -> Variant:
	if not (from is Dictionary and to is Dictionary): return null
	var d := sqrt(pow(Rec.num(from, "x") - Rec.num(to, "x"), 2.0) + pow(Rec.num(from, "y") - Rec.num(to, "y"), 2.0) + pow(Rec.num(from, "z") - Rec.num(to, "z"), 2.0)); return d if is_finite(d) else null
