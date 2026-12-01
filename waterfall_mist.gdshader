shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
global uniform float night_amount;
void vertex() {
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float drift=sin(p.x*6.+TIME*.66)+.48*sin(p.x*13.-TIME*.81);
	float cloud=exp(-3.1*p.x*p.x-4.*pow(p.y+.12*drift,2.));
	// v8: billowing spray rather than one faint smudge, dimmed at night with everything else.
	float billow=.6+.4*sin(p.x*9.+TIME*1.3+sin(p.y*7.-TIME*.9))*sin(p.y*11.+TIME*.7);
	ALBEDO=vec3(.74,.84,.85)*mix(1.,.16,night_amount);
	ALPHA=.34*cloud*billow*smoothstep(1.,.5,length(p));
}
