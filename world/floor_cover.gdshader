shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Cohesion pass: the shared palette, wind and leaf light (world/nature.gdshaderinc); cut edges smoothed with MSAA.
#include "res://world/nature.gdshaderinc"
#include "res://world/leaf_wear.gdshaderinc"
// v9 forest pass (owner: full floor cover near the player): one species of the moving forest-floor carpet
// (world/floor_cover.gd). Every instance sits in a fixed world cell (so plants stay put as the carpet
// follows the camera); the cell's hash gives its jitter, turn, size, leaf tile and colour; the ground
// height, the forest cover and the trails come from maps. Cards show our drawn leaves (flora/leaf_atlas.res).
uniform sampler2D height_map : filter_linear, repeat_disable;  // generator heights, 4 m grid
uniform sampler2D cover_map : filter_linear, repeat_disable;   // where the floor is forest (0-1)
uniform sampler2D trail_map : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D brook_map : hint_default_black, filter_linear, repeat_disable;  // v9: small streams and puddles
uniform sampler2D leaf_atlas : filter_linear_mipmap_anisotropic;  // raw: the albedo is converted once below
uniform vec4 grid_rect;          // origin x, origin z, size, nodes
uniform float spacing = 1.0;
uniform float reach = 40.0;
uniform float density = 0.7;
uniform float seed = 0.0;
uniform float tile_row = 3.0;     // the atlas row
uniform vec3 tint_a = vec3(0.2, 0.36, 0.12);
uniform vec3 tint_b = vec3(0.34, 0.46, 0.16);
uniform vec3 accent = vec3(0.8, 0.3, 0.7);
uniform float accent_patches = 0.0;  // share of 9 m patches that grow this species in its accent colour
// Verdant pass (owner: more good grass, fewer ferns): solid modelled tufts (no atlas leaf; UV.y runs base to
// tip) and clumping: the species grows in soft drifts with open ground between them.
uniform bool solid = false;
uniform float clumping = 0.0;

varying vec3 tint;
varying float tile_col;
varying flat float luck;

vec2 hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1.0, 0.0)).x, f.x), mix(hash2(i + vec2(0.0, 1.0)).x, hash2(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 cell = round(origin.xz / spacing);  // instances sit on whole cells (floor_cover.gd), so this never flips
	vec2 h = hash2(cell + seed * 17.0);
	vec2 pos = (cell + h - 0.5) * spacing;
	vec2 uv = (pos - grid_rect.xy) / grid_rect.z + 0.5 / grid_rect.w;
	float ground = texture(height_map, uv).r;
	float cover = texture(cover_map, uv).r;
	float trail = texture(trail_map, (pos + vec2(1024.0)) / 2048.0).r;
	float brook = texture(brook_map, (pos + vec2(1024.0)) / 2048.0).r;
	float drift = smoothstep(0.28, 0.62, value_noise(pos / 5.5 + seed) * 0.7 + value_noise(pos / 1.9 - seed) * 0.3);
	cover *= mix(1.0, drift * 1.25, clumping);
	float keep = step(fract(h.x * 13.7 + h.y * 7.1), cover * density) * (1.0 - step(0.2, trail)) * (1.0 - step(0.3, brook));
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float fade = 1.0 - smoothstep(reach * 0.7, reach, distance(pos, cam.xz));
	float s = keep * fade * mix(0.7, 1.3, fract(h.y * 3.3));
	float turn = h.x * 6.2831853;
	vec3 v = VERTEX * s;
	v.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * v.xz;
	VERTEX = v + vec3(pos.x - origin.x, ground - 0.08 - origin.y, pos.y - origin.z);
	tint = mix(tint_a, tint_b, fract(h.y * 7.9));
	luck = fract(h.x * 3.7 + h.y * 11.3);
	vec2 patch = hash2(floor(pos / 9.0) + seed);
	if (patch.x < accent_patches) {
		tint = mix(accent, accent * 1.25, fract(h.x * 5.1));
	}
	tile_col = floor(fract(h.y * 5.3) * 4.0);
	tint = nature_palette(tint, 1.0);
	VERTEX += nature_wind(vec3(pos.x, ground, pos.y), max(v.y, 0.0) * 0.8, 1.0);
}

void fragment() {
	vec2 tile = vec2((tile_col + clamp(UV.x, 0.0, 1.0)) * 0.25, (tile_row + 1.0 - clamp(UV.y, 0.0, 1.0)) * 0.25);
	vec4 leaf = solid ? vec4(0.8, 0.8, 0.8, 1.0) : texture(leaf_atlas, tile);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = tile * vec2(textureSize(leaf_atlas, 0));
	// v9 (owner: our art direction): the drawn leaves softened to a matte, gently shaded look (no dark edges).
	vec3 soft = mix(vec3(0.8), leaf.rgb, 0.4);
	ALBEDO = tint * soft * 1.12 * mix(0.8, 1.05, clamp(UV.y, 0.0, 1.0));
	if (solid) {
		// A modelled grass tuft: deep at the root, sunlit at the tip.
		float t = clamp(UV.y, 0.0, 1.0);
		ALBEDO = tint * mix(0.5, 1.12, t * t * (3.0 - 2.0 * t));
	}
	vec4 wear = texture(leaf_wear, UV * vec2(0.35, 0.6) + luck * vec2(5.0, 3.0));
	if (solid) {
		// Blades dry out from the tip.
		float light = dot(ALBEDO, vec3(0.3, 0.55, 0.15));
		ALBEDO = mix(ALBEDO, light * vec3(1.12, 0.9, 0.52), smoothstep(1.05 - 0.75 * luck, 1.25, clamp(UV.y, 0.0, 1.0)));
		wear.ra = vec2(0.0, 1.0);
	}
	if (wear.a < 0.5) {
		discard;
	}
	ALBEDO = worn_leaf(ALBEDO, wear, solid ? 0.0 : luck);
	BACKLIGHT = nature_backlight(ALBEDO);
	ALBEDO = nature_linear(ALBEDO);  // colours authored for the Compatibility renderer (v8)
	ROUGHNESS = worn_rough(wear);
	SPECULAR = 0.25;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
