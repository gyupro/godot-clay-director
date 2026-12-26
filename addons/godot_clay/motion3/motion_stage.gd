extends Node3D
## One compiled take on a stage: the figure, the scene's objects as plain solids, the other people of the request playing their own takes, a camera that
## keeps all of it in the picture.
## License: AGPL-3.0-or-later (godot_clay). `clay.sh motion --spec shot.json --out DIR` draws its stills with this scene; demo/motion3_demo.tscn is it with a spec.
## Arguments after `--` (or the exported values): motion_spec=<request.json>, motion_take=<file made by clay.sh motion --take>, motion_look=<a figure of
## figure/looks.gd, or x-bot | y-bot: the mannequin file of a CozyClay install>, motion_view=<degrees round the figure, 0: from the front>.

const ClayStage := preload("res://addons/godot_clay/clay_stage.gd")
const Motion3 := preload("res://addons/godot_clay/motion3/clay_motion3.gd")
const Player := preload("res://addons/godot_clay/motion3/player.gd")
const RigModel := preload("res://addons/godot_clay/motion3/rig_model.gd")
const JS := preload("res://addons/godot_clay/motion3/js.gd")
const Take := preload("res://addons/godot_clay/motion3/take.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")

@export_file("*.json") var spec_file := ""
@export var figure_look := "cube"
@export var lighting := "studio"
@export var apply_look := true
@export var autoplay := true
@export var view_degrees := 35.0

var player := Player.new()
var figure: Node3D
var others: Array[Player] = []   # the request's other people
var content: Node3D
var report := {}
var error := ""                  # why nothing is on the stage
var _t := 0.0

func _ready() -> void:
	var a := {}
	for s: String in ClayStage.user_args(self): var i := s.find("="); if i > 0: a[s.left(i)] = s.substr(i + 1)
	spec_file = a.get("motion_spec", spec_file); figure_look = a.get("motion_look", figure_look); view_degrees = float(a.get("motion_view", view_degrees)); content = Node3D.new(); content.name = "Content"; add_child(content)
	var request := Motion3.request_of(Motion3.read_json(spec_file)) if spec_file != "" else {}; var take := Motion3.load_take(a.motion_take) if a.has("motion_take") else {}
	if take.is_empty():
		report = Motion3.compile(request)
		if report.has("error"): _stop(str(report.error)); return
		take = report.take
	var scene := Scene.read(request.get("scene")); var nodes := _props(scene, take); var size: float = take.source.size; var model: String = take.source.model
	figure = _body(model, size, "Figure")
	if figure == null: _stop("no figure for the model '%s' with the look '%s'" % [model, figure_look]); return
	content.add_child(figure); var bad := player.setup(take, figure, nodes)
	if figure.has_meta("clay_figure_fallback"): bad = str(figure.get_meta("clay_figure_fallback"))
	if bad != "": _stop(bad); return
	player.fists = true; var cast: Variant = request.get("people")
	for c: Variant in cast if cast is Array else []: if c is Dictionary: _add_other(c, str(request.get("id", "")))
	if apply_look and not has_meta("clay_look_external"): ClayLook.apply_stage(content, {"preset": lighting})
	if get_node_or_null("Camera3D") != null: _frame_camera($Camera3D)
	clay_apply(0)

func _body(model: String, size: float, called: String) -> Node3D:
	if figure_look in ["x-bot", "y-bot"]: return load("res://addons/godot_clay/look/clay_figure.gd").build({"model": figure_look + "-tpose", "name": called, "scale": size})
	return RigModel.build(model, {"look": figure_look, "size": size, "name": called})

## Somebody else of the request where it has them stand. Who has no take is not drawn: the compile knows nothing of them either.
func _add_other(c: Dictionary, own: String) -> void:
	var id := str(c.get("id", "")); var take: Variant = Motion3.load_take(c.take) if c.get("take") is String else c.get("take")
	if id == own or c.get("hidden") or not Take.is_take(take): return
	var from: Dictionary = take.get("source", {}); var body := _body(str(from.get("model", take.rig)), float(from.get("size", 1.0)), id.validate_node_name()); var p := Player.new(); var bad := p.setup(take, body) if body != null else "no figure"
	if bad != "": push_warning("motion_stage: %s is not drawn: %s" % [id, bad]); return
	var at: Array = c.position if JS.is_vec3(c.get("position")) else take.placement.position; content.add_child(body); body.position = Vector3(at[0], at[1], at[2]); body.rotation.y = deg_to_rad(float(c.get("yaw", take.placement.yaw))); body.scale *= float(c.get("scale", 1.0))
	p.fists = true; p.keep_place = true; others.append(p)

