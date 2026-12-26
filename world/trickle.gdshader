shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, ambient_light_disabled, specular_schlick_ggx;
// The forest's small streams and puddles (world/forest_features.gd). Shallow, brown and clear over a wet bed, ragged at
// the edge, nearly black under the trees, with a cold glint where a lamp, the moon or your flashlight finds it.
// COLOR.rg the way it runs, COLOR.b how steeply, COLOR.a how open the sky is; UV metres along it and across;
// UV2.x its depth in metres.

#include "res://water_common.gdshaderinc"

global uniform float rain;
global uniform float gloom;
uniform sampler2D ground_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z *= 1.015;   // a little nearer, so that no fold of the ground comes through it
}

// What stands behind the water in the picture, mirrored: a short walk along the ray. a: 1 if it met something.
vec4 mirror(vec3 from, vec3 ray, mat4 projection, mat4 back) {
	float pace = 0.35;
	for (int i = 0; i < 11; i++) {
		from += ray * pace;
		pace *= 1.5;
		vec4 clip = projection * vec4(from, 1.0);
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		if (clip.w <= 0.0 || uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
			break;
		}
		vec4 there = back * vec4(uv * 2.0 - 1.0, texture(scene_depth, uv).r, 1.0);
		float behind = there.z / there.w - from.z;
		if (behind > 0.0 && behind < pace * 1.6 && -there.z / there.w > 1.2) {
			float border = smoothstep(0.0, 0.1, min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y)));
			return vec4(textureLod(scene_color, uv, 1.5).rgb, border);
		}
	}
	return vec4(0.0);
}

// Four soft noises, about 1 m from one hump to the next (world/ground/noise.png).
vec4 soft(vec2 p) {
	return texture(ground_noise, p / 32.0);
}

void fragment() {
	vec2 p = at.xz;
	vec2 way = COLOR.rg * 2.0 - 1.0;
	float runs = clamp(length(way), 0.0, 1.0);      // 0 in a puddle
	float steep = COLOR.b * runs;
	// The edge: bays, small notches, and pebbles that stand out of the shallows.
	float pebbles = smoothstep(0.66, 0.78, soft(p * 6.5 + 7.0).b);
	float depth = UV2.x + (soft(p * 0.9).g - 0.5) * 0.17 + (soft(p * 2.7 + 11.0).r - 0.5) * 0.08 - pebbles * 0.045;
	if (depth <= 0.0) {
		discard;
	}
	float edge = smoothstep(0.0, 0.012, depth);

	// How the surface tilts: ripples that slide down the stream, stronger where it drops, and drawn out along it.
	vec2 along = runs > 0.1 ? way / runs : vec2(1.0, 0.0);
	vec2 q = runs > 0.1 ? UV : p;
	q.x -= water_time * runs * (0.25 + 0.6 * steep);
	vec2 tilt = soft(q * vec2(1.7, 3.0)).rg - 0.5 + (soft(q * vec2(4.5, 7.0) + 5.0).gb - 0.5) * 0.7;
	tilt = (along * tilt.x + vec2(-along.y, along.x) * tilt.y) * mix(0.04, 0.3 + 0.5 * steep, runs);
	if (rain > 0.01 && -VERTEX.z < 25.0) {
		tilt += rain_rings(p) * 0.4 * rain;
	}
	vec3 normal = normalize(vec3(-tilt.x, 1.0, -tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	vec3 to_eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 bounce = reflect(-to_eye, normal);
	float fresnel = min(0.05 + 0.95 * pow(1.0 - clamp(dot(to_eye, normal), 0.0, 1.0), 4.0), 0.75);

	// What it mirrors: the misty dark between the trunks, scraps of sky between the crowns, and what stands near.
	float gap = soft(bounce.xz / max(bounce.y, 0.25) * 2.5 + p * 0.4).g;
	float sky = mix(smoothstep(0.3, 0.95, gap) * 0.65, 1.0, COLOR.a) * smoothstep(0.05, 0.5, bounce.y);
	vec3 above = mix(sky_tint.rgb, sky_zenith.rgb, 0.4) * mix(1.0, 0.6, gloom) * mix(1.0, 0.25, night_amount);
	vec3 mirrored = mix(above * vec3(0.15, 0.17, 0.145), above, sky);
	vec4 near = mirror(VERTEX, reflect(-VIEW, NORMAL), PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	mirrored = mix(mirrored, near.rgb, near.a);

	// The bed, wavering under peat-brown water: the deeper, the less of it.
	vec2 bent = clamp(SCREEN_UV + NORMAL.xy * vec2(0.5, 0.5) * min(depth, 0.08) / max(-VERTEX.z * 0.25, 0.4), vec2(0.002), vec2(0.998));
	vec3 bed = textureLod(scene_color, bent, 0.0).rgb;
	vec3 clear = exp(-vec3(7.0, 9.5, 15.0) * depth);
	vec3 water = mix(bed * clear + above * vec3(0.05, 0.045, 0.028) * (1.0 - clear), mirrored, fresnel);

	// Small broken water where it drops over stones.
	float churn = soft(q * vec2(3.0, 5.0) + 3.0).b * 0.6 + soft(q * vec2(9.0, 12.0)).r * 0.4;
	float white = smoothstep(0.25, 0.75, steep) * smoothstep(0.52, 0.72, churn);
	ALBEDO = vec3(0.4, 0.41, 0.37) * white;
	EMISSION = water * (1.0 - white) + above * 0.12 * white;
	ROUGHNESS = mix(0.09, 0.6, white);
	SPECULAR = 0.5;
	ALPHA = edge;
}
