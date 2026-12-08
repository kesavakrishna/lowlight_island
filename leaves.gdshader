shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
// The earlier build's leaf sprays (island.build_vegetation). Cohesion pass: the shared palette, wind,
// distance fade and leaf light (world/nature.gdshaderinc), matte like every other leaf (was a slight sheen).
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"

varying vec2 leaf_uv;
varying vec3 leaf_color;

void vertex() {
	NATURE_LOD_VERTEX
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 push = nature_wind(origin, UV.y * UV.y * 1.2, 1.0);
	mat3 turn_scale = mat3(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz);
	VERTEX += transpose(turn_scale) * push / max(dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz), 0.0001);
	leaf_uv = UV;
	leaf_color = nature_palette(COLOR.rgb, 1.0);
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	float midrib = 1.0 - smoothstep(0.015, 0.070, abs(leaf_uv.x - 0.5));
	float tip_light = mix(0.82, 1.05, leaf_uv.y);
	ALBEDO = leaf_uv.x < 0.0 ? vec3(0.19,0.16,0.085) : leaf_color * (tip_light + midrib * 0.08);
	ALBEDO = nature_linear(ALBEDO);  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	BACKLIGHT = nature_backlight(leaf_color);
	ROUGHNESS = 0.8;
}
