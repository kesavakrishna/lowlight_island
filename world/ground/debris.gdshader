shader_type spatial;
render_mode diffuse_burley, cull_disabled;
// What lies on the ground (the kit props/ground/): dead wood, leaves, roots and what the sea brings in. It fades with the
// plants (world/nature.gd) and darkens in the rain; no two pieces are quite the same shade.
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"

global uniform float soaked;   // 0 on a dry day, 1 in a downpour (story/weather.gd)
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;

varying flat float shade;

void vertex() {
	NATURE_LOD_VERTEX
	shade = 0.8 + 0.4 * fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 matter = texture(orm, UV).rgb;
	ALBEDO = texture(paint, UV).rgb * shade * mix(1.0, 0.55, soaked);
	AO = matter.r;
	ROUGHNESS = mix(matter.g, max(matter.g * 0.5, 0.3), soaked);
	SPECULAR = mix(0.2, 0.4, soaked);
	METALLIC = matter.b;
	NORMAL_MAP = texture(relief, UV).rgb;
}
