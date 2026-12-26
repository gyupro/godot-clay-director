// addons/godot_clay/look/shaders/clay_sky.gdshader — the stage's backdrop and its sky light in one sky.
//
// Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
//   src/stage-sky.jsx   scene.background (a flat colour, or the gradient sky a perspective camera sees) and
//                       scene.environment (the map of stage-environment.js, prefiltered for image based light)
// three keeps the two apart; a Godot sky is both, so the camera sees the backdrop and the radiance pass gets the map.
// License: AGPL-3.0-or-later (godot_clay).
shader_type sky;

uniform vec3 flat_color : source_color = vec3(0.14);
uniform bool has_gradient = false;
uniform sampler2D backdrop : source_color, filter_linear, repeat_disable;   // 1 x 128, row 0 = straight down
uniform bool has_env = false;
uniform sampler2D env_map : filter_linear, repeat_enable;                   // 128 x 64 linear radiance, row 0 = straight down
uniform float env_intensity = 1.0;

void sky() {
	float v = asin(clamp(EYEDIR.y, -1.0, 1.0)) / PI + 0.5;
	if (AT_CUBEMAP_PASS) {
		float u = atan(EYEDIR.z, EYEDIR.x) / TAU + 0.5;
		COLOR = has_env ? texture(env_map, vec2(u, clamp(v, 0.5 / 64.0, 1.0 - 0.5 / 64.0))).rgb * env_intensity : vec3(0.0);
	} else {
		COLOR = has_gradient ? texture(backdrop, vec2(0.5, v)).rgb : flat_color;
	}
}
