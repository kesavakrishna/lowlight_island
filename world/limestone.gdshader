shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://water_common.gdshaderinc"
#include "res://world/detail.gdshaderinc"
// Karst limestone: warm tan beds that follow world height, vertical joints, dark wet streaks
// running down from ledges, a darker damp foot, and moss on everything that faces up.

uniform vec3 stone_light : source_color = vec3(0.64, 0.62, 0.56);  // speed-pass fix: pale grey limestone (was tan)
uniform vec3 stone_dark : source_color = vec3(0.37, 0.36, 0.33);
uniform vec3 moss_light : source_color = vec3(0.27, 0.36, 0.12);
uniform vec3 moss_dark : source_color = vec3(0.09, 0.16, 0.06);
uniform float moss_amount = 1.0;
uniform float base_height = 0.0;  // ground level under the rock (per instance via INSTANCE_CUSTOM.x when batched)

varying vec3 world;
varying vec3 world_normal;
varying float foot;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// COLOR.g: height above the rock's own foot, 0..1 over the lowest 2 m (set by the mesh builder).
	foot = COLOR.g;
}

void fragment() {
	vec2 side_uv = vec2(world.x + world.z, world.y);
	float broad = noise2(world.xz * 0.11 + world.y * 0.05);
	// Beds: horizontal bands of varying thickness and tone.
	float bed = noise2(vec2(world.y * 0.45, broad * 2.0)) * 0.65 + noise2(vec2(world.y * 1.6, side_uv.x * 0.04)) * 0.35;
	vec3 stone = mix(stone_dark, stone_light, smoothstep(0.2, 0.8, bed));
	// Blotchy weathering and lichen rather than streaky grain.
	stone *= 0.84 + 0.26 * noise2(side_uv * vec2(0.35, 0.5));
	stone = mix(stone, stone * vec3(0.78, 0.82, 0.74), smoothstep(0.55, 0.8, noise2(side_uv * 1.3 + 4.0)) * 0.6);
	stone *= 0.94 + 0.1 * noise2(side_uv * 7.0);
	// Wet streaks: long vertical stains below ledges.
	float streak = smoothstep(0.62, 0.9, noise2(vec2(side_uv.x * 1.7, world.y * 0.08)));
	stone = mix(stone, stone * vec3(0.48, 0.47, 0.44), streak * 0.3 * (1.0 - world_normal.y));
	// Damp foot.
	stone *= mix(0.62, 1.0, foot);
	// Moss on surfaces that face up, thicker on flat tops, patchy on ledges.
	float up = smoothstep(0.35, 0.75, world_normal.y + (noise2(world.xz * 0.7) - 0.5) * 0.35);
	float moss = up * moss_amount * smoothstep(0.25, 0.55, noise2(world.xz * 0.35 + 17.0) + 0.25);
	moss = max(moss, (1.0 - foot) * 0.55 * smoothstep(0.4, 0.7, noise2(side_uv * 0.8)));
	vec3 moss_col = mix(moss_dark, moss_light, noise2(world.xz * 1.9 + world.y));
	// World update: the CC0 photo textures carry the surface detail; the beds, streaks and damp foot
	// above keep tinting them so neighbouring rocks still line up.
	vec3 w = tri_weights(world_normal);
	vec3 photo = tri_color(tex_cliff, world, w, 6.0);
	photo = vec3(luma(photo)) * 3.0;  // the photo gives grain and cracks; the colour stays pale limestone
	stone = stone * photo;
	vec3 moss_photo = tri_color(tex_moss, world, w, 1.8) * vec3(0.9, 1.0, 0.75);
	moss_col = mix(moss_photo, moss_col, 0.25);
	moss = clamp(moss * 1.25, 0.0, 1.0);
	vec3 nudge = mix(tri_nudge(tex_cliff_n, world, world_normal, w, 6.0) * 1.3, tri_nudge(tex_moss_n, world, world_normal, w, 1.8), moss);
	float fade = smoothstep(50.0, 200.0, length(VERTEX));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(world_normal + nudge * (1.0 - fade)), 0.0)).xyz);
	ALBEDO = mix(stone, moss_col, clamp(moss, 0.0, 1.0));
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2));  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	EMISSION = underwater_light((INV_VIEW_MATRIX*vec4(VERTEX,1.0)).xyz, ALBEDO);  // caustics under water
	// Speed-pass fix (night glow): the moss on rocks, cliffs and boulders glows teal at night, in broad
	// patches (stable: whole moss surfaces, no specks), so the glow reads forest-wide, not as a trail stripe.
	float glow_patch = smoothstep(0.5, 0.72, noise2(world.xz * 0.09 + 3.0));
	EMISSION += mix(vec3(0.04, 0.5, 0.46), vec3(0.3, 0.12, 0.55), smoothstep(0.6, 0.8, noise2(world.xz * 0.04 + 9.0))) * moss * glow_patch * night_amount * 0.45;
	ROUGHNESS = mix(0.9, 0.75, streak) ;
	SPECULAR = 0.25;
}
