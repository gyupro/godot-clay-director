extends Node3D
## demo/look_demo.gd — CozyClay's look in a Godot scene: every material preset, a posed mannequin, a proxy figure,
## a sculpt and a smoke effect on the stage. Press F6 on demo/look_demo.tscn, or draw it from the command line:
##   bash addons/godot_clay/bin/clay.sh stills --scene res://demo/look_demo.tscn --camera demo/look_camera.json --out out/look
## Keys: 1..8 the lighting presets, T the theme (light / dark), P part colours, A auto colour.
## The mannequin is Mixamo's Y Bot, which is not part of this addon: with COZYCLAY pointing at a CozyClay install
## (or the file in res://addons/godot_clay/models/) it is loaded, otherwise a proxy figure stands in.
## License: AGPL-3.0-or-later (godot_clay).

const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const ClayFigure := preload("res://addons/godot_clay/look/clay_figure.gd")
const ClaySculpt := preload("res://addons/godot_clay/look/clay_sculpt.gd")
const ClayEffects := preload("res://addons/godot_clay/look/clay_effects.gd")

const FPS := 24.0
const WAVE := {"bones": {
	"lArm": [1.5632, 0.1164, -0.2889], "lForeArm": [-0.0076, 0.0003, -0.0874], "rArm": [0.2, -0.3, -0.6], "rForeArm": [0.1, -1.2, 0.2],
	"head": [0.15, -0.35, 0], "spine": [0.05, 0.1, 0], "lUpLeg": [-0.35, 0, 0.05], "lLeg": [0.5, 0, 0]}}
const CRITTER := {"parts": [
	{"id": "body", "shape": "blob", "size": [0.6, 0.8, 0.5], "taper": 0.3, "color": "#d9a066"},
	{"id": "head", "shape": "blob", "size": [0.4, 0.4, 0.4], "position": [0, 0.55, 0], "parent": "body", "color": "#e8b88a"},
	{"id": "eye", "shape": "blob", "size": [0.06, 0.08, 0.05], "position": [0.1, 0.05, 0.18], "parent": "head", "mirror": true, "color": "#222222"}]}

## The stage: studio | day | overcast | golden | dusk | night | interior | stage
@export var lighting := "studio"
@export_enum("light", "dark") var theme := "light"
## Off: the scene is built but left in Godot's own light (the CLI's --look then dresses it).
@export var apply_look := true

var content: Node3D
var mannequin: Node3D
var effects: Node3D
var part_colours := "off"
var auto_colour := false
var _t := 0.0


func _ready() -> void:
	content = Node3D.new()
	content.name = "Content"
	add_child(content)
	# every preset: a drum with a ball on it, two rows
	var names := ClayLook.presets()
	for i in names.size():
		var at := Vector3((i % 7 - 3) * 1.5, 0.0, -2.6 if i < 7 else -0.6)
		var drum := ClayLook.primitive("cylinder", {"id": names[i] + "-drum", "material": names[i], "position": at, "scale": Vector3(0.8, 0.45, 0.8)})
		var ball := ClayLook.primitive("sphere", {"id": names[i] + "-ball", "material": names[i], "position": at + Vector3(0, 0.45, 0), "scale": 0.7})
		content.add_child(drum)
		content.add_child(ball)
		var label := Label3D.new()
		label.text = names[i]
		label.font_size = 72
		label.pixel_size = 0.005
		label.modulate = Color(0.15, 0.16, 0.18)
		label.outline_size = 0
		label.rotation.x = -PI / 2.0
		label.position = at + Vector3(0, 0.006, 0.66)
		content.add_child(label)
	# finishes on one colour
	var finishes := ClayLook.finishes()
	for i in finishes.size():
		content.add_child(ClayLook.primitive("cube", {"id": "finish-" + finishes[i], "material": "plastic", "finish": finishes[i], "color": "#3f6fb5",
			"position": Vector3(-6.3, 0, -2.6 + i * 1.0), "rot": 20, "scale": 0.6}))
	# figures
	mannequin = ClayFigure.build({"name": "Mannequin", "model": "y-bot-tpose", "position": Vector3(-1.4, 0, 2.4), "rot": 15, "pose": WAVE})
	content.add_child(mannequin)
	content.add_child(ClayFigure.build({"name": "Proxy", "model": "proxy-figure", "posture": "sit", "position": Vector3(2.8, 0, 2.2), "rot": -30}))
	content.add_child(ClayFigure.build({"name": "ProxyStanding", "model": "proxy-figure", "position": Vector3(6.2, 0, -1.6), "rot": -20, "tint": "#d98a6a"}))
	# a sculpt and smoke over it
	var critter: Node3D = ClaySculpt.build(CRITTER, {"name": "Critter"})
	critter.position = Vector3(0.9, 0.4, 2.5)
	critter.rotation.y = deg_to_rad(-15)
	critter.set_meta("clay_id", "critter")
	content.add_child(critter)
	effects = ClayEffects.create([
		{"id": "smoke", "x": 5.2, "y": 0.5, "z": 1.8, "effect": {"preset": "smoke", "rate": 80, "opacity": 0.5, "seed": 4}},
		{"id": "steam", "x": -4.0, "y": 0.62, "z": 2.2, "effect": {"preset": "steam"}}], FPS)
	content.add_child(effects)
	content.add_child(ClayLook.primitive("cylinder", {"id": "chimney", "material": "brick", "position": Vector3(5.2, 0, 1.8), "scale": Vector3(0.35, 0.5, 0.35)}))
	content.add_child(ClayLook.primitive("cylinder", {"id": "mug", "material": "ceramic", "color": "#c24a3b", "position": Vector3(-4.0, 0, 2.2), "scale": Vector3(0.3, 0.6, 0.3)}))
	effects.set_frame(96)
	if apply_look and not has_meta("clay_look_external"):
		_dress()


func _dress() -> void:
	ClayLook.remove_stage(content)
	ClayLook.apply_stage(content, {"preset": lighting, "theme": theme})
	if auto_colour:
		ClayLook.apply_auto_color(content)


func _process(dt: float) -> void:
	if has_meta("clay_driven"):
		return
	_t += dt
	effects.set_frame(_t * FPS)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var presets := ClayLook.lighting_presets()
	var n: int = event.keycode - KEY_1
	if n >= 0 and n < presets.size():
		lighting = presets[n]
	elif event.keycode == KEY_T:
		theme = "dark" if theme == "light" else "light"
	elif event.keycode == KEY_P:
		part_colours = {"off": "shaded", "shaded": "flat", "flat": "off"}[part_colours]
		ClayFigure.set_part_colours(mannequin, part_colours)
		return
	elif event.keycode == KEY_A:
		auto_colour = not auto_colour
	else:
		return
	_dress()


# ------------------------------------------------------------------ the godot_clay hooks (camera tool, CLI)
func clay_frame_range() -> Array:
	return [0, 119]


func clay_fps() -> float:
	return FPS


func clay_apply(f: int) -> void:
	effects.set_frame(float(f))


func clay_subjects() -> Array:
	return ["mannequin"]


func clay_subject(id: String, _f: int) -> Variant:
	if id != "mannequin":
		return null
	return {"x": -1.4, "y": 0.0, "z": 2.4, "yaw": deg_to_rad(15.0), "ex": -1.4, "ey": 1.6, "ez": 2.4}
