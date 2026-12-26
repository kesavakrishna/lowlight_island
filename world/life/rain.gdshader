shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled, skip_vertex_transform;
// Falling rain (world/storm.gd). Each streak has its own place in a box that goes along with the camera, and wraps round
// in it: the drops stay put in the world while you walk through them. Your flashlight and the lamps show it up.
global uniform vec2 wind_dir;
uniform float heavy = 1.0;       // how much of it falls
uniform float slant = 3.0;       // how fast the wind carries it (m/s)
uniform mat4 house = mat4(0.0);  // from the world to the house nearest to you, a box from -1 to 1: no rain falls in there
const vec3 BOX = vec3(26.0, 15.0, 26.0);

varying float along;
varying float faint;

void vertex() {
	vec3 own = fract(sin(float(INSTANCE_ID + 1) * vec3(12.9898, 78.233, 37.719)) * vec3(43758.5453, 24634.6345, 56445.2345));
	vec3 fall = vec3(wind_dir.x * slant, -17.0 - 5.0 * own.y, wind_dir.y * slant);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 middle = eye - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 9.0, 0.0)).xyz * vec3(1.0, 0.2, 1.0) + vec3(0.0, 2.0, 0.0);  // most of it where you look
	vec3 p = mod(own * BOX * 7.0 + fall * TIME - middle, BOX) - BOX * 0.5 + middle;
	vec3 to = p - eye;
	float far = length(to);
	vec3 way = normalize(fall);
	vec3 side = normalize(cross(way, to));
	float pixel = 2.0 * far / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float wide = max(0.004 + 0.001 * far, 1.5 * pixel);   // thinner than a pixel, a streak breaks up into dashes
	p += side * VERTEX.x * wide - way * VERTEX.y * 0.55;
	vec4 inside = house * vec4(p, 1.0);
	bool dry = inside.w > 0.5 && all(lessThan(abs(inside.xyz), vec3(1.0)));
	along = VERTEX.y;
	faint = smoothstep(0.35, 1.2, far) * (1.0 - smoothstep(9.0, 15.0, far)) * (0.004 + 0.001 * far) / wide;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(-to, 0.0)).xyz);
	if (dry || own.z > heavy) {
		VERTEX = vec3(0.0, 0.0, 10.0);  // behind you
	}
}

void fragment() {
	ALBEDO = vec3(0.62, 0.68, 0.72);
	ALPHA = 0.34 * faint * smoothstep(0.0, 0.25, along) * (1.0 - smoothstep(0.7, 1.0, along));
}

// Water takes the light from any side.
void light() {
	DIFFUSE_LIGHT += (LIGHT_IS_DIRECTIONAL ? 0.8 : 2.4) * ATTENUATION * LIGHT_COLOR / PI;  // a lamp's beam is full of it
}
