shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
// v9 (owner: painted leaf cut-outs): each leaf blade of the habitat models shows one of our drawn sprays
// (flora/leaf_atlas.res, world/make_leaf_atlas.gd), cut out, so a crown reads as many small leaves instead
// of a few big flat ones. The blade's own coordinates place the spray: UV.x across, UV.y from stalk to tip.
// Cohesion pass: the shared palette, wind, distance fade and leaf light (world/nature.gdshaderinc), and the
// cut edge smoothed across the MSAA samples.
#define NATURE_LOD
#include "res://world/nature.gdshaderinc"
#include "res://world/leaf_wear.gdshaderinc"
uniform float breeze = 1.0;  // x the shared wind
uniform sampler2D leaf_atlas : filter_linear_mipmap_anisotropic;  // raw: the albedo is converted once below
uniform bool sprays = true;
varying vec3 colour;
varying vec3 spot;
varying vec3 faces;
varying flat float luck;
void vertex() {
	NATURE_LOD_VERTEX
	spot = VERTEX;
	faces = NORMAL;
	luck = plant_luck(MODEL_MATRIX[3].xz);
	colour = IN_SHADOW_PASS ? vec3(0.0) : nature_palette(COLOR.rgb, 1.0);
	float lift = VERTEX.y - MODEL_MATRIX[3].y;  // metres above the model's foot (VERTEX is in world space)
	VERTEX += nature_wind(VERTEX, clamp(lift, 0.0, 5.0) * breeze, 1.0);
	NATURE_LOD_COLLAPSE(MODEL_MATRIX[3].xyz)
}
void fragment() {
	NATURE_LOD_FRAGMENT
	float side=abs(UV.x-.5)*2.;
	if (sprays) {
		// Which drawn spray: the leaf's random value picks a column and one of the three leafy rows.
		float pick=fract(UV2.x*7.13+UV2.y*3.1);
		float col=floor(pick*4.0);
		float row=floor(fract(pick*5.37)*3.0);
		vec2 tile=vec2((col+clamp(UV.x,0.0,1.0))*0.25,(row+1.0-clamp(UV.y,0.0,1.0))*0.25);
		vec4 spray=texture(leaf_atlas,tile);
		ALBEDO=colour*spray.rgb*1.3*mix(vec3(.8,.86,.74),vec3(1.04,1.05,.88),UV.y);
		ALPHA=spray.a;
		ALPHA_SCISSOR_THRESHOLD=0.5;
		ALPHA_ANTIALIASING_EDGE=0.3;
		ALPHA_TEXTURE_COORDINATE=tile*vec2(textureSize(leaf_atlas,0));
	} else {
		float detail=1.-smoothstep(.016,.1,fwidth(UV.y));
		float rib=1.-smoothstep(.01,.08,side);
		float veins=pow(max(0.,cos((UV.y-side*.18)*54.)),12.);
		ALBEDO=colour*mix(vec3(.75,.82,.69),vec3(1.03,1.05,.86),UV.y)*(1.+detail*(.20*rib+.09*veins));
	}
	vec4 wear = wear_at(spot, faces);
	if (!IN_SHADOW_PASS && wear.a < 0.5) {   // (holes cost too much to draw in every shadow)
		discard;
	}
	ALBEDO = worn_leaf(ALBEDO, wear, luck);
	BACKLIGHT = nature_backlight(ALBEDO);  // v9: light through the leaves
	ALBEDO = nature_linear(ALBEDO);  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	ROUGHNESS = worn_rough(wear);
	SPECULAR = 0.3;
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
}
