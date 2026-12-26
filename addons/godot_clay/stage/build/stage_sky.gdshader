// addons/godot_clay/stage/build/stage_sky.gdshader: what is behind a stage, and the light that comes from all around.
// Ported from CozyClay 3.3.10 src/stage-sky.jsx (backdrop, environment, their turn).      License: AGPL-3.0-or-later (godot_clay).
// A colour or a graded sky comes out of the picture exactly as it was written; an HDR map goes through the tone curve like any light.
shader_type sky;
#include "res://addons/godot_clay/stage/build/frame.gdshaderinc"
uniform int behind = 0;                  // 0 one colour, 1 graded from the horizon up, 2 the map
uniform vec3 flat_ink = vec3(0.0);       // a value of the screen
uniform sampler2D graded : source_color, filter_linear, repeat_disable;       // 1 x 128, row 0 is straight down
uniform sampler2D map : filter_linear, repeat_enable;                         // linear light, row 0 is straight down
uniform vec2 map_size = vec2(128.0, 64.0);
uniform float map_shown = 1.0;           // its strength behind the set
uniform float map_lights = 0.0;          // its strength as light
uniform float turn = 0.0;                // a quarter turn carries +x to -z

vec3 from_map(vec3 dir) {
	dir = vec3(dir.x * cos(turn) - dir.z * sin(turn), dir.y, dir.x * sin(turn) + dir.z * cos(turn));
	float v = asin(clamp(dir.y, -1.0, 1.0)) / PI + 0.5;
	return textureLod(map, vec2(atan(dir.z, dir.x) / TAU + 0.5, clamp(v, 0.5 / map_size.y, 1.0 - 0.5 / map_size.y)), 0.0).rgb;
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = map_lights > 0.0 ? from_map(EYEDIR) * map_lights : vec3(0.0);
	} else if (behind == 2) {
		COLOR = min(from_map(EYEDIR) * map_shown, vec3(6e4));
	} else {
		vec3 ink = behind == 1 ? to_ink(texture(graded, vec2(0.5, asin(clamp(EYEDIR.y, -1.0, 1.0)) / PI + 0.5)).rgb) : flat_ink;
		COLOR = clay_curve > 1.5 ? unneutral(to_light(ink)) / clay_exposure : handed(ink);
	}
}
