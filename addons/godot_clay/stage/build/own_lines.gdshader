// addons/godot_clay/stage/build/own_lines.gdshader: the lines a thing has of its own (the edges of the "cube" and "block" figures) under the finish "toon": in its ink, as wide as its outlines.
// Ported from CozyClay 3.3.10 src/stage-finish.js (the mark pass and ink()).      License: AGPL-3.0-or-later (godot_clay).
// There a line one pixel wide is drawn into a picture of its own and spread; here every line is a strip turned to the camera (finish.gd _strips) with that profile across.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://addons/godot_clay/stage/build/frame.gdshaderinc"
uniform vec3 line_ink = vec3(0.04);      // a value of the screen
uniform float line_width = 0.5;          // of the outline, in pixels of a picture 1080 high
varying float beside;                    // pixels from the middle of the line
varying float reach;
varying float far;

void vertex() {
	// NORMAL: along the line; UV: which side, which end
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, way = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	far = max(-p.z, 0.001);
	p *= 1.0 - min(2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * sign(PROJECTION_MATRIX[1][1])), 0.1);          // a pixel's width before the faces it lies on
	vec4 a = PROJECTION_MATRIX * vec4(p, 1.0), b = PROJECTION_MATRIX * vec4(p + way * 0.01 * far, 1.0);
	vec2 along = (b.xy / b.w - a.xy / a.w) * VIEWPORT_SIZE;
	along = length(along) > 1e-4 ? normalize(along) : vec2(1.0, 0.0);
	reach = line_width * VIEWPORT_SIZE.y / 1080.0;
	beside = UV.x * (reach + 1.0);
	a.xy += (vec2(-along.y, along.x) * beside + along * UV.y * (reach + 0.4)) * 2.0 / VIEWPORT_SIZE * a.w;
	POSITION = a;
}

void fragment() {
	float seen = smoothstep(0.1, 0.5, 1.0 - abs(beside) + reach);
	ALBEDO = unneutral(to_light(line_ink)) / clay_exposure;
	ALPHA = seen * mix(0.42, 1.0, clamp(3.0 / far, 0.0, 1.0));
}
