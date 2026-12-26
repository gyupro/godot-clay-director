extends RefCounted
## The floor of the greybox: the engine's deck without its glow, with darker shadows, and lines that grow fainter the farther off they are; and crisp shadows near the camera.
## The kit has no words for that, so the two are changed as they enter the tree.   License: AGPL-3.0-or-later (godot_clay).
const REACH := 70.0                 # metres from the camera where the last line is gone
const NEAR := 2.35                  # how strong they are: this times (1 - share of the way) squared
const CODE := {
	"float ink = 1.0 - max(grid_lines(1.0, 1.0) * grid_ink.x, grid_lines(tile_m, 1.6) * grid_ink.y);": "float far = clamp(1.0 - distance(v_grid_xz, CAMERA_POSITION_WORLD.xz) / %.1f, 0.0, 1.0); float ink = 1.0 - min(1.0, %.3f * far * far) * max(0.85 * grid_lines(1.0, 1.0) * grid_ink.x, grid_lines(tile_m, 2.0) * grid_ink.y);" % [REACH, NEAR],
	"ALBEDO = deck_color * ink;": "ALBEDO = deck_color * ink * vec3(1.32, 1.29, 1.2);",
	"/ PI) * ink;": "/ PI) * ink * vec3(0.776, 0.812, 0.89);"}
static func dress() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and DisplayServer.get_name() != "headless" and not tree.node_added.is_connected(_on_node): tree.node_added.connect(_on_node)
static func _on_node(n: Node) -> void:
	if n.name == "Key" and n is DirectionalLight3D: n.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; n.directional_shadow_split_1 = 0.08; n.directional_shadow_split_2 = 0.2; n.directional_shadow_split_3 = 0.5
	if n.name != "Deck" or not n is MeshInstance3D or not n.material_override is ShaderMaterial: return
	var m: ShaderMaterial = n.material_override; var s := Shader.new(); var code := m.shader.code
	for old: String in CODE:
		if not old in code: push_warning("floor.gd: the deck's shader is another one now: %s" % old.left(40))
		code = code.replace(old, CODE[old])
	s.code = code; m.shader = s; m.set_shader_parameter("deck_glow", 0.0)
