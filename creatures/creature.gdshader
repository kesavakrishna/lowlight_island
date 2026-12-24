shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Vertex colour carries each part's base colour. Its alpha: 0 = mottled skin, 0.1 = clean (no mottling),
// above 0.1 = luminous (gills, eyes), fully lit at 1.
// CUSTOM0 is the rest-pose position, so skin detail stays glued to the body while it animates.
uniform float grain = 10.0;
uniform float variation = 0.3;
uniform vec4 mottle_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float mottle = 0.0;
uniform float mottle_scale = 3.0;
uniform vec4 moss_color : source_color = vec4(0.22, 0.28, 0.12, 1.0);
uniform float moss = 0.0;
uniform float wet = 0.2;
uniform float wrinkle = 0.5;
uniform float glow = 0.0;   // 0 by day, 1 at night
uniform float glow_floor = 0.0; // luminous parts keep this much glow in daylight

varying vec3 rest;
varying vec4 tint;
varying vec3 world_normal;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x),
			mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x),
			mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	rest = CUSTOM0.xyz;
	// Part colours are authored as sRGB; lighting works in linear space.
	tint = vec4(pow(COLOR.rgb, vec3(2.2)), COLOR.a);
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = rest * grain;
	float n = noise3(p) * 0.6 + noise3(p * 2.7) * 0.28 + noise3(p * 7.3) * 0.12;
	float plain = clamp(1.0 - tint.a * 10.0, 0.0, 1.0);
	float luminous = clamp((tint.a - 0.1) / 0.9, 0.0, 1.0);
	vec3 color = tint.rgb * (1.0 + (n - 0.5) * variation * 1.4 * plain);
	float blotch = smoothstep(0.45, 0.75, noise3(rest * mottle_scale) + 0.25 * noise3(rest * mottle_scale * 3.1) - 0.1);
	color = mix(color, mottle_color.rgb * (0.85 + 0.3 * n), blotch * mottle * plain);
	float up = smoothstep(0.25, 0.85, world_normal.y);
	float moss_patch = smoothstep(0.4, 0.7, noise3(rest * 4.3) + 0.3 * n);
	color = mix(color, moss_color.rgb * (0.8 + 0.4 * n), up * moss_patch * moss * plain);
	float relief = n * wrinkle * plain;
	vec3 edge_x = dFdx(VERTEX);
	vec3 edge_y = dFdy(VERTEX);
	vec3 slope = cross(edge_y, NORMAL) * dFdx(relief) + cross(NORMAL, edge_x) * dFdy(relief);
	float area = dot(edge_x, cross(edge_y, NORMAL));
	NORMAL = normalize(NORMAL - clamp(0.02 * slope / max(abs(area), 0.0001), vec3(-0.3), vec3(0.3)) * sign(area));
	ALBEDO = color;
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2));  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	ROUGHNESS = mix(0.95, 0.45, wet * (0.55 + 0.45 * n));
	SPECULAR = 0.15 + 0.35 * wet;
	EMISSION = tint.rgb * luminous * max(glow, glow_floor) * 2.6;
}
