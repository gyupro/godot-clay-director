extends RefCounted
## The stage look of a CozyClay 3.3.10 scene as plain numbers: the key light, the eight ready looks, haze, the sky's own light, an HDR map in its place.
## Ported from CozyClay 3.3.10: src/stage-lighting.js, src/grid-view.js, src/room.jsx (keyLightColor), src/stage-hdr.js (the four fields).   License: AGPL-3.0-or-later (godot_clay).
## look/stage_look.gd holds the looks of 3.2.2, with which our own shots are lit; the sky-and-ground map (stage-environment.js) is the same in both and is taken from there.
const Old := preload("res://addons/godot_clay/look/stage_look.gd")
const Hdr := preload("res://addons/godot_clay/stage/hdr.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const PRESETS := ["studio", "day", "overcast", "golden", "dusk", "night", "interior", "stage"]
const KEY := {"x": 6.0, "y": 9.0, "z": 4.0, "intensity": 0.9, "warmth": 0.0, "color": null}
const HAZE_ONLY := {"near": 55.0, "far": 95.0}        # what an exported frame has when no haze is asked for
const NUMBERS := ["fill", "fog", "exposure", "shadowSoftness", "envLight", "ao"]
const LIGHTING := {"preset": "studio", "sky": null, "skyTop": null, "ambient": 1.0, "hemiSky": "#ffffff", "hemiGround": "#5a5d64", "fill": 1.0, "fog": 0.0, "exposure": 1.0, "shadowSoftness": 0.0, "envLight": 0.0, "ao": 0.0, "hdr": null, "hdrRotation": 0.0, "hdrIntensity": 1.0, "hdrBackground": true}
const RECIPES := {
	"studio": [{}, KEY],
	"day": [{"sky": "#bcd2e8", "skyTop": "#4f86c6", "ambient": 1.15, "hemiSky": "#c4dcff", "hemiGround": "#6b6253", "fill": 0.7, "fog": 0.12, "shadowSoftness": 0.15, "envLight": 1.0, "ao": 0.8}, {"x": 5.0, "y": 14.0, "z": 7.0, "intensity": 2.1, "color": "#fff3df"}],
	"overcast": [{"sky": "#c2c7ce", "skyTop": "#8f97a3", "ambient": 1.9, "hemiSky": "#e3e8ef", "hemiGround": "#5c5f64", "fill": 1.2, "fog": 0.3, "exposure": 1.05, "shadowSoftness": 1.0, "envLight": 1.0, "ao": 1.0}, {"x": 2.0, "y": 14.0, "z": 3.0, "intensity": 0.55, "color": "#e8ecf2"}],
	"golden": [{"sky": "#f0a868", "skyTop": "#6a8cc0", "ambient": 0.75, "hemiSky": "#9fb3d6", "hemiGround": "#6e5136", "fill": 0.45, "fog": 0.3, "shadowSoftness": 0.35, "envLight": 1.0, "ao": 0.8}, {"x": 9.0, "y": 3.2, "z": 4.0, "intensity": 1.9, "color": "#ffad5c"}],
	"dusk": [{"sky": "#8a6f8c", "skyTop": "#18223f", "ambient": 0.8, "hemiSky": "#5b6c9c", "hemiGround": "#29242e", "fill": 0.35, "fog": 0.4, "shadowSoftness": 0.6, "envLight": 1.0, "ao": 0.8}, {"x": -9.0, "y": 1.8, "z": -4.0, "intensity": 0.7, "color": "#ff9466"}],
	"night": [{"sky": "#0b1426", "skyTop": "#020408", "ambient": 0.6, "hemiSky": "#34507f", "hemiGround": "#0a0c12", "fill": 0.25, "fog": 0.45, "shadowSoftness": 0.75, "envLight": 1.0, "ao": 0.8}, {"x": -6.0, "y": 6.5, "z": 0.5, "intensity": 0.6, "color": "#9db6e6"}],
	"interior": [{"sky": "#2b2621", "ambient": 0.7, "hemiSky": "#ffe2bf", "hemiGround": "#3d3128", "fill": 0.55, "fog": 0.35, "shadowSoftness": 0.55, "envLight": 1.0, "ao": 0.9}, {"x": 2.0, "y": 4.5, "z": 2.5, "intensity": 1.35, "color": "#ffd29c"}],
	"stage": [{"sky": "#000000", "ambient": 0.0, "hemiSky": "#000000", "hemiGround": "#000000", "fill": 0.0, "fog": 0.91, "shadowSoftness": 0.2, "ao": 0.6}, {"x": 1.5, "y": 9.0, "z": 3.0, "intensity": 2.6, "color": "#fff0d8"}]}
## What applying a look may hold back.
const KEEP := ["keyLight.position", "keyLight.intensity", "keyLight.color", "lighting.sky", "lighting.skyTop", "lighting.ambient", "lighting.hemiSky", "lighting.hemiGround", "lighting.fill", "lighting.fog", "lighting.exposure", "lighting.shadowSoftness", "lighting.envLight", "lighting.ao", "lighting.hdr"]

## "#rrggbb" as it was written, or `other`.
static func _color(v: Variant, other: Variant) -> Variant: return v if v is String and v.length() == 7 and Rec.hex(v) != "" and v.begins_with("#") else other
static func _num(d: Dictionary, key: String, other: float) -> float: var v := Rec.finite(d, key, NAN); return other if is_nan(v) else clampf(v, Old.LIMITS[key][0], Old.LIMITS[key][1])
## A key light with every field there and in its range. `color` wins over the warm and cool slider.
static func key_light(v: Variant = null) -> Dictionary:
	var d: Dictionary = v if v is Dictionary else {}; var out := {}
	for k: String in ["x", "y", "z", "intensity", "warmth"]: out[k] = _num(d, k, KEY[k])
	out.color = _color(d.get("color"), null); return out
static func lighting(v: Variant = null) -> Dictionary:
	var d: Dictionary = v if v is Dictionary else {}; var out := {"preset": d.preset if d.get("preset") is String and d.preset in PRESETS else "studio", "sky": _color(d.get("sky"), null), "skyTop": _color(d.get("skyTop"), null), "ambient": _num(d, "ambient", 1.0), "hemiSky": _color(d.get("hemiSky"), LIGHTING.hemiSky), "hemiGround": _color(d.get("hemiGround"), LIGHTING.hemiGround)}
	for k: String in NUMBERS: out[k] = _num(d, k, LIGHTING[k])
	return out.merged(Hdr.fields(d))
## The stage with one ready look: every field from it but those in `keep`; {} for a look there is not.
static func apply_recipe(stage: Dictionary, preset: String, keep := []) -> Dictionary:
	if not RECIPES.has(preset): return {}
	var l := lighting(stage.get("lighting")); var k := key_light(stage.get("keyLight")); var light := LIGHTING.merged(RECIPES[preset][0], true); light.preset = preset; var key := k.merged(RECIPES[preset][1], true)
	for path: String in keep: if path.begins_with("lighting."): light[path.substr(9)] = l[path.substr(9)]
	if "lighting.hdr" in keep: for f: String in Hdr.FIELDS: light[f] = l[f]
	if "keyLight.position" in keep: for f: String in ["x", "y", "z"]: key[f] = k[f]
	if "keyLight.intensity" in keep: key.intensity = k.intensity
	if "keyLight.color" in keep: key.color = k.color; key.warmth = k.warmth
	return {"lighting": lighting(light), "keyLight": key_light(key)}
static func haze(fog: float) -> Dictionary: var far := 1.0 - fog; return {"near": 2.0 + 53.0 * far, "far": 14.0 + 81.0 * far}

## Everything a stage is built from. A look without a sky is the plain studio in the theme's grey ("dark") or white ("light"); grid: the view without a floor.
static func look(light: Variant = null, key_now: Variant = null, theme := "dark", grid := false) -> Dictionary:
	var l := lighting(light); var key := key_light(key_now); if l.sky == null and l.hdr != null and l.hdrBackground: l.sky = Old.STAGE_BACKGROUND
	var themed: bool = l.sky == null; var white := themed and theme == "light"; var neutral := grid and themed and not white; var sky: String = Old.stage_background(theme) if themed else l.sky
	var far := haze(l.fog); var base: Dictionary = Old.GRID_FOG if neutral else {"near": 18.0, "far": 54.0} if themed else haze(0.0); var dim: float = key.intensity / 1.12; var lift := minf(1.0, 0.35 + 0.65 * dim); var sky_light: float = 0.9 * lift * l.ambient
	return {"sky": sky, "skyTop": l.skyTop, "fog": {"color": sky, "near": minf(base.near, far.near), "far": minf(base.far, far.far)}, "captureFog": far if l.fog > 0.0 else null,
		"hemi": {"sky": "#ffffff" if neutral else l.hemiSky, "ground": "#3a3d42" if neutral else "#d6d8de" if white else l.hemiGround, "intensity": sky_light * maxf(0.0, 1.0 - l.envLight)},
		"env": Old.environment_spec(l, key, sky), "envIntensity": sky_light * l.envLight / PI, "hdr": {"id": l.hdr, "rotation": l.hdrRotation, "intensity": l.hdrIntensity, "background": l.hdrBackground, "envIntensity": l.envLight * l.hdrIntensity} if l.hdr != null else null,
		"ao": l.ao, "ambient": (0.34 if neutral else 0.32 if white else 0.18) * lift * l.ambient, "fill": 0.36 * dim * l.fill, "rim": 0.22 * dim * l.fill, "exposure": l.exposure, "shadowRadius": 1.0 + l.shadowSoftness * 7.0, "shadowNormalBias": 0.02 + l.shadowSoftness * 0.08, "lightDeck": white}
