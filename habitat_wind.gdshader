shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform float breeze = 0.035;
void vertex() {
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float swing=sin(TIME*.78+p.x*.13+p.z*.09);
	float flutter=sin(TIME*2.4+p.z*1.46+p.y*1.13);
	// Gentle flutter: a faster one made fine leaves and needles twinkle at night.
	VERTEX.xz+=vec2(.85,.32)*breeze*min(max(VERTEX.y,0.0),5.0)*(swing+.08*flutter);
}
void fragment() {
		float side=abs(UV.x-.5)*2.;
	float detail=1.-smoothstep(.016,.1,fwidth(UV.y));
	float rib=1.-smoothstep(.01,.08,side);
	float veins=pow(max(0.,cos((UV.y-side*.18)*54.)),12.);
	ALBEDO=COLOR.rgb*mix(vec3(.75,.82,.69),vec3(1.03,1.05,.86),UV.y)*(1.+detail*(.20*rib+.09*veins));
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2));  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	ROUGHNESS=.83;
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
}

