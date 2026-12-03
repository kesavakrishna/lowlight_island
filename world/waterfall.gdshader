shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// World v7: a waterfall's falling sheet (island.gd build_fresh_water). Both faces read the same: white
// water streaming down (UV.y runs from the lip, 0, to the pool, 1), thinner and broken at the edges and the
// lip, densest where it lands. Lit like everything else, so it dims at dusk and night.
#include "res://world/clouds.gdshaderinc"
global uniform float night_amount;

// v9: the sine-free hash of terrain.gdshader; sin() of the growing scroll offset lost precision and broke
// the strands into hard grey blocks.
float fall_hash(vec2 c) {
	vec3 p3 = fract(vec3(c.xyx)*0.1031);
	p3 += dot(p3, p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}

float fall_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(fall_hash(i), fall_hash(i+vec2(1.0, 0.0)), f.x), mix(fall_hash(i+vec2(0.0, 1.0)), fall_hash(i+vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// Streaks: stretched noise scrolling down, faster lower down as the water accelerates.
	// v9: the acceleration is in the distance along the fall (stretched lower down), not in the time: time
	// multiplied by a speed that changes down the sheet turned the streaks into fine horizontal bands after
	// a minute of play, so the fall read as flat water.
	float run = UV.y*1.6+UV.y*UV.y*2.4;
	float fall_time = mod(TIME, 2000.0);
	vec2 q = vec2(UV.x*26.0, run*1.2-fall_time*1.9);
	float streak = fall_noise(q)*0.6+fall_noise(q*vec2(2.3, 1.7)+vec2(7.0, 0.0))*0.4;
	// v8: separate ragged strands with gaps between them, never a flat sheet: each side wanders in and out,
	// the lip is thin and clear, and the water breaks into white spray where it lands.
	float ragged = fall_noise(vec2(UV.x*5.0, run*2.0-fall_time*1.3));
	float sides = min(UV.x, 1.0-UV.x);
	float edge = smoothstep(0.02+0.2*ragged, 0.16+0.26*ragged, sides);
	float ropes = fall_noise(vec2(UV.x*9.0+sin(UV.y*5.0)*0.35, UV.y*0.8-TIME*0.35));  // broad strands and gaps
	float body = mix(0.45, 1.0, smoothstep(0.0, 0.3, UV.y));
	float landing = smoothstep(0.72, 1.0, UV.y+(ragged-0.5)*0.25);
	// v9: a full body of water between the strands (it was mostly see-through, so the fall hardly showed):
	// green-blue glassy water where it is thin, white where the strands are, densest where it lands.
	float strands = clamp(smoothstep(0.3, 0.7, streak*0.55+ropes*0.45)*body+landing*0.8, 0.0, 1.0);
	float lip = smoothstep(0.0, 0.12, UV.y+(ragged-0.5)*0.06);
	vec3 white = vec3(0.90, 0.95, 0.95);
	vec3 deep = vec3(0.26, 0.46, 0.46);
	ALBEDO = mix(deep, white, clamp(smoothstep(0.25, 0.62, streak)*0.8+strands*0.6+landing*0.8, 0.0, 1.0))*mix(1.0, 0.35, night_amount);
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(1.4));
	// Drawn in the opaque pass with ragged cut-out edges: as a see-through surface it was sorted behind the
	// river sheet above the lip and painted over, so the fall barely showed.
	ALPHA = edge*mix(0.8, 1.0, strands)*mix(0.7, 1.0, lip);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.35;
}