func _stop(why: String) -> void: error = why; push_error("motion_stage: " + why)
func clay_error() -> String: return error

## The scene's bodies as solids of their size. Parts of a group hang on a node for the group, so a carried kit moves whole.
func _props(scene: Dictionary, take: Dictionary) -> Dictionary:
	var out := {}; var moved := func(ids: Array) -> bool: return ids.any(func(k: String) -> bool: return take.objects.has(k))
	var groups: Array = scene.groups.keys(); groups.sort_custom(func(a: String, b: String) -> bool: return scene.groups[a].ancestors.size() < scene.groups[b].ancestors.size())
	for id: String in groups:
		var g := Node3D.new(); var up: Array = scene.groups[id].ancestors; g.name = id.validate_node_name(); out[id] = g; (out[up[0]] if up.size() and not take.objects.has(id) else content).add_child(g); g.global_transform = Transform3D(scene.groups[id].R, scene.groups[id].pos)
	for id: String in scene.objects:
		var o: Dictionary = scene.objects[id]; var n := Node3D.new(); n.name = id.validate_node_name(); var h: Vector3 = o.half; var kind: String = o.get("renderer", "cube"); var shape := kind if kind in ["sphere", "cylinder", "cone"] else "cube"
		n.add_child(ClayLook.primitive(shape, {"id": id, "material": "plastic" if o.get("glow") else "wood", "color": "#e8c48a" if o.get("glow") else "#b98a5e" if moved.call([id] + o.get("ancestors", [])) else "#9aa3ab", "position": Vector3.ZERO, "scale": h * 2.0}))
		var up: Array = o.get("ancestors", []); (out[up[0]] if up.size() and not take.objects.has(id) else content).add_child(n); n.global_transform = Transform3D(o.R, o.pos); out[id] = n
	return out

## Straight on the figure's middle from `view_degrees` round it, far enough that every frame of the take is in the picture.
func _frame_camera(cam: Camera3D) -> void:
	var box := AABB(); var first := true
	var base := Transform3D(Basis(Vector3.UP, deg_to_rad(float(player.take.placement.yaw))), Vector3(player.take.placement.position[0], player.take.placement.position[1], player.take.placement.position[2]))
	for who: Player in [player] + others:
		var sk := Motion3.Rigs.skeleton_of(who.take); var place := base if who == player else who.figure.transform
		for f in range(0, player.frame_count(), 4): for p in Take.pose(who.take, sk, Take.frame_of(who.take, f)).P: var w := place * p; box = AABB(w, Vector3.ZERO) if first else box.expand(w); first = false
	box = box.grow(0.25); var dir := (base.basis * Vector3.BACK).rotated(Vector3.UP, deg_to_rad(view_degrees)) + Vector3(0, 0.18, 0); cam.fov = 30.0; cam.position = box.get_center() + dir.normalized() * (box.size.length() * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) * 0.92 + 0.3); cam.look_at_from_position(cam.position, box.get_center()); cam.current = true

func _process(dt: float) -> void:
	if not autoplay or has_meta("clay_driven") or player.frame_count() == 0: return
	_t += dt; clay_apply(int(_t * player.fps()) % player.frame_count())

# ------------------------------------------------------------------ the godot_clay hooks
func clay_frame_range() -> Array: return [0, maxi(player.frame_count() - 1, 0)]
func clay_fps() -> float: return player.fps()
func clay_apply(f: int) -> void:
	player.apply(f)
	for p in others: p.apply(f)
func clay_subjects() -> Array: return ["Figure"]
func clay_subject(_id: String, f: int) -> Variant: var s := player.subject(f); return s if s.size() else null
