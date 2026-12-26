shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
global uniform float night_amount;
// v9 (owner: the fall looked ugly): soft spray, never a solid slab. It thins where it meets rock or water
// (depth fade, so no hard edge where the card cuts the scene) and is fainter than before.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
void vertex() {
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float drift=sin(p.x*6.+TIME*.66)+.48*sin(p.x*13.-TIME*.81);
	float cloud=exp(-3.1*p.x*p.x-4.*pow(p.y+.12*drift,2.));
	// v8: billowing spray rather than one faint smudge, dimmed at night with everything else.
	float billow=.6+.4*sin(p.x*9.+TIME*1.3+sin(p.y*7.-TIME*.9))*sin(p.y*11.+TIME*.7);
	vec4 far=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(scene_depth,SCREEN_UV).r,1.);
	float behind=-far.z/far.w-(-VERTEX.z);
	float soft=smoothstep(0.,2.5,behind);
	ALBEDO=vec3(.78,.86,.87)*mix(1.,.16,night_amount);
	float away=smoothstep(42.,70.,length(VERTEX));  // nearer than that there is real mist (world/falls.gd)
	ALPHA=.26*cloud*billow*soft*away*(1.-smoothstep(.45,1.,length(p)));
}
