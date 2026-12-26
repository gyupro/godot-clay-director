// addons/godot_clay/stage/build/frame.gdshaderinc: the tone curves of three.js 0.187 (MIT) and the way back, as stage/tone.gd has them.
// CozyClay draws a surface, tones it, writes it as a value of the screen, and lays haze, contact shade, halos and lines over that. Godot adds up light and tones
// last, so what is laid over is worked out in values of the screen and handed on as the light that comes out as them.      License: AGPL-3.0-or-later (godot_clay).

global uniform float clay_exposure;      // what the curve multiplies the light with
global uniform vec3 clay_haze_ink;       // the haze as a value of the screen
global uniform float clay_curve;         // 0: a stage without a frame pass, 1: ACES, last thing, by Godot itself; 2: neutral, here, and Godot adds none

vec3 to_ink(vec3 c) { return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)); }
vec3 to_light(vec3 c) { return mix(c / 12.92, pow((max(c, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }

vec3 curve_aces(vec3 c) {
	c = mat3(vec3(0.59719, 0.07600, 0.02840), vec3(0.35458, 0.90834, 0.13383), vec3(0.04823, 0.01566, 0.83777)) * (c / 0.6);
	c = (c * (c + 0.0245786) - 0.000090537) / (c * (0.983729 * c + 0.4329510) + 0.238081);
	return clamp(mat3(vec3(1.60475, -0.10208, -0.00327), vec3(-0.53108, 1.10813, -0.07276), vec3(-0.07367, -0.00605, 1.07602)) * c, 0.0, 1.0);
}
vec3 curve_aces_back(vec3 c) {
	c = mat3(vec3(0.64303825, 0.05926869, 0.00596190), vec3(0.31118675, 0.93143649, 0.06392902), vec3(0.04577546, 0.00929492, 0.93011838)) * min(c, vec3(0.9995));
	vec3 a = 1.0 - 0.983729 * c, b = 0.0245786 - 0.4329510 * c;
	c = (-b + sqrt(max(vec3(0.0), b * b + 4.0 * a * (0.000090537 + 0.238081 * c)))) / (2.0 * a);
	return mat3(vec3(1.76474097, -0.14702785, -0.03633683), vec3(-0.67577768, 1.16025151, -0.16243644), vec3(-0.08896329, -0.01322366, 1.19877327)) * c * 0.6;
}
vec3 curve_neutral(vec3 c) {
	float x = min(c.r, min(c.g, c.b));
	c -= x < 0.08 ? x - 6.25 * x * x : 0.04;
	float peak = max(c.r, max(c.g, c.b));
	if (peak < 0.76) { return c; }
	float top = 1.0 - 0.24 * 0.24 / (peak + 0.24 - 0.76);
	return mix(c * top / peak, vec3(top), 1.0 - 1.0 / (0.15 * (peak - top) + 1.0));
}
vec3 unneutral(vec3 c) {
	c = min(c, vec3(0.9995));
	float top = max(c.r, max(c.g, c.b));
	if (top >= 0.76) {
		float peak = 0.24 * 0.24 / (1.0 - top) - 0.24 + 0.76, g = 1.0 - 1.0 / (0.15 * (peak - top) + 1.0);
		c = (c - top * g) / (1.0 - g) * peak / top;
	}
	float x = min(c.r, min(c.g, c.b));
	return c + (x < 0.04 ? sqrt(max(x, 0.0) / 6.25) - x : 0.04);
}
// light to a value of the screen, and back to the light Godot is to be handed
vec3 finished(vec3 light) { return to_ink(clamp(clay_curve > 1.5 ? curve_neutral(light * clay_exposure) : curve_aces(light * clay_exposure), 0.0, 1.0)); }
vec3 handed(vec3 ink) { return clay_curve > 1.5 ? to_light(ink) : curve_aces_back(to_light(ink)) / clay_exposure; }
