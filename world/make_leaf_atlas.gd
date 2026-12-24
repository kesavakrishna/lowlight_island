extends SceneTree
# v9 forest pass (owner: painted leaf cut-outs, our own art, no photos): draws flora/leaf_atlas.res, a 4 x 4
# atlas of leafy sprays that world/make_flora.gd puts on crossed cards in the tree crowns. Rows: broad ovate
# leaves, narrow lance leaves, small rounded leaves, fern-like pinnate leaflets; four variants each. Grey
# shading only (lighter midrib and tips, darker edges and inner leaves); each tree tints them with its
# vertex colour. The twig enters at the bottom middle of each tile. Mipmaps are built by hand with their
# alpha pushed up, so cut-out leaves don't thin away with distance.
#   engine/Godot_console.exe --headless --path . --script world/make_leaf_atlas.gd

const TILE := 256
const GRID := 4

var rng := RandomNumberGenerator.new()
var image: Image

func _initialize() -> void:
	rng.seed = 7411
	image = Image.create(TILE*GRID, TILE*GRID, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.62, 0.62, 0.6, 0.0))  # leaf-ish colour under the cut-out, so edges don't fringe dark
	for row in range(GRID):
		for col in range(GRID):
			spray(Vector2i(col*TILE, row*TILE), row)
	var tex := ImageTexture.create_from_image(with_mipmaps(image))
	ResourceSaver.save(tex, "res://flora/leaf_atlas.res")
	image.save_png("res://world/review/leaf_atlas_preview.png")
	print("leaf atlas written")
	quit()

# One spray in a tile: a curving main twig from the bottom middle with side twigs, all carrying leaves that
# spread wide, so the card reads as a full mass of leaves. Ferns are one frond of paired leaflets.
func spray(origin: Vector2i, kind: int) -> void:
	var base := Vector2(origin)+Vector2(TILE*0.5, TILE-4.0)
	var up := Vector2.UP.rotated(rng.randf_range(-0.12, 0.12))
	if kind == 3:
		shoot(base, up, TILE*0.92, 2.6, kind, 26, TILE*0.2, true)
		return
	var main := shoot(base, up, TILE*0.88, 3.0, kind, [10, 12, 22][kind], [0.2, 0.24, 0.1][kind]*TILE, false)
	for k in range(4):
		var t := 0.22+0.15*k+rng.randf_range(-0.04, 0.04)
		var side := 1.0 if k%2 == 0 else -1.0
		var from := point(main, t)
		var dir := up.rotated(side*rng.randf_range(0.6, 0.95))
		shoot(from, dir, TILE*rng.randf_range(0.3, 0.42)*(1.0-0.3*t), 1.6, kind, [5, 6, 12][kind], [0.18, 0.21, 0.09][kind]*TILE, false)

# A twig from `from` along `dir` (bending a little) with `count` leaves along it; returns its line.
func shoot(from: Vector2, dir: Vector2, length: float, thick: float, kind: int, count: int, size: float, paired: bool) -> Array[Vector2]:
	var bend := rng.randf_range(-0.3, 0.3)
	var line: Array[Vector2] = []
	for k in range(10):
		var t := k/9.0
		line.append(from+dir*length*t+dir.orthogonal()*bend*length*0.25*t*t)
	for k in range(9):
		segment(line[k], line[k+1], lerpf(thick, 0.8, k/8.0), Color(0.36, 0.3, 0.24))
	for i in range(count):
		var t := lerpf(0.15, 0.98, float(i)/maxf(count-1, 1))+rng.randf_range(-0.02, 0.02)
		var at := point(line, t)
		var ahead := (point(line, minf(t+0.05, 1.0))-point(line, maxf(t-0.05, 0.0))).normalized()
		for side in ([-1.0, 1.0] if paired else [1.0 if i%2 == 0 else -1.0]):
			var spread: float = (1.35 if paired else rng.randf_range(0.9, 1.35))*(1.0-0.45*t)
			var leaf_dir := ahead if i == count-1 and not paired else ahead.rotated(side*spread)
			var s := size*rng.randf_range(0.8, 1.15)*(1.0-0.45*t if paired else 1.0-0.25*t)
			var width: float = [0.5, 0.2, 0.62, 0.28][kind]
			blade(at, leaf_dir, s, width, 1 if kind == 3 else kind, rng.randf_range(0.78, 1.08)*lerpf(0.86, 1.06, t))
	return line

