extends RefCounted
## addons/godot_clay/clay_stage.gd — the bridge between a host scene and the camera engine (cam_rig.gd).
## Used by the headless CLI (cli/clay_cli.gd) and the camera tool (tool/camtool.gd); a project may use it too.
## License: AGPL-3.0-or-later (see LICENSE; part of godot_clay, whose engine is ported from CozyClay).
##
## The host is the root node of the scene. Every hook is optional: a scene with no script at all still works
## (a still scene, subjects found by node name).
##
##   func clay_apply(f: int) -> void              pose the whole scene at frame f. Must be random access: the same f
##                                                gives the same picture whatever was shown before.
##                                                (without it: the AnimationPlayer named by opts.anim is seeked to
##                                                f / fps; without that the scene is treated as still)
##   func clay_subject(id: String, f: int)        where subject <id> stands at frame f, a pure function. Returns
##                                                null | { x, y, z, yaw, ex, ey, ez } | { pos, yaw?, eye? | eye_height? }
##                                                | Vector3 (the forms cam_rig.gd documents)
##                                                (without it: subjects are Node3Ds, found by clay_subjects() or by
##                                                node name; their path is recorded once by calling clay_apply for
##                                                every frame of the range: slower, and only 32 bit exact)
##   func clay_subjects()                         the subject ids the tool offers: ["hero", ...], or
##                                                { "hero": <Node3D | NodePath> } for the recorded kind
##   func clay_frame_range() -> Array             [first, last] (inclusive)
##   func clay_fps() -> float                     default 24
##   func clay_camera() -> Camera3D               default: the viewport's current camera, else the first Camera3D
##                                                in the scene, else a new one
##   func clay_targets() -> Dictionary            named points { "<name>": [x, y, z] } (merged over the file's)
##   func clay_cuts() -> Array                    shot starts for the tool's timeline: [f, ...] or [{ "from", "id" }, ...]
##   func clay_preview(light: bool) -> void       tool only: switch expensive effects off while scrubbing
##   func clay_error() -> String                  why the scene could not start ("": it did): info and stills stop with it
## A host that animates by itself (_process, autoplaying AnimationPlayer) should stand still while it is driven:
## the root carries metadata "clay_driven" (set before its _ready when the CLI / the tool load the scene).
##
## A recorded Node3D subject: feet = its global position, yaw = its rotation about Y (it faces its local +Z),
## eyes = a child named "ClayEye" if there is one, else metadata "clay_eye_height" (metres), else 1.58 m up.

const ClayRig := preload("res://addons/godot_clay/cam_rig.gd")

var root: Node = null
var cam: Camera3D = null
var made_camera := false          # true = the scene had no Camera3D and one was added
var first := 0
var last := 240
var has_range := false            # false = the host gave no range (the caller may fit it to the blocks)
var fps := 24.0
var targets: Dictionary = {}
var anim: AnimationPlayer = null
const NONE := -1073741824
var cur := NONE                   # the frame the scene is posed at
var _home_xf := Transform3D()
var _home_fov := 75.0
var _nodes := {}                  # id -> Node3D (recorded subjects)
var _rec := {}                    # id -> Array of { x, y, z, yaw, ex, ey, ez }, one per frame of [first, last]


## opts: "first", "last", "fps", "anim" (an animation name of the scene's AnimationPlayer)
func setup(scene_root: Node, opts: Dictionary = {}) -> void:
	root = scene_root
	if root.has_method("clay_fps"):
		fps = float(root.clay_fps())
	if opts.has("fps"):
		fps = float(opts.fps)
	if opts.has("anim"):
		for a in root.find_children("*", "AnimationPlayer", true, false):
			if (a as AnimationPlayer).has_animation(str(opts.anim)):
				anim = a
				anim.play(str(opts.anim))
				anim.pause()
				last = int(floor(anim.get_animation(str(opts.anim)).length * fps))
				has_range = true
				break
		if anim == null:
			push_warning("[clay] no AnimationPlayer in the scene has an animation \"%s\"" % str(opts.anim))
	if root.has_method("clay_frame_range"):
		var r: Variant = root.clay_frame_range()
		if r is Array and r.size() >= 2:
			first = int(r[0])
			last = int(r[1])
			has_range = true
	if opts.has("first"):
		first = int(opts.first)
		has_range = true
	if opts.has("last"):
		last = int(opts.last)
		has_range = true
	last = maxi(last, first)
	if root.has_method("clay_targets"):
		var t: Variant = root.clay_targets()
		if t is Dictionary:
			targets = t
	if root.has_method("clay_subjects"):
		var s: Variant = root.clay_subjects()
		if s is Dictionary:
			for id in s:
				var n: Variant = s[id]
				if n is NodePath or n is String:
					n = root.get_node_or_null(NodePath(str(n)))
				if n is Node3D:
					_nodes[str(id)] = n
	if root.has_method("clay_camera"):
		cam = root.clay_camera()
	if cam == null and root.is_inside_tree():
		cam = root.get_viewport().get_camera_3d()
	if cam == null:
		var cs := root.find_children("*", "Camera3D", true, false)
		if not cs.is_empty():
			cam = cs[0]
	if cam == null:
		cam = Camera3D.new()
		cam.name = "ClayCamera"
		cam.position = Vector3(0.0, 1.6, 5.0)
		root.add_child(cam)
		made_camera = true
	cam.make_current()
	root.set_meta("clay_driven", true)             # a host that plays by itself (_process) can see it is being driven
	_home_xf = cam.global_transform if cam.is_inside_tree() else cam.transform
	_home_fov = cam.fov


