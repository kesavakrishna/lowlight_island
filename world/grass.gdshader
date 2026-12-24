shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled, world_vertex_coords;
#include "res://world/clouds.gdshaderinc"  // world v7: moving cloud shadows
#include "res://world/palette.gdshaderinc"  // world v7: one grass palette with the terrain
// World update: grass and forest-floor herbs that follow the player (world/grass.gd). Each instance is a
// fixed offset on a grid around grass_center; the grid cell it lands on decides, from the island's grass
// maps, whether a clump grows there, how tall it is, which photo blades it uses and how it leans. So the
// grass never swims as you move, and the CPU does nothing per frame but move the centre.
//   grass_mask: r grass, g tall grass, b forest herbs, a worn trail (no plants).

global uniform sampler2D grass_height : filter_linear, repeat_disable;
global uniform sampler2D grass_mask : filter_nearest, repeat_disable;  // whole 2 m cells: no blades creeping under the water
global uniform vec4 grass_rect;
global uniform vec3 grass_center;
global uniform vec4 bend_0;
global uniform vec4 bend_1;
global uniform vec4 bend_2;
global uniform vec4 bend_3;

uniform float spacing = 0.45;
uniform float inner = 0.0;        // this layer starts here (m from the player)
uniform float reach = 45.0;       // and fades out here
uniform float clump = 1.0;        // wider clumps for the sparser outer layer
uniform bool herbs = false;       // the forest herb layer (broad photo leaves) instead of grass blades
uniform sampler2D atlas_tall : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_curved : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_short : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 rects_tall[9];
uniform vec4 rects_curved[9];
uniform vec4 rects_short[9];
uniform int count_tall = 9;
uniform int count_curved = 7;
uniform int count_short = 7;

varying float v_up;
varying float v_kind;     // 0 short carpet blade, 1 tall straight, 2 tall curved (herbs use the short slot)
varying float v_pick;
varying vec3 v_tint;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void bend(inout vec3 world, vec4 b, float up, float height) {
	vec2 d = world.xz - b.xz;
	float dist = length(d);
	float push = (1.0 - smoothstep(0.0, b.w, dist)) * up * step(abs(world.y - b.y), 2.5);
	world.xz += d / max(dist, 0.001) * push * 0.55 * height;
	world.y -= push * 0.4 * height;
}

void vertex() {
	vec3 offset = MODEL_MATRIX[3].xyz;
	vec3 local = VERTEX - offset;
	vec2 cell = floor(grass_center.xz / spacing + 0.5) + floor(offset.xz / spacing + 0.5);
	vec2 xz = (cell + (vec2(hash(cell), hash(cell + 17.3)) - 0.5) * 0.9) * spacing;
	vec2 at = (xz - grass_rect.xy) / grass_rect.zw;
	vec4 m = textureLod(grass_mask, at, 0.0);
	float ground = textureLod(grass_height, at, 0.0).r;
	float dist = length(xz - grass_center.xz);
	float fade = (1.0 - smoothstep(reach * 0.82, reach, dist)) * smoothstep(inner - 2.0, inner, dist);
	float amount = herbs ? m.b : m.r;
	amount *= 1.0 - m.a;
	bool grows = hash(cell + 5.1) < amount && fade > 0.01;
	float tall = hash(cell + 9.0) < m.g ? 1.0 : 0.0;
	v_kind = herbs ? 0.0 : (tall > 0.5 ? (hash(cell + 2.2) < 0.5 ? 1.0 : 2.0) : 0.0);
	float height = herbs ? mix(0.7, 1.35, hash(cell + 3.0)) : (tall > 0.5 ? mix(0.32, 0.6, hash(cell + 3.0)) : mix(0.12, 0.22, hash(cell + 3.0))  /* owner: shorter but dense */);
	height *= mix(0.55, 1.0, fade);
	float angle = hash(cell + 7.0) * 6.2832;
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	float up = clamp(local.y / (herbs ? 0.5 : 1.0), 0.0, 1.0);
	vec3 p = local;
	p.xz = turn * p.xz * clump * (herbs ? height : 1.0);
	p.y *= herbs ? height : height;
	vec3 world = vec3(xz.x, ground - 0.03, xz.y) + p;
	// Wind: a steady sway plus slow gusts rolling across the grass.
	float gust = sin(TIME * 0.9 - dot(xz, vec2(0.045, 0.03))) * 0.5 + 0.5;
	world.xz += vec2(0.8, 0.35) * (sin(TIME * 2.1 + xz.x * 0.9 + xz.y * 0.7) * 0.05 + gust * gust * 0.16) * up * up * height;
	bend(world, bend_0, up, height);
	bend(world, bend_1, up, height);
	bend(world, bend_2, up, height);
	bend(world, bend_3, up, height);
	if (!grows) {
		world = vec3(xz.x, ground - 40.0, xz.y);
	}
	VERTEX = world;
	vec3 n = NORMAL;
	n.xz = turn * n.xz;
	NORMAL = normalize(mix(n, vec3(0.0, 1.0, 0.0), herbs ? 0.35 : 0.65));
	v_up = up;
	v_pick = UV2.x;
	float hue = hash(cell + 11.0);
	// World v7: a gentler spread per blade, times the island-wide drift the terrain sward uses too.
	v_tint = mix(vec3(0.95, 1.0, 0.82), vec3(1.12, 1.08, 0.74), hue * hue) * mix(0.92, 1.08, hash(cell + 13.0));
	if (!herbs) { v_tint *= meadow_tint(xz); }
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);  // the photos stand base-down
	vec4 photo;
	if (v_kind > 1.5) {
		vec4 r = rects_curved[int(floor(v_pick * float(count_curved)))];
		photo = texture(atlas_curved, r.xy + uv * r.zw);
	} else if (v_kind > 0.5) {
		vec4 r = rects_tall[int(floor(v_pick * float(count_tall)))];
		photo = texture(atlas_tall, r.xy + uv * r.zw);
	} else {
		vec4 r = rects_short[int(floor(v_pick * float(count_short)))];
		photo = texture(atlas_short, r.xy + uv * r.zw);
	}
	ALPHA = photo.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	// Darker at the base (shade of the blades around it), brighter yellow-green tips in the sun.
	ALBEDO = photo.rgb * v_tint * vec3(1.12, 1.18, 0.86) * mix(0.45, 1.1, smoothstep(0.0, 0.85, v_up));  // world v7: toned to sit with the sward (was a neon 1.25, 1.35, 0.95)
	ALBEDO *= cloud_shade((INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz);  // world v7: cloud shadows
	BACKLIGHT = photo.rgb * vec3(0.8, 1.0, 0.45) * 0.7;
	ROUGHNESS = 0.82;
}
