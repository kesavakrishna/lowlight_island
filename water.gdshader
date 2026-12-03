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

uniform int body = 1;                  // 0 sea, 1 lake, 2 marsh, 3 river, 4 pool
uniform vec2 current = vec2(0.0);      // m/s, scrolls the detail along the flow
uniform bool shaped = false;           // lakes and marshes trim to their wandering shore
uniform vec2 basin_radius = vec2(10.0);
uniform vec3 shore_phase = vec3(0.0);
uniform float shore_wander = 0.0;
uniform float clarity = 15.0;          // metres you can see through it
uniform vec4 scatter_color : source_color = vec4(0.02, 0.13, 0.27, 1.0);
uniform int ssr_steps = 12;            // 0 = sky reflection only (Low preset)
uniform sampler2D detail_map : repeat_enable, filter_linear_mipmap;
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
		exposure = info.b;
		reef = info.a;
		float scale = sea_state * exposure;
		float h = wave_height(world_pos.xz, scale);
		crest = h / max(scale * 0.6, 0.001);
		world_pos.y = sea_level + h;
		VERTEX.y = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).y;
	}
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
	float speed = body == 3 ? (0.15 + 0.45 * COLOR.r) : 1.0;  // v8 (owner: too fast): a slow drift, 0.15-0.6 m/s (was 0.6 + 2.2 r)
	// World v7: rivers carry their own flow direction in the vertex colour (b, a), one mesh for the whole network.
	vec2 flow = (body == 3 && COLOR.a < 0.999) ? (vec2(COLOR.b, COLOR.a)*2.0-1.0)*speed : current * speed;
	// Normal: sea waves, then drifting detail (scaled per body), then the ripple simulation.
	vec2 slope = vec2(0.0);
	if (body == 0) {
		slope = wave_slope(p, sea_state * exposure);
	}
	vec2 q = p - flow * water_time;
	vec2 detail = texture(detail_map, q * vec2(0.043, 0.102) + vec2(water_time * 0.004, 0.0)).gb - 0.5;
	detail += (texture(detail_map, q.yx * vec2(0.12, 0.068) - vec2(0.0, water_time * 0.006)).bg - 0.5) * 0.55;
	float roughness = body == 0 ? 0.28 + 0.3 * exposure : (body == 3 ? 1.0 : (body == 2 ? 0.3 : 0.42));
	slope += detail * roughness;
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
	bool from_above = FRONT_FACING;
	if (!from_above) {
		world_normal = -world_normal;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	vec3 view_dir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);  // towards the camera
	vec3 bounce = reflect(-view_dir, world_normal);
	float facing = clamp(dot(view_dir, world_normal), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	float absorb_scale = 30.0 / clarity;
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
		vec3 tint = scatter_color.rgb * mix(1.0, 0.25, night_amount);
		vec3 body_color = floor_color * transmit + tint * (vec3(1.0) - transmit);
		// Turquoise lift over bright shallow sand (the lagoon look), strongest in the sea.
		if (body == 0) {
			float shallow = exp(-thickness * 0.35) * (1.0 - night_amount * 0.7);
			body_color += vec3(0.0, 0.09, 0.08) * shallow * (1.0 - exposure * 0.5);
		}

		// Reflection: sky, then the scene by a short screen-space march where the preset allows.
		vec3 reflection = mix(sky_tint.rgb, sky_zenith.rgb, 1.0 - exp(-3.2 * max(bounce.y, 0.0)));
		// World update: streams, lakes and pools lie among trees, so near the horizon they mirror the
		// forest, not the pale sky (they read white at low angles).
		if (body != 0) {
			reflection = mix(reflection, vec3(0.1, 0.16, 0.09), 0.6 * (1.0 - smoothstep(0.05, 0.45, bounce.y)));
		}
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
				if (diff > 0.0 && diff < step_len * 2.5) {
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
		col += sun_light.rgb * glint * (0.35 + fresnel);
		float moon_path = pow(max(dot(bounce, moon_dir), 0.0), 260.0) * 1.5 * night_amount * smoothstep(0.0, 0.1, moon_dir.y);
		col += vec3(0.55, 0.7, 0.95) * moon_path;

		// Foam: where the water is thin over the bed (shores), on breaking crests (shallows, the reef),
		// river white water, and where the ripples are strongest.
		// v8: soft shorelines in fresh water: only a thin, faint rim on lakes and marshes (owner).
		float shore = 1.0 - smoothstep(0.02, body == 0 ? 0.5 : (body == 3 ? 0.24 : 0.11), thickness);
		float lace = texture(detail_map, p * 0.31 + vec2(water_time * 0.05, -water_time * 0.03)).r;
		float foam = shore * smoothstep(0.35, 0.75, lace + 0.25 * sin(water_time * 1.7 + p.x * 0.9 + p.y * 0.7));
		foam *= body == 0 ? 1.0 : 0.0;  // v9: no white rim round fresh water (streams churn white where they drop, below)
		if (body == 0) {
			float breaking = smoothstep(0.55, 1.0, crest) * (reef * 0.9 + (1.0 - smoothstep(1.0, 3.5, thickness)) * 0.6) * exposure;
			foam = max(foam, breaking * smoothstep(0.3, 0.7, lace));
			// v9: surf. Each wave runs up the beach and draws back: a band of lacy foam whose reach breathes
			// with a slow surge, brightest at its leading edge, broken by the lace so it never reads as a stripe.
			// Measured as the water's vertical depth (the view-ray thickness grows at grazing angles).
			float vdepth = thickness * max(view_dir.y, 0.03);
			float surge = 0.5 + 0.5 * sin(water_time * 0.62 + dot(p, vec2(0.031, 0.022)) + lace * 0.8);
			float front = 0.025 + 0.2 * surge * (0.5 + 0.5 * exposure);
			float wash = 1.0 - smoothstep(front * 0.5, front, vdepth);
			float lip = 1.0 - smoothstep(0.0, 0.015 + 0.02 * surge, abs(vdepth - front * 0.85));
			float fizz = texture(detail_map, p * 0.9 + vec2(-water_time * 0.03, water_time * 0.05)).r;
			foam = max(foam, (wash * 0.45 * smoothstep(0.3, 0.65, fizz) + lip * smoothstep(0.25, 0.6, lace)) * (1.0 - night_amount * 0.3));
		}
		if (body == 3) {
			// v9: white water churns in soft, drifting clouds of bubbles (hard-thresholded streaks read as a
			// black-and-white print).
			float churn = texture(detail_map, q * 0.21 + vec2(water_time * 0.035, 0.0)).r * 0.55
				+ texture(detail_map, q.yx * 0.47 - vec2(0.0, water_time * 0.06)).r * 0.45;
			foam = max(foam, COLOR.g * smoothstep(0.2, 0.75, churn + COLOR.g * 0.2) * 0.9);
		}
		foam = max(foam, smoothstep(0.05, 0.25, abs(ripple)) * 0.6);
		vec3 foam_color = vec3(0.9, 0.95, 0.96) * mix(1.0, 0.16, night_amount);
		col = mix(col, foam_color, clamp(foam, 0.0, 1.0) * 0.85);
		// Plankton: moving water glows blue-green at night, bright enough to bloom.
		// Moving water glows most: ripples, wakes and breaking crests; the still shore line only a little.
		float stir = clamp(foam * 0.4 + abs(ripple) * 4.0, 0.0, 1.5);
		col += vec3(0.18, 0.95, 0.88) * stir * plankton_glow * night_amount * 2.4 * (body == 0 ? 1.0 : 0.04);  // world update: plankton is a sea thing; fresh water barely glows
		// v9: fresh water thins to nothing at its edge (the bed and damp bank show through), so the shore has
		// no hard line where the sheet meets the ground.
		if (body != 0) {
			col = mix(floor_color, col, smoothstep(0.0, 0.07, thickness * max(view_dir.y, 0.03)));
		}

		// A falling sheet (cascades and the waterfall lip) shows streaks instead of the flat surface.
		vec3 face = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
		float cascade = 1.0 - smoothstep(0.5, 0.88, abs(face.y));
		// Streaks run down the fall: laid out across the face's own width, so they never turn into diagonals.
		vec2 level = length(face.xz) > 0.05 ? normalize(face.xz) : vec2(1.0, 0.0);
		float wide = dot(world_pos.xz, vec2(-level.y, level.x));
		// v9: tumbling water: short, rounded churn sliding down (long streaks read as a glass ramp), and on a
		// stream it starts on gentler slopes too, so a steep reach reads as rapids, not a tilted slab.
		float tumble = texture(detail_map, vec2(wide * 0.33, world_pos.y * 0.31 + water_time * 0.7)).r * 0.6
			+ texture(detail_map, vec2(wide * 0.8 + 0.31, world_pos.y * 0.55 + water_time * 1.1)).r * 0.4;
		// v8: white over green-blue, thinning to nothing where it barely covers the rock (softens the edge).
		float white = smoothstep(0.36, 0.64, tumble);
		float rapids = body == 3 ? max(cascade, (1.0 - smoothstep(0.86, 0.985, abs(face.y))) * 0.9) : cascade;
		vec3 falling = mix(vec3(0.13, 0.27, 0.27) + sky_zenith.rgb * 0.12, vec3(0.80, 0.87, 0.88), white) * mix(1.0, 0.32, night_amount);
		col = mix(col, mix(floor_color, falling, smoothstep(0.02, 0.45, thickness) * (0.7 + 0.3 * white)), rapids);
		ALBEDO = col;
		ALPHA = 1.0;
	}
}
