extends RefCounted
## addons/godot_clay/look/clay_look.gd — CozyClay's look for a Godot scene: material presets, the stage (lights, shadows,
## sky, fog, exposure, the deck) and the small colour rules. Nothing here runs unless it is called: the camera addon
## works without it.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/material-presets.js   MATERIAL_LOOKS, FINISH_ROUGHNESS, lookTint
##   src/material-look.js      lookMaterial (which fields a preset sets; the shader is shaders/clay_look.gdshader)
##   src/primitive-look.js     PRIMITIVE_SIZE; src/props.jsx Primitive (the six primitives, base on the floor)
##   src/object-colors.js      GREY_BOX
##   src/auto-color.js         hashObjectId, autoColorHex;  src/auto-flat.js  autoFlat
##   src/room.jsx              Room (the deck), StageLights (hemisphere, ambient, key with the one shadow, fill, rim)
##   src/stage-sky.jsx         StageAtmosphere (background, fog, exposure, environment light)
##   src/stage-capture.jsx     how an exported frame differs from the viewport (no tone mapping, a farther fog)
##   src/grid-floor.jsx        GridFloor
## The numbers of a look come from stage_look.gd. This file is AGPL-3.0-or-later like its source.
##
##   const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
##   ClayLook.apply_stage(root)                                    # the studio look: rig + deck + environment, materials converted
##   ClayLook.apply_stage(root, {"preset": "golden", "theme": "dark"})
##   mesh.material_override = ClayLook.material("wood", "#c24a3b", "satin", Vector3(2, 0.1, 0.4))
##   ClayLook.apply(mesh, {"material": "glass"})                    # sets the material, the grain's extent and the shadow flag
##   add_child(ClayLook.primitive("sphere", {"material": "metal", "finish": "gloss"}))
##   ClayLook.remove_stage(root)

const StageLook := preload("res://addons/godot_clay/look/stage_look.gd")
const Patterns := preload("res://addons/godot_clay/look/clay_patterns.gd")
const SHADER_DIR := "res://addons/godot_clay/look/shaders/"
const ROOM_FILE := "res://addons/godot_clay/look/room_env.res"

## Blockout grey: what a primitive is until someone says otherwise. A colour left at it takes the preset's own.
const GREY_BOX := "#c2c6c8"
## An entry (every field optional): roughness, metalness, color (its natural tint), env (reflection strength on a stage
## with no environment of its own), physical (transmission / ior, clearcoat, sheen), and a pattern with its tile in
## metres, the axis its grain runs along (up: the part's own y; long: its longest side; hang: its most upright side,
## skipping a slab's thickness), albedo contrast, bump depth in metres, roughness variation and a mask colour.
const LOOKS := {
	"clay": {"roughness": 0.82},
	"wood": {"roughness": 0.68, "color": "#9a6b3f", "pattern": "wood", "tile": 0.5, "grain": "long", "contrast": 0.32, "bump": 0.0015, "roughVar": 0.1},
	"straw": {"roughness": 0.88, "color": "#c8a85c", "pattern": "straw", "tile": 0.6, "grain": "hang", "contrast": 0.5, "bump": 0.02, "roughVar": 0.08},
	"stone": {"roughness": 0.9, "color": "#8d8a83", "pattern": "stone", "tile": 1.0, "contrast": 0.32, "bump": 0.008, "roughVar": 0.1},
	"brick": {"roughness": 0.88, "color": "#a5503a", "pattern": "brick", "tile": 0.5, "grain": "hang", "contrast": 0.22, "bump": 0.008, "roughVar": 0.08, "mask": "#b9b3a8"},
	"concrete": {"roughness": 0.92, "color": "#a7a49d", "pattern": "concrete", "tile": 1.2, "contrast": 0.2, "bump": 0.0015, "roughVar": 0.08},
	"metal": {"roughness": 0.32, "metalness": 1.0, "color": "#c9ccd1", "env": 1.0, "pattern": "brushed", "tile": 0.4, "contrast": 0.06, "bump": 0.0001, "roughVar": 0.12},
	"glass": {"roughness": 0.04, "color": "#f2f7f7", "env": 1.0, "physical": {"transmission": 1.0, "ior": 1.5}},
	"ceramic": {"roughness": 0.35, "color": "#efece4", "env": 0.45, "physical": {"clearcoat": 1.0, "clearcoatRoughness": 0.06}},
	"plastic": {"roughness": 0.3, "env": 0.35},
	"rubber": {"roughness": 0.92, "color": "#2d2d2f", "pattern": "stipple", "tile": 0.15, "contrast": 0.08, "bump": 0.0003, "roughVar": 0.06},
	"fabric": {"roughness": 0.95, "pattern": "weave", "tile": 0.12, "contrast": 0.22, "bump": 0.0008, "roughVar": 0.05, "physical": {"sheen": 1.0, "sheenRoughness": 0.6}},
	"paper": {"roughness": 0.88, "color": "#ebe6da", "pattern": "paper", "tile": 0.25, "contrast": 0.08, "bump": 0.0002},
	"foliage": {"roughness": 0.62, "color": "#4f7d34", "pattern": "leaves", "tile": 0.6, "contrast": 0.45, "bump": 0.015, "roughVar": 0.15, "physical": {"sheen": 0.8, "sheenRoughness": 0.45}},
}
## What a finish sets the roughness to, whatever the preset's own: chrome is metal + gloss, frosted glass is glass + matte.
const FINISH_ROUGHNESS := {"matte": 0.85, "satin": 0.45, "gloss": 0.12}
const GRAIN := {"up": 0.0, "long": 1.0, "hang": 2.0}
## Each primitive's extent in its mesh frame at scale 1; the rest are unit sized. The shader multiplies the scale in.
const PRIMITIVE_SIZE := {"capsule": Vector3(0.7, 1.4, 0.7), "plane": Vector3(2, 2, 0.01)}
const PRIMITIVES: PackedStringArray = ["cube", "sphere", "capsule", "cylinder", "cone", "plane"]
const STAGE_NODE := "ClayStage"
const STAGE_SIZE := 500.0
# room.jsx: the deck per theme, and how far a minor / a major grid line darkens it
const FLOOR := "#5b5d63"
const FLOOR_LIGHT := "#ffffff"
const FLOOR_LIGHT_GLOW := 0.2
const GRID_INK := {"dark": Vector2(0.22, 0.42), "light": Vector2(0.38, 0.5)}
# three's ACESFilmicToneMapping is Godot's ACES fit with a 1 / 0.6 pre-scale instead of 1.8 and no white point
# division: this white makes Godot's divisor exactly 1.
const ACES_WHITE := 14.2594
const ACES_EXPOSURE := (1.0 / 0.6) / 1.8

