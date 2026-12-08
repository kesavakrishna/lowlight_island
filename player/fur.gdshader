// Short beard and hair as shells (player/build_passenger.gd shell_mesh): each layer, a little farther out
// from the skin, keeps only round strand sections. Strands have random lengths and thin toward their
// tips, so the edge of the beard and the hairline fade softly instead of ending in a cut-out line.
//   COLOR.r: this layer's height (0 at the skin, 1 at the longest strand tip)
//   COLOR.g: the mask: how much beard or hair grows here (sparser and shorter toward the edges)
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float density = 900.0;        // strand cells per UV unit (set by the build from the UV scale)
uniform vec3 root_color : source_color = vec3(0.11, 0.075, 0.05);
uniform vec3 tip_color : source_color = vec3(0.34, 0.245, 0.16);
uniform float grey = 0.06;            // share of grey strands
uniform float thickness = 0.42;       // strand radius at the root, in cells

varying vec2 layer;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	layer = COLOR.rg;
}

void fragment() {
	float h = layer.x;
	float mask = layer.y;
	vec2 g = UV * density;
	vec2 cell = floor(g);
	float grow = mix(0.45, 1.0, hash(cell));
	if (hash(cell + 17.3) > mask * 1.2 || h > grow)
		discard;
	vec2 centre = vec2(hash(cell + 5.1), hash(cell + 9.7)) * 0.5 + 0.25;
	float t = h / grow;
	float px = length(fwidth(g));   // cells per pixel: far away, strands merge into a soft mass instead of specks
	if (length(fract(g) - centre) > thickness * (1.0 - 0.75 * t) + px * 0.45)
		discard;
	vec3 c = mix(root_color, tip_color, t * t);
	if (hash(cell + 41.9) < grey)
		c = mix(c, vec3(0.44, 0.42, 0.39), 0.75);
	ALBEDO = c;
	AO = mix(0.5, 1.0, h);
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.62;
	SPECULAR = 0.32;
	BACKLIGHT = vec3(0.06, 0.045, 0.035);
}
