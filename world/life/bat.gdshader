shader_type spatial;
render_mode cull_disabled;
// A bat (world/wildlife.gd). It hangs from a ceiling until something wakes them all; then they pour out past you, along
// `way`, to the open. The ones outside hunt over the clearings all night (`hunting`).
#include "res://world/life/life.gdshaderinc"
global uniform float night_amount;
uniform bool hunting = false;
instance uniform float fled = -1.0;   // seconds since they woke; below 0 they hang
uniform vec3 way[10];                 // the way out, from where they hang to the open sky
uniform int turns = 0;
uniform float spread = 1.5;           // seconds between the first and the last

vec3 along(float far) {
	for (int i = 1; i < turns; i++) {
		float leg = distance(way[i-1], way[i]);
		if (far < leg) {
			return mix(way[i-1], way[i], far/leg);
		}
		far -= leg;
	}
	return way[turns-1]+normalize(way[turns-1]-way[turns-2])*far;
}

void vertex() {
	float own = INSTANCE_CUSTOM.r, other = INSTANCE_CUSTOM.g;
	float t = max(fled-own*spread, 0.0);
	float up = hunting ? 1.0 : smoothstep(0.0, 0.25, t);
	float side = sign(VERTEX.x), out_ = COLOR.r;
	// Hanging: upside down, wrapped in its wings, never quite still.
	vec3 asleep = VERTEX;
	if (out_ > 0.0) {
		asleep = vec3(side*(0.021-0.014*out_), VERTEX.y-0.012+0.02*out_, VERTEX.z*0.8+0.012*sin(out_*3.0));
	}
	asleep = vec3(asleep.x+0.0015*sin(TIME*31.0+own*40.0)*step(0.9, sin(TIME*0.8+own*30.0)), asleep.z, -asleep.y);
	float swing = 1.05*sin(TIME*(58.0+12.0*own)+own*30.0-out_*1.2)+0.15;
	float reach = abs(VERTEX.x)-0.012;
	vec3 flying = VERTEX;
	if (out_ > 0.0) {
		flying = vec3(side*(0.012+reach*cos(swing)), VERTEX.y+reach*sin(swing), VERTEX.z);
	}
	vec3 seat = MODEL_MATRIX[3].xyz;
	vec3 here = vec3(0.0), next = vec3(0.0, 0.0, -1.0);
	float seen = 1.0;
	if (hunting) {
		float c = TIME*(0.9+0.5*own)+own*60.0;
		here = vec3(5.5*sin(c)+1.6*sin(c*2.7+1.0), 1.3*sin(c*1.3)+0.7*sin(c*4.1), 5.0*cos(c*0.83)+1.4*sin(c*3.3));
		c += 0.06;
		next = vec3(5.5*sin(c)+1.6*sin(c*2.7+1.0), 1.3*sin(c*1.3)+0.7*sin(c*4.1), 5.0*cos(c*0.83)+1.4*sin(c*3.3))-here;
		seen = smoothstep(0.5, 0.8, night_amount);
	} else if (t > 0.0) {
		float far = 6.5*t;
		vec3 loose = vec3(sin(t*5.0+own*30.0), 0.55*sin(t*7.0+own*50.0), cos(t*4.3+other*40.0))*0.55;
		here = mix(vec3(0.0), along(far)+loose-seat, smoothstep(0.0, 0.7, t));
		next = along(far+0.6)-along(far)+0.4*vec3(cos(t*5.0+own*30.0), 0.0, -sin(t*4.3+other*40.0));
		seen = 1.0-smoothstep(12.0, 14.0, t);
	}
	float heading = atan(-next.x, -next.z);
	mat3 inside = inverse(mat3(MODEL_MATRIX));   // (the way out is measured in the world)
	VERTEX = mix(turned(asleep, own*TAU), turned(flying, heading), up)*seen+inside*here;
	NORMAL = up > 0.5 ? turned(NORMAL, heading) : NORMAL;
}

void fragment() {
	eye = 0.0;
	ALBEDO = texture(paint, UV).rgb;
	ROUGHNESS = 0.8;
	BACKLIGHT = vec3(0.3, 0.09, 0.05);   // a lamp shines red through the skin of the wings
}
