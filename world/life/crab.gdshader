shader_type spatial;
// A crab (world/wildlife.gd). It keeps out of your way, sideways, claws up, and sinks into the sand when you come too
// close. Mesh colour: red is how far out along a leg or claw, green which one. INSTANCE_CUSTOM: two random numbers, and
// how the beach slopes under it.
#include "res://world/life/life.gdshaderinc"
global uniform vec3 intruder;     // where you stand

void vertex() {
	float own = INSTANCE_CUSTOM.r;
	mat3 turn_ = mat3(MODEL_MATRIX);
	vec3 home = MODEL_MATRIX[3].xyz;
	vec2 from = home.xz-intruder.xz;
	float near = length(from);
	float scare = 1.0-smoothstep(1.0, 4.2, near);
	// Now and then it moves of its own accord.
	float stroll = sin(TIME*0.31+own*40.0)+0.5*sin(TIME*0.83+own*70.0);
	float busy = smoothstep(0.35, 0.7, abs(cos(TIME*0.31+own*40.0)));
	vec2 aim = near > 0.01 ? from/near : vec2(1.0, 0.0);
	float idle = own*TAU;
	float flee = atan(-aim.y, aim.x);           // its side goes first
	float heading = idle+atan(sin(flee-idle), cos(flee-idle))*smoothstep(0.02, 0.25, scare);
	vec2 moved = aim*scare*2.6+vec2(cos(idle), -sin(idle))*stroll*0.35*(1.0-scare);
	float legs = max(smoothstep(0.02, 0.1, scare)*(1.0-smoothstep(0.93, 1.0, scare)), busy);
	int which = int(round(COLOR.g*10.0));       // 1 to 8 legs, 9 and more claws
	vec3 p = VERTEX;
	if (which >= 1 && which <= 8) {
		float step_ = TIME*26.0+float(which)*2.4+own*9.0;
		p += vec3(0.014*cos(step_), 0.02*max(sin(step_), 0.0), 0.004*sin(step_))*COLOR.r*legs;
	} else if (which >= 9) {
		p += vec3(0.0, 0.05+0.006*sin(TIME*7.0+own*30.0), 0.01)*COLOR.r*smoothstep(0.1, 0.5, scare);
	}
	p = turned(p, heading);
	float slope = dot(moved, (INSTANCE_CUSTOM.ba-0.5)*2.0);
	vec3 shift = vec3(moved.x, slope-0.035*smoothstep(0.75, 1.0, scare), moved.y);
	VERTEX = p+inverse(turn_)*shift;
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
