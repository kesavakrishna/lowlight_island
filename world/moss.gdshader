shader_type spatial;
render_mode diffuse_burley, world_vertex_coords;
// Moss on mounds, stumps and fallen logs, and the sheath round a mossy trunk's foot: the painted cushions that grow on the
// ground too (world/ground/ground.gdshaderinc), with a little of the model's own green.
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"
#include "res://world/ground/ground.gdshaderinc"

uniform bool sheath = false;   // a tree's: it shows only on mossy trees, as far up as the moss painted on the bark

varying vec3 at;
varying vec3 faces;
varying vec3 tone;
varying flat vec2 foot;        // how high the model stands, and how mossy it is there

void vertex() {
	NATURE_LOD_VERTEX
	at = VERTEX;
	faces = NORMAL;
	tone = COLOR.rgb;
	foot = vec2(MODEL_MATRIX[3].y, sheath ? nature_moss(MODEL_MATRIX[3].xz).x : 1.0);
	NATURE_LOD_COLLAPSE(MODEL_MATRIX[3].xyz)
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 right = dFdx(at), down = dFdy(at);
	vec4 patches = soft_noise(at.xz * 0.9 + at.y * 0.4);
	if (sheath) {
		// The same reach as in world/bark.gdshader, with a ragged top.
		float reach = mix(0.6, 7.0, foot.y) * 0.75;
		if (foot.y < 0.18 || at.y - foot.x > reach - 0.65 * patches.g) {
			discard;
		}
	}
	vec3 n = normalize(faces);
	vec3 lean;
	Piece cushion = ground_on(MOSS, at, n, right, down, true, lean);
	float light = dot(tone, vec3(0.3, 0.55, 0.15));
	vec3 colour = cushion.colour * mix(vec3(1.7, 1.6, 1.3), vec3(1.0), patches.b);
	colour *= mix(vec3(1.0), tone / max(light, 0.04), 0.3) * (1.0 - 0.25 * soaked);
	NORMAL = normalize((VIEW_MATRIX * vec4(with_relief(n, lean), 0.0)).xyz);
	ALBEDO = nature_linear(nature_palette(colour, 0.0));
	ROUGHNESS = mix(cushion.rough, 0.6, soaked);
	SPECULAR = 0.12 + 0.15 * soaked;
}
