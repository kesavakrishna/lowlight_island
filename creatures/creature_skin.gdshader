shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Skin of the sculpted creatures. Each one's textures are painted onto its model in creatures/<name>/.
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;  // red: how open to the sky, green: roughness, blue: glows
uniform float glow = 0.0;        // 0 by day, 1 at night (population.gd)
uniform float glow_floor = 0.0;  // glowing parts keep this much light by day
uniform float glow_energy = 2.5;
instance uniform float scars = 0.0;  // burns and claw marks from fights with the players, 0 to 3
instance uniform vec4 tint : source_color = vec4(1.0);  // so that two of a kind differ (wardrobe.gd)

varying vec2 rest;  // where this point is on the resting body, in metres: the model keeps it in its second UV

void vertex() {
	rest = UV2;
}

// Pale raked lines across the back and ribs, one more bundle for each scar.
float scar_lines(vec2 p) {
	float marks = 0.0;
	for (int i = 0; i < 3; i++) {
		if (float(i) >= scars) break;
		vec2 at = vec2(p.x + 0.13 * float(i - 1), p.y - 1.62 - 0.11 * float(i % 2));
		vec2 along = mat2(vec2(0.86, 0.5), vec2(-0.5, 0.86)) * at;
		float line = abs(fract(along.x * 26.0) - 0.5) * 2.0;
		marks = max(marks, smoothstep(0.72, 0.9, line) * smoothstep(0.075, 0.05, abs(along.x)) * smoothstep(0.17, 0.1, abs(along.y)));
	}
	return marks;
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 color = texture(color_map, UV).rgb * tint.rgb;
	float mark = scars > 0.0 ? scar_lines(rest) : 0.0;
	ALBEDO = mix(color, vec3(0.42, 0.2, 0.15), mark * 0.85);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = orm.g * 0.75;  // damp: a lamp behind it draws its edge
	SPECULAR = 0.5;
	// Light sinks into the skin, and where the body is thin (a wing, a hand, an ear) it comes out red on the other side.
	SSS_STRENGTH = 0.45;
	SSS_TRANSMITTANCE_COLOR = vec4(0.85, 0.22, 0.12, 1.0);
	SSS_TRANSMITTANCE_DEPTH = 0.2;
	EMISSION = color * orm.b * max(glow, glow_floor) * glow_energy;
}
