shader_type spatial;
render_mode diffuse_burley;
// The rocks: cracked grey limestone from the same painted pieces as the ground (world/ground/ground.gdshaderinc). Its beds
// follow world height, so neighbouring rocks line up. Dark streaks run down below the ledges, the foot is damp, and moss
// creeps over whatever faces up. COLOR.r = how open to the light, COLOR.g = height above the rock's foot.
#include "res://water_common.gdshaderinc"
#define NATURE_LOD  // rock models in plant batches fade with them
#include "res://world/nature.gdshaderinc"
#include "res://world/ground/ground.gdshaderinc"

uniform float moss_amount = 1.0;
uniform float pattern = 1.0;      // how many times smaller the pattern is than on the big rocks: loose stones show more of it
uniform vec4 falls[12];           // round these waterfalls the rock is wet: a middle and how far (world/falls.gd)
uniform bool from_model = false;  // the flora folder's rock models: their vertex colours mean something else

varying vec3 world;
varying vec3 world_normal;
varying float open_light;
varying float foot;

void vertex() {
	NATURE_LOD_VERTEX
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	open_light = from_model ? 1.0 : COLOR.r;
	foot = from_model ? clamp(VERTEX.y * length(MODEL_MATRIX[1].xyz) / 0.45, 0.0, 1.0) : COLOR.g;
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 n = normalize(world_normal);
	vec3 right = dFdx(world), down = dFdy(world);
	// Coordinates along a side face: mostly horizontal one way, height the other.
	vec2 side = vec2(world.x * 0.86 + world.z * 0.51, world.y);
	vec4 far = soft_noise(world.xz * 0.09 + world.y * 0.04);
	vec4 blotch = soft_noise(side * 0.42);
	vec4 small = soft_noise(side * 1.7);
	float upright = 1.0 - smoothstep(0.15, 0.45, abs(n.y));  // on leaning faces upright marks turn into diagonal stripes

	vec3 lean;
	Piece rock = ground_on(ROCK, world * pattern, n, right * pattern, down * pattern, false, lean);
	vec3 stone = rock.colour;
	// Beds: the layers the stone was laid down in, lighter and darker, with thin dark gaps between some of them.
	float level = world.y + (far.r - 0.5) * 2.4;
	float bed = soft_noise(vec2(side.x * 0.05, level * 0.5)).r * 0.65 + blotch.r * 0.35;
	stone *= mix(0.68, 1.34, smoothstep(0.25, 0.75, bed));
	float gap = 1.0 - smoothstep(0.0, 0.09, abs(soft_noise(vec2(side.x * 0.1 + 7.0, level * 0.95)).g - 0.5));
	stone *= 1.0 - gap * 0.42 * upright * smoothstep(0.35, 0.65, blotch.g);
	// Iron stains, and pale crusts of lichen.
	stone = mix(stone, stone * vec3(1.18, 0.92, 0.68), smoothstep(0.62, 0.85, blotch.b) * 0.6);
	stone = mix(stone, vec3(0.45, 0.46, 0.4) * (0.6 + 0.7 * rock.high), smoothstep(0.7, 0.84, small.a * 0.6 + blotch.a * 0.4) * 0.45);
	// Water: long dark streaks below the ledges, the damp foot, what the tide has blackened, and the rain.
	float streak = smoothstep(0.55, 0.8, soft_noise(vec2(side.x * 1.3, world.y * 0.07)).a * 0.75 + small.b * 0.25) * upright;
	vec4 info = water_info(world.xz);
	float tide = info.g * (1.0 - smoothstep(0.35, 1.0, world.y - sea_level + (blotch.r - 0.5) * 0.7));
	float spray = 0.0;
	for (int i = 0; i < 12; i++) {
		if (falls[i].w > 0.0) {
			spray = max(spray, 1.0 - smoothstep(0.7, 1.15, length(world - falls[i].xyz) / falls[i].w + (blotch.g - 0.5) * 0.4));
		}
	}
	float wet = max(max(max(streak * 0.7, spray), 0.55 * (1.0 - foot)), max(tide, soaked * smoothstep(-0.5, 0.2, n.y)));
	stone *= mix(vec3(1.0), vec3(0.5, 0.5, 0.48), wet);
	stone = mix(stone, stone * vec3(0.8, 0.92, 0.72), max(tide, streak * 0.5));  // slime
	stone *= mix(0.78, 1.0, smoothstep(-0.6, 0.35, n.y));

	// Moss: on whatever faces up, trailing down the faces, a little round the foot. It starts in the hollows of the stone.
	float carpet = smoothstep(0.42, 0.95, n.y + (far.g - 0.5) * 0.5 + (small.r - 0.5) * 0.35) * smoothstep(0.34, 0.6, far.b * 0.55 + blotch.b * 0.45);
	carpet = max(carpet, (1.0 - foot) * 0.55 * smoothstep(0.45, 0.7, blotch.a));
	carpet = max(carpet, smoothstep(0.6, 0.8, soft_noise(vec2(side.x * 0.45 + 41.0, world.y * 0.12)).b) * smoothstep(0.4, 0.65, small.g) * 0.7 * upright);
	carpet = clamp(carpet * moss_amount, 0.0, 1.0) * (1.0 - tide);
	float moss = 0.0;
	float rough = mix(rock.rough, max(rock.rough * 0.6, 0.35), wet);
	if (carpet > 0.03) {
		vec3 fluff;
		Piece cushion = ground_on(MOSS, world, n, right, down, true, fluff);
		moss = smoothstep(0.35, 0.6, carpet + 0.4 * (cushion.high - rock.high));
		stone = mix(stone, cushion.colour * mix(vec3(1.35, 1.2, 0.95), vec3(0.8, 0.85, 0.8), smoothstep(0.3, 0.7, small.g)), moss);
		lean = mix(lean, fluff, moss);
		rough = mix(rough, cushion.rough, moss);
	}
	stone *= mix(0.5, 1.0, open_light) * mix(0.72, 1.0, foot);  // crevices, and the shade at the foot

	NORMAL = normalize((VIEW_MATRIX * vec4(with_relief(n, lean), 0.0)).xyz);
	ALBEDO = nature_linear(nature_palette(stone, 0.0));
	ROUGHNESS = rough;
	SPECULAR = mix(0.12, 0.3, wet * (1.0 - moss));
	EMISSION = underwater_light(world, ALBEDO);  // caustics under water
	// At night the moss glows a little, in broad patches: barely there, and sickly rather than neon.
	float glow_patch = smoothstep(0.56, 0.74, far.a);
	vec3 moss_glow = mix(mix(vec3(0.04, 0.5, 0.46), vec3(0.3, 0.12, 0.55), smoothstep(0.55, 0.72, far.r)), vec3(0.05, 0.11, 0.06), gloom);
	EMISSION += moss_glow * moss * glow_patch * night_amount * 0.22;
}
