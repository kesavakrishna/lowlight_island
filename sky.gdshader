shader_type sky;

// v8: a layered painted sky (owner's choice, no volumetric clouds): high streaked cirrus, drifting
// cumulus overhead, a bank of heaped clouds standing round the horizon, glare and haze toward the sun,
// and warm bands at sunrise and sunset. Matte, softly shaded.
// cloud_map: r = fbm density, g/b = packed density gradient (see work/bake-weather.gd).
uniform sampler2D cloud_map : repeat_enable, filter_linear_mipmap;
uniform vec4 upper : source_color;
uniform vec4 horizon : source_color;
uniform vec4 cloud_color : source_color;
uniform float night;
uniform float twilight;
uniform float overcast;  // storms: heavier, greyer cloud and no glare
uniform vec3 sun_direction = vec3(-0.75, 0.3, -0.55);
uniform vec3 moon_direction = vec3(0.3, 0.35, -0.88);
uniform vec3 ground_bounce = vec3(0.05, 0.07, 0.03);  // v9: light thrown up by sunlit ground and leaves (the ambient light's lower half)

const float SUN_RADIUS = 0.0125;  // radians, a little larger than life so it reads in game
const float MOON_RADIUS = 0.019;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Isotropic star field: one candidate star per 3D cell, so no stretching toward the horizon.
float stars(vec3 dir, float scale, float keep, float size, float t) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	float h = hash13(cell);
	if (h < keep) {
		return 0.0;
	}
	vec3 centre = cell + 0.2 + hash33(cell) * 0.6;
	float d = length(p - centre);
	float r = fract(h * 71.3);
	float brightness = 0.25 + 0.75 * r * r * r;
	float twinkle = 0.8 + 0.2 * sin(t * (1.7 + 3.0 * fract(h * 13.1)) + h * 40.0);
	return brightness * twinkle * exp(-d * d / (size * size));
}

vec2 turn(vec2 v, float a) {
	return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
}

