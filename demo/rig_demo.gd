extends Node3D
## demo/rig_demo.gd - a plain body made here from bones up: a skeleton, a skin and its weights, legs that find their feet (rules "ik" with limits). It walks,
## turns on the spot, sits down on a stool and lifts both arms. All of it is demo/rig_demo.json (addons/godot_clay/rig/sheet.gd says what goes in).
## demo/rig_hold.json: a hand that holds on to a post while the body goes down and up, and lets go in the middle of it (IK to FK).
##   bash addons/godot_clay/bin/clay.sh rig check --sheet demo/rig_demo.json                                      the numbers: feet, limits, elbows and knees
##   bash addons/godot_clay/bin/clay.sh stills --scene res://demo/rig_demo.tscn --camera demo/rig_demo.json --frames 1..281:20 --out out/rig_demo
##   -- rig_bones=1   the bones as sticks instead of the body      rig_sheet=FILE   another sheet (its camera too: --camera FILE)
## License: AGPL-3.0-or-later (godot_clay).

const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")
const ClayStage := preload("res://addons/godot_clay/clay_stage.gd")
const Sheet := preload("res://addons/godot_clay/rig/sheet.gd")

@export_file("*.json") var sheet_file := "res://demo/rig_demo.json"
@export var move := "all"
@export var autoplay := true

var character := {}
var skeleton: Skeleton3D
var sticks: MeshInstance3D
var rig: ClayRig
var hips := {}
var _t := 0.0

func _ready() -> void:
	var bones := false
	for a: String in ClayStage.user_args(self):
		if a.begins_with("rig_sheet="): sheet_file = a.substr(10)
		if a == "rig_bones=1": bones = true
	character = Sheet.read(sheet_file); for line: String in character.bad: push_error(line)
	if character.bad: return
	var content := Node3D.new(); content.name = "Content"; add_child(content); var body := Sheet.scene(character); content.add_child(body); skeleton = body.get_node("Skeleton3D")
	for m: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false): m.material_override = ClayLook.clay_material("#c9785a"); m.visible = not bones
	if bones: sticks = MeshInstance3D.new(); sticks.mesh = ImmediateMesh.new(); sticks.material_override = ClayLook.flat_material("#ffffff"); skeleton.add_child(sticks)
	for p: Dictionary in character.sheet.get("props", []): content.add_child(ClayLook.primitive(p.kind, {"material": p.get("material"), "position": Sheet.v3(p.at), "scale": Sheet.v3(p.size)}))
	if not has_meta("clay_look_external"): ClayLook.apply_stage(content, {"preset": "studio"})
	rig = ClayRig.new(); rig.fps = character.fps; rig.subject_fn = clay_subject; rig.load_data(character.sheet); clay_apply(clay_frame_range()[0]); rig.apply_to($Camera3D, clay_frame_range()[0])

func _process(dt: float) -> void:
	if not autoplay or has_meta("clay_driven") or character.bad: return
	_t += dt; var r := clay_frame_range(); var f: int = r[0] + int(_t * character.fps) % (r[1] - r[0] + 1); clay_apply(f); rig.apply_to($Camera3D, f)

func clay_frame_range() -> Array: return [int(character.moves[move].from), int(character.moves[move].to)] if character.moves.has(move) else [0, 0]
func clay_fps() -> float: return character.fps
func clay_subjects() -> Array: return ["body"]

## Where the body stands at a frame: under its hips, facing as they do.
func clay_subject(_id: String, f: int) -> Variant:
	if not hips.has(f): var p: Array[Transform3D] = Sheet.pose_at(character, move, f).frames(); hips[f] = p[character.armature.at("hips")]
	var h: Transform3D = hips[f]; return {"x": h.origin.x, "y": 0.0, "z": h.origin.z, "yaw": atan2(h.basis.x.z * -1.0, h.basis.x.x), "ex": h.origin.x, "ey": h.origin.y + 0.65, "ez": h.origin.z, "vx": 0.0, "vy": 0.0, "vz": 0.0}

func clay_apply(f: int) -> void:
	var pose: RefCounted = Sheet.pose_at(character, move, f); pose.show(skeleton)
	if sticks == null: return
	var m: ImmediateMesh = sticks.mesh; var frames: Array[Transform3D] = pose.frames(); m.clear_surfaces(); m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in frames.size():       # an eight-sided stick per bone, thickest near its head
		var l: float = character.armature.length(character.armature.bones[i].name); var a := frames[i].origin; var b := frames[i] * Vector3(0, l, 0); var r := l * 0.1; var goal: bool = "_goal" in character.armature.bones[i].name; m.surface_set_color(Color("#4a86c8") if goal else Color("#e9b44c"))
		for k in 4:
			var p := frames[i] * (Vector3(cos(k * PI / 2.0), 0, sin(k * PI / 2.0)) * r + Vector3(0, l * 0.15, 0)); var q := frames[i] * (Vector3(cos((k + 1) * PI / 2.0), 0, sin((k + 1) * PI / 2.0)) * r + Vector3(0, l * 0.15, 0))
			for v: Vector3 in [a, p, q, b, q, p]: m.surface_add_vertex(v)
	m.surface_end()
