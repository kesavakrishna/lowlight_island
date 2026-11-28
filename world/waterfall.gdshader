shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;
// World v7: a waterfall's falling sheet (island.gd build_fresh_water). Both faces read the same: white
// water streaming down (UV.y runs from the lip, 0, to the pool, 1), thinner and broken at the edges and the
// lip, densest where it lands. Lit like everything else, so it dims at dusk and night.
#include "res://world/clouds.gdshaderinc"
global uniform float night_amount;

float fall_hash(vec2 c) {
	return fract(sin(dot(c, vec2(41.3, 289.1)))*15731.743);
}

float fall_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(fall_hash(i), fall_hash(i+vec2(1.0, 0.0)), f.x), mix(fall_hash(i+vec2(0.0, 1.0)), fall_hash(i+vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// Streaks: stretched noise scrolling down, faster lower down as the water accelerates.
	float speed = 1.2+2.4*UV.y;
	vec2 q = vec2(UV.x*26.0, UV.y*3.0-TIME*speed);
	float streak = fall_noise(q)*0.6+fall_noise(q*vec2(2.3, 1.7)+vec2(7.0, 0.0))*0.4;
	float edge = smoothstep(0.0, 0.12, UV.x)*smoothstep(1.0, 0.88, UV.x);
	float body = mix(0.55, 1.0, smoothstep(0.0, 0.25, UV.y));
	float cover = clamp(smoothstep(0.25, 0.7, streak)*edge*body+0.25*edge, 0.0, 1.0);
	vec3 white = vec3(0.86, 0.92, 0.93);
	vec3 deep = vec3(0.28, 0.48, 0.47);
	ALBEDO = mix(deep, white, smoothstep(0.35, 0.8, streak))*mix(1.0, 0.35, night_amount);
	ALBEDO *= cloud_shade((INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz);
	ALPHA = cover*0.92;
	ROUGHNESS = 0.35;
}
