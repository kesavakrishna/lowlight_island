shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// v8: the earlier build's ground (694412c, the look the owner wants back), plus only what the water needs.
#include "res://water_common.gdshaderinc"

uniform vec2 island_axis;
uniform vec4 basins[8];

varying vec3 ground;
varying float ground_up;

// v8: a sine-free hash (sin() of large world coordinates lost precision far from the middle), and gradient
// noise with a quintic fade instead of value noise: value noise flattens into a plateau at every lattice point
// and blends almost linearly between them, so every pattern built on it showed square and diamond facets.
float hash(vec2 p) {
	vec3 p3=fract(vec3(p.xyx)*0.1031);
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
vec2 gradient(vec2 i) {
	float a=hash(i)*6.2831853;
	return vec2(cos(a),sin(a));
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	vec2 u=f*f*f*(f*(f*6.0-15.0)+10.0);
	float a=dot(gradient(i),f);
	float b=dot(gradient(i+vec2(1,0)),f-vec2(1,0));
	float c=dot(gradient(i+vec2(0,1)),f-vec2(0,1));
	float d=dot(gradient(i+vec2(1,1)),f-vec2(1,1));
	return clamp(0.5+mix(mix(a,b,u.x),mix(c,d,u.x),u.y),0.0,1.0);
}
void vertex() {
	ground=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	ground_up=NORMAL.y;
}
void fragment() {
	vec2 p=ground.xz;
	float broad=noise2(p*0.24)*0.7+noise2(p*0.89)*0.3;
	float grain=noise2(p*12.0)*0.6+noise2(p*34.0)*0.4;
	float water_distance=99.0;
	for(int i=0;i<8;i++){water_distance=min(water_distance,length((p-basins[i].xy)/basins[i].zw));}
	float wet=1.0-smoothstep(0.9,1.06,water_distance+(broad-0.5)*0.21);
	// Ground colours of the earlier build (owner prefers them), with patchy dry and lush grass.
	vec3 green=mix(vec3(0.18,0.25,0.17),vec3(0.32,0.38,0.24),broad);
	green=mix(green,green*vec3(1.14,1.06,0.78),0.35*smoothstep(0.45,0.8,noise2(p*0.7+3.0)));
	green*=0.9+0.2*noise2(p*2.6);
	// v8: two warped octaves; a single octave of this value noise blends almost linearly inside each cell,
	// so its threshold drew straight, diamond-shaped patch outlines.
	vec2 bare_p=p*0.19+11.0+vec2(noise2(p*0.07+5.0),noise2(p*0.07+9.0))*1.6;
	float bare=smoothstep(0.55,0.8,noise2(bare_p)*0.7+noise2(bare_p*2.3+7.0)*0.3)*0.62;
	vec3 land=mix(green,vec3(0.33,0.27,0.19),bare);
	vec2 local=vec2(dot(p,island_axis),dot(p,vec2(-island_axis.y,island_axis.x)));
	float canopy=min(length((local-vec2(3,18))/vec2(26,18)),length((local-vec2(18,-25))/vec2(26,18)));
	// v8: the forest floor and the banks come from per-vertex values that blend in straight lines across each
	// 2 m triangle; broad ramps cut by noise here give organic edges instead of polygons.
	float edge_noise=(broad-0.5)*0.55+(noise2(p*0.6+23.0)-0.5)*0.35+(noise2(p*1.7+19.0)-0.5)*0.22;
	float litter=max(smoothstep(0.3,0.7,COLOR.r+edge_noise),1.0-smoothstep(0.53,1.2,canopy))*(0.65+0.28*broad);
	land=mix(land,mix(vec3(0.16,0.18,0.12),vec3(0.23,0.21,0.14),broad),litter);
	float slope=1.0-clamp(ground_up,0.0,1.0);
	// Bare rock only on steep faces (about 50 degrees and up); gentler hillsides stay green.
	float cliff=smoothstep(0.32,0.55,slope+(broad-0.53)*0.1);
	vec2 rock_bands=vec2(p.x*0.21+p.y*0.15,ground.y*1.38+broad*2.1);
	float layers=noise2(rock_bands)*0.7+noise2(rock_bands*2.76)*0.3;
	float fissure=pow(1.0-abs(2.0*noise2(p*0.42+ground.y*0.085)-1.0),19.0);
	// Warm limestone, matching world/limestone.gdshader.
	vec3 stone=mix(vec3(0.42,0.37,0.29),vec3(0.66,0.6,0.48),layers);
	stone *= 1.0-0.3*fissure;
	float moss=smoothstep(0.45,0.68,noise2(p*0.42))*smoothstep(0.35,0.84,ground_up);
	land=mix(land,mix(stone,green*0.91,moss*0.65),cliff);
	// Stream beds, banks and shores are cobbles and gravel, not mud.
	vec2 cp=p*6.5+vec2(noise2(p*1.3),noise2(p*1.3+5.0))*1.4;
	vec2 ci=floor(cp);
	float d1=9.0;
	float tone=0.0;
	for(int x=-1;x<=1;x++){for(int y=-1;y<=1;y++){
		vec2 c=ci+vec2(float(x),float(y));
		float d=length(cp-c-vec2(hash(c),hash(c+3.1)));
		if(d<d1){d1=d;tone=hash(c+9.7);}
	}}
	float pebble=1.0-smoothstep(0.38,0.62,d1);
	vec3 gravel=mix(vec3(0.23,0.21,0.17),vec3(0.34,0.31,0.25),grain);
	vec3 cobble=mix(gravel,mix(vec3(0.38,0.35,0.29),vec3(0.55,0.51,0.43),tone),pebble*0.85);
	// A narrow band at the waterline, breaking up into moss and gravel patches further out.
	float bank=max(wet,smoothstep(0.72,0.9,COLOR.g+edge_noise*0.7));
	float deposit=smoothstep(.26,.72,noise2(p*.32+4.)*.65+noise2(p*.91)*.35);
	vec3 damp=mix(vec3(.16,.15,.115),vec3(.29,.27,.19),broad*.62+grain*.38);
	land=mix(land,mix(damp,cobble,.13+.51*deposit),bank);
	// Water update: the bed under lakes and marshes is dark mud (moonlight through clear water lit a pale bed
	// in patches), and plunge pools under waterfalls (COLOR.a below 1) have a pale bed so they read turquoise.
	float bed=1.0-smoothstep(0.55,0.95,water_distance+(broad-0.5)*0.21);
	land=mix(land,mix(vec3(.07,.075,.05),vec3(.12,.13,.08),broad),bed);
	land=mix(land,mix(vec3(0.6,0.6,0.55),vec3(0.72,0.71,0.64),grain),(1.0-COLOR.a)*0.9);
	land=mix(land,vec3(0.54,0.47,0.33),(1.0-smoothstep(-0.55,0.5,ground.y))*(1.0-wet)*COLOR.b);
	// Small fallen blades and fragments sit across the broader leaf-litter patches.
	vec2 tile=p*7.6;
	vec2 id=floor(tile);
	float turn=hash(id)*6.28318;
	vec2 q=fract(tile)-.5;
	q=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*q;
	float leaf=(1.-smoothstep(.55,.85,abs(q.x)*2.55+abs(q.y)*8.5))*step(.73,hash(id+7.))*litter;
	land=mix(land,mix(vec3(.18,.115,.066),vec3(.35,.285,.15),hash(id+13.)),leaf*.67);
	land=mix(land,vec3(.23,.23,.19),COLOR.g*.3*smoothstep(.59,.78,grain));
	float relief=(layers*0.78-fissure*0.13)*cliff;
	vec3 dx=dFdx(VERTEX);
	vec3 dy=dFdy(VERTEX);
	float area=dot(dx,cross(dy,NORMAL));
	vec3 shading=cross(dy,NORMAL)*dFdx(relief)+cross(NORMAL,dx)*dFdy(relief);
	NORMAL=normalize(NORMAL-clamp(shading*(0.064*sign(area)/max(abs(area),0.0001)),vec3(-0.24),vec3(0.24)));
	// Water update: white sand round the lagoon; under the water a pale sand bed with reef rubble and sea
	// grass, and caustics dancing over everything submerged (water_common.gdshaderinc).
	vec4 info=water_info(p);
	if(info.b>1.5){
		vec3 white=mix(vec3(0.78,0.73,0.6),vec3(0.86,0.81,0.68),grain);
		land=mix(land,white,clamp(info.b-2.0,0.0,1.0)*(1.0-smoothstep(0.6,2.2,ground.y))*(1.0-cliff));
	}
	float under=max(info.r+info.g*(sea_level-SEA_BASE)-ground.y,0.0);
	if(under>0.0&&info.g>0.5){
		vec3 sand=mix(vec3(0.62,0.6,0.5),vec3(0.74,0.71,0.6),grain);
		sand=mix(sand,vec3(0.3,0.29,0.25),info.a*smoothstep(0.35,0.7,broad)*0.85);
		vec2 turned=mat2(vec2(0.8,0.6),vec2(-0.6,0.8))*p;  // rotated so the meadows never line up with the world grid
		float meadow=noise2(turned*0.07+21.0)*0.65+noise2(turned*0.19+3.0)*0.35;
		sand=mix(sand,vec3(0.24,0.33,0.2),smoothstep(0.6,0.78,meadow)*0.6);
		land=mix(land,sand,smoothstep(0.0,0.5,under));
	}
	ALBEDO=land*(0.91+grain*0.18);
	ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2));  // v8: colours authored for the Compatibility renderer (see the v8 note where island.gd sets up the flora materials)
	EMISSION=underwater_light(ground,ALBEDO);
	ROUGHNESS=0.92;
}
