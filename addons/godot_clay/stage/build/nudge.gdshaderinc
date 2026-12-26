// addons/godot_clay/stage/build/nudge.gdshaderinc: WebGL's polygonOffset(steps, steps), which Godot's materials do not have: a face's depth is moved toward the camera (steps > 0)
// or away from it by as much as the depth changes from one pixel to the next, so that of two faces in one plane the right one is seen. What is seen where stays.
// For CozyClay 3.3.10 src/primitive-look.js, src/shared-sculpt.js, src/room.jsx (makeDeckMaterial).      License: AGPL-3.0-or-later (godot_clay).
float a_step(vec2 size, vec2 lens, vec3 n, float high) { return min(2.0 * max(abs(n.x / (size.x * lens.x)), abs(n.y / (size.y * lens.y))) / max(abs(high), 1e-5), 0.05) + 1e-6; }
vec4 nudged(mat4 lens, vec2 size, vec3 at, vec3 n, float steps) {
	vec4 clip = lens * vec4(at, 1.0);
	// a plane n.p = h: one over the distance changes evenly across the picture, by this much a pixel
	clip.z += steps * lens[3][2] * a_step(size, vec2(lens[0][0], lens[1][1]), n, dot(n, at)) * clip.w;
	return clip;
}
// Where the floor is seen its depth stands a step too far. This gives it back as it is; every other depth stays. spot: -1..1, up. clip: near and far. n: the way up as the camera
// sees it. high: how high the camera stands, 0 without a floor.
float floor_as_it_is(float d, vec2 spot, vec2 size, vec2 lens, vec2 clip, vec3 n, float high) {
	if (high == 0.0) { return d; }
	float k = clip.x * clip.y / (clip.y - clip.x), here = -k * dot(n, vec3(spot / lens, -1.0)) / high - clip.x / (clip.y - clip.x);
	return abs(here - k * a_step(size, lens, n, high) - d) <= 1e-7 + 1e-4 * d ? here : d;
}
