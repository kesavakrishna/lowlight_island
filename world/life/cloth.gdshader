shader_type spatial;
render_mode cull_back;
// Canvas, nets and strings in the wind (world/cloth.gd): hardly moving on a calm day, snapping in a storm or a hunt.
// Written on each point: which way it can go (COLOR.rgb), how freely (COLOR.a), and for what hangs on a string its own
// rhythm (UV2.x, with UV2.y = 1). It reads water_time, not TIME: the engine redraws every lamp's shadow each frame for a
// material that uses TIME.

global uniform float water_time;
global uniform vec2 wind_dir;
global uniform float wind_strength;   // 1 calm, up to 4.2 in a storm (island.update_light)

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform float loose = 0.1;            // metres the freest point can go in a storm

float gives(vec3 p, vec2 string, float blow) {
	float t = water_time;
	float gust = 0.55 + 0.45 * sin(t * 0.53 + p.x * 0.07) * sin(t * 0.91 + p.z * 0.05);
	if (string.y > 0.5) {
		return (0.12 + 0.88 * blow) * gust * (0.8 * sin(t * 3.9 + string.x * 6.3) + 0.35 * blow * sin(t * 7.7 + string.x * 11.0));
	}
	float along = dot(p.xz, wind_dir);
	float slow = sin(along * 1.7 - t * 1.6 + 1.2 * sin(t * 0.37 + p.x * 0.3));
	float fast = sin(along * 5.3 - t * 9.1 + p.y * 2.7) + 0.5 * sin(along * 9.7 - t * 15.3 + p.y * 4.1);
	return gust * (blow * 0.45 + (0.16 + 0.34 * blow) * slow) + 0.26 * blow * gust * fast;
}

void vertex() {
	float blow = clamp((wind_strength - 1.0) / 3.2, 0.0, 1.0);
	vec3 way = COLOR.rgb * 2.0 - 1.0;
	float far = loose * COLOR.a;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 across = (MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz * 0.08;
	vec3 down = (MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz * 0.08;
	float here = gives(p, UV2, blow);
	VERTEX += way * here * far;
	if (UV2.y < 0.5) {   // the light has to follow the folds
		vec2 rise = vec2(gives(p + across, UV2, blow) - here, gives(p + down, UV2, blow) - here) * far / 0.08;
		NORMAL = normalize(NORMAL - (TANGENT * rise.x + BINORMAL * rise.y) * dot(way, NORMAL));
	}
}

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	ALBEDO = texture(paint, UV).rgb;
	NORMAL_MAP = texture(relief, UV).xyz;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	AO = o.r;
}
