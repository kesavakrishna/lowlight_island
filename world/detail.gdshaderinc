// World update: CC0 photo textures from Poly Haven (world/textures, declared in project.godot
// [shader_globals]) shared by the terrain, rock, bark and log shaders.
global uniform sampler2D tex_ground : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_ground_n : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_grass_n : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_moss : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_moss_n : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_cliff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_cliff_n : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_rock_n : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_bark : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_bark_n : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_pebbles : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_pebbles_n : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_sand : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform sampler2D tex_sand_n : repeat_enable, filter_linear_mipmap_anisotropic;

// A texture laid flat on the ground at two scales, so its repeat doesn't show from a distance.
vec3 flat_color(sampler2D t, vec2 p, float scale) {
	vec3 near = texture(t, p/scale).rgb;
	vec3 far = texture(t, p/(scale*3.7)+vec2(0.31, 0.57)).rgb;
	return mix(near, far, 0.38);
}
// Its normal map as a world-space nudge to an upward-facing normal (x and z).
vec3 flat_nudge(sampler2D t, vec2 p, float scale) {
	vec2 a = texture(t, p/scale).rg*2.0-1.0;
	vec2 b = texture(t, p/(scale*3.7)+vec2(0.31, 0.57)).rg*2.0-1.0;
	vec2 n = a*0.62+b*0.38;
	return vec3(n.x, 0.0, -n.y);
}
// Triplanar projection for steep and rounded surfaces (cliffs, boulders, logs).
vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w/(w.x+w.y+w.z+0.0001);
}
vec3 tri_color(sampler2D t, vec3 p, vec3 w, float scale) {
	return texture(t, p.zy/scale).rgb*w.x+texture(t, p.xz/scale).rgb*w.y+texture(t, p.xy/scale).rgb*w.z;
}
vec3 tri_nudge(sampler2D t, vec3 p, vec3 n, vec3 w, float scale) {
	vec2 nx = texture(t, p.zy/scale).rg*2.0-1.0;
	vec2 ny = texture(t, p.xz/scale).rg*2.0-1.0;
	vec2 nz = texture(t, p.xy/scale).rg*2.0-1.0;
	return vec3(0.0, nx.y, nx.x*sign(n.x))*w.x+vec3(ny.x, 0.0, -ny.y)*w.y+vec3(nz.x*sign(n.z), nz.y, 0.0)*w.z;
}
float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}
