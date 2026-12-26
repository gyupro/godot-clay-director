// addons/godot_clay/stage/build/bands.gdshaderinc: the flat light of the "toon" finish, for clay_look.gdshader and clay_deck.gdshader with CLAY_BANDS.
// Ported from CozyClay 3.3.10 src/stage-finish-surface.js (DIRECT_BANDS, SHADOW_BANDS, FALLOFF_BANDS, HEMI_BANDS, IBL_BANDS, FILL_BANDS).      License: AGPL-3.0-or-later (godot_clay).
// Which lamp it is comes in the light's own "specular" number, which nothing else reads here: 1 a sun, 2 the rig's fill and rim, 10 and up a lamp of clay_lamps.
const float BAND_LEVEL = 0.75;
const float BAND_FILL = 2.2;
const float BAND_POOL = 0.6;
const float BAND_POOL_AT = 0.5;
const float BAND_POOL_SOFT = 0.35;
const float BAND_REACH = 8.0;
global uniform sampler2D clay_lamps : filter_nearest, repeat_disable;       // 16 x 1: where a lamp stands, how far it shines (0: no end)
global uniform sampler2D clay_side_light : filter_linear, repeat_enable;    // 64 x 1: the light from all around on an upright face, by where it looks
global uniform vec3 clay_up_light;
global uniform vec3 clay_down_light;

float band_three(float y) { return 0.5 * smoothstep(-0.52, -0.48, y) + 0.5 * smoothstep(0.48, 0.52, y); }
vec3 band_around(vec3 n) {
	vec3 side = texture(clay_side_light, vec2(atan(n.z, n.x) / TAU + 0.5, 0.5)).rgb;
	return mix(mix(clay_down_light, side, smoothstep(-0.52, -0.48, n.y)), clay_up_light, smoothstep(0.48, 0.52, n.y));
}
// what one light gives a face: its step (or, under a lamp with `stock`, its slope), its pool and its hard shadow. `lit` is colour x intensity x a spot's rim.
vec3 band_light(vec3 lit, float held, float amount, float nl, vec3 here, bool stock, out float step_of) {
	int kind = int(round(amount * 0.5));
	float shadow = held;
	step_of = nl;
	if (kind >= 10) {
		vec4 lamp = texelFetch(clay_lamps, ivec2(kind - 10, 0), 0);
		float d = distance(here, lamp.xyz), end = lamp.w > 0.0 ? lamp.w * 1.5 : 100.0, own = pow(max(0.0, 1.0 - pow(d / end, 4.0)), 2.0);
		float falloff = 1.0 / max(d * d, 0.01);
		if (lamp.w > 0.0) { falloff *= pow(clamp(1.0 - pow(d / lamp.w, 4.0), 0.0, 1.0), 2.0); }
		shadow = clamp(held / max(own, 1e-4), 0.0, 1.0);
		if (!stock) {
			float rim = BAND_POOL * (lamp.w > 0.0 ? lamp.w : BAND_REACH), level = 1.0 / pow(BAND_POOL_AT * rim, 2.0);
			falloff = max((1.0 - smoothstep((1.0 - BAND_POOL_SOFT) * rim, rim, d)) * level, min(falloff, level));
		}
		lit *= falloff;
	}
	if (kind < 10 || !stock) { step_of = BAND_LEVEL * (kind == 2 ? 0.5 : smoothstep(0.02, 0.05, nl)); }
	return lit * smoothstep(0.42, 0.58, shadow);
}
