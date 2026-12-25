shader_type spatial;
render_mode cull_disabled;
// Moths: pale ones wandering over the grass by day, and a few at night that can't leave a lamp alone.
#include "res://world/life/life.gdshaderinc"
global uniform float night_amount;
global uniform float gloom;
uniform bool at_lamp = false;
instance uniform float gathered = 1.0;   // round their lamp; 0: something has scared them off

vec3 flight(float t, float own, float wide) {
	if (at_lamp) {   // round and round, never the same way twice, and now and then into the glass
		float near = wide*(0.55+0.45*sin(t*0.9+own*3.0));
		return vec3(near*sin(t*2.6+own), 0.16*sin(t*1.9+own*2.0)+0.05*sin(t*7.0), near*cos(t*2.3+own*1.7));
	}
	return vec3(2.2*sin(t*0.4)+0.8*sin(t*0.92+own), 0.5*sin(t*0.7)+0.22*sin(t*3.1+own), 2.0*cos(t*0.32)+0.7*cos(t*0.76+own));
}

void vertex() {
	float own = INSTANCE_CUSTOM.x*TAU;
	float t = TIME+own*20.0;
	float wide = 0.14+0.42*INSTANCE_CUSTOM.y;
	// The wings beat in bursts, about the body (x = 0).
	float beat = sin(TIME*(26.0+6.0*INSTANCE_CUSTOM.y)+own)*(0.75+0.35*sin(t*1.3))+0.25;
	float out_ = abs(VERTEX.x);
	float turn_by = sign(VERTEX.x)*beat;
	VERTEX = vec3(VERTEX.x*cos(beat), VERTEX.y+out_*sin(beat), VERTEX.z);
	NORMAL = vec3(NORMAL.x*cos(turn_by)-NORMAL.y*sin(turn_by), NORMAL.x*sin(turn_by)+NORMAL.y*cos(turn_by), NORMAL.z);
	vec3 here = flight(t, own, wide);
	vec3 way = flight(t+0.05, own, wide)-here;
	float heading = atan(-way.x, -way.z);
	if (at_lamp) {
		here = here*mix(9.0, 1.0, gathered)+vec3(0.0, 1.0-gathered, 0.0);
		VERTEX *= smoothstep(0.0, 0.25, gathered);
	}
	VERTEX = turned(VERTEX, heading)+here;
	NORMAL = turned(NORMAL, heading);
}

void fragment() {
	if (at_lamp ? night_amount < 0.35 : night_amount > 0.6) { discard; }
	eye = 0.0;
	ALBEDO = texture(paint, UV).rgb*(at_lamp ? vec3(1.25) : mix(COLOR.rgb*1.5, vec3(1.2), 0.8*gloom));
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(0.35, 0.3, 0.22);
}
