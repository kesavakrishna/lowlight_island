shader_type spatial;
render_mode cull_disabled;
// Grass tufts, reeds and cattails (island.add_grass, world/clutter.gd). Cohesion pass: the shared palette,
// wind and distance fade (world/nature.gdshaderinc).
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"
global uniform float soaked;

varying float height;
varying vec3 tint;
varying flat float dry;    // how far down from its tip this one has withered

void vertex() {
	NATURE_LOD_VERTEX
	height = VERTEX.y;
	tint = nature_palette(COLOR.rgb, 0.0);
	tint *= mix(vec3(1.0),vec3(0.58,0.40,0.28),UV.x);
	vec3 origin = MODEL_MATRIX[3].xyz;
	dry = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float lever = max(height, 0.0) * max(height, 0.0) * 1.6 * length(MODEL_MATRIX[1].xyz);
	vec3 push = nature_wind(origin, lever, 0.5);
	mat3 turn_scale = mat3(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz);
	VERTEX += inverse(turn_scale) * push;
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	float fold = 1.0 - 0.21*sin(UV.y*3.14159) + 0.075*UV.y;
	ALBEDO = tint * mix(0.50, 1.06, clamp(height * 1.3, 0.0, 1.0))*fold;
	ALBEDO = mix(ALBEDO, dot(ALBEDO, vec3(0.3, 0.55, 0.15)) * vec3(1.05, 0.84, 0.5), smoothstep(1.05 - 0.8 * dry, 1.25, height));
	ALBEDO *= mix(1.0, 0.7, soaked);
	ALBEDO = nature_linear(ALBEDO);  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	ROUGHNESS = mix(0.8, 0.4, soaked);
	SPECULAR = 0.2;
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0, 1, 0, 0)).xyz, 0.7));
}
