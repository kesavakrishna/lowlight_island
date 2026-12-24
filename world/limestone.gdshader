shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "res://water_common.gdshaderinc"
#define NATURE_LOD  // rock models in plant batches fade with them
#include "res://world/nature.gdshaderinc"  // cohesion pass: the shared palette
// v8: matte, hand-modelled limestone (no photo textures). Pale warm-grey beds that follow world height,
// so neighbouring rocks line up; dark wet streaks below ledges; thin cracks; shaded crevices and a damp
// foot; moss on whatever faces up. COLOR.r = crevice shading, COLOR.g = height above the rock's foot.

uniform vec3 stone_light = vec3(0.59, 0.57, 0.49);  // v9: darker under the stronger sun (were 0.68 0.65 0.56 etc.)
uniform vec3 stone_mid = vec3(0.47, 0.45, 0.4);
uniform vec3 stone_dark = vec3(0.33, 0.33, 0.3);
uniform vec3 stone_warm = vec3(0.54, 0.44, 0.31);
uniform vec3 moss_light = vec3(0.33, 0.42, 0.18);
uniform vec3 moss_dark = vec3(0.15, 0.23, 0.10);
uniform float moss_amount = 1.0;
uniform bool from_model = false;  // the flora folder's rock models: their vertex colours mean something else

varying vec3 world;
varying vec3 world_normal;
varying float open_light;
varying float foot;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec2 gradient(vec2 i) {
	float a = hash(i) * 6.2831853;
	return vec2(cos(a), sin(a));
}
// The terrain's gradient noise (terrain.gdshader): value noise showed square facets.
float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(gradient(i), f);
	float b = dot(gradient(i + vec2(1, 0)), f - vec2(1, 0));
	float c = dot(gradient(i + vec2(0, 1)), f - vec2(0, 1));
	float d = dot(gradient(i + vec2(1, 1)), f - vec2(1, 1));
	return clamp(0.5 + mix(mix(a, b, u.x), mix(c, d, u.x), u.y), 0.0, 1.0);
}

