extends "res://tests/stage/lib.gd"
## Lamps, glow, shut-in lamps and the shadow box (stage/build/lights.gd, light_blockers.gd, shadow_fit.gd) against CozyClay's own.
##   godot --headless --path . -s res://tests/stage/test_lights.gd -- ref=out/stage/lights.json      License: AGPL-3.0-or-later (godot_clay).
const Lights := preload("res://addons/godot_clay/stage/build/lights.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const Blockers := preload("res://addons/godot_clay/stage/light_blockers.gd")
const Fit := preload("res://addons/godot_clay/stage/shadow_fit.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")

func _initialize() -> void:
	var ref := reference()
	for row: Array in ref.lights:
		var o: Dictionary = row[0][1]; var things := Travel.by_id(row[0])
		for f in row[2].size():
			var aim: Variant = o.light.aim; var goal := Lights.middle(things, aim.id, f, row[1]) if aim != null and aim.has("id") else []
			check("lamps at a frame", "%s %s at %d" % [o.id, o.light.type, f], Lights.numbers(o, f, row[1], Nodes.world(things, o, f, row[1]), goal), row[2][f], 1e-9, false)
	for row: Array in ref.glows:
		var o: Dictionary = row[0]; var at := Travel.authored(o)
		for f in row[2].size():
			var g := Lights.glow(o, Lights.gain(o, f, row[1]), [o.scaleX, o.scaleY, o.scaleZ]); var want: Dictionary = row[2][f]
			check("glows at a frame", "%s at %d" % [o.id, f], {"color": g.color, "strength": g.strength, "halo": g.halo, "seen": g.seen, "at": M4.at(at, [0.0, g.centre, 0.0])}, {"color": want.color, "strength": want.strength, "halo": want.halo, "seen": want.seen, "at": want.at}, 1e-9)
			if g.seen: check("glows: the disc is round and as wide", "%s at %d" % [o.id, f], [g.size, g.size, false], [want.size, want.tall, want.shadow], 1e-9)
	for i in ref.picks.size(): check("which lamps are drawn", "#%d" % i, Lights.pick(ref.picks[i][0]), ref.picks[i][1])
	for i in ref.blocked.size():
		var row: Array = ref.blocked[i]; check("lamps shut in", "#%d" % i, Blockers.blocked(row[0]).map(func(p: Dictionary) -> Array: return [p.light.id, p.by.id]), row[2]); check("lamps shut in: the warning", "#%d" % i, Blockers.with_warnings(row[1], row[0]), row[3])
	for i in ref.fits.size():
		var a: Dictionary = ref.fits[i][0]; var c: Dictionary = a.camera; check("the shadow's box", "#%d" % i, Fit.fit(a.from, a.balls, Fit.camera(c.world, c.fov, c.aspect, c.near, c.far), a.radius, a.normalBias), ref.fits[i][1], 1e-6, false)
	nodes(ref); finish("lights")

## Godot's own lights: one for each lamp that is drawn, with the numbers in its units, and nothing lit up that does not glow.
func nodes(ref: Dictionary) -> void:
	for i in ref.lights.size():
		var row: Array = ref.lights[i]; var o: Dictionary = row[0][1]; var root := Node3D.new(); var things := Nodes.build(root, row[0]); var made := Lights.build(root, row[0], things); var n: Light3D = made[o.id].lamp
		for f: int in [0, 50, 99]:
			Lights.place(made, row[0], f, row[1]); var want: Dictionary = row[2][f]; var got := {"energy": n.light_energy, "shadow": n.shadow_enabled and n.shadow_caster_mask != 0}; var say := {"energy": want.intensity / PI, "shadow": want.has("shadow")}
			if want.has("target"): got.toward = V64s(-n.basis.z); say.toward = V64s((Vector3(want.target[0], want.target[1], want.target[2]) - n.position).normalized())
			if want.type == "spot": got.angle = deg_to_rad(n.spot_angle); say.angle = want.angle
			check("Godot's lights", "%s at %d" % [o.id, f], got, say, 1e-5)
		root.free()
	for row: Array in ref.glows:
		var o: Dictionary = row[0]; var twin: Dictionary = o.merged({"id": "twin"}, true); twin.erase("glow"); var root := Node3D.new(); var all := [o, twin]; var things := Nodes.build(root, all); var made := Lights.build(root, all, things); Lights.place(made, all, 3, row[1])
		var lit := func(id: String) -> Array:
			var drawn: Array = things[id].find_children("*", "GeometryInstance3D", true, false).filter(func(m: GeometryInstance3D) -> bool: return m.visible); var casts := drawn.any(func(m: GeometryInstance3D) -> bool: return m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			return drawn.filter(func(m: GeometryInstance3D) -> bool: return m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY).map(func(m: GeometryInstance3D) -> Array: return [m.material_override.get_shader_parameter("emissive_intensity"), casts])
		var has_body: bool = o.renderer in ["cube", "sphere", "cylinder", "cutout"]
		check("what glows shines and casts no shadow", o.id, lit.call(o.id), [[row[2][3].strength, false]] if has_body else [], 1e-6); check("its twin does neither", o.id, lit.call("twin"), [[null, true]] if has_body else []); root.free()
func V64s(v: Vector3) -> Array: return [v.x, v.y, v.z]
