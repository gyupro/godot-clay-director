extends RefCounted
## Pictures and models a scene names by id: read from a file, from bytes or taken as they are, each once.
## Ported from CozyClay 3.3.10: src/scene-asset-cache.js, src/scene-mesh-cache.js, src/imported-mesh.jsx.   License: AGPL-3.0-or-later (godot_clay).
const Files := preload("res://addons/godot_clay/stage/model_file.gd")
const Rec := preload("res://addons/godot_clay/stage/rec.gd")
const ClayLook := preload("res://addons/godot_clay/look/clay_look.gd")
static var _pictures := {}
static var _bytes := {}

static func _read(v: Variant) -> PackedByteArray:
	if v is PackedByteArray: return v
	if not v is String: return PackedByteArray()
	if not _bytes.has(v): _bytes[v] = FileAccess.get_file_as_bytes(v)
	return _bytes[v]
## A picture with its smaller copies, or null: v is a Texture2D, an Image, a path or the bytes of a PNG, JPEG or WebP.
static func picture(v: Variant) -> Texture2D:
	if v is Texture2D: return v
	if v is String and _pictures.has(v): return _pictures[v]
	var img: Image = v if v is Image else Image.new()
	if not v is Image:
		var b := _read(v); if b.size() < 12: return null
		var bad := img.load_png_from_buffer(b) if b[0] == 0x89 else img.load_jpg_from_buffer(b) if b[0] == 0xff else img.load_webp_from_buffer(b)
		if bad != OK or img.is_empty(): return null
	if not img.has_mipmaps(): img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img); if v is String: _pictures[v] = t
	return t

## A model of its own for one thing, or null: v is a scene, a node, a path or the bytes of a GLB, OBJ or FBX.
static func model(v: Variant) -> Node3D:
	if v is PackedScene: return v.instantiate() as Node3D
	if v is Node3D: return v.duplicate() as Node3D
	if v is String and v.begins_with("res://") and ResourceLoader.exists(v): var made: Variant = load(v); if made is PackedScene: return made.instantiate() as Node3D
	var b := _read(v); return Files.scene_of(b) if b.size() else null

static func meshes(root: Node, out: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if root is MeshInstance3D and root.mesh != null: out.append(root)
	for c in root.get_children(): meshes(c, out)
	return out
## What a file's own surface becomes under the stage's light: its colour, pictures, shine, glow and see-through parts, in the look shader.
static func own_look(m: BaseMaterial3D) -> Material:
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED: return m
	var cut := m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; var thin := not cut and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED; var glass: Dictionary = m.get_meta("clay_glass", {})
	var extra := {"roughness": m.roughness, "metalness": m.metallic, "own_alpha": m.albedo_color.a, "uv_scale": m.uv1_scale, "uv_shift": m.uv1_offset}
	if m.albedo_texture != null: extra.albedo_map = m.albedo_texture
	if m.roughness_texture != null: extra.rough_map = m.roughness_texture
	if m.metallic_texture != null: extra.metal_map = m.metallic_texture
	if m.normal_enabled and m.normal_texture != null: extra.normal_map = m.normal_texture; extra.normal_depth = m.normal_scale
	if m.emission_enabled:
		extra.emissive = m.emission; extra.emissive_intensity = m.emission_energy_multiplier
		if m.emission_texture != null: extra.emissive_map = m.emission_texture; if m.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY or m.emission == Color.BLACK: extra.emissive = Color.WHITE if m.emission == Color.BLACK else m.emission
	if cut: extra.alpha_cut = m.alpha_scissor_threshold
	extra.merge(glass)
	var out := ClayLook.look_material({"material": "clay", "double_sided": m.cull_mode == BaseMaterial3D.CULL_DISABLED, "vertex_colors": m.vertex_color_use_as_albedo, "variants": ["CLAY_FILE"] + (["CLAY_GLASS", "CLAY_SOLID_GLASS"] if glass.size() else []) + (["CLAY_MASK"] if cut else ["CLAY_FADED"] if thin and glass.is_empty() else [])}, extra)
	out.set_shader_parameter("base_color", Color(m.albedo_color, 1.0)); if glass.size(): out.set_meta("clay_transmission", true)
	return out

## A model as a thing shows it: as high as the record says, its underside on the floor; lamps and cameras in the file stay off.
## clay: every surface in one clay colour; flat: a colour that marks the thing, laid over the file's own.
static func stand(v: Variant, height: float, clay := false, color := "", flat := "") -> Node3D:
	var root := model(v); if root == null: return null
	var holder := Node3D.new(); holder.name = "Model"; holder.add_child(root)
	var box: Variant = Files.box_of(root); var k := 1.0
	if box != null and is_finite(height) and height > 0.0 and box.max.y - box.min.y > 1e-8: k = height / (box.max.y - box.min.y)
	# about the file's own origin, as the original scales it
	root.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO) * root.transform; if box != null: root.position.y -= box.min.y * k
	for mi in meshes(root):
		var clear := false
		for i in mi.mesh.get_surface_count():
			var own := mi.get_active_material(i); var m: Material
			if clay: m = ClayLook.look_material({"material": "clay", "color": flat if flat != "" else color}, {"roughness": 0.9})
			elif own is BaseMaterial3D: m = own_look(own)
			elif own == null: m = ClayLook.look_material({"material": "clay", "color": "#ffffff"}, {"roughness": 1.0})
			else: m = own
			if flat != "" and not clay and m is ShaderMaterial: m.set_shader_parameter("base_color", Color.html(flat))
			mi.set_surface_override_material(i, m); clear = clear or m.get_meta("clay_transmission", false)
		if clear:          # what reads the picture behind it casts no shadow in Godot; the original's glass does: a second body, only seen by the lights
			var dark := mi.duplicate(0) as MeshInstance3D; dark.name = mi.name + "Shadow"; dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mi.mesh.get_surface_count(): dark.set_surface_override_material(i, ClayLook.look_material({"material": "clay", "color": "#ffffff"}))
			mi.get_parent().add_child(dark)
	_off(root); return holder
static func _off(node: Node) -> void:
	if node is Light3D or node is Camera3D: node.visible = false; if node is Camera3D: node.current = false
	for c in node.get_children(): _off(c)
