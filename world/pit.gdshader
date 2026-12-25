shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The sinkhole's shaft (story/sites.gd). It is only a skin on the ground: for each point of it, this works out where your
// line of sight would meet the wall of a real shaft, and paints that bit of wall. The deeper, the darker.

uniform vec3 middle;
uniform float radius;

varying vec3 at;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y)*q.z);
}

float bumps(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f*f*(3.0 - 2.0*f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX*vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 look = normalize(at - CAMERA_POSITION_WORLD);
	vec2 from = at.xz - middle.xz;
	// |from + look.xz * t| = radius
	float a = max(dot(look.xz, look.xz), 0.0001);
	float b = dot(from, look.xz);
	float t = (-b + sqrt(max(b*b - a*(dot(from, from) - radius*radius), 0.0)))/a;
	vec3 wall = at + look*t;
	float down = at.y - wall.y;
	float round_it = atan(wall.z - middle.z, wall.x - middle.x)*radius;
	float layers = bumps(vec2(round_it*0.35, wall.y*2.6))*0.6 + bumps(vec2(round_it*1.6, wall.y*3.7))*0.4;
	vec3 stone = mix(vec3(0.10, 0.09, 0.075), vec3(0.34, 0.31, 0.26), layers);
	ALBEDO = pow(stone*exp(-down*0.55), vec3(2.2));
	ROUGHNESS = 1.0;
}
