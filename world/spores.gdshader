shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;  // (the mist would light up the whole square, day and night)
// v9: glowing spores drifting round the glowing plants at night (world/night_glow.gd build_spores).
global uniform float night_glow;
varying vec3 colour;
varying float pulse;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = dot(origin, vec3(1.7, 0.9, 1.3));
	vec3 wander = vec3(sin(TIME * 0.31 + phase), sin(TIME * 0.23 + phase * 1.3) * 0.6, cos(TIME * 0.27 + phase * 0.7)) * 0.35;
	pulse = 0.55 + 0.45 * sin(TIME * 1.1 + phase * 3.0);
	colour = COLOR.rgb;
	// Face the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(origin + wander, 1.0));
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float dot_light = exp(-r * r * 5.0);
	ALBEDO = colour * dot_light * pulse * night_glow * 3.0;
	ALPHA = 1.0;
}
