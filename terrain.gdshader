shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// v8: the earlier build's ground (694412c, the look the owner wants back), plus only what the water needs.
#include "res://water_common.gdshaderinc"
#include "res://world/nature.gdshaderinc"  // cohesion pass: the shared palette

uniform vec2 island_axis;
uniform vec4 basins[8];
uniform sampler2D trail_map : hint_default_black, filter_linear, repeat_disable;  // world/trails.gd, 1 m per pixel
uniform sampler2D shade_map : hint_default_black, filter_linear, repeat_disable;  // island.paint_ground_shade, 2 m per pixel
uniform sampler2D fresh_map : hint_default_black, filter_linear, repeat_disable;  // island.paint_fresh_levels: fresh-water level, 4 m grid
uniform vec4 fresh_rect = vec4(-1280.0, -1280.0, 2560.0, 2560.0);
uniform sampler2D glow_map : hint_default_black, filter_linear, repeat_disable;  // world/night_glow.gd: glow pools under the glowing plants, 1 m per pixel
uniform sampler2D brook_map : hint_default_black, filter_linear, repeat_disable;  // world/forest_features.gd: small streams and puddles, 1 m per pixel
global uniform float night_glow;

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
	// Cohesion pass (owner: ground detail calm, not busy): the fine detail (grain, pebbles, fallen leaves,
	// trail stones) is full up close and eases to its own average beyond ~30 m, so far ground keeps its
	// colour but no longer shimmers as you move; up close it is a little softer than before.
	float near=1.0-smoothstep(24.0,42.0,length(VERTEX));
	grain=mix(0.5,grain,near);
	float water_distance=99.0;
	for(int i=0;i<8;i++){water_distance=min(water_distance,length((p-basins[i].xy)/basins[i].zw));}
	float wet=1.0-smoothstep(0.9,1.06,water_distance+(broad-0.5)*0.21);
	// Ground colours of the earlier build (owner prefers them), with patchy dry and lush grass.
	// Verdant pass (owner, 4 Dec 2026: lush, matching the new plants): a warmer, livelier green, from deep meadow
	// to sunlit grass in broad soft drifts.
	vec3 green=mix(vec3(0.17,0.27,0.12),vec3(0.33,0.43,0.19),broad);
	green=mix(green,green*vec3(1.14,1.06,0.78),0.35*smoothstep(0.45,0.8,noise2(p*0.7+3.0)));
	green*=0.94+0.12*mix(0.5,noise2(p*2.6),near);
	// v8: two warped octaves; a single octave of this value noise blends almost linearly inside each cell,
	// so its threshold drew straight, diamond-shaped patch outlines.
	vec2 bare_p=p*0.19+11.0+vec2(noise2(p*0.07+5.0),noise2(p*0.07+9.0))*1.6;
	float bare=smoothstep(0.58,0.9,noise2(bare_p)*0.7+noise2(bare_p*2.3+7.0)*0.3)*0.28;  // Verdant pass: fewer, fainter dry patches (were 0.5-0.85, 0.52)
	vec3 land=mix(green,vec3(0.34,0.33,0.2),bare);  // sun-dried olive turf rather than orange earth
	vec2 local=vec2(dot(p,island_axis),dot(p,vec2(-island_axis.y,island_axis.x)));
	float canopy=min(length((local-vec2(3,18))/vec2(26,18)),length((local-vec2(18,-25))/vec2(26,18)));
	// v8: the forest floor and the banks come from per-vertex values that blend in straight lines across each
	// 2 m triangle; broad ramps cut by noise here give organic edges instead of polygons.
	float edge_noise=(broad-0.5)*0.55+(noise2(p*0.6+23.0)-0.5)*0.35+(noise2(p*1.7+19.0)-0.5)*0.22;
	// v9: how far this point stands above the nearest fresh water (large where there is none).
	vec2 fresh_texel=vec2(textureSize(fresh_map,0));
	float fresh_level=texture(fresh_map,(p-fresh_rect.xy)/fresh_rect.zw+0.5/fresh_texel).r;
	float above=fresh_level>-50.0?ground.y-fresh_level:99.0;
	float litter=max(smoothstep(0.3,0.7,COLOR.r+edge_noise),1.0-smoothstep(0.53,1.2,canopy))*(0.65+0.28*broad);
	// v9 (owner: lush forest floor): mostly moss, with patches of leaf litter.
	vec3 litter_colour=mix(vec3(0.15,0.25,0.09),vec3(0.24,0.33,0.12),noise2(p*0.45+51.0));
	litter_colour=mix(litter_colour,mix(vec3(0.27,0.24,0.14),vec3(0.34,0.28,0.17),broad),smoothstep(0.55,0.75,noise2(p*0.21+37.0)));
	land=mix(land,litter_colour,litter);
	float slope=1.0-clamp(ground_up,0.0,1.0);
	// Rock shows where it is too steep to hold soil (about 48 degrees and up, where world/karst.gd stands its
	// limestone walls), with ragged bare patches breaking through the turf a little below that.
	float rough=noise2(p*0.31+41.0)*0.65+noise2(p*1.13+7.0)*0.35;
	float cliff=smoothstep(0.30,0.40,slope+(rough-0.5)*0.12);
	cliff=max(cliff,smoothstep(0.17,0.30,slope)*smoothstep(0.56,0.66,rough));
	// The same pale limestone as the rocks (world/limestone.gdshader): broad mottling and faint beds by height.
	float level=ground.y+(noise2(p*0.05)-0.5)*2.4;
	float along=dot(p,vec2(0.86,0.51));  // a sideways coordinate, so patterns on steep ground are not stretched
	float layers=noise2(vec2(level*0.55,noise2(p*0.09)*1.6))*0.55+noise2(vec2(along*0.55,level*0.9))*0.45;
	vec3 stone=mix(vec3(0.31,0.31,0.28),vec3(0.45,0.44,0.37),smoothstep(0.28,0.5,layers));  // v9: matches the darker limestone
	stone=mix(stone,vec3(0.56,0.53,0.45),smoothstep(0.52,0.72,layers));
	stone=mix(stone,vec3(0.55,0.45,0.31),smoothstep(0.6,0.8,noise2(p*0.17+31.0))*0.5);
	stone*=0.92+0.16*mix(0.5,noise2(vec2(along*2.6,ground.y*3.1)),near);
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
	float pebble=mix(0.3,1.0-smoothstep(0.3,0.68,d1),near);
	tone=mix(0.5,tone,near);
	vec3 gravel=mix(vec3(0.23,0.21,0.17),vec3(0.34,0.31,0.25),grain);
	vec3 cobble=mix(gravel,mix(vec3(0.37,0.345,0.29),vec3(0.48,0.45,0.38),tone),pebble*0.65);
	// A narrow band at the waterline, breaking up into moss and gravel patches further out.
	float bank=max(wet,smoothstep(0.72,0.9,COLOR.g+edge_noise*0.7));
	bank*=1.0-smoothstep(0.35,1.1,above+edge_noise*0.8);  // v9: gravel at the water's edge, soil and turf higher up the bank
	float deposit=smoothstep(.26,.72,noise2(p*.32+4.)*.65+noise2(p*.91)*.35);
	vec3 damp=mix(vec3(.16,.15,.115),vec3(.29,.27,.19),broad*.62+grain*.38);
	land=mix(land,mix(damp,cobble,.13+.51*deposit),bank*(1.0-cliff));  // v8: cliffs stay rock down to the water
	// v8: lush marsh between the pools (owner): dark wet mud and deep moss instead of cobbles.
	float marsh=smoothstep(0.3,0.62,UV.x+edge_noise*0.45)*(1.0-cliff);
	float tussock=noise2(p*0.55+71.0)*0.62+noise2(p*1.9+13.0)*0.38;
	// v9 (owner: the swamp's black-and-green ground was ugly): olive-brown mud and soft moss mounds, never
	// near black (0.135 became almost black once converted to linear light).
	vec3 mud=mix(vec3(0.215,0.200,0.135),vec3(0.315,0.290,0.190),noise2(p*0.9+29.0)*0.7+grain*0.3);
	vec3 mossy=mix(vec3(0.250,0.315,0.140),vec3(0.400,0.455,0.215),noise2(p*1.3+47.0)*0.65+grain*0.35);
	vec3 swamp=mix(mud,mossy,smoothstep(0.30,0.52,tussock));
	swamp=mix(swamp,mud*0.86,smoothstep(0.86,1.02,COLOR.g+(0.5-tussock)*0.55)*0.6);  // wet mud in patches by the water
	land=mix(land,swamp,marsh*0.96);
	// v8: worn trails: trodden earth with ragged edges and a few stones, subtle in the grass.
	float tread=texture(trail_map,(p+vec2(1024.0))/2048.0).r;
	float worn=smoothstep(0.22,0.72,tread+(noise2(p*1.6+61.0)-0.5)*0.55+(noise2(p*5.0)-0.5)*0.25)*(1.0-cliff);
	vec3 earth=mix(vec3(0.27,0.215,0.135),vec3(0.41,0.335,0.215),noise2(p*0.8+3.0)*0.6+grain*0.4);
	earth=mix(earth,vec3(0.46,0.42,0.34),smoothstep(0.76,0.86,noise2(p*7.0+9.0))*0.3*near);
	earth*=1.0-litter*0.22;
	land=mix(land,earth,worn*0.55);  // Verdant pass (owner: fewer trails): fainter, the grass half over them
	// v9: the small forest streams' beds: dark wet earth with pebbles, and a damp margin round them and
	// round the puddles.
	float brook=texture(brook_map,(p+vec2(1024.0))/2048.0).r;
	vec3 brook_bed=mix(vec3(0.11,0.1,0.075),mix(vec3(0.24,0.22,0.18),vec3(0.36,0.33,0.27),tone),pebble*0.7);
	land=mix(land,land*vec3(0.62,0.66,0.56),smoothstep(0.05,0.35,brook));
	land=mix(land,brook_bed,smoothstep(0.45,0.8,brook));
	// Water update: the bed under lakes and marshes is dark mud (moonlight through clear water lit a pale bed
	// in patches), and plunge pools under waterfalls (COLOR.a below 1) have a pale bed so they read turquoise.
	float bed=1.0-smoothstep(0.55,0.95,water_distance+(broad-0.5)*0.21);
	land=mix(land,mix(mix(vec3(.07,.075,.05),vec3(.12,.13,.08),broad),mix(vec3(.15,.16,.09),vec3(.22,.22,.13),broad),marsh),bed);  // v9: a murky olive bed under the swamp's shallow water
	land=mix(land,mix(vec3(0.6,0.6,0.55),vec3(0.72,0.71,0.64),grain),(1.0-COLOR.a)*0.9*(1.0-smoothstep(0.06,0.2,slope))*(1.0-smoothstep(-0.2,0.3,above)));  // v8: the bed, not the gorge walls; v9: only under the pool
	// v9: damp ground just above the waterline: darker and a little greener, fading out over half a metre
	// with a ragged edge, so a shore reads as wet soil meeting the water rather than a pale rim.
	float damp_edge=smoothstep(-0.45,-0.05,above)*(1.0-smoothstep(0.06,0.6,above+edge_noise*0.35));
	land=mix(land,land*vec3(0.56,0.6,0.5),damp_edge*0.85*(1.0-cliff*0.6));
	land=mix(land,vec3(0.54,0.47,0.33),(1.0-smoothstep(-0.55,0.5,ground.y))*(1.0-wet)*COLOR.b);
	// Small fallen blades and fragments sit across the broader leaf-litter patches.
	vec2 tile=p*7.6;
	vec2 id=floor(tile);
	float turn=hash(id)*6.28318;
	vec2 q=fract(tile)-.5;
	q=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*q;
	float leaf=(1.-smoothstep(.55,.85,abs(q.x)*2.55+abs(q.y)*8.5))*step(.73,hash(id+7.))*litter*(1.0-worn*0.7);
	land=mix(land,mix(vec3(.22,.16,.09),vec3(.32,.27,.15),hash(id+13.)),leaf*.45*near);
	land=mix(land,vec3(.23,.23,.19),COLOR.g*.3*smoothstep(.59,.78,grain)*(1.0-marsh));
	float relief=(layers*0.4+noise2(vec2(along*1.7,ground.y*1.9))*0.35)*cliff;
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
		// Gloom: grey silt with black weed over most of it, and less of it seen the deeper it lies.
		vec3 silt=mix(vec3(0.27,0.27,0.22),vec3(0.34,0.33,0.27),grain)*mix(1.0,0.45,smoothstep(0.36,0.62,meadow+0.2*(broad-0.5)));
		sand=mix(sand,silt*exp(-under*0.07),gloom*smoothstep(0.1,1.2,under));
		land=mix(land,sand,smoothstep(0.0,0.5,under));
	}
	// v9: wet sand: the band the swash runs over is darker, with a ragged upper edge (the last wave's reach).
	float seaside=max(clamp(info.g*3.0,0.0,1.0),COLOR.b);
	if(seaside>0.01){
		float above_sea=ground.y-sea_level;
		float reach=0.55+0.35*broad+(noise2(p*0.35+17.0)-0.5)*0.3;
		float soaked=smoothstep(-0.35,-0.02,above_sea)*(1.0-smoothstep(reach*0.6,reach,above_sea));
		land=mix(land,land*vec3(0.72,0.69,0.62),soaked*seaside*(1.0-cliff*0.5));
	}
	// v8: contact shade round trunks, broken up a little so it never reads as a disc.
	float occlusion=texture(shade_map,(p+vec2(1024.0))/2048.0).r*(0.75+0.5*noise2(p*0.9+83.0));
	land=mix(land,mix(vec3(0.15,0.24,0.09),vec3(0.22,0.3,0.12),grain),clamp(occlusion,0.0,1.0)*0.3*(1.0-cliff)*(1.0-worn));  // v9: a moss skirt at the foot of trees and rocks
	land*=1.0-clamp(occlusion,0.0,1.0)*0.32;
	ALBEDO=land*(0.94+mix(grain,0.5,cliff)*0.12);
	ALBEDO = nature_linear(nature_palette(ALBEDO, 0.0));  // v8: colours authored for the Compatibility renderer; cohesion pass: the shared palette
	EMISSION=underwater_light(ground,ALBEDO);
	// v9 (owner): a soft pool of each glowing plant's light on the ground round its foot, night only.
	EMISSION+=texture(glow_map,(p+vec2(1024.0))/2048.0).rgb*night_glow*0.9*(1.0-cliff);
	ROUGHNESS=0.92;
}
