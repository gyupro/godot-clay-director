extends Node
## Draws the scenes of scenes.json with the nodes of stage/build, for laying them beside the frames draw.mjs got from CozyClay's own three.js.
##   godot --rendering-driver d3d12 --path . res://tests/stage/draw/pictures.tscn -- list=<scenes.json> out=<dir> [only=name,name] [raw=small,raw: images of picture_pass.gd as numbers too]      License: AGPL-3.0-or-later (godot_clay).
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const Lights := preload("res://addons/godot_clay/stage/build/lights.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const StageSet := preload("res://addons/godot_clay/stage/build/stage_set.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const Finish := preload("res://addons/godot_clay/stage/build/finish.gd")

func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var list: Dictionary = JS.load_file(a.list); var only: PackedStringArray = a.get("only", "").split(",", false); DirAccess.make_dir_recursive_absolute(a.out)
	var cam := Camera3D.new(); add_child(cam); cam.make_current(); get_viewport().msaa_3d = Viewport.MSAA_4X; get_viewport().positional_shadow_atlas_size = 4096
	for scene: Dictionary in list.scenes:
		if only.size() and not scene.name in only: continue
		get_window().size = Vector2i(int(scene.size[0]), int(scene.size[1])); var c: Dictionary = scene.camera
		cam.position = Vector3(c.pos[0], c.pos[1], c.pos[2]); cam.look_at(Vector3(c.look_at[0], c.look_at[1], c.look_at[2])); cam.fov = c.fov; cam.near = c.get("near", 0.1); cam.far = c.get("far", 100.0)
		var root := Node3D.new(); add_child(root); var objects: Array = scene.objects.map(func(o: Dictionary) -> Dictionary: return Things.normalize(o))
		var files := {}
		for id: String in scene.files: files[id] = str(a.list).get_base_dir().path_join(scene.files[id].trim_prefix("/files/"))
		var nodes := Nodes.build(root, objects, files); var lamps := Lights.build(root, objects, nodes); var frame: float = scene.get("frame", 0.0); var take: Dictionary = scene.get("take", {})
		StageSet.build(root, {"lighting": scene.lighting, "keyLight": scene.keyLight}, {"theme": scene.theme, "deck": scene.get("deck", true), "maps": files})
		if scene.get("finish") == "toon": Finish.dress(root)
		Nodes.place(nodes, objects, frame, take); Lights.place(lamps, objects, frame, take)
		for i in 8: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image(); img.save_png(str(a.out).path_join(scene.name + ".png")); print("[pictures] %s %dx%d" % [scene.name, img.get_width(), img.get_height()])
		for name: String in a.get("raw", "").split(",", false): RenderingServer.call_on_render_thread(_numbers.bind(root.find_child(ClayLook.STAGE_NODE, true, false).get_meta("clay_pass"), name, str(a.out).path_join("%s_%s.bin" % [scene.name, name])))
		if a.has("raw"): await RenderingServer.frame_post_draw
		StageSet.remove(root); root.free(); await get_tree().process_frame
	get_tree().quit(0)
static func _numbers(work: RefCounted, name: String, path: String) -> void:
	if work.images.has(name): var f := FileAccess.open(path, FileAccess.WRITE); f.store_buffer(work.rd.texture_get_data(work.images[name][0], 0))
