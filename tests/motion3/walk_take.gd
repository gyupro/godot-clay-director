extends SceneTree
## The engine's own walks as takes, to be measured and drawn: straight, slow, quick, with a turn.   godot --headless --path . -s res://tests/motion3/walk_take.gd -- out/gait      AGPL-3.0-or-later
const Sk := preload("res://addons/godot_clay/motion3/compiler/skeleton.gd")
const Compile := preload("res://addons/godot_clay/motion3/compiler/compile.gd")
const Scene := preload("res://addons/godot_clay/motion3/scene.gd")
const Act := preload("res://addons/godot_clay/motion3/act.gd")
const Filmed := preload("res://addons/godot_clay/motion3/filmed.gd")
func _initialize() -> void:
	var dir := "res://" + OS.get_cmdline_user_args()[0]; DirAccess.make_dir_recursive_absolute(dir); var sk := Sk.new(JSON.parse_string(FileAccess.get_file_as_string("res://addons/godot_clay/motion3/rigs/x-bot-tpose.json"))); var tall := 1.70
	for w: Array in [["straight", 0.0, {}], ["slow", 0.0, {"step": 0.5, "period": 15.0}], ["quick", 0.0, {"step": 0.8, "period": 10.0}], ["turn", 70.0, {}]]:
		var a := Act.new(sk, tall, 120); a.arrive(4, Vector2(0, 2.0), 0, w[1], 4.0, 1.5, w[2]); var m := Compile.compile_motion(a.spec, sk, Scene.from_json({"objects": {}}), {"fixes": false})
		if m.error != "": print("FAIL ", w[0], ": ", m.error); continue
		var out := Filmed.unrolled(sk, m); var n: int = out.hips.size(); var shown := PackedByteArray(); shown.resize(n); shown.fill(1); var f := FileAccess.open("%s/%s.take" % [dir, w[0]], FileAccess.WRITE)
		f.store_var({"id": w[0], "scale": tall / Filmed.RIG_HEIGHT, "frames": n, "joints": sk.names.size(), "P": out.P, "quats": out.quats, "hips": out.hips, "shown": shown}); f.close(); print("[walk] %s %d frames" % [w[0], n])
	quit()
