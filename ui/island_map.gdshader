shader_type canvas_item;
// The island as an old chart: the generator's own grid, drawn in ink on worn paper (ui/island_map.gd).

uniform sampler2D paper : source_color, filter_linear;
uniform sampler2D heights : filter_linear;    // metres
uniform sampler2D coast : filter_linear;      // metres to the shore, + inland
uniform sampler2D regions : filter_nearest;   // worldgen's region and water_kind of every grid point
uniform sampler2D waters : filter_nearest;
uniform vec4 view = vec4(0.2, 0.2, 0.6, 0.6); // the part of the grid on the paper: corner, size
uniform float margin = 0.055;

const vec3 INK = vec3(0.10, 0.085, 0.10);
const vec3 BROWN = vec3(0.27, 0.16, 0.09);
const vec3 WATER = vec3(0.10, 0.17, 0.20);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)))*43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i), hash(i+vec2(1.0, 0.0)), f.x), mix(hash(i+vec2(0.0, 1.0)), hash(i+vec2(1.0, 1.0)), f.x), f.y);
}

// How many of the four grid points around here are of this kind, blended so that its edge is smooth.
float share(sampler2D grid, vec2 at, float kind) {
	vec2 size = vec2(textureSize(grid, 0));
	vec2 p = at*size-0.5, i = floor(p), f = fract(p);
	vec4 is = vec4(0.0);
	for (int k = 0; k < 4; k++) {
		float found = texture(grid, (i+vec2(float(k%2), float(k/2))+0.5)/size).r*255.0;
		is[k] = step(abs(found-kind), 0.5);
	}
	return mix(mix(is.x, is.y, f.x), mix(is.z, is.w, f.x), f.y);
}

// A pen line where `value` is zero, about `wide` pixels across.
float pen(float value, float wide) {
	return 1.0-smoothstep(wide*0.5, wide*0.5+1.0, abs(value)/max(fwidth(value), 0.00001));
}

// A little tree in every cell of a jittered grid: a stem and a round top.
float trees(vec2 p, float density) {
	vec2 cell = floor(p);
	vec2 at = fract(p)-0.5-(vec2(hash(cell), hash(cell+7.3))-0.5)*0.55;
	float there = step(hash(cell+3.1), density);
	float top = 1.0-smoothstep(0.02, 0.075, abs(length(at+vec2(0.0, 0.10))-0.17));
	float stem = (1.0-smoothstep(0.015, 0.06, abs(at.x)))*step(0.04, at.y)*step(at.y, 0.32);
	return there*max(top, stem);
}

void fragment() {
	vec4 sheet = texture(paper, UV);
	vec2 on = (UV-margin)/(1.0-2.0*margin);
	vec2 px = UV/TEXTURE_PIXEL_SIZE;                       // the chart rect is drawn from a texture its own size
	vec2 shake = (vec2(noise(px*0.035), noise(px*0.035+40.0))-0.5)*0.0035;   // no hand is this steady
	vec2 at = view.xy+(on+shake)*view.zw;
	float height = texture(heights, at).r;
	float shore = texture(coast, at).r;
	float inland = smoothstep(-2.0, 2.0, shore);
	float worn = 0.62+0.38*smoothstep(0.25, 0.6, noise(px*0.02+9.0));        // the ink has faded in places

	vec3 colour = sheet.rgb;
	// The sea: a faint wash, and lines that follow the shore and fade as they leave it.
	colour = mix(colour, colour*vec3(0.76, 0.83, 0.84), (1.0-inland)*0.75);
	for (int i = 0; i < 4; i++) {
		float away = 9.0+float(i)*float(i)*5.0+float(i)*11.0;
		colour = mix(colour, WATER, pen(-shore-away, 0.8)*(0.62-0.13*float(i))*worn);
	}
	// High ground: contour lines every 12 m, and hatching on the side away from the light.
	float level = height/12.0;
	float contour = 1.0-smoothstep(0.4, 1.3, abs(fract(level-0.5)-0.5)/max(fwidth(level), 0.00001));
	colour = mix(colour, BROWN, contour*step(3.0, height)*inland*0.42*worn);
	vec2 near = vec2(1.5, 0.0)/vec2(textureSize(heights, 0));
	vec2 slope = vec2(texture(heights, at+near.xy).r-texture(heights, at-near.xy).r, texture(heights, at+near.yx).r-texture(heights, at-near.yx).r)/12.0;
	float shade = clamp(-dot(slope, vec2(0.707)), 0.0, 1.0);
	float hatch = smoothstep(0.15, 0.75, sin((px.x*0.8+px.y)*1.15+noise(px*0.05)*2.0)*0.5+0.5);
	colour = mix(colour, INK, smoothstep(0.28, 0.9, shade)*hatch*inland*0.5*worn);
	colour *= 1.0-shade*0.16*inland;
	// Forest and marsh.
	float fresh = max(share(waters, at, 1.0), share(waters, at, 3.0));
	float marsh = max(share(waters, at, 2.0), share(regions, at, 2.0));
	float dry = inland*(1.0-smoothstep(0.2, 0.5, fresh));
	colour = mix(colour, INK, trees(px/11.0, 0.62*smoothstep(0.35, 0.75, share(regions, at, 1.0)))*dry*0.55*worn);
	vec2 reed = px/vec2(15.0, 7.0);
	float dash = step(hash(floor(reed)), 0.5)*(1.0-smoothstep(0.05, 0.16, abs(fract(reed.y)-0.5)))*step(abs(fract(reed.x)-0.5), 0.33);
	colour = mix(colour, WATER, dash*smoothstep(0.4, 0.7, marsh)*dry*0.6*worn);
	// Rivers and lakes.
	colour = mix(colour, mix(colour*vec3(0.62, 0.71, 0.74), WATER, 0.25), smoothstep(0.35, 0.6, fresh)*inland*0.85);
	colour = mix(colour, WATER, pen(fresh-0.45, 1.0)*inland*0.75*worn);
	// The shore itself.
	colour = mix(colour, INK, pen(shore, 1.9)*0.92*worn);

	// Only on the paper, and lit like something you hold up to a small light.
	vec2 edge = smoothstep(vec2(-0.01), vec2(0.02), on)*smoothstep(vec2(-0.01), vec2(0.02), 1.0-on);
	colour = mix(sheet.rgb, colour, edge.x*edge.y);
	colour *= mix(0.98, 0.52, smoothstep(0.22, 0.78, distance(UV, vec2(0.5, 0.46))));
	COLOR = vec4(colour, sheet.a*COLOR.a);
}
