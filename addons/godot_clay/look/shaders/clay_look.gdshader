// addons/godot_clay/look/shaders/clay_look.gdshader — one surface for every CozyClay material preset.
//
// Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
//   src/material-look.js   VERTEX_BODY (the pattern's frame and grain axis), FRAGMENT_HEAD / COLOR / ROUGHNESS / NORMAL
//                          (triplanar lookup, Mikkelsen surface gradient bump, mask colour), reflectWhenBare (the room)
//   src/room.jsx           the hemisphere light of the rig (three's HemisphereLight has no Godot node: it is added here)
//   src/stage-sky.jsx      the linear fog that fades everything into the sky colour (three's Fog: a smoothstep)
// and three.js r187 MeshStandardMaterial / MeshPhysicalMaterial as far as those presets use it (MIT, three.js
// authors; lights_physical_pars_fragment.glsl.js): the direct light model in light() (Lambert under the specular
// Fresnel, GGX with multiscattering compensation, clearcoat, Charlie sheen), the indirect split by the DFG table,
// image based light from the room, transmission through a thickness.
// License: AGPL-3.0-or-later (godot_clay).
//
// The text is the same for every preset, only uniforms differ. clay_look.gd makes the variants by putting defines on
// the marked line: CLAY_DOUBLE_SIDED, CLAY_GLASS (reads the screen behind), CLAY_UNSHADED (flat part colours), and for things of a stage (stage/build)
// CLAY_FADED (see-through as a whole), CLAY_CUTOUT (a picture's own see-through parts cut away, its edge soft), CLAY_MASK (the same with a hard edge, a solid
// surface like any other), CLAY_SOLID_GLASS (glass that counts as a solid thing in the soft dark), CLAY_PULLED (its faces win over others in the same plane), CLAY_FILE (what a model file's own material holds), CLAY_MOTTLE (stains and grain), CLAY_BANDS (the "toon" finish of stage/build/finish.gd).
shader_type spatial;
// CLAY_VARIANT
#ifdef CLAY_UNSHADED
render_mode unshaded, fog_disabled;
#else
#ifdef CLAY_DOUBLE_SIDED
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;
#else
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;
#endif
#endif

#ifdef CLAY_FADED
render_mode depth_draw_never;
uniform float opacity = 1.0;
#endif
#if defined(CLAY_CUTOUT) && ! defined(CLAY_FADED) && defined(CLAY_BANDS)
render_mode depth_draw_never;           // the lines of the "toon" finish must find faded things alone there (stage/build/picture_pass.gd)
#elif defined(CLAY_CUTOUT) && ! defined(CLAY_FADED)
render_mode depth_draw_always;          // hides what is behind it; a second body with CLAY_MASK casts its shadow (stage/build/thing_nodes.gd)
#define CLAY_MARKED                     // its depth ends in ten bits that say so: the soft dark leaves it out (stage/build/picture_pass.gd)
#elif defined(CLAY_SOLID_GLASS) && ! defined(CLAY_FADED) && ! defined(CLAY_BANDS)
render_mode depth_draw_always;
#endif
#if defined(CLAY_CUTOUT) || defined(CLAY_MASK)
uniform float alpha_cut = 0.15;
#endif
#ifdef CLAY_PULLED
#include "res://addons/godot_clay/stage/build/nudge.gdshaderinc"
uniform float pull = 0.0;               // steps toward the camera
uniform vec3 pull_up = vec3(1.0);       // for the faces that look along an axis,
uniform vec3 pull_down = vec3(1.0);     // or against it; all three 1: for every face
#endif
#ifdef CLAY_BANDS
#include "res://addons/godot_clay/stage/build/bands.gdshaderinc"
varying vec3 v_here;
varying vec3 v_lit_normal;
#endif
#if defined(CLAY_FADED) || defined(CLAY_CUTOUT) || defined(CLAY_GLASS)
#define CLAY_LATE
global uniform vec2 clay_late_range;    // the haze for what is drawn after the frame pass of a stage (stage/build/frame.gdshader)
#endif
#ifdef CLAY_FILE
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_depth = 0.0;       // 0: no map
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_shift = vec3(0.0);
uniform float own_alpha = 1.0;
#endif
#ifdef CLAY_MOTTLE
// stains of a second colour and a fine grain, laid through the body in metres of its own frame: ours, not one of CozyClay's presets
uniform vec3 mottle_color : source_color = vec3(0.5);
uniform vec3 mottle = vec3(0.0);        // how much of it, how large a stain is (m), how strong the grain
uniform vec3 mottle_from = vec3(0.0);   // no two things alike
varying vec3 v_mottle;
#endif
uniform vec3 base_color : source_color = vec3(0.76, 0.78, 0.78);
uniform float roughness : hint_range(0.0, 1.0) = 0.82;
uniform float metalness : hint_range(0.0, 1.0) = 0.0;
uniform bool use_vertex_color = false;
uniform bool use_albedo_map = false;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 emissive : source_color = vec3(0.0);
uniform float emissive_intensity = 0.0;
// the pattern (material-look.js addPattern): lookAmount = contrast, bump depth (m), roughness variation, mask strength
uniform bool has_pattern = false;
uniform sampler2D look_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float look_tile = 1.0;
uniform vec3 look_extent = vec3(1.0);
uniform float look_grain = 0.0;
uniform vec4 look_amount = vec4(0.0);
uniform vec3 look_mask : source_color = vec3(0.0);
// reflection strength on a stage with no environment of its own (the preset's `env`), and the physical extras
uniform float env_intensity = 0.0;
uniform float clearcoat = 0.0;
uniform float clearcoat_roughness = 0.0;
uniform float thickness = 0.0;
uniform float ior = 1.5;
uniform float transmission = 1.0;       // CLAY_GLASS: the part of the light under the surface that comes from behind
uniform vec3 sheen_color : source_color = vec3(1.0);   // three: the colour lerped a quarter toward white
uniform float sheen = 0.0;
uniform float sheen_roughness = 1.0;

