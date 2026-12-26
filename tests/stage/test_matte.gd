extends "res://tests/stage/lib.gd"
## Backgrounds taken out of pictures, byte for byte, and the editor that marks them, against CozyClay 3.3.10 (ref_matte.mjs).      License: AGPL-3.0-or-later (godot_clay).
const Matte := preload("res://addons/godot_clay/stage/matte.gd")
const Edit := preload("res://addons/godot_clay/stage/matte_edit.gd")

func raw(t: Variant) -> Variant: return null if t == null else Marshalls.base64_to_raw(t)
func bytes(group: String, what: String, got: Variant, want: Variant) -> void:
	var off := 0; if got == null or want == null or got.size() != want.size(): check(group, what, got if got == null else got.size(), want if want == null else want.size()); return
	for i in want.size(): if got[i] != want[i]: off += 1
	check(group, what, off, 0)
func _init() -> void:
	var ref := reference(); var big := {}
	for p: Array in ref.pictures:
		var px := {"width": int(p[1]), "height": int(p[2]), "data": raw(p[3])}
		for i in p[4].size():
			var r: Dictionary = p[4][i]; var w := "%s %d" % [p[0], i]; var s := Matte.seeds(px, r.points); check("where it starts", w, [Array(s.seeds), Array(s.starts).map(func(v: int) -> int: return v * 4)], [r.seeds.seeds, r.seeds.starts])
			var mask := Matte.background(px, r.points, r.tolerance); bytes("the background", w, mask, raw(r.mask)); if r.within != null: bytes("the background inside a fence", w, Matte.background(px, r.points, r.tolerance, raw(r.within)), raw(r.fenced))
			var done := Matte.apply(px, raw(r.mask), r.shrink, r.feather); bytes("alpha", w, done.data, raw(r.data)); check("pixels removed", w, done.removed, r.removed); var box: Variant = Matte.bounds(done); check("the box of what is left", w, box, r.bounds); if box != null: bytes("cut to it", w, Matte.crop(done, box).data, raw(r.crop))
	for i in ref.paints.size():
		var p: Array = ref.paints[i]; var layer: Array = p[1].duplicate(); check("a disc", str(i), [Matte.paint(layer, {"width": int(p[0].width), "height": int(p[0].height)}, p[2].x, p[2].y, p[2].radius, int(p[2].value)), layer], [p[3], p[4]])
		var c: Array = ref.combined[i]; check("paint over a mask", str(i), Array(Matte.combine(PackedByteArray(c[0]), c[1], int(c[2]), int(c[3]), int(c[4]), int(c[5]))), c[6])
	for i in ref.edits.size():
		var e: Array = ref.edits[i]; var ed := Edit.new(null, e[3], e[4]); ed.load_pixels({"width": int(e[0]), "height": int(e[1]), "data": raw(e[2])}); var told := []; ed.changed.connect(func(s: Dictionary) -> void: told.append(s))
		for k in e[5].size():
			var s: Dictionary = e[5][k]; var w := "%d.%d %s" % [i, k, s.what]; told.clear(); var said: Variant = null; var at: Array = s.get("at", [])
			match s.what:
				"stroke", "erase", "pan":
					if s.what != "pan": ed.erase = s.what == "erase"
					ed.pointer_down(at[0].clientX, at[0].clientY, s.what == "pan"); for q: Dictionary in at.slice(1): ed.pointer_move(q.clientX, q.clientY)
					ed.pointer_up()
				"wheel": ed.wheel(at[0].clientX, at[0].clientY, at[0].deltaY < 0.0)
				"auto": said = ed.auto_detect(s.value)
				"undo": said = ed.undo()
				"redo": said = ed.redo()
				"zoom": ed.zoom_by(s.value)
				"fit": ed.fit()
				"brush": ed.set_brush(s.value)
				"tolerance": ed.set_tolerance(s.value)
				"clear": ed.clear()
			if s.what == "mask":
				var mask := PackedByteArray(); for j in int(e[0] * e[1]): mask.append(2 if j % 7 == 0 else 0)
				said = ed.set_mask(mask if s.fits else mask.slice(1), int(e[0]), int(e[1]))
			check("what the editor answers", w, said, s.get("said")); check("what it tells", w, told[-1] if told.size() else null, s.stats, 1e-12); check("how often it draws", w, told.size(), s.tells); var o: Variant = ed.options(); bytes("what is marked", w, o.mask if o != null else null, raw(s.layer))
			var place := ed._placement(ed._view()); check("where the picture lies", w, [place[1], place[2], ed.shown.x * place[0], ed.shown.y * place[0]], s.place, 1e-9); if s.has("picture"): bytes("what is shown", w, ed.picture().image.get_data(), raw(s.picture))
	var t := Time.get_ticks_msec(); var img := Image.create(1024, 768, false, Image.FORMAT_RGBA8); img.fill(Color8(230, 230, 225)); img.fill_rect(Rect2i(300, 200, 400, 500), Color8(120, 40, 60)); var cut := Matte.cut_out(img); check("a whole picture", "size", [cut.image.get_width(), cut.image.get_height()], [400, 500]); finish("matte", "1024 x 768 in %d ms" % (Time.get_ticks_msec() - t))
