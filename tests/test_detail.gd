extends SceneTree
## Lumps on a clay surface (look/sculpt_detail.gd): the compiled part against the script to the last bit, over shapes, sizes, seeds and mirrored copies.
## License: AGPL-3.0-or-later (godot_clay). godot --headless --path . -s res://tests/test_detail.gd
const Detail := preload("res://addons/godot_clay/look/sculpt_detail.gd")
const G := preload("res://addons/godot_clay/look/sculpt_geom.gd")
const Native := preload("res://addons/godot_clay/native/native.gd")

func _initialize() -> void:
	var fails := 0; var compiled := Native.core() != null; var points := 0; var took := [0, 0]
	if not compiled: print("[detail] the compiled part is not here: only the script is looked at")
	var n := 0
	for size: Vector3 in [Vector3(1, 1, 1), Vector3(0.31, 1.7, 0.9), Vector3(5.3, 2.2, 0.07)]:
		for shape: String in ["sphere", "box", "cylinder", "icosahedron"]:
			for look: Array in [[0.3, 4.0, 4100.0], [0.75, 6.0, 0.0], [1.0, 1.5, 9999.0]]:
				n += 1; var part := {"id": "p%d%s" % [n, ".mirror" if n % 2 else ""], "size": size, "detail": {"amount": look[0], "scale": look[1], "seed": look[2]}}; var got := []
				for on: bool in ([false, true] if compiled else [false]):
					var geo: G.Geo
					match shape:
						"sphere": geo = G.sphere(0.5, 24, 16)
						"box": geo = G.box(1, 1, 1, 1, 1, 1)
						"cylinder": geo = G.cylinder(0.3, 0.5, 1, 20, 1)
						_: geo = G.icosahedron(0.5, 2)
					G.scale_geo(geo, size.x, size.y, size.z); Native.on = on; var t := Time.get_ticks_usec(); got.append(Detail.apply(geo, part)); took[int(on)] += Time.get_ticks_usec() - t
				var a: G.Geo = got[0]; points += a.pos.size(); var most := Vector3.ZERO; for p in a.pos: most = most.max(p.abs())
				if a.pos.is_empty() or a.nor.size() != a.pos.size() or not most.is_finite() or most.x > size.x * 0.5001 or most.y > size.y * 0.5001 or most.z > size.z * 0.5001: fails += 1; print("[detail] FAIL ", shape, " ", size, " ", look, ": ", a.pos.size(), " points, reaches ", most)
				if compiled and (a.pos.to_byte_array() != got[1].pos.to_byte_array() or a.nor.to_byte_array() != got[1].nor.to_byte_array()): fails += 1; print("[detail] FAIL ", shape, " ", size, " ", look, ": the compiled part is not the script's")
	Native.on = OS.get_environment("CLAY_NATIVE") != "0"
	print("[detail] %d points: script %.2f s, compiled %.3f s" % [points, took[0] / 1e6, took[1] / 1e6]); print("[detail] DONE fails=%d" % fails); quit(1 if fails else 0)
