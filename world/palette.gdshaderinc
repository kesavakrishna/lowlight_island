// World v7: one grass palette for the blades (world/grass.gdshader) and the ground under and beyond them
// (terrain.gdshader), so the field reads the same near and far. Lush realism: warm sunlit yellow-greens on
// the open meadows, deeper greens in damp hollows and toward the forest, broad drifts of each across the
// island (hundreds of metres), never pale beige or neon.

float palette_hash(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7)))*43758.5453);
}

float palette_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(palette_hash(i), palette_hash(i+vec2(1.0, 0.0)), f.x), mix(palette_hash(i+vec2(0.0, 1.0)), palette_hash(i+vec2(1.0, 1.0)), f.x), f.y);
}

// 0 = deep green drift, 1 = warm sunlit drift; two scales so the drifts have soft, irregular edges.
float meadow_drift(vec2 world_xz) {
	return clamp(palette_noise(world_xz*0.0035+vec2(17.0, 3.0))*0.7+palette_noise(world_xz*0.013+vec2(5.0, 41.0))*0.3, 0.0, 1.0);
}

// The sward colour (the ground under the grass, and the grass itself seen far off).
vec3 meadow_color(vec2 world_xz, float shade) {
	float drift = meadow_drift(world_xz);
	vec3 deep = vec3(0.13, 0.22, 0.075);
	vec3 sunlit = vec3(0.29, 0.37, 0.1);
	vec3 c = mix(deep, sunlit, smoothstep(0.25, 0.8, drift));
	return mix(c, c*vec3(0.72, 0.85, 0.8), clamp(shade, 0.0, 1.0));  // shade: forest closure, damp ground
}

// A tint for the blades: the same drift as the sward, as a multiplier around 1.
vec3 meadow_tint(vec2 world_xz) {
	float drift = meadow_drift(world_xz);
	return mix(vec3(0.82, 0.95, 0.88), vec3(1.12, 1.06, 0.86), smoothstep(0.25, 0.8, drift));
}
