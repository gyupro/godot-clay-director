extends RefCounted
## addons/godot_clay/look/stage_look.gd — the stage look as plain numbers: recipes, the rig's levels, fog, the sky map.
##
## Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
##   src/stage-lighting.js      DEFAULT_KEY_LIGHT, DEFAULT_LIGHTING, LIGHTING_RECIPES, createKeyLight, normalizeLighting,
##                              hazeRange, stageLook
##   src/stage-environment.js   environmentSpec, environmentRadiance, environmentPixels (the sky and ground light map)
##   src/stage-sky.jsx          gradientSky (the backdrop's easing by elevation)
##   src/grid-view.js           STAGE_BACKGROUND, STAGE_BACKGROUND_LIGHT, GRID_BACKGROUND, GRID_FOG
##   src/room.jsx               keyLightColor (the warm / cool slider)
##   src/stage-capture.jsx      CAPTURE_FOG_NEAR / FAR (an exported frame keeps a farther horizon than the viewport)
## Pure arithmetic, no nodes: tests/look_parity.mjs compares every recipe under both themes with the original in Node.
## This file is AGPL-3.0-or-later like its source. clay_look.gd turns the numbers into lights and an Environment.

const PRESETS: PackedStringArray = ["studio", "day", "overcast", "golden", "dusk", "night", "interior", "stage"]
const STAGE_BACKGROUND := "#232428"
const STAGE_BACKGROUND_LIGHT := "#e7e8eb"
const GRID_FOG := {"near": 30.0, "far": 54.0}
const CAPTURE_FOG_NEAR := 55.0
const CAPTURE_FOG_FAR := 95.0
const DEFAULT_KEY_LIGHT := {"x": 6.0, "y": 9.0, "z": 4.0, "intensity": 1.12, "warmth": 0.5, "color": null}
const DEFAULT_LIGHTING := {"preset": "studio", "sky": null, "skyTop": null, "ambient": 1.0, "hemiSky": "#ffffff", "hemiGround": "#5a5d64",
	"fill": 1.0, "fog": 0.0, "exposure": 1.0, "shadowSoftness": 0.0, "envLight": 0.0, "ao": 0.0}
const LIGHTING_NUMBERS: PackedStringArray = ["fill", "fog", "exposure", "shadowSoftness", "envLight", "ao"]
## studio-elements.js: the range each field is clamped to.
const LIMITS := {"x": [-30.0, 30.0], "y": [0.5, 30.0], "z": [-30.0, 30.0], "intensity": [0.0, 4.0], "warmth": [0.0, 1.0],
	"ambient": [0.0, 3.0], "fill": [0.0, 3.0], "fog": [0.0, 1.0], "exposure": [0.2, 3.0], "shadowSoftness": [0.0, 1.0], "envLight": [0.0, 2.0], "ao": [0.0, 1.0]}
## Each recipe is a complete look: [lighting fields over DEFAULT_LIGHTING, the key light (the sun, the moon, the lamp)].
const RECIPES := {
	"studio": [{}, {"x": 6.0, "y": 9.0, "z": 4.0, "intensity": 1.12, "warmth": 0.5, "color": null}],
	"day": [{"sky": "#bcd2e8", "skyTop": "#4f86c6", "ambient": 1.15, "hemiSky": "#c4dcff", "hemiGround": "#6b6253", "fill": 0.7, "fog": 0.12, "shadowSoftness": 0.15, "envLight": 1.0, "ao": 0.8},
		{"x": 5.0, "y": 14.0, "z": 7.0, "intensity": 2.1, "color": "#fff3df"}],
	"overcast": [{"sky": "#c2c7ce", "skyTop": "#8f97a3", "ambient": 1.9, "hemiSky": "#e3e8ef", "hemiGround": "#5c5f64", "fill": 1.2, "fog": 0.3, "exposure": 1.05, "shadowSoftness": 1.0, "envLight": 1.0, "ao": 1.0},
		{"x": 2.0, "y": 14.0, "z": 3.0, "intensity": 0.55, "color": "#e8ecf2"}],
	"golden": [{"sky": "#f0a868", "skyTop": "#6a8cc0", "ambient": 0.75, "hemiSky": "#9fb3d6", "hemiGround": "#6e5136", "fill": 0.45, "fog": 0.3, "shadowSoftness": 0.35, "envLight": 1.0, "ao": 0.8},
		{"x": 9.0, "y": 3.2, "z": 4.0, "intensity": 1.9, "color": "#ffad5c"}],
	"dusk": [{"sky": "#8a6f8c", "skyTop": "#18223f", "ambient": 0.8, "hemiSky": "#5b6c9c", "hemiGround": "#29242e", "fill": 0.35, "fog": 0.4, "shadowSoftness": 0.6, "envLight": 1.0, "ao": 0.8},
		{"x": -9.0, "y": 1.8, "z": -4.0, "intensity": 0.7, "color": "#ff9466"}],
	"night": [{"sky": "#0b1426", "skyTop": "#020408", "ambient": 0.6, "hemiSky": "#34507f", "hemiGround": "#0a0c12", "fill": 0.25, "fog": 0.45, "shadowSoftness": 0.75, "envLight": 1.0, "ao": 0.8},
		{"x": -6.0, "y": 6.5, "z": 0.5, "intensity": 0.6, "color": "#9db6e6"}],
	"interior": [{"sky": "#2b2621", "ambient": 0.7, "hemiSky": "#ffe2bf", "hemiGround": "#3d3128", "fill": 0.55, "fog": 0.35, "shadowSoftness": 0.55, "envLight": 1.0, "ao": 0.9},
		{"x": 2.0, "y": 4.5, "z": 2.5, "intensity": 1.35, "color": "#ffd29c"}],
	"stage": [{"sky": "#000000", "ambient": 0.0, "hemiSky": "#000000", "hemiGround": "#000000", "fill": 0.0, "fog": 0.7, "shadowSoftness": 0.2, "ao": 0.6},
		{"x": 1.5, "y": 9.0, "z": 3.0, "intensity": 2.6, "color": "#fff0d8"}],
}
# stage-environment.js
const ENV_WIDTH := 128
const ENV_HEIGHT := 64
const SUN_SHARE := 0.8
const SUN_SPREAD := 0.085
const HORIZON_BAND := 8.0


