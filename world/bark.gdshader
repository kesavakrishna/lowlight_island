shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// v8: matte bark for every tree's "Wood" surface. The model's vertex colour leads; on top of it go upright
// furrows, faint lichen, moss, and a tint of each tree's own, so trunks of one species don't repeat as
// identical columns.
// Cohesion pass (owner, 4 December 2026: the moss wasn't beautiful, and not every tree should have it): the
// moss is one soft gradient, thickest at the foot and climbing highest on the side that stays wet, only on
// trees standing somewhere damp (the island's moss field, world/nature.gd: by water, in shaded forest, in
// hollows; none on the salty coast or dry open ground), so mossy trees gather in groves instead of at random.
// The vertex colour goes through the shared palette; trees fade in and out with the shared dither.
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"

varying vec3 local;
varying vec3 local_normal;
varying vec3 world;
varying vec3 world_normal;
varying float up;
varying float own;
varying vec3 tone;
varying flat vec3 moss_here;  // moss amount and wet side at the tree's foot

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec2 gradient(vec2 i) {
	float a = hash(i) * 6.2831853;
	return vec2(cos(a), sin(a));
}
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
	// Metres along the model, so the pattern has the same grain on a sapling and a giant.
	float size = length(MODEL_MATRIX[1].xyz);
	local = VERTEX * size;
	local_normal = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	up = world_normal.y;
	own = hash(floor(MODEL_MATRIX[3].xz * 3.0) + 7.0);
	tone = nature_palette(COLOR.rgb, 1.0);
	moss_here = nature_moss(MODEL_MATRIX[3].xz);
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 n = normalize(local_normal);
	float near = 1.0 - smoothstep(18.0, 45.0, length(VERTEX));
	// A sideways coordinate round the trunk, blended from the two upright projections.
	float wx = n.x * n.x / max(n.x * n.x + n.z * n.z, 0.001);
	vec2 a = vec2(local.z, local.y);
	vec2 b = vec2(local.x + 31.0, local.y);
	float furrow_a = abs(noise2(a * vec2(6.5, 0.55) + vec2(noise2(a * 1.3) * 0.45, 0.0)) - 0.5);
	float furrow_b = abs(noise2(b * vec2(6.5, 0.55) + vec2(noise2(b * 1.3) * 0.45, 0.0)) - 0.5);
	float furrow = mix(furrow_b, furrow_a, wx);
	float plates = mix(noise2(b * vec2(2.1, 0.55)), noise2(a * vec2(2.1, 0.55)), wx);
	// Pulled toward grey-brown: the converted vertex colours alone read orange in sunlight.
	vec3 bark = mix(tone, vec3(dot(tone, vec3(0.3, 0.55, 0.15))), 0.3) * 1.15;
	// Each tree its own: paler grey, warm red-brown or deep brown.
	vec3 grey = vec3(dot(bark, vec3(0.3, 0.55, 0.15))) * vec3(1.35, 1.34, 1.24);
	bark = mix(bark, grey, smoothstep(0.55, 0.9, own) * 0.8);
	bark = mix(bark, bark * vec3(1.12, 1.0, 0.9), (1.0 - smoothstep(0.1, 0.4, own)) * 0.7);
	// Calmer grain (cohesion pass): the plates and furrows read close up and fade to the plain colour far off.
	bark *= 1.0 + (plates - 0.5) * 0.18 * (0.4 + 0.6 * near);
	bark *= 1.0 - (1.0 - smoothstep(0.02, 0.16, furrow)) * 0.22 * near;
	// Lichen: a faint pale bloom in places.
	float bloom = noise2(vec2(local.x + local.z * 0.8, local.y) * 1.4 + own * 40.0);
	bark = mix(bark, vec3(0.43, 0.47, 0.36) * (0.85 + 0.2 * plates), smoothstep(0.62, 0.85, bloom) * 0.1 * near);
	// Moss: thickest at the foot, climbing highest on the wet side, soft-edged; on branch tops of mossy trees.
	float amount = moss_here.x;
	vec2 across = world_normal.xz;
	float wet_side = smoothstep(-0.55, 0.9, dot(across / max(length(across), 0.001), moss_here.yz));
	float reach = mix(0.6, 7.0, amount) * (0.85 + 0.3 * own);
	float wobble = (noise2(vec2(local.x + local.z, local.y) * 0.7 + own * 9.0) - 0.5) * 0.9;
	float climb = 1.0 - smoothstep(reach * (0.2 + 0.4 * wet_side), reach * (0.5 + 0.5 * wet_side), local.y + wobble);
	float tops = smoothstep(0.35, 0.85, up) * smoothstep(0.2, 0.55, amount);
	float moss = max(climb * mix(0.3, 1.0, wet_side), tops * 0.85) * smoothstep(0.08, 0.3, amount);
	// Lit moss is lighter than the bark and the leaves: a soft olive (darker, it vanished in the forest shade).
	vec3 green = mix(vec3(0.25, 0.34, 0.11), vec3(0.35, 0.44, 0.15), noise2(vec2(world.x + world.y, world.z - world.y) * 0.8) * 0.7 + 0.15);
	green = nature_palette(green, 0.0);
	ALBEDO = nature_linear(mix(bark, green, moss * 0.88));
	ROUGHNESS = 0.96;
}
