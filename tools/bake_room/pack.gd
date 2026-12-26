extends SceneTree
## tools/bake_room/pack.gd — turns the bake of tools/bake_room/bake.mjs into the texture the look shader reads.
##   godot --headless --path . -s res://tools/bake_room/pack.gd -- in=<room_env.bin> [out=res://addons/godot_clay/look/room_env.res]
## in: 9 levels x 64 rows x 128 columns of RGBA float32 (level 0 = roughness 0 first; in a level, row 0 = straight down).
## out: one RGBAH ImageTexture, the levels stacked top to bottom. License: AGPL-3.0-or-later (godot_clay).

func _init() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var src: String = a.get("in", "")
	var dst: String = a.get("out", "res://addons/godot_clay/look/room_env.res")
	var bytes := FileAccess.get_file_as_bytes(src)
	const W := 128
	const H := 64 * 9
	if bytes.size() != W * H * 16:
		printerr("[pack] ", src, ": expected ", W * H * 16, " bytes, got ", bytes.size())
		quit(2)
		return
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBAF, bytes)
	img.convert(Image.FORMAT_RGBAH)
	var err := ResourceSaver.save(ImageTexture.create_from_image(img), dst)
	print("[pack] ", dst, " ", W, "x", H, " RGBAH, error ", err, ", centre of level 0: ", img.get_pixel(64, 32), ", up at level 8: ", img.get_pixel(64, 64 * 8 + 62))
	quit(0 if err == OK else 1)
