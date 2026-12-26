// addons/godot_clay/stage/build/frame.gdshader: one sheet over the whole picture, drawn after every solid surface and before the see-through ones: the haze.
// Ported from CozyClay 3.3.10 as three.js lays it, over the finished colour (src/stage-sky.jsx).      License: AGPL-3.0-or-later (godot_clay).
// Its second pass (CLAY_CLEAR) sets the picture's alpha to nothing, so that what is drawn afterwards leaves in it how see-through it was (picture_pass.gd).
shader_type spatial;
// CLAY_VARIANT
#ifdef CLAY_CLEAR
render_mode blend_mul, unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }
void fragment() { ALBEDO = vec3(1.0); ALPHA = 0.0; }
#else
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://addons/godot_clay/stage/build/frame.gdshaderinc"
#include "res://addons/godot_clay/stage/build/nudge.gdshaderinc"
uniform sampler2D screen_texture : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 haze_range = vec2(0.0);     // metres from the camera
uniform bool deck = false;               // the floor lies at y 0, its depth a step further

void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }

void fragment() {
	float d = texture(depth_texture, SCREEN_UV).r, a = PROJECTION_MATRIX[2][2], b = PROJECTION_MATRIX[3][2];
	// where the picture runs down (Vulkan, Direct3D) the matrix holds that already in its sign
	d = floor_as_it_is(d, SCREEN_UV * 2.0 - 1.0, VIEWPORT_SIZE, vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]), vec2(b / (1.0 + a), b / a), (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, deck ? CAMERA_POSITION_WORLD.y : 0.0);
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	// the sky stands there as it is to come out
	float haze = d <= 0.0 || haze_range.y <= haze_range.x ? 0.0 : smoothstep(haze_range.x, haze_range.y, -p.z / p.w);
	if (haze <= 0.0) {
		discard;
	}
	ALBEDO = handed(mix(finished(textureLod(screen_texture, SCREEN_UV, 0.0).rgb), clay_haze_ink, haze));
	ALPHA = 1.0;
}
#endif
