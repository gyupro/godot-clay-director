extends Node3D
## tools/look_compare/compare.gd — renders the comparison shots of the look port (the Godot half of out/look_compare).
##   godot --rendering-driver d3d12 --path . res://tools/look_compare/compare.tscn -- spec=<shots.json> out=<dir> [only=<name,...>]
## shots.json: { "size": [640, 360], "shots": [ { "name", "stage": { apply_stage opts }, "camera": { "pos", "look_at", "mm" },
##   "objects": [ { "kind", "id", "material", "finish", "color", "auto_color", "position": [x, y, z], "rot", "rotX", "rotZ", "scale": [x, y, z] } ],
##   "figures": [ { ClayFigure.build spec } ], "sculpts": [ { "recipe", "position", "rot" } ], "effects": { "records": [...], "frame", "fps" },
##   "part_colours": "off" | "shaded" | "flat", "auto_color": bool } ] }
## The CozyClay half is captured from a running studio (cclay live capture) with the same objects and camera; pair.py
## puts the two side by side and prints the differences, sheet.py makes the contact sheets.
## License: AGPL-3.0-or-later (godot_clay).

const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const SETTLE := 6


func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a.get("spec", "")))
	var out: String = a.get("out", "out/look_compare")
	DirAccess.make_dir_recursive_absolute(out)
	var only: PackedStringArray = a.get("only", "").split(",", false)
	var size := Vector2i(int(spec["size"][0]), int(spec["size"][1]))
	get_window().size = size
	var cam := Camera3D.new()
	cam.near = 0.1
	cam.far = 100.0
	add_child(cam)
	cam.make_current()
	for shot: Dictionary in spec["shots"]:
		if not only.is_empty() and not only.has(shot["name"]):
			continue
		var content := Node3D.new()
		content.name = "Content"
		add_child(content)
		_build(content, shot)
		var c: Dictionary = shot["camera"]
		cam.position = _v3(c["pos"])
		cam.look_at(_v3(c["look_at"]), Vector3.UP)
		cam.fov = rad_to_deg(2.0 * atan(20.25 / 2.0 / float(c["mm"])))
		ClayLook.apply_stage(content, shot.get("stage", {}))
		for i in SETTLE:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(out.path_join(str(shot["name"]) + ".png"))
		print("[compare] ", shot["name"], " ", img.get_width(), "x", img.get_height())
		ClayLook.remove_stage(content)
		remove_child(content)
		content.free()
		await get_tree().process_frame
	get_tree().quit(0)


static func _v3(v: Variant) -> Vector3:
	return Vector3(v[0], v[1], v[2])


func _build(content: Node3D, shot: Dictionary) -> void:
	for o: Dictionary in shot.get("objects", []):
		var opts := o.duplicate()
		opts["position"] = _v3(o.get("position", [0, 0, 0]))
		if o.has("scale"):
			opts["scale"] = _v3(o["scale"])
		if shot.get("auto_color", false):
			opts["auto_color"] = true
		content.add_child(ClayLook.primitive(o.get("kind", "cube"), opts))
	if shot.has("figures") and ResourceLoader.exists("res://addons/godot_clay/look/clay_figure.gd"):
		var fig: Script = load("res://addons/godot_clay/look/clay_figure.gd")
		for f: Dictionary in shot["figures"]:
			var spec := f.duplicate()
			if shot.has("part_colours"):
				spec["part_colours"] = shot["part_colours"]
			content.add_child(fig.build(spec))
	if shot.has("sculpts"):
		var sculpt: Script = load("res://addons/godot_clay/look/clay_sculpt.gd")
		for s: Dictionary in shot["sculpts"]:
			var node: Node3D = sculpt.build(s["recipe"])
			if shot.get("auto_color", false):
				node.set_meta("clay_id", str(s.get("id", "sculpt")))
				ClayLook.apply_auto_color(node)
			node.position = _v3(s.get("position", [0, 0, 0]))
			node.rotation.y = deg_to_rad(s.get("rot", 0.0))
			content.add_child(node)
	if shot.has("effects"):
		var fx_script: Script = load("res://addons/godot_clay/look/clay_effects.gd")
		var e: Dictionary = shot["effects"]
		var fx: Node3D = fx_script.create(e["records"], float(e.get("fps", 24.0)))
		content.add_child(fx)
		fx.set_frame(float(e.get("frame", 0)))
