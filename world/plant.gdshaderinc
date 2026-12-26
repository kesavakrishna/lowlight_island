// Cohesion pass: the one material for every model surface that used to be a StandardMaterial3D (the habitat
// and ecosystem packs, world/make_flora.gd, palms, ferns, flowers, fungi, clutter leaves). world/nature.gd
// converts them at load, carrying over their colour, texture, cut-out, culling and glow. On top: the shared
// palette, wind, distance fade and leaf light (world/nature.gdshaderinc).
// Variants: world/plant.gdshader (one-sided), plant_two_sided.gdshader, plant_cutout.gdshader (drawn sprays).
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"
#include "res://world/leaf_wear.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);  // the old material's colour (multiplies the vertex colour)
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform bool use_texture = false;
uniform vec4 emission : source_color = vec4(0.0);
uniform float emission_energy = 0.0;  // the night glow (island.update_light) drives this on glowing surfaces
uniform bool leafy = false;           // light passes through (leaves, petals, fronds, blades)
uniform float lever = 0.0;            // wind: metres of lever per metre of height (0 = holds still)
uniform float lever_max = 3.0;        // ...up to this height (m)

varying vec3 colour;  // the vertex colour through the palette, a display colour
varying float height; // metres above the model's foot
varying vec3 spot;    // world position, before the wind moves it (the wear stays where it is on the leaf)
varying vec3 faces;
varying flat float luck;

void vertex() {
	NATURE_LOD_VERTEX
	vec3 foot = MODEL_MATRIX[3].xyz;
	height = VERTEX.y - foot.y;
	spot = VERTEX;
	faces = NORMAL;
	luck = plant_luck(foot.xz);
	colour = IN_SHADOW_PASS ? vec3(0.0) : nature_palette(COLOR.rgb * albedo.rgb, 1.0);
	if (lever > 0.0) {
		VERTEX += nature_wind(VERTEX, clamp(height, 0.0, lever_max) * lever, leafy ? 1.0 : 0.0);
	}
	NATURE_LOD_COLLAPSE(MODEL_MATRIX[3].xyz)
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec4 wear = wear_at(spot, faces);
	vec3 leaf = colour * mix(vec3(1.0), vec3(0.42, 0.34, 0.26), wear.r) * (0.8 + 0.5 * wear.b);  // stalks, caps and shells are only stained
	if (leafy) {
#ifdef TWO_SIDED
		if (!IN_SHADOW_PASS && wear.a < 0.5) {
			discard;
		}
#endif
		leaf = worn_leaf(colour, wear, luck);
	}
	vec3 lin = nature_linear(leaf);
	if (use_texture) {
		vec4 t = texture(albedo_texture, UV);
		lin *= t.rgb;
#ifdef CUTOUT
		ALPHA = t.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		ALPHA_ANTIALIASING_EDGE = 0.3;  // with MSAA the cut edge is smoothed across the samples (alpha to coverage)
		ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_texture, 0));
#endif
	}
	ALBEDO = lin;
	SPECULAR = 0.1 + 0.2 * soaked;
	if (leafy) {
		BACKLIGHT = nature_backlight(leaf);
		SPECULAR = 0.3;
	}
	// Gloom: what shines by itself is faint and sickly, never pink or violet.
	vec3 shine = emission.rgb * emission_energy;
	EMISSION = mix(shine, dot(shine, vec3(0.3, 0.5, 0.2)) * vec3(0.6, 1.0, 0.7), gloom);
	ROUGHNESS = leafy ? worn_rough(wear) : 0.92 - 0.3 * soaked;
	// No back-face flip here: Godot already turns NORMAL toward the viewer on a cull_disabled back face (a second
	// flip turned sunlit backs of leaves black, tested in a scene). As the old StandardMaterial3D surfaces lit.
}
