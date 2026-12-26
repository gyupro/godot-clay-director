// addons/godot_clay/look/shaders/effect_light.gdshaderinc: what lights and hazes the quads of clay_effects.gd.
// Ported from CozyClay 3.3.10 src/effects/effect-meshes.js (effectLight, effectOut).      License: AGPL-3.0-or-later

// effectLight(): ambient, directional, point and spot lights, the quad facing the camera (n = view space +Z). Default = unlit (irradiance PI).
uniform vec3 ambient_irradiance = vec3(3.14159265);
uniform int dir_count = 0;
uniform vec3 dir_color[8];
uniform vec3 dir_to_light[8];
uniform int point_count = 0;             // point and spot lights
uniform vec3 point_color[16];
uniform vec3 point_pos[16];
uniform vec4 point_params[16];           // x = distance (0 = no cutoff), y = decay, z and w = cosine of the cone's rim and of its bright middle (z below -1: all around)
uniform vec3 point_down[16];             // where a spot looks

// fog: 0 none, 1 linear (THREE.Fog), 2 exp2 (THREE.FogExp2)
uniform int fog_mode = 0;
uniform vec3 fog_color = vec3(0.0);
uniform float fog_near = 1.0;
uniform float fog_far = 100.0;
uniform float fog_density = 0.0;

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
		if (point_params[i].z > -1.5) {
			falloff *= smoothstep(point_params[i].z, max(point_params[i].w, point_params[i].z + 1e-5), dot(to_light / max(d, 0.0001), -(view_matrix * vec4(point_down[i], 0.0)).xyz));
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
