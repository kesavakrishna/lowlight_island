shader_type spatial;
render_mode diffuse_burley, skip_vertex_transform;

// A survivor of the crash: your own hands (player/arms.gd) and your teammates' bodies (player/teammate.gd).
// Their textures are painted onto the models in player/survivor/.
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap;  // red: how open to the sky, green: roughness, blue: jacket
uniform vec3 jacket : source_color = vec3(0.6, 0.6, 0.6);  // each player's own colour, faded and dirty
uniform float wet = 0.0;                                   // 1 straight out of the water
// Your own arms are drawn this much nearer the eye than they are. A point moved along its own line of sight lands on
// the same pixel, so the picture stays the same, but fingers on bark never sink into it.
uniform float pull = 1.0;

void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * pull;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	TANGENT = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	BINORMAL = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 color = texture(color_map, UV).rgb;
	float skin = smoothstep(0.02, 0.12, color.r - color.b) * (1.0 - orm.b);
	color = mix(color, color * jacket * 2.1, orm.b);
	ALBEDO = color * mix(1.0, 0.58, wet * (1.0 - 0.7 * skin));  // wet cloth goes dark
	NORMAL_MAP = texture(normal_map, UV).rgb;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = mix(orm.g, 0.3, wet * 0.8);
	SPECULAR = 0.4;
	SSS_STRENGTH = 0.25 * skin;
	BACKLIGHT = vec3(0.16, 0.06, 0.04) * skin;  // light through the edges of the fingers
}
