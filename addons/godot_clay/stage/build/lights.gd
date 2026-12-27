extends RefCounted
## The lamps of a scene and the things that glow: their numbers at a frame, which of them are drawn, and Godot's lights for them.
## Ported from CozyClay 3.3.10: src/scene-light-place.js, src/scene-lights.jsx, src/object-glow.js.   License: AGPL-3.0-or-later (godot_clay).
## Everything is a function of the frame alone. The bulbs and cones the original draws are for its editor and are in no picture of a shot.
const V64 := preload("res://addons/godot_clay/motion3/v64.gd")
const M4 := preload("res://addons/godot_clay/stage/m4.gd")
const Look := preload("res://addons/godot_clay/stage/thing_look.gd")
const Things := preload("res://addons/godot_clay/stage/things.gd")
const Travel := preload("res://addons/godot_clay/stage/travel.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
const Nodes := preload("res://addons/godot_clay/stage/build/thing_nodes.gd")
const SCALE := 0.35                  # three.js intensity for each unit of a point or spot light; a directional light has the key light's unit
const SHADOW_FAR := 40.0             # how far a shadow reaches when the lamp has no range
const BOX := 10.0                    # half the side of a directional light's shadow box, about its aim line
const BEYOND := 20.0                 # how far past its aim that box goes
const DOWN_REACH := 10.0             # where the box lies when the light has no aim
const HALO_GAIN := 0.2
const POINT_RADIUS := 0.02           # of a thing with no size of its own
const NO_RANGE := 100.0              # Godot's lamp needs an end: at 15 m this one gives 0.1 % less than none

## Which lamps are drawn (the first sixteen shown), which of those cast a shadow (the first four that ask), which light nothing: ids.
static func pick(objects: Array) -> Dictionary:
	var s := Look.shadows(objects); var shown := objects.filter(func(o: Dictionary) -> bool: return o.get("renderer") == Look.LIGHT and o.get("hidden") != true).map(func(o: Dictionary) -> String: return o.id)
	return {"drawn": shown.filter(func(id: String) -> bool: return not id in s.unlit), "shadows": s.casting, "left_out": s.unlit, "shadowless": s.capped}
## How bright a thing shines at a frame: the take's level, times the flicker of a lamp.
static func gain(o: Dictionary, frame: float, take := {}) -> float:
	var level := Travel.level(o.id, frame, take); return level * Look.flicker(o.id, frame, o.light.flicker, float(take.get("fps", 24.0))) if o.get("light") != null else level
## Where a lamp that aims at somebody or something looks: a thing's middle, a person's hips; [] when that is not on stage.
static func middle(things: Dictionary, id: String, frame: float, take := {}, people := {}) -> Array:
	if things.has(id): return M4.at(Nodes.world(things, things[id], frame, take, people), [0.0, float(things[id].get("height", 0.0)) / 2.0, 0.0])
	return Nodes.bone(people[id], null, frame).slice(12, 15) if people.has(id) else []

## A lamp's numbers at a frame, as the original gives them to three.js: {type, color, intensity, distance, angle, penumbra, target, found, shadow}.
## at: where the lamp stands (16 numbers); aim: middle() of what it aims at, when it aims at an id. Angles are radians. A lamp with no aim shines down its own -Y.
static func numbers(o: Dictionary, frame: float, take := {}, at := [], aim := []) -> Dictionary:
	var l: Dictionary = o.light; var sun: bool = l.type == "directional"; var spot: bool = l.type == "spot"
	var out := {"type": l.type, "color": l.color, "intensity": l.intensity * (1.0 if sun else SCALE) * gain(o, frame, take)}
	if not sun: out.distance = l.range
	if l.type == "point":
		if l.shadow: out.shadow = {"near": 0.03, "far": l.range if l.range > 0.0 else SHADOW_FAR}
		return out
	if spot: out.angle = l.angle * M4.DEG; out.penumbra = l.softness
	var d := M4.decompose(at if at else Travel.authored(o)); var from: Array = d[0]; var down := M4.quat_turn(d[1], [0.0, -1.0, 0.0])
	var goal: Array = [] if l.aim == null else aim if l.aim.has("id") else [l.aim.x, l.aim.y, l.aim.z]; out.found = l.aim == null or not l.aim.has("id") or goal.size() > 0
	var dir: Array = V64.sub(goal, from) if goal else down; if V64.dot(dir, dir) < 1e-10: dir = down
	var reach := V64.ln(dir) if sun and goal else DOWN_REACH; dir = V64.scale(dir, 1.0 / V64.ln(dir)); out.target = V64.add(from, V64.scale(dir, reach if sun else 1.0))
	if l.shadow: out.shadow = {"near": 0.1, "far": reach + BEYOND, "half": BOX, "radius": 1.0 + l.softness * 7.0, "normalBias": 0.02 + l.softness * 0.08} if sun else {"near": 0.03, "far": l.range if l.range > 0.0 else SHADOW_FAR}
	return out
## A glow at a frame: how bright the thing's own surface is and its disc of light. size: the thing's three sizes in the world.
static func glow(o: Dictionary, bright: float, size: Array) -> Dictionary:
	var g: Dictionary = o.glow; var foot: Dictionary = o.get("footprint", {}) if o.get("footprint") != null else {}; var tall := float(o.get("height", 0.0))
	var r := maxf(float(foot.get("width", 0.0)) * absf(size[0]), maxf(tall * absf(size[1]), float(foot.get("depth", 0.0)) * absf(size[2]))) / 2.0; if r <= 0.0: r = POINT_RADIUS
	var strength: float = g.intensity * bright; var wide: float = 2.0 * r * g.halo * bright
	return {"color": g.color, "strength": strength, "size": wide, "centre": tall / 2.0, "halo": HALO_GAIN * strength, "seen": wide > 0.0 and strength > 0.0}

# --------------------------------------------------------------- the nodes ---

## Godot's lights and discs for a scene, beside the things under `root`: {id: {lamp?, halo?, surfaces?}}. nodes: what thing_nodes.gd built.
static func build(root: Node3D, objects: Array, nodes: Dictionary) -> Dictionary:
	var out := {}
	for o: Dictionary in Look.capped(objects):
		var made := {}
		if o.get("light") != null and not o.get("lightCapped", false): made.lamp = lamp(o); root.add_child(made.lamp)
		if o.get("glow") != null: made.halo = _halo(o); root.add_child(made.halo); made.surfaces = _own_surfaces(nodes[o.id]) if nodes.has(o.id) else []
		if made: out[o.id] = made
	return out
static func lamp(o: Dictionary) -> Light3D:
	var l: Dictionary = o.light; var n: Light3D = SpotLight3D.new() if l.type == "spot" else DirectionalLight3D.new() if l.type == "directional" else OmniLight3D.new()
	n.name = (str(o.id) + "Lamp").validate_node_name(); n.set_meta("clay_id", o.id); n.light_color = Color.html(l.color); n.light_specular = 1.0; n.shadow_enabled = l.shadow; n.visible = false
	n.shadow_bias = 0.03; n.shadow_normal_bias = 1.0; n.shadow_blur = 0.6; n.shadow_reverse_cull_face = true      # three.js lets the far side of a thing cast its shadow
	if n is OmniLight3D: n.omni_attenuation = 2.0; n.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	elif n is SpotLight3D:
		# the rim is the picture's: Godot's own is one over this number, steep enough to be none. The picture shines only with shadows on, so a lamp without any lets nothing cast one
		n.spot_attenuation = 2.0; n.spot_angle = l.angle; n.spot_angle_attenuation = 1e-3; n.light_projector = rim(l.angle, l.softness); n.shadow_enabled = true
		if not l.shadow: n.shadow_caster_mask = 0
	else: n.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY; n.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL; n.shadow_blur = 0.6 + l.softness * 6.0; n.shadow_normal_bias = 1.0 + l.softness * 2.0
	return n
static var _rims := {}
## The soft rim of a spot as a picture it shines through: Godot's own cone falls off along another curve.
static func rim(angle: float, softness: float) -> Texture2D:
	var key := "%.3f %.3f" % [angle, softness]; if _rims.has(key): return _rims[key]
	var n := 256; var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8); var outer := cos(angle * M4.DEG); var inner := cos(angle * (1.0 - softness) * M4.DEG); var wide := tan(angle * M4.DEG)
	for y in n:
		for x in n:
			var off := Vector2(x + 0.5, y + 0.5) / n * 2.0 - Vector2.ONE; var c := cos(atan(off.length() * wide)); var v := smoothstep(outer, inner, c) if inner > outer else 1.0 if c > outer else 0.0
			img.set_pixel(x, y, Color(v, v, v).linear_to_srgb())
	img.generate_mipmaps(); _rims[key] = ImageTexture.create_from_image(img); return _rims[key]
