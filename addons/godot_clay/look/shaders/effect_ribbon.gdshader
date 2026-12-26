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

uniform vec3 ambient_irradiance = vec3(3.14159265);
uniform int dir_count = 0;
uniform vec3 dir_color[4];
uniform vec3 dir_to_light[4];
uniform int point_count = 0;
uniform vec3 point_color[4];
uniform vec3 point_pos[4];
uniform vec3 point_params[4]; // x = distance (0 = no cutoff), y = decay

uniform int fog_mode = 0;
uniform vec3 fog_color = vec3(0.0);
uniform float fog_near = 1.0;
uniform float fog_far = 100.0;
uniform float fog_density = 0.0;

varying float v_alpha;
varying float v_across;
varying vec3 v_color;
varying float v_add;
varying vec3 v_view;

vec3 effect_light(vec3 base, vec3 view_pos, mat4 view_matrix) {
	vec3 irradiance = ambient_irradiance;
	for (int i = 0; i < dir_count; i++) {
		float nl = (view_matrix * vec4(dir_to_light[i], 0.0)).z;
		irradiance += dir_color[i] * (0.55 + 0.45 * nl);
	}
	for (int i = 0; i < point_count; i++) {
		vec3 light_view = (view_matrix * vec4(point_pos[i], 1.0)).xyz;
		vec3 to_light = light_view - view_pos;
		float d = length(to_light);
		float falloff = 1.0 / max(pow(d, point_params[i].y), 0.01);
		if (point_params[i].x > 0.0) {
			float q = clamp(1.0 - pow(d / point_params[i].x, 4.0), 0.0, 1.0);
			falloff *= q * q;
		}
		float nl = to_light.z / max(d, 0.0001);
		irradiance += point_color[i] * falloff * (0.55 + 0.45 * nl);
	}
	return base * irradiance * (1.0 / PI);
}

vec4 effect_out(vec3 color, float alpha, float additive, float depth) {
	float fog_f = 0.0;
	if (fog_mode == 1) {
		fog_f = smoothstep(fog_near, fog_far, depth);
	} else if (fog_mode == 2) {
		fog_f = 1.0 - exp(-fog_density * fog_density * depth * depth);
	}
	vec3 c = color;
	if (additive > 0.5) {
		c = color * (1.0 - fog_f);
	} else {
		c = mix(color, fog_color, fog_f);
	}
	return vec4(c * alpha, additive > 0.5 ? alpha * 0.85 : alpha);
}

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
