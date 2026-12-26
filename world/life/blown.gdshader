shader_type spatial;
render_mode cull_disabled, specular_disabled, skip_vertex_transform;
// Leaves torn loose by the wind (world/storm.gd), in a box that goes along with the camera.
global uniform vec2 wind_dir;
uniform float many = 1.0;
const vec3 BOX = vec3(34.0, 9.0, 34.0);
varying flat vec3 colour;

void vertex() {
	vec3 own = fract(sin(float(INSTANCE_ID + 1) * vec3(12.9898, 78.233, 37.719)) * vec3(43758.5453, 24634.6345, 56445.2345));
	float t = TIME * (0.8 + 0.4 * own.y);
	vec3 fly = vec3(wind_dir.x * 9.0, -0.9, wind_dir.y * 9.0) * t;
	fly += vec3(sin(t * 1.7 + own.x * 20.0), 0.8 * sin(t * 2.3 + own.y * 20.0), cos(t * 1.4 + own.z * 20.0));  // tumbling
	vec3 middle = CAMERA_POSITION_WORLD + vec3(0.0, 1.5, 0.0);
	vec3 p = mod(own * BOX * 7.0 + fly - middle, BOX) - BOX * 0.5 + middle;
	float a = t * 7.0 + own.x * 6.28, b = t * 5.0 + own.z * 6.28;
	mat3 turn = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a))) * mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(b), sin(b)), vec3(0.0, -sin(b), cos(b)));
	float size = own.z > many ? 0.0 : 0.05 + 0.07 * fract(own.y * 7.0);
	VERTEX = (VIEW_MATRIX * vec4(p + turn * VERTEX * size, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(turn * NORMAL, 0.0)).xyz);
	colour = mix(vec3(0.05, 0.035, 0.015), vec3(0.05, 0.06, 0.02), step(0.6, own.x));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (abs(p.y) > 0.62 * (1.0 - p.x * p.x)) {
		discard;
	}
	ALBEDO = colour;
	ROUGHNESS = 0.6;
}
