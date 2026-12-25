// What the small animals share (world/critters.gd): the paint of the "life" kit, and eyes that throw your flashlight
// straight back at you, as real ones do in the dark. In the ORM picture the blue channel marks those eyes.
uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap;
varying float eye;

vec3 turned(vec3 p, float angle) {
	float s = sin(angle), c = cos(angle);
	return vec3(p.x*c+p.z*s, p.y, p.z*c-p.x*s);
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0)*ATTENUATION*LIGHT_COLOR/PI;
	vec3 between = normalize(LIGHT+VIEW);
	float shine = pow(max(dot(NORMAL, between), 0.0), mix(90.0, 9.0, ROUGHNESS));
	SPECULAR_LIGHT += shine*(1.0-ROUGHNESS)*0.3*ATTENUATION*LIGHT_COLOR/PI;
	// Only a light held close to your own eyes comes back.
	SPECULAR_LIGHT += vec3(0.75, 1.0, 0.7)*eye*pow(max(dot(LIGHT, VIEW), 0.0), 60.0)*ATTENUATION*LIGHT_COLOR/PI;
}
