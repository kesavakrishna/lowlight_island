shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Falling water (world/falls.gd). UV.x is metres along the lip, UV.y how many seconds ago this water went over it. A strand
// keeps its place in the picture (world/ground/falling.webp) all the way down, so it is pulled longer as it speeds up, as
// real water is. One full curtain from side to side, dark and glassy at the lip and white by the time it lands; `loose`
// draws the strands and drops that fly in front of it.
global uniform float gloom;
uniform sampler2D falling : filter_linear_mipmap_anisotropic, repeat_enable;  // tilt across, tilt down, drops, how much water
uniform bool loose = false;
uniform float wide = 8.0;

void fragment() {
	float age = UV.y;
	float left = TIME - age;  // when it went over the lip
	vec4 thick = texture(falling, vec2(UV.x / 3.4, left * 0.55));
	vec4 fine = texture(falling, vec2(UV.x / 1.5 + 0.37, left * 0.9 + 0.5));
	float water = thick.a * 0.6 + fine.a * 0.4;
	float drops = max(thick.b, fine.b);
	float side = min(UV2.x, 1.0 - UV2.x) * wide;  // metres from the nearer edge
	float torn = smoothstep(0.15, 1.0, age);      // glassy at first, then more and more air in it
	float white = smoothstep(0.45, 0.95, water + 0.55 * torn - 0.28) * mix(0.35, 1.0, torn);
	white = max(white, smoothstep(0.86, 1.0, UV2.y));
	vec3 colour = mix(mix(vec3(0.20, 0.34, 0.33), vec3(0.15, 0.19, 0.18), gloom), vec3(0.80, 0.84, 0.83), white);
	colour *= 0.72 + 0.4 * water;
	ALBEDO = pow(max(colour, vec3(0.0)), vec3(2.2));
	ROUGHNESS = mix(0.16, 0.75, white);
	SPECULAR = 0.4;
	NORMAL_MAP = vec3((thick.rg + fine.rg) * 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.6;
	// Drawn with cut-out edges in the opaque pass: as a see-through surface it was sorted behind the river above it.
	float edge = side * 1.7 + (water - 0.75) * 1.5;
	if (loose) {
		edge = min(edge, max((water - 0.86 + 0.18 * torn) * 7.0, drops * torn * 1.3)) * step(0.12, age);
	}
	ALPHA = clamp(edge, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}

// Water full of air scatters light through and through: it is lit from either side.
void light() {
	DIFFUSE_LIGHT += (0.35 + 0.65 * abs(dot(NORMAL, LIGHT))) * ATTENUATION * LIGHT_COLOR / PI;
	float gleam = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), mix(90.0, 8.0, ROUGHNESS));
	SPECULAR_LIGHT += gleam * (1.0 - ROUGHNESS) * 0.6 * ATTENUATION * LIGHT_COLOR / PI;
}
