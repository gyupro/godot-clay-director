extends RefCounted
## addons/godot_clay/look/clay_figure.gd — CozyClay's clay figures: the bone-less proxy figure and the rigged mannequin
## (Mixamo Y Bot / X Bot), with its clay, its joint shade, part colours and FK poses.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/proxy-figure.jsx       ProxyFigure, proxyYaw (a capsule body, a sphere head, legs on the floor when seated)
##   src/character-kind.js      PROXY_* sizes
##   src/stage-characters.jsx   RiggedCharacter (0.01 x stature, the clay material, body tint x 0.9, joints x 0.62)
##   src/poses.js               POSE_BONES, DEFAULT_POSE, normalizeBoneName, applyPose, applyHipsOffset
##   src/stage-startup-defaults.js  REST_BONES (every joint is reset before a pose is applied)
##   src/part-colours.js        PART_COLOURS, partForBone, applyPartColours (flat / shaded)
## License: AGPL-3.0-or-later (godot_clay).
##
##   const ClayFigure := preload("res://addons/godot_clay/look/clay_figure.gd")
##   add_child(ClayFigure.build({"model": "proxy-figure", "posture": "sit", "position": Vector3(2, 0, 1), "rot": -35}))
##   var bot := ClayFigure.build({"model": "y-bot-tpose", "tint": "#e8d8c8", "pose": {"bones": {"rArm": [0.2, -0.3, -0.6]}}})
##   ClayFigure.apply_pose(bot, {"bones": {...}, "rootY": -0.2});  ClayFigure.set_part_colours(bot, "flat")
##
## The mannequin files are Mixamo's and are not part of this addon. build() looks for <model>.fbx (or .glb) in
## spec.models_dir, in res://addons/godot_clay/models/, in the project setting godot_clay/models_dir and in
## $COZYCLAY/dist/models (a CozyClay install has them); spec.model may also be a path to any Mixamo-named rig.
## When no file is found a proxy figure stands in and the node's meta "clay_figure_fallback" says why.

const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")

const PROXY_FIGURE_MODEL := "proxy-figure"
const PROXY_BODY_RADIUS := 0.22
const PROXY_BODY_HEIGHT := 1.45
const PROXY_HEAD_RADIUS := 0.12
const PROXY_HEAD_LIFT := 0.13
const PROXY_SIT_TORSO_HEIGHT := 0.85
const PROXY_SIT_LEG_REACH := 0.55
const CLAY_ROUGHNESS := 0.66
const BODY_TINT := 0.9
const JOINT_TINT := 0.62
const DEFAULT_TINT := "#ffffff"

