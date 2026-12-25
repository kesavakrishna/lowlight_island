shader_type spatial;
render_mode cull_disabled;
// A fish, up and down its own stretch of water on a long oval, bending as it swims.
#include "res://world/life/life.gdshaderinc"

void vertex() {
	float own = INSTANCE_CUSTOM.x*TAU;
	float reach = 0.8+2.0*INSTANCE_CUSTOM.y;
	float along = TIME*0.36/reach*1.6+own;
	VERTEX.x += sin(VERTEX.z*17.0-TIME*8.5+own)*0.022*smoothstep(-0.09, 0.13, VERTEX.z);
	vec3 way = normalize(vec3(0.34*cos(along), 0.0, -reach*sin(along)));
	float heading = atan(-way.x, -way.z);
	VERTEX = turned(VERTEX, heading)+vec3(0.34*sin(along), 0.05*sin(along*1.7+own), reach*cos(along));
	NORMAL = turned(NORMAL, heading);
	TANGENT = turned(TANGENT, heading);
}

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	eye = o.b;
	ALBEDO = texture(paint, UV).rgb*mix(vec3(0.75, 0.8, 0.72), vec3(1.15, 1.05, 0.95), COLOR.r);
	NORMAL_MAP = texture(relief, UV).xyz;
	ROUGHNESS = o.g;
}