// set by ClayLook.apply_stage (zero / off until then)
global uniform vec3 clay_ambient;       // the flat ambient light, linear colour x intensity
global uniform vec3 clay_hemi_sky;      // the hemisphere light, linear colour x intensity
global uniform vec3 clay_hemi_ground;
global uniform vec3 clay_fog_color;     // linear
global uniform vec2 clay_fog_range;     // near, far in metres from the camera; far <= near: no fog
global uniform float clay_room_on;      // 1 while the stage has no environment light: reflective presets take the room
global uniform sampler2D clay_room : filter_linear, repeat_disable;   // RoomEnvironment prefiltered: levels of roughness stacked
global uniform sampler2D clay_dfg : filter_linear, repeat_disable;    // the DFG table of three: x roughness, y n.v -> scale, bias

#ifdef CLAY_GLASS
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
#endif

const float ROOM_LEVELS = 9.0;
const float ROOM_ROWS = 64.0;

varying vec3 v_look_pos;
varying vec3 v_look_normal;

#ifndef CLAY_UNSHADED
void vertex() {
#ifdef CLAY_BANDS
	v_here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#endif
#ifdef CLAY_PULLED
	if (!IN_SHADOW_PASS) {
		POSITION = nudged(PROJECTION_MATRIX, VIEWPORT_SIZE, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(MODELVIEW_NORMAL_MATRIX * NORMAL), pull * (all(equal(pull_up, vec3(1.0))) || any(greaterThan(NORMAL * pull_up, vec3(0.99))) || any(greaterThan(-NORMAL * pull_down, vec3(0.99))) ? 1.0 : 0.0));
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
#endif
#ifdef CLAY_MOTTLE
	v_mottle = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)) + mottle_from;
#endif
	if (has_pattern) {
		// look_grain: 0 the part's own y, 1 its longest side, 2 its most upright side (a slab's thickness never
		// counts). A downward axis is flipped so a thatch course's lower edge stays at the bottom.
		mat3 frame = mat3(MODEL_MATRIX);
		vec3 size = max(vec3(length(frame[0]), length(frame[1]), length(frame[2])), vec3(1e-6));
		vec3 ext = look_extent * size;
		vec3 up = vec3(frame[0].y, frame[1].y, frame[2].y) / size;
		int axis = 1;
		if (look_grain > 1.5) {
			vec3 score = abs(up);
			float thin = min(ext.x, min(ext.y, ext.z));
			float mid = ext.x + ext.y + ext.z - thin - max(ext.x, max(ext.y, ext.z));
			if (thin < 0.35 * mid) {
				score -= 2.0 * vec3(equal(ext, vec3(thin)));
			}
			axis = score.x >= score.y && score.x >= score.z ? 0 : (score.y >= score.z ? 1 : 2);
		} else if (look_grain > 0.5) {
			axis = ext.x >= ext.y && ext.x >= ext.z ? 0 : (ext.y >= ext.z ? 1 : 2);
		}
		vec3 p = VERTEX * size / look_tile;
		vec3 n = NORMAL / size;
		if (axis == 0) {
			p = p.yxz;
			n = n.yxz;
		} else if (axis == 2) {
			p = p.xzy;
			n = n.xzy;
		}
		if (look_grain > 1.5 && up[axis] < 0.0) {
			p.y = -p.y;
			n.y = -n.y;
		}
		v_look_pos = p;
		v_look_normal = n;
	}
}