static var _shaders := {}
static var _globals_ready := false
static var _room: Texture2D = null
static var _dfg: Texture2D = null
# three.js r187 src/renderers/shaders/DFGLUTData.js (MIT, three.js authors): 16 x 16 texels of two half floats, the
# scale and bias of the energy of the specular lobe by roughness (x) and n.v (y). Base64 of the little endian words.
const DFG_LUT := "tTDROkwxTTrSMxw57zUoOPM3pjbRODk1eTkQNPg5UjJTOvAwlDrJL786NS7aOgUt6DofLO064CrqOtEp4Tr/KDg25DhKNs44mTZeOE43LDc5OKQ13DhiNG45xDLeOTQxKzoDMFk6Oi5tOuEsbjq6K186MypJOgopLTomKAo66CaUONc2lzjJNqM4dTa8OKw17jicND45MjOXOYYx4jk4MBM6dS4pOvUsLTqsKyE6/ykEOrwo3DmQJ605GiZ4OfokrDmoNKw5ozSuOYA0rjkjNLE5DjPCOakx4DljMPw5tS4MOh0tFDrPKwc6/ynpOaMovjk8J4k5syVKOYgkBzlFI3c6IzJ2Oh8yczoEMmo6szFYOhQxRTo7MDQ6ti4mOjEtHjrvKws6DSrsOaEowDkbJ4c5gCVEOUkk+ji9Iqw4VSEHO8ovBjvKLwA7uC/0Onwv2zrqLrQ6AC6FOuwsXjrFKzY6ACoNOpko3DkHJ6A5YiVaOSQkCzloIrc4/SBfONEfaTu5LGg7uyxiO7ssVjuuLDs7eCwNOwoszzrjKpI6mClUOmcoFzrQJtM5PCWJOQIkNTkmItw4vSB9OFQfHTizHak7aymoO28pozt7KZg7hyl/O3YpTjsnKQ47lSjCOrcnczo7JiM65yTQOZsjdjnZIRc5fiCyOOceSzhTHcc3HhzSO8sl0TvTJc078CXCOx8mrTtFJn07LSY+O8Ql7DoPJZM6OiQyOs4i0DlbIWk5KiD+OG4ejzjxHB84mxtiN90Z6TurIek7tyHlO+Uh3TtBIsk7pyKgO+wiYjvNIg87RyKuOnUhRDqIINQ5SR9gOb4d6Th3HHA46BrxN1MZCDcbGPY76hz2O/sc8zs4Hew7vR3aO3wetzslH307eR8sO0wfxjqmHlU6ux3aOb0cWjmdG9g4ABpVOKwYqzc8F7c2mBX8OzYX/DtZF/k75xf0O5YY5DuXGcY7qBqRO4QbQzvSG946ihtlOs0a4jnTGVc5zRjKOLMXPjgTFm03vxRvNl4T/zsbEP87ORD8O8gQ+TsmEuo7KBTPO4QVnzvFFlQ7mhfwOs4XdjpxF+o5pBZWOacVvzinFCk4eRM1N+oRLTahEAA8GwYAPGoG/jscCPo7TArtOxYN1TuzD6k7TRFjO3wSATsvE4U6RBP0OdISVzkNErU4IhEXODwQAzfTDvA1bQ0APHoAADyJAP47HQH7O3wC8Dv6BNo7gQixO80KbzuXDBA7ew2TOvEN/jnvDVk5ig2vOOkMCDgxDNU28Aq5NaMJADwAAAA8AQD/OxUA+ztZAPI7/QDdO98BtzscA3k7fAQdO9QFoDrVBgg6WgddOV4Hqjj3BvQ3SAasNnYFhjWfBA=="


static func presets() -> PackedStringArray:
	return PackedStringArray(LOOKS.keys())


