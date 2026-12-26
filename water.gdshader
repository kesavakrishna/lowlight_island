shader_type spatial;
// Every water surface on the island (water update, phases 2-3): the sea (moving waves, exposure from the
// water map, surf on the reef and beaches), lakes and marshes (still, clear green or murky), rivers (flow
// along the ribbon, white water where it drops) and the plunge pool. Colour comes from how much water
// the light crosses: red is absorbed first, so white sand under clear water turns turquoise, then teal,
// then deep blue. At night foam, ripples and wakes glow with plankton (bright enough to bloom).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, depth_prepass_alpha;

#include "res://water_common.gdshaderinc"

global uniform sampler2D ripple_tex;   // R ripple height around the player (world/water.gd ripple sim)
global uniform vec4 ripple_rect;
global uniform float plankton_glow;
global uniform float rain;             // how hard it rains (world/storm.gd)

uniform int body = 1;                  // 0 sea, 1 lake, 2 marsh, 3 river, 4 pool
uniform vec2 current = vec2(0.0);      // m/s, scrolls the detail along the flow
uniform bool shaped = false;           // lakes and marshes trim to their wandering shore
uniform vec2 basin_radius = vec2(10.0);
uniform vec3 shore_phase = vec3(0.0);
uniform float shore_wander = 0.0;
uniform float clarity = 15.0;          // metres you can see through it
uniform vec4 scatter_color : source_color = vec4(0.02, 0.13, 0.27, 1.0);
global uniform float gloom;  // island.gd GLOOM
uniform int ssr_steps = 12;            // 0 = sky reflection only (Low preset)
uniform sampler2D detail_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D falling : repeat_enable, filter_linear_mipmap;  // strands of falling water (world/waterfall.gdshader), in alpha
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 world_pos;
varying vec3 local_pos;
varying float exposure;
varying float reef;
varying float crest;

float linear_depth(vec2 uv, float raw, mat4 inv_projection) {
	vec4 p = inv_projection * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return -p.z / p.w;
}

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	exposure = 0.0;
	reef = 0.0;
	crest = 0.0;
	if (body == 0) {
		vec4 info = water_info(world_pos.xz);
		// The swell only where the map says sea (G): the sea's grid runs under the whole island, and where a
		// river or pool lies at sea level (below the coastal falls) it heaved up through the fresh water
		// (owner, 4 Dec 2026). Land (B above 2) counts as 1. Must match water.gd exposure_at.
		exposure = min(info.b, 1.0) * smoothstep(0.0, 0.5, info.g);
		reef = max(info.a, 0.0);
		float scale = sea_state * exposure;
		float h = wave_height(world_pos.xz, scale);
		crest = h / max(scale * 0.6, 0.001);
		world_pos.y = sea_level + h;
		VERTEX.y = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).y;
	} else if (body == 3) {
		// A river's last stretch follows the tide (UV.x, near_mouth in world/water.gd), and a high tide lifts its low reaches.
		world_pos.y = max(mix(world_pos.y, sea_level + 0.03, UV.x), sea_level + 0.03);
		VERTEX.y = world_pos.y;
	}
}

// v9 (owner: waves come in to the edge, like on a beach): two laps at a time. Each lip starts in deeper
// water (`reach` metres of vertical depth), rolls in to the waterline and fades out there; a little broken
// foam trails behind it on the deep side. Measured in vertical water depth, so it follows any shore shape.
float shore_laps(vec2 p, float vdepth, float lace, float reach, float strength) {
	float result = 0.0;
	for (int k = 0; k < 2; k++) {
		float phase = fract(water_time * 0.06 + float(k) * 0.5 + dot(p, vec2(0.013, 0.009)) + lace * 0.05);
		float lip_depth = reach * (1.0 - phase);
		float life = smoothstep(0.0, 0.25, phase) * (1.0 - smoothstep(0.7, 1.0, phase));
		float lip = 1.0 - smoothstep(0.0, 0.008 + reach * 0.05, abs(vdepth - lip_depth));
		float trail = smoothstep(lip_depth, lip_depth + 0.004, vdepth) * (1.0 - smoothstep(lip_depth, lip_depth + reach * 0.35, vdepth));
		result = max(result, life * (lip * smoothstep(0.2, 0.6, lace) + trail * 0.3 * smoothstep(0.4, 0.75, lace)));
	}
	return result * strength;
}

