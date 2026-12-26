// The painted ground: eight materials seen from above (ground_colour.webp, ground_relief.webp), all our own drawing.
// The ground (terrain.gdshader) and the rocks (world/limestone.gdshader) are laid from the same pieces, so they belong
// together. Colours are display colours, like the rest of the island's (world/nature.gdshaderinc).
global uniform float soaked;   // 0 on a dry day, 1 in a downpour (story/weather.gd)
uniform sampler2DArray ground_colour : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_relief : filter_linear_mipmap_anisotropic, repeat_enable;  // slope x and y, roughness, height
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;                    // four soft noises, 32 cells wide

const int GRASS = 0;
const int LITTER = 1;
const int MUD = 2;
const int EARTH = 3;
const int SAND = 4;
const int GRAVEL = 5;
const int ROCK = 6;
const int MOSS = 7;
const float WIDE[8] = { 2.6, 2.4, 3.0, 2.8, 3.2, 2.2, 3.4, 1.8 };   // metres across one piece

struct Piece {
	vec3 colour;
	vec2 slope;    // how the surface tilts along the two directions of the picture
	float rough;
	float high;    // 0 in the hollows, 1 on top
};

vec4 soft_noise(vec2 p) {
	return texture(ground_noise, p / 32.0);
}

// A piece of material at p (metres). Two copies of the picture, shifted differently from place to place, run into each
// other along ragged edges, so the eye never finds the repeat. `right` and `down`: how far p moves from one pixel to the
// next (dFdx and dFdy, which only work outside an if).
Piece ground_at(int what, vec2 p, vec2 right, vec2 down) {
	vec2 uv = p / WIDE[what];
	right /= WIDE[what];
	down /= WIDE[what];
	float place = texture(ground_noise, p * 0.004 + float(what) * 0.17).b * 14.0;
	float from = floor(place), way = place - from;
	vec2 shift_a = sin(vec2(3.0, 7.0) * from), shift_b = sin(vec2(3.0, 7.0) * (from + 1.0));
	float layer = float(what);
	vec4 colour = textureGrad(ground_colour, vec3(uv + shift_a, layer), right, down);
	vec4 relief = textureGrad(ground_relief, vec3(uv + shift_a, layer), right, down);
	if (way > 0.25) {
		vec4 colour_b = textureGrad(ground_colour, vec3(uv + shift_b, layer), right, down);
		vec4 relief_b = textureGrad(ground_relief, vec3(uv + shift_b, layer), right, down);
		float over = smoothstep(0.35, 0.65, way + 0.35 * (relief_b.a - relief.a));
		colour = mix(colour, colour_b, over);
		relief = mix(relief, relief_b, over);
	}
	Piece piece;
	vec2 tilt = (relief.xy - 0.5) * 2.0;
	piece.slope = -tilt / sqrt(max(1.0 - dot(tilt, tilt), 0.05));
	piece.colour = colour.rgb;
	piece.rough = relief.b;
	piece.high = relief.a;
	return piece;
}

// The same on a face that stands up: laid on from the two sides it looks toward most. The slope comes back in the world.
Piece ground_on(int what, vec3 at, vec3 normal, vec3 right, vec3 down, out vec3 slope) {
	vec3 facing = pow(abs(normal), vec3(5.0));
	facing /= facing.x + facing.y + facing.z;
	facing *= step(vec3(0.12), facing);
	Piece whole = Piece(vec3(0.0), vec2(0.0), 0.0, 0.0);
	slope = vec3(0.0);
	for (int side = 0; side < 3; side++) {
		float share = facing[side];
		if (share <= 0.0) {
			continue;
		}
		Piece piece;
		if (side == 0) {
			piece = ground_at(what, at.zy + 7.3, right.zy, down.zy);
			slope += share * vec3(0.0, piece.slope.y, piece.slope.x);
		} else if (side == 1) {
			piece = ground_at(what, at.xz, right.xz, down.xz);
			slope += share * vec3(piece.slope.x, 0.0, piece.slope.y);
		} else {
			piece = ground_at(what, at.xy + 3.1, right.xy, down.xy);
			slope += share * vec3(piece.slope, 0.0);
		}
		whole.colour += share * piece.colour;
		whole.rough += share * piece.rough;
		whole.high += share * piece.high;
	}
	float all = facing.x + facing.y + facing.z;
	whole.colour /= all;
	whole.rough /= all;
	whole.high /= all;
	slope /= all;
	return whole;
}

// The normal of a surface (in the world) once its relief is on it.
vec3 with_relief(vec3 normal, vec3 slope) {
	return normalize(normal - (slope - normal * dot(slope, normal)));
}