static func finishes() -> PackedStringArray:
	return PackedStringArray(FINISH_ROUGHNESS.keys())


static func lighting_presets() -> PackedStringArray:
	return StageLook.PRESETS


static func _hex(color: Variant) -> Variant:
	if color is Color:
		return "#" + (color as Color).to_html(false)
	if color is String and (color as String) != "":
		return (color as String) if (color as String).begins_with("#") else "#" + (color as String)
	return null


## The colour a surface draws in: the authored one, or the preset's own while the authored one is still the blockout grey.
static func look_tint(color: Variant, preset: String) -> String:
	var c: Variant = _hex(color)
	var own: Variant = LOOKS.get(preset, {}).get("color")
	if own != null and (c == null or (c as String).to_lower() == GREY_BOX):
		return own
	return c if c != null else GREY_BOX


# ------------------------------------------------------------------ shaders and the values every look material shares
static func _linear(color: Variant) -> Vector3:
	var c: Color = color if color is Color else Color.html(str(color))
	c = c.srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


## The room the reflective presets reflect on a stage with no environment (three's RoomEnvironment, prefiltered by
## three's PMREMGenerator and baked by tools/bake_room): nine roughness levels of 128 x 64, stacked.
static func room_texture() -> Texture2D:
	if _room == null:
		if ResourceLoader.exists(ROOM_FILE):
			_room = load(ROOM_FILE)
		else:
			push_warning("godot_clay: %s is missing; reflective presets will reflect nothing" % ROOM_FILE)
			_room = ImageTexture.create_from_image(Image.create_empty(128, 576, false, Image.FORMAT_RGBAH))
	return _room