## connect a rig to this scene (subjects, targets, fps)
func bind(rig: RefCounted) -> void:
	rig.fps = fps
	rig.subject_fn = subject_at
	for k in targets:
		rig.targets[k] = targets[k]
	rig.invalidate()


func _pose(f: int) -> void:
	if root.has_method("clay_apply"):
		root.clay_apply(f)
	elif anim != null:
		anim.seek(maxf(float(f) / fps, 0.0), true)


## pose the scene at frame f. The camera goes back to where the scene had it first; the host's clay_apply may then
## move it, and after that the caller puts the authored framing on top (rig.apply_to(stage.cam, f)).
func apply(f: int) -> void:
	cur = f
	if cam.is_inside_tree():
		cam.global_transform = _home_xf
	else:
		cam.transform = _home_xf
	cam.fov = _home_fov
	_pose(f)


func subject_ids() -> Array:
	if root.has_method("clay_subjects"):
		var s: Variant = root.clay_subjects()
		if s is Dictionary:
			return s.keys()
		if s is Array:
			return s
	return _nodes.keys()


func subject_at(id: String, f: int) -> Variant:
	if root.has_method("clay_subject"):
		return root.clay_subject(id, f)
	if not _rec.has(id):
		if not _nodes.has(id):
			var n := root.find_child(id, true, false)
			if not (n is Node3D):
				return null
			_nodes[id] = n
		_record()
	var a: Array = _rec[id]
	return a[clampi(f - first, 0, a.size() - 1)]


static func read_node(n: Node3D) -> Dictionary:
	var t := n.global_transform
	var p := t.origin
	var e := p + Vector3(0.0, float(n.get_meta("clay_eye_height", ClayRig.EYE_HEIGHT)), 0.0)
	var eye := n.get_node_or_null("ClayEye")
	if eye is Node3D:
		e = (eye as Node3D).global_position
	return {"x": float(p.x), "y": float(p.y), "z": float(p.z), "yaw": float(t.basis.orthonormalized().get_euler(EULER_ORDER_YXZ).y),
		"ex": float(e.x), "ey": float(e.y), "ez": float(e.z)}


# every known subject node over [first, last], one pass over the scene, then back to the frame that was showing
func _record() -> void:
	var moving := root.has_method("clay_apply") or anim != null
	for id in _nodes:
		_rec[id] = []
	for f in range(first, last + 1):
		if moving:
			_pose(f)
		for id in _nodes:
			(_rec[id] as Array).append(read_node(_nodes[id]))
		if not moving:
			break
	if moving and cur != NONE:
		_pose(cur)


func cuts() -> Array:
	if root.has_method("clay_cuts"):
		var c: Variant = root.clay_cuts()
		if c is Array:
			return c
	return []


func has_preview() -> bool:
	return root.has_method("clay_preview")


func preview(light: bool) -> void:
	if root.has_method("clay_preview"):
		root.clay_preview(light)


## instantiate a scene file (null = it is not a scene). The root gets metadata "clay_driven" = true.
## The arguments a scene was started with. A host scene that reads its own `key=value` arguments (like motion_sheet=)
## should call this instead of OS.get_cmdline_user_args(): the CLI's batch mode renders many shots in one launch, so
## the real command line cannot differ per shot; the CLI gives each scene its own list as meta "clay_user_args".
## In a single launch the list is the real command line, so the result is the same either way.
static func user_args(scene: Node) -> PackedStringArray:
	if scene != null and scene.has_meta("clay_user_args"):
		return scene.get_meta("clay_user_args")
	return OS.get_cmdline_user_args()


static func open_scene(path: String, user_args: Variant = null) -> Variant:
	if not ResourceLoader.exists(path):
		return null
	var ps: Variant = load(path)
	if not (ps is PackedScene):
		return null
	var n := (ps as PackedScene).instantiate()
	if user_args != null:
		n.set_meta("clay_user_args", PackedStringArray(user_args))
	n.set_meta("clay_driven", true)                    # set before the scene's _ready: a host that plays by itself can stand still
	return n
