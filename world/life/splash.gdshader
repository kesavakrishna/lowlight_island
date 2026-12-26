shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;
// One raindrop landing (world/storm.gd): a ring that opens on the ground or the water, and a small crown of drops above
// it. INSTANCE_CUSTOM.x: when it landed, y: 1 on water. UV2.x: 0 the ring, 1 the crown.
uniform float clock;
const float LASTS = 0.34;
varying float age;
varying flat float own;
varying flat float ring;    // how clear the ring is: faint on land

void vertex() {
	age = (clock - INSTANCE_CUSTOM.x) / LASTS;
	ring = mix(0.12, 0.35, INSTANCE_CUSTOM.y);
	own = fract(INSTANCE_CUSTOM.x * 91.7 + MODEL_MATRIX[3].x * 7.3);
	if (age < 0.0 || age > 1.0) {
		VERTEX = vec3(0.0);
	} else if (UV2.x < 0.5) {
		VERTEX.xz *= mix(1.0, 2.2, INSTANCE_CUSTOM.y);
	}
}

void fragment() {
	ALBEDO = vec3(0.5, 0.54, 0.56);
	if (UV2.x < 0.5) {
		float r = length(UV - 0.5) * 2.0;
		ALPHA = (1.0 - smoothstep(0.0, 0.14, abs(r - 0.15 - 0.75 * age))) * (1.0 - age) * ring;
	} else {
		float drops = 0.0;
		for (int i = 0; i < 5; i++) {   // thrown up and outwards, each its own way
			vec2 luck = fract(sin(vec2(float(i) * 12.9 + own * 78.2, float(i) * 39.3 + own * 31.1)) * 43758.5);
			vec2 at = vec2(0.5 + (luck.x - 0.5) * (0.2 + 0.8 * age), (0.35 + 0.65 * luck.y) * 3.6 * age * (1.0 - age));
			vec2 off = (vec2(UV.x, 1.0 - UV.y) - at) * vec2(0.15, 0.11);   // metres
			drops += 1.0 - smoothstep(0.0012, 0.0042, length(off * vec2(1.0, 0.55)));
		}
		ALPHA = min(drops, 1.0) * (1.0 - age * age) * 0.55;
	}
}

// Water takes the light from any side.
void light() {
	DIFFUSE_LIGHT += 0.9 * ATTENUATION * LIGHT_COLOR / PI;
}