void vertex() {
	NATURE_LOD_VERTEX
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	open_light = from_model ? 1.0 : COLOR.r;
	foot = from_model ? clamp(VERTEX.y * length(MODEL_MATRIX[1].xyz) / 0.45, 0.0, 1.0) : COLOR.g;
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 n = normalize(world_normal);
	float distance_to = length(VERTEX);
	float near = 1.0 - smoothstep(25.0, 90.0, distance_to);
	// Coordinates along a side face: mostly horizontal one way, height the other.
	vec2 side = vec2(world.x * 0.86 + world.z * 0.51, world.y);
	float broad = noise2(world.xz * 0.09 + world.y * 0.04);
	float level = world.y + (noise2(world.xz * 0.05) - 0.5) * 2.4;
	// Beds: soft bands of tone with thinner dark partings between them.
	float bed = noise2(vec2(level * 0.42, broad * 1.6 + side.x * 0.04)) * 0.62 + noise2(side * vec2(0.3, 0.5) + 53.0) * 0.38;
	vec3 stone = mix(stone_dark, stone_mid, smoothstep(0.24, 0.5, bed));
	stone = mix(stone, stone_light, smoothstep(0.5, 0.74, bed));
	float upright_face = 1.0 - smoothstep(0.15, 0.55, abs(n.y));
	float parting = 1.0 - smoothstep(0.0, 0.07, abs(noise2(vec2(level * 0.9, side.x * 0.12 + 7.0)) - 0.5));
	stone *= 1.0 - parting * 0.13 * upright_face * smoothstep(0.35, 0.65, noise2(side * 0.45 + 2.0));
	// Warm iron stains and cool lichen blotches.
	stone = mix(stone, stone_warm, smoothstep(0.58, 0.82, noise2(side * vec2(0.16, 0.22) + 31.0)) * 0.55);
	stone = mix(stone, stone * vec3(0.74, 0.82, 0.74), smoothstep(0.56, 0.74, noise2(side * 0.9 + 4.0)) * 0.55);
	stone = mix(stone, vec3(0.64, 0.64, 0.57), smoothstep(0.68, 0.8, noise2(side * 1.4 + 19.0)) * 0.3);
	stone *= 0.9 + 0.2 * noise2(side * 2.3);
	stone *= 1.0 + (noise2(side * 9.0) - 0.5) * 0.14 * near;
	// Cracks: thin, broken, mostly upright.
	float crack_line = abs(noise2(vec2(side.x * 0.8, side.y * 0.09) + vec2(noise2(side * vec2(0.5, 1.1)), 0.0) * 0.35) - 0.5);
	float crack = (1.0 - smoothstep(0.004, 0.03, crack_line)) * smoothstep(0.45, 0.65, noise2(side * 0.31 + 12.0));
	stone *= 1.0 - crack * 0.3 * near * (1.0 - smoothstep(0.15, 0.42, abs(n.y)));
	// Wet streaks: long vertical stains below ledges.
	float streak = smoothstep(0.58, 0.82, noise2(vec2(side.x * 1.3, world.y * 0.07)));
	float upright = 1.0 - smoothstep(0.15, 0.42, abs(n.y));  // on leaning faces these upright marks turned into diagonal stripes
	stone = mix(stone, stone * vec3(0.55, 0.56, 0.55), streak * 0.45 * upright);
	// Shaded crevices, undersides and the damp foot.
	stone *= mix(0.55, 1.0, open_light);
	stone *= mix(0.78, 1.0, smoothstep(-0.6, 0.35, n.y));
	stone *= mix(0.66, 1.0, foot);
	// Moss on surfaces that face up: thick on flat tops, patchy on ledges, a little round the foot.
	float ragged = (noise2(world.xz * 0.75) - 0.5) * 0.45 + (noise2(world.xz * 2.6) - 0.5) * 0.2;
	float moss = smoothstep(0.5, 0.78, n.y + ragged) * smoothstep(0.3, 0.55, noise2(world.xz * 0.23 + 17.0) + 0.12);
	moss = max(moss, (1.0 - foot) * 0.7 * smoothstep(0.45, 0.65, noise2(side * 0.8)));
	// Trailing growth creeping down the faces.
	moss = max(moss, smoothstep(0.66, 0.8, noise2(vec2(side.x * 0.45, world.y * 0.12) + 41.0)) * smoothstep(0.4, 0.6, noise2(side * 1.6)) * 0.85 * (1.0 - smoothstep(0.15, 0.42, abs(n.y))));
	moss = clamp(moss * moss_amount, 0.0, 1.0);
	vec3 moss_col = mix(moss_dark, moss_light, smoothstep(0.3, 0.72, noise2(mix(side * 1.1, world.xz * 1.1, step(0.6, n.y)))));
	moss_col *= 0.88 + 0.24 * noise2(mix(side * 6.0, world.xz * 6.0, step(0.6, n.y)));
	ALBEDO = mix(stone, moss_col, moss);
	ALBEDO = nature_linear(nature_palette(ALBEDO, 0.0));  // v8: colours authored for the Compatibility renderer; cohesion pass: the shared palette
	EMISSION = underwater_light((INV_VIEW_MATRIX*vec4(VERTEX,1.0)).xyz, ALBEDO);  // caustics under water
	// Speed-pass fix (night glow): the moss on rocks, cliffs and boulders glows teal at night, in broad
	// patches (stable: whole moss surfaces, no specks), so the glow reads forest-wide, not as a trail stripe.
	float glow_patch = smoothstep(0.56, 0.74, noise2(world.xz * 0.09 + 3.0));
	vec3 moss_glow = mix(vec3(0.04, 0.5, 0.46), vec3(0.3, 0.12, 0.55), smoothstep(0.55, 0.72, noise2(world.xz * 0.04 + 9.0)));
	moss_glow = mix(moss_glow, vec3(0.05, 0.11, 0.06), gloom);  // barely there, and sickly rather than neon
	EMISSION += moss_glow * moss * glow_patch * night_amount * 0.22;
	ROUGHNESS = 0.94;
}
