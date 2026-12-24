shader_type spatial;
// Coral, sponges and sea grass on the showcase reef (water update). Vertex colour is the shape's own
// shading (base to tip); INSTANCE_CUSTOM.rgb tints each piece, INSTANCE_CUSTOM.a makes it glow at night.
// Caustics play over everything under the water; sea grass sways with the swell.
render_mode diffuse_burley, cull_disabled;

#include "res://water_common.gdshaderinc"

uniform float sway = 0.0;

varying vec3 world;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (sway > 0.0) {
		float bend = VERTEX.y * VERTEX.y * sway;
		VERTEX.x += sin(water_time * 1.3 + base.x * 0.7 + base.z * 0.5) * bend;
		VERTEX.z += cos(water_time * 1.1 + base.z * 0.6) * bend * 0.6;
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = COLOR.rgb * (tint.rgb == vec3(0.0) ? vec3(1.0) : tint.rgb);
	ALBEDO = base;
	ROUGHNESS = 0.78;
	EMISSION = underwater_light(world, base) + base * tint.a * night_amount * 2.2;
}
