// addons/godot_clay/stage/build/halo.gdshader: the soft disc of light around a thing that glows, always turned to the camera.
// Ported from CozyClay 3.3.10 src/object-glow.js (haloTexture, makeHalo).      License: AGPL-3.0-or-later
// No fog, no shadow, writes no depth. The size (metres across) comes from the instance's own scale.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://addons/godot_clay/stage/build/frame.gdshaderinc"
uniform vec3 halo_color : source_color = vec3(1.0);
uniform float strength = 1.0;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0) + vec4(VERTEX.xy * size, 0.0, 0.0));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float tail = r >= 1.0 ? 0.0 : pow(1.0 - r, 1.6);
	float much = min(1.0, 0.7 * exp(-(r / 0.25) * (r / 0.25)) + 0.5 * tail);
	// light laid over what is there: it takes nothing away, so the alpha is none
	ALPHA = 0.0;
	ALBEDO = halo_color * strength * much;
	if (clay_curve > 0.5) {
		// three.js adds it to the finished picture: the light that comes out as that much (picture_pass.gd adds it up)
		ALBEDO = handed(finished(halo_color * strength) * much);
	}
}
