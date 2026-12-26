shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// v9 (owner: painted leaf cut-outs, our own art): crowns whose leaves carry no leaf coordinates (the baked
// canopy models: Leaning River Myrtle, Forked Rainforest Giant, Umbrella Fig, Shelfwood, Veil Banyan...)
// are cut into many small leaves here. Each face is tiled with leaf-shaped cells (pointed ellipses, each
// turned and shaded its own way, with a midrib); the gaps are cut away, so a crown and its outline read as
// masses of small leaves instead of big flat triangles. Where the cells would shrink to a few pixels (far
// away) the cut fades out and the face goes solid, so distant crowns don't shimmer.
// Cohesion pass: the shared palette, wind, distance fade and leaf light (world/nature.gdshaderinc), and the
// cut edge smoothed across the MSAA samples.
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"
global uniform float soaked;
uniform float leaf_size = 0.2;  // metres across one leaf cell
uniform float breeze = 1.0;     // x the shared wind

varying vec3 obj_pos;
varying vec3 obj_normal;
varying vec3 colour;

vec2 hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

void vertex() {
	NATURE_LOD_VERTEX
	obj_pos = VERTEX;
	obj_normal = NORMAL;
	colour = IN_SHADOW_PASS ? vec3(0.0) : nature_palette(COLOR.rgb, 1.0);
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A crown stirs only a little (its branches hold still): about a fifth of a shrub's lever.
	vec3 push = nature_wind(p, min(max(VERTEX.y - 2.0, 0.0), 6.0) * 0.2 * breeze * mix(1.0, 2.2, clamp((wind_strength - 2.0) * 0.5, 0.0, 1.0)), 1.0);
	mat3 turn_scale = mat3(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz);
	VERTEX += transpose(turn_scale) * push / max(dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz), 0.0001);  // world to model (a turn and an even scale)
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 a = abs(normalize(obj_normal));
	vec2 q = (a.x > a.y && a.x > a.z) ? obj_pos.zy : ((a.y > a.z) ? obj_pos.xz : obj_pos.xy);
	q /= leaf_size;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float best = 9.0;
	float tone = 0.5;
	float fate = 0.5;  // of each leaf: a few have fallen, some are brown
	vec2 at = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 h = hash2(cell + o);
			float drawn = fract(h.x * 17.3 + h.y * 9.1);
			if (drawn < 0.07) {
				continue;
			}
			vec2 centre = o + 0.2 + 0.6 * h;
			float turn = h.x * 6.2831853;
			vec2 d = f - centre;
			vec2 local = vec2(cos(turn) * d.x + sin(turn) * d.y, -sin(turn) * d.x + cos(turn) * d.y);
			float along = local.x / 0.8;
			float taper = sqrt(max(1.0 - along * along, 0.0));
			float shape = length(vec2(along, local.y / (0.42 * max(taper, 0.05))));
			if (shape < best) {
				best = shape;
				tone = h.y;
				fate = drawn;
				at = local;
			}
		}
	}
	// The cut fades out where a cell is under about five or six pixels.
	float px = length(fwidth(q));
	float solid = smoothstep(0.08, 0.2, px);
	ALPHA = max(1.0 - smoothstep(0.92, 1.0, best), solid);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = q;
	float midrib = 1.0 - smoothstep(0.0, 0.05, abs(at.y));
	// Cohesion pass: a calmer spread between leaves (was 0.8-1.14 and a darker rim), so crowns read as soft masses.
	vec3 leaf = colour * (0.86 + 0.22 * tone) * (1.0 - 0.14 * best * best) * (1.0 + 0.08 * midrib);
	float light = dot(leaf, vec3(0.3, 0.55, 0.15));
	leaf = mix(leaf, light * vec3(1.5, 1.2, 0.55), smoothstep(0.68, 0.72, fate) * 0.55);
	leaf = mix(leaf, light * vec3(1.15, 0.78, 0.45), smoothstep(0.86, 0.88, fate) * 0.9);
	leaf = mix(leaf, light * vec3(0.7, 0.48, 0.28), smoothstep(0.55, 0.95, abs(at.x) / 0.8 + 0.4 * tone) * 0.5);  // burnt tips
	leaf = mix(leaf, colour * 0.95, solid) * mix(1.0, 0.85, soaked);
	ALBEDO = nature_linear(leaf);
	BACKLIGHT = nature_backlight(leaf);
	ROUGHNESS = mix(0.7, 0.4, 0.5 * tone + 0.5 * soaked);
	SPECULAR = 0.25 * (1.0 - solid);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