## The editable joints: [id, canonical Mixamo bone name].
const POSE_BONES := [
	["hips", "mixamorigHips"], ["spine", "mixamorigSpine"], ["chest", "mixamorigSpine1"], ["upperChest", "mixamorigSpine2"],
	["neck", "mixamorigNeck"], ["head", "mixamorigHead"], ["lShoulder", "mixamorigLeftShoulder"], ["rShoulder", "mixamorigRightShoulder"],
	["lArm", "mixamorigLeftArm"], ["rArm", "mixamorigRightArm"], ["lForeArm", "mixamorigLeftForeArm"], ["rForeArm", "mixamorigRightForeArm"],
	["lHand", "mixamorigLeftHand"], ["rHand", "mixamorigRightHand"], ["lUpLeg", "mixamorigLeftUpLeg"], ["rUpLeg", "mixamorigRightUpLeg"],
	["lLeg", "mixamorigLeftLeg"], ["rLeg", "mixamorigRightLeg"], ["lFoot", "mixamorigLeftFoot"], ["rFoot", "mixamorigRightFoot"],
]
## The shape a character spawns in: [x, y, z] Euler triples in radians (three's XYZ order), each a rotation composed
## onto the joint's rest rotation.
const DEFAULT_POSE := {
	"id": "default",
	"bones": {
		"lArm": [1.5632, 0.1164, -0.2889], "rArm": [1.5632, -0.1164, 0.2889],
		"lForeArm": [-0.0076, 0.0003, -0.0874], "rForeArm": [-0.0076, -0.0003, 0.0874],
	},
}
## Which colour names each limb: [part, bones, hex]. Head and torso carry no hue.
const PART_COLOURS := [
	["torso", ["Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"], "#FFFFFF"],
	["head", ["Head", "HeadTop_End"], "#8C8C8C"],
	["leftUpperArm", ["LeftArm"], "#FFBB00"], ["rightUpperArm", ["RightArm"], "#0077FF"],
	["leftForeArm", ["LeftForeArm"], "#CCFF00"], ["rightForeArm", ["RightForeArm"], "#0000FF"],
	["leftHand", ["LeftHand"], "#55FF00"], ["rightHand", ["RightHand"], "#7700FF"],
	["leftThigh", ["LeftUpLeg"], "#00FF22"], ["rightThigh", ["RightUpLeg"], "#EE00FF"],
	["leftShin", ["LeftLeg"], "#00FF99"], ["rightShin", ["RightLeg"], "#FF0099"],
	["leftFoot", ["LeftFoot", "LeftToeBase", "LeftToe_End"], "#00EEFF"],
	["rightFoot", ["RightFoot", "RightToeBase", "RightToe_End"], "#FF0022"],
]


static func models() -> PackedStringArray:
	return PackedStringArray(["proxy-figure", "y-bot-tpose", "x-bot-tpose"])


static func _color(c: Variant) -> Color:
	if c is Color:
		return c
	return Color.html(str(c)) if c != null and Color.html_is_valid(str(c)) else Color.html(DEFAULT_TINT)


static func _v3(v: Variant, fallback: Vector3) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and v.size() >= 3:
		return Vector3(v[0], v[1], v[2])
	return fallback


# CozyClay also sets envMapIntensity 0.35 on this material, which in three r187 scales only a material's own envMap:
# the figure has none, so the number does nothing and is left out.
static func _clay(color: Color, vertex_colors: bool = false) -> ShaderMaterial:
	return ClayLook.look_material({"material": "clay", "color": color, "vertex_colors": vertex_colors}, {"roughness": CLAY_ROUGHNESS})


## three's Color.multiplyScalar works on the linear colour.
static func _shade(c: Color, k: float) -> Color:
	var l := c.srgb_to_linear()
	return Color(l.r * k, l.g * k, l.b * k).linear_to_srgb()


## Builds one figure. spec (all optional): model ("proxy-figure" default | "y-bot-tpose" | "x-bot-tpose" | a file),
## posture ("stand" | "sit" | "lie": the proxy figure only), position (Vector3 or [x, y, z]; y is the feet) or x / y / z,
## rot (yaw in degrees), scale (the person's stature factor), tint ("#rrggbb" or Color), pose ({ bones, rootY } or the
## bones map itself; null: the default standing pose), part_colours ("off" | "shaded" | "flat"), models_dir, name.
static func build(spec: Dictionary = {}) -> Node3D:
	var model: String = str(spec.get("model", PROXY_FIGURE_MODEL))
	var root: Node3D = null
	var why := ""
	if model != PROXY_FIGURE_MODEL:
		var file := find_model(model, str(spec.get("models_dir", "")))
		if file == "":
			why = "no file for model '%s' (see clay_figure.gd for where it is looked for)" % model
		else:
			root = _build_rigged(file, spec)
			if root == null:
				why = "could not load " + file
		if root == null:
			push_warning("ClayFigure: " + why + "; a proxy figure stands in")
	if root == null:
		root = _build_proxy(spec)
		if why != "":
			root.set_meta("clay_figure_fallback", why)
	root.name = str(spec.get("name", spec.get("id", "Figure")))
	root.set_meta("clay_figure", model)
	var pos := _v3(spec.get("position"), Vector3(float(spec.get("x", 0.0)), float(spec.get("y", 0.0)), float(spec.get("z", 0.0))))
	root.position = pos
	return root


