extends SceneTree
## tests/test_io.gd — cam_io.gd on copies of real JSON sheets:  godot --headless --path . -s res://tests/test_io.gd -- dir=<folder of *.json> mode=add|remove
const IO := preload("res://addons/godot_clay/cam_io.gd")


func _init() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1]
	var blocks := [
		{"from": 10, "to": 60, "mode": "keys", "anchor": "jo", "interp": "flow", "keys": [{"f": 10, "pos": [40, 1.6, 1.75], "yaw": 0, "pitch": -1.5, "mm": 28}, {"f": 59, "pos": [40.18, 1.52, 0.9], "aim": "jo", "mm": 50, "roll": 3.25}]},
		{"from": 60, "to": 90, "mode": "rail", "path": [[0.3, 1.4, -8.1], [1.2, 1.45, -6.6]], "aim": {"ids": ["jo", "ahn"], "dy": -0.1}, "shake": 0.8, "note": "한글 \"따옴표\" 메모"}]
	var n := 0
	for fn in DirAccess.get_files_at(a["dir"]):
		if not fn.ends_with(".json"):
			continue
		var r: Dictionary = IO.save(str(a["dir"]).path_join(fn), blocks if a.get("mode", "add") == "add" else [], "")
		if not r.ok:
			print("[io] FAIL ", fn, ": ", r.msg)
		n += 1
	print("[io] ", a.get("mode", "add"), ": ", n, " sheets")
	quit()