static func _is_hex(v: Variant) -> bool:
	if not (v is String) or (v as String).length() != 7 or not (v as String).begins_with("#"):
		return false
	return (v as String).substr(1).is_valid_hex_number()


static func _hex(v: Variant, fallback: Variant) -> Variant:
	if v is Color:
		return "#" + (v as Color).to_html(false)
	return v if _is_hex(v) else fallback


static func _finite(v: Variant, fallback: float, key: String) -> float:
	if (v is float or v is int) and is_finite(float(v)):
		return clampf(float(v), LIMITS[key][0], LIMITS[key][1])
	return fallback


## A key light with every field present and inside the stage's envelope. `color` ("#rrggbb" or null) overrides warmth.
static func create_key_light(value: Variant = null) -> Dictionary:
	var src: Dictionary = value if value is Dictionary else {}
	var key := {}
	for axis: String in ["x", "y", "z", "intensity", "warmth"]:
		key[axis] = _finite(src.get(axis), DEFAULT_KEY_LIGHT[axis], axis)
	key["color"] = _hex(src.get("color"), null)
	return key


## Lighting with every field present and in range; anything missing or malformed falls back to the studio look.
static func normalize_lighting(value: Variant = null) -> Dictionary:
	var src: Dictionary = value if value is Dictionary else {}
	var out := {
		"preset": src.get("preset") if PRESETS.has(str(src.get("preset", ""))) else "studio",
		"sky": _hex(src.get("sky"), null),
		"skyTop": _hex(src.get("skyTop"), null),
		"ambient": _finite(src.get("ambient"), DEFAULT_LIGHTING["ambient"], "ambient"),
		"hemiSky": _hex(src.get("hemiSky"), DEFAULT_LIGHTING["hemiSky"]),
		"hemiGround": _hex(src.get("hemiGround"), DEFAULT_LIGHTING["hemiGround"]),
	}
	for key in LIGHTING_NUMBERS:
		out[key] = _finite(src.get(key), DEFAULT_LIGHTING[key], key)
	return out


## { "lighting", "keyLight" } of one recipe, complete.
static func recipe(preset: String) -> Dictionary:
	var chosen: Array = RECIPES.get(preset, RECIPES["studio"])
	var lighting := DEFAULT_LIGHTING.duplicate()
	lighting.merge(chosen[0], true)
	lighting["preset"] = preset if RECIPES.has(preset) else "studio"
	var key := DEFAULT_KEY_LIGHT.duplicate()
	key.merge(chosen[1], true)
	return {"lighting": normalize_lighting(lighting), "keyLight": create_key_light(key)}


## Linear fog in metres from the camera: 55..95 m with no haze, pulled in to 2..14 m at fog 1.
static func haze_range(fog: float) -> Dictionary:
	var far := (1.0 - fog) * (1.0 - fog)
	return {"near": 2.0 + 53.0 * far, "far": 14.0 + 81.0 * far}


