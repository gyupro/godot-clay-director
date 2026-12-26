extends "res://tests/stage/lib.gd"
## The stage looks, HDR maps, map files and tone curves (stage_light.gd, hdr.gd, tone.gd) against CozyClay's own.
##   godot --headless --path . -s res://tests/stage/test_look.gd -- ref=out/stage/look.json      License: AGPL-3.0-or-later (godot_clay).
const Light := preload("res://addons/godot_clay/stage/stage_light.gd")
const Hdr := preload("res://addons/godot_clay/stage/hdr.gd")
const Tone := preload("res://addons/godot_clay/stage/tone.gd")
const Old := preload("res://addons/godot_clay/look/stage_look.gd")

func _initialize() -> void:
	var ref := reference(); var i := 0
	for r: Array in ref.lighting: check("lighting read", "#%d" % i, Light.lighting(r[0]), r[1]); i += 1
	i = 0
	for r: Array in ref["keys"]: check("key light read", "#%d" % i, Light.key_light(r[0]), r[1]); i += 1
	i = 0
	for r: Array in ref.recipes: check("a ready look applied", "%s #%d" % [r[1], i], Light.apply_recipe(r[0] if r[0] != null else {}, r[1], r[2]), r[3]); i += 1
	i = 0
	for r: Array in ref.looks: check("a stage's look", "#%d" % i, Light.look(r[0].lighting, r[0].keyLight, r[0].theme, r[0].grid), r[1], 1e-9); i += 1
	for r: Array in ref.env: check("the sky's own light, each pixel", "", Array(Old.environment_pixels(r[0], 64, 32)), r[1], 1e-6)
	for r: Array in ref.wraps: check("degrees wrapped", str(r[0]), Hdr.wrapped(r[0]), r[1], 1e-9)
	for r: Array in ref.warm: check("warm and cool", str(r[0]), "#" + Old.key_light_color(r[0]).to_html(false), r[1])
	for r: Array in ref.tones:
		check("ACES curve", str(r[0]), Tone.aces(r[0], r[1]), r[2], 1e-9); check("neutral curve", str(r[0]), Tone.neutral(r[0], r[1]), r[3], 1e-9)
		if r[2].max() < 0.999 and r[2].min() > 0.0: check("ACES curve, there and back", str(r[0]), Tone.aces_back(r[2], r[1]), r[0], 1e-6)
		if r[3].max() < 0.999: check("neutral curve, there and back", str(r[0]), Tone.neutral_back(r[3], r[1]), r[0], 1e-6)
	for m: Dictionary in ref.maps: maps(m)
	for f: Dictionary in ref.files: files(f)
	finish("look")

func maps(m: Dictionary) -> void:
	var small := Hdr.pixels(m.id, 96, 48); check("maps by code: small, each pixel", m.id, Array(small), m.small, 2e-6)
	var t := Time.get_ticks_msec(); var map := Hdr.map(m.id); var took := Time.get_ticks_msec() - t; var big := Hdr.pixels(m.id); var at := 0
	for k: int in m.at.size(): at = int(m.at[k]); check("maps by code: 6000 pixels of the full size", "%s %d" % [m.id, at], [big[at * 4], big[at * 4 + 1], big[at * 4 + 2]], m.big[k], 6e-6)
	check("maps: the horizon's colour", m.id, map.horizon, m.horizon, 1.01e-5); check("maps: the brightest direction", m.id, Hdr.brightest(map.image), m.brightest); check("maps: what is said about them", m.id, Hdr.BUILTINS[m.id], {"name": m.name, "brightest": m.said, "note": m.note})
	print("[look] %s drawn in %d ms" % [m.id, took])
func files(f: Dictionary) -> void:
	var name: String = f.file.get_file(); var b := FileAccess.get_file_as_bytes(f.file); var type := Hdr.sniff(b); var size := Hdr.declared(type, b)
	check("files: kind, size, refusal, id", name, [type, size, Hdr.problem(b.size(), type, size), Hdr.id_of(b)], [f.type if f.type != null else "", f.size, f.problem, f.id])
	if not f.has("width"): check("files: refused", name, Hdr.read(b).has("error"), true); return
	for from: String in [f.file, ""]:
		var m := Hdr.read(b, from); check("files: read", name, [m.get("width"), m.get("height")], [f.width, f.height]); if not m.has("image"): continue
		check("files: horizon", name, m.horizon, f.horizon, 2e-3); check("files: brightest", name, m.brightest, f.brightest, 0.0101)
		for k in f.at.size(): var at := int(f.at[k]); var c: Color = m.image.get_pixel(at % int(f.width), at / int(f.width)); var most := maxf(1e-3, f.pixels[k].max()); check("files: pixels, share of the brightest channel", "%s %d" % [name, at], [c.r / most, c.g / most, c.b / most], f.pixels[k].map(func(v: float) -> float: return v / most), 2e-3)
