extends RefCounted
## What CozyClay lays over a frame, in its order: see-through things mixed as values of the screen, the soft dark where two things meet and in creases, and the lines of the "toon" finish.
## Ported from CozyClay 3.3.10: src/stage-occlusion.js (OCCLUSION, BLUR and COMPOSITE, line for line; its uv runs from the bottom, a texture of Godot from the top), src/stage-finish.js (FINISH).
## License: AGPL-3.0-or-later (godot_clay).
## Two steps on the graphics card: `before` the see-through things keeps the solid picture (toned and hazed, as frame.gdshader lays it) and works out the dark; `after` them puts it all together.
## How see-through a pixel is stands in the picture's alpha, which frame.gdshader's second pass sets to nothing first.
const MOST := 256                    # halos in one picture
const WIDE := 960                    # a picture wider than this has its dark worked out at half its size
const HEAD := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(push_constant, std430) uniform Numbers { vec2 size; vec2 haze; vec2 lens; vec2 clip; vec3 haze_ink; float exposure; vec3 line_ink; float line_amount; float curve; float dark; float line_width; float crease; float saturation; float toon; float halos; float own; vec4 ground; vec2 mid; vec2 spare; } k;
#define clay_exposure k.exposure
#define clay_curve k.curve
// metres in front of the camera; Godot's depth is 1 near and 0 far
float metres(float d) { return k.clip.x * k.clip.y / (k.clip.x + d * (k.clip.y - k.clip.x)); }
"""
const FROM := """layout(set = 0, binding = 0) uniform sampler2D from;
layout(set = 0, binding = 1) uniform sampler2D depths;
layout(set = 0, binding = 2, r32f) uniform restrict writeonly image2D into;
// 1 near and 0 far, as Godot keeps it: turned round to three.js's 0 near and 1 far, the steps between far depths are as wide as what is looked for, and a flat wall far off gets stripes
float depth_at(vec2 uv) { return textureLod(depths, vec2(uv.x, 1.0 - uv.y), 0.0).x; }
float away(float d) { return metres(d); }
vec3 view_at(vec2 uv, float d) { float z = away(d); return vec3((uv * 2.0 - 1.0 + k.mid * vec2(1.0, -1.0)) / k.lens * z, -z); }
vec3 view_at(vec2 uv) { return view_at(uv, depth_at(uv)); }
void put(ivec2 at, float v) { imageStore(into, at, vec4(v)); }
"""
## The depth the dark is worked out from. The original draws the solid things once more for it, one sample in the middle of each pixel of the dark's own size; here that depth comes out of the
## samples the picture has: on a flat piece from the plane through them all, and where one thing ends before another from those samples alone that lie on the thing which covers the middle.
## It is worked out twice: before the see-through things, and after them once more, because glass counts as solid there and cut-outs do not (their depth is marked, clay_look.gdshader CLAY_MARKED).
const DEEP := """layout(set = 0, binding = 0) uniform GRID depths;
layout(set = 0, binding = 1, r32f) uniform restrict writeonly image2D into;
#ifdef LATE
layout(set = 0, binding = 2) uniform sampler2D early;
#endif
const vec2 SPOTS[15] = vec2[](vec2(0.5), vec2(0.75), vec2(0.25), vec2(0.375, 0.125), vec2(0.875, 0.375), vec2(0.125, 0.625), vec2(0.625, 0.875),
	vec2(0.5625, 0.3125), vec2(0.4375, 0.6875), vec2(0.8125, 0.5625), vec2(0.3125, 0.1875), vec2(0.1875, 0.8125), vec2(0.0625, 0.4375), vec2(0.6875, 0.9375), vec2(0.9375, 0.0625));