#ifdef CLAY_MOTTLE
float mottle_hash(ivec3 p) {
	uvec3 q = uvec3(p) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint h = (q.x ^ q.y ^ q.z) * 1597334673u;
	return float(h >> 8u) / 16777215.0;
}
float mottle_noise(vec3 p) {
	ivec3 i = ivec3(floor(p));
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	vec4 a = vec4(mottle_hash(i), mottle_hash(i + ivec3(1, 0, 0)), mottle_hash(i + ivec3(0, 1, 0)), mottle_hash(i + ivec3(1, 1, 0)));
	vec4 b = vec4(mottle_hash(i + ivec3(0, 0, 1)), mottle_hash(i + ivec3(1, 0, 1)), mottle_hash(i + ivec3(0, 1, 1)), mottle_hash(i + ivec3(1, 1, 1)));
	a = mix(a, b, t.z);
	return mix(mix(a.x, a.y, t.x), mix(a.z, a.w, t.x), t.y);
}
#endif

vec4 look_triplanar(vec3 q, vec3 w) {
	return texture(look_map, q.zy) * w.x + texture(look_map, q.xz) * w.y + texture(look_map, q.xy) * w.z;
}

// Mikkelsen's surface gradient with unnormalized screen derivatives: look_amount.y is a real depth in metres.
vec3 look_perturb(vec3 pos, vec3 n, vec2 dh, float face) {
	vec3 sx = dFdx(pos), sy = dFdy(pos);
	vec3 r1 = cross(sy, n), r2 = cross(n, sx);
	float det = dot(sx, r1) * face;
	if (abs(det) < 1e-14) {
		return n;
	}
	return normalize(abs(det) * n - sign(det) * (dh.x * r1 + dh.y * r2));
}

vec3 room_level(vec3 dir, float level) {
	// rows of a level run from straight down (0) to straight up; columns as three samples an equirectangular map
	float u = atan(dir.z, dir.x) / TAU + 0.5;
	float v = clamp(asin(clamp(dir.y, -1.0, 1.0)) / PI + 0.5, 0.5 / ROOM_ROWS, 1.0 - 0.5 / ROOM_ROWS);
	return texture(clay_room, vec2(u, (level + v) / ROOM_LEVELS)).rgb;
}

vec3 room_radiance(vec3 dir, float rough) {
	float at = clamp(rough, 0.0, 1.0) * (ROOM_LEVELS - 1.0);
	float lo = floor(at);
	return mix(room_level(dir, lo), room_level(dir, min(lo + 1.0, ROOM_LEVELS - 1.0)), at - lo);
}

// what the specular lobe returns of a white furnace, single and multiple scattering (three: computeMultiscattering)
void multiscatter(vec2 fab, vec3 f0, out vec3 single, out vec3 multi) {
	vec3 fss_ess = f0 * fab.x + fab.y;
	float ems = 1.0 - (fab.x + fab.y);
	vec3 f_avg = f0 + (1.0 - f0) * 0.047619;
	single = fss_ess;
	multi = fss_ess * f_avg / (1.0 - ems * f_avg) * ems;
}

// three: the curve fit of the Charlie sheen BRDF integrated over the hemisphere (IBLSheenBRDF)
float sheen_albedo(float n_dot_v, float r) {
	float r_inv = 1.0 / (r + 0.1);
	float a = -1.9362 + 1.0678 * r + 0.4573 * r * r - 0.8469 * r_inv;
	float b = -0.6014 + 0.5538 * r - 0.4670 * r * r - 0.1255 * r_inv;
	return clamp(exp(a * n_dot_v + b), 0.0, 1.0);
}

float d_ggx(float alpha, float nh) {
	float a2 = alpha * alpha;
	float denom = nh * nh * (a2 - 1.0) + 1.0;
	return a2 / (PI * denom * denom);
}

float v_ggx(float alpha, float nl, float nv) {
	float a2 = alpha * alpha;
	return 0.5 / max(nl * sqrt(a2 + (1.0 - a2) * nv * nv) + nv * sqrt(a2 + (1.0 - a2) * nl * nl), 1e-6);
}

