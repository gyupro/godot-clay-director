extends Node
## addons/godot_clay/cli/stage_cli.gd: `clay.sh stage`: a CozyClay scene (things, lamps, look) changed by commands, written back, drawn, and what stands where told as JSON.
## License: AGPL-3.0-or-later (godot_clay). Arguments (key=value after `--`):
##   stage_scene=FILE    a scenes document, a .cclayproject or one scene (stage/scene_file.gd)      stage_name=ID    which scene of it (default: the one that was open)
##   stage_do=FILE       commands, one after the other: [{"do": "object.add", "args": {..}}, ..]; also {"name" | "id": .., "args": ..}. One that is refused stops it: nothing is written
##                       A picture or a model of this computer comes in with {"do": "asset.import", "args": {"file": "chair.glb", "placeAs": "mesh" | "cutout" | "backdrop"}} (beside the commands' file)
##   stage_save=FILE     where the changed scene goes (default: back into stage_scene; "none": nowhere)
##   stage_out=FILE.png|.webp  a picture (needs a window, so no --headless); without an ending: what CLAY_PICTURES says    stage_at=F[,F..]  frames (default 0; more than one: FILE_f0048.png)    stage_size=WxH (default: the scene's own)
##   stage_camera=FILE   camera blocks of cam_rig.gd (default: the scene's camera, else its shot's first framing, else one that shows all there is)    stage_theme=dark | light    stage_finish=toon
##   stage_json=FILE     where the report goes
## Exit code 0 done, 2 bad input or a refused command.
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const SceneFile := preload("res://addons/godot_clay/stage/scene_file.gd")
const Commands := preload("res://addons/godot_clay/stage/commands.gd")
const Made := preload("res://addons/godot_clay/stage/made.gd")
const Facts := preload("res://addons/godot_clay/stage/facts.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Rig := preload("res://addons/godot_clay/cam_rig.gd")
const Pictures := preload("res://addons/godot_clay/cli/pictures.gd")
var args := {}
var report := {}

func run(given: PackedStringArray) -> int:
	for s: String in given: var i := s.find("="); if i > 0: args[s.left(i)] = s.substr(i + 1)
	var bad: String = await _run(); if bad != "": report.error = bad; printerr("stage: ", bad)
	var text := JSON.stringify(report, "  ", false) + "\n"; var to: String = args.get("stage_json", "")
	if to == "": print(text)
	else: var f := FileAccess.open(to, FileAccess.WRITE); f.store_string(text); f.close()
	return 2 if bad != "" else 0

func _run() -> String:
	var path: String = args.get("stage_scene", ""); var opened := SceneFile.read(path, args.get("stage_name", "")); if opened.has("error"): return opened.error
	var scene: Dictionary = opened.scene; report = {"scene": scene.id, "file": path}; if opened.unread.size(): report.unread = opened.unread.size()
	if args.has("stage_do"): var bad := _commands(opened, args.stage_do); if bad != "": return bad
	if args.has("stage_do") and args.get("stage_save") != "none":
		var to: String = args.get("stage_save", path); if not SceneFile.write(to, opened): return "cannot write %s" % to
		report.saved = to
	var frames: Array = Array(str(args.get("stage_at", "0")).split(",", false)).map(func(s: String) -> int: return int(s)); if frames.is_empty(): frames = [0]
	report.things = scene.objects.map(func(o: Dictionary) -> Dictionary: return {"id": o.id, "name": o.name, "kind": o.renderer, "at": [Rec.tidy(o.x), Rec.tidy(o.y), Rec.tidy(o.z)]}.merged({"hidden": true} if Things.is_hidden(o, scene.objects, scene.characters) else {}))
	var lamps := preload("res://addons/godot_clay/stage/build/lights.gd").pick(scene.objects); report.lamps = {"drawn": lamps.drawn, "shadows": lamps.shadows, "notDrawn": lamps.left_out, "withoutShadow": lamps.shadowless}
	if scene.characters.size(): report.notDrawn = {"characters": scene.characters.map(func(c: Dictionary) -> String: return c.id)}          # people come with stage 5
	if args.get("stage_out", "") != "": return await _draw(opened, frames)
	return ""

func _commands(opened: Dictionary, path: String) -> String:
	var scene: Dictionary = opened.scene
	if not FileAccess.file_exists(path): return "no such file: %s" % path
	var text := FileAccess.get_file_as_string(path); var list: Variant = JS.parse(text) if Rec.is_json(text) else null; if list is Dictionary: list = list.get("commands", [list])
	if not list is Array: return "%s holds no list of commands" % path
	Made.hold(Made.new_ledger(scene.objects)); report.commands = []; var i := 0; scene.files = opened.files
	var v := SceneFile.view(opened, 0.0); if v["from"] != "things": scene.camera = {"position": v.pos, "lookAt": v.look_at, "yaw": atan2(v.pos[0] - v.look_at[0], v.pos[2] - v.look_at[2])}
	for c: Variant in list:
		var id: Variant = null; for k: String in ["do", "name", "id"]: if id == null: id = JS.field(c, k)
		var given := JS.dict(JS.field(c, "args")).duplicate(true); if given.get("file") is String and not given.file.is_absolute_path(): given.file = path.get_base_dir().path_join(given.file)
		for r: Variant in [given.get("reference")] + JS.list(given.get("views")).map(func(v: Variant) -> Variant: return JS.field(v, "reference")): if r is Dictionary and r.get("file") is String and not r.file.is_absolute_path(): r.file = path.get_base_dir().path_join(r.file)
		var said := Commands.run(scene, JS.text(id), given, {"origin": "cli"}); report.commands.append({"do": id}.merged(said)); i += 1
		if not said.ok: return "command %d (%s) refused, %s: %s" % [i, JS.text(id), said.code, said.message]
	return ""

func _draw(opened: Dictionary, frames: Array) -> String:
	if DisplayServer.get_name() == "headless": return "a picture needs a window: run without --headless"
	var scene: Dictionary = opened.scene; var want := str(args.get("stage_size", "")).split("x"); var size := Vector2i(int(want[0]), int(want[1])) if want.size() == 2 else SceneFile.size_of(scene.stage); if size.x < 16 or size.y < 16 or size.x > 8192 or size.y > 8192: return "a picture of %s pixels cannot be drawn" % args.stage_size
	var Nodes := load("res://addons/godot_clay/stage/build/thing_nodes.gd"); var Lights := load("res://addons/godot_clay/stage/build/lights.gd"); var StageSet := load("res://addons/godot_clay/stage/build/stage_set.gd")
	var port := SubViewport.new(); port.size = size; port.msaa_3d = Viewport.MSAA_4X; port.positional_shadow_atlas_size = 4096; port.render_target_update_mode = SubViewport.UPDATE_ALWAYS; port.own_world_3d = true; get_tree().root.add_child(port); Pictures.hurry(); await get_tree().process_frame          # what was put in before the first frame is not in the tree yet
	var root := Node3D.new(); port.add_child(root); var cam := Camera3D.new(); port.add_child(cam); cam.make_current(); cam.near = 0.1; cam.far = 100.0
	var nodes: Dictionary = Nodes.build(root, scene.objects, opened.files); var lamps: Dictionary = Lights.build(root, scene.objects, nodes)
	StageSet.build(root, scene.stage, {"theme": args.get("stage_theme", "dark"), "deck": scene.stage.get("floor", true) != false, "maps": opened.files}); if args.get("stage_finish") == "toon": load("res://addons/godot_clay/stage/build/finish.gd").dress(root)
	var rig: RefCounted = null; if args.has("stage_camera"): rig = Rig.new(); if not rig.load_file(args.stage_camera): return "no camera blocks in %s" % args.stage_camera
	var out: String = args.stage_out; if not out.get_extension().to_lower() in ["png", "webp"]: out += "." + Pictures.ending()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir()); report.stills = []; var files := Pictures.new(); var warm := false
	for f: int in frames:
		Nodes.place(nodes, scene.objects, f, opened.take, {}, scene.characters); Lights.place(lamps, scene.objects, f, opened.take, {}, scene.characters); var from := "blocks"
		if rig == null or not rig.apply_to(cam, f):
			var v := SceneFile.view(opened, f, _boxes(nodes)); from = v["from"]; cam.fov = v.fov; cam.position = Vector3(v.pos[0], v.pos[1], v.pos[2]); var to := Vector3(v.look_at[0], v.look_at[1], v.look_at[2]); var way := to - cam.position
			if way.length() > 1e-6: cam.look_at(to, Vector3.UP if absf(way.normalized().y) < 0.9999 else Vector3.FORWARD)
		if not warm: for i in 10: await get_tree().process_frame          # until everything is on the graphics card
		warm = true
		var name := out if frames.size() == 1 else "%s_f%04d.%s" % [out.get_basename(), f, out.get_extension()]; await files.shot(port, name)
		report.stills.append({"frame": f, "file": name, "size": [size.x, size.y], "camera": {"from": from, "pos": [cam.position.x, cam.position.y, cam.position.z].map(func(v: float) -> float: return snappedf(v, 0.001)), "fov": snappedf(cam.fov, 0.01)}})
	var bad := await files.done(); StageSet.remove(root); port.free(); return bad
static func _boxes(nodes: Dictionary) -> Array:
	var out := []
	for thing: Node3D in nodes.values():
		for n: Node in thing.find_children("*", "GeometryInstance3D", true, false): if n.is_visible_in_tree(): out.append(n.global_transform * n.get_aabb())
	return out