static func stage_background(theme: String) -> String:
	return STAGE_BACKGROUND_LIGHT if theme == "light" else STAGE_BACKGROUND


## The warm / cool slider as a colour: 0.5 neutral white, 0 cool daylight, 1 sunset amber (linear RGB mix, as three's
## Color.lerp does).
static func key_light_color(warmth: float = 0.5) -> Color:
	var w := clampf(warmth, 0.0, 1.0)
	var white := Color(1, 1, 1)
	if w < 0.5:
		return _lerp_linear(white, Color.html("#e8f0ff"), (0.5 - w) * 2.0)
	if w > 0.5:
		return _lerp_linear(white, Color.html("#ffc27a"), (w - 0.5) * 2.0)
	return white


static func _lerp_linear(a: Color, b: Color, t: float) -> Color:
	return a.srgb_to_linear().lerp(b.srgb_to_linear(), t).linear_to_srgb()


## Everything the renderer needs for one look, as plain colours and numbers (stageLook). A null sky keeps the theme's
## studio stage (its grey or its white cyclorama, its deck and ground bounce); `grid` is the neutral grid view rig.
static func stage_look(lighting: Variant = null, key_light: Variant = null, theme: String = "light", grid: bool = false) -> Dictionary:
	var l := normalize_lighting(lighting)
	var key := create_key_light(key_light)
	var themed: bool = l["sky"] == null
	var neutral := grid and themed
	var light_theme := themed and theme == "light"
	var sky: String = (STAGE_BACKGROUND if grid else stage_background(theme)) if themed else l["sky"]
	var haze := haze_range(l["fog"])
	var base: Dictionary = GRID_FOG if neutral else {"near": 18.0, "far": 54.0}
	var dim: float = key["intensity"] / 1.12
	var lift := minf(1.0, 0.35 + 0.65 * dim)
	# the environment map takes over the hemisphere's share as envLight rises
	var sky_light: float = 0.9 * lift * l["ambient"]
	var hemi_share := maxf(0.0, 1.0 - l["envLight"])
	return {
		"sky": sky, "skyTop": l["skyTop"],
		"fog": {"color": sky, "near": minf(base["near"], haze["near"]), "far": minf(base["far"], haze["far"])},
		# exports keep their own far horizon until haze asks for a nearer one
		"captureFog": haze if l["fog"] > 0.0 else null,
		"hemi": {"sky": "#ffffff" if neutral else l["hemiSky"], "ground": "#3a3d42" if neutral else ("#d6d8de" if light_theme else l["hemiGround"]), "intensity": sky_light * hemi_share},
		# three's IBL irradiance is pi x the map, a hemisphere's is its colour x intensity: the 1/pi matches them
		"env": environment_spec(l, key, sky), "envIntensity": (sky_light * l["envLight"]) / PI,
		"ao": l["ao"],
		"ambient": (0.34 if neutral else (0.32 if light_theme else 0.18)) * lift * l["ambient"],
		"fill": 0.36 * dim * l["fill"], "rim": 0.22 * dim * l["fill"],
		"exposure": l["exposure"],
		# shadow radius in shadow map texels (2048 over 28 m: about 1.4 cm each); 1 is the tuned hard edge
		"shadowRadius": 1.0 + l["shadowSoftness"] * 7.0,
		"shadowNormalBias": 0.02 + l["shadowSoftness"] * 0.08,
		"lightDeck": light_theme,
	}


# ------------------------------------------------------------------ the sky and ground light map (stage-environment.js)
static func _to_linear(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


## "#rrggbb" to linear RGB 0..1 (64 bit, the way the original computes it).
static func linear_rgb(hex: String) -> Array:
	return [_to_linear(hex.substr(1, 2).hex_to_int() / 255.0), _to_linear(hex.substr(3, 2).hex_to_int() / 255.0), _to_linear(hex.substr(5, 2).hex_to_int() / 255.0)]


static func luminance(c: Array) -> float:
	return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


static func _mix(a: Array, b: Array, t: float) -> Array:
	return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]


static func _scale(a: Array, k: float) -> Array:
	return [a[0] * k, a[1] * k, a[2] * k]


static func _round5(a: Array) -> Array:
	return [snappedf(a[0], 0.00001), snappedf(a[1], 0.00001), snappedf(a[2], 0.00001)]


## The sky's easing by elevation (degrees): 0 at and below the horizon, 1 from 60 degrees up.
static func sky_blend(elevation: float) -> float:
	return 0.0 if elevation <= 0.0 else 1.0 - pow(1.0 - minf(1.0, elevation / 60.0), 2.0)


