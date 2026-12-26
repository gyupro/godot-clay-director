// addons/godot_clay/look/shaders/effect_ribbon.gdshader — the trail-ribbon quads of clay_effects.gd.
// Ported from CozyClay 3.2.2 src/effects/effect-meshes.js (RIBBON_VERTEX / RIBBON_FRAGMENT, effectLight, effectOut).
// License: AGPL-3.0-or-later
//
// One MultiMesh instance = one ribbon quad. The four world-space corners ride in the instance TRANSFORM (full float32 precision,
// read back from MODEL_MATRIX because the MultiMeshInstance3D is top_level at the identity): columns 0, 1, 2 = a0, b0, a1 and
// column 3 = b1 (a = one edge of the ribbon, b = the other, 0 = older end, 1 = newer end). COLOR = (r, g, b linear, additive 0/1),
// INSTANCE_CUSTOM = (alpha0, alpha1, 0, 0). Blending, fog and lighting as effect_particle.gdshader.

shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform float global_opacity = 1.0;

#include "res://addons/godot_clay/look/shaders/effect_light.gdshaderinc"

varying float v_alpha;
varying float v_across;
varying vec3 v_color;
varying float v_add;
varying vec3 v_view;

void vertex() {
	vec3 a0 = MODEL_MATRIX[0].xyz;
	vec3 b0 = MODEL_MATRIX[1].xyz;
	vec3 a1 = MODEL_MATRIX[2].xyz;
	vec3 b1 = MODEL_MATRIX[3].xyz;
	float along = VERTEX.x + 0.5;
	float across = VERTEX.y + 0.5;
	vec3 world = mix(mix(a0, b0, across), mix(a1, b1, across), along);
	vec4 mv = VIEW_MATRIX * vec4(world, 1.0);
	POSITION = PROJECTION_MATRIX * mv;

	v_alpha = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, along);
	v_across = across;
	v_color = COLOR.rgb;
	v_add = COLOR.a;
	v_view = mv.xyz;
}

void fragment() {
	float alpha = v_alpha * pow(max(sin(PI * v_across), 0.0), 0.6) * global_opacity;
	if (alpha < 0.002) {
		discard;
	}
	vec3 col = v_color;
	if (v_add < 0.5) {
		col = effect_light(v_color, v_view, VIEW_MATRIX);
	}
	vec4 o = effect_out(col, alpha, v_add, -v_view.z);
	ALBEDO = o.rgb;
	ALPHA = o.a;
}
