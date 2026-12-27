extends SceneTree
## Glow follows the active material when the finish changes, without lighting up other objects.
##   godot --headless --path . -s res://tests/stage/test_glow_finish.gd
## License: AGPL-3.0-or-later (godot_clay).
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const Lights := preload("res://addons/godot_clay/stage/build/lights.gd")
const Finish := preload("res://addons/godot_clay/stage/build/finish.gd")
const StageSet := preload("res://addons/godot_clay/stage/build/stage_set.gd")
var checks := 0
var fails := 0

func _initialize() -> void:
	var stage := Node3D.new()
	var glow := {"color": "#ff9a3c", "intensity": 4.0, "halo": 2.0}
	var objects := [
		Things.normalize({"id": "glowing", "renderer": "cube", "color": "#777777", "glow": glow}),
		Things.normalize({"id": "twin", "renderer": "cube", "color": "#777777", "x": 2.0}),
		Things.normalize({"id": "slots", "renderer": "cube", "color": "#777777", "x": -2.0, "glow": glow})
	]
	var nodes := Nodes.build(stage, objects)
	var a: MeshInstance3D = nodes.glowing.get_node("Mesh")
	var b: MeshInstance3D = nodes.twin.get_node("Mesh")
	var c: MeshInstance3D = nodes.slots.get_node("Mesh")
	# Imported meshes use a surface material, not the instance-wide override.
	c.mesh = c.mesh.duplicate()
	c.mesh.surface_set_material(0, a.material_override)
	c.material_override = null
	var lamps := Lights.build(stage, objects, nodes)
	var plain: Material = a.material_override
	var take := {"frameCount": 3, "fps": 24, "objects": {"glowing": {"frameCount": 3, "lvl": [1.0, 0.0, 0.5]},
		"slots": {"frameCount": 3, "lvl": [0.5, 1.0, 0.0]}}}
	StageSet.build(stage, {"lighting": {"sky": "#000000", "ambient": 0.0}, "keyLight": {"intensity": 0.0}}, {"deck": false})
	Finish.dress(stage)
	ok(a.material_override != plain, "toon replaces the old material")
	ok("#define CLAY_BANDS" in (a.material_override as ShaderMaterial).shader.code, "toon shader is active")
	Lights.place(lamps, objects, 0, take)
	_expect("toon frame 0", a, b, c, 4.0, 2.0)
	Lights.place(lamps, objects, 1, take)
	_expect("toon frame 1", a, b, c, 0.0, 4.0)
	Lights.place(lamps, objects, 2, take)
	_expect("toon frame 2", a, b, c, 2.0, 0.0)
	Lights.place(lamps, objects, 1, take)
	_expect("toon frame 1 again", a, b, c, 0.0, 4.0)
	Finish.undress(stage)
	Lights.place(lamps, objects, 0, take)
	_expect("plain again", a, b, c, 4.0, 2.0)
	Finish.dress(stage)
	Lights.place(lamps, objects, 2, take)
	_expect("toon again", a, b, c, 2.0, 0.0)
	StageSet.remove(stage)
	stage.free()
	print("[glow_finish] DONE checks=%d fails=%d" % [checks, fails])
	quit(1 if fails else 0)

func _expect(name: String, a: MeshInstance3D, b: MeshInstance3D, c: MeshInstance3D, av: float, cv: float) -> void:
	var am: ShaderMaterial = a.material_override
	var bm: ShaderMaterial = b.material_override
	var cm: ShaderMaterial = c.get_active_material(0)
	ok(am.get_shader_parameter("emissive_intensity") == av, name + ": override intensity")
	ok(cm.get_shader_parameter("emissive_intensity") == cv, name + ": surface intensity")
	ok(am.get_shader_parameter("emissive") == Color.html("#ff9a3c"), name + ": override colour")
	ok(cm.get_shader_parameter("emissive") == Color.html("#ff9a3c"), name + ": surface colour")
	var other: Variant = bm.get_shader_parameter("emissive_intensity")
	ok(other == null or other == 0.0, name + ": twin stays unlit")
	ok(a.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, name + ": glowing override does not cast")
	ok(c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, name + ": glowing surface does not cast")
	ok(b.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, name + ": twin still casts")

func ok(value: bool, label: String) -> void:
	checks += 1
	if not value:
		fails += 1
		print("[glow_finish] FAIL ", label)
