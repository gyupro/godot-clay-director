extends Node3D
## tests/batch_probe.gd — a scene that records the user args it was started with (batch mode test): writes
## <probe_out>/probe_<probe>.txt holding every arg. Draws one cube so a still has something in it.
const ClayStage := preload("res://addons/godot_clay/clay_stage.gd")

func _ready() -> void:
	var a := ClayStage.user_args(self)
	var dir := ""
	var tag := "none"
	for s in a:
		if s.begins_with("probe_out="):
			dir = s.substr(10)
		elif s.begins_with("probe="):
			tag = s.substr(6)
	if dir != "":
		var f := FileAccess.open("%s/probe_%s.txt" % [dir, tag], FileAccess.WRITE)
		f.store_string("\n".join(a))
		f.close()
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.position = Vector3(0, 0.5, 0)
	add_child(m)

func clay_apply(_f: int) -> void:
	pass

func clay_frame_range() -> Array:
	return [0, 10]

func clay_fps() -> float:
	return 24.0

func clay_subject(_id: String, _f: int) -> Variant:
	return null
