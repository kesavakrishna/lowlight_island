// Main menu background (ui/main_menu.gd): the lighthouse at night, gently alive. Every motion is small: a slow drift
// and zoom (pivoting on the menu column, so the buttons stay put), mist over the ground, glints on the sea.
// Now and then the lamp flashes three times and goes dark, as it did when your plane came down. The first flash shows
// nobody. The second shows someone.
// The regions below are fractions of ui/menu_background.png (1672x941).
shader_type canvas_item;

uniform vec2 pivot = vec2(0.14, 0.56);
uniform float dim = 0.0;       // the loading view darkens the picture a little
uniform float fade = 1.0;      // the whole picture fades out at the end
uniform vec2 left_band = vec2(0.1, 0.46);  // darkest up to x, clear at y: the buttons stand on it
uniform float sea_line = 0.62;             // where the sea begins, from the top
uniform sampler2D flash_1;                 // the same view with the lamp lit
uniform sampler2D flash_2;
uniform sampler2D flash_3;

const float FIRST = 7.0;       // seconds before the first set of flashes,
const float EVERY = 31.0;      // and from one set to the next
const float APART = 1.2;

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

// One flash of the lamp: quick to come, slower to go.
float flash(float t) {
	return smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.42, 0.9, t));
}

void fragment() {
	float t = TIME;
	// Drift and zoom: 2.5% over about 50 s, and back.
	float zoom = 1.0 + 0.025 * (0.5 - 0.5 * cos(t * 0.125));
	vec2 uv = pivot + (UV - pivot) / zoom + vec2(0.004 * sin(t * 0.05), 0.002 * sin(t * 0.07));
	vec3 c = texture(TEXTURE, uv).rgb;

	float since = mod(t - FIRST, EVERY);
	c = mix(c, texture(flash_1, uv).rgb, flash(since));
	c = mix(c, texture(flash_2, uv).rgb, flash(since - APART));
	c = mix(c, texture(flash_3, uv).rgb, flash(since - APART * 2.0));

	// Mist crawling over the ground and out to sea.
	float low = smoothstep(sea_line - 0.16, sea_line + 0.06, uv.y);
	float mist = fbm(vec2(uv.x * 2.6 - t * 0.011, uv.y * 7.0 + t * 0.003)) * fbm(vec2(uv.x * 5.0 + t * 0.017, uv.y * 10.0));
	c += vec3(0.4, 0.46, 0.5) * smoothstep(0.16, 0.5, mist) * 0.2 * low;

	// Moonlight breaking on the water, where it already shines.
	float sea = smoothstep(sea_line, sea_line + 0.01, uv.y);
	float shine = smoothstep(0.1, 0.35, dot(c, vec3(0.299, 0.587, 0.114)));
	c += vec3(0.6, 0.72, 0.8) * step(0.985, noise(vec2(uv.x * 900.0, uv.y * 300.0 + t * 1.4))) * shine * sea * 0.12;

	c *= 1.0 - dim;
	c = mix(c, vec3(0.012, 0.017, 0.02), 0.85 * (1.0 - smoothstep(left_band.x, left_band.y, uv.x)));
	COLOR = vec4(c, fade);
}
