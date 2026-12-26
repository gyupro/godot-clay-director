extends RefCounted
## A stage as CozyClay 3.3.10 lights it: key, fill and rim, the light from all around, haze, sky or HDR map, floor or grid, and the sheet that finishes the picture.
## Ported from CozyClay 3.3.10: src/room.jsx, src/stage-sky.jsx, src/stage-capture.jsx, src/grid-floor.jsx.   License: AGPL-3.0-or-later (godot_clay).
## A shot of our own keeps look/clay_look.gd apply_stage, which is CozyClay 3.2.2; remove() takes either off.
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const Old := preload("res://addons/godot_clay/look/stage_look.gd")
const Light := preload("res://addons/godot_clay/stage/stage_light.gd")
const Hdr := preload("res://addons/godot_clay/stage/hdr.gd")
const Tone := preload("res://addons/godot_clay/stage/tone.gd")
const Pass := preload("res://addons/godot_clay/stage/build/picture_pass.gd")
const FILL := ["#eef2f4", Vector3(-6, 4, -4)]
const RIM := ["#ffffff", Vector3(2, 3, 9)]

## The stage under `root`. stage: {lighting, keyLight} of a scene file. opts: theme "dark" | "light"; grid: no floor but lines; deck: false for no floor at all;
## view "export" (haze begins at 55 m unless more is asked for) | "canvas"; maps {id: path of an HDR file}; shadow_distance (m);
## own_curve: the finished picture is handed on as it is, Godot tones nothing. Its ACES cannot give back every colour that glows laid over each other make (a green beam turns yellow).
static func build(root: Node3D, stage: Dictionary, opts := {}) -> Node3D:
	remove(root); ClayLook.ensure_globals(); var theme := "light" if opts.get("theme") == "light" else "dark"; var grid: bool = opts.get("grid", false)
	var look := Light.look(stage.get("lighting"), stage.get("keyLight"), theme, grid); var key := Light.key_light(stage.get("keyLight")); var room := Node3D.new(); room.name = ClayLook.STAGE_NODE; room.set_meta("clay_look", look); room.set_meta("clay_key", key)
	var put := func(name: String, v: Variant) -> void: RenderingServer.global_shader_parameter_set(name, v)
	# lamps. three.js counts what a white wall gives back, Godot already has the pi in it
	var sun_color: Color = Color.html(key.color) if key.color != null else Old.key_light_color(key.warmth); var sun := ClayLook._light("Key", Vector3(key.x, key.y, key.z), sun_color, key.intensity / PI); var soft: float = (look.shadowRadius - 1.0) / 7.0
	sun.shadow_enabled = true; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL; sun.directional_shadow_max_distance = float(opts.get("shadow_distance", 40.0)); sun.directional_shadow_fade_start = 1.0
	sun.shadow_bias = 0.03; sun.shadow_normal_bias = 1.0 + soft * 2.0; sun.shadow_blur = 0.6 + soft * 6.0; sun.shadow_reverse_cull_face = true; room.add_child(sun)
	room.add_child(ClayLook._light("Fill", FILL[1], Color.html(FILL[0]), look.fill / PI)); room.add_child(ClayLook._light("Rim", RIM[1], Color.html(RIM[0]), look.rim / PI))
	RenderingServer.directional_shadow_atlas_set_size(4096, true); RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH); RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	put.call("clay_ambient", Vector3.ONE * look.ambient); put.call("clay_hemi_sky", ClayLook._linear(look.hemi.sky) * look.hemi.intensity); put.call("clay_hemi_ground", ClayLook._linear(look.hemi.ground) * look.hemi.intensity)
	# what is behind, and the light from all around: the sky's own, or a map in its place once it is there
	var map: Dictionary = Hdr.map(look.hdr.id, str(opts.get("maps", {}).get(look.hdr.id, ""))) if look.hdr != null else {}; var shown: bool = map.size() > 0 and look.hdr.background; var lit: bool = map.size() > 0 or look.env != null
	var flat := Tone.hex(look.sky); if shown: flat = map.horizon.map(func(v: float) -> float: return v * look.hdr.intensity)
	var ink: Array = flat.map(func(v: float) -> float: return Color(clampf(v, 0.0, 1.0), 0, 0).linear_to_srgb().r); var haze := _haze(look, opts); put.call("clay_room_on", 0.0 if lit else 1.0)
	put.call("clay_exposure", look.exposure); put.call("clay_curve", 1.0); put.call("clay_fog_range", Vector2.ZERO); put.call("clay_late_range", haze)
	var back := Tone.aces_back(flat, look.exposure); put.call("clay_fog_color", Vector3(back[0], back[1], back[2])); put.call("clay_haze_ink", Vector3(ink[0], ink[1], ink[2])); room.set_meta("clay_haze", flat)
	var env := Environment.new(); env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_exposure = look.exposure * ClayLook.ACES_EXPOSURE; env.tonemap_white = ClayLook.ACES_WHITE; env.fog_enabled = false
	env.background_mode = Environment.BG_SKY; env.sky = Sky.new(); env.sky.sky_material = _sky(look, map, shown, ink); env.sky.radiance_size = Sky.RADIANCE_SIZE_256; env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if lit else Environment.AMBIENT_SOURCE_DISABLED; env.ambient_light_sky_contribution = 1.0; env.ambient_light_energy = 1.0; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if lit else Environment.REFLECTION_SOURCE_DISABLED
	var world := WorldEnvironment.new(); world.name = "Environment"; world.environment = env; room.add_child(world); room.add_child(_sheet(haze, opts.get("deck", true) and not grid))
	var work := Pass.put(world); work.haze = haze; work.haze_ink = Vector3(ink[0], ink[1], ink[2]); work.exposure = look.exposure; work.dark = clampf(look.ao, 0.0, 1.0); work.deck = opts.get("deck", true) and not grid; room.set_meta("clay_pass", work)
	if opts.get("own_curve", false) and RenderingServer.get_rendering_device() != null: work.own = true; env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.tonemap_exposure = 1.0; env.tonemap_white = 1.0
	if grid: room.add_child(_floor("Grid", ClayLook.shader("clay_grid.gdshader"), 0.001))
	elif opts.get("deck", true): room.add_child(_deck(look.lightDeck))
	_effect_light(room, look, key, sun_color, back, haze); root.add_child(room); ClayLook.light_effects(root); return room
