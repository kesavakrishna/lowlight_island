extends RefCounted
# v9 (owner: Pandora-level nights): glowing plants are the main light at night. Clusters of glow ferns,
# bromeliads and tendrils with giant glowing mushrooms line the trails, the banks of rivers and lakes, and
# fill the forest; each glowing plant also lights a soft pool on the ground (paint_ground, read by
# terrain.gdshader). Placed from its own seed; the island's shared rng (used inside add_jungle_plant) is
# put back afterwards, so nothing generated later shifts.

const SMALL := ["Glow Fan Bromeliad", "Magenta Glow Fern", "Glow Tendril Plant"]
const BIG := ["Giant Glow Mushroom A", "Giant Glow Mushroom B"]

var g
var rng := RandomNumberGenerator.new()
var counts := {"trail": 0, "water": 0, "forest": 0, "plants": 0}

func plant(game, plants: Dictionary) -> void:
	g = game
	rng.seed = int(g.world_seed)+9177
	var saved: int = g.rng.state
	if not g.flora.has("Giant Glow Mushroom A") or not g.flora.has("Glow Fan Bromeliad"):
		return
	# Along every trail: a cluster about every 11 m, alternating sides, just off the worn earth.
	for line: PackedVector2Array in g.trails.lines:
		var since := 0.0
		var side := 1.0
		for k in range(1, line.size()):
			since += line[k].distance_to(line[k-1])
			if since < 11.0:
				continue
			since = 0.0
			side = -side
			var along := (line[k]-line[k-1]).normalized()
			var off := along.orthogonal()*side*rng.randf_range(2.2, 4.0)
			var c := Vector3(line[k].x+off.x, 0, line[k].y+off.y)
			if cluster(plants, c, 2.0, rng.randf() < 0.22):
				counts.trail += 1
	# Along rivers and lakes: clusters on the bank, a few metres from the water.
	var gen = g.gen
	var n: int = gen.N
	for i in range(n+1, n*n-n-1, 3):
		var kind: int = gen.water_kind[i]
		if kind == 0 or rng.randf() > 0.35:
			continue
		var w: Vector2 = gen.cell_pos(i%n, i/n)
		var a := rng.randf()*TAU
		var c := Vector3(w.x, 0, w.y)+Vector3(cos(a), 0, sin(a))*rng.randf_range(3.0, 8.0)
		var from_water: float = g.freshwater_distance(c)
		if from_water < 1.5 or from_water > 7.0:
			continue
		if cluster(plants, c, 2.5, rng.randf() < 0.3):
			counts.water += 1
	# Through the forest: one chance per 20 m cell, more where it is dense.
	for cz in range(-60, 60):
		for cx in range(-60, 60):
			var c := Vector3((cx+rng.randf())*20.0, 0, (cz+rng.randf())*20.0)
			var cover: float = gen.weight(c, gen.FOREST)+gen.weight(c, gen.WET)*0.6+gen.weight(c, gen.HIGH)*0.3
			if cover < 0.5 or rng.randf() > 0.25+0.35*cover:
				continue
			if cluster(plants, c, 4.0, rng.randf() < 0.35):
				counts.forest += 1
	g.rng.state = saved
	print("night glow: ", counts)

# A few glowing plants of one or two kinds round c, with a giant mushroom when asked; false where the
# ground is unsuitable.
func cluster(plants: Dictionary, c: Vector3, reach: float, mushroom: bool) -> bool:
	c.y = g.ground_surface_height(c)
	if not g.open_ground(c) or g.trails.on(c, 0.8) or g.ground_grade(c) > 0.7 or g.water.too_deep(c):
		return false
	var first: String = SMALL[rng.randi()%SMALL.size()]
	var second: String = SMALL[rng.randi()%SMALL.size()]
	var placed := 0
	for j in range(rng.randi_range(4, 9)):
		var q := c+Vector3(rng.randf_range(-reach, reach), 0, rng.randf_range(-reach, reach))
		q.y = g.ground_surface_height(q)-0.03
		if g.trails.on(q, 0.5) or g.karst.in_rock(q, 0.3) or not g.tree_clearance(q, 0.4):
			continue
		var kind: String = first if j%3 != 2 else second
		g.add_jungle_plant(plants, kind, Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.8, 1.35)), q))
		placed += 1
	if mushroom:
		var q := c+Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
		q.y = g.ground_surface_height(q)-0.05
		if g.tree_clearance(q, 2.2) and not g.karst.in_rock(q, 1.5):
			var big: String = BIG[rng.randi()%BIG.size()]
			g.add_jungle_plant(plants, big, Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.65, 1.15)), q))
			placed += 1
	if placed == 0:
		return false
	counts.plants += placed
	return true

# v9: a soft pool of light on the ground under each glowing plant (owner: close to the plant, smooth, no
# pattern; the first try spread patterned moss up to 7 m round each cluster). 1 m per pixel over the middle
# 2048 m; each pool is brightest at the plant's foot and gone about 1.4 m out.
func paint_ground() -> ImageTexture:
	var image := Image.create(2048, 2048, false, Image.FORMAT_RGB8)
	image.fill(Color.BLACK)
	for cell in g.ecology.cells:
		for entry in g.ecology.cells[cell]:
			var p: Vector3 = entry[0]
			if p.y-g.ground_surface_height(p) > 2.0:
				continue  # up in a tree: no pool on the ground below
			var colour: Color = entry[1]
			var cx := int(p.x+1024.0)
			var cz := int(p.z+1024.0)
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					var x := cx+dx
					var z := cz+dz
					if x < 0 or z < 0 or x >= 2048 or z >= 2048:
						continue
					var d := Vector2(x+0.5-1024.0-p.x, z+0.5-1024.0-p.z).length()
					var v := pow(clampf(1.0-d/1.4, 0.0, 1.0), 2.0)
					if v <= 0.0:
						continue
					var had := image.get_pixel(x, z)
					image.set_pixel(x, z, Color(maxf(had.r, colour.r*v), maxf(had.g, colour.g*v), maxf(had.b, colour.b*v)))
	return ImageTexture.create_from_image(image)

# v9 (owner: glow in plants, trees and air): spores drifting round the glowing plants, in their colours,
# visible only at night (world/spores.gdshader reads night_glow). In squares, each seen from 70 m: as one batch
# for the whole island they showed only near its middle.
func build_spores() -> void:
	var squares := {}
	var drift := RandomNumberGenerator.new()
	drift.seed = int(g.world_seed)+4877
	for cell in g.ecology.cells:
		for entry in g.ecology.cells[cell]:
			for k in range(2):
				var off := Vector3(drift.randf_range(-2.5, 2.5), drift.randf_range(-0.3, 2.6), drift.randf_range(-2.5, 2.5))
				g.critters.add(squares, entry[0]+off, 0.0, 1.0, entry[1])
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.15)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/spores.gdshader")
	var total := 0
	for spores: Array in squares.values():
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = quad
		batch.instance_count = spores.size()
		for i in range(spores.size()):
			batch.set_instance_transform(i, spores[i][0])
			batch.set_instance_color(i, spores[i][1])
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		view.material_override = mat
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.critters.see_from(view, 70.0)
		g.add_child(view)
		total += spores.size()
	print("spores ", total, " in ", squares.size(), " squares")
