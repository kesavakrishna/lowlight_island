shader_type spatial;
render_mode diffuse_burley;
// The ground. What lies where (forest floor, mud, trails, sand, cliffs) comes from the terrain's vertices and from maps the
// island paints of itself; what each of them looks like comes from the painted materials in world/ground/. Where two of them
// meet, the higher one shows first: grass stands out of mud, and stones out of earth.
// Vertices: COLOR.r forest over it, g near fresh water, b the beach, a below 1 in a plunge pool; UV.x marsh.
#include "res://water_common.gdshaderinc"
#include "res://world/nature.gdshaderinc"
#include "res://world/ground/ground.gdshaderinc"

uniform vec2 island_axis;
uniform vec4 basins[8];
uniform sampler2D trail_map : hint_default_black, filter_linear, repeat_disable;  // world/trails.gd, 1 m per pixel
uniform sampler2D shade_map : hint_default_black, filter_linear, repeat_disable;  // island.paint_ground_shade, 2 m per pixel
uniform sampler2D fresh_map : hint_default_black, filter_linear, repeat_disable;  // island.paint_fresh_levels: the level of the nearest fresh water times "there is some" (r) and that alone (g), 4 m grid
uniform vec4 fresh_rect = vec4(-1280.0, -1280.0, 2560.0, 2560.0);
uniform sampler2D glow_map : hint_default_black, filter_linear, repeat_disable;  // world/night_glow.gd: glow pools under the glowing plants, 1 m per pixel
uniform sampler2D brook_map : hint_default_black, filter_linear, repeat_disable;  // world/forest_features.gd: small streams and puddles, 1 m per pixel
global uniform float night_glow;

varying vec3 ground;
varying vec3 ground_normal;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ground_normal = NORMAL;
}

// Lays `amount` of one material over whatever is there.
void lay(inout float share[8], int what, float amount) {
	for (int i = 0; i < 8; i++) {
		share[i] *= 1.0 - amount;
	}
	share[what] += amount;
}

