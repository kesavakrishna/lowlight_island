shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A small flame on a wick (story/dressing.gd, player/lantern.gd): a flat picture that always turns to you, 4.4 cm wide
// and 8 cm high. It licks upward, leans in a draught, and sinks to a blue bead when something comes near.

instance uniform float burns = 1.0;           // how high: 0 out, 1 all is well (world/lamps.gd)
instance uniform vec2 draught = vec2(0.0);    // which way the air pulls its tip, in metres (world x and z)

varying float beat;    // so that no two flicker together

void vertex() {
	vec3 wick = MODEL_MATRIX[3].xyz;
	beat = dot(wick, vec3(3.1, 5.7, 2.3));
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 side = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.35));   // from above it is still a flame, not a line
	float height = UV.y < 0.5 ? 1.0 : 0.0;
	float high = 0.08 * (0.35 + 0.65 * burns) * height;
	vec3 at = wick + (side * VERTEX.x + up * high) * size + vec3(draught.x, 0.0, draught.y) * height * height;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float up = 1.0 - UV.y;
	float t = TIME;
	// The tip wanders, the foot stays on the wick.
	float lick = sin(t * 7.3 + beat - up * 4.0) * 0.6 + sin(t * 12.7 + beat * 1.7 - up * 7.0) * 0.4;
	float x = (UV.x - 0.5) * 2.0 - lick * 0.24 * up * up;
	float tall = 0.88 + 0.08 * sin(t * 9.1 + beat * 2.3) + 0.04 * sin(t * 17.0 + beat);
	float h = up / tall;
	float wide = 0.62 * pow(max(h + 0.04, 0.0), 0.45) * pow(max(1.0 - h, 0.0), 0.75) * 1.35;
	float edge = abs(x) / max(wide, 0.001);
	float body = (1.0 - smoothstep(0.55, 1.0, edge)) * step(h, 1.0);
	float heart = 1.0 - smoothstep(0.0, 0.75, edge);
	vec3 hot = mix(vec3(1.0, 0.36, 0.06), vec3(1.0, 0.72, 0.34), heart);
	vec3 colour = mix(hot, vec3(0.9, 0.24, 0.03), smoothstep(0.6, 1.0, h));
	float foot = 1.0 - smoothstep(0.05, 0.3, h);
	colour = mix(colour, vec3(0.08, 0.16, 0.55) * 0.35, foot * (0.55 + 0.35 * (1.0 - heart)));
	ALBEDO = colour * mix(1.2, 5.0, smoothstep(0.1, 0.5, h)) * mix(0.35, 1.0, burns);
	ALPHA = body * mix(0.55, 1.0, smoothstep(0.0, 0.35, h)) * smoothstep(0.0, 0.12, burns);
}