float schlick(float vh) {
	return exp2((-5.55473 * vh - 6.98316) * vh);
}

// One light, the way three r187 adds it (RE_Direct_Physical). ATTENUATION carries the shadow; LIGHT_COLOR is
// the colour x intensity of three (the stage sets Godot's energy to intensity / pi, Godot hands it back times pi).
void light() {
#ifdef CLAY_BANDS
	vec3 n = normalize(v_lit_normal);
#else
	vec3 n = NORMAL;
#endif
	float nl = clamp(dot(n, LIGHT), 0.0, 1.0);
	float nv = clamp(dot(n, VIEW), 0.0, 1.0);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float vh = clamp(dot(VIEW, h), 0.0, 1.0);
#ifdef CLAY_BANDS
	float band;
	vec3 lit = band_light(LIGHT_COLOR, ATTENUATION, SPECULAR_AMOUNT, nl, v_here, false, band);
	vec3 irradiance = band * lit;
#else
	vec3 lit = ATTENUATION * LIGHT_COLOR;
	vec3 irradiance = nl * lit;
#endif
	float rough = clamp(ROUGHNESS, 0.045, 1.0);
	vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
	vec3 sheen_light = vec3(0.0);
	if (sheen > 0.0) {
		vec3 sc = sheen_color * sheen;
		float sr = clamp(sheen_roughness, 0.0001, 1.0);
		float inv_alpha = 1.0 / (sr * sr);
		float d_charlie = (2.0 + inv_alpha) * pow(max(1.0 - nh * nh, 0.0078125), inv_alpha * 0.5) / (2.0 * PI);
		float v_neubelt = clamp(1.0 / (4.0 * (nl + nv - nl * nv)), 0.0, 1.0);
		sheen_light = irradiance * sc * (d_charlie * v_neubelt);
		irradiance *= 1.0 - max(sc.r, max(sc.g, sc.b)) * max(sheen_albedo(nv, sr), sheen_albedo(nl, sr));
	}
	// GGX, with the energy a single scattering lobe loses put back, tinted by F0
	vec2 fab = texture(clay_dfg, vec2(rough, nv)).rg;
	vec3 compensation = 1.0 + f0 * (1.0 / (fab.x + fab.y) - 1.0);
	vec3 f = f0 + (1.0 - f0) * schlick(vh);
	vec3 specular = irradiance * f * (v_ggx(rough * rough, nl, nv) * d_ggx(rough * rough, nh)) * compensation;
	// light the specular interface reflects is not available to the diffuse layer
	vec3 diffuse = irradiance / PI * (1.0 - f);
#ifdef CLAY_BANDS
	specular = vec3(0.0);
	diffuse = irradiance / PI;
	if (int(round(SPECULAR_AMOUNT * 0.5)) == 2) { nl = 0.0; }        // a light from nowhere shines on no coat
#endif
	float under_coat = 1.0;
	vec3 coat = vec3(0.0);
	if (clearcoat > 0.0) {
		float cr = clamp(clearcoat_roughness, 0.0525, 1.0);
		under_coat = 1.0 - clearcoat * (0.04 + 0.96 * schlick(nv));
		coat = nl * lit * (0.04 + 0.96 * schlick(vh)) * (v_ggx(cr * cr, nl, nv) * d_ggx(cr * cr, nh)) * clearcoat;
	}
	DIFFUSE_LIGHT += diffuse * under_coat;
	SPECULAR_LIGHT += (specular + sheen_light) * under_coat + coat;
}