## What the map is made of, in linear RGB, or null when envLight is 0. `sky` is the horizon colour the look resolved.
static func environment_spec(lighting: Dictionary, key_light: Dictionary, sky: String) -> Variant:
	if not (lighting["envLight"] > 0.0):
		return null
	var horizon := linear_rgb(sky)
	var zenith := linear_rgb(lighting["skyTop"] if lighting["skyTop"] != null else sky)
	var sky_light := linear_rgb(lighting["hemiSky"])
	# the sky half's mean luminance over its solid angle, so it can be scaled to carry hemiSky's light in total
	var weighted := 0.0
	var weights := 0.0
	for step in 90:
		var elevation := step + 0.5
		var c := cos(deg_to_rad(elevation))
		weighted += luminance(_mix(horizon, zenith, sky_blend(elevation))) * c
		weights += c
	var mean := weighted / weights
	var target := luminance(sky_light)
	var low: Array = _scale(horizon, target / mean) if mean > 1e-6 else sky_light
	var high: Array = _scale(zenith, target / mean) if mean > 1e-6 else sky_light
	var length := Vector3(key_light["x"], key_light["y"], key_light["z"]).length()
	if length == 0.0:
		length = 1.0
	var key := linear_rgb(key_light["color"] if key_light["color"] != null else "#ffffff")
	# a soft shadowed look is a hazy or overcast sky: its sun is a fainter glow
	var key_luma := luminance(key)
	if key_luma == 0.0:
		key_luma = 1.0
	var share: float = SUN_SHARE * (1.0 - 0.6 * lighting["shadowSoftness"])
	return {
		"horizon": _round5(low), "zenith": _round5(high), "ground": _round5(linear_rgb(lighting["hemiGround"])),
		"sun": {"direction": _round5([key_light["x"] / length, key_light["y"] / length, key_light["z"] / length]),
			# peak radiance: the glow integrates to about 2 pi spread, so this adds `share` of the sky's light toward it
			"color": _round5(_scale(key, (share * target) / (2.0 * SUN_SPREAD) / key_luma))},
	}


## Radiance (linear RGB) of the map in a unit direction (y up).
static func environment_radiance(spec: Dictionary, x: float, y: float, z: float) -> Array:
	var elevation := rad_to_deg(asin(clampf(y, -1.0, 1.0)))
	var base: Array = _mix(spec["horizon"], spec["zenith"], sky_blend(elevation)) if elevation >= 0.0 else _mix(spec["horizon"], spec["ground"], minf(1.0, -elevation / HORIZON_BAND))
	var d: Array = spec["sun"]["direction"]
	var glow := exp((x * d[0] + y * d[1] + z * d[2] - 1.0) / SUN_SPREAD)
	var s: Array = spec["sun"]["color"]
	return [base[0] + s[0] * glow, base[1] + s[1] * glow, base[2] + s[2] * glow]


## The equirectangular map as RGBA floats: rows from straight down (row 0) to straight up, columns around the horizon
## the way three samples an equirectangular texture (u = atan2(z, x) / 2 pi + 0.5).
static func environment_pixels(spec: Dictionary, width: int = ENV_WIDTH, height: int = ENV_HEIGHT) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(width * height * 4)
	for row in height:
		var elevation := ((row + 0.5) / height - 0.5) * PI
		var cos_el := cos(elevation)
		var y := sin(elevation)
		for column in width:
			var azimuth := ((column + 0.5) / width - 0.5) * TAU
			var r := environment_radiance(spec, cos(azimuth) * cos_el, y, sin(azimuth) * cos_el)
			var at := (row * width + column) * 4
			data[at] = r[0]
			data[at + 1] = r[1]
			data[at + 2] = r[2]
			data[at + 3] = 1.0
	return data


## The backdrop of a perspective camera when skyTop is set: 128 rows of sRGB bytes from straight down (row 0) through
## the horizon to straight up, `bottom` at and below the horizon easing to `top` overhead (gradientSky).
static func gradient_sky_rows(bottom: String, top: String, rows: int = 128) -> PackedByteArray:
	var from := [bottom.substr(1, 2).hex_to_int(), bottom.substr(3, 2).hex_to_int(), bottom.substr(5, 2).hex_to_int()]
	var to := [top.substr(1, 2).hex_to_int(), top.substr(3, 2).hex_to_int(), top.substr(5, 2).hex_to_int()]
	var data := PackedByteArray()
	data.resize(rows * 4)
	for row in rows:
		var t := sky_blend(((row + 0.5) / rows - 0.5) * 180.0)
		for ch in 3:
			data[row * 4 + ch] = int(floorf(from[ch] + (to[ch] - from[ch]) * t + 0.5))
		data[row * 4 + 3] = 255
	return data
