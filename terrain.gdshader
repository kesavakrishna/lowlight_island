shader_type spatial;
render_mode diffuse_burley, specular_disabled;
#include "res://world/clouds.gdshaderinc"  // world v7: moving cloud shadows

#include "res://water_common.gdshaderinc"
#include "res://world/detail.gdshaderinc"  // world update: photo limestone on steep ground only
#include "res://world/palette.gdshaderinc"  // world v7: one grass palette with the blades

uniform vec2 island_axis;
uniform vec4 basins[8];
global uniform sampler2D grass_mask : filter_linear, repeat_disable;  // world/grass.gd
global uniform vec4 grass_rect;
global uniform sampler2D grass_height : filter_linear, repeat_disable;  // world v7: the 2 m height map (world/grass.gd), for baked hollow shading

varying vec3 ground;
varying float ground_up;
varying vec3 ground_n;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7))) * 43758.5453);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	ground=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	ground_up=NORMAL.y;
	ground_n=NORMAL;  // terrain tiles are never rotated
}
void fragment() {
	vec2 p=ground.xz;
	float broad=noise2(p*0.24)*0.7+noise2(p*0.89)*0.3;
	float grain=noise2(p*12.0)*0.6+noise2(p*34.0)*0.4;
	float water_distance=99.0;
	for(int i=0;i<8;i++){water_distance=min(water_distance,length((p-basins[i].xy)/basins[i].zw));}
	float wet=1.0-smoothstep(0.9,1.06,water_distance+(broad-0.5)*0.21);
	// Ground colours of the earlier build (owner prefers them), with patchy dry and lush grass.
	vec3 green=mix(meadow_color(p,0.35+COLOR.r*0.5),mix(vec3(0.18,0.25,0.17),vec3(0.32,0.38,0.24),broad),0.35);  // world v7: toward the shared palette
	green=mix(green,green*vec3(1.14,1.06,0.78),0.35*smoothstep(0.45,0.8,noise2(p*0.7+3.0)));
	green*=0.9+0.2*noise2(p*2.6);
	float bare=smoothstep(0.57,0.78,noise2(p*0.19+11.0))*0.62;
	vec3 land=mix(green,vec3(0.33,0.27,0.19),bare);
	vec2 local=vec2(dot(p,island_axis),dot(p,vec2(-island_axis.y,island_axis.x)));
	float canopy=min(length((local-vec2(3,18))/vec2(26,18)),length((local-vec2(18,-25))/vec2(26,18)));
	float litter=max(COLOR.r,1.0-smoothstep(0.53,1.2,canopy))*(0.65+0.28*broad);
	land=mix(land,mix(vec3(0.16,0.18,0.12),vec3(0.23,0.21,0.14),broad),litter);
	float slope=1.0-clamp(ground_up,0.0,1.0);
	// Bare rock only on steep faces (about 50 degrees and up); gentler hillsides stay green.
	float cliff=smoothstep(0.32,0.55,slope+(broad-0.53)*0.1);
	vec2 rock_bands=vec2(p.x*0.21+p.y*0.15,ground.y*1.38+broad*2.1);
	float layers=noise2(rock_bands)*0.7+noise2(rock_bands*2.76)*0.3;
	float fissure=pow(1.0-abs(2.0*noise2(p*0.42+ground.y*0.085)-1.0),19.0);
	// Warm limestone, matching world/limestone.gdshader.
	// Speed-pass fix: cooler grey limestone, so true cliffs read as rock, not tan dirt.
	vec3 stone=mix(vec3(0.33,0.33,0.31),vec3(0.6,0.59,0.54),layers);
	stone *= 1.0-0.3*fissure;
	// World update: the CC0 photo limestone gives steep ground its grain and cracks (owner liked it).
	vec3 cliff_w=vec3(0.0);
	if(cliff>0.001){
		cliff_w=tri_weights(normalize(ground_n));
		stone*=vec3(luma(tri_color(tex_cliff,ground,cliff_w,7.0)))*2.4;
	}
	float moss=smoothstep(0.4,0.66,noise2(p*0.42)+0.25*smoothstep(0.55,0.8,ground_up))*smoothstep(0.3,0.84,ground_up);  // mossy ledges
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
	cobble*=vec3(0.58,0.62,0.52);  // world update: darker, mossier pebbles (a pale bed read white through clear water)
	// A narrow band at the waterline, breaking up into moss and gravel patches further out.
	float bank=max(wet,smoothstep(0.72,0.93,COLOR.g+(broad-0.5)*0.25));
	float deposit=smoothstep(.26,.72,noise2(p*.32+4.)*.65+noise2(p*.91)*.35);
	vec3 damp=mix(vec3(.16,.15,.115),vec3(.29,.27,.19),broad*.62+grain*.38);
	land=mix(land,mix(damp,cobble,.13+.51*deposit),bank);
	// World update: the bed under lakes and marshes is dark mud, so moonlight through the clear water
	// doesn't light it up in pale patches.
	float bed=1.0-smoothstep(0.55,0.95,water_distance+(broad-0.5)*0.21);
	land=mix(land,mix(vec3(.07,.075,.05),vec3(.12,.13,.08),broad),bed);
	// Speed-pass fix: the plunge pools under waterfalls (COLOR.a below 1) have a pale limestone bed, so their
	// clear water reads turquoise.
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
	// World update (world/grass.gd maps): under the grass the ground is a dark green sward, so grass beyond
	// the blades' reach still reads as grass; under the forest herbs a darker floor; the worn trails are bare
	// earth with leaf litter.
	vec4 sward_mask=texture(grass_mask,(p-grass_rect.xy)/grass_rect.zw);
	float far=smoothstep(12.0,60.0,length(VERTEX));
	vec3 sward=meadow_color(p,COLOR.r*0.8)*(0.86+0.28*grain);  // world v7: the shared palette (world/palette.gdshaderinc)
	land=mix(land,sward,sward_mask.r*mix(0.6,0.92,far)*(1.0-cliff));
	land=mix(land,mix(sward*0.62,vec3(0.13,0.11,0.07),0.35),sward_mask.b*0.75*(1.0-cliff));
	if(sward_mask.a>0.01){
		vec3 earth=flat_color(tex_ground,p,2.2)*vec3(0.95,0.88,0.78);
		land=mix(land,earth,sward_mask.a*(1.0-cliff));
	}
	float relief=(layers*0.78-fissure*0.13)*cliff;
	vec3 dx=dFdx(VERTEX);
	vec3 dy=dFdy(VERTEX);
	float area=dot(dx,cross(dy,NORMAL));
	vec3 shading=cross(dy,NORMAL)*dFdx(relief)+cross(NORMAL,dx)*dFdy(relief);
	NORMAL=normalize(NORMAL-clamp(shading*(0.064*sign(area)/max(abs(area),0.0001)),vec3(-0.24),vec3(0.24)));
	if(cliff>0.001){
		float near=1.0-smoothstep(30.0,90.0,length(VERTEX));
		NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(tri_nudge(tex_cliff_n,ground,normalize(ground_n),cliff_w,7.0),0.0)).xyz*1.2*cliff*near);
	}
	// Water update: white sand round the lagoon; under the water a pale sand bed with reef rubble, and
	// caustics dancing over everything submerged (water_common.gdshaderinc).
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
	// World v7: hill shading for the distance (sun shadows stop at about 80 m on Medium): hollows and valley
	// floors darken against the mean height 14 m around, ridges brighten a little; stronger the farther off.
	vec2 huv=(p-grass_rect.xy)/grass_rect.zw;
	float h_here=texture(grass_height,huv).r;
	vec2 hstep=vec2(14.0)/grass_rect.zw;
	float h_mean=(texture(grass_height,huv+vec2(hstep.x,0.0)).r+texture(grass_height,huv-vec2(hstep.x,0.0)).r+texture(grass_height,huv+vec2(0.0,hstep.y)).r+texture(grass_height,huv-vec2(0.0,hstep.y)).r)*0.25;
	float hollow=smoothstep(0.0,5.0,h_mean-h_here)-0.5*smoothstep(0.0,6.0,h_here-h_mean);
	float far_ao=mix(0.45,1.0,smoothstep(40.0,260.0,length(VERTEX)));
	land*=1.0-0.24*hollow*far_ao*(1.0-smoothstep(0.0,0.3,under));
	ALBEDO=land*(0.91+grain*0.18);
	ALBEDO *= cloud_shade((INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz);  // world v7: cloud shadows
	EMISSION=underwater_light(ground,ALBEDO);
	// World v7 (owner, round 4): Pandora night glow, kept stable: broad patches of luminous moss on the
	// forest floor (closure in COLOR.r), on gentle ground, teal with violet drifts. No specks, no bloom.
	// Speed-pass fix: only on the mossy stream banks inside the forest (COLOR.g = near fresh water), in
	// patches; open floor and trails no longer glow (they showed as a stripe where the grass is thin).
	float moss_patch=smoothstep(0.5,0.7,noise2(p*0.11+37.0)*0.7+noise2(p*0.43+5.0)*0.3)*smoothstep(0.45,0.8,COLOR.r)*smoothstep(0.55,0.9,COLOR.g)*(1.0-cliff)*(1.0-smoothstep(0.0,0.3,under));
	vec3 moss_glow=mix(vec3(0.05,0.55,0.5),vec3(0.38,0.12,0.6),smoothstep(0.55,0.75,noise2(p*0.05+71.0)));
	EMISSION+=moss_glow*moss_patch*night_amount*0.45;
	ROUGHNESS=0.92;
}