static func _halo(o: Dictionary) -> MeshInstance3D:
	var n := MeshInstance3D.new(); var quad := QuadMesh.new(); var m := ShaderMaterial.new(); m.shader = preload("res://addons/godot_clay/stage/build/halo.gdshader"); m.set_shader_parameter("halo_color", Color.html(o.glow.color)); m.render_priority = 2
	n.name = (str(o.id) + "Halo").validate_node_name(); n.mesh = quad; n.material_override = m; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.visible = false; return n
## A thing that glows casts no shadow and has surfaces of its own, so that no other thing lights up with it.
## Keep the node and surface index, not the material: a change of finish replaces the material.
static func _own_surfaces(thing: Node3D) -> Array:
	var out := []
	for n: Node in thing.find_children("*", "GeometryInstance3D", true, false):
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: n.visible = false; continue
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if n.material_override is ShaderMaterial: n.material_override = n.material_override.duplicate(); out.append([n, -1])
		elif n is MeshInstance3D and n.mesh != null:
			for i in n.mesh.get_surface_count():
				if n.get_active_material(i) is ShaderMaterial:
					var m: ShaderMaterial = n.get_active_material(i).duplicate(); n.set_surface_override_material(i, m); out.append([n, i])
	return out

## Under the "toon" finish (finish.gd) a lamp's fall-off is worked out by the surface: here it only says which one it is, where it stands and how far it shines.
static func _flat(made: Dictionary) -> void:
	var lamps := made.values().filter(func(m: Dictionary) -> bool: return m.has("lamp") and not m.lamp is DirectionalLight3D).map(func(m: Dictionary) -> Light3D: return m.lamp); if lamps.is_empty(): return
	var room: Node = lamps[0].get_parent().get_node_or_null(ClayLook.STAGE_NODE) if lamps[0].get_parent() != null else null; if room == null or not room.has_meta("clay_toon"): return
	var img := Image.create_empty(16, 1, false, Image.FORMAT_RGBAF)
	for i in mini(16, lamps.size()):
		var n: Light3D = lamps[i]; var far: float = n.omni_range if n is OmniLight3D else n.spot_range; var end := far < NO_RANGE; img.set_pixel(i, 0, Color(n.position.x, n.position.y, n.position.z, far if end else 0.0)); n.light_specular = 10.0 + i
		if n is OmniLight3D: n.omni_attenuation = 0.0; n.omni_range = far * 1.5 if end else NO_RANGE
		else: n.spot_attenuation = 0.0; n.spot_range = far * 1.5 if end else NO_RANGE
	RenderingServer.global_shader_parameter_set("clay_lamps", ImageTexture.create_from_image(img))