vec2 wide; ivec2 end; int count;
vec3 got[32]; int n, cards;          // the samples of a pixel: how far from its middle, and their depth; how many were a cut-out's
void gather(ivec2 at) {
	vec2 c = (vec2(at) + 0.5) * wide; ivec2 a = ivec2(round(c - wide * 0.5)), b = min(max(ivec2(round(c + wide * 0.5)), a + 1), end); n = 0; cards = 0;
	for (int y = a.y; y < b.y; y++) for (int x = a.x; x < b.x; x++) for (int i = 0; i < count && n < 32; i++) {
		vec2 spot = vec2(x, y) + SPOTS[count - 1 + i]; float here = texelFetch(depths, ivec2(x, y), i).x;
#ifdef LATE
		if ((floatBitsToUint(here) & 0x3FFu) == 0x2A5u) { cards++; continue; }
#endif
		got[n++] = vec3(spot - c, floor_as_it_is(here, (spot / vec2(end) * 2.0 - 1.0) * vec2(1.0, -1.0) + k.mid, vec2(end), k.lens, k.clip, k.ground.xyz, k.ground.w));
	}
}
// the plane through the samples between two depths (depth in the middle, change across, change down); how far one lies off it, as a part of the depth; how many there are and where
vec3 plane_of(float lo, float hi, out float off, out float many, out vec3 mean) {
	mean = vec3(0.0); many = 0.0; vec3 s = vec3(0.0); vec2 sd = vec2(0.0);
	for (int i = 0; i < n; i++) if (got[i].z >= lo && got[i].z <= hi) { mean += got[i]; many += 1.0; }
	mean /= max(many, 1.0);
	for (int i = 0; i < n; i++) if (got[i].z >= lo && got[i].z <= hi) { vec3 p = got[i] - mean; s += vec3(p.x * p.x, p.y * p.y, p.x * p.y); sd += p.xy * p.z; }
	float det = s.x * s.y - s.z * s.z; vec2 g = many > 2.0 && det > 1e-6 ? vec2(sd.x * s.y - sd.y * s.z, sd.y * s.x - sd.x * s.z) / det : vec2(0.0); off = 0.0;
	for (int i = 0; i < n; i++) if (got[i].z >= lo && got[i].z <= hi) off = max(off, abs(got[i].z - mean.z - dot(g, got[i].xy - mean.xy)));
	off /= max(mean.z, 1e-9); return vec3(mean.z - dot(g, mean.xy), g);
}
// two samples on one thing and two on another lie on one steep plane as well; a true one goes on in the pixel beside it. (Leaves another pixel's samples behind.)
bool goes_on(ivec2 at, vec3 plane, float middle) {
	if (n < 2 || n > 4 || max(abs(plane.y), abs(plane.z)) <= 0.01 * middle) return true;
	ivec2 way = abs(plane.y) > abs(plane.z) ? ivec2(1, 0) : ivec2(0, 1);
	for (int side = -1; side <= 1; side += 2) {
		ivec2 by = at + way * side; if (any(lessThan(by, ivec2(0))) || any(greaterThanEqual(by, ivec2(k.size)))) continue;
		gather(by); float miss = 0.0; for (int i = 0; i < n; i++) miss = max(miss, abs(got[i].z - plane.x - dot(plane.yz, got[i].xy + vec2(way * side) * wide)));
		if (n > 0 && miss < 0.25 * abs(dot(plane.yz, vec2(way) * wide))) return true;
	}
	return false;
}
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy), size = ivec2(k.size);
	if (any(greaterThanEqual(at, size))) return;
	end = SIZE; wide = vec2(end) / k.size; count = COUNT; gather(at);
#ifdef LATE
	if (cards >= n) { imageStore(into, at, vec4(texelFetch(early, at, 0).x)); return; }
