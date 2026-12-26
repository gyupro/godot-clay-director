// addons/godot_clay/look/shaders/effect_particle.gdshader — the particle quads of clay_effects.gd.
// Ported from CozyClay 3.2.2 src/effects/effect-meshes.js (PARTICLE_VERTEX / PARTICLE_FRAGMENT, effectLight, effectOut).
// License: AGPL-3.0-or-later
//
// One MultiMesh instance = one particle. The per-instance data rides in the instance TRANSFORM (full float32 precision, read back
// from MODEL_MATRIX because the MultiMeshInstance3D is top_level at the identity): column 3 = world position, column 0 = streak
// (velocity x streak, world), column 1 = (size, angle, variant), column 2.x = additive 0/1. COLOR = (r, g, b, alpha), linear.
// Premultiplied-alpha blend like the three material: (rgb x a, a) normal, (rgb x a, 0.85 x a) emissive; no depth write, no shadows
// (cast_shadow is off on the node). Engine fog is off: the three fog is in effect_light.gdshaderinc (set by clay_effects.gd set_fog_*).
// Tone mapping / the sRGB encode are the engine's (Environment), not applied here; on a stage of stage_set.gd the frame pass mixes what comes out as values of the screen.

shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D map : filter_linear_mipmap, repeat_disable;
uniform float global_opacity = 1.0;

#include "res://addons/godot_clay/look/shaders/effect_light.gdshaderinc"

varying vec2 v_uv;
varying vec4 v_color;
varying float v_add;
varying vec3 v_view;

void vertex() {
	vec3 ipos = MODEL_MATRIX[3].xyz;
	vec3 streak_world = MODEL_MATRIX[0].xyz;
	float size = MODEL_MATRIX[1].x;
	float angle = MODEL_MATRIX[1].y;
	float variant = MODEL_MATRIX[1].z;
	float additive = MODEL_MATRIX[2].x;

	vec4 center = VIEW_MATRIX * vec4(ipos, 1.0);
	vec3 streak = (VIEW_MATRIX * vec4(streak_world, 0.0)).xyz;
	float len = length(streak.xy);
	vec2 offset;
	if (len > size * 0.25) {
		// a streak: the quad stretches along the velocity (rain, sparks, flames)
		vec2 along = streak.xy / len;
		offset = along * VERTEX.y * (size + len) + vec2(-along.y, along.x) * VERTEX.x * size;
	} else {
		float c = cos(angle);
		float s = sin(angle);
		offset = size * vec2(c * VERTEX.x - s * VERTEX.y, s * VERTEX.x + c * VERTEX.y);
	}
	vec4 mv = center + vec4(offset, 0.0, 0.0);
	POSITION = PROJECTION_MATRIX * mv;

	// PlaneGeometry uv = position + 0.5; the atlas is 2x2 cells (variant 0..3)
	v_uv = ((VERTEX.xy + vec2(0.5)) + vec2(mod(variant, 2.0), floor(variant / 2.0))) * 0.5;
	v_color = COLOR;
	v_add = additive;
	v_view = mv.xyz;
}

void fragment() {
	float alpha = v_color.a * texture(map, v_uv).r * global_opacity;
	if (alpha < 0.002) {
		discard;
	}
	vec3 col = v_color.rgb;
	if (v_add < 0.5) {
		col = effect_light(v_color.rgb, v_view, VIEW_MATRIX);
	}
	vec4 o = effect_out(col, alpha, v_add, -v_view.z);
	ALBEDO = o.rgb;
	ALPHA = o.a;
}