## Who lays a stage's halos over the finished picture (picture_pass.gd). Without a stage the disc of _halo is drawn like any other thing.
static func _pass(made: Dictionary) -> Object:
	for m: Dictionary in made.values():
		var at: Node = m.lamp if m.has("lamp") else m.get("halo"); if at == null or at.get_parent() == null: continue
		var room := at.get_parent().get_node_or_null(ClayLook.STAGE_NODE); return room.get_meta("clay_pass") if room != null and room.has_meta("clay_pass") else null
	return null
## Smoke, dust and rain (clay_effects.gd) beside the lamps take their light as well.
static func _on_smoke(made: Dictionary, suns: Array, near: Array) -> void:
	for m: Dictionary in made.values():
		var at: Node = m.lamp if m.has("lamp") else m.get("halo"); if at == null or at.get_parent() == null: continue
		for n: Node in at.get_parent().get_children(): if n.has_method("set_lamps"): n.set_lamps(suns, near)
		return

## Every lamp and glow at a frame. exposure: what the stage multiplies its own lights with when it has no exposure of its own (clay_look.gd, output "export").
static func place(made: Dictionary, objects: Array, frame: float, take := {}, people := {}, characters := [], exposure := 1.0) -> void:
	var things := Travel.by_id(objects); var suns := []; var near := []; var pass_of: Object = _pass(made); var halos := []
	for o: Dictionary in objects:
		var mine: Dictionary = made.get(o.id, {}); if mine.is_empty(): continue
		var seen: bool = not Things.is_hidden(o, things, characters) and Travel.shown(o.id, frame, take, things); var at := Nodes.world(things, o, frame, take, people)
		if mine.has("lamp"):
			var n: Light3D = mine.lamp; n.visible = seen; var aim: Variant = o.light.aim
			var v := numbers(o, frame, take, at, middle(things, aim.id, frame, take, people) if aim != null and aim.has("id") else [])
			n.light_energy = v.intensity * exposure / PI; n.position = Vector3(at[12], at[13], at[14])
			if n is OmniLight3D: n.omni_range = v.distance if v.distance > 0.0 else NO_RANGE
			elif n is SpotLight3D: n.spot_range = v.distance if v.distance > 0.0 else NO_RANGE
			else: n.directional_shadow_max_distance = v.shadow.far if v.has("shadow") else 40.0
			if v.has("target"): var dir := (V64.to(v.target) - n.position).normalized(); n.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.999 else Vector3.FORWARD)
			if seen and v.intensity > 0.0:
				var shine: Dictionary = {"color": Color.html(v.color).srgb_to_linear() * float(v.intensity * exposure), "dir": n.basis.z, "pos": n.position, "distance": v.get("distance", 0.0)}; if v.type == "spot": shine.merge({"down": -n.basis.z, "angle": v.angle, "penumbra": v.penumbra})
				(suns if v.type == "directional" else near).append(shine)
		if mine.has("halo"):
			var d := M4.decompose(at); var g := glow(o, gain(o, frame, take), d[2]); var h: MeshInstance3D = mine.halo; h.visible = seen and g.seen
			h.transform = Transform3D(Basis.from_scale(Vector3.ONE * maxf(g.size, 1e-6)), V64.to(M4.at(at, [0.0, g.centre, 0.0]))); h.material_override.set_shader_parameter("strength", g.halo)
			if pass_of != null: h.layers = 0; if h.visible: var c := Color.html(g.color).srgb_to_linear(); halos.append([h.position, g.size, Vector3(c.r, c.g, c.b) * g.halo])
			for surface: Array in mine.surfaces:
				var mesh: GeometryInstance3D = surface[0]; var i: int = surface[1]
				var m: Material = mesh.material_override if i < 0 else (mesh as MeshInstance3D).get_active_material(i)
				if m is ShaderMaterial: m.set_shader_parameter("emissive", Color.html(g.color)); m.set_shader_parameter("emissive_intensity", g.strength)
	if pass_of != null: pass_of.halos = halos
	_flat(made); _on_smoke(made, suns, near)
