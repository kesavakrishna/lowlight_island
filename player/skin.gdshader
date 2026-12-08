// The passenger's skin (player/build_passenger.gd): MakeHuman's photographic skin texture, softened and
// made matte to sit in the game's look (natural forms, restrained surface grain, soft shading).
//   COLOR.r: cavity, baked (soft shade in creases and between the fingers)
//   COLOR.g: where grime gathers (hands, forearms, lower legs)
//   COLOR.b: under the beard and hair (shaded skin and stubble)
//   CUSTOM0: the rest position (xyz) and how much of the hand this is (w)
// The texture gives the hands only a small patch, so their close-up detail is drawn here per pixel from
// the finger joints (build_passenger.gd hand_uniforms): wrinkles over each joint on the back of the
// fingers, flexion creases on the palm side, tendons on the back of the hand, reddened knuckles.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tone : source_color = vec3(1.0, 0.93, 0.86);   // a sun-warmed survivor; other skin tones start here
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float relief = 0.55;          // depth of the fine relief (pores, wrinkles)
uniform float soften = 0.5;           // mip bias: softens pores a little toward the world's matte look
uniform vec3 stubble_color : source_color = vec3(0.13, 0.11, 0.1);
uniform float flatten = 0.12;         // pulls the texture's contrast toward its own average
uniform float grime = 0.55;           // dirt from the crash and the island
uniform float wet = 0.0;              // after the water (0 to 1)
uniform float pull = 1.0;             // the first-person arms draw nearer the eye (player/arms.gd); 1 = true depth
uniform vec4 joints[28];
uniform vec4 axes[28];
uniform vec4 tendon_a[10];
uniform vec4 tendon_b[10];
uniform vec4 dorsal[2];
uniform float crease_depth = 0.00014; // metres
uniform float tendon_height = 0.0005;

varying vec3 bake;
varying vec4 rest;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	bake = COLOR.rgb;
	rest = CUSTOM0;
	// Written every time: once a shader writes POSITION anywhere, Godot no longer fills it in itself.
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(view.xyz * pull, 1.0);
}

void fragment() {
	vec3 c = texture(albedo_tex, UV, soften).rgb;
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(lum), c, 0.86);                  // a touch less saturated
	c = (c - lum) + mix(lum, 0.42, flatten);      // gentler contrast
	c *= tone;
	// Creases: soft shade, a little redder (blood under thin skin).
	float cavity = bake.r;
	c *= mix(vec3(0.62, 0.52, 0.5), vec3(1.0), smoothstep(0.35, 1.0, cavity));

	// Hand detail: a height (metres) and shading from the finger joints.
	float h = 0.0;
	float crease = 0.0;
	float knuckle = 0.0;
	if (rest.w > 0.02) {
		vec3 p = rest.xyz;
		for (int i = 0; i < 28; i++) {
			vec3 d = p - joints[i].xyz;
			float dd = dot(d, d);
			if (dd > 0.0004)
				continue;
			int side = int(joints[i].w) / 2;
			float big = mod(joints[i].w, 2.0);
			vec3 back = dorsal[side].xyz;
			vec3 ax = axes[i].xyz;
			float along = dot(d, ax);
			vec3 radial = normalize(d - ax * along + back * 1e-5);
			float up = dot(radial, back);
			float across = dot(radial, cross(ax, back));
			// Back of the finger: a few wavy wrinkles across the joint.
			float wav = along + 0.00035 * sin(across * 9.0 + float(i) * 1.7) + 0.00018 * sin(across * 23.0 + float(i));
			float spacing = mix(0.0017, 0.0024, big);
			float lines = 0.5 + 0.5 * cos(wav / spacing * 6.2832);
			lines = lines * lines;
			float fw = along / mix(0.0032, 0.005, big);   // (squares, not pow: GLSL pow of a negative is undefined)
			float fade = exp(-fw * fw) * smoothstep(0.15, 0.7, up);
			crease += lines * fade * mix(1.0, 0.55, big);
			knuckle += exp(-dd / mix(0.00003, 0.00008, big)) * smoothstep(0.0, 0.6, up);
			// Palm side: one deep flexion crease at the joint.
			float pw = (along + 0.0015 * (1.0 - big)) / 0.0006;
			crease += exp(-pw * pw) * (1.0 - smoothstep(-0.65, -0.25, up)) * 0.9;   // (GLSL smoothstep needs edge0 < edge1)
		}
		for (int i = 0; i < 10; i++) {
			vec3 a = tendon_a[i].xyz;
			vec3 ab = tendon_b[i].xyz - a;
			float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
			vec3 d = p - (a + ab * t);
			vec3 back = dorsal[int(tendon_a[i].w)].xyz;
			float above = dot(d, back);
			vec3 lat = d - back * above;
			h += exp(-dot(lat, lat) / 0.0000064) * smoothstep(-0.002, 0.004, above) * sqrt(max(sin(3.1416 * t), 0.0)) * tendon_height;
		}
		h -= min(crease, 1.2) * crease_depth;
		h *= rest.w;
		crease *= rest.w;
		knuckle *= rest.w;
	}
	// Bump from the height, on any surface (Mikkelsen's surface-gradient method), so it follows the skinning.
	// Worked in millimetres: in metres the products are around 1e-7 and lose precision.
	vec3 dpdx = dFdx(VERTEX) * 1000.0;
	vec3 dpdy = dFdy(VERTEX) * 1000.0;
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h * 1000.0) * r1 + dFdy(h * 1000.0) * r2);
	NORMAL = normalize(NORMAL - grad / max(abs(det), 1e-6));
	c *= 1.0 - 0.32 * min(crease, 1.0);
	c = mix(c, c * vec3(1.06, 0.8, 0.76), min(knuckle, 1.0) * 0.5);

	// Grime: blotchy dirt, mostly on the backs of the hands, the knuckles and in the creases.
	float blotch = noise(UV * 90.0) * 0.6 + noise(UV * 260.0) * 0.4;
	float dirt = grime * bake.g * smoothstep(0.35, 0.75, blotch + (1.0 - cavity) * 0.5 + crease * 0.3);
	c = mix(c, vec3(0.24, 0.19, 0.14), dirt * 0.55);
	// Under the beard and hair: the shadowed skin and stubble between the strands (COLOR.b).
	float stubble = bake.b * (0.55 + 0.45 * noise(UV * 2600.0));
	c = mix(c, stubble_color, stubble * 0.7);
	c *= 1.0 - wet * 0.18;
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, UV, soften).rgb;
	NORMAL_MAP_DEPTH = relief;
	ROUGHNESS = mix(mix(0.58, 0.72, dirt), 0.32, wet);
	SPECULAR = 0.38;
	SSS_STRENGTH = 0.28;
	BACKLIGHT = vec3(0.32, 0.12, 0.07) * 0.6;
	AO = mix(0.55, 1.0, cavity) * (1.0 - 0.35 * min(crease, 1.0));
	AO_LIGHT_AFFECT = 0.4;
}
