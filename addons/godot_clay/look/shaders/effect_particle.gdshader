// addons/godot_clay/look/shaders/effect_particle.gdshader — the particle quads of clay_effects.gd.
// Ported from CozyClay 3.2.2 src/effects/effect-meshes.js (PARTICLE_VERTEX / PARTICLE_FRAGMENT, effectLight, effectOut).
// License: AGPL-3.0-or-later
//
// One MultiMesh instance = one particle. The per-instance data rides in the instance TRANSFORM (full float32 precision, read back
// from MODEL_MATRIX because the MultiMeshInstance3D is top_level at the identity): column 3 = world position, column 0 = streak
// (velocity x streak, world), column 1 = (size, angle, variant), column 2.x = additive 0/1. COLOR = (r, g, b, alpha), linear.
// Premultiplied-alpha blend like the three material: (rgb x a, a) normal, (rgb x a, 0.85 x a) emissive; no depth write, no shadows
// (cast_shadow is off on the node). Engine fog is off: the three fog is reproduced below (set by clay_effects.gd set_fog_*).
// Tone mapping / the sRGB encode are the engine's (Environment), not applied here, so blending happens in linear light.

shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D map : filter_linear_mipmap, repeat_disable;
uniform float global_opacity = 1.0;

// effectLight(): ambient + directional + point, facing the camera (n = view space +Z). Default = unlit (irradiance PI).
uniform vec3 ambient_irradiance = vec3(3.14159265);
uniform int dir_count = 0;
uniform vec3 dir_color[4];
uniform vec3 dir_to_light[4];
uniform int point_count = 0;
uniform vec3 point_color[4];
uniform vec3 point_pos[4];
uniform vec3 point_params[4]; // x = distance (0 = no cutoff), y = decay

// fog: 0 none, 1 linear (THREE.Fog), 2 exp2 (THREE.FogExp2)
uniform int fog_mode = 0;
uniform vec3 fog_color = vec3(0.0);
uniform float fog_near = 1.0;
uniform float fog_far = 100.0;
uniform float fog_density = 0.0;

varying vec2 v_uv;
varying vec4 v_color;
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

// effectOut(): fog (additive light fades into it instead), then premultiply.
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
