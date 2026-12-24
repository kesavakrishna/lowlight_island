shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://world/clouds.gdshaderinc"  // world v7: moving cloud shadows
// Cohesion pass: each impostor fades in by its own distance as its tree's distant model fades out (the same
// dither, opposite halves: world/nature.gdshaderinc), so the far forest no longer swaps a whole cell at once.
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"
// World v7: a far tree impostor (world/impostors.gd). The quad turns about its vertical axis to face the
// camera and shows the atlas frame (of `frames`, rendered at even turns of the model) nearest the direction
// it is seen from. INSTANCE_CUSTOM.r = the tree's own turn (0..1 of a full circle).
uniform sampler2DArray atlas : source_color, filter_linear_mipmap, repeat_disable;  // one layer per species (INSTANCE_CUSTOM.g)
uniform int frames = 8;
varying float v_frame;
varying float v_layer;
varying float v_own;

void vertex() {
	NATURE_LOD_VERTEX
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_cam = cam - origin;
	to_cam.y = 0.0;
	to_cam = length(to_cam) > 0.001 ? normalize(to_cam) : vec3(0.0, 0.0, 1.0);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	vec3 world = origin + right * VERTEX.x * size + vec3(0.0, 1.0, 0.0) * VERTEX.y * size;
	// The frame: the tree's own turn minus the direction the camera is in, in steps of one frame.
	float view_angle = atan(to_cam.x, to_cam.z);
	float step = 6.2831853 / float(frames);
	float f = round((INSTANCE_CUSTOM.r * 6.2831853 - view_angle) / step);
	v_frame = mod(f, float(frames));
	v_layer = INSTANCE_CUSTOM.g;
	v_own = fract(sin(dot(floor(origin.xz), vec2(12.9898, 78.233))) * 43758.5453);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = (inverse(MODEL_MATRIX) * vec4(normalize(to_cam * 0.6 + vec3(0.0, 0.8, 0.0)), 0.0)).xyz;
	NATURE_LOD_COLLAPSE(vec3(0.0))
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec2 uv = vec2((v_frame + UV.x) / float(frames), UV.y);
	vec4 c = texture(atlas, vec3(uv, v_layer));
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = uv * vec2(textureSize(atlas, 0).xy);
	// v8: each crown its own shade, darker below and brighter on top, so the far forest reads as many
	// separate trees instead of one flat wash.
	vec3 own_tint = mix(vec3(0.72, 0.82, 0.86), vec3(1.22, 1.14, 0.82), v_own);
	ALBEDO = c.rgb * own_tint * mix(1.28, 0.55, smoothstep(0.12, 0.85, UV.y));
	ALBEDO *= cloud_shade((INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz);  // world v7: cloud shadows
	ROUGHNESS = 0.9;
}
