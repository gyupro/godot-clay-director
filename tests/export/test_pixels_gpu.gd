extends "res://tests/export/test_pixels.gd"
## pixels_gpu.gd against CozyClay 3.3.10 itself on the pictures of ref_pixels.mjs: sheets and mosaic to the byte, blur, soft edge and depth plate within one step of
## grey; and how long a picture of 1920 x 1080 takes. Needs a graphics card.   License: AGPL-3.0-or-later (godot_clay).
const Gpu := preload("res://addons/godot_clay/export/pixels_gpu.gd")
var off := {}
func within_1(group: String, what: String, got: PackedByteArray, want: PackedByteArray) -> void:
	var most := 0; var n := 0
	if got != want and got.size() == want.size(): for i in got.size(): if got[i] != want[i]: n += 1; most = maxi(most, absi(got[i] - want[i]))
	var o: Array = off.get_or_add(group, [0, 0, 0]); o[0] += n; o[1] += want.size(); o[2] = maxi(o[2], most); check(group, what, "within 1" if got.size() == want.size() and most <= 1 else "%d of %d by up to %d" % [n, want.size(), most], "within 1")
func _initialize() -> void:
	var ref := reference(); var g: Variant = Gpu.make()
	if g == null: print("[pixels_gpu] no graphics card here"); quit(1); return
	for r: Dictionary in ref.shrink: same("shrunk", "%d x %d to %d x %d" % [r.w, r.h, r.ow, r.oh], g.shrink(raw(r.data), int(r.w), int(r.h), int(r.ow), int(r.oh)), raw(r.want))
	for r: Dictionary in ref.clip: var name := "%d x %d %s" % [r.w, r.h, r.kind]; same("mosaic", name, g.mosaic(raw(r.data), int(r.w), int(r.h)), raw(r.mosaic)); within_1("blur", name, g.blur(raw(r.data), int(r.w), int(r.h)), raw(r.blur))
	for r: Dictionary in ref.soft: within_1("softened", "%d x %d" % [r.w, r.h], g.soften(raw(r.data), int(r.w), int(r.h), r.sigma), raw(r.want))
	for r: Dictionary in ref.plates:
		var p := DepthPlate.new(int(r.w), int(r.h))
		for f: String in r.frames: p.survey(raw(f))
		p.settle()
		for k in r.frames.size(): var got: PackedByteArray = g.plate(p, raw(r.frames[k])); var red := PackedByteArray(range(got.size() / 4).map(func(i: int) -> int: return got[i * 4])); within_1("depth plate", "%d x %d %s.%d" % [r.w, r.h, r.kind, k], red, raw(r.want[k]))
	for k: String in off: print("[pixels_gpu] %s: %d of %d bytes differ, by up to %d" % [k, off[k][0], off[k][1], off[k][2]])
	var big := Image.create_empty(1920, 1080, false, Image.FORMAT_RGBA8); big.fill(Color(0.4, 0.5, 0.6)); var b := big.get_data(); var half := Image.create_empty(1920, 1080, false, Image.FORMAT_RH); half.fill(Color(0.5, 0, 0)); var p := DepthPlate.new(1920, 1080); var h := half.get_data()
	for job: Array in [["shrink to 533 x 300", func() -> void: g.shrink(b, 1920, 1080, 533, 300)], ["mosaic", func() -> void: g.mosaic(b, 1920, 1080)], ["blur", func() -> void: g.blur(b, 1920, 1080)], ["survey", func() -> void: p.survey(h)], ["plate", func() -> void: g.plate(p, h)]]:
		job[1].call(); var t := Time.get_ticks_msec(); job[1].call(); print("[pixels_gpu] 1920 x 1080 %s: %d ms" % [job[0], Time.get_ticks_msec() - t])
	g.close(); finish("pixels_gpu")
