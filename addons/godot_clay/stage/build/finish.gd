extends RefCounted
## The finish "toon": one look laid over every surface and the whole picture: two steps of light with a hard edge, hard shadows, flat faces, a black outline and crease lines.
## Ported from CozyClay 3.3.10: src/stage-finish.js, src/stage-finish-surface.js.   License: AGPL-3.0-or-later (godot_clay).
## Off is the plain draw and costs nothing: the surfaces then have their plain shaders. The lines themselves are in picture_pass.gd, the light in bands.gdshaderinc.
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const Pass := preload("res://addons/godot_clay/stage/build/picture_pass.gd")
const Tone := preload("res://addons/godot_clay/stage/tone.gd")
const TOON := {"exposure": 1.3, "line": "#0a0a0c", "amount": 1.0, "width": 0.5, "crease": 1.0, "saturation": 1.1}
const PANE := 0.22                    # how much of a glass pane is left under a flat look
const SIDES := 64

static func is_on(root: Node) -> bool: var room := root.get_node_or_null(ClayLook.STAGE_NODE); return room != null and room.has_meta("clay_toon")
## Puts the finish on a stage of stage_set.gd and on everything under `root`. Call it when things, people and lamps are there, and again after anything new.
static func dress(root: Node3D) -> void:
	var room := root.get_node_or_null(ClayLook.STAGE_NODE); assert(room != null, "no stage to finish: stage_set.gd build first")
	if not room.has_meta("clay_toon"): _stage(room)
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false): if n.name != &"Frame" and n.name != &"Grid": _surface(n)
static func _put(name: String, v: Variant) -> void: RenderingServer.global_shader_parameter_set(name, v)
static func _stage(room: Node3D) -> void:
	room.set_meta("clay_toon", true); var look: Dictionary = room.get_meta("clay_look"); var world: WorldEnvironment = room.get_node("Environment"); var env := world.environment; var exposure: float = look.exposure * TOON.exposure
	for n: String in ["Fill", "Rim"]: room.get_node(n).light_specular = 4.0            # Godot hands a sun's number on as it is, a lamp's doubled
	# a hard edge needs an even filter: one tap (Godot's soft ones are strewn by a noise, which the cut turns into dots and which loses thin shadows), fine enough near the camera
	var key: DirectionalLight3D = room.get_node("Key"); key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; key.directional_shadow_split_1 = 0.08; key.directional_shadow_split_2 = 0.2; key.directional_shadow_split_3 = 0.45; key.directional_shadow_blend_splits = false; key.shadow_normal_bias = 1.5
	RenderingServer.directional_shadow_atlas_set_size(8192, true); RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD); RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_put("clay_exposure", exposure); _put("clay_curve", 2.0); env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.tonemap_exposure = 1.0; env.tonemap_white = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED; env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED; _around(env.sky.sky_material)
	var work: Pass.Work = room.get_meta("clay_pass"); var c := Color.html(TOON.line); work.curve = 2.0; work.exposure = exposure; Pass.lines(world, work, {"ink": Vector3(c.r, c.g, c.b), "amount": TOON.amount, "width": TOON.width, "crease": TOON.crease, "saturation": TOON.saturation})
	var haze := Tone.neutral_back(room.get_meta("clay_haze"), exposure); _put("clay_fog_color", Vector3(haze[0], haze[1], haze[2])); room.get_meta("clay_effect_light").fog_color = Color(haze[0], haze[1], haze[2]); ClayLook.light_effects(room.get_parent())
## The light from all around in three flat values: up, down, and to each side.
static func _around(sky: ShaderMaterial) -> void:
	var k: Variant = sky.get_shader_parameter("map_lights"); var t: Texture2D = sky.get_shader_parameter("map"); var side := Image.create_empty(SIDES, 1, false, Image.FORMAT_RGBAF); var up := Vector3.ZERO; var down := Vector3.ZERO
	if t != null and k is float and k > 0.0:
		var img := t.get_image(); img.clear_mipmaps(); img.convert(Image.FORMAT_RGBAF)
		while img.get_width() > 128 and img.get_height() > 2: img.shrink_x2()
		var turn: Variant = sky.get_shader_parameter("turn"); var sum := gather(img, turn if turn is float else 0.0, k); up = sum[0]; down = sum[1]
		for i in SIDES: side.set_pixel(i, 0, Color(sum[2 + i].x, sum[2 + i].y, sum[2 + i].z))
	_put("clay_up_light", up); _put("clay_down_light", down); _put("clay_side_light", ImageTexture.create_from_image(side))
## What faces of the set get from a map, over pi: looking up, down, and to SIDES sides around.
static func gather(img: Image, turn: float, strength: float) -> PackedVector3Array:
	var w := img.get_width(); var h := img.get_height(); var out := PackedVector3Array(); out.resize(2 + SIDES); var sides := range(SIDES).map(func(i: int) -> Vector2: var a := ((i + 0.5) / SIDES - 0.5) * TAU; return Vector2(cos(a), sin(a)))
	for y in h:
		var el := ((y + 0.5) / h - 0.5) * PI; var share := cos(el) * PI / h * TAU / w * strength / PI
		for x in w:
			var c := img.get_pixel(x, y); var light := Vector3(c.r, c.g, c.b) * share; var az := ((x + 0.5) / w - 0.5) * TAU - turn; var flat := Vector2(cos(az), sin(az)) * cos(el); out[0 if el > 0.0 else 1] += light * absf(sin(el))
			for i in SIDES: var k: float = flat.dot(sides[i]); if k > 0.0: out[2 + i] += light * k
	return out

