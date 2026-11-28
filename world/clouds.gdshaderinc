// World v7: moving cloud shadows over the land, grass and foliage. Broad soft patches a few hundred metres
// across drift slowly with the wind; `cloud_light` (a global set in island.gd update_light) is 1 in full
// daylight and 0 at night, so the shadows fade out at dusk. Include once per shader; call
// cloud_shade(world position) and multiply the albedo by it.
#ifndef LOWLIGHT_CLOUDS
#define LOWLIGHT_CLOUDS
global uniform float cloud_light;

float cloud_hash(vec2 c) {
	return fract(sin(dot(c, vec2(269.5, 183.3)))*43758.5453);
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(cloud_hash(i), cloud_hash(i+vec2(1.0, 0.0)), f.x), mix(cloud_hash(i+vec2(0.0, 1.0)), cloud_hash(i+vec2(1.0, 1.0)), f.x), f.y);
}

float cloud_shade(vec3 world) {
	vec2 q = world.xz*0.0042+TIME*vec2(0.0065, 0.0028);
	float c = cloud_noise(q)*0.65+cloud_noise(q*2.7+vec2(3.1, 7.7))*0.35;
	float shadow = smoothstep(0.52, 0.7, c);
	return 1.0-0.3*shadow*cloud_light;
}
#endif
