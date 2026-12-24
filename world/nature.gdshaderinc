// Cohesion pass (owner, 4 December 2026: "it doesn't feel like one thing"): models from four sources
// (the older JS-generated trees, the habitat pack, world/make_flora.gd, the code-built rocks and clutter)
// share one palette, one wind, one way of fading in and out with distance and one way leaves take light.
// The older trees set the palette: deep greens round one hue, soft accents, nothing neon.

global uniform float palette_pull;  // 0 = each model's own colours, 1 = the shared palette
global uniform float gloom;         // 0 = that palette fresh, 1 = dying (island.gd GLOOM)
global uniform vec2 wind_dir;       // the way the wind blows (unit, world x/z)
global uniform float wind_strength; // 1 on a calm day, more in a storm (island.update_light)
global uniform sampler2D moss_map;  // island.build_moss_map: R moss amount, G/B the wet side (x, z as 0..1)
global uniform vec4 moss_rect;      // origin x, origin z, size x, size z

// ---- Palette -------------------------------------------------------------------------------------------
// Oklab: lightness, and colour as two axes, so hue and chroma move without changing how light a colour reads.
vec3 nature_to_oklab(vec3 c) {
	vec3 lms = mat3(vec3(0.4122214708, 0.2119034982, 0.0883024619), vec3(0.5363325363, 0.6806995451, 0.2817188376),
		vec3(0.0514459929, 0.1073969566, 0.6299787005)) * max(c, vec3(0.0));
	lms = pow(lms, vec3(1.0 / 3.0));
	return mat3(vec3(0.2104542553, 1.9779984951, 0.0259040371), vec3(0.7936177850, -2.4285922050, 0.7827717662),
		vec3(-0.0040720468, 0.4505937099, -0.8086757660)) * lms;
}
vec3 nature_from_oklab(vec3 lab) {
	vec3 lms = mat3(vec3(1.0), vec3(0.3963377774, -0.1055613458, -0.0894841775), vec3(0.2158037573, -0.0638541728, -1.2914855480)) * lab;
	lms = lms * lms * lms;
	return mat3(vec3(4.0767416621, -1.2684380046, -0.0041960863), vec3(-3.3077115913, 2.6097574011, -0.7034186147),
		vec3(0.2309699292, -0.3413193965, 1.7076147010)) * lms;
}

// A display colour (vertex colours and hand-picked colours are authored for the Compatibility renderer)
// pulled into the shared palette, still a display colour. Greens gather round the older trees' green
// (Oklab hue 150) and lose their lime and neon; every colour gets a soft ceiling on how strong it can be
// (flowers and fungi stay accents, as strong as the older orchids at most). `light`: 1 for plants (bright
// lime leaves come down toward the older leaves), 0 for the ground (meadows keep their brightness).
vec3 nature_palette(vec3 srgb, float light) {
	vec3 lab = nature_to_oklab(pow(clamp(srgb, 0.0, 1.0), vec3(2.2)));
	float C = length(lab.yz);
	if (C < 0.00001 || palette_pull <= 0.0) {
		return clamp(srgb, 0.0, 1.0);
	}
	float h = degrees(atan(lab.z, lab.y));
	h = h < 0.0 ? h + 360.0 : h;
	float green = smoothstep(95.0, 118.0, h) * (1.0 - smoothstep(185.0, 205.0, h));
	float nh = h + (150.0 - h) * 0.35 * green;
	float knee = mix(0.09, 0.075, green);
	float nc = C > knee ? knee + (C - knee) * 0.3 : C;
	float nl = lab.x;
	float ceiling = mix(0.55, 0.36, green);
	if (nl > ceiling) {
		nl = mix(nl, ceiling + (nl - ceiling) * 0.5, light * smoothstep(0.03, 0.07, C));
	}
	// Gloom: leaves go olive and dusty, and every red, pink, violet or blue petal and fungus dries toward the
	// colour of old blood (hue 35). Bark and straw keep their brown.
	float brown = smoothstep(35.0, 60.0, h) * (1.0 - smoothstep(95.0, 118.0, h));
	float petal = light * (1.0 - green) * (1.0 - brown) * smoothstep(0.03, 0.07, C);
	nh = mix(nh - 12.0 * green * gloom, h > 205.0 ? 395.0 : 35.0, 0.7 * petal * gloom);
	nc *= 1.0 - 0.5 * gloom;
	nl *= 1.0 - mix(0.1, 0.45, petal) * gloom;
	vec3 graded = vec3(nl, nc * cos(radians(nh)), nc * sin(radians(nh)));
	vec3 lin = max(nature_from_oklab(mix(lab, graded, palette_pull)), vec3(0.0));
	return pow(lin, vec3(1.0 / 2.2));
}

// A display colour to linear albedo. Clamped first: MSAA shades edge samples just outside a triangle, where
// the vertex colour is extrapolated and could go negative (pow of a negative is NaN: the old bright specks).
vec3 nature_linear(vec3 srgb) {
	return pow(clamp(srgb, 0.0, 1.0), vec3(2.2));
}

// ---- Light through leaves --------------------------------------------------------------------------------
// One rule for every leaf, card and frond: light passes through tinted by the leaf's own colour (the habitat
// leaves' strength, which the forest's look was tuned with).
vec3 nature_backlight(vec3 srgb) {
	return clamp(srgb, 0.0, 1.0) * vec3(0.35, 0.42, 0.18);
}

