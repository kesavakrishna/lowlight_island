shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://world/clouds.gdshaderinc"  // world v7: moving cloud shadows
// Every tree's and plant's foliage. World update: each modelled leaf shows one whole CC0 photo leaf
// (ambientCG LeafSet022 broad / LeafSet013 slim, world/textures/leaves_*.png) cut out to its real outline,
// tinted by the model's own colours so species keep their greens, teals and purples. Leaf coordinates come
// from world/bake_leaves.gd: UV runs across the blade (x) and from stalk to tip (y); UV2 is (a random
// number for the leaf, its width over its length), which picks the leaf photo and the slim or broad set.
uniform float breeze = 0.035;
uniform sampler2D leaves_broad : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaves_slim : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaves_spray : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 broad_rects[6];
uniform vec4 slim_rects[6];

void vertex() {
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float swing=sin(TIME*.78+p.x*.13+p.z*.09);
	float flutter=sin(TIME*2.4+p.z*1.46+p.y*1.13);
	// Gentle flutter: a faster one made fine leaves and needles twinkle at night.
	VERTEX.xz+=vec2(.85,.32)*breeze*min(max(VERTEX.y,0.0),5.0)*(swing+.08*flutter);
}

void fragment() {
	bool slim=UV2.y<0.2;
	int pick=int(floor(fract(UV2.x)*5.999));
	vec4 r=slim?slim_rects[pick]:broad_rects[pick];
	vec2 at=r.xy+vec2(UV.x,1.0-UV.y)*r.zw;  // the photos stand stalk-down
	vec4 photo;
	if(UV2.y>2.5){
		// A crown card (world/make_flora.gd): a whole leafy spray, one of four in a 2 x 2 atlas.
		int cell=int(floor(fract(UV2.x)*3.999));
		photo=texture(leaves_spray,vec2(float(cell%2),float(cell/2))*0.5+vec2(UV.x,1.0-UV.y)*0.5);
	}else{
		photo=slim?texture(leaves_slim,at):texture(leaves_broad,at);
	}
	ALPHA=photo.a;
	ALPHA_SCISSOR_THRESHOLD=0.45;
	// The model's colour leads (species tint), the photo adds veins, sheen and natural variation.
	float detail=clamp(dot(photo.rgb,vec3(0.299,0.587,0.114))/0.32,0.45,1.7);
	vec3 hue=mix(vec3(1.0),photo.rgb/max(dot(photo.rgb,vec3(0.333)),0.02),0.25);
	ALBEDO=COLOR.rgb*detail*hue*mix(0.85,1.15,fract(UV2.x*7.13));
	ALBEDO *= cloud_shade((INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz);  // world v7: cloud shadows
	ROUGHNESS=.62;
	SPECULAR=.32;
	// Sunlit leaves glow yellow-green when the light comes through them.
	BACKLIGHT=COLOR.rgb*vec3(.75,.95,.45)*.85;
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
}