## Registers the global shader uniforms the look shaders read (once). Until apply_stage sets them they are neutral:
## no hemisphere or ambient light, no fog, no room.
static func ensure_globals() -> void:
	if _globals_ready:
		return
	_globals_ready = true
	# (asking the server which globals exist is an editor only call, so a project that declares these names itself
	# in its settings should not: they are registered here)
	for name: String in ["clay_ambient", "clay_hemi_sky", "clay_hemi_ground", "clay_fog_color"]:
		RenderingServer.global_shader_parameter_add(name, RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	RenderingServer.global_shader_parameter_add("clay_fog_range", RenderingServer.GLOBAL_VAR_TYPE_VEC2, Vector2.ZERO)
	RenderingServer.global_shader_parameter_add("clay_late_range", RenderingServer.GLOBAL_VAR_TYPE_VEC2, Vector2.ZERO)
	# a stage of CozyClay 3.3.10 (stage/build/stage_set.gd, finish.gd): its tone curve, its lamps and the light around it under the "toon" finish
	RenderingServer.global_shader_parameter_add("clay_exposure", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0)
	RenderingServer.global_shader_parameter_add("clay_curve", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add("clay_haze_ink", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	RenderingServer.global_shader_parameter_add("clay_up_light", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	RenderingServer.global_shader_parameter_add("clay_down_light", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	for name: String in ["clay_side_light", "clay_lamps"]:
		RenderingServer.global_shader_parameter_add(name, RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, ImageTexture.create_from_image(Image.create_empty(16, 1, false, Image.FORMAT_RGBAF)))
	RenderingServer.global_shader_parameter_add("clay_room_on", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	RenderingServer.global_shader_parameter_add("clay_room", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, room_texture())
	_dfg = ImageTexture.create_from_image(Image.create_from_data(16, 16, false, Image.FORMAT_RGH, Marshalls.base64_to_raw(DFG_LUT)))
	RenderingServer.global_shader_parameter_add("clay_dfg", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, _dfg)


static func _set_global(name: String, value: Variant) -> void:
	ensure_globals()
	RenderingServer.global_shader_parameter_set(name, value)


static func shader(file: String, defines: PackedStringArray = PackedStringArray()) -> Shader:
	ensure_globals()
	var key := file + "|" + ",".join(defines)
	if _shaders.has(key):
		return _shaders[key]
	var base: Shader = load(SHADER_DIR + file)
	var sh := base
	if not defines.is_empty():
		var lines := ""
		for d in defines:
			lines += "#define %s\n" % d
		sh = Shader.new()
		sh.code = base.code.replace("// CLAY_VARIANT\n", lines)
	_shaders[key] = sh
	return sh


# ------------------------------------------------------------------ materials
## A material for look = { material, finish, color, size, double_sided, vertex_colors }: the preset name (unknown or
## absent is clay), the finish, the authored colour ("#rrggbb" or Color), the surface's extent in its mesh frame in
## metres (sizes the glass thickness and steers the grain) and the side. `extra` sets shader parameters last, e.g.
## { "roughness": 0.66 }, or "albedo_map": a Texture2D. look.variants: more defines of the shader (CLAY_FADED, CLAY_CUTOUT, CLAY_MASK, CLAY_FILE). The material's meta "clay_transmission" is true for glass
## (such a part casts no shadow) and "clay_look" keeps the look.
static func look_material(look: Dictionary, extra: Dictionary = {}) -> ShaderMaterial:
	var name: String = look.get("material") if LOOKS.has(look.get("material", "")) else "clay"
	var preset: Dictionary = LOOKS[name]
	var size_v: Variant = look.get("size", Vector3.ONE)
	var size: Vector3 = size_v if size_v is Vector3 else Vector3(size_v[0], size_v[1], size_v[2])
	var finish: Variant = look.get("finish")
	var rough: float = FINISH_ROUGHNESS[finish] if FINISH_ROUGHNESS.has(finish) else preset.get("roughness", 0.82)
	var physical: Dictionary = preset.get("physical", {})
	var glass: bool = physical.get("transmission", 0.0) > 0.0
	var defines := PackedStringArray()
	if look.get("double_sided", false):
		defines.append("CLAY_DOUBLE_SIDED")
	if glass:
		defines.append("CLAY_GLASS")
	defines.append_array(PackedStringArray(look.get("variants", [])))
	var m := ShaderMaterial.new()
	m.shader = shader("clay_look.gdshader", defines)
	m.set_shader_parameter("base_color", Color.html(look_tint(look.get("color"), name)))
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metalness", preset.get("metalness", 0.0))
	m.set_shader_parameter("use_vertex_color", bool(look.get("vertex_colors", false)))
	m.set_shader_parameter("env_intensity", preset.get("env", 0.0))
	if glass:
		m.set_shader_parameter("thickness", minf(0.5, maxf(0.002, minf(size.x, minf(size.y, size.z)) / 2.0)))
		m.set_shader_parameter("ior", physical.get("ior", 1.5))
	if physical.has("clearcoat"):
		# a finish also sets the coat: matte takes it off, the others keep it at half the roughness
		m.set_shader_parameter("clearcoat", (0.0 if finish == "matte" else 1.0) if FINISH_ROUGHNESS.has(finish) else physical["clearcoat"])
		m.set_shader_parameter("clearcoat_roughness", rough / 2.0 if FINISH_ROUGHNESS.has(finish) else physical.get("clearcoatRoughness", 0.0))
	if physical.has("sheen"):
		var tint := Color.html(look_tint(look.get("color"), name)).srgb_to_linear().lerp(Color(1, 1, 1), 0.25).linear_to_srgb()
		m.set_shader_parameter("sheen_color", tint)
		m.set_shader_parameter("sheen", physical["sheen"])
		m.set_shader_parameter("sheen_roughness", physical.get("sheenRoughness", 1.0))
	if preset.has("pattern"):
		m.set_shader_parameter("has_pattern", true)
		m.set_shader_parameter("look_map", Patterns.texture(preset["pattern"]))
		m.set_shader_parameter("look_tile", preset["tile"])
		m.set_shader_parameter("look_extent", size)
		m.set_shader_parameter("look_grain", GRAIN[preset.get("grain", "up")])
		m.set_shader_parameter("look_amount", Vector4(preset.get("contrast", 0.0), preset.get("bump", 0.0), preset.get("roughVar", 0.0), 0.9 if preset.has("mask") else 0.0))
		m.set_shader_parameter("look_mask", Color.html(preset.get("mask", "#000000")))
	for k: String in extra:
		if k == "albedo_map":
			m.set_shader_parameter("use_albedo_map", extra[k] != null)
		m.set_shader_parameter(k, extra[k])
	m.set_meta("clay_transmission", glass)
	m.set_meta("clay_look", {"material": name, "finish": finish, "color": look_tint(look.get("color"), name)})
	return m


## Short form: ClayLook.material("wood"), ClayLook.material("clay", "#d94a4a"), ClayLook.material("metal", null, "gloss").
static func material(preset: String = "clay", color: Variant = null, finish: Variant = null, size: Vector3 = Vector3.ONE) -> ShaderMaterial:
	return look_material({"material": preset, "color": color, "finish": finish, "size": size})


## The clay a figure wears (stage-characters.jsx, proxy-figure.jsx): roughness 0.66, no pattern.
static func clay_material(color: Variant, roughness: float = 0.66, vertex_colors: bool = false) -> ShaderMaterial:
	return look_material({"material": "clay", "color": color, "vertex_colors": vertex_colors}, {"roughness": roughness})


## Unlit vertex colours: flat part colours, which encode the palette exactly (no light, fog or tone mapping).
static func flat_material(color: Variant = "#ffffff", vertex_colors: bool = true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader("clay_look.gdshader", PackedStringArray(["CLAY_UNSHADED"]))
	m.set_shader_parameter("base_color", color if color is Color else Color.html(str(color)))
	m.set_shader_parameter("use_vertex_color", vertex_colors)
	return m


## Sets a look on a MeshInstance3D: the material on every surface, the grain's extent from the mesh's own box, and
## no shadow for glass.
static func apply(mesh: MeshInstance3D, look: Dictionary, extra: Dictionary = {}) -> ShaderMaterial:
	var l := look.duplicate()
	if not l.has("size") and mesh.mesh != null:
		l["size"] = mesh.mesh.get_aabb().size
	var m := look_material(l, extra)
	mesh.material_override = m
	if m.get_meta("clay_transmission"):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


# ------------------------------------------------------------------ auto colour (a display mode, never data)
## FNV-1a 32 bit over the id's UTF-16 code units, as JavaScript's charCodeAt reads them.
static func hash_object_id(id: String) -> int:
	var h := 2166136261
	var units := id.to_utf16_buffer()
	for i in range(0, units.size(), 2):
		h ^= units[i] | (units[i + 1] << 8)
		h = (h * 16777619) & 0xFFFFFFFF
	return h


## "#rrggbb" for one object id: deterministic, golden angle hue walk, fixed saturation 0.58 and lightness 0.62.
static func auto_color_hex(id: String) -> String:
	var hue := fmod(hash_object_id(id) * 0.61803398875, 1.0)
	var out := "#"
	for n: float in [0.0, 8.0, 4.0]:
		var k := fmod(n + hue * 12.0, 12.0)
		var a := 0.58 * minf(0.62, 1.0 - 0.62)
		var c := 0.62 - a * maxf(-1.0, minf(minf(k - 3.0, 9.0 - k), 1.0))
		out += "%02x" % int(floorf(c * 255.0 + 0.5))
	return out


## The auto colour surface: full roughness and a self light of the same hue at 0.4, so the hue reaches the eye.
static func auto_flat_material(color: Variant, double_sided := false) -> ShaderMaterial:
	var c: Color = color if color is Color else Color.html(str(color))
	return look_material({"material": "clay", "color": c, "double_sided": double_sided}, {"roughness": 1.0, "emissive": c, "emissive_intensity": 0.4})


## Paints every MeshInstance3D under `root` in its auto colour (from meta "clay_id" on it or on a node above it, else
## its node name). Reversible: restore_materials(root). Cards with a picture (a material with an albedo texture) and
## nodes with meta "clay_look_skip" (figures) are left alone.
static func apply_auto_color(root: Node) -> int:
	var n := 0
	for mesh in _meshes(root):
		if _has_texture(mesh) or mesh.get_meta("clay_look_skip", false):
			continue
		_stash(mesh)
		mesh.material_override = auto_flat_material(auto_color_hex(_auto_id(mesh, root)))
		n += 1
	return n


# the id an object is coloured by: meta "clay_id" on the mesh or on the nearest node above it (a sculpt, a prop made
# of several meshes: one object, one colour), else the mesh node's own name
static func _auto_id(mesh: Node, root: Node) -> String:
	var n: Node = mesh
	while n != null:
		if n.has_meta("clay_id"):
			return str(n.get_meta("clay_id"))
		if n == root:
			break
		n = n.get_parent()
	return str(mesh.name)


# ------------------------------------------------------------------ primitives (props.jsx)
## One of CozyClay's six primitives, built with its base on the local floor (y = 0): a Node3D named after the kind
## holding one MeshInstance3D "Mesh". opts: material, finish, color (the look), auto_color (bool: paint it flat in the
## colour derived from opts.id), position (Vector3), rot / rotX / rotZ (degrees, three's XYZ order), scale (Vector3 or number).
static func primitive(kind: String, opts: Dictionary = {}) -> Node3D:
	var k := kind if PRIMITIVES.has(kind) else "cube"
	var holder := Node3D.new()
	holder.name = str(opts.get("id", k))
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	match k:
		"sphere":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 28
			s.rings = 17
			mi.mesh = s
			mi.position.y = 0.5
		"capsule":
			var c := CapsuleMesh.new()
			c.radius = 0.35
			c.height = 1.4
			c.radial_segments = 18
			c.rings = 6
			mi.mesh = c
			mi.position.y = 0.7
		"cylinder", "cone":
			var c := CylinderMesh.new()
			c.top_radius = 0.0 if k == "cone" else 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = 26
			c.rings = 0
			mi.mesh = c
			mi.position.y = 0.5
		"plane":
			var p := PlaneMesh.new()
			p.size = Vector2(2, 2)
			mi.mesh = p
			mi.position.y = 0.004
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_:
			mi.mesh = BoxMesh.new()
			mi.position.y = 0.5
	holder.add_child(mi)
	holder.position = opts.get("position", Vector3.ZERO)
	holder.basis = Basis.from_euler(Vector3(deg_to_rad(opts.get("rotX", 0.0)), deg_to_rad(opts.get("rot", 0.0)), deg_to_rad(opts.get("rotZ", 0.0))), EULER_ORDER_XYZ)
	var sc: Variant = opts.get("scale", Vector3.ONE)
	holder.scale = sc if sc is Vector3 else Vector3.ONE * float(sc)
	if opts.get("auto_color", false):
		mi.material_override = auto_flat_material(auto_color_hex(str(opts.get("id", holder.name))))
	else:
		var m := look_material({"material": opts.get("material"), "finish": opts.get("finish"), "color": opts.get("color"),
			"size": PRIMITIVE_SIZE.get(k, Vector3.ONE), "double_sided": k == "plane"})
		mi.material_override = m
		if m.get_meta("clay_transmission"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder


# ------------------------------------------------------------------ a scene's own materials
static func _meshes(root: Node, out: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if root.name == STAGE_NODE or root.has_meta("clay_look_skip"):
		return out
	if root is MeshInstance3D and (root as MeshInstance3D).mesh != null:
		out.append(root)
	for child in root.get_children():
		_meshes(child, out)
	return out


static func _surface_material(mesh: MeshInstance3D, i: int) -> Material:
	if mesh.material_override != null:
		return mesh.material_override
	var m := mesh.get_surface_override_material(i)
	return m if m != null else mesh.mesh.surface_get_material(i)


static func _has_texture(mesh: MeshInstance3D) -> bool:
	for i in mesh.mesh.get_surface_count():
		var m := _surface_material(mesh, i)
		if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null:
			return true
	return false


static func _stash(mesh: MeshInstance3D) -> void:
	if mesh.has_meta("clay_orig_materials"):
		return
	var surfaces := []
	for i in mesh.get_surface_override_material_count():
		surfaces.append(mesh.get_surface_override_material(i))
	mesh.set_meta("clay_orig_materials", {"override": mesh.material_override, "surfaces": surfaces, "cast": mesh.cast_shadow})


## Gives every MeshInstance3D under `root` a look material, so the whole scene is lit the way CozyClay lights it
## (the hemisphere light, the ambient light and the fog live in the look shader). Reversible: restore_materials(root).
##   - a node with meta "clay_look" = { material, finish, color } takes that look (meta "clay_look_skip": left alone)
##   - a StandardMaterial3D / ORMMaterial3D becomes clay in its albedo colour (its albedo texture is kept; with
##     opts.keep_surface = true its roughness and metallic are kept too, else clay's 0.82 and 0)
##   - a surface with no material becomes blockout grey clay
##   - other materials (ShaderMaterial, look materials) stay as they are
## Returns how many surfaces were converted.
static func convert_materials(root: Node, opts: Dictionary = {}) -> int:
	var n := 0
	for mesh in _meshes(root):
		var size := mesh.mesh.get_aabb().size
		if mesh.has_meta("clay_look"):
			_stash(mesh)
			var l: Dictionary = (mesh.get_meta("clay_look") as Dictionary).duplicate()
			if not l.has("size"):
				l["size"] = size
			mesh.material_override = look_material(l)
			if mesh.material_override.get_meta("clay_transmission"):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n += mesh.mesh.get_surface_count()
			continue
		var mats := []
		var changed := false
		for i in mesh.mesh.get_surface_count():
			var src := _surface_material(mesh, i)
			if src == null:
				mats.append(look_material({"material": "clay", "color": GREY_BOX, "size": size}))
				changed = true
			elif src is BaseMaterial3D:
				var b := src as BaseMaterial3D
				var extra := {}
				if b.albedo_texture != null:
					extra["albedo_map"] = b.albedo_texture
				if opts.get("keep_surface", false):
					extra["roughness"] = b.roughness
					extra["metalness"] = b.metallic
				mats.append(look_material({"material": "clay", "color": Color(b.albedo_color, 1.0), "size": size,
					"double_sided": b.cull_mode == BaseMaterial3D.CULL_DISABLED, "vertex_colors": b.vertex_color_use_as_albedo}, extra))
				changed = true
			else:
				mats.append(null)
		if not changed:
			continue
		_stash(mesh)
		var had_override := mesh.material_override
		mesh.material_override = null
		for i in mats.size():
			if mats[i] != null:
				mesh.set_surface_override_material(i, mats[i])
				n += 1
			elif had_override != null:
				mesh.set_surface_override_material(i, had_override)
	return n


## Puts back the materials convert_materials / apply_auto_color replaced.
static func restore_materials(root: Node) -> void:
	if root is MeshInstance3D and root.has_meta("clay_orig_materials"):
		var mesh := root as MeshInstance3D
		var o: Dictionary = mesh.get_meta("clay_orig_materials")
		mesh.material_override = o["override"]
		for i in mesh.get_surface_override_material_count():
			mesh.set_surface_override_material(i, o["surfaces"][i] if i < (o["surfaces"] as Array).size() else null)
		mesh.cast_shadow = o["cast"]
		mesh.remove_meta("clay_orig_materials")
	for child in root.get_children():
		restore_materials(child)


# ------------------------------------------------------------------ the stage
static func _find_all(root: Node, type: String, out: Array = []) -> Array:
	if root.name == STAGE_NODE:
		return out
	if root.is_class(type):
		out.append(root)
	for child in root.get_children():
		_find_all(child, type, out)
	return out


static func _light(name: String, from: Vector3, color: Color, energy: float) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.name = name
	l.position = from
	# a directional light shines along its -z: from its place toward the stage centre, like three's default target
	var dir := -from.normalized()
	l.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.999 else Vector3.FORWARD)
	l.light_color = color
	l.light_energy = energy
	l.light_specular = 1.0
	l.shadow_enabled = false
	l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	return l


## Dresses `root` (any Node inside a scene tree or about to enter one) as CozyClay's stage and returns the "ClayStage"
## node that holds it: the key / fill / rim lights (only the key casts a shadow: the subject's own shadow is what plants
## it on the deck), the deck with its grid, and a WorldEnvironment (background, exposure, tone mapping; the sky light
## of the outdoor recipes). The hemisphere light, the ambient light and the fog are global shader values read by the
## look materials, so by default the scene's own materials are converted (convert_materials). The scene's own
## DirectionalLight3Ds and WorldEnvironments are switched off, and come back with remove_stage(root).
##
## opts (all optional):
##   preset      "studio" (default) | "day" | "overcast" | "golden" | "dusk" | "night" | "interior" | "stage"
##   theme       "light" (default, CozyClay's own default: the white cyclorama) | "dark" (the grey workbench). Only
##               matters while the look has no sky of its own (studio).
##   lighting    { sky, skyTop, ambient, hemiSky, hemiGround, fill, fog, exposure, shadowSoftness, envLight, ao } over the preset
##   key_light   { x, y, z, intensity, warmth, color } over the preset
##   output      "export" (default: what CozyClay's captured frames and videos look like: no tone mapping, exposure
##               scales the lights, the deck runs to a 55..95 m horizon) | "viewport" (the editor view: ACES filmic
##               tone mapping, the deck fades out at 18..54 m)
##   deck        true (default) | false (no floor);   grid: true = the grid view (no deck, a reference grid, neutral rig)
##   convert     true (default): convert_materials(root);   keep_surface: see convert_materials
##   shadows     true (default)
##   shadow_distance   metres from the camera the key's shadow reaches (default 40)
static func apply_stage(root: Node, opts: Dictionary = {}) -> Node3D:
	remove_stage(root)
	ensure_globals()
	var rec := StageLook.recipe(str(opts.get("preset", "studio")))
	var lighting: Dictionary = rec["lighting"]
	lighting.merge(opts.get("lighting", {}), true)
	var key: Dictionary = rec["keyLight"]
	key.merge(opts.get("key_light", {}), true)
	key = StageLook.create_key_light(key)
	var theme := "dark" if str(opts.get("theme", "light")) == "dark" else "light"
	var grid: bool = opts.get("grid", false)
	var export_out := str(opts.get("output", "export")) != "viewport"
	var look := StageLook.stage_look(lighting, key, theme, grid)
	# three tone maps only the canvas: an export takes the exposure as light instead (stage-capture.jsx)
	var gain: float = look["exposure"] if export_out else 1.0

	var stage := Node3D.new()
	stage.name = STAGE_NODE
	stage.set_meta("clay_look", look)
	stage.set_meta("clay_key", key)

	# the scene's own sun and environment step aside
	var stash := {"lights": [], "envs": []}
	for l: DirectionalLight3D in _find_all(root, "DirectionalLight3D"):
		if l.visible:
			stash["lights"].append(l)
			l.visible = false
	for we: WorldEnvironment in _find_all(root, "WorldEnvironment"):
		stash["envs"].append([we, we.environment])
		we.environment = null
	stage.set_meta("clay_stash", stash)

	# lights: three's intensity is irradiance (albedo / pi per unit), Godot's energy already carries the pi
	var key_color: Color = Color.html(key["color"]) if key["color"] != null else StageLook.key_light_color(key["warmth"])
	var key_light := _light("Key", Vector3(key["x"], key["y"], key["z"]), key_color, key["intensity"] * gain / PI)
	if opts.get("shadows", true):
		var soft: float = (look["shadowRadius"] - 1.0) / 7.0
		key_light.shadow_enabled = true
		key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key_light.directional_shadow_max_distance = float(opts.get("shadow_distance", 40.0))
		key_light.directional_shadow_fade_start = 1.0
		key_light.shadow_bias = 0.03
		key_light.shadow_normal_bias = 1.0 + soft * 2.0
		# three: a PCF disc of shadow.radius texels of 1.4 cm (1 = the tuned hard edge, 8 at full softness)
		key_light.shadow_blur = 0.6 + soft * 6.0
		key_light.light_angular_distance = 0.0
	stage.add_child(key_light)
	stage.add_child(_light("Fill", Vector3(-6, 4, -4), Color.html("#eef2f4"), look["fill"] * gain / PI))
	stage.add_child(_light("Rim", Vector3(2, 3, 9), Color.html("#ffffff"), look["rim"] * gain / PI))
	_set_global("clay_ambient", Vector3.ONE * (look["ambient"] * gain))
	_set_global("clay_hemi_sky", _linear(look["hemi"]["sky"]) * (look["hemi"]["intensity"] * gain))
	_set_global("clay_hemi_ground", _linear(look["hemi"]["ground"]) * (look["hemi"]["intensity"] * gain))

	# fog: the deck fades INTO the sky colour. An export keeps a farther horizon unless haze asks for a nearer one.
	var fog: Dictionary = look["fog"]
	if export_out:
		fog = look["captureFog"] if look["captureFog"] != null else {"near": StageLook.CAPTURE_FOG_NEAR, "far": StageLook.CAPTURE_FOG_FAR}
	_set_global("clay_fog_color", _linear(look["sky"]))
	_set_global("clay_fog_range", Vector2(fog["near"], fog["far"]))
	_set_global("clay_room_on", 0.0 if look["env"] != null else 1.0)
	stage.set_meta("clay_fog", fog)

	# background, exposure, tone mapping, the sky light
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR if export_out else Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0 if export_out else look["exposure"] * ACES_EXPOSURE
	env.tonemap_white = 1.0 if export_out else ACES_WHITE
	env.fog_enabled = false
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	if look["skyTop"] == null and look["env"] == null:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.html(look["sky"])
	else:
		var sm := ShaderMaterial.new()
		sm.shader = shader("clay_sky.gdshader")
		sm.set_shader_parameter("flat_color", Color.html(look["sky"]))
		if look["skyTop"] != null:
			var rows := StageLook.gradient_sky_rows(look["sky"], look["skyTop"])
			sm.set_shader_parameter("has_gradient", true)
			sm.set_shader_parameter("backdrop", ImageTexture.create_from_image(Image.create_from_data(1, rows.size() / 4, false, Image.FORMAT_RGBA8, rows)))
		if look["env"] != null:
			var px := StageLook.environment_pixels(look["env"])
			var img := Image.create_from_data(StageLook.ENV_WIDTH, StageLook.ENV_HEIGHT, false, Image.FORMAT_RGBAF, px.to_byte_array())
			img.convert(Image.FORMAT_RGBAH)
			sm.set_shader_parameter("has_env", true)
			sm.set_shader_parameter("env_map", ImageTexture.create_from_image(img))
			sm.set_shader_parameter("env_intensity", look["envIntensity"] * gain)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 1.0
			env.ambient_light_energy = 1.0
			env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		var sky := Sky.new()
		sky.sky_material = sm
		sky.radiance_size = Sky.RADIANCE_SIZE_256
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	stage.add_child(we)

	# the floor
	if grid:
		var g := MeshInstance3D.new()
		g.name = "Grid"
		var gp := PlaneMesh.new()
		gp.size = Vector2(STAGE_SIZE, STAGE_SIZE)
		g.mesh = gp
		g.position.y = 0.001
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gm := ShaderMaterial.new()
		gm.shader = shader("clay_grid.gdshader")
		g.material_override = gm
		stage.add_child(g)
	elif opts.get("deck", true):
		var deck := MeshInstance3D.new()
		deck.name = "Deck"
		var plane := PlaneMesh.new()
		plane.size = Vector2(STAGE_SIZE, STAGE_SIZE)
		deck.mesh = plane
		deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dm := ShaderMaterial.new()
		dm.shader = shader("clay_deck.gdshader")
		var light_deck: bool = look["lightDeck"]
		dm.set_shader_parameter("deck_color", Color.html(FLOOR_LIGHT if light_deck else FLOOR))
		dm.set_shader_parameter("deck_emissive", Color.html(FLOOR_LIGHT if light_deck else "#000000"))
		dm.set_shader_parameter("deck_glow", FLOOR_LIGHT_GLOW if light_deck else 0.0)
		dm.set_shader_parameter("grid_ink", GRID_INK["light" if light_deck else "dark"])
		deck.material_override = dm
		stage.add_child(deck)

	if opts.get("shadows", true):
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	if opts.get("convert", true):
		stage.set_meta("clay_converted", convert_materials(root, opts))
	# what the effect quads (clay_effects.gd) are lit and fogged by
	var hemi_mid: Vector3 = (_linear(look["hemi"]["sky"]) + _linear(look["hemi"]["ground"])) * (0.5 * look["hemi"]["intensity"] * gain)
	var amb: Vector3 = Vector3.ONE * (look["ambient"] * gain) + hemi_mid
	var kc: Color = key_color.srgb_to_linear() * (key["intensity"] * gain)
	var fc: Color = Color.html("#eef2f4").srgb_to_linear() * (look["fill"] * gain)
	stage.set_meta("clay_effect_light", {
		"ambient": Color(amb.x, amb.y, amb.z),
		"directionals": [
			{"color": kc, "dir": Vector3(key["x"], key["y"], key["z"]).normalized()},
			{"color": fc, "dir": Vector3(-6, 4, -4).normalized()},
			{"color": Color(1, 1, 1) * (look["rim"] * gain), "dir": Vector3(2, 3, 9).normalized()},
		],
		"fog_color": Color.html(look["sky"]).srgb_to_linear(), "fog_near": fog["near"], "fog_far": fog["far"],
	})
	root.add_child(stage)
	light_effects(root)
	return stage


## Hands the stage's lights and fog to every effects node (clay_effects.gd) under `root`. apply_stage calls it; call it
## again for effects added afterwards.
static func light_effects(root: Node) -> void:
	var stage := root.get_node_or_null(STAGE_NODE)
	if stage == null or not stage.has_meta("clay_effect_light"):
		return
	var l: Dictionary = stage.get_meta("clay_effect_light")
	for n in _find_all(root, "Node3D"):
		if n.has_method("set_lighting") and n.has_method("set_fog_linear"):
			n.set_lighting(l["ambient"], l["directionals"])
			if l["fog_far"] > l["fog_near"]:
				n.set_fog_linear(l["fog_color"], l["fog_near"], l["fog_far"])
			else:
				n.clear_fog()


## Takes the stage off again: the rig, the deck and the environment go, the scene's own lights, environments and
## materials come back, the global shader values return to neutral.
static func remove_stage(root: Node) -> void:
	var stage := root.get_node_or_null(STAGE_NODE)
	if stage == null:
		return
	var stash: Dictionary = stage.get_meta("clay_stash", {})
	for l in stash.get("lights", []):
		if is_instance_valid(l):
			l.visible = true
	root.remove_child(stage)
	stage.free()
	for pair in stash.get("envs", []):
		if is_instance_valid(pair[0]):
			pair[0].environment = pair[1]
	restore_materials(root)
	for name: String in ["clay_ambient", "clay_hemi_sky", "clay_hemi_ground", "clay_fog_color"]:
		_set_global(name, Vector3.ZERO)
	_set_global("clay_fog_range", Vector2.ZERO)
	_set_global("clay_late_range", Vector2.ZERO)
	_set_global("clay_curve", 0.0)
	_set_global("clay_room_on", 0.0)