# ------------------------------------------------------------ the surfaces ---

static var _flat := {}
static func _shader(s: Shader) -> Shader:
	if not _flat.has(s):
		var t := Shader.new(); var code := s.code.replace("shader_type spatial;\n", "shader_type spatial;\n#define CLAY_BANDS\n")
		# glass becomes a plain tinted pane: what is behind it is a blurred copy of the frame otherwise, which no flat look reaches
		if "#define CLAY_GLASS\n" in code: code = code.replace("#define CLAY_GLASS\n", "" if "#define CLAY_FADED\n" in code else "#define CLAY_FADED\n")
		t.code = code; _flat[s] = t
	return _flat[s]
static var _depth: ShaderMaterial
static func _depth_of() -> ShaderMaterial:
	if _depth == null: _depth = ShaderMaterial.new(); _depth.shader = Shader.new(); _depth.render_priority = Material.RENDER_PRIORITY_MAX; _depth.shader.code = "shader_type spatial;\nrender_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_always;\nvoid fragment() { ALBEDO = vec3(0.0); ALPHA = 0.0; }\n"
	return _depth
static func _dressed(m: Material) -> Material:
	if not m is ShaderMaterial or m.has_meta("clay_plain") or not ("clay_look.gdshader" in m.shader.code or "clay_deck.gdshader" in m.shader.code): return m
	var out := m.duplicate() as ShaderMaterial; out.shader = _shader(m.shader); out.set_meta("clay_plain", m); if "#define CLAY_GLASS\n" in m.shader.code: var o: Variant = m.get_shader_parameter("opacity"); out.set_shader_parameter("opacity", PANE * (o if o is float else 1.0))
	# a faded thing takes its outline like a solid one; it draws its depth once more, after everything, for picture_pass.gd to find
	if "#define CLAY_FADED\n" in m.shader.code and not "#define CLAY_GLASS\n" in m.shader.code and not "#define CLAY_CUTOUT\n" in m.shader.code and not m.has_meta("clay_card"): out.next_pass = _depth_of()
	return out
static func _surface(n: GeometryInstance3D) -> void:
	if n.has_meta("clay_lines"): _strips(n); return
	if n.material_override != null: n.material_override = _dressed(n.material_override); return
	if n is MeshInstance3D and n.mesh != null: for i in n.mesh.get_surface_count(): var m: Material = n.get_active_material(i); if m != null: n.set_surface_override_material(i, _dressed(m))
## A thing's own lines (rig_model.gd _ink_mesh: a mesh of lines, one pixel wide) as strips turned to the camera, in the ink of the finish: own_lines.gdshader.
static var _ink: ShaderMaterial
static func _strips(n: MeshInstance3D) -> void:
	if n.has_meta("clay_plain_mesh"): return
	if _ink == null: var c := Color.html(TOON.line); _ink = ShaderMaterial.new(); _ink.shader = preload("res://addons/godot_clay/stage/build/own_lines.gdshader"); _ink.set_shader_parameter("line_ink", Vector3(c.r, c.g, c.b)); _ink.set_shader_parameter("line_width", TOON.width)
	var from := n.mesh.surface_get_arrays(0); var at: PackedVector3Array = from[Mesh.ARRAY_VERTEX]; var a := []; a.resize(Mesh.ARRAY_MAX); var bones: Variant = from[Mesh.ARRAY_BONES]; var share: Variant = from[Mesh.ARRAY_WEIGHTS]
	var pos := PackedVector3Array(); var way := PackedVector3Array(); var uv := PackedVector2Array(); var on := PackedInt32Array(); var by := PackedFloat32Array(); var faces := PackedInt32Array()
	for i in range(0, at.size(), 2):
		var d := (at[i + 1] - at[i]).normalized(); var k := pos.size(); faces.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
		for end in 2: for side: float in [-1.0, 1.0]:
			pos.append(at[i + end]); way.append(d); uv.append(Vector2(side, end * 2.0 - 1.0))
			if bones != null: on.append_array(bones.slice((i + end) * 4, (i + end) * 4 + 4)); by.append_array(share.slice((i + end) * 4, (i + end) * 4 + 4))
	a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_NORMAL] = way; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = faces
	if bones != null: a[Mesh.ARRAY_BONES] = on; a[Mesh.ARRAY_WEIGHTS] = by
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); m.surface_set_material(0, _ink); n.set_meta("clay_plain_mesh", n.mesh); n.mesh = m
## The plain draw again, on everything under `root`. The stage itself is put up again by stage_set.gd build.
static func undress(root: Node3D) -> void:
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		if n.has_meta("clay_plain_mesh"): n.mesh = n.get_meta("clay_plain_mesh"); n.remove_meta("clay_plain_mesh")
		elif n.material_override != null and n.material_override.has_meta("clay_plain"): n.material_override = n.material_override.get_meta("clay_plain")
		elif n is MeshInstance3D and n.mesh != null: for i in n.mesh.get_surface_count(): var m: Material = n.get_surface_override_material(i); if m != null and m.has_meta("clay_plain"): n.set_surface_override_material(i, m.get_meta("clay_plain"))
