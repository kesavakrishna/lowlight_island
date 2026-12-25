shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
// Everything that lies or grows on the seabed (props/sea/, placed by world/reef.gd). Weed and nets give with the swell:
// the further from their foot, the further they go. Each piece has its own shade (INSTANCE_CUSTOM.r).

#include "res://water_common.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform float sway = 0.0;       // metres, for what is 4 m above its foot

varying vec3 at;
varying float shade;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float up = max(VERTEX.y-foot.y, 0.0);
	float t = water_time*0.55+foot.x*0.23+foot.z*0.17-up*0.4;
	vec2 pull = vec2(sin(t)+0.4*sin(t*2.3+1.0), 0.7*cos(t*0.8)+0.3*sin(t*1.9))*sway*up*up/16.0;
	VERTEX += vec3(pull.x, -0.12*length(pull), pull.y);
	at = VERTEX;
	shade = INSTANCE_CUSTOM.r > 0.0 ? INSTANCE_CUSTOM.r : 1.0;
}

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	ALBEDO = texture(paint, UV).rgb*shade;
	NORMAL_MAP = texture(relief, UV).xyz;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	AO = o.r;
	EMISSION = underwater_light(at, ALBEDO);
}
