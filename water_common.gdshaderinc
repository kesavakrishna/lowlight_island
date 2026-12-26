// Shared by the water, terrain, rock and coral shaders (water update, phases 2-3).
// The sea's waves here MUST match world/water.gd (WAVES, wave_height): the game samples the same
// formula for swimming, buoyancy and the raft, so what you see is what floats you.

global uniform float water_time;
global uniform float sea_level;          // includes the tide
global uniform float sea_state;          // 1 calm-normal, up to ~2.6 in a storm
global uniform vec4 sky_tint;
global uniform vec4 sky_zenith;
global uniform vec3 sun_dir;
global uniform vec3 moon_dir;
global uniform float night_amount;
global uniform vec4 sun_light;           // sun colour x energy (0 at night)
global uniform sampler2D water_map;      // R surface height, G sea flag, B wave exposure, A reef mask
global uniform vec4 water_map_rect;      // origin x, origin z, size x, size z
global uniform float caustics_strength;

const float SEA_BASE = -1.22;
// x, z direction, wavelength (m), amplitude (m)
const vec4 WAVES[5] = vec4[](
	vec4(0.94, 0.34, 38.0, 0.30),
	vec4(0.61, 0.79, 21.0, 0.17),
	vec4(-0.28, 0.96, 13.0, 0.09),
	vec4(0.98, -0.19, 7.5, 0.05),
	vec4(0.36, 0.93, 4.2, 0.028));

vec4 water_info(vec2 p) {
	vec2 uv = (p - water_map_rect.xy) / water_map_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return vec4(SEA_BASE, 1.0, 1.0, 0.0);  // open ocean beyond the map
	}
	// Smoothed by hand: a global sampler can't carry a filter hint, and its cells must not show.
	vec2 size = vec2(textureSize(water_map, 0));
	vec2 t = uv * size - 0.5;
	ivec2 i = ivec2(floor(t));
	vec2 f = fract(t);
	ivec2 top = ivec2(size) - 1;
	vec4 a = texelFetch(water_map, clamp(i, ivec2(0), top), 0);
	vec4 b = texelFetch(water_map, clamp(i + ivec2(1, 0), ivec2(0), top), 0);
	vec4 c = texelFetch(water_map, clamp(i + ivec2(0, 1), ivec2(0), top), 0);
	vec4 d = texelFetch(water_map, clamp(i + ivec2(1, 1), ivec2(0), top), 0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Surface height of the water at p (-100 where there is none).
float water_surface(vec2 p) {
	vec4 w = water_info(p);
	return w.r + w.g * (sea_level - SEA_BASE);
}

// Sea waves: a sum of sines with a crest-sharpening second harmonic, scaled by exposure.
float wave_height(vec2 p, float scale) {
	float h = 0.0;
	for (int i = 0; i < 5; i++) {
		float k = 6.2831853 / WAVES[i].z;
		float phase = dot(WAVES[i].xy, p) * k - sqrt(9.81 * k) * water_time;
		h += WAVES[i].w * (sin(phase) - 0.18 * cos(2.0 * phase));
	}
	return h * scale;
}

vec2 wave_slope(vec2 p, float scale) {
	vec2 s = vec2(0.0);
	for (int i = 0; i < 5; i++) {
		float k = 6.2831853 / WAVES[i].z;
		float phase = dot(WAVES[i].xy, p) * k - sqrt(9.81 * k) * water_time;
		s += WAVES[i].xy * k * WAVES[i].w * (cos(phase) + 0.36 * sin(2.0 * phase));
	}
	return s * scale;
}

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Caustics: two drifting, warped cell patterns multiplied, sharp bright lines where light focuses.
float caustic_pattern(vec2 p, float t) {
	float c = 1.0;
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p * (layer == 0 ? 0.55 : 0.83) + vec2(t * 0.11, -t * 0.07) * (layer == 0 ? 1.0 : -1.3);
		q += 0.35 * vec2(sin(q.y * 1.7 + t * 0.6), cos(q.x * 1.9 - t * 0.5));
		vec2 cell = floor(q);
		float d1 = 9.0;
		float d2 = 9.0;
		for (int x = -1; x <= 1; x++) {
			for (int y = -1; y <= 1; y++) {
				vec2 c0 = cell + vec2(float(x), float(y));
				vec2 jitter = vec2(hash12(c0), hash12(c0 + 7.3));
				jitter = 0.5 + 0.45 * sin(t * 0.7 + 6.2831 * jitter);
				float d = length(q - c0 - jitter);
				if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
			}
		}
		c *= pow(clamp(1.0 - (d2 - d1) * 2.2, 0.0, 1.0), 3.0);
	}
	return c;
}

// Light that reaches an underwater surface: caustic brightening, fading with depth. Returns emission.
vec3 underwater_light(vec3 world, vec3 albedo) {
	float surface = water_surface(world.xz);
	float depth = surface - world.y;
	if (depth <= 0.02 || caustics_strength <= 0.0) {
		return vec3(0.0);
	}
	vec2 shifted = world.xz + sun_dir.xz / max(sun_dir.y, 0.25) * depth * 0.6;
	float c = caustic_pattern(shifted, water_time);
	float fade = smoothstep(0.02, 0.35, depth) * exp(-depth / 9.0);
	return albedo * sun_light.rgb * c * fade * 0.85 * caustics_strength;
}

// How deep a point is under the water (0 when above).
float under_depth(vec3 world) {
	return max(water_surface(world.xz) - world.y, 0.0);
}

// Rings where raindrops land: how the surface tilts there.
vec2 rain_rings(vec2 p) {
	vec2 tilt = vec2(0.0);
	for (int k = 0; k < 3; k++) {
		vec2 q = p * (1.7 + 0.9 * float(k)) + float(k) * 7.3;
		vec2 cell = floor(q);
		vec3 h = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)))) * 43758.5453);
		float age = fract(water_time * (0.9 + 0.5 * h.z) + h.x * 5.0);
		vec2 d = fract(q) - 0.25 - 0.5 * h.xy;
		float r = length(d);
		float ring = sin((r - age * 0.42) * 46.0) * (1.0 - smoothstep(0.0, 0.09, abs(r - age * 0.42))) * (1.0 - age);
		tilt += d / max(r, 0.01) * ring;
	}
	return tilt;
}