// ---- Wind ----------------------------------------------------------------------------------------------
// One slow wind for everything that moves: a lean that comes and goes as gusts roll across the island along
// the wind (about 10 s apart), a gentle sway, and a small flutter at leaf tips. `lever` (m): how far the point
// is from what holds it (height up a stem, out along a frond); `flutter`: 0 for wood, 1 for leaf tips.
vec3 nature_wind(vec3 world, float lever, float flutter) {
	vec2 d = wind_dir;
	float along = dot(world.xz, d);
	float across = dot(world.xz, vec2(-d.y, d.x));
	float t = TIME;
	float gust = 0.5 + 0.5 * sin(along * 0.08 - t * 0.6 + sin(across * 0.05 + t * 0.07) * 1.5);
	gust *= gust;
	float sway = sin(t * 1.3 + along * 0.21 + across * 0.13);
	float flick = sin(t * 3.1 + dot(world, vec3(1.7, 2.3, 1.3))) * flutter;
	float s = wind_strength * max(lever, 0.0);
	vec2 push = d * s * (0.022 * gust + 0.008 * sway) + vec2(-d.y, d.x) * s * 0.006 * flick;
	return vec3(push.x, -length(push) * 0.25, push.y);
}

// ---- Moss ----------------------------------------------------------------------------------------------
// The island's moss field (island.build_moss_map): how mossy the ground is where a tree stands (water, shade,
// damp hollows; none on the salty coast or dry open ground) and which side of it stays wet. Smoothed by hand
// (a global sampler can't carry a filter hint).
vec3 nature_moss(vec2 xz) {
	vec2 uv = (xz - moss_rect.xy) / moss_rect.zw;
	if (uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return vec3(0.0, 0.8, -0.6);
	}
	vec2 size = vec2(textureSize(moss_map, 0));
	vec2 t = uv * size - 0.5;
	ivec2 i = ivec2(floor(t));
	vec2 f = fract(t);
	ivec2 top = ivec2(size) - 1;
	vec4 a = texelFetch(moss_map, clamp(i, ivec2(0), top), 0);
	vec4 b = texelFetch(moss_map, clamp(i + ivec2(1, 0), ivec2(0), top), 0);
	vec4 c = texelFetch(moss_map, clamp(i + ivec2(0, 1), ivec2(0), top), 0);
	vec4 e = texelFetch(moss_map, clamp(i + ivec2(1, 1), ivec2(0), top), 0);
	vec4 m = mix(mix(a, b, f.x), mix(c, e, f.x), f.y);
	vec2 dir = m.gb * 2.0 - 1.0;
	dir = length(dir) > 0.01 ? normalize(dir) : vec2(0.8, -0.6);
	return vec3(m.r, dir);
}

// ---- Fading in and out with distance -------------------------------------------------------------------
// Each plant and tree fades by its own distance, with an ordered dither: whole pixels drop out in a fixed
// screen pattern, so the model stays solid and opaque (the engine's own fade drew fading trees in the
// transparent pass: no depth, wrong sorting, see-through flickering trunks). A swap shows the coarser model
// whole from the start and dissolves the finer one away over it (rather than splitting the pixels between two
// different shapes, which opened holes in a crown).
// The distance is the engine's: from the viewing camera (`lod_eye`, island._process, the same in the shadow
// passes) to the centre of the model's box (`lod_centre`), so world/nature.gd lets the engine cull each node
// right where its last model has gone (drawing a 10 m margin beyond cost about 2 ms a frame at the crash site).
// A model wholly gone (or not yet in) collapses to a point at the end of vertex(): no area, nothing drawn, no
// shadow.
// Use: #define NATURE_LOD before the include; NATURE_LOD_VERTEX at the start of vertex(), NATURE_LOD_COLLAPSE
// at its end (with the model's origin: vec3(0.0), or MODEL_MATRIX[3].xyz with world_vertex_coords), and
// NATURE_LOD_FRAGMENT in fragment().
global uniform vec3 lod_eye;
#ifdef NATURE_LOD
instance uniform vec4 lod_fade = vec4(0.0);  // x..y: fades out over this distance (y 0: never); z..w: fades in
instance uniform vec3 lod_centre = vec3(0.0);  // the centre of the model's box (model space)
varying flat float nature_lod_d;

bool nature_lod_gone(float d, vec4 fade) {
	return (fade.y > 0.0 && d >= fade.y) || (fade.w > 0.0 && d <= fade.z);
}

const float NATURE_BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

bool nature_lod_cut(float d, vec4 fade, vec2 frag, mat4 projection) {
	if (projection[3][3] > 0.5) {
		return false;  // orthographic: the sun's shadow map and the impostor captures draw everything
	}
	float threshold = (NATURE_BAYER[(int(frag.y) & 3) * 4 + (int(frag.x) & 3)] + 0.5) / 16.0;
	float gone = fade.y > 0.0 ? clamp((d - fade.x) / max(fade.y - fade.x, 0.01), 0.0, 1.0) : 0.0;
	float here = fade.w > 0.0 ? clamp((d - fade.z) / max(fade.w - fade.z, 0.01), 0.0, 1.0) : 1.0;
	return threshold < gone || threshold >= here;
}
#define NATURE_LOD_VERTEX nature_lod_d = length((MODEL_MATRIX * vec4(lod_centre, 1.0)).xyz - lod_eye);
#define NATURE_LOD_COLLAPSE(origin) if (nature_lod_gone(nature_lod_d, lod_fade)) { VERTEX = origin; }
#define NATURE_LOD_FRAGMENT if (nature_lod_cut(nature_lod_d, lod_fade, FRAGCOORD.xy, PROJECTION_MATRIX)) { discard; }
#endif
