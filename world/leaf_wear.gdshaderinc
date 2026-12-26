// What the island does to its leaves: brown rot, holes with burnt edges, veins, and a film of water that catches the
// light. One picture (world/ground/leaf_wear.webp) laid over every plant from the side its leaf faces, and every plant is
// sick in its own way.
global uniform float soaked;   // 0 on a dry day, 1 in a downpour (story/weather.gd)
uniform sampler2D leaf_wear : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;  // rot, veins, water, leaf (0 = hole)
const float WEAR_WIDE = 0.9;   // metres across the picture

float plant_luck(vec2 foot) {
	return fract(sin(dot(floor(foot * 4.0), vec2(12.9898, 78.233))) * 43758.5453);
}

// `at`: the place on the plant (metres, so that the marks stay on the leaf), `facing`: the way the leaf faces there.
vec4 wear_at(vec3 at, vec3 facing) {
	vec3 a = abs(facing);
	vec2 q = (a.x > a.y && a.x > a.z) ? at.zy : (a.y > a.z ? at.xz : at.xy);
	return texture(leaf_wear, q / WEAR_WIDE);
}

// A leaf's display colour once it has been through it. `luck`: this plant's own (0 to 1): a few are dying, some yellow.
vec3 worn_leaf(vec3 colour, vec4 wear, float luck) {
	float light = dot(colour, vec3(0.3, 0.55, 0.15));
	vec3 sallow = light * vec3(1.5, 1.25, 0.55);
	vec3 dead = light * vec3(1.25, 0.88, 0.52);
	colour = mix(colour, sallow, smoothstep(0.62, 0.8, luck) * 0.6);
	colour = mix(colour, dead, smoothstep(0.88, 0.93, luck) * 0.85);
	float rot = smoothstep(0.75 - 0.6 * luck, 1.05 - 0.35 * luck, wear.r + 0.25);  // sick plants rot more
	colour = mix(colour, light * vec3(0.62, 0.42, 0.24), rot * 0.9);
	colour *= 1.0 + 0.3 * wear.g * (1.0 - rot);
	return colour * mix(1.0, 0.85, soaked);
}

// How rough it is: waxy, slick where it is wet, dull where it rots.
float worn_rough(vec4 wear) {
	return clamp(mix(0.72, 0.34, wear.b * (0.55 + 0.45 * soaked)) + 0.2 * wear.r - 0.12 * soaked, 0.25, 0.95);
}
