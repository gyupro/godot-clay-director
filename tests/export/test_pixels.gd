extends "res://tests/export/lib.gd"
## Arithmetic on pictures and the depth plate against CozyClay 3.3.10 (ref_pixels.mjs), every byte; and how long a picture of 1920 x 1080 takes.
## License: AGPL-3.0-or-later (godot_clay).
const Pixels := preload("res://addons/godot_clay/export/pixels.gd")
const DepthPlate := preload("res://addons/godot_clay/export/depth_plate.gd")

static func raw(t: String) -> PackedByteArray: return Marshalls.base64_to_raw(t)
func same(group: String, what: String, got: PackedByteArray, want: PackedByteArray) -> void:
	var worst_by := 0; var off := 0; var first := -1
	if got.size() == want.size() and got != want:
		for i in got.size(): if got[i] != want[i]: off += 1; worst_by = maxi(worst_by, absi(got[i] - want[i])); first = i if first < 0 else first
	check(group, what, "same" if got == want else "%d of %d bytes differ by up to %d, first at %d (%d long)" % [off, want.size(), worst_by, first, got.size()], "same")
func _initialize() -> void:
	var ref := reference()
	for r: Dictionary in ref.shrink: same("shrunk", "%d x %d" % [r.w, r.h], Pixels.shrink(raw(r.data), int(r.w), int(r.h), int(r.ow), int(r.oh)), raw(r.want))
	for i in ref.tile.size(): var r: Dictionary = ref.tile[i]; same("sheet", "%d" % i, Pixels.tile(r.tiles.map(raw), int(r.w), int(r.h), int(r.columns), int(r.rows)).data, raw(r.want))
	for i in ref.dots.size(): var r: Dictionary = ref.dots[i]; same("dots", "%d" % i, Pixels.dots(raw(r.data), int(r.w), int(r.h), r.dots), raw(r.want))
	for r: Dictionary in ref.clip: var name := "%d x %d %s" % [r.w, r.h, r.kind]; same("mosaic", name, Pixels.mosaic(raw(r.data), int(r.w), int(r.h)), raw(r.mosaic)); same("blur", name, Pixels.blur(raw(r.data), int(r.w), int(r.h)), raw(r.blur))
	for r: Dictionary in ref.frames: check("which frames", str(r.frame), [Pixels.within(int(r.frame), r.starts), Pixels.is_mosaic(int(r.frame), r.starts)], [r.within, r.on])
	for r: Dictionary in ref.soft: same("softened", "%d x %d" % [r.w, r.h], Pixels.soften(raw(r.data), int(r.w), int(r.h), r.sigma), raw(r.want))
	for r: Dictionary in ref.greys: check("greys", "%s %s" % [r.curve, r.d], [DepthPlate.grey(r.d, r.near, r.far, r.curve), DepthPlate.distance(r.g, r.near, r.far, r.curve)], [r.grey, r.distance])
	for i in ref.ranges.size():
		var r: Dictionary = ref.ranges[i]; var counts := PackedInt64Array()
		for f: String in r.frames: counts = DepthPlate.count(raw(f), counts)
		check("range", "%d" % i, DepthPlate.range_of(counts, r.near, DepthPlate.REACH_M, r.curve), r.want)
	for r: Dictionary in ref.plates:
		var p := DepthPlate.new(int(r.w), int(r.h))
		for f: String in r.frames: p.survey(raw(f))
		p.settle()
		for k in r.frames.size(): _plate("%d x %d %s.%d" % [r.w, r.h, r.kind, k], p.bytes(raw(r.frames[k])), raw(r.want[k]))
	for r: Dictionary in ref.surveyed: check("frames counted", "%d to %d" % [r.a, r.b], DepthPlate.surveyed(int(r.a), int(r.b)), r.seen)
	if arg("time") != "":
		var big := Image.create_empty(1920, 1080, false, Image.FORMAT_RGBA8); big.fill(Color(0.4, 0.5, 0.6)); var b := big.get_data(); var half := Image.create_empty(1920, 1080, false, Image.FORMAT_RH); half.fill(Color(0.5, 0, 0)); var p := DepthPlate.new(1920, 1080); var h := half.get_data()
		for job: Array in [["shrink to 533 x 300", func() -> void: Pixels.shrink(b, 1920, 1080, 533, 300)], ["mosaic", func() -> void: Pixels.mosaic(b, 1920, 1080)], ["blur", func() -> void: Pixels.blur(b, 1920, 1080)], ["survey", func() -> void: p.survey(h)], ["plate", func() -> void: p.bytes(h)]]:
			var t := Time.get_ticks_msec(); job[1].call(); print("[pixels] 1920 x 1080 %s: %d ms" % [job[0], Time.get_ticks_msec() - t])
	finish("pixels")
func _plate(what: String, got: PackedByteArray, want: PackedByteArray) -> void:
	var red := PackedByteArray(); red.resize(got.size() / 4)
	for i in red.size(): red[i] = got[i * 4]
	same("depth plate", what, red, want)