#endif
	float off, many; vec3 mean, plane = plane_of(-1.0, 2.0, off, many, mean);
	vec3 own[32] = got; int mine = n; bool flat_here = n < 2 || off <= 0.001 && goes_on(at, plane, mean.z); got = own; n = mine;
	if (flat_here) { imageStore(into, at, vec4(max(plane.x, 0.0))); return; }
	// where the samples part: the widest gap between two depths
	float lo = 1.0, hi = 0.0, gap = 0.0, cut = 0.0;
	for (int i = 0; i < n; i++) {
		float next = 2.0; lo = min(lo, got[i].z); hi = max(hi, got[i].z);
		for (int j = 0; j < n; j++) if (got[j].z > got[i].z) next = min(next, got[j].z);
		if (next < 1.5 && next - got[i].z > gap) { gap = next - got[i].z; cut = 0.5 * (next + got[i].z); }
	}
	if (gap <= 0.01 * hi) { imageStore(into, at, vec4(clamp(plane.x, lo, hi))); return; }          // a crease: no gap to speak of
	float near = 0.0; for (int i = 0; i < n; i++) near += got[i].z > cut ? 1.0 : 0.0;
	bool front = near * 2.0 > float(n);
	vec3 slope[9]; vec2 from[9]; int flat_ones = 0; float around = 0.0, all = 0.0;
	for (int v = -1; v <= 1; v++) for (int u = -1; u <= 1; u++) {
		ivec2 by = at + ivec2(u, v); if (any(lessThan(by, ivec2(0))) || any(greaterThanEqual(by, size))) continue;
		gather(by); for (int i = 0; i < n; i++) { around += got[i].z > cut ? 1.0 : 0.0; all += 1.0; }
		float loose, some; vec3 where, q = plane_of(-1.0, 2.0, loose, some, where); if (loose <= 0.001 && goes_on(by, q, where.z)) { slope[flat_ones] = q; from[flat_ones++] = vec2(u, v) * wide; }
	}
	got = own; n = mine; if (near * 2.0 == float(n)) front = around * 2.0 >= all;          // half and half: as most of the pixels around are
	float low = front ? cut : -1.0, high = front ? 2.0 : cut; plane = plane_of(low, high, off, many, mean); float best = plane.x;
	if (many < 2.5) {                                                                       // too few for a plane of their own: they lean as the piece beside them does
		float least = 0.01; best = mean.z;
		for (int f = 0; f < flat_ones; f++) {
			float worst = 0.0; for (int i = 0; i < n; i++) if (got[i].z >= low && got[i].z <= high) worst = max(worst, abs(slope[f].x + dot(slope[f].yz, got[i].xy - from[f]) - got[i].z) / max(got[i].z, 1e-9));
			if (worst < least) { least = worst; best = mean.z - dot(slope[f].yz, mean.xy); }
		}
	} else {
		float a = 1.0, b = 0.0; for (int i = 0; i < n; i++) if (got[i].z >= low && got[i].z <= high) { a = min(a, got[i].z); b = max(b, got[i].z); }
		best = clamp(best, 2.0 * a - b, 2.0 * b - a);
	}
	imageStore(into, at, vec4(max(best, 0.0)));
}"""
## For the lines: depth and shape of the solid things before anything see-through is drawn, as the original's first sample has them.
const KEEP := """layout(set = 0, binding = 0) uniform GRID depths;
layout(set = 0, binding = 1) uniform GRID shapes;
layout(set = 0, binding = 2, r32f) uniform restrict writeonly image2D depth_into;
layout(set = 0, binding = 3, r32f) uniform restrict writeonly image2D line_into;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image2D shape_into;
// what takes no line (the floor, the sky) has roughness 0 under this look
bool empty(vec4 shape) { return (shape.w > 0.5 ? 1.0 - shape.w : shape.w) * 255.0 / 127.0 < 0.25; }
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(k.size)))) return;
	vec4 sum = vec4(0.0);
	// Godot keeps a normal as long as fits its 8 bits best, a different length in every pixel: back to one
	for (int i = 0; i < COUNT; i++) { vec4 s = texelFetch(shapes, at, i); if (!empty(s)) sum += vec4(normalize(s.xyz * 2.0 - 1.0) * 0.5 + 0.5, 1.0); }
	float d = texelFetch(depths, at, 0).x;
	imageStore(depth_into, at, vec4(d)); imageStore(line_into, at, vec4(empty(texelFetch(shapes, at, 0)) ? 0.0 : d)); imageStore(shape_into, at, sum / float(COUNT));
}"""
## Faded things are drawn after the solid ones but take their outline too: where the depth came nearer, their depth, and their shape out of it.
const FADED := """layout(set = 0, binding = 0) uniform GRID depths;
layout(set = 0, binding = 1) uniform sampler2D before;
layout(set = 0, binding = 2, r32f) uniform restrict writeonly image2D line_into;
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2D shape_into;
float now(ivec2 p) { return texelFetch(depths, clamp(p, ivec2(0), ivec2(k.size) - 1), 0).x; }
vec3 stands(ivec2 p) { float z = metres(now(p)); return vec3((((vec2(p) + 0.5) / k.size * 2.0 - 1.0) * vec2(1.0, -1.0) + k.mid) / k.lens * z, -z); }
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(k.size)))) return;
	float d = now(at);
	if (d <= texelFetch(before, at, 0).x * 1.00001) return;
	vec3 p = stands(at), right = stands(at + ivec2(1, 0)) - p, left = p - stands(at - ivec2(1, 0)), up = stands(at - ivec2(0, 1)) - p, down = p - stands(at + ivec2(0, 1));
	vec3 n = normalize(cross(abs(right.z) < abs(left.z) ? right : left, abs(up.z) < abs(down.z) ? up : down));
	imageStore(line_into, at, vec4(d)); imageStore(shape_into, at, vec4(n * 0.5 + 0.5, 1.0));
}"""
const SHADE := """void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(k.size)))) return;
	vec2 pixel = vec2(float(at.x) + 0.5, k.size.y - float(at.y) - 0.5), uv0 = pixel / k.size;
	float depth = depth_at(uv0);
	if (depth <= 0.0) { put(at, 1.0); return; }
	vec3 p = view_at(uv0, depth);
	vec2 texel = 1.0 / k.size;
	vec3 right = view_at(uv0 + vec2(texel.x, 0.0)) - p, left = p - view_at(uv0 - vec2(texel.x, 0.0));
	vec3 up = view_at(uv0 + vec2(0.0, texel.y)) - p, down = p - view_at(uv0 - vec2(0.0, texel.y));
	vec3 n = normalize(cross(abs(right.z) < abs(left.z) ? right : left, abs(up.z) < abs(down.z) ? up : down));
	float reach = min(0.40 * k.lens.y * 0.5 * k.size.y / -p.z, k.size.y * 0.2);
	float fade = 1.0 - smoothstep(k.haze.x, k.haze.y, -p.z);
	if (reach < 1.0 || fade <= 0.0) { put(at, 1.0); return; }
	float spin = 6.2831853 * fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	float occlusion = 0.0, weights = 0.25;
	for (int i = 0; i < 16; i++) {
		float angle = float(i) * 2.39996323 + spin;
		vec2 uv = (floor((uv0 + vec2(cos(angle), sin(angle)) * ((float(i) + 0.5) / 16.0) * reach / k.size) * k.size) + 0.5) / k.size;
		vec3 v = view_at(uv) - p;
		float far = length(v), weight = pow(max(0.0, 1.0 - far / 0.40), 2.0);
		occlusion += max(dot(v, n) / max(far, 1e-4) - 0.15, 0.0) * weight;
		weights += weight;
	}
	put(at, mix(1.0, clamp(1.0 - 3.0 * occlusion / (weights * 0.85), 0.0, 1.0), fade));
}"""
const BLUR := """void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(k.size)))) return;
	vec2 uv0 = vec2(float(at.x) + 0.5, k.size.y - float(at.y) - 0.5) / k.size;
	float z = away(depth_at(uv0)), total = 0.0, weights = 0.0;
	for (int x = -2; x <= 2; x++) for (int y = -2; y <= 2; y++) {
		vec2 uv = uv0 + vec2(float(x), float(y)) / k.size;
		float weight = 1.0 - smoothstep(0.02, 0.06, abs(away(depth_at(uv)) - z) / z);
		total += textureLod(from, vec2(uv.x, 1.0 - uv.y), 0.0).x * weight;
		weights += weight;
	}
	put(at, total / max(weights, 1e-4));
}"""
## The solid picture: as light, and as values of the screen with the haze on it.
const SOLID := """layout(set = 0, binding = 0) uniform sampler2D picture;
layout(set = 0, binding = 1) uniform sampler2D depths;
layout(set = 0, binding = 2, rgba16f) uniform restrict writeonly image2D light_into;
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2D ink_into;
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(k.size)))) return;
	vec3 light = texelFetch(picture, at, 0).rgb;
	float d = floor_as_it_is(texelFetch(depths, at, 0).x, ((vec2(at) + 0.5) / k.size * 2.0 - 1.0) * vec2(1.0, -1.0) + k.mid, k.size, k.lens, k.clip, k.ground.xyz, k.ground.w), haze = d <= 0.0 || k.haze.y <= k.haze.x ? 0.0 : smoothstep(k.haze.x, k.haze.y, metres(d));
	vec3 ink = mix(finished(light), k.haze_ink, haze);
	imageStore(light_into, at, vec4(haze > 0.0 ? handed(ink) : light, 1.0));
	imageStore(ink_into, at, vec4(ink, 1.0));
}"""
const LAST := """layout(set = 0, binding = 0, rgba16f) uniform restrict image2D picture;
layout(set = 0, binding = 1) uniform sampler2D solid_light;
layout(set = 0, binding = 2) uniform sampler2D solid_ink;
layout(set = 0, binding = 3) uniform sampler2D shade;
layout(set = 0, binding = 4) uniform sampler2D line_depths;
layout(set = 0, binding = 5) uniform sampler2D shapes;
layout(set = 0, binding = 6) uniform GRID depths;
layout(set = 0, binding = 7, std430) restrict readonly buffer Halos { vec4 list[]; } halo;          // two rows each: middle and reach in pixels, metres away; light
ivec2 inside(vec2 p) { return clamp(ivec2(p), ivec2(0), ivec2(k.size) - 1); }
float depth_texel(vec2 p) { return metres(texelFetch(line_depths, inside(p), 0).x); }
// an empty pixel faces the camera
vec3 normal_texel(vec2 p) { vec4 n = texelFetch(shapes, inside(p), 0); return mix(vec3(0.0, 0.0, 1.0), n.xyz * 2.0 - 1.0, step(0.5, n.a)); }
float depth_at(vec2 at) { vec2 p = at - 0.5, f = fract(p), o = floor(p); return mix(mix(depth_texel(o), depth_texel(o + vec2(1, 0)), f.x), mix(depth_texel(o + vec2(0, 1)), depth_texel(o + 1.0), f.x), f.y); }
vec3 normal_at(vec2 at) { vec2 p = at - 0.5, f = fract(p), o = floor(p); return mix(mix(normal_texel(o), normal_texel(o + vec2(1, 0)), f.x), mix(normal_texel(o + vec2(0, 1)), normal_texel(o + 1.0), f.x), f.y); }
vec3 lined(vec3 color, vec2 at) {
	float wide = k.line_width * k.size.y / 1080.0;
	vec2 x = vec2(wide, 0.0), y = vec2(0.0, wide);
	float z = depth_at(at), zl = depth_at(at - x), zr = depth_at(at + x), zb = depth_at(at - y), zt = depth_at(at + y);
	float owner = 1.0 - step(min(min(zl, zr), min(zb, zt)) + max(0.002, z * 0.0015), z);
	float dtl = log2(1.0 + depth_at(at - x + y)), dtr = log2(1.0 + depth_at(at + x + y)), dbl = log2(1.0 + depth_at(at - x - y)), dbr = log2(1.0 + depth_at(at + x - y));
	float dl = log2(1.0 + zl), dr = log2(1.0 + zr), db = log2(1.0 + zb), dt = log2(1.0 + zt);
	float depth_edge = length(vec2(dtl + 2.0 * dl + dbl - dtr - 2.0 * dr - dbr, dtl + 2.0 * dt + dtr - dbl - 2.0 * db - dbr));
	vec3 nl = normal_at(at - x), nr = normal_at(at + x), nb = normal_at(at - y), nt = normal_at(at + y);
	vec3 ntl = normal_at(at - x + y), ntr = normal_at(at + x + y), nbl = normal_at(at - x - y), nbr = normal_at(at + x - y);
	vec3 across = ntl + 2.0 * nl + nbl - ntr - 2.0 * nr - nbr, up = ntl + 2.0 * nt + ntr - nbl - 2.0 * nb - nbr;
	float normal_edge = sqrt(dot(across, across) + dot(up, up));
	float edge = max(smoothstep(0.055, 0.16, depth_edge) * owner, smoothstep(0.7, 1.7, normal_edge) * k.crease);
	color = mix(color, k.line_ink, edge * k.line_amount * mix(0.42, 1.0, clamp(3.0 / max(z, 0.001), 0.0, 1.0)));
	return mix(vec3(dot(color, vec3(0.2126, 0.7152, 0.0722))), color, k.saturation);
}
// The soft disc of light around each thing that glows, always turned to the camera (src/object-glow.js: haloTexture): laid over the finished picture, on see-through things as well.
vec3 halos(ivec2 at) {
	vec3 sum = vec3(0.0); int samples = COUNT;
	for (int i = 0; i < int(k.halos); i++) {
		vec4 where = halo.list[i * 2]; float r = length((vec2(at) + 0.5 - where.xy) / where.z); if (r >= 1.0) continue;
		float seen = 0.0; for (int j = 0; j < samples; j++) { float d = texelFetch(depths, at, j).x; seen += d <= 0.0 || metres(d) >= where.w ? 1.0 : 0.0; }
		sum = min(sum + finished(halo.list[i * 2 + 1].rgb) * min(1.0, 0.7 * exp(-(r / 0.25) * (r / 0.25)) + 0.5 * pow(1.0 - r, 1.6)) * seen / float(samples), vec3(1.0));
	}
	return sum;
}
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(k.size)))) return;
	vec4 now = imageLoad(picture, at);
	vec3 solid = texelFetch(solid_light, at, 0).rgb, ink = texelFetch(solid_ink, at, 0).rgb;
	float a = clamp(now.a, 0.0, 1.0);
	if (a < 0.004) ink = min(ink + finished(max(now.rgb - solid, vec3(0.0))), vec3(1.0));          // light laid over it, or nothing
	else ink = mix(ink, finished(max((now.rgb - solid * (1.0 - a)) / a, vec3(0.0))), a);
	if (k.halos > 0.0) ink = min(ink + halos(at), vec3(1.0));
	if (k.dark > 0.0) ink *= mix(1.0, textureLod(shade, (vec2(at) + 0.5) / k.size, 0.0).x, k.dark);
	if (k.toon > 0.5) ink = clamp(lined(ink, vec2(at) + 0.5), 0.0, 1.0);
	imageStore(picture, at, vec4(k.own > 0.5 ? to_light(ink) : handed(ink), 1.0));
}"""

## What both steps share. The numbers may be changed at any time.
class Work extends RefCounted:
	var dark := 0.0                  # how much of the contact shade counts, 0..1
	var haze := Vector2.ZERO         # metres
	var haze_ink := Vector3.ZERO
	var exposure := 1.0
	var curve := 1.0
	var toon := false
	var own := false                 # nobody tones the picture after this
	var halos := []                  # what glows now: [middle in the world, metres across, light] (lights.gd place)
	var deck := false                # the pushed floor of stage_set.gd lies at y 0
	var line := {"ink": Vector3.ZERO, "amount": 1.0, "width": 0.5, "crease": 1.0, "saturation": 1.0}
	var ready := false               # the solid picture of this frame is kept
	var dark_size := Vector2i.ONE    # the pixels its dark is worked out in
	var shaped := false              # and its depth and shapes for the lines
	var rd: RenderingDevice
	var pipes := {}
	var shaders := {}
	var nearest: RID
	var smooth: RID
	var images := {}
	func _notification(what: int) -> void:
		if what != NOTIFICATION_PREDELETE or rd == null: return
		for r: RID in images.values().map(func(i: Array) -> RID: return i[0]) + shaders.values() + [nearest, smooth, disc_list]: if r.is_valid(): rd.free_rid(r)
	func made() -> bool:
		if pipes.size(): return true
		rd = RenderingServer.get_rendering_device(); if rd == null: return false
		var tone: String = (load("res://addons/godot_clay/stage/build/frame.gdshaderinc") as ShaderInclude).code; tone = tone.substr(tone.find("vec3 to_ink")); var nudge: String = (load("res://addons/godot_clay/stage/build/nudge.gdshaderinc") as ShaderInclude).code
		var one := "#define GRID sampler2D\n#define COUNT 1\n#define SIZE textureSize(depths, 0)\n"; var many := "#define GRID sampler2DMS\n#define COUNT min(textureSamples(depths), 8)\n#define SIZE textureSize(depths)\n"
		for step: Array in [["deep", one + nudge + DEEP], ["deep_many", many + nudge + DEEP], ["late", "#define LATE\n" + one + nudge + DEEP], ["late_many", "#define LATE\n" + many + nudge + DEEP], ["keep", one + KEEP], ["keep_many", many + KEEP], ["faded", one + FADED], ["faded_many", many + FADED], ["shade", FROM + SHADE], ["blur", FROM + BLUR], ["solid", tone + nudge + SOLID], ["last", one + tone + LAST], ["last_many", many + tone + LAST]]:
			var s := RDShaderSource.new(); s.source_compute = HEAD + step[1]; var spirv := rd.shader_compile_spirv_from_source(s)
			if spirv.compile_error_compute != "": push_error("%s: %s" % [step[0], spirv.compile_error_compute]); return false
			shaders[step[0]] = rd.shader_create_from_spirv(spirv); pipes[step[0]] = rd.compute_pipeline_create(shaders[step[0]])
		nearest = rd.sampler_create(RDSamplerState.new()); var l := RDSamplerState.new(); l.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; l.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; smooth = rd.sampler_create(l); return true
	func image(name: String, size: Vector2i, format: int) -> RID:
		if images.has(name) and images[name][1] == size: return images[name][0]
		if images.has(name): rd.free_rid(images[name][0])
		var f := RDTextureFormat.new(); f.width = size.x; f.height = size.y; f.format = format; f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
		images[name] = [rd.texture_create(f, RDTextureView.new()), size]; return images[name][0]
	func numbers(size: Vector2i, scene: RenderSceneData) -> PackedByteArray:
		var lens := scene.get_cam_projection(); var i: Vector3 = line.ink; var a := lens.z.z; var b := lens.w.z
		# near and far out of the matrix, be it OpenGL's (-1 near, 1 far) or already turned round for Godot's depth (1 near, 0 far)
		var eye := scene.get_cam_transform(); var up := eye.basis.transposed() * Vector3.UP; var near := b / (a - 1.0) if a < -0.5 else b / (1.0 + a); var end := b / (a + 1.0) if a < -0.5 else b / a
		return PackedFloat32Array([size.x, size.y, haze.x, haze.y, absf(lens.x.x), absf(lens.y.y), near, end, haze_ink.x, haze_ink.y, haze_ink.z, exposure, i.x, i.y, i.z, line.amount, curve, dark, line.width, line.crease, line.saturation, 1.0 if toon else 0.0, float(discs), 1.0 if own else 0.0, up.x, up.y, up.z, eye.origin.y if deck else 0.0, lens.z.x, lens.z.y * signf(lens.y.y), 0.0, 0.0]).to_byte_array()          # the last: how far aside the lens looks
	var discs := 0
	var disc_list: RID
	## The halos of this frame as this camera sees them.
	func shine(size: Vector2i, scene: RenderSceneData) -> void:
		var lens := scene.get_cam_projection(); var eye := scene.get_cam_transform().affine_inverse(); var rows := PackedFloat32Array(); discs = 0
		for h: Array in halos:
			var p: Vector3 = eye * (h[0] as Vector3); var z := -p.z; if z <= 0.05 or discs >= MOST: continue
			var x := absf(lens.x.x) * size.x * 0.5 / z; var y := absf(lens.y.y) * size.y * 0.5 / z; var c: Vector3 = h[2]; rows.append_array([size.x * 0.5 * (1.0 - lens.z.x) + p.x * x, size.y * 0.5 * (1.0 + lens.z.y * signf(lens.y.y)) - p.y * y, maxf(h[1] * 0.5 * y, 1e-3), z, c.x, c.y, c.z, 0.0]); discs += 1
		if not disc_list.is_valid(): disc_list = rd.storage_buffer_create(MOST * 32)
		if discs > 0: var bytes := rows.to_byte_array(); rd.buffer_update(disc_list, 0, bytes.size(), bytes)
	func buffer(at: int, r: RID) -> RDUniform: var u := RDUniform.new(); u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER; u.binding = at; u.add_id(r); return u
	func run(name: String, size: Vector2i, scene: RenderSceneData, uses: Array) -> void:
		var set_of := UniformSetCacheRD.get_cache(shaders[name], 0, uses); var n := numbers(size, scene); var list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list, pipes[name]); rd.compute_list_bind_uniform_set(list, set_of, 0); rd.compute_list_set_push_constant(list, n, n.size()); rd.compute_list_dispatch(list, (size.x + 7) / 8, (size.y + 7) / 8, 1); rd.compute_list_end()
	func reads(at: int, r: RID, by: RID) -> RDUniform: var u := RDUniform.new(); u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE; u.binding = at; u.add_id(by); u.add_id(r); return u
	func writes(at: int, r: RID) -> RDUniform: var u := RDUniform.new(); u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE; u.binding = at; u.add_id(r); return u

class Before extends CompositorEffect:
	var work: Work
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT; access_resolved_color = true; access_resolved_depth = true
	func _render_callback(_type: int, data: RenderData) -> void:
		var b := data.get_render_scene_buffers() as RenderSceneBuffersRD; var scene := data.get_render_scene_data(); work.ready = false; work.shaped = false
		if b == null or scene == null or b.get_internal_size().x == 0 or not work.made(): return
		var full := b.get_internal_size(); var depth := b.get_depth_layer(0); var w := work; var half16 := RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
		w.run("solid", full, scene, [w.reads(0, b.get_color_layer(0), w.nearest), w.reads(1, depth, w.nearest), w.writes(2, w.image("light", full, half16)), w.writes(3, w.image("ink", full, half16))]); w.ready = true
		if w.dark <= 0.0 and not w.toon: return
		var one := RenderingDevice.DATA_FORMAT_R32_SFLOAT; var many := b.get_msaa_3d() != RenderingServer.VIEWPORT_MSAA_DISABLED; var from := b.get_depth_layer(0, many); var shapes := "normal_roughness_msaa" if many else "normal_roughness"
		if w.toon:
			if not b.has_texture("forward_clustered", shapes): return
			w.run("keep_many" if many else "keep", full, scene, [w.reads(0, from, w.nearest), w.reads(1, b.get_texture("forward_clustered", shapes), w.nearest), w.writes(2, w.image("depth", full, one)), w.writes(3, w.image("line", full, one)), w.writes(4, w.image("shape", full, half16))]); w.shaped = true; return
		var k := 0.5 if full.x > WIDE else 1.0; var size := Vector2i(maxi(1, floori(full.x * k + 0.5)), maxi(1, floori(full.y * k + 0.5))); var small := w.image("small", size, one); w.dark_size = size
		w.run("deep_many" if many else "deep", size, scene, [w.reads(0, from, w.nearest), w.writes(1, small)])

class After extends CompositorEffect:
	var work: Work
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT; access_resolved_color = true; access_resolved_depth = true
	func _render_callback(_type: int, data: RenderData) -> void:
		var b := data.get_render_scene_buffers() as RenderSceneBuffersRD; var scene := data.get_render_scene_data(); if b == null or scene == null or not work.ready: return
		var full := b.get_internal_size(); var w := work; var ink: RID = w.images.ink[0]; var line := ink; var shape := ink
		if w.toon and w.shaped:
			var many := b.get_msaa_3d() != RenderingServer.VIEWPORT_MSAA_DISABLED; line = w.images.line[0]; shape = w.images.shape[0]
			w.run("faded_many" if many else "faded", full, scene, [w.reads(0, b.get_depth_layer(0, many), w.nearest), w.reads(1, w.images.depth[0], w.nearest), w.writes(2, line), w.writes(3, shape)])
		if w.dark > 0.0 and w.images.has("small"):
			var one := RenderingDevice.DATA_FORMAT_R32_SFLOAT; var many := b.get_msaa_3d() != RenderingServer.VIEWPORT_MSAA_DISABLED; var size := w.dark_size; var near := w.image("near", size, one); var raw := w.image("raw", size, one)
			w.run("late_many" if many else "late", size, scene, [w.reads(0, b.get_depth_layer(0, many), w.nearest), w.writes(1, near), w.reads(2, w.images.small[0], w.nearest)])
			w.run("shade", size, scene, [w.reads(0, near, w.nearest), w.reads(1, near, w.nearest), w.writes(2, raw)])
			w.run("blur", size, scene, [w.reads(0, raw, w.nearest), w.reads(1, near, w.nearest), w.writes(2, w.image("shade", size, one))])
		var each := b.get_msaa_3d() != RenderingServer.VIEWPORT_MSAA_DISABLED and not w.toon; w.shine(full, scene)          # under the lines see-through things have left their depth: there the solid things' alone
		w.run("last_many" if each else "last", full, scene, [w.reads(6, w.images.depth[0] if w.toon and w.shaped else b.get_depth_layer(0, each), w.nearest), w.buffer(7, w.disc_list), w.writes(0, b.get_color_layer(0)), w.reads(1, w.images.light[0], w.nearest), w.reads(2, ink, w.nearest), w.reads(3, w.images.shade[0] if w.dark > 0.0 and w.images.has("shade") else ink, w.smooth), w.reads(4, line, w.nearest), w.reads(5, shape, w.nearest)])

## Both steps on a WorldEnvironment; gives back what they share.
static func put(world: WorldEnvironment) -> Work:
	var w := Work.new(); var before := Before.new(); var after := After.new(); before.work = w; after.work = w; world.compositor = Compositor.new(); world.compositor.compositor_effects = [before, after] as Array[CompositorEffect]; return w
## The lines need the shapes' normals, which are otherwise not kept.
static func lines(world: WorldEnvironment, w: Work, look: Dictionary) -> void:
	w.toon = true; w.line = look; w.dark = 0.0; for e: CompositorEffect in world.compositor.compositor_effects: e.needs_normal_roughness = true