# ------------------------------------------------------------------ the proxy figure
static func proxy_yaw(rot: float, posture: String = "stand") -> float:
	return deg_to_rad(rot) + (PI if posture == "lie" else 0.0)


static func _capsule(radius: float, length: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = length + radius * 2.0
	m.radial_segments = 20
	m.rings = 12
	return m


static func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3, name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	parent.add_child(mi)
	return mi


static func _build_proxy(spec: Dictionary) -> Node3D:
	var posture: String = str(spec.get("posture", "stand"))
	var seated := posture == "sit"
	var body_height := PROXY_SIT_TORSO_HEIGHT if seated else PROXY_BODY_HEIGHT
	var material := _clay(_color(spec.get("tint")))
	var root := Node3D.new()
	root.rotation.y = proxy_yaw(float(spec.get("rot", 0.0)), posture)
	root.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	if posture == "lie":
		body.position = Vector3(0, PROXY_BODY_RADIUS, 0)
		body.rotation.x = -PI / 2.0
	_part(body, _capsule(PROXY_BODY_RADIUS, body_height - PROXY_BODY_RADIUS * 2.0), material, Vector3(0, body_height / 2.0, 0), "Torso")
	var head := SphereMesh.new()
	head.radius = PROXY_HEAD_RADIUS
	head.height = PROXY_HEAD_RADIUS * 2.0
	head.radial_segments = 16
	head.rings = 11
	_part(body, head, material, Vector3(0, body_height + PROXY_HEAD_LIFT, 0), "Head")
	if seated:
		# legs on the floor from behind the hip to the reach ahead of it, along local +z: the way the figure faces
		var legs := _part(body, _capsule(PROXY_BODY_RADIUS, PROXY_SIT_LEG_REACH - PROXY_BODY_RADIUS), material,
			Vector3(0, PROXY_BODY_RADIUS, (PROXY_SIT_LEG_REACH - PROXY_BODY_RADIUS) / 2.0), "Legs")
		legs.rotation.x = PI / 2.0
	return root


# ------------------------------------------------------------------ the rigged mannequin
## The file a model name stands for, or "" when there is none.
static func find_model(model: String, models_dir: String = "") -> String:
	if FileAccess.file_exists(model):
		return model
	var dirs: Array[String] = []
	if models_dir != "":
		dirs.append(models_dir)
	dirs.append("res://addons/godot_clay/models")
	if ProjectSettings.has_setting("godot_clay/models_dir"):
		dirs.append(str(ProjectSettings.get_setting("godot_clay/models_dir")))
	if OS.has_environment("COZYCLAY"):
		dirs.append(OS.get_environment("COZYCLAY").path_join("dist/models"))
	for d in dirs:
		for ext: String in [".fbx", ".glb", ".gltf"]:
			var f := d.path_join(model + ext)
			if FileAccess.file_exists(f):
				return f
	return ""


static func _load_scene(file: String) -> Node:
	if file.begins_with("res://") and ResourceLoader.exists(file):
		var packed: Variant = load(file)
		if packed is PackedScene:
			return packed.instantiate()
	var doc: GLTFDocument
	var state: GLTFState
	if file.get_extension().to_lower() == "fbx":
		doc = FBXDocument.new()
		state = FBXState.new()
	else:
		doc = GLTFDocument.new()
		state = GLTFState.new()
	if doc.append_from_file(file, state) != OK:
		return null
	return doc.generate_scene(state)


static func _skeletons(root: Node, out: Array[Skeleton3D] = []) -> Array[Skeleton3D]:
	if root is Skeleton3D:
		out.append(root)
	for c in root.get_children():
		_skeletons(c, out)
	return out


static func _meshes(root: Node, out: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if root is MeshInstance3D:
		out.append(root)
	for c in root.get_children():
		_meshes(c, out)
	return out


static func _build_rigged(file: String, spec: Dictionary) -> Node3D:
	var model := _load_scene(file)
	if model == null or not (model is Node3D):
		return null
	var root := Node3D.new()
	root.rotation.y = deg_to_rad(float(spec.get("rot", 0.0)))
	model.name = "Model"
	root.add_child(model)
	# Mixamo exports centimetres and CozyClay scales the clone by 0.01 x stature. Godot's importer has usually
	# converted the file to metres already: the figure's own height says which.
	var height := 0.0
	for mi in _meshes(model):
		if mi.mesh != null:
			var box: AABB = mi.mesh.get_aabb()
			height = maxf(height, box.size.y * absf(mi.transform.basis.get_scale().y))
	var unit := 0.01 if height > 10.0 else 1.0
	root.set_meta("clay_unit", unit)
	root.set_meta("clay_native_scale", model.scale)
	(model as Node3D).scale = model.scale * unit * float(spec.get("scale", 1.0))
	for mi in _meshes(model):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.extra_cull_margin = 4.0
		mi.set_meta("clay_look_skip", true)
	set_tint(root, spec.get("tint"))
	var parts: String = str(spec.get("part_colours", "off"))
	if parts == "shaded" or parts == "flat":
		set_part_colours(root, parts)
	var pose: Variant = spec.get("pose")
	apply_pose(root, pose if pose is Dictionary else DEFAULT_POSE)
	return root


## Recolours the clay: the body takes the tint x 0.9, the joint shells (Alpha_Joints / Beta_Joints: elbows, knees,
## the bands) a darker shade of it so the segments read as separate pieces. A proxy figure takes the tint as it is.
static func set_tint(figure: Node3D, tint: Variant) -> void:
	var c := _color(tint)
	figure.set_meta("clay_tint", c)
	if figure.get_meta("clay_part_colours", "off") != "off":
		return
	var rigged := not _skeletons(figure).is_empty()
	var body := _shade(c, BODY_TINT) if rigged else c
	var joint := _shade(body, JOINT_TINT)
	for mi in _meshes(figure):
		mi.material_override = _clay(joint if rigged and str(mi.name).to_lower().ends_with("_joints") else body)


static func normalize_bone_name(name: String) -> String:
	var out := ""
	for ch in name:
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out.to_lower()


static func _bone_matches(bone_name: String, target_name: String) -> bool:
	var norm := normalize_bone_name(bone_name)
	var target := normalize_bone_name(target_name)
	return norm == target or norm.ends_with(target) or target.ends_with(norm)


static func _is_descendant(sk: Skeleton3D, bone: int, of: Array) -> bool:
	var p := sk.get_bone_parent(bone)
	while p >= 0:
		if of.has(p):
			return true
		p = sk.get_bone_parent(p)
	return false


static func _euler_quat(v: Array) -> Quaternion:
	return Basis.from_euler(Vector3(v[0], v[1], v[2]), EULER_ORDER_XYZ).get_rotation_quaternion()


## Applies a pose: { bones: { joint id: [x, y, z] radians }, rootY } or the bones map itself. Every joint is reset to
## its rest first, then each named joint takes its Euler triple composed onto the rest rotation; rootY seats the hips
## that far (metres at stature 1) above or below their rest height. Returns how many joints were found and written.
static func apply_pose(figure: Node3D, pose: Dictionary) -> int:
	var bones: Dictionary = pose.get("bones", pose) if pose.get("bones", pose) is Dictionary else {}
	var applied := 0
	for sk in _skeletons(figure):
		for entry: Array in POSE_BONES:
			var value: Variant = bones.get(entry[0], [0.0, 0.0, 0.0])
			if not (value is Array) or value.size() < 3:
				continue
			var delta := _euler_quat(value)
			var rotated: Array = []
			for b in sk.get_bone_count():
				if not _bone_matches(sk.get_bone_name(b), entry[1]):
					continue
				if not rotated.is_empty() and _is_descendant(sk, b, rotated):
					continue
				rotated.append(b)
				sk.set_bone_pose_rotation(b, delta * sk.get_bone_rest(b).basis.get_rotation_quaternion())
			if not rotated.is_empty():
				applied += 1
		# CozyClay's rootY is in the rig's own units (centimetres for Mixamo)
		var root_y: float = float(pose.get("rootY", 0.0)) if pose.has("rootY") and pose["rootY"] != null else 0.0
		for b in sk.get_bone_count():
			if _bone_matches(sk.get_bone_name(b), "mixamorigHips"):
				var rest := sk.get_bone_rest(b).origin
				var cm: bool = float(figure.get_meta("clay_unit", 1.0)) < 1.0
				sk.set_bone_pose_position(b, rest + Vector3(0, root_y if cm else root_y * 0.01, 0))
				break
	return applied


static func part_for_bone(name: String) -> String:
	var bone := name.to_lower()
	for prefix: String in ["mixamorig:", "mixamorig_", "mixamorig"]:
		if bone.begins_with(prefix):
			bone = bone.substr(prefix.length())
			break
	for entry: Array in PART_COLOURS:
		for candidate: String in entry[1]:
			var c := candidate.to_lower()
			if bone == c or bone.begins_with(c):
				return entry[0]
	return ""


## Part colours: "flat" paints every vertex of the mannequin in the palette colour of the bone that moves it most,
## unlit (a pixel encodes the palette hex exactly); "shaded" the same colours on lit clay; "off" the tinted clay again.
static func set_part_colours(figure: Node3D, mode: String) -> void:
	figure.set_meta("clay_part_colours", mode if mode == "flat" or mode == "shaded" else "off")
	if mode != "flat" and mode != "shaded":
		for mi in _meshes(figure):
			if mi.has_meta("clay_plain_mesh"):
				mi.mesh = mi.get_meta("clay_plain_mesh")
		set_tint(figure, figure.get_meta("clay_tint", null))
		return
	var palette := {}
	for entry: Array in PART_COLOURS:
		palette[entry[0]] = Color.html(entry[2]).srgb_to_linear()
	for mi in _meshes(figure):
		if mi.skin == null or mi.mesh == null:
			continue
		if not mi.has_meta("clay_plain_mesh"):
			mi.set_meta("clay_plain_mesh", mi.mesh)
		var source: Mesh = mi.get_meta("clay_plain_mesh")
		var painted := ArrayMesh.new()
		for s in source.get_surface_count():
			var arrays := source.surface_get_arrays(s)
			var bone_ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var per := bone_ids.size() / maxi(count, 1)
			var colours := PackedColorArray()
			colours.resize(count)
			var by_bind := {}
			for v in count:
				var dominant := 0
				var largest := -1.0
				# three keeps four influences per vertex
				for k in mini(per, 4):
					var w := weights[v * per + k]
					if w > largest:
						largest = w
						dominant = bone_ids[v * per + k]
				if not by_bind.has(dominant):
					var bind_name := str(mi.skin.get_bind_name(dominant))
					if bind_name == "":
						var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
						bind_name = sk.get_bone_name(mi.skin.get_bind_bone(dominant)) if sk != null and mi.skin.get_bind_bone(dominant) >= 0 else ""
					by_bind[dominant] = palette.get(part_for_bone(bind_name), palette["torso"])
				colours[v] = by_bind[dominant]
			arrays[Mesh.ARRAY_COLOR] = colours
			var flags: int = (source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) if source is ArrayMesh else 0
			painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		mi.mesh = painted
		mi.material_override = ClayLook.flat_material("#ffffff", true) if mode == "flat" else _clay(Color.WHITE, true)
