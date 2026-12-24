shader_type spatial;
render_mode cull_disabled, unshaded;  // v9: falling water scatters light itself (lit as a solid sheet it took only the blue sky ambient from behind and read as a flat blue slab)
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
	// v9 (owner: one full curtain): a solid sheet of falling water from side to side. Fine white streaks
	// race down it over a pale green-white body; glassy green where it pours over the lip; churning white
	// where it lands. Only the outer edges wander a little (no holes, notches or gaps between strands).
	vec2 q = vec2(UV.x*40.0, run*0.55-fall_time*1.6);  // tall streaks racing down
	float streak = fall_noise(q)*0.55+fall_noise(q*vec2(2.6, 1.9)+vec2(7.0, 0.0))*0.3+fall_noise(q*vec2(6.0, 3.2)+vec2(3.0, 1.0))*0.15;
	float bands = fall_noise(vec2(UV.x*7.0+sin(UV.y*4.0)*0.25, run*0.6-fall_time*0.9));  // broad brighter and darker sheets
	float ragged = fall_noise(vec2(UV.x*4.0, run*1.5-fall_time*1.2));
	float sides = min(UV.x, 1.0-UV.x);
	float edge = smoothstep(0.0, 0.035+0.05*ragged, sides);
	float glassy = 1.0-smoothstep(0.02, 0.16, UV.y+(ragged-0.5)*0.05);  // the smooth tongue over the lip
	float landing = smoothstep(0.7, 1.0, UV.y+(ragged-0.5)*0.2);
	float white_amount = clamp(0.72+(streak-0.5)*2.6+(bands-0.5)*0.8, 0.0, 1.0);  // mostly white, aerated water with darker streaks
	white_amount = mix(white_amount, 0.25, glassy);
	white_amount = max(white_amount, landing);
	vec3 white = vec3(0.90, 0.95, 0.95);
	vec3 body = vec3(0.56, 0.74, 0.74);
	vec3 lip_colour = vec3(0.24, 0.42, 0.40);
	vec3 colour = mix(mix(body, white, white_amount), lip_colour, glassy*0.7);
	ALBEDO = colour*0.86*mix(1.0, 0.3, night_amount);
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(1.4));
	// Drawn in the opaque pass with cut-out sides: as a see-through surface it was sorted behind the river
	// sheet above the lip and painted over, so the fall barely showed.
	ALPHA = edge;
	ALPHA_SCISSOR_THRESHOLD = 0.5;

}
