shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, blend_add, depth_draw_never;
// A bolt of lightning (world/storm.gd). UV.x runs across it, UV.y is how bright this branch is.
uniform float glow = 1.0;

void fragment() {
	float core = 1.0 - smoothstep(0.0, 0.35, abs(UV.x - 0.5) * 2.0);
	float halo = pow(1.0 - abs(UV.x - 0.5) * 2.0, 3.0);
	ALBEDO = (vec3(1.0) * core * 7.0 + vec3(0.35, 0.45, 1.0) * halo * 1.4) * UV.y * glow;
}
