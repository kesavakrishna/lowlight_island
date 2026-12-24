// First-person bare arms (player/arms.gd). Matte, warm skin in the game's stylized look.
// Every vertex is pulled toward the eye by `pull` in view space: the picture is unchanged (a point moved
// along its own view ray lands on the same pixel), but it is drawn at 60% of its depth, so fingers resting on bark or a
// hand reaching past a branch never sink into the wood. Water still covers hands held well below it.
shader_type spatial;
render_mode skip_vertex_transform, cull_back;

uniform float pull = 0.6;        // fraction of the true distance the arms are drawn at

varying vec3 tone;

void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * pull;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	tone = COLOR.rgb;
}

void fragment() {
	// A soft, slightly warmer rim where the skin turns away (light through the edges of fingers).
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = tone * (1.0 + vec3(0.06, 0.0, -0.02) * edge * edge);
	ROUGHNESS = 0.72;
	SPECULAR = 0.25;
	SSS_STRENGTH = 0.2;
	BACKLIGHT = vec3(0.16, 0.06, 0.04);
	ALBEDO = pow(max(c, vec3(0.0)), vec3(2.2));
}
