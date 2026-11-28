shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://world/clouds.gdshaderinc"  // world v7: moving cloud shadows

varying vec2 leaf_uv;
varying vec3 leaf_color;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 1.46 + dot(origin, vec3(0.26, 0.19, 0.32)));
	VERTEX.x += UV.y * UV.y * sway * 0.035;
	leaf_uv = UV;
	leaf_color = COLOR.rgb;
}

void fragment() {
	float midrib = 1.0 - smoothstep(0.015, 0.070, abs(leaf_uv.x - 0.5));
	float tip_light = mix(0.76, 1.09, leaf_uv.y);
	ALBEDO = leaf_uv.x < 0.0 ? vec3(0.19,0.16,0.085) : leaf_color * (tip_light + midrib * 0.12);
	ALBEDO *= cloud_shade((INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz);  // world v7: cloud shadows
	// World update: sunlit leaves glow yellow-green when the light comes through them.
	BACKLIGHT = leaf_color * vec3(0.75, 0.95, 0.45) * 0.85;
	ROUGHNESS = 0.69;
	SPECULAR = 0.26;
}
