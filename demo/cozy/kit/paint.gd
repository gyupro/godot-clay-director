extends RefCounted
## Which paint comes out of the light of a film as a colour read off a picture, and back. The same sums as the surfaces do (stage/build/bands.gdshaderinc, look/shaders/clay_look.gdshader), for flat faces out of the reach of lamps.
## CozyClay draws a face as  tone(exposure x paint x light): in "day" a white face in the sun gets 1.5 times what white is, in "night" a tenth. So a hex never comes out as itself; under every light the paint has to be worked out.
## License: AGPL-3.0-or-later (godot_clay).
##   Paint.paint("#d09173", Paint.light("golden"), Vector3.UP)     the paint that comes out as #d09173 on a sunlit floor at the golden hour
##   Paint.shown("#d3b59d", Paint.light("golden"), Vector3.UP)     what that paint looks like there
const Light := preload("res://addons/godot_clay/stage/stage_light.gd")
const Old := preload("res://addons/godot_clay/look/stage_look.gd")
const Tone := preload("res://addons/godot_clay/stage/tone.gd")
const Finish := preload("res://addons/godot_clay/stage/build/finish.gd")
const StageSet := preload("res://addons/godot_clay/stage/build/stage_set.gd")
const FACES := {"up": Vector3.UP, "down": Vector3.DOWN, "front": Vector3.BACK, "back": Vector3.FORWARD, "right": Vector3.RIGHT, "left": Vector3.LEFT}
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
static var _around := {}

## What a film's `light` and `keyLight` make: {lighting, keyLight, look: "toon" | "clay" | "greybox"}.
static func light(l: Variant = "day", key := {}, look := "toon") -> Dictionary:
	var out: Dictionary = Light.apply_recipe({}, l if l is String else l.get("preset", "day")); if out.is_empty(): out = Light.apply_recipe({}, "day")
	if l is Dictionary: out.lighting = (out.lighting as Dictionary).merged(l, true)
	out.keyLight = (out.keyLight as Dictionary).merged(key, true); out.look = look; return out
static func normal(face: Variant) -> Vector3: return face.normalized() if face is Vector3 else Vector3(sin(deg_to_rad(face)), 0, cos(deg_to_rad(face))) if face is float or face is int else FACES.get(face, Vector3.UP)

static func _v(c: Variant) -> Vector3: var a: Color = (c if c is Color else Color.html(str(c))).srgb_to_linear(); return Vector3(a.r, a.g, a.b)
static func _three(steps: bool, y: float) -> float: return 0.5 * smoothstep(-0.52, -0.48, y) + 0.5 * smoothstep(0.48, 0.52, y) if steps else 0.5 * y + 0.5
## The light a face gives back when it is white: linear, before exposure and curve. sun: the key reaches it (false: it lies in a shadow).
static func light_on(stage: Dictionary, n: Vector3, sun := true) -> Vector3:
	var flat: bool = stage.get("look", "toon") == "toon"; var look := Light.look(stage.lighting, stage.keyLight, "light" if stage.get("look") == "greybox" else "dark"); var key := Light.key_light(stage.keyLight); var out := Vector3.ZERO
	var c: Color = Color.html(key.color) if key.color != null else Old.key_light_color(key.warmth); var step := func(at: Vector3) -> float: var nl := maxf(0.0, n.dot(at.normalized())); return 0.75 * smoothstep(0.02, 0.05, nl) if flat else nl
	if sun: out += _v(c) * key.intensity * step.call(Vector3(key.x, key.y, key.z)) / PI
	for l: Array in [[StageSet.FILL, look.fill], [StageSet.RIM, look.rim]]: out += _v(l[0][0]) * l[1] * (0.375 if flat else step.call(l[0][1])) / PI
	var soft: Vector3 = Vector3.ONE * look.ambient + _v(look.hemi.ground).lerp(_v(look.hemi.sky), _three(flat, n.y)) * look.hemi.intensity; soft /= PI
	if look.env != null:
		var id := var_to_str([look.env, look.envIntensity])
		if not _around.has(id): _around[id] = Finish.gather(Image.create_from_data(Old.ENV_WIDTH, Old.ENV_HEIGHT, false, Image.FORMAT_RGBAF, Old.environment_pixels(look.env).to_byte_array()), 0.0, look.envIntensity)
		var g: PackedVector3Array = _around[id]; var side: Vector3 = g[2 + posmod(floori((atan2(n.z, n.x) / TAU + 0.5) * Finish.SIDES), Finish.SIDES)]
		if flat: soft += g[1].lerp(side, smoothstep(-0.52, -0.48, n.y)).lerp(g[0], smoothstep(0.48, 0.52, n.y))
		else: soft += (g[0] * maxf(n.y, 0.0) * n.y + g[1] * maxf(-n.y, 0.0) * -n.y + side * (1.0 - n.y * n.y))
	return out + soft * (2.2 if flat else 1.0)
static func _exposure(stage: Dictionary) -> float: return float(stage.lighting.get("exposure", 1.0)) * (Finish.TOON.exposure if stage.get("look", "toon") == "toon" else 1.0)
## What a paint looks like on a face.
static func shown(paint_of: Variant, stage: Dictionary, n := Vector3.UP, sun := true) -> Color:
	var l := light_on(stage, n, sun) * _v(paint_of); var flat: bool = stage.get("look", "toon") == "toon"; var t: Array = Tone.neutral([l.x, l.y, l.z], _exposure(stage)) if flat else Tone.aces([l.x, l.y, l.z], _exposure(stage)); var c := Color(clampf(t[0], 0, 1), clampf(t[1], 0, 1), clampf(t[2], 0, 1)).linear_to_srgb()
	return _graded(c, Finish.TOON.saturation) if flat else c
static func _graded(c: Color, k: float) -> Color: var g := Vector3(c.r, c.g, c.b).dot(LUMA); return Color(clampf(g + (c.r - g) * k, 0, 1), clampf(g + (c.g - g) * k, 0, 1), clampf(g + (c.b - g) * k, 0, 1))
## The paint that comes out as `c`. What no paint can reach under this light comes out as near as it gets.
static func paint(c: Variant, stage: Dictionary, n := Vector3.UP, sun := true) -> Color:
	var flat: bool = stage.get("look", "toon") == "toon"; var a: Color = c if c is Color else Color.html(str(c)); if flat: a = _graded(a, 1.0 / Finish.TOON.saturation)
	a = a.srgb_to_linear(); var l: Array = Tone.neutral_back([a.r, a.g, a.b], _exposure(stage)) if flat else Tone.aces_back([a.r, a.g, a.b], _exposure(stage)); var on := light_on(stage, n, sun)
	return Color(clampf(l[0] / maxf(on.x, 1e-6), 0, 1), clampf(l[1] / maxf(on.y, 1e-6), 0, 1), clampf(l[2] / maxf(on.z, 1e-6), 0, 1)).linear_to_srgb()