void sky() {
	vec3 dir = EYEDIR;
	float height = max(dir.y, 0.0);
	float sun = max(0.0, dot(dir, sun_direction));
	float moon = max(0.0, dot(dir, moon_direction));
	float day = 1.0 - night;
	float clear_sky = 1.0 - overcast * 0.85;
	float solar_strength = day * smoothstep(-0.055, 0.07, sun_direction.y) * clear_sky;
	float lunar_strength = night * smoothstep(-0.04, 0.12, moon_direction.y);
	vec2 around = normalize(dir.xz + 1e-5);  // the compass direction, on a circle (no seam)
	float flat_sun = max(0.0, dot(around, normalize(sun_direction.xz + 1e-5)));
	float sunset = twilight * day * clear_sky;

	// Gradient: deep zenith, a clearer blue above it, pale at the horizon.
	vec3 tone = mix(horizon.rgb, upper.rgb, 1.0 - exp(-3.4 * height));
	tone *= 1.0 - 0.18 * smoothstep(0.45, 1.0, height);
	// Sunrise and sunset: gold low on the sun's side, rose above it, violet away from the sun.
	float low = exp(-height * 5.0);
	tone += vec3(0.50, 0.17, 0.015) * sunset * low * (0.25 + 0.75 * pow(flat_sun, 3.0));
	tone = mix(tone, vec3(0.62, 0.24, 0.27), sunset * exp(-pow((height - 0.17) / 0.12, 2.0)) * (0.18 + 0.30 * flat_sun));
	tone = mix(tone, vec3(0.17, 0.12, 0.32), sunset * (1.0 - flat_sun) * exp(-pow((height - 0.1) / 0.2, 2.0)) * 0.35);
	// Haze toward the sun: the air near the horizon brightens and warms on its side.
	vec3 sun_tint = mix(vec3(1.0, 0.94, 0.82), vec3(1.0, 0.56, 0.22), twilight);
	tone += solar_strength * sun_tint * pow(flat_sun, 4.0) * exp(-height * 6.0) * (0.16 + 0.30 * twilight);
	tone = mix(tone, horizon.rgb * 0.9, smoothstep(0.0, -0.08, dir.y));

	// Stars and a faint galactic band; hidden by daylight, moonglow and low haze.
	if (night > 0.01 && dir.y > 0.0) {
		float star_vis = night * night * smoothstep(0.02, 0.22, height) * (1.0 - 0.85 * pow(moon, 18.0) * lunar_strength) * clear_sky;
		float s = stars(dir, 170.0, 0.93, 0.13, TIME) * 0.55 + stars(dir, 68.0, 0.975, 0.11, TIME) * 1.25;
		vec3 star_tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.9, 0.78), hash13(floor(dir * 68.0)));
		tone += star_tint * s * star_vis;
		vec3 band_axis = normalize(vec3(0.35, 0.42, 0.84));
		float band = exp(-pow(dot(dir, band_axis) / 0.2, 2.0));
		float dust = texture(cloud_map, dir.xz * 0.9 + dir.y * 0.3).r;
		tone += vec3(0.035, 0.04, 0.06) * band * smoothstep(0.35, 0.75, dust) * star_vis;
	}

	// Sun: crisp disc, tight corona and a broad glare. Warmer and larger when low.
	float sun_angle = acos(clamp(dot(dir, sun_direction), -1.0, 1.0));
	float disc = 1.0 - smoothstep(SUN_RADIUS * 0.85, SUN_RADIUS, sun_angle);
	tone += solar_strength * sun_tint * ((AT_CUBEMAP_PASS ? 0.0 : disc * 2.4 + pow(sun, 900.0) * 0.7) + pow(sun, 90.0) * 0.24 + pow(sun, 12.0) * (0.09 + 0.14 * twilight) + pow(sun, 3.0) * (0.04 + 0.05 * twilight));

	// Moon: soft-edged disc with darker maria and a cool halo.
	float moon_angle = acos(clamp(dot(dir, moon_direction), -1.0, 1.0));
	float moon_disc = 1.0 - smoothstep(MOON_RADIUS * 0.9, MOON_RADIUS, moon_angle);
	vec3 m_right = normalize(cross(moon_direction, vec3(0.0, 1.0, 0.0)) + vec3(1e-4, 0.0, 0.0));
	vec3 m_up = cross(m_right, moon_direction);
	vec2 m_uv = vec2(dot(dir, m_right), dot(dir, m_up)) / MOON_RADIUS;
	float maria = texture(cloud_map, m_uv * 0.11 + vec2(0.37, 0.61)).r;
	float limb = sqrt(max(0.0, 1.0 - dot(m_uv, m_uv)));
	vec3 moon_surface = vec3(0.86, 0.89, 0.94) * (0.72 + 0.28 * limb) * (1.0 - 0.35 * smoothstep(0.45, 0.62, maria));
	if (!AT_CUBEMAP_PASS) {  // v9: the discs are direct light already; the ambient light (cubemap) leaves them out
		tone = mix(tone, moon_surface * 1.15, moon_disc * lunar_strength);
	}
	tone += lunar_strength * vec3(0.45, 0.55, 0.75) * (pow(moon, 1500.0) * 0.22 + pow(moon, 90.0) * 0.09 + pow(moon, 10.0) * 0.04);

	vec3 light_vec = mix(sun_direction, moon_direction, night);
	vec2 light_dir = normalize(light_vec.xz + 1e-5);
	vec3 silver = solar_strength * sun_tint * pow(sun, 24.0) * 0.9 + lunar_strength * vec3(0.4, 0.48, 0.62) * pow(moon, 30.0) * 0.6;
	vec3 shadow_tint = mix(upper.rgb * 0.55 + horizon.rgb * 0.3 + vec3(0.06), cloud_color.rgb * 0.55, night);
	shadow_tint = mix(shadow_tint, vec3(0.36, 0.17, 0.30), sunset * 0.55);  // violet undersides at dusk
	vec3 lit_tint = mix(cloud_color.rgb, vec3(1.0, 0.55, 0.30), sunset * (0.35 + 0.45 * flat_sun));

	// 1. Cirrus: thin streaks very high up, drifting slowly.
	if (dir.y > 0.0) {
		// Gently warped, so the streaks curl instead of fanning out like beams of light.
		vec2 flat_uv = turn(dir.xz / (height + 0.3), 0.7);
		float curl = texture(cloud_map, flat_uv * 0.11 + 0.23).r;
		vec2 high_uv = flat_uv * vec2(0.075, 0.17) + vec2(TIME * 0.00035 + curl * 0.04, curl * 0.07);
		float wisp = texture(cloud_map, high_uv).r * 0.6 + texture(cloud_map, high_uv * 3.3 + 0.41).r * 0.4;
		float veil = smoothstep(0.52, 0.76, wisp) * smoothstep(0.09, 0.34, height) * (0.3 - 0.26 * night);
		vec3 cirrus = mix(lit_tint, vec3(1.0, 0.50, 0.42), sunset * 0.6) + silver * 0.4;
		tone = mix(tone, cirrus, veil * (1.0 - overcast));
	}

	// 2. Cumulus overhead: a flat layer seen from below, fading out well above the horizon.
	if (dir.y > 0.0) {
		vec2 drift = vec2(TIME * 0.0011, -TIME * 0.0004);
		vec2 uv = dir.xz / (height + 0.12) * 0.095 + drift;
		vec3 bank = texture(cloud_map, uv).rgb;
		float detail = texture(cloud_map, uv * 3.1 + vec2(0.31, 0.17) + drift * 0.6).r;
		float fine = texture(cloud_map, uv * 8.3 - drift).r;
		float density = bank.r * 0.68 + detail * 0.24 + fine * 0.08;
		float coverage = mix(0.515, 0.52, night) - overcast * 0.16;
		float opacity = smoothstep(coverage, coverage + 0.045, density) * smoothstep(0.1, 0.24, height);
		float lit_edge = dot(bank.gb - 0.5, light_dir) * 2.2;
		float core = smoothstep(coverage + 0.03, coverage + 0.2, density);
		float shade = clamp(1.0 - core * 0.55 + lit_edge * 0.6 + (detail - 0.5) * 0.5, 0.0, 1.1);
		vec3 clouds = mix(shadow_tint, lit_tint, clamp(shade, 0.0, 1.0));
		clouds = mix(clouds, clouds * 0.55, overcast);
		clouds += (1.0 - core) * silver;
		tone = mix(tone, clouds, opacity);
	}

	// 3. Heaped clouds standing round the horizon: flat bases, rounded tops, lit from above.
	if (dir.y > -0.01 && dir.y < 0.3) {
		// Noise laid round the horizon like a painted backdrop (two upright projections blended, so it
		// never stretches or seams); the higher it goes, the denser the noise must be, which leaves flat
		// bases and rounded billowing tops.
		vec2 ring = turn(around, TIME * 0.0006);
		float side = ring.x * ring.x;
		vec2 a = vec2(ring.x, dir.y * 1.25);
		vec2 b = vec2(ring.y + 0.37, dir.y * 1.25 + 0.19);
		float mass = mix(texture(cloud_map, a * 0.5).r, texture(cloud_map, b * 0.5).r, side);
		float billow = mix(texture(cloud_map, a * 1.45 + 0.57).r, texture(cloud_map, b * 1.45 + 0.57).r, side);
		float puff = mix(texture(cloud_map, a * 4.2 + 0.11).r, texture(cloud_map, b * 4.2 + 0.11).r, side);
		float rise = clamp(dir.y / (0.22 + overcast * 0.1), 0.0, 1.0);
		float inside = mass * 0.55 + billow * 0.32 + puff * 0.13 - mix(0.44, 0.67, rise) + overcast * 0.1;
		float cover = smoothstep(0.0, 0.025, inside) * smoothstep(0.014, 0.03, dir.y) * (1.0 - smoothstep(0.24, 0.29, dir.y));
		float up = clamp(rise * 1.4, 0.0, 1.0);
		float rim = 1.0 - smoothstep(0.0, 0.07, inside);
		float shade = clamp(smoothstep(0.1, 0.9, up) * 0.6 + rim * 0.35 + (billow - 0.45) * 1.2 + (puff - 0.5) * 0.6 + flat_sun * 0.12, 0.0, 1.0);
		vec3 heaped = mix(shadow_tint, lit_tint, shade) + silver * rim;
		heaped = mix(heaped, heaped * 0.55, overcast);
		// Distance: they sit in the haze, more so near the ground.
		heaped = mix(heaped, tone, 0.62 - 0.4 * up);
		tone = mix(tone, heaped, cover);
	}
	// v9: the sky is the ambient light. Its lower half is the bounce from the ground, so shade is lit blue
	// from above and green from below instead of one flat colour.
	if (AT_CUBEMAP_PASS) {
		tone = mix(tone, ground_bounce, smoothstep(0.02, -0.25, dir.y));
	}
	COLOR = tone;
}