void fragment() {
	vec3 albedo = base_color;
	if (use_vertex_color) {
		albedo *= COLOR.rgb;
	}
	vec2 uv = UV;
	float metal = metalness;
	vec3 emitted = emissive * emissive_intensity;
	float see = 1.0;
#ifdef CLAY_FILE
	uv = UV * uv_scale.xy + uv_shift.xy;
	see = own_alpha;
#endif
	if (use_albedo_map) {
		vec4 picture = texture(albedo_map, uv);
		albedo *= picture.rgb;
		see *= picture.a;
	}
#ifdef CLAY_MOTTLE
	vec3 stain = v_mottle / max(mottle.y, 0.01);
	float much = mottle_noise(stain) * 0.55 + mottle_noise(stain * 2.3 + 7.1) * 0.3 + mottle_noise(stain * 5.1 + 3.7) * 0.15;
	albedo = mix(albedo, mottle_color, mottle.x * smoothstep(0.36, 0.66, much));
	// the grain fades before it is finer than a pixel, or it would flicker
	float fine = 1.0 - smoothstep(0.3, 1.0, length(fwidth(v_mottle)) * 90.0);
	albedo *= 1.0 + mottle.z * fine * (mottle_noise(v_mottle * 90.0) - 0.5);
#endif
	float rough = roughness;
	vec3 n = normalize(NORMAL);
#ifdef CLAY_BANDS
	vec3 n_shape = n;
	metal = 0.0;
#endif
#ifdef CLAY_FILE
	rough *= texture(rough_map, uv).g;
	metal *= texture(metal_map, uv).b;
	emitted *= texture(emissive_map, uv).rgb;
	if (normal_depth != 0.0) {
		vec3 t = texture(normal_map, uv).rgb * 2.0 - 1.0;
		t.xy *= normal_depth;
		n = normalize(TANGENT * t.x + BINORMAL * t.y + n * t.z);
		NORMAL = n;
	}
#endif
	if (has_pattern) {
		vec3 w = pow(abs(normalize(v_look_normal)), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec4 tex = look_triplanar(v_look_pos, w);
		vec2 dh = look_amount.y * (vec2(look_triplanar(v_look_pos + dFdx(v_look_pos), w).g, look_triplanar(v_look_pos + dFdy(v_look_pos), w).g) - tex.g);
		albedo *= max(0.0, 1.0 + (tex.r - 0.5) * 2.0 * look_amount.x);
		albedo = mix(albedo, look_mask, tex.a * look_amount.w);
		rough = clamp(rough + (tex.b - 0.5) * 2.0 * look_amount.z, 0.03, 1.0);
		n = look_perturb(VERTEX, n, dh, FRONT_FACING ? 1.0 : -1.0);
		NORMAL = n;
	}
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 view = normalize(-VERTEX);
	float n_dot_v = clamp(dot(n, view), 0.0, 1.0);
	float rough_m = clamp(rough, 0.045, 1.0);
	vec2 fab = texture(clay_dfg, vec2(rough_m, n_dot_v)).rg;
	vec3 single_d, multi_d, single_m, multi_m;
	multiscatter(fab, vec3(0.04), single_d, multi_d);
	multiscatter(fab, albedo, single_m, multi_m);
	vec3 single = mix(single_d, single_m, metal);
	vec3 multi = mix(multi_d, multi_m, metal);
	float fill = 1.0;
#ifdef CLAY_BANDS
	single_d = multi_d = single = multi = vec3(0.0);
	fill = BAND_FILL;
#endif
	// energy the specular lobe reflects is not available to the diffuse layer
	vec3 diffuse = albedo * (1.0 - metal) * (1.0 - single_d - multi_d);
	float sheen_keep = 1.0;
	vec3 sheen_soft = vec3(0.0);
	if (sheen > 0.0) {
		vec3 sc = sheen_color * sheen;
		float sa = sheen_albedo(n_dot_v, clamp(sheen_roughness, 0.0001, 1.0));
		sheen_keep = 1.0 - max(sc.r, max(sc.g, sc.b)) * sa;
		sheen_soft = sc * sa;
	}
	vec3 glow = vec3(0.0);
#ifdef CLAY_GLASS
	float kept = 1.0 - transmission;
#else
	float kept = 1.0;
#endif
	// the ambient and hemisphere light of the rig: irradiance x albedo / pi (three: RE_IndirectDiffuse_Physical)
#ifdef CLAY_BANDS
	vec3 soft_light = clay_ambient + mix(clay_hemi_ground, clay_hemi_sky, band_three(n_world.y));
	vec3 around = band_around(n_world);
	glow += kept * around * (diffuse * sheen_keep * fill + sheen_soft);
#else
	vec3 soft_light = clay_ambient + mix(clay_hemi_ground, clay_hemi_sky, 0.5 * n_world.y + 0.5);
#endif
	glow += kept * soft_light * (diffuse * sheen_keep * fill + sheen_soft) / PI;

	// a neutral room to reflect while the stage has no environment (three: material.envMap = RoomEnvironment)
	vec3 coat_glow = vec3(0.0);
	float room = env_intensity * clay_room_on;
	if (room > 0.0) {
		vec3 reflect_dir = normalize(mix(reflect(-view, n), n, rough_m * rough_m * rough_m * rough_m));
		vec3 radiance = room_radiance(normalize((INV_VIEW_MATRIX * vec4(reflect_dir, 0.0)).xyz), rough_m) * room;
		vec3 irradiance = room_radiance(n_world, 1.0) * room;   // cosine weighted (three: iblIrradiance / pi)
#ifdef CLAY_BANDS
		vec3 heading = n_world - vec3(0.0, n_world.y, 0.0);
		irradiance = room * mix(mix(room_radiance(vec3(0.0, -1.0, 0.0), 1.0), room_radiance(heading / max(length(heading), 0.001), 1.0), smoothstep(-0.52, -0.48, n_world.y)), room_radiance(vec3(0.0, 1.0, 0.0), 1.0), smoothstep(0.48, 0.52, n_world.y));
#endif
		vec3 ibl = radiance * single + multi * irradiance;
		ibl += kept * diffuse * irradiance * fill;
		glow += ibl * sheen_keep + irradiance * sheen_soft;
		if (clearcoat > 0.0) {
			float cr = clamp(clearcoat_roughness, 0.0525, 1.0);
			vec2 fab_cc = texture(clay_dfg, vec2(cr, n_dot_v)).rg;
			vec3 cc_dir = normalize((INV_VIEW_MATRIX * vec4(normalize(mix(reflect(-view, n), n, cr * cr * cr * cr)), 0.0)).xyz);
			coat_glow = room_radiance(cc_dir, cr) * room * (0.04 * fab_cc.x + fab_cc.y) * clearcoat;
		}
	}

#ifdef CLAY_GLASS
	// what is behind, bent through the thickness, takes the place of the diffuse light
	// (getIBLVolumeRefraction of three; the frame behind is Godot's screen texture, blurrier with roughness)
	mat3 frame = mat3(MODEL_MATRIX);
	vec3 scale = vec3(length(frame[0]), length(frame[1]), length(frame[2]));
	vec3 ray = refract(-view, n, 1.0 / ior);
	vec3 ray_world = (INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz;
	vec3 exit_view = VERTEX + ray * thickness * length(ray_world * scale);
	vec4 clip = PROJECTION_MATRIX * vec4(exit_view, 1.0);
	vec2 screen_uv = clamp(clip.xy / clip.w * 0.5 + 0.5, vec2(0.001), vec2(0.999));
	float lod = log2(VIEWPORT_SIZE.x) * rough_m * clamp(ior * 2.0 - 2.0, 0.0, 1.0);
	vec3 behind = textureLod(screen_texture, screen_uv, lod).rgb;
	glow += transmission * (1.0 - (0.04 * fab.x + fab.y)) * behind * albedo;
	albedo *= kept;
#endif

	// three: what lies under a clearcoat is dimmed by the Fresnel term of the coat
	glow = glow * (1.0 - clearcoat * (0.04 + 0.96 * schlick(n_dot_v))) + coat_glow;
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
	EMISSION = glow + emitted;
#ifdef CLAY_BANDS
	// the outline is drawn from the shape alone; the floor alone takes none and says so with roughness 0 (stage/build/picture_pass.gd)
	v_lit_normal = n;
	NORMAL = n_shape;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
#endif
#ifdef CLAY_MASK
	if (see < alpha_cut) {
		discard;
	}
	see = 1.0;
#endif
#ifdef CLAY_CUTOUT
	// three: alphaTest with alphaToCoverage, an edge one pixel wide at the cut
	see = smoothstep(alpha_cut, alpha_cut + max(fwidth(see), 1e-4), see);
	if (see <= 0.0) {
		discard;
	}
	ALPHA = see;
#endif
#ifdef CLAY_MARKED
	DEPTH = uintBitsToFloat((floatBitsToUint(FRAGCOORD.z) & 0xFFFFFC00u) | 0x2A5u);
#endif
#ifdef CLAY_FADED
	ALPHA = opacity * see;
#endif
	vec2 haze = clay_fog_range;
#ifdef CLAY_LATE
	haze = clay_late_range.y > clay_late_range.x ? clay_late_range : haze;
#endif
	if (haze.y > haze.x) {
		FOG = vec4(clay_fog_color, smoothstep(haze.x, haze.y, -VERTEX.z));
	} else {
		FOG = vec4(0.0);
	}
}
#else
void fragment() {
	// part colours, flat: the palette colour exactly, no light, no fog, no tone mapping
	ALBEDO = use_vertex_color ? COLOR.rgb * base_color : base_color;
}
#endif