// Rings where raindrops land: how the surface tilts there.
vec2 rain_rings(vec2 p) {
	vec2 tilt = vec2(0.0);
	for (int k = 0; k < 3; k++) {
		vec2 q = p * (1.7 + 0.9 * float(k)) + float(k) * 7.3;
		vec2 cell = floor(q);
		vec3 h = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)))) * 43758.5453);
		float age = fract(water_time * (0.9 + 0.5 * h.z) + h.x * 5.0);
		vec2 d = fract(q) - 0.25 - 0.5 * h.xy;
		float r = length(d);
		float ring = sin((r - age * 0.42) * 46.0) * (1.0 - smoothstep(0.0, 0.09, abs(r - age * 0.42))) * (1.0 - age);
		tilt += d / max(r, 0.01) * ring;
	}
	return tilt;
}

void fragment() {
	if (shaped) {
		vec2 n = local_pos.xz / basin_radius;
		float a = atan(n.y, n.x);
		float reach = 1.0 + shore_wander * (0.14 * sin(3.0 * a + shore_phase.x) + 0.08 * sin(5.0 * a + shore_phase.y) + 0.04 * sin(8.0 * a + shore_phase.z));
		if (length(n) > 0.98 * reach) {
			discard;
		}
	}
	vec2 p = world_pos.xz;
	// The sea's grid runs under the whole island. Some lake beds are lower than the sea, and there it showed through the
	// lake, white with foam where it washed over the floor of the flooded lab.
	float still = body == 0 ? 0.0 : 1.0;   // 1: no surf, and it mirrors the trees. All fresh water, and the sea where it lies in a hollow behind the shore
	if (body == 0) {
		vec4 here = water_info(p);
		if (here.g < 0.01) {
			discard;
		}
		still = clamp(-here.a, 0.0, 1.0);
	}
	float speed = body == 3 ? (0.1 + 0.3 * COLOR.r) : 1.0;  // v9 (owner: big rivers too wild): slower again  // v8 (owner: too fast): a slow drift, 0.15-0.6 m/s (was 0.6 + 2.2 r)
	// World v7: rivers carry their own flow direction in the vertex colour (b, a), one mesh for the whole network.
	vec2 flow = (body == 3 && COLOR.a < 0.999) ? (vec2(COLOR.b, COLOR.a)*2.0-1.0)*speed : current * speed;
	// Normal: sea waves, then drifting detail (scaled per body), then the ripple simulation.
	vec2 slope = vec2(0.0);
	if (body == 0) {
		slope = wave_slope(p, sea_state * exposure);
	}
	vec2 q = p - flow * water_time;
	// v9 (owner: rivers looked like ocean swell): a stream's ripples are small and gentle; the detail was
	// 10-23 m long at full strength, so a river read as big open-sea waves.
	float dscale = body == 3 ? 2.8 : 1.0;
	vec2 detail = texture(detail_map, q * vec2(0.043, 0.102) * dscale + vec2(water_time * 0.004, 0.0)).gb - 0.5;
	detail += (texture(detail_map, q.yx * vec2(0.12, 0.068) * dscale - vec2(0.0, water_time * 0.006)).bg - 0.5) * 0.55;
	// Cohesion pass (owner: the water moved far too much): softer ripples on every body of water.
	float roughness = body == 0 ? 0.18 + 0.2 * exposure : (body == 3 ? 0.22 : (body == 2 ? 0.2 : 0.26));
	slope += detail * roughness;
	if (rain > 0.01 && -VERTEX.z < 40.0) {
		slope += rain_rings(p) * 0.55 * rain * (1.0 - smoothstep(18.0, 40.0, -VERTEX.z));
	}
	float ripple = 0.0;
	vec2 ruv = (p - ripple_rect.xy) / ripple_rect.zw;
	if (ruv.x > 0.01 && ruv.y > 0.01 && ruv.x < 0.99 && ruv.y < 0.99) {
		float texel = 1.0 / 256.0;
		ripple = texture(ripple_tex, ruv).r;
		float rx = texture(ripple_tex, ruv + vec2(texel, 0.0)).r - texture(ripple_tex, ruv - vec2(texel, 0.0)).r;
		float rz = texture(ripple_tex, ruv + vec2(0.0, texel)).r - texture(ripple_tex, ruv - vec2(0.0, texel)).r;
		float edge = smoothstep(0.0, 0.12, min(min(ruv.x, ruv.y), min(1.0 - ruv.x, 1.0 - ruv.y)));
		slope += vec2(rx, rz) * 3.2 * edge;
		ripple *= edge;
	}
	vec3 world_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	// v9: the underside view only when the camera really is under this water (the back of a sloping stretch
	// seen from the bank drew as dark navy "underwater" patches).
	// A steep face (water pouring from one pool to the next) is always seen as falling water, from any side
	// (from below it drew as a smooth blue "underwater" slab hanging in the air).
	vec3 face_dir = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
	bool from_above = FRONT_FACING || CAMERA_POSITION_WORLD.y > world_pos.y + 0.02 || abs(face_dir.y) < 0.8;
	if (!from_above) {
		world_normal = -world_normal;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	vec3 view_dir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);  // towards the camera
	vec3 bounce = reflect(-view_dir, world_normal);
	float facing = clamp(dot(view_dir, world_normal), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	float absorb_scale = body == 0 ? mix(30.0 / clarity, 14.0, still) : 30.0 / clarity;
	vec3 absorb = vec3(0.45, 0.065, 0.045) * absorb_scale;

	if (!from_above) {
		// Looking up from underwater: Snell's window of bright sky, total internal reflection outside it.
		float window = smoothstep(0.6, 0.78, facing);
		vec2 uv = clamp(SCREEN_UV + world_normal.xz * 0.04, vec2(0.001), vec2(0.999));
		vec3 sky = mix(sky_tint.rgb, sky_zenith.rgb, 0.4) * 1.15 + texture(scene_color, uv).rgb * 0.25;
		vec3 inside = scatter_color.rgb * 0.7;
		vec3 col = mix(inside, sky, window);
		col += sun_light.rgb * pow(max(dot(-bounce, sun_dir), 0.0), 120.0) * 0.6 * window;
		col += vec3(0.25, 0.85, 0.95) * abs(ripple) * plankton_glow * night_amount * 3.0 * (body == 0 ? 1.0 : 0.04);
		ALBEDO = col;
		ALPHA = 1.0;
	} else {
		// How much water lies behind this pixel, and the bed seen through it (refracted).
		float surface_depth = -VERTEX.z;
		float bed = linear_depth(SCREEN_UV, texture(scene_depth, SCREEN_UV).r, INV_PROJECTION_MATRIX);
		float thickness = max(bed - surface_depth, 0.0);
		vec2 bend = world_normal.xz * 0.06 * clamp(thickness * 0.5, 0.0, 1.0);
		vec2 uv = clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999));
		float bent_bed = linear_depth(uv, texture(scene_depth, uv).r, INV_PROJECTION_MATRIX);
		if (bent_bed < surface_depth) {
			uv = SCREEN_UV;
			bent_bed = bed;
		}
		thickness = max(bent_bed - surface_depth, 0.0);
		vec3 floor_color = texture(scene_color, uv).rgb;
		vec3 transmit = exp(-absorb * thickness * 0.85);
		vec3 tint = (body == 0 ? mix(scatter_color.rgb, vec3(0.05, 0.08, 0.05), still) : scatter_color.rgb) * mix(1.0, 0.25, night_amount);
		vec3 body_color = floor_color * transmit + tint * (vec3(1.0) - transmit);
		// Turquoise lift over bright shallow sand (the lagoon look), strongest in the sea.
		if (body == 0) {
			float shallow = exp(-thickness * 0.35) * (1.0 - night_amount * 0.7);
			body_color += vec3(0.0, 0.09, 0.08) * shallow * (1.0 - exposure * 0.5) * (1.0 - gloom);
		}
		// Gloom: murky water instead of a turquoise lagoon.
		body_color = mix(body_color, dot(body_color, vec3(0.3, 0.5, 0.2)) * vec3(0.9, 1.0, 0.9), 0.7 * gloom);

		// Reflection: sky, then the scene by a short screen-space march where the preset allows.
		vec3 reflection = mix(sky_tint.rgb, sky_zenith.rgb, 1.0 - exp(-3.2 * max(bounce.y, 0.0)));
		// World update: streams, lakes and pools lie among trees, so near the horizon they mirror the
		// forest, not the pale sky (they read white at low angles).
		reflection = mix(reflection, vec3(0.1, 0.16, 0.09), still * 0.6 * (1.0 - smoothstep(0.05, 0.45, bounce.y)));
		reflection *= mix(1.0, 0.32, night_amount);
		if (ssr_steps > 0 && fresnel > 0.05) {
			vec3 ray = reflect(-VIEW, NORMAL);
			vec3 pos = VERTEX;
			float step_len = 0.6;
			for (int i = 0; i < 48; i++) {
				if (i >= ssr_steps) break;
				pos += ray * step_len;
				step_len *= 1.32;
				vec4 clip = PROJECTION_MATRIX * vec4(pos, 1.0);
				if (clip.w <= 0.0) break;
				vec2 suv = clip.xy / clip.w * 0.5 + 0.5;
				if (suv.x < 0.0 || suv.y < 0.0 || suv.x > 1.0 || suv.y > 1.0) break;
				float scene = linear_depth(suv, texture(scene_depth, suv).r, INV_PROJECTION_MATRIX);
				float diff = -pos.z - scene;
				// (Nothing nearer than 1.2 m: that is the player's own arms, player/arms.gd.)
				if (diff > 0.0 && diff < step_len * 2.5 && scene > 1.2) {
					float edge = smoothstep(0.0, 0.08, min(min(suv.x, suv.y), min(1.0 - suv.x, 1.0 - suv.y)));
					reflection = mix(reflection, texture(scene_color, suv).rgb, edge * 0.9);
					break;
				}
			}
		}
		vec3 col = mix(body_color, reflection, fresnel);

		// Sun glitter (a path of sparkles towards a low sun) and the moon's softer path.
		float glint = pow(max(dot(bounce, sun_dir), 0.0), 900.0) * 7.0 + pow(max(dot(bounce, sun_dir), 0.0), 120.0) * 0.35;
		glint *= smoothstep(-0.02, 0.08, sun_dir.y);
		glint *= body == 0 ? 1.0 : mix(1.0, 0.3, gloom);
		col += sun_light.rgb * glint * (0.35 + fresnel);
		float moon_path = pow(max(dot(bounce, moon_dir), 0.0), 260.0) * 1.5 * night_amount * smoothstep(0.0, 0.1, moon_dir.y);
		col += vec3(0.55, 0.7, 0.95) * moon_path * (body == 0 ? 1.0 : mix(1.0, 0.22, gloom));  // on still black water it was one white blot

		// Foam: where the water is thin over the bed (shores), on breaking crests (shallows, the reef),
		// river white water, and where the ripples are strongest.
		// v8: soft shorelines in fresh water: only a thin, faint rim on lakes and marshes (owner).
		float shore = 1.0 - smoothstep(0.02, body == 0 ? 0.22 : (body == 3 ? 0.24 : 0.11), thickness);  // v9: a narrower lace rim at sea
		float lace = texture(detail_map, p * 0.31 + vec2(water_time * 0.035, -water_time * 0.02)).r;
		float foam = shore * smoothstep(0.35, 0.75, lace + 0.25 * sin(water_time * 0.9 + p.x * 0.9 + p.y * 0.7));
		foam *= 1.0 - still;  // v9: no white rim round fresh water (streams churn white where they drop, below)
		if (body == 0) {
			float breaking = smoothstep(0.55, 1.0, crest) * (reef * 0.9 + (1.0 - smoothstep(1.0, 3.5, thickness)) * 0.6) * exposure;
			foam = max(foam, breaking * smoothstep(0.3, 0.7, lace));
			// v9: surf. Each wave runs up the beach and draws back: a band of lacy foam whose reach breathes
			// with a slow surge, brightest at its leading edge, broken by the lace so it never reads as a stripe.
			// Measured as the water's vertical depth (the view-ray thickness grows at grazing angles).
			// v9 (owner: the water ran from the edge outwards, and too much of it): each wave's lip only ever
			// travels in, from deeper water to the shore, and fades out on the sand; then the next one comes.
			float vdepth = thickness * max(view_dir.y, 0.03);
			foam = max(foam, shore_laps(p, vdepth, lace, 0.16 * (0.5 + 0.5 * exposure), 1.0) * (1.0 - night_amount * 0.3) * (1.0 - still));
		} else if (body == 1 || body == 4) {
			// v9: lakes and pools lap at their shore too: small, faint, always rolling in.
			float vdepth = thickness * max(view_dir.y, 0.03);
			foam = max(foam, shore_laps(p, vdepth, lace, 0.06, 0.35));
		}
		if (body == 3) {
			// v9: white water churns in soft, drifting clouds of bubbles (hard-thresholded streaks read as a
			// black-and-white print).
			float churn = texture(detail_map, q * 0.21 + vec2(water_time * 0.035, 0.0)).r * 0.55
				+ texture(detail_map, q.yx * 0.47 - vec2(0.0, water_time * 0.06)).r * 0.45;
			foam = max(foam, COLOR.g * smoothstep(0.2, 0.75, churn + COLOR.g * 0.2) * 0.9);
		}
		foam = max(foam, smoothstep(0.05, 0.25, abs(ripple)) * 0.6);
		vec3 foam_color = mix(vec3(0.9, 0.95, 0.96), vec3(0.42, 0.43, 0.38), gloom) * mix(1.0, 0.16, night_amount);
		col = mix(col, foam_color, clamp(foam, 0.0, 1.0) * 0.85);
		// Plankton: moving water glows blue-green at night, bright enough to bloom.
		// Moving water glows most: ripples, wakes and breaking crests; the still shore line only a little.
		float stir = clamp(foam * 0.4 + abs(ripple) * 4.0, 0.0, 1.5);
		col += vec3(0.18, 0.95, 0.88) * stir * plankton_glow * mix(1.0, 0.3, gloom) * night_amount * 2.4 * (body == 0 ? 1.0 : 0.04);  // world update: plankton is a sea thing; fresh water barely glows
		// v9: fresh water thins to nothing at its edge (the bed and damp bank show through), so the shore has
		// no hard line where the sheet meets the ground.
		col = mix(floor_color, col, mix(1.0, smoothstep(0.0, 0.07, thickness * max(view_dir.y, 0.03)), still));

		// A falling sheet (cascades and the waterfall lip) shows streaks instead of the flat surface.
		vec3 face = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
		float cascade = 1.0 - smoothstep(0.5, 0.88, abs(face.y));
		// Streaks run down the fall: laid out across the face's own width, so they never turn into diagonals.
		vec2 level = length(face.xz) > 0.05 ? normalize(face.xz) : vec2(1.0, 0.0);
		float wide = dot(world_pos.xz, vec2(-level.y, level.x));
		// v9: tumbling water: short, rounded churn sliding down (long streaks read as a glass ramp), and on a
		// stream it starts on gentler slopes too, so a steep reach reads as rapids, not a tilted slab.
		// On a real drop the same strands as the waterfalls, sliding down.
		float tumble = texture(detail_map, vec2(wide * 0.33, world_pos.y * 0.31 + water_time * 0.45)).r * 0.6
			+ texture(detail_map, vec2(wide * 0.8 + 0.31, world_pos.y * 0.55 + water_time * 0.7)).r * 0.4;  // calmer (owner, 4 Dec 2026): was 0.7 and 1.1
		float strands = texture(falling, vec2(wide * 0.3, world_pos.y * 0.13 + water_time * 0.4)).a * 0.6
			+ texture(falling, vec2(wide * 0.72 + 0.4, world_pos.y * 0.19 + water_time * 0.58)).a * 0.4;
		// v8: white over green-blue, thinning to nothing where it barely covers the rock (softens the edge).
		float white = mix(smoothstep(0.36, 0.64, tumble), smoothstep(0.45, 0.95, strands), smoothstep(0.55, 1.0, cascade));
		// v9: only real drops churn (COLOR.g: steep wet-to-wet water); the dip at every bank is not rapids.
		// v9 (owner: calm streams in their bed): on rivers only real drops tumble white, from the per-vertex
		// drop (soft edges); a sloping stretch stays clear flowing water (the per-triangle face slope gave
		// hard-edged white slabs).
		float rapids = body == 3 ? max(smoothstep(0.2, 0.7, COLOR.g) * 0.8, 1.0 - smoothstep(0.55, 0.82, abs(face.y))) : cascade;  // (a near-vertical face is a real drop: it pours white)
		vec3 pouring = mix(mix(vec3(0.13, 0.27, 0.27), vec3(0.04, 0.06, 0.06), gloom) + sky_zenith.rgb * 0.12, mix(vec3(0.80, 0.87, 0.88), vec3(0.44, 0.46, 0.44), gloom), white);
		pouring *= mix(1.0, 0.2, night_amount);
		col = mix(col, mix(floor_color, pouring, smoothstep(0.02, 0.45, thickness) * (0.7 + 0.3 * white)), rapids);
		ALBEDO = col;
		ALPHA = body == 3 ? 1.0 - UV.y : 1.0;  // a river runs out into the sea without an edge
	}
}