static func remove(root: Node) -> void: ClayLook.remove_stage(root)

static func _haze(look: Dictionary, opts: Dictionary) -> Vector2:
	var h: Dictionary = look.fog if opts.get("view") == "canvas" else look.captureFog if look.captureFog != null else Light.HAZE_ONLY; return Vector2(h.near, h.far)
static func _sky(look: Dictionary, map: Dictionary, shown: bool, ink: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = preload("res://addons/godot_clay/stage/build/stage_sky.gdshader"); m.set_shader_parameter("flat_ink", Vector3(ink[0], ink[1], ink[2])); m.set_shader_parameter("behind", 2 if shown else 1 if look.skyTop != null else 0)
	if look.skyTop != null: var rows := Old.gradient_sky_rows(look.sky, look.skyTop); m.set_shader_parameter("graded", ImageTexture.create_from_image(Image.create_from_data(1, rows.size() / 4, false, Image.FORMAT_RGBA8, rows)))
	if map.size():
		var img: Image = map.image.duplicate()
		if map.srgb: _straight(img)
		if img.get_format() != Image.FORMAT_RGBAH: img.convert(Image.FORMAT_RGBAH)
		m.set_shader_parameter("map", ImageTexture.create_from_image(img)); m.set_shader_parameter("map_size", Vector2(map.width, map.height)); m.set_shader_parameter("map_shown", look.hdr.intensity); m.set_shader_parameter("map_lights", look.hdr.envIntensity); m.set_shader_parameter("turn", deg_to_rad(look.hdr.rotation))
	elif look.env != null:
		var img := Image.create_from_data(Old.ENV_WIDTH, Old.ENV_HEIGHT, false, Image.FORMAT_RGBAF, Old.environment_pixels(look.env).to_byte_array()); img.convert(Image.FORMAT_RGBAH)
		m.set_shader_parameter("map", ImageTexture.create_from_image(img)); m.set_shader_parameter("map_size", Vector2(Old.ENV_WIDTH, Old.ENV_HEIGHT)); m.set_shader_parameter("map_lights", look.envIntensity)
	return m
## The sheet with the haze (frame.gdshader). Drawn first of all that is see-through; its second pass empties the picture's alpha.
static func _sheet(haze: Vector2, deck: bool) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.name = "Frame"; n.mesh = QuadMesh.new(); n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.ignore_occlusion_culling = true; n.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
	var m := ShaderMaterial.new(); m.shader = preload("res://addons/godot_clay/stage/build/frame.gdshader"); m.render_priority = Material.RENDER_PRIORITY_MIN; m.set_shader_parameter("haze_range", haze); m.set_shader_parameter("deck", deck)
	var clear := Shader.new(); clear.code = m.shader.code.replace("// CLAY_VARIANT\n", "#define CLAY_CLEAR\n"); m.next_pass = ShaderMaterial.new(); m.next_pass.shader = clear; m.next_pass.render_priority = Material.RENDER_PRIORITY_MIN + 1; n.material_override = m; return n
static func _floor(name: String, s: Shader, y: float) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.name = name; var p := PlaneMesh.new(); p.size = Vector2.ONE * ClayLook.STAGE_SIZE; n.mesh = p; n.position.y = y; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; var m := ShaderMaterial.new(); m.shader = s; n.material_override = m; return n
static var _far: Shader
static func _pushed() -> Shader:
	if _far == null: _far = Shader.new(); _far.code = ClayLook.shader("clay_deck.gdshader").code.replace("// CLAY_VARIANT\n", "#define CLAY_PULLED\n")
	return _far
static func _deck(white: bool) -> MeshInstance3D:
	var n := _floor("Deck", _pushed(), 0.0); var m: ShaderMaterial = n.material_override; m.set_shader_parameter("deck_color", Color.html(ClayLook.FLOOR_LIGHT if white else ClayLook.FLOOR)); m.set_shader_parameter("deck_emissive", Color.html(ClayLook.FLOOR_LIGHT if white else "#000000"))
	m.set_shader_parameter("mirror", 0.0); m.set_shader_parameter("deck_glow", ClayLook.FLOOR_LIGHT_GLOW if white else 0.0); m.set_shader_parameter("grid_ink", ClayLook.GRID_INK["light" if white else "dark"]); return n
static func _straight(img: Image) -> void:
	img.convert(Image.FORMAT_RGBAF); var f := img.get_data().to_float32_array(); var table := range(256).map(func(i: int) -> float: return Tone.linear(i / 255.0))
	for i in f.size(): if i & 3 != 3: f[i] = table[roundi(f[i] * 255.0)]
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBAF, f.to_byte_array())
## What smoke, dust and sparks (clay_effects.gd) are lit and hazed by.
static func _effect_light(room: Node3D, look: Dictionary, key: Dictionary, sun: Color, back: Array, haze: Vector2) -> void:
	var around: Vector3 = Vector3.ONE * look.ambient + (ClayLook._linear(look.hemi.sky) + ClayLook._linear(look.hemi.ground)) * (0.5 * look.hemi.intensity); var lamp := func(c: Color, k: float, at: Vector3) -> Dictionary: return {"color": c.srgb_to_linear() * k, "dir": at.normalized()}
	room.set_meta("clay_effect_light", {"ambient": Color(around.x, around.y, around.z), "directionals": [lamp.call(sun, key.intensity, Vector3(key.x, key.y, key.z)), lamp.call(Color.html(FILL[0]), look.fill, FILL[1]), lamp.call(Color.WHITE, look.rim, RIM[1])], "fog_color": Color(back[0], back[1], back[2]), "fog_near": haze.x, "fog_far": haze.y})
