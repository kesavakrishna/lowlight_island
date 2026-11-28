shader_type canvas_item;
// One step of the ripple simulation (water update): a damped wave equation on a grid around the player.
// R = height now, G = height a step ago. The water system runs two of these viewports in turn, each
// reading the other, adds disturbances (steps, strokes, splashes, raindrops, creatures, the raft) and
// shifts the grid as the player moves so ripples stay put in the world.
render_mode unshaded, blend_disabled;

uniform sampler2D previous : filter_nearest, repeat_disable;
uniform vec2 shift = vec2(0.0);     // uv offset when the grid recentres
uniform float texel = 0.00390625;   // 1 / resolution
uniform float damping = 0.985;
uniform int drop_count = 0;
uniform vec4 drops[32];             // uv x, uv y, radius (uv), strength

float height_at(vec2 uv, int channel) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	vec4 c = texture(previous, uv);
	return channel == 0 ? c.r : c.g;
}

uniform bool reset = false;         // the first steps: the buffers start with undefined memory

void fragment() {
	vec2 uv = UV + shift;
	float now = height_at(uv, 0);
	float before = height_at(uv, 1);
	float around = height_at(uv + vec2(texel, 0.0), 0) + height_at(uv - vec2(texel, 0.0), 0)
		+ height_at(uv + vec2(0.0, texel), 0) + height_at(uv - vec2(0.0, texel), 0);
	float next = (around * 0.5 - before) * damping;
	for (int i = 0; i < 32; i++) {
		if (i >= drop_count) break;
		float d = length(UV - drops[i].xy);
		next += drops[i].w * exp(-(d * d) / max(drops[i].z * drops[i].z, 1e-6));
	}
	float edge = smoothstep(0.0, 0.04, min(min(UV.x, UV.y), min(1.0 - UV.x, 1.0 - UV.y)));
	COLOR = reset ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(clamp(next * edge, -2.0, 2.0), now, 0.0, 1.0);
}
