shader_type spatial;
// Full-screen underwater view (water update, phase 3), on a quad the water system shows while the camera
// is below the surface. Colour fades with distance by channel (red first, so everything turns blue or
// green), light shafts fall from the waves above, and the picture wobbles slightly.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://water_common.gdshaderinc"

global uniform float gloom;  // island.gd GLOOM
uniform float clarity = 30.0;
uniform vec4 fog_color : source_color = vec4(0.03, 0.2, 0.34, 1.0);
uniform float surface_y = 0.0;      // the water surface above the camera
uniform float shafts = 1.0;         // 0 on the Low preset
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV + vec2(sin(SCREEN_UV.y * 24.0 + water_time * 2.1), cos(SCREEN_UV.x * 19.0 + water_time * 1.7)) * 0.0022;
	uv = clamp(uv, vec2(0.001), vec2(0.999));
	float raw = texture(scene_depth, uv).r;
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, raw, 1.0);
	view_pos.xyz /= view_pos.w;
	float dist = min(length(view_pos.xyz), 400.0);
	vec3 absorb = mix(vec3(0.45, 0.065, 0.045), vec3(0.3, 0.065, 0.075), gloom) * (30.0 / clarity);  // mud takes the blue as well
	vec3 transmit = exp(-absorb * dist * 0.55);  // about 30 m to fade out in the clear sea
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float daylight = mix(1.0, 0.22, night_amount) * exp(-max(surface_y - cam.y, 0.0) * 0.13 * gloom);  // darker the deeper you go
	vec3 fog = fog_color.rgb * daylight;
	vec3 col = texture(scene_color, uv).rgb * transmit + fog * (vec3(1.0) - transmit);
	// Light shafts: march a few steps along the view ray and gather light falling through the waves.
	if (shafts > 0.0 && sun_light.r + sun_light.g > 0.05) {
		vec3 dir = normalize((INV_VIEW_MATRIX * vec4(view_pos.xyz, 0.0)).xyz);
		float reach = min(dist, 28.0);
		float gathered = 0.0;
		for (int i = 0; i < 10; i++) {
			float s = (float(i) + 0.5) / 10.0 * reach;
			vec3 w = cam + dir * s;
			float below = max(surface_y - w.y, 0.0);
			vec2 at = w.xz + sun_dir.xz / max(sun_dir.y, 0.3) * below;
			float beam = caustic_pattern(at * 0.35, water_time * 0.5);
			gathered += beam * exp(-s / clarity) * exp(-below / 14.0);
		}
		col += sun_light.rgb * vec3(0.55, 0.85, 1.0) * gathered / 10.0 * mix(0.55, 0.2, gloom) * shafts;
	}
	ALBEDO = col;
}
