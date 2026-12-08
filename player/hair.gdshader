// Hair, eyebrows and eyelashes (player/build_passenger.gd): cut-out strands, soft sheen, both sides drawn.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float cutoff = 0.42;
uniform vec3 tint : source_color = vec3(0.85, 0.8, 0.75);

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * tint;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.12, 0.09, 0.06);
}
