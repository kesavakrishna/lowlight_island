// Main menu background (ui/main_menu.gd): the still picture, gently alive. Every motion is small:
//   a slow drift and zoom (pivoting on the menu column, so the buttons stay put),
//   mist rolling across the valleys, glints on the water, the low sun breathing,
//   the hanging vines swaying, the glowing mushrooms pulsing.
// The regions below are fractions of ui/menu_background.png (1672x941).
shader_type canvas_item;

uniform vec2 pivot = vec2(0.14, 0.56);
uniform vec2 sun = vec2(0.4205, 0.2976);
uniform float dim = 0.0;       // the loading view darkens the picture a little
uniform float fade = 1.0;      // the whole picture, shade included, fades out at the end
// The shade over the picture's own drawn menu (picture fractions): a dark band on the left, and nearly
// solid over the drawn menu, so none of its letters show through. In the shader, so it fades with the picture.
uniform vec4 left_band = vec4(0.252, 0.372, 0.72, 0.0);      // solid to x, clear at x, strength
uniform vec4 block = vec4(0.258, 0.324, 0.798, 0.94);   // right edge, top, bottom, strength
uniform float feather = 0.042;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 3.7);
		a *= 0.5;
	}
	return v;
}

float box(vec2 uv, vec4 r, float soft) {  // r = x0, y0, x1, y1
	vec2 a = smoothstep(r.xy - soft, r.xy + soft, uv);
	vec2 b = 1.0 - smoothstep(r.zw - soft, r.zw + soft, uv);
	return a.x * a.y * b.x * b.y;
}

void fragment() {
	float t = TIME;
	// Drift and zoom: 2.5% over about 50 s, and back.
	float zoom = 1.0 + 0.025 * (0.5 - 0.5 * cos(t * 0.125));
	vec2 uv = pivot + (UV - pivot) / zoom + vec2(0.004 * sin(t * 0.05), 0.002 * sin(t * 0.07));
	// Hanging vines (top right) sway a pixel or two, more toward their tips.
	float vines = box(uv, vec4(0.66, 0.0, 1.0, 0.42), 0.04);
	uv.x += vines * sin(t * 0.7 + uv.y * 9.0 + uv.x * 4.0) * 0.0016 * smoothstep(0.0, 0.4, uv.y);
	vec3 c = texture(TEXTURE, uv).rgb;

	// Mist drifting across the valley floors.
	float band = box(uv, vec4(0.22, 0.28, 1.0, 0.9), 0.12);
	float mist = fbm(vec2(uv.x * 3.0 - t * 0.012, uv.y * 7.0 + t * 0.004)) * fbm(vec2(uv.x * 6.0 + t * 0.02, uv.y * 11.0));
	c += vec3(0.62, 0.68, 0.78) * smoothstep(0.18, 0.5, mist) * 0.11 * band;

	// Glints on the lagoon where it already shines.
	float water = box(uv, vec4(0.38, 0.36, 0.78, 0.66), 0.03);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float glint = step(0.985, noise(vec2(uv.x * 900.0, uv.y * 240.0 + t * 1.6))) * smoothstep(0.45, 0.8, lum);
	c += vec3(1.0, 0.86, 0.66) * glint * water * 0.35;

	// The sun breathes.
	vec2 d = (uv - sun) * vec2(1.777, 1.0);
	float glow = exp(-dot(d, d) * 90.0);
	c += vec3(1.0, 0.68, 0.36) * glow * (0.07 + 0.04 * sin(t * 0.6));

	// Glowing mushrooms (bottom right) pulse softly.
	float caps = box(uv, vec4(0.68, 0.6, 1.0, 0.85), 0.02);
	float cyan = smoothstep(0.08, 0.25, c.b - c.r) * smoothstep(0.05, 0.2, c.g - c.r);
	c *= 1.0 + caps * cyan * (0.18 + 0.14 * sin(t * 1.3 + uv.x * 20.0));

	c *= 1.0 - dim;
	vec3 dark = vec3(0.04, 0.07, 0.1);
	c = mix(c, dark, left_band.z * (1.0 - smoothstep(left_band.x, left_band.y, uv.x)));
	float inside = (1.0 - smoothstep(block.x, block.x + feather, uv.x))
		* smoothstep(block.y - feather * 1.8, block.y, uv.y) * (1.0 - smoothstep(block.z, block.z + feather * 1.8, uv.y));
	c = mix(c, vec3(0.035, 0.06, 0.085), block.w * inside);
	COLOR = vec4(c, fade);
}
