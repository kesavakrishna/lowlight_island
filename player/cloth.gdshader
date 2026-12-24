// The passenger's clothes and shoes (player/build_passenger.gd): MakeHuman's fabric textures, softened and
// matte, with a soft sheen at grazing angles (light catching the weave) and travel dirt low down.
//   COLOR.g: dust gathering toward the ground (hems, knees, shoes)
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap;
uniform float normal_strength = 0.0;
uniform float ao_strength = 0.0;
uniform float soften = 0.8;
uniform float wear = 0.5;             // crash dirt and island dust
uniform float wet = 0.0;
uniform float pull = 1.0;

varying vec3 bake;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	bake = COLOR.rgb;
	// Written every time: once a shader writes POSITION anywhere, Godot no longer fills it in itself.
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(view.xyz * pull, 1.0);
}

void fragment() {
	vec3 c = texture(albedo_tex, UV, soften).rgb;
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(lum), c, 0.88);
	float blotch = noise(UV * 40.0) * 0.6 + noise(UV * 140.0) * 0.4;
	float dust = wear * smoothstep(0.3, 0.8, bake.g * 0.9 + blotch * 0.5 - 0.15);
	c = mix(c, vec3(0.42, 0.36, 0.28), dust * 0.45);
	c *= 1.0 - wet * 0.3;
	float ao = mix(1.0, texture(ao_tex, UV).r, ao_strength);
	ALBEDO = c * mix(0.75, 1.0, ao);
	if (normal_strength > 0.0) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	ROUGHNESS = mix(0.88, 0.6, wet);
	SPECULAR = 0.25;
	// Fabric sheen: a soft, slightly lighter rim.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO += c * rim * 0.12;
	AO = ao;
}
