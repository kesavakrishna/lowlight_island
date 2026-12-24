shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
#include "res://world/clouds.gdshaderinc"  // world v7: moving cloud shadows
#include "res://world/nature.gdshaderinc"  // cohesion pass: the shared palette
// World update: the far forest. Merged crown blobs (island.gd build_far_forest) that stand in for every
// tree beyond about 190 m, out to the horizon: leafy speckle, darker undersides, backlit glow.

varying vec3 tint;
varying vec3 world;
varying float underside;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	tint = nature_linear(nature_palette(COLOR.rgb, 1.0));  // vertex colours are sRGB
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	underside = clamp((MODEL_NORMAL_MATRIX * NORMAL).y, -1.0, 1.0);
}

void fragment() {
	float leaves = hash(floor(world * 1.3)) * 0.6 + hash(floor(world * 0.45)) * 0.4;
	float shade = mix(0.42, 1.08, smoothstep(-0.7, 0.8, underside));
	ALBEDO = tint * shade * (0.8 + 0.4 * leaves);
	ALBEDO *= cloud_shade((INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz);  // world v7: cloud shadows
	BACKLIGHT = tint * vec3(0.7, 0.9, 0.4) * 0.6;
	ROUGHNESS = 1.0;
}
