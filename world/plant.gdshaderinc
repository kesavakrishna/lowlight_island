// Cohesion pass: the one material for every model surface that used to be a StandardMaterial3D (the habitat
// and ecosystem packs, world/make_flora.gd, palms, ferns, flowers, fungi, clutter leaves). world/nature.gd
// converts them at load, carrying over their colour, texture, cut-out, culling and glow. On top: the shared
// palette, wind, distance fade and leaf light (world/nature.gdshaderinc).
// Variants: world/plant.gdshader (one-sided), plant_two_sided.gdshader, plant_cutout.gdshader (drawn sprays).
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);  // the old material's colour (multiplies the vertex colour)
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform bool use_texture = false;
uniform vec4 emission : source_color = vec4(0.0);
uniform float emission_energy = 0.0;  // the night glow (island.update_light) drives this on glowing surfaces
uniform bool leafy = false;           // light passes through (leaves, petals, fronds, blades)
uniform float lever = 0.0;            // wind: metres of lever per metre of height (0 = holds still)
uniform float lever_max = 3.0;        // ...up to this height (m)
uniform bool sheath = false;          // a tree's moss sheath: shows only on mossy trees, as far up as the bark's moss

varying vec3 colour;  // the vertex colour through the palette, a display colour
varying float height; // metres above the model's foot
varying vec3 spot;    // world position (fixed to the surface, for the sheath's ragged top)
varying flat vec3 foot_moss;

void vertex() {
	NATURE_LOD_VERTEX
	vec3 foot = MODEL_MATRIX[3].xyz;
	height = VERTEX.y - foot.y;
	spot = VERTEX;
	colour = nature_palette(COLOR.rgb * albedo.rgb, 1.0);
	foot_moss = sheath ? nature_moss(foot.xz) : vec3(0.0);
	if (lever > 0.0) {
		VERTEX += nature_wind(VERTEX, clamp(height, 0.0, lever_max) * lever, leafy ? 1.0 : 0.0);
	}
	NATURE_LOD_COLLAPSE(MODEL_MATRIX[3].xyz)
}

void fragment() {
	NATURE_LOD_FRAGMENT
	vec3 lin = nature_linear(colour);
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
	if (sheath) {
		// The same reach as the painted moss in world/bark.gdshader, with a soft ragged top.
		float reach = mix(0.6, 7.0, foot_moss.x) * 0.75;
		float edge = 0.35 + 0.3 * sin(spot.x * 3.1 + spot.z * 2.3 + height * 0.9) * sin(spot.z * 1.7 - spot.x * 1.1);
		if (foot_moss.x < 0.18 || height > reach - edge) {
			discard;
		}
	}
	ALBEDO = lin;
	if (leafy) {
		BACKLIGHT = nature_backlight(colour);
	}
	// Gloom: what shines by itself is faint and sickly, never pink or violet.
	vec3 shine = emission.rgb * emission_energy;
	EMISSION = mix(shine, dot(shine, vec3(0.3, 0.5, 0.2)) * vec3(0.6, 1.0, 0.7), gloom);
	ROUGHNESS = leafy ? 0.8 : 0.92;
	// No back-face flip here: Godot already turns NORMAL toward the viewer on a cull_disabled back face (a second
	// flip turned sunlit backs of leaves black, tested in a scene). As the old StandardMaterial3D surfaces lit.
}