void fragment() {
	vec2 p = ground.xz;
	vec3 right = dFdx(ground), down = dFdy(ground);
	vec3 normal = normalize(ground_normal);
	vec2 metre_map = (p + vec2(1024.0)) / 2048.0;
	vec4 drift = soft_noise(p * 0.05);    // changes over 20 m
	vec4 broad = soft_noise(p * 0.24);    // over 4 m
	vec4 small = soft_noise(p * 0.95);    // over 1 m
	float ragged = (broad.r - 0.5) * 0.7 + (small.r - 0.5) * 0.45;  // no edge on the island is straight

	// How far this point stands above the nearest fresh water (large where there is none), and in a lake's basin or not.
	vec2 fresh = texture(fresh_map, (p - fresh_rect.xy) / fresh_rect.zw + 0.5 / vec2(textureSize(fresh_map, 0))).rg;
	float near_fresh = fresh.g;
	float above = near_fresh > 0.01 ? ground.y - fresh.r / near_fresh : 99.0;
	float basin = 99.0;
	for (int i = 0; i < 8; i++) {
		basin = min(basin, length((p - basins[i].xy) / basins[i].zw));
	}
	basin += (broad.r - 0.5) * 0.2;
	float in_basin = 1.0 - smoothstep(0.9, 1.06, basin);

	float share[8] = { 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0 };
	// Open land: matted grass, worn through to the earth here and there.
	lay(share, EARTH, smoothstep(0.55, 0.75, broad.b * 0.65 + small.b * 0.35) * 0.6);
	// The forest floor: dead leaves, with moss in the damp places. The same under the trees by the crash.
	vec2 local = vec2(dot(p, island_axis), dot(p, vec2(-island_axis.y, island_axis.x)));
	float crash = min(length((local - vec2(3, 18)) / vec2(26, 18)), length((local - vec2(18, -25)) / vec2(26, 18)));
	float forest = max(smoothstep(0.25, 0.6, COLOR.r + ragged), 1.0 - smoothstep(0.53, 1.2, crash - ragged * 0.4));
	lay(share, LITTER, forest);
	lay(share, MOSS, forest * smoothstep(0.6, 0.76, drift.g * 0.5 + broad.g * 0.5) * 0.85);
	// Rock shows where it is too steep to hold soil (about 48 degrees), and breaks through a little below that.
	float slope = 1.0 - clamp(normal.y, 0.0, 1.0);
	float cliff = smoothstep(0.30, 0.40, slope + ragged * 0.12);
	cliff = max(cliff, smoothstep(0.17, 0.30, slope) * smoothstep(0.54, 0.64, broad.a * 0.65 + small.a * 0.35));
	lay(share, ROCK, cliff);
	lay(share, MOSS, cliff * smoothstep(0.52, 0.66, small.g * 0.5 + broad.g * 0.5) * smoothstep(0.35, 0.8, normal.y) * 0.8);
	// Banks: mud at the water's edge, with bars of gravel.
	float bank = max(in_basin, smoothstep(0.72, 0.9, COLOR.g + ragged * 0.5));
	bank *= (1.0 - smoothstep(0.35, 1.1, above + ragged * 0.8)) * near_fresh * (1.0 - cliff);
	lay(share, MUD, bank);
	lay(share, GRAVEL, bank * smoothstep(0.42, 0.6, broad.b * 0.6 + small.b * 0.4));
	// Marsh: black mud between cushions of moss.
	float marsh = smoothstep(0.3, 0.62, UV.x + ragged * 0.4) * (1.0 - cliff);
	lay(share, MUD, marsh);
	lay(share, MOSS, marsh * smoothstep(0.5, 0.62, small.a * 0.6 + broad.a * 0.4) * 0.85);
	// Trails: trodden earth, and mud where the forest keeps them wet.
	float worn = smoothstep(0.2, 0.6, texture(trail_map, metre_map).r + ragged * 0.5) * (1.0 - cliff);
	lay(share, EARTH, worn * 0.85);
	lay(share, MUD, worn * forest * smoothstep(0.45, 0.62, broad.g) * 0.8);
	// The small streams of the forest, and the beds of the lakes.
	float brook = texture(brook_map, metre_map).r;
	lay(share, MUD, smoothstep(0.05, 0.35, brook) * 0.75);
	lay(share, GRAVEL, smoothstep(0.45, 0.8, brook) * 0.8);
	lay(share, MUD, 1.0 - smoothstep(0.55, 0.95, basin));
	// The beach, the lagoon and the sea's bed.
	vec4 info = water_info(p);
	float beach = COLOR.b * (1.0 - in_basin) * (1.0 - smoothstep(-0.3, 1.5, ground.y + ragged * 1.5));
	float lagoon = info.b > 1.5 ? clamp(info.b - 2.0, 0.0, 1.0) * (1.0 - smoothstep(0.6, 2.2, ground.y)) : 0.0;
	float under = info.g > 0.5 ? max(info.r + info.g * (sea_level - SEA_BASE) - ground.y, 0.0) : 0.0;
	lay(share, SAND, max(max(beach, lagoon), smoothstep(0.0, 0.5, under)) * (1.0 - cliff));

	vec3 land = vec3(0.0);
	vec3 tilt = vec3(0.0);
	float rough = 0.0, high = 0.0, all = 0.0;
	for (int i = 0; i < 8; i++) {
		if (share[i] < 0.05 || i == ROCK) {
			continue;
		}
		Piece piece = ground_at(i, p, right.xz, down.xz);
		float weight = exp2(13.0 * (share[i] + 0.35 * piece.high)) * smoothstep(0.05, 0.12, share[i]);
		land += piece.colour * weight;
		tilt += vec3(piece.slope.x, 0.0, piece.slope.y) * weight;
		rough += piece.rough * weight;
		high += piece.high * weight;
		all += weight;
	}
	if (share[ROCK] >= 0.05) {   // rock stands up, so it is laid on from the sides
		vec3 lean;
		Piece piece = ground_on(ROCK, ground, normal, right, down, false, lean);
		float weight = exp2(13.0 * (share[ROCK] + 0.35 * piece.high)) * smoothstep(0.05, 0.12, share[ROCK]);
		land += piece.colour * weight;
		tilt += lean * weight;
		rough += piece.rough * weight;
		high += piece.high * weight;
		all += weight;
	}
	land /= all;
	tilt /= all;
	rough /= all;
	high /= all;

	// Broad drifts of light and dark, so that no meadow is one colour.
	float open_ground = share[GRASS] + share[MOSS];
	land *= mix(vec3(1.0), mix(vec3(0.95, 1.0, 0.9), vec3(1.6, 1.45, 1.2), smoothstep(0.3, 0.75, drift.r)), open_ground);
	land *= 1.12 + 0.5 * (drift.b - 0.5) + 0.35 * (broad.b - 0.5);
	land = mix(land, land * 1.9, (1.0 - COLOR.a) * (1.0 - smoothstep(-0.2, 0.3, above)));  // the pale bed of a plunge pool
	land = mix(land, land * 1.35, lagoon);

	// Under the sea: grey silt with black weed over most of it, and less of it seen the deeper it lies.
	if (under > 0.0) {
		float weed = drift.a * 0.6 + broad.a * 0.4;
		vec3 silt = land * mix(vec3(0.62, 0.68, 0.72), vec3(0.28, 0.31, 0.32), smoothstep(0.4, 0.62, weed));
		land = mix(land, silt * exp(-under * 0.07), mix(0.4, 1.0, gloom) * smoothstep(0.1, 1.2, under));
	}

	// Wet: mud always, whatever is close to water, the sand the last wave reached, and everything in the rain.
	float above_sea = ground.y - sea_level;
	float reach = 0.6 + ragged * 0.6;
	float washed = max(clamp(info.g * 3.0, 0.0, 1.0), COLOR.b) * smoothstep(-0.35, -0.02, above_sea) * (1.0 - smoothstep(reach * 0.6, reach, above_sea));
	float damp = near_fresh * smoothstep(-0.45, -0.05, above) * (1.0 - smoothstep(0.06, 0.7, above + ragged * 0.5));
	float wet = max(max(share[MUD] * 0.75, washed), max(damp, smoothstep(0.05, 0.5, brook)));
	wet = max(wet, soaked * mix(1.0, 0.75, forest));
	land *= mix(vec3(1.0), vec3(0.56, 0.54, 0.51), max(max(washed, damp), soaked * mix(0.75, 0.35, open_ground)));   // (wet grass shines more than it darkens)
	rough = mix(rough, max(rough * 0.62, 0.36), wet);
	float submerged = max(smoothstep(0.0, 0.12, under), (1.0 - smoothstep(-0.14, 0.0, above)) * near_fresh);
	// Puddles, where mud and earth lie flat and low.
	float hollow = (share[MUD] + 0.7 * share[EARTH] + 0.35 * soaked * (1.0 - share[SAND])) * (1.0 - smoothstep(0.01, 0.04, slope)) * (1.0 - smoothstep(0.05, 0.3, under));
	float filled = smoothstep(0.66 - 0.2 * soaked, 0.84 - 0.2 * soaked, broad.g * 0.6 + small.g * 0.4) * clamp(hollow * 1.6, 0.0, 1.0);
	// And the small streams and puddles of the forest: water between the stones of their beds.
	float brook_water = smoothstep(0.55, 0.88, brook + ragged * 0.35);
	filled = max(filled, brook_water * 0.78);
	float puddle = smoothstep(0.02, 0.14, filled * 1.15 - high);
	land = mix(land, land * 0.42, puddle);
	rough = mix(rough, 0.12, puddle);
	tilt *= 1.0 - puddle;
	brook_water *= puddle;
	if (brook_water > 0.0) {
		// Its ripples run downhill: two copies, each carried along for a moment and begun again while only the other shows.
		vec2 along = normal.xz * 0.47;
		float beat = fract(water_time * 0.45);
		vec2 one = textureGrad(ground_noise, p * 0.19 - along * beat, right.xz * 0.19, down.xz * 0.19).rg;
		vec2 two = textureGrad(ground_noise, p * 0.19 - along * fract(beat + 0.5) + 0.37, right.xz * 0.19, down.xz * 0.19).rg;
		vec2 ripple = mix(one, two, abs(beat * 2.0 - 1.0)) - 0.5;
		tilt += vec3(ripple.x, 0.0, ripple.y) * mix(0.12, 0.5, smoothstep(0.02, 0.09, length(normal.xz))) * brook_water;
	}

	// Shade round the foot of trees and rocks.
	float shade = clamp(texture(shade_map, metre_map).r * (0.75 + 0.5 * small.b), 0.0, 1.0);
	land *= 1.0 - shade * 0.38;

	normal = with_relief(normal, tilt * mix(1.0, 0.6, washed));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ALBEDO = nature_linear(nature_palette(land, 0.0));
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = mix(0.1, 0.28, max(wet, puddle)) * (1.0 - submerged);  // the water above it takes the gleam
	EMISSION = underwater_light(ground, ALBEDO);
	if (brook_water > 0.0) {   // the sky in it, dimmer under trees (nothing else on the ground mirrors the sky)
		vec3 look = normalize(CAMERA_POSITION_WORLD - ground);
		float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(look, normal), 0.0, 1.0), 5.0);
		EMISSION += mirrored_sky(reflect(-look, normal), 1.0) * fresnel * brook_water * 0.65 * (1.0 - 0.7 * COLOR.r);
	}
	EMISSION += texture(glow_map, metre_map).rgb * night_glow * 0.9 * (1.0 - cliff);  // each glowing plant's light round its foot
}
