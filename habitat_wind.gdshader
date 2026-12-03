shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform float breeze = 0.035;
// v9 (owner: painted leaf cut-outs): each leaf blade of the habitat models shows one of our drawn sprays
// (flora/leaf_atlas.res, world/make_leaf_atlas.gd), cut out, so a crown reads as many small leaves instead
// of a few big flat ones. The blade's own coordinates place the spray: UV.x across, UV.y from stalk to tip.
uniform sampler2D leaf_atlas : filter_linear_mipmap_anisotropic;  // raw: the albedo is converted once below
uniform bool sprays = true;
void vertex() {
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float swing=sin(TIME*.78+p.x*.13+p.z*.09);
	float flutter=sin(TIME*2.4+p.z*1.46+p.y*1.13);
	// Gentle flutter: a faster one made fine leaves and needles twinkle at night.
	VERTEX.xz+=vec2(.85,.32)*breeze*min(max(VERTEX.y,0.0),5.0)*(swing+.08*flutter);
}
void fragment() {
	float side=abs(UV.x-.5)*2.;
	if (sprays) {
		// Which drawn spray: the leaf's random value picks a column and one of the three leafy rows.
		float pick=fract(UV2.x*7.13+UV2.y*3.1);
		float col=floor(pick*4.0);
		float row=floor(fract(pick*5.37)*3.0);
		vec2 tile=vec2((col+clamp(UV.x,0.0,1.0))*0.25,(row+1.0-clamp(UV.y,0.0,1.0))*0.25);
		vec4 spray=texture(leaf_atlas,tile);
		ALBEDO=COLOR.rgb*spray.rgb*1.3*mix(vec3(.8,.86,.74),vec3(1.04,1.05,.88),UV.y);
		ALPHA=spray.a;
		ALPHA_SCISSOR_THRESHOLD=0.5;
	} else {
		float detail=1.-smoothstep(.016,.1,fwidth(UV.y));
		float rib=1.-smoothstep(.01,.08,side);
		float veins=pow(max(0.,cos((UV.y-side*.18)*54.)),12.);
		ALBEDO=COLOR.rgb*mix(vec3(.75,.82,.69),vec3(1.03,1.05,.86),UV.y)*(1.+detail*(.20*rib+.09*veins));
	}
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2));  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	BACKLIGHT = COLOR.rgb*vec3(0.35,0.42,0.18);  // v9: light through the leaves
	ROUGHNESS=.83;
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
}
