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
	// v8: separate ragged strands with gaps between them, never a flat sheet: each side wanders in and out,
	// the lip is thin and clear, and the water breaks into white spray where it lands.
	float ragged = fall_noise(vec2(UV.x*5.0, UV.y*5.0-TIME*speed*0.7));
	float sides = min(UV.x, 1.0-UV.x);
	float edge = smoothstep(0.02+0.2*ragged, 0.16+0.26*ragged, sides);
	float ropes = fall_noise(vec2(UV.x*9.0+sin(UV.y*5.0)*0.35, UV.y*0.8-TIME*0.35));  // broad strands and gaps
	float body = mix(0.45, 1.0, smoothstep(0.0, 0.3, UV.y));
	float landing = smoothstep(0.72, 1.0, UV.y+(ragged-0.5)*0.25);
	float cover = clamp(smoothstep(0.34, 0.72, streak*0.55+ropes*0.45)*body+landing*0.7, 0.0, 1.0)*edge;
	vec3 white = vec3(0.90, 0.95, 0.95);
	vec3 deep = vec3(0.20, 0.40, 0.40);
	ALBEDO = mix(deep, white, clamp(smoothstep(0.38, 0.78, streak)+landing*0.8, 0.0, 1.0))*mix(1.0, 0.35, night_amount);
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(1.4));
	ALPHA = cover*0.9;
	ROUGHNESS = 0.35;
}
