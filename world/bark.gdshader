shader_type spatial;
render_mode diffuse_burley;
// The bark of every tree's "Wood" surface, from our own painted pieces (world/ground/ground.gdshaderinc): furrowed cork
// on most trees, smooth grey skin with old scars on others. The model's vertex colour tints it and each tree is a little
// different, so trunks of one species don't repeat.
// Moss (owner, 4 December 2026: not every tree should have it): thickest at the foot and climbing highest on the side
// that stays wet, only on trees standing somewhere damp (the island's moss field, world/nature.gd), so mossy trees gather
// in groves. Trees fade in and out with the shared dither.
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"
#include "res://world/ground/ground.gdshaderinc"

varying vec3 local;
varying vec3 local_normal;
varying vec3 world_normal;
varying vec3 tone;
varying flat vec2 own;        // two random numbers of this tree's own
varying flat vec3 moss_here;  // moss amount and wet side at the tree's foot

void vertex() {
	NATURE_LOD_VERTEX
	// Metres along the model, so the pattern has the same grain on a sapling and a giant.
	local = VERTEX * length(MODEL_MATRIX[1].xyz);
	local_normal = NORMAL;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	own = fract(sin(floor(MODEL_MATRIX[3].xz * 3.0) * mat2(vec2(12.9898, 78.233), vec2(39.346, 11.135))) * 43758.5453);
	tone = IN_SHADOW_PASS ? vec3(0.0) : nature_palette(COLOR.rgb, 1.0);
	moss_here = nature_moss(MODEL_MATRIX[3].xz);
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 n = normalize(local_normal);
	vec3 right = dFdx(local), down = dFdy(local);
	vec3 at = local + vec3(own.x, own.y, own.x) * 9.0;
	vec4 patches = soft_noise(vec2(at.x + at.z * 0.8, at.y) * 0.7);
	vec3 lean;
	Piece skin = ground_on(own.y < 0.64 ? BARK : FIG, at, n, right, down, true, lean);
	float light = dot(tone, vec3(0.3, 0.55, 0.15));
	vec3 bark = skin.colour * mix(vec3(1.0), tone / max(light, 0.04), 0.4) * clamp(0.6 + 2.0 * light, 0.7, 1.5);
	bark *= 0.78 + 0.44 * own.x;
	bark *= 0.8 + 0.4 * patches.r;
	// Water runs down it: dark streaks always, all of it in the rain.
	float upright = 1.0 - smoothstep(0.3, 0.8, abs(world_normal.y));
	float streak = smoothstep(0.55, 0.8, soft_noise(vec2((at.x + at.z) * 1.6, at.y * 0.12)).g) * upright;
	float wet = max(streak * 0.6, soaked * (0.45 + 0.55 * streak));
	bark *= mix(1.0, 0.5, wet);

	// Moss: thickest at the foot, climbing highest on the wet side; on branch tops of mossy trees.
	float amount = moss_here.x;
	float wet_side = smoothstep(-0.55, 0.9, dot(world_normal.xz / max(length(world_normal.xz), 0.001), moss_here.yz));
	float reach = mix(0.6, 7.0, amount) * (0.85 + 0.3 * own.x);
	float climb = 1.0 - smoothstep(reach * (0.2 + 0.4 * wet_side), reach * (0.5 + 0.5 * wet_side), local.y + (patches.g - 0.5) * 1.4);
	float tops = smoothstep(0.35, 0.85, world_normal.y) * smoothstep(0.2, 0.55, amount);
	float carpet = max(climb * mix(0.3, 1.0, wet_side), tops * 0.85) * smoothstep(0.08, 0.3, amount);
	float rough = mix(skin.rough, max(skin.rough * 0.55, 0.38), wet);
	float moss = 0.0;
	if (carpet > 0.03) {
		vec3 fluff;
		Piece cushion = ground_on(MOSS, at, n, right, down, true, fluff);
		moss = smoothstep(0.35, 0.65, carpet + 0.5 * (cushion.high - skin.high));  // it starts in the furrows
		bark = mix(bark, nature_palette(cushion.colour * mix(vec3(1.7, 1.6, 1.3), vec3(1.1, 1.1, 1.0), patches.b), 0.0), moss);
		lean = mix(lean, fluff, moss);
		rough = mix(rough, cushion.rough, moss);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * with_relief(n, lean), 0.0)).xyz);
	ALBEDO = nature_linear(bark);
	ROUGHNESS = rough;
	SPECULAR = mix(0.1, 0.35, wet * (1.0 - moss));
}
