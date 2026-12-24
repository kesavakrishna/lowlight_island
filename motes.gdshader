shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
// Fireflies: warm points that drift slowly and pulse on and off. They fade out with distance, so
// far-off ones never speckle distant trees and hillsides.
uniform float intensity = 0.0;
varying float phase;
varying float fade;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	phase=dot(p,vec3(1.17,0.79,1.51));
	float t=TIME*(0.3+0.1*sin(phase))+phase;
	p+=vec3(0.9*sin(t)+0.3*cos(2.1*t),0.4*sin(t*1.41),0.8*cos(t*0.81));
	vec4 center=VIEW_MATRIX*vec4(p,1.0);
	// Slow blink: lit about half the time, easing on and off.
	float pulse=0.5+0.5*sin(TIME*(0.9+0.4*fract(phase*0.37))+phase*3.1);
	fade=smoothstep(0.35,0.8,pulse)*(1.0-smoothstep(18.0,35.0,-center.z))*smoothstep(0.7,2.5,-center.z);  // no glowing ball in your face
	center.xy+=VERTEX.xy;
	POSITION=PROJECTION_MATRIX*center;
}
void fragment(){
	float d=length(UV-0.5)*2.0;
	float core=exp(-18.0*d*d);
	float halo=exp(-4.5*d*d)*(1.0-smoothstep(0.72,1.0,d));
	ALBEDO=vec3(0.86,0.95,0.45);
	ALPHA=intensity*fade*(core+halo*0.4);
}
