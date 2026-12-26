extends Node3D
## demo/demo.gd — a small host scene for godot_clay: two capsule "actors" and a few crates.
## It shows the whole interface a project implements (addons/godot_clay/clay_stage.gd lists every hook):
##   clay_apply(f)        pose the scene at frame f (random access)
##   clay_subject(id, f)  where an actor stands at frame f (a pure function: no nodes read)
## and how a project plays camera blocks by itself (_process below): press F5.
## License: AGPL-3.0-or-later (godot_clay).

const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")
const FIRST := 0
const LAST := 239
const FPS := 24.0

@export var autoplay := true
@export_file("*.json") var camera_file := "res://demo/camera.json"

var rig: RefCounted = null
var _t := 0.0


func _ready() -> void:
	rig = ClayRig.new()
	rig.fps = FPS
	rig.subject_fn = clay_subject
	rig.load_file(camera_file)
	clay_apply(FIRST)


func _process(dt: float) -> void:
	if not autoplay or has_meta("clay_driven"):          # the CLI / the camera tool drive the frames themselves
		return
	_t += dt
	var f := FIRST + int(_t * FPS) % (LAST - FIRST + 1)
	clay_apply(f)
	rig.apply_to($Camera3D, f)                           # false outside every block: the camera stays as it is


# ------------------------------------------------------------------ the godot_clay hooks
func clay_frame_range() -> Array:
	return [FIRST, LAST]


func clay_fps() -> float:
	return FPS


func clay_subjects() -> Array:
	return ["hero", "walker"]


func clay_targets() -> Dictionary:
	return {"crate": [3.0, 0.5, -2.0]}


func clay_cuts() -> Array:
	return [{"from": 0, "id": "push-in"}, {"from": 96, "id": "follow"}, {"from": 168, "id": "rail"}]


## Feet, facing and eyes of an actor at frame f. Plain floats, nothing read from the scene: the same f always
## gives the same answer, which is what the follow camera's spring needs.
func clay_subject(id: String, f: int) -> Variant:
	match id:
		"hero":                                           # stands at the origin and slowly looks left and right
			return {"x": 0.0, "y": 0.0, "z": 0.0, "yaw": 0.35 * sin(f / 40.0), "ex": 0.0, "ey": 1.55, "ez": 0.0}
		"walker":                                         # waits a second, walks 4 m along +X, turns, walks 3 m along -Z
			var d := minf(maxf(f - 24.0, 0.0) / FPS * 1.3, 7.0)
			var x := -2.5 + minf(d, 4.0)
			var z := 2.5 - maxf(d - 4.0, 0.0)
			var yaw := PI * 0.5 if d < 4.0 else PI      # faces (sin yaw, cos yaw): +X, then -Z
			return {"x": x, "y": 0.0, "z": z, "yaw": yaw, "ex": x, "ey": 1.55, "ez": z}
	return null


func clay_apply(f: int) -> void:
	for id in ["hero", "walker"]:
		var s: Dictionary = clay_subject(id, f)
		var n: Node3D = $Hero if id == "hero" else $Walker
		n.position = Vector3(s.x, s.y, s.z)
		n.rotation = Vector3(0.0, s.yaw, 0.0)
