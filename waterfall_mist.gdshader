shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
void vertex() {
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float drift=sin(p.x*6.+TIME*.66)+.48*sin(p.x*13.-TIME*.81);
	float cloud=exp(-3.9*p.x*p.x-5.*pow(p.y+.12*drift,2.));
	ALBEDO=vec3(.72,.82,.82);
	ALPHA=.13*cloud*smoothstep(1.,.64,length(p));
}
