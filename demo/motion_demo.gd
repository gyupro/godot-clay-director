extends Node3D
## demo/motion_demo.gd — the motion system on CozyClay's mannequin: it walks a path with planted feet, sits on a chair,
## looks at and reaches for a box, waves, gets up and runs off, while a follow camera stays on it.
## Press F6 on demo/motion_demo.tscn, or from the command line:
##   bash addons/godot_clay/bin/clay.sh stills --scene res://demo/motion_demo.tscn --camera demo/motion_demo.json --frames 0..470:10 --out out/motion_demo
##   bash addons/godot_clay/bin/clay.sh info   --scene res://demo/motion_demo.tscn --camera demo/motion_demo.json --frames 0,120,300
## Everything is in ONE file, demo/motion_demo.json: the cue sheet ("cast", "seats", "targets", "cues"), the furniture
## ("props") and the camera blocks ("camera"). Another sheet: pass  -- motion_sheet=<file.json>  after the command.
## The clips come from tools/fetch_anims.sh (CC0, THIRD_PARTY.md); without them the figure still walks, sits and reaches.
## The mannequin is Mixamo's Y Bot from a CozyClay install (COZYCLAY); without it a proxy figure slides along the path.
## License: AGPL-3.0-or-later (godot_clay).

const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const ClayMotion := preload("res://addons/godot_clay/motion/clay_motion.gd")

@export_file("*.json") var sheet_file := "res://demo/motion_demo.json"
## The stage: studio | day | overcast | golden | dusk | night | interior | stage
@export var lighting := "studio"
## Off: the scene is built but left in Godot's own light (the CLI's --look then dresses it).
@export var apply_look := true
@export var autoplay := true

var sheet := {}
var motion: ClayMotion
var rig: ClayRig
var content: Node3D
var _t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("motion_sheet="):
			sheet_file = a.substr(13)
	sheet = ClayMotion.load_sheet(sheet_file)
	content = Node3D.new()
	content.name = "Content"
	add_child(content)
	# the furniture: boxes named in the sheet; the ones marked "surface" are what a hand may lie on
	var surfaces: Dictionary = sheet.get("surfaces", {}).duplicate()
	for p: Dictionary in sheet.get("props", []):
		var size := Vector3(p.size[0], p.size[1], p.size[2])
		var at := Vector3(p.pos[0], p.pos[1], p.pos[2])
		content.add_child(ClayLook.primitive(str(p.get("shape", "cube")), {"id": p.id, "material": p.get("material", "wood"), "color": p.get("color"),
			"position": at, "rot": float(p.get("rot", 0.0)), "scale": size}))
		if p.get("surface", false):
			surfaces[p.id] = {"pos": [at.x, at.y + size.y * 0.5, at.z], "size": p.size, "yaw": deg_to_rad(float(p.get("rot", 0.0)))}
	sheet["surfaces"] = surfaces
	motion = ClayMotion.new()
	motion.setup(sheet, {}, content)
	if apply_look and not has_meta("clay_look_external"):
		ClayLook.apply_stage(content, {"preset": lighting})
	rig = ClayRig.new()
	rig.fps = motion.fps
	rig.subject_fn = clay_subject
	rig.load_data(sheet)
	clay_apply(clay_frame_range()[0])
	rig.apply_to($Camera3D, clay_frame_range()[0])


func _process(dt: float) -> void:
	if not autoplay or has_meta("clay_driven"):          # the CLI / the camera tool drive the frames themselves
		return
	_t += dt
	var r := clay_frame_range()
	var f: int = r[0] + int(_t * motion.fps) % (r[1] - r[0] + 1)
	clay_apply(f)
	rig.apply_to($Camera3D, f)


# ------------------------------------------------------------------ the godot_clay hooks
func clay_frame_range() -> Array:
	return motion.frame_range()


func clay_fps() -> float:
	return motion.fps


func clay_subjects() -> Array:
	return motion.subjects()


func clay_targets() -> Dictionary:
	return sheet.get("targets", {})


## Feet, facing, eyes (and velocity) of a figure at frame f, straight from the motion plan: a pure function.
func clay_subject(id: String, f: int) -> Variant:
	return motion.subject(id, f)


func clay_apply(f: int) -> void:
	motion.apply(f)