func point(line: Array[Vector2], t: float) -> Vector2:
	var f := t*(line.size()-1)
	var k := mini(int(f), line.size()-2)
	return line[k].lerp(line[k+1], f-k)

func segment(a: Vector2, b: Vector2, r: float, color: Color) -> void:
	var lo := Vector2i((a.min(b)-Vector2.ONE*(r+1)).floor())
	var hi := Vector2i((a.max(b)+Vector2.ONE*(r+1)).ceil())
	for y in range(lo.y, hi.y+1):
		for x in range(lo.x, hi.x+1):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height(): continue
			var p := Vector2(x+0.5, y+0.5)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			var cover := clampf(r+0.5-d, 0.0, 1.0)
			if cover > 0.0:
				put(x, y, color, cover)

# A leaf blade from `at` along `dir`: its outline is the leaf shape for the row; shading lighter along the
# midrib and toward the tip, darker at the edges.
func blade(at: Vector2, dir: Vector2, length: float, width: float, kind: int, shade: float) -> void:
	var across := dir.orthogonal()
	var half := length*width*0.5
	var reach := length+half+2.0
	var lo := Vector2i((at-Vector2.ONE*reach).floor())
	var hi := Vector2i((at+Vector2.ONE*reach).ceil())
	for y in range(lo.y, hi.y+1):
		for x in range(lo.x, hi.x+1):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height(): continue
			var rel := Vector2(x+0.5, y+0.5)-at
			var t := rel.dot(dir)/length
			if t < 0.0 or t > 1.0: continue
			var s := absf(rel.dot(across))
			var profile := 0.0
			match kind:
				0: profile = pow(sin(PI*pow(t, 0.8)), 0.75)  # broad ovate, pointed tip
				1: profile = pow(sin(PI*t), 1.2)  # narrow lance
				2: profile = sqrt(maxf(0.0, 1.0-pow(2.0*t-1.0, 2.0)))  # small rounded
				3:  # pinnate: a frond of leaflets along the axis
					profile = 0.18
					var lobes := absf(sin(t*PI*7.0))
					profile = maxf(profile, lobes*(1.0-t*0.7))
			var edge := half*profile
			if edge <= 0.0: continue
			var cover := clampf(edge+0.5-s, 0.0, 1.0)
			if cover <= 0.0: continue
			var off := s/maxf(edge, 0.001)
			var v := shade*(0.66+0.22*t)*(1.0-0.28*off*off)
			v += 0.12*(1.0-smoothstep(0.0, 0.12, off))*(1.0-t)  # the midrib
			var warm := 0.04*t  # tips a little yellower
			put(x, y, Color(clampf(v+warm, 0.0, 1.0), clampf(v+warm*0.5, 0.0, 1.0), clampf(v-warm, 0.0, 1.0)), cover)

func put(x: int, y: int, color: Color, cover: float) -> void:
	var had := image.get_pixel(x, y)
	var a := maxf(had.a, cover)
	var mixed := had.lerp(color, cover) if had.a > 0.0 else color
	image.set_pixel(x, y, Color(mixed.r, mixed.g, mixed.b, a))

# Mipmaps by halving, with the alpha pushed up at each level so cut-out leaves keep their coverage.
func with_mipmaps(src: Image) -> Image:
	var data := PackedByteArray()
	var plain := src.duplicate() as Image  # halved from the unboosted level each time
	var n := 0
	while true:
		var level := plain.duplicate() as Image
		if n > 0:
			for y in range(level.get_height()):
				for x in range(level.get_width()):
					var c := level.get_pixel(x, y)
					c.a = clampf((c.a-0.5)*(1.0+0.15*n)+0.5+0.07*n, 0.0, 1.0)
					level.set_pixel(x, y, c)
		data.append_array(level.get_data())
		if plain.get_width() == 1: break
		plain.resize(maxi(plain.get_width()/2, 1), maxi(plain.get_height()/2, 1), Image.INTERPOLATE_BILINEAR)
		n += 1
	return Image.create_from_data(src.get_width(), src.get_height(), true, Image.FORMAT_RGBA8, data)
