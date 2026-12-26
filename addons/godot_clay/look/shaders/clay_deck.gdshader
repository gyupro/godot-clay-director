// addons/godot_clay/look/shaders/clay_deck.gdshader — the stage floor: a lit deck with the measuring grid drawn in it.
//
// Ported from CozyClay 3.2.2 (AGPL-3.0-or-later):
//   src/room.jsx   makeDeckMaterial (FLOOR / FLOOR_LIGHT, FLOOR_LIGHT_GLOW, GRID_INK, gridLines: metre lines and
//                  heavier ten metre lines about one pixel wide at any distance, fading out before they alias)
// plus the rig's hemisphere light and the stage fog, as in clay_look.gdshader. three's MeshLambertMaterial has no
// specular, hence specular_disabled. License: AGPL-3.0-or-later (godot_clay).
// CLAY_PULLED: a face in the floor's plane wins over it (stage/build).
// CLAY_BANDS: the "toon" finish. The floor takes its hard shadows, keeps a lamp's own slope, and gets no outline.
shader_type spatial;
// CLAY_VARIANT
render_mode diffuse_lambert, specular_disabled, cull_back;
#ifdef CLAY_PULLED
#include "res://addons/godot_clay/stage/build/nudge.gdshaderinc"
#endif
#ifdef CLAY_BANDS
#include "res://addons/godot_clay/stage/build/bands.gdshaderinc"
varying vec3 v_here;
#endif

uniform vec3 deck_color : source_color = vec3(1.0);
uniform vec3 deck_emissive : source_color = vec3(1.0);
uniform float deck_glow = 0.2;
uniform vec2 grid_ink = vec2(0.38, 0.5);   // how far a minor / a major line darkens the lit deck
uniform float mirror = 0.5;                // "specular_disabled" leaves the sky's reflection in; 0 on a stage of stage/build
uniform float tile_m = 10.0;               // metres between the heavy lines; minor lines every metre

global uniform vec3 clay_ambient;
global uniform vec3 clay_hemi_sky;
global uniform vec3 clay_hemi_ground;
global uniform vec3 clay_fog_color;
global uniform vec2 clay_fog_range;

varying vec2 v_grid_xz;

void vertex() {
	v_grid_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
#ifdef CLAY_PULLED
	if (!IN_SHADOW_PASS) {
		POSITION = nudged(PROJECTION_MATRIX, VIEWPORT_SIZE, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), -1.0);      // NORMAL is packed: 250 m out it would be 4 mm off
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
#endif
#ifdef CLAY_BANDS
	v_here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#endif
}

// 0..1 coverage of the lines every `spacing` metres, `width` px wide.
float grid_lines(float spacing, float width) {
	vec2 cell = v_grid_xz / spacing;
	vec2 per_px = fwidth(cell);
	vec2 dist = abs(fract(cell - 0.5) - 0.5) / max(per_px, vec2(1e-5));
	float line = 1.0 - clamp(min(dist.x, dist.y) - (width - 1.0) * 0.5, 0.0, 1.0);
	// cells under about 5 px would alias: fade the family out before they do
	float fade = 1.0 - smoothstep(0.08, 0.2, max(per_px.x, per_px.y));
	return line * fade;
}

#ifdef CLAY_BANDS
void light() {
	float band, nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 lit = band_light(LIGHT_COLOR, ATTENUATION, SPECULAR_AMOUNT, nl, v_here, true, band);
	DIFFUSE_LIGHT += band * lit / PI;
}
#endif

void fragment() {
	// three darkens the outgoing light; every term here is linear in albedo and emission, so they take the factor
	float ink = 1.0 - max(grid_lines(1.0, 1.0) * grid_ink.x, grid_lines(tile_m, 1.6) * grid_ink.y);
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = deck_color * ink;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = mirror;
#ifdef CLAY_BANDS
	ROUGHNESS = 0.0;
	EMISSION = (deck_emissive * deck_glow + (clay_ambient + mix(clay_hemi_ground, clay_hemi_sky, band_three(n_world.y))) * deck_color / PI + band_around(n_world) * deck_color) * ink;
#else
	EMISSION = (deck_emissive * deck_glow + (clay_ambient + mix(clay_hemi_ground, clay_hemi_sky, 0.5 * n_world.y + 0.5)) * deck_color / PI) * ink;
#endif
	if (clay_fog_range.y > clay_fog_range.x) {
		FOG = vec4(clay_fog_color, smoothstep(clay_fog_range.x, clay_fog_range.y, -VERTEX.z));
	} else {
		FOG = vec4(0.0);
	}
}
