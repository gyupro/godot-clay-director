// addons/godot_clay/look/shaders/clay_grid.gdshader — the reference grid of the grid view (no deck).
//
// Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
//   src/grid-floor.jsx   GRID_FRAGMENT: metre and ten metre lines, the X (red) and Z (blue) axes, a radial fade
//   src/grid-view.js     GRID_COLORS
// Ignores light and fog on purpose, tests depth, writes none. License: AGPL-3.0-or-later (godot_clay).
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;

uniform vec3 minor_color : source_color = vec3(0.239, 0.251, 0.275);
uniform vec3 major_color : source_color = vec3(0.298, 0.314, 0.345);
uniform vec3 axis_x_color : source_color = vec3(0.702, 0.271, 0.31);
uniform vec3 axis_z_color : source_color = vec3(0.247, 0.42, 0.69);
uniform float fade_distance = 120.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid_line(vec2 coord) {
	vec2 wrapped = abs(fract(coord - 0.5) - 0.5) / fwidth(coord);
	return 1.0 - min(min(wrapped.x, wrapped.y), 1.0);
}

void fragment() {
	float minor = grid_line(world_pos.xz);
	float major = grid_line(world_pos.xz / 10.0);
	float radial = clamp(1.0 - length(world_pos.xz - CAMERA_POSITION_WORLD.xz) / fade_distance, 0.0, 1.0);
	float axis_x_band = 1.0 - min(abs(world_pos.z) / fwidth(world_pos.z), 1.0);
	float axis_z_band = 1.0 - min(abs(world_pos.x) / fwidth(world_pos.x), 1.0);
	vec3 color = minor_color;
	float alpha = minor * 0.55;
	if (major > 0.0) { color = major_color; alpha = max(alpha, major * 0.9); }
	if (axis_x_band > 0.0) { color = axis_x_color; alpha = max(alpha, axis_x_band); }
	if (axis_z_band > 0.0) { color = axis_z_color; alpha = max(alpha, axis_z_band); }
	alpha *= radial;
	if (alpha <= 0.003) {
		discard;
	}
	ALBEDO = color;
	ALPHA = alpha;
}
