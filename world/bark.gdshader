shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// v8: matte bark for every tree's "Wood" surface. The model's vertex colour leads; on top of it go upright
// furrows, pale lichen, moss on roots, branch tops and one side of the foot, and a tint of each tree's own,
// so trunks of one species don't repeat as identical columns.

varying vec3 local;
varying vec3 local_normal;
varying vec3 world;
varying float up;
varying float own;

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
	// Metres along the model, so the pattern has the same grain on a sapling and a giant.
	float size = length(MODEL_MATRIX[1].xyz);
	local = VERTEX * size;
	local_normal = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	own = hash(floor(MODEL_MATRIX[3].xz * 3.0) + 7.0);
}

void fragment() {
	vec3 n = normalize(local_normal);
	float near = 1.0 - smoothstep(18.0, 60.0, length(VERTEX));
	// A sideways coordinate round the trunk, blended from the two upright projections.
	float wx = n.x * n.x / max(n.x * n.x + n.z * n.z, 0.001);
	vec2 a = vec2(local.z, local.y);
	vec2 b = vec2(local.x + 31.0, local.y);
	float furrow_a = abs(noise2(a * vec2(6.5, 0.55) + vec2(noise2(a * 1.3) * 0.45, 0.0)) - 0.5);
	float furrow_b = abs(noise2(b * vec2(6.5, 0.55) + vec2(noise2(b * 1.3) * 0.45, 0.0)) - 0.5);
	float furrow = mix(furrow_b, furrow_a, wx);
	float plates = mix(noise2(b * vec2(2.1, 0.55)), noise2(a * vec2(2.1, 0.55)), wx);
	// Pulled toward grey-brown: the converted vertex colours alone read orange in sunlight.
	vec3 bark = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.3, 0.55, 0.15))), 0.3) * 1.15;
	// Each tree its own: paler grey, warm red-brown or deep brown.
	vec3 grey = vec3(dot(bark, vec3(0.3, 0.55, 0.15))) * vec3(1.35, 1.34, 1.24);
	bark = mix(bark, grey, smoothstep(0.55, 0.9, own) * 0.8);
	bark = mix(bark, bark * vec3(1.12, 1.0, 0.9), (1.0 - smoothstep(0.1, 0.4, own)) * 0.7);
	bark *= 0.88 + 0.28 * plates;
	bark *= 1.0 - (1.0 - smoothstep(0.02, 0.16, furrow)) * 0.32 * (0.35 + 0.65 * near);
	// Lichen: soft pale blotches.
	float blotch = noise2(vec2(local.x + local.z * 0.8, local.y) * 2.6 + own * 40.0) * 0.6 + noise2(vec2(local.z - local.x * 0.6, local.y) * 8.0) * 0.4;
	bark = mix(bark, vec3(0.43, 0.47, 0.36) * (0.8 + 0.3 * plates), smoothstep(0.66, 0.8, blotch) * 0.2 * near);
	// Moss: on whatever faces up, and climbing the weather side from the foot.
	float ragged = noise2(vec2(local.x - local.z, local.y * 0.7) * 2.2) * 0.55 + noise2(vec2(local.x + local.z, local.y) * 7.5) * 0.45;
	float moss = smoothstep(0.35, 0.8, up + (ragged - 0.5) * 0.9);
	float side = smoothstep(-0.2, 0.7, dot(vec2(n.x, n.z), vec2(0.8, -0.6)));
	moss = max(moss, side * (1.0 - smoothstep(1.0, 7.0 + own * 6.0, local.y)) * smoothstep(0.46, 0.66, ragged) * 0.8);
	// v9 (owner: heavy overgrowth in the forest): moss higher up the wet side, wrapping the lower trunk all
	// round in ragged patches, and in streaks running up the bark where water runs down.
	moss = max(moss, side * (1.0 - smoothstep(6.0, 12.0 + own * 12.0, local.y)) * smoothstep(0.38, 0.58, ragged));
	moss = max(moss, (1.0 - smoothstep(1.5, 4.0 + own * 3.0, local.y)) * smoothstep(0.32, 0.5, ragged));
	float streak = noise2(vec2((local.x + local.z) * 3.4 + own * 20.0, local.y * 0.25));
	moss = max(moss, smoothstep(0.62, 0.74, streak) * (1.0 - smoothstep(4.0, 16.0, local.y)) * 0.85);
	vec3 green = mix(vec3(0.13, 0.20, 0.07), vec3(0.30, 0.39, 0.15), noise2(vec2(world.x + world.y, world.z - world.y) * 3.1));
	ALBEDO = mix(bark, green, moss * 0.9);
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2));  // v8: colours authored for the Compatibility renderer
	ROUGHNESS = 0.96;
}
