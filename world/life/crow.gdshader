shader_type spatial;
render_mode cull_disabled;
// A crow (world/wildlife.gd). It sits, looks about and pecks, until the flock goes up; or it wheels over a place where
// people died. Mesh colour: red is how far out along a wing, blue a leg. INSTANCE_CUSTOM: its own two random numbers.
#include "res://world/life/life.gdshaderinc"
global uniform float night_amount;
uniform bool circling = false;
instance uniform float fled = -1.0;      // seconds since the flock went up; below 0 it sits
instance uniform vec3 away = vec3(0.0);  // the way it goes

// Where it is, `t` seconds after it went up: away from whatever scared it, up over the trees, round and round over the
// place for a while, so that you can see it from far off, and then away.
vec3 risen(float t, float own, float other) {
	float spin = other > 0.5 ? 0.5 : -0.5;
	float climb = t*t/(t+0.9);
	vec3 round_ = turned(normalize(away+vec3(0.0001, 0.0, 0.0)), (own-0.5)*2.8+spin*t)*(12.0+11.0*fract(own*7.0))*(1.0-exp(-climb*0.36));
	float off = max(t-8.0, 0.0);
	return round_+away*off*off*0.8+vec3(0.0, (16.0+11.0*other)*(1.0-exp(-climb*0.26))+0.6*sin(t*2.1+own*9.0)*min(t*0.5, 1.0), 0.0);
}

vec3 tilted(vec3 p, float angle) {       // the head up
	return vec3(p.x, p.y*cos(angle)-p.z*sin(angle), p.y*sin(angle)+p.z*cos(angle));
}

void vertex() {
	float own = INSTANCE_CUSTOM.r, other = INSTANCE_CUSTOM.g;
	float t = max(fled-own*0.6, 0.0);    // not all of them at once
	float up = circling ? 1.0 : smoothstep(0.0, 0.16, t);
	float side = sign(VERTEX.x), out_ = COLOR.r;
	// Sitting: wings folded along the body, breast up, now and then a peck or a jump of the head.
	vec3 seated = VERTEX;
	if (out_ > 0.0) {
		seated = vec3(side*(0.05-0.026*out_), 0.03-(VERTEX.z+0.09)*0.5*(1.0-0.55*out_), -0.07+0.32*out_+0.35*VERTEX.z);
	}
	float beat = sin(TIME*(0.5+own)+own*50.0);
	float peck = smoothstep(0.55, 0.75, beat)*(0.5+0.5*sin(TIME*9.0+own*20.0));
	seated = COLOR.b > 0.5 ? seated : tilted(seated, mix(0.62, -0.5, peck));
	// Flying: the wing beats about the shoulder and its tip comes after.
	float pace = circling ? 7.0+2.0*own : mix(21.0, 12.0, smoothstep(0.5, 3.0, t));
	float glide = circling ? smoothstep(-0.2, 0.6, sin(TIME*0.35+own*40.0)) : 0.0;
	float swing = mix(circling ? 0.45 : 0.85, 0.1, glide)*sin(TIME*pace+own*30.0-out_*1.3)+0.12+0.1*glide;
	float reach = abs(VERTEX.x)-0.026;
	vec3 flying = VERTEX;
	if (out_ > 0.0) {
		flying = vec3(side*(0.026+reach*cos(swing)), VERTEX.y+reach*sin(swing), VERTEX.z);
	}
	flying *= COLOR.b > 0.5 ? 0.0 : 1.0;  // legs drawn up
	vec3 way = vec3(0.0);
	float heading = other*TAU+0.9*(floor(fract(TIME*(0.13+0.1*own)+own*9.0)*3.0)-1.0);
	if (circling) {
		float round_ = (own > 0.5 ? 1.0 : -1.0)*TIME*(0.16+0.1*other)+own*TAU*5.0;
		float wide = 9.0+13.0*other+2.0*sin(TIME*0.21+own*30.0);
		way = vec3(cos(round_)*wide, 5.0*sin(own*40.0)+1.2*sin(TIME*0.4+own*20.0), sin(round_)*wide);
		vec3 on = vec3(-sin(round_), 0.0, cos(round_))*(own > 0.5 ? 1.0 : -1.0);
		heading = atan(-on.x, -on.z);
	} else if (t > 0.0) {
		way = risen(t, own, other);
		vec3 go = risen(t+0.05, own, other)-way;
		heading = mix(heading, atan(-go.x, -go.z), up);
		flying = tilted(flying, 0.75*atan(go.y, length(go.xz)));
	}
	vec3 pose = turned(mix(seated, flying, up), heading);
	float left = circling ? 1.0-smoothstep(0.25, 0.5, night_amount) : 1.0-smoothstep(16.0, 19.0, t);  // out of sight
	VERTEX = pose*left+way;
	NORMAL = turned(NORMAL, heading);
	TANGENT = turned(TANGENT, heading);
}

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	eye = o.b;
	ALBEDO = texture(paint, UV).rgb;
	NORMAL_MAP = texture(relief, UV).xyz;
	ROUGHNESS = o.g;
}
