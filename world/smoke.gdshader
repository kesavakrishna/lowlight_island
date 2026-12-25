shader_type fog;
// The smoke of a smoke pot (world/smoke.gd): solid in the middle, torn at the edges, always rolling slowly upwards.

uniform sampler3D wisps : repeat_enable, filter_linear;
uniform float age = 0.0;
uniform float thickness = 0.0;
uniform vec3 sky = vec3(0.0);   // the light the sky gives it (fog doesn't get any by itself)
uniform float pale = 1.0;       // how much of the sun, the moon or a flashlight it throws back

void fog() {
	vec3 at = WORLD_POSITION*0.13 - vec3(0.0, age*0.06, 0.0);
	float roll = texture(wisps, at).r*0.55 + texture(wisps, at*2.3 - vec3(0.0, age*0.05, 0.0)).r*0.45;
	roll = smoothstep(0.38, 0.62, roll);
	float deep = -SDF/4.0;   // 0 at the edge, 1 four metres in
	float high = clamp((WORLD_POSITION.y - OBJECT_POSITION.y)/SIZE.y + 0.5, 0.0, 1.0);
	DENSITY = thickness*smoothstep(0.0, 0.2, deep - (1.0 - roll)*0.55);
	ALBEDO = vec3(pale*mix(0.12, 0.7, roll));
	EMISSION = sky*mix(0.2, 1.0, roll)*mix(0.4, 1.0, high);
}
