// The beanie (player/build_passenger.gd beanie_mesh): dark ribbed knit with stitches, wool fuzz and a
// soft sheen, and a shaded fold where the cuff turns up.
//   UV.x: around the head (0 to 1); UV.y: metres up from the lower edge
//   COLOR.r: shade of the cuff fold
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 wool : source_color = vec3(0.2, 0.2, 0.21);
uniform float ribs = 120.0;           // ribs around the head
uniform float stitch = 0.0045;        // stitch height, metres
uniform float wet = 0.0;

varying float fold;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	fold = COLOR.r;
}

void fragment() {
	float u = UV.x * ribs;
	float across = fract(u) - 0.5;                       // -0.5..0.5 across one rib
	float rib = cos(across * 6.2832);                    // raised in the middle of each rib
	// Knit stitches: little V loops stacked up each rib.
	float v = UV.y / stitch + abs(across) * 1.6;
	float loop = 0.5 + 0.5 * cos(fract(v) * 6.2832);
	float fuzz = noise(vec2(u * 3.0, UV.y * 700.0)) * 0.6 + noise(vec2(u * 9.0, UV.y * 2100.0)) * 0.4;
	vec3 c = wool * (0.78 + 0.22 * rib) * (0.94 + 0.06 * loop) * (0.86 + 0.28 * fuzz);
	c *= 1.0 - 0.5 * fold;
	c *= 1.0 - wet * 0.35;
	ALBEDO = c;
	vec2 slope = vec2(-sin(across * 6.2832) * 0.4, -sin(fract(v) * 6.2832) * 0.08);
	NORMAL_MAP = normalize(vec3(slope, 1.0)) * 0.5 + 0.5;
	ROUGHNESS = mix(0.95, 0.7, wet);
	SPECULAR = 0.18;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO += wool * rim * 0.35;                         // wool fibres catching light at the silhouette
	AO = mix(0.75, 1.0, rib * 0.5 + 0.5) * (1.0 - 0.4 * fold);
}
