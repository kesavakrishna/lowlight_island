extends RefCounted
# v9 cohesion pass (owner: rock formations in the forest, very small streams and puddles, one ecosystem):
#   * rock formations every 60-100 m of forest (mossy outcrops, boulder piles, split rocks, ledges along
#     slopes), from the karst kit, reserved like the island's other rocks (karst.rock_sites), so trees
#     keep off and ferns crowd their feet (plant_karst_jungle);
#   * small streams: some formations are springs; a shallow stream, 0.5-1.5 m wide, follows the ground
#     downhill to the nearest river (or ends in a puddle), drawn as a thin water ribbon over a painted wet
#     bed (brook_map, read by terrain.gdshader and the floor carpet), edged with stones;
#   * puddles in forest hollows, with damp ground round them.
# Run before the forest grows (its sites are reserved). Own seed; the karst kit's rng is put back afterwards.
# The water is shallow decoration: no swimming, you wade straight through.

const SIZE := 2048  # brook map, 1 m per pixel over the middle 2048 m

var g
var rng := RandomNumberGenerator.new()
var mask := Image.create(SIZE, SIZE, false, Image.FORMAT_R8)
var springs: Array[Vector3] = []
var formations: Array[Vector3] = []  # centre of each rock formation
var brooks: Array = []   # each a PackedVector3Array of centre points
var puddles: Array = []  # [centre, radius]
var counts := {"formations": 0, "brooks": 0, "puddles": 0}

func plan(game) -> void:
	g = game
	rng.seed = int(g.world_seed)+3301
	mask.fill(Color.BLACK)
	var boulders_before: int = g.karst.counts.boulders
	var saved: int = g.karst.rng.state
	g.karst.rng.seed = int(g.world_seed)+3307
	for cz in range(-14, 14):
		for cx in range(-14, 14):
			var p := Vector3((cx+rng.randf_range(0.15, 0.85))*80.0, 0, (cz+rng.randf_range(0.15, 0.85))*80.0)
			var forest: float = g.gen.weight(p, g.gen.FOREST)+g.gen.weight(p, g.gen.WET)*0.3+g.gen.weight(p, g.gen.HIGH)*0.4
			var kind := rng.randi()%4
			if forest < 0.5 or rng.randf() > 0.85:
				continue
			if p.length() < 50.0 or g.coast_depth(p) < 20.0 or g.freshwater_distance(p) < 6.0 or g.karst.in_rock(p, 6.0) or g.trails.on(p, 5.0) or not g.tree_clearance(p, 6.0):
				continue
			formation(p, kind)
	g.karst.rng.state = saved
	# More springs on forest slopes (seeps), so streams turn up here and there between the formations.
	for k in range(120):
		var q := Vector3(rng.randf_range(-1000, 1000), 0, rng.randf_range(-1000, 1000))
		if g.gen.weight(q, g.gen.FOREST) > 0.6 and g.ground_grade(q) > 0.12 and g.ground_grade(q) < 0.5 and g.freshwater_distance(q) > 25.0 and not g.trails.on(q, 3.0) and not g.karst.in_rock(q, 2.0):
			q.y = g.ground_surface_height(q)
			springs.append(q)
	for s in springs:
		if rng.randf() < 0.85:
			brook(s)
	for cz in range(-24, 24):
		for cx in range(-24, 24):
			var p := Vector3((cx+rng.randf())*44.0, 0, (cz+rng.randf())*44.0)
			if rng.randf() < 0.9 and g.gen.weight(p, g.gen.FOREST) > 0.5:
				hollow(p)
	build_water()
	print("forest features: ", counts, " boulders ", g.karst.counts.boulders-boulders_before)

# ---- rock formations ----

func formation(p: Vector3, kind: int) -> void:
	p.y = g.ground_surface_height(p)
	var reach := 3.0
	match kind:
		0:  # a mossy outcrop: a few big rocks shouldered together
			for k in range(rng.randi_range(3, 5)):
				var q := p+Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2.5, 2.5))
				boulder(q, rng.randf_range(2.4, 3.8))
			reach = 4.5
		1:  # a pile of smaller boulders
			for k in range(rng.randi_range(6, 10)):
				var q := p+Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(-3.5, 3.5))
				boulder(q, rng.randf_range(0.9, 1.9))
			reach = 4.5
		2:  # a split rock: two halves with a gap ferns can grow in
			var across := Vector3(cos(rng.randf()*TAU), 0, sin(rng.randf()*TAU))
			boulder(p+across*1.5, rng.randf_range(3.0, 4.0))
			boulder(p-across*1.5, rng.randf_range(2.8, 3.8))
			reach = 4.0
		3:  # a broken ledge along the contour of a slope (a row of big blocks), or an outcrop on flat ground
			var dx: float = g.ground_surface_height(p+Vector3(2, 0, 0))-g.ground_surface_height(p-Vector3(2, 0, 0))
			var dz: float = g.ground_surface_height(p+Vector3(0, 0, 2))-g.ground_surface_height(p-Vector3(0, 0, 2))
			var downhill := Vector3(-dx, 0, -dz)
			var along := downhill.cross(Vector3.UP).normalized() if downhill.length() > 0.3 else Vector3.RIGHT
			for k in range(rng.randi_range(4, 6)):
				boulder(p+along*(k-2.5)*2.8+Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)), rng.randf_range(2.2, 3.2))
			reach = 6.5
	for k in range(rng.randi_range(6, 14)):  # loose stones round the foot
		var a := rng.randf()*TAU
		var q := p+Vector3(cos(a), 0, sin(a))*rng.randf_range(reach*0.7, reach+2.5)
		q.y = g.ground_surface_height(q)
		g.karst.add_cobble(q, rng.randf_range(0.14, 0.4))
	g.karst.reserve(p, reach)  # registered like every other rock (in_rock, the ferns at rock feet, contact shade)
	g.tree_sites.append(Vector3(p.x, reach+1.0, p.z))
	springs.append(p)
	formations.append(p)
	counts.formations += 1

func boulder(q: Vector3, size: float) -> void:
	q.y = g.ground_surface_height(q)+size*0.14  # formation rocks stand proud (add_boulder beds them by a third)
	g.karst.add_boulder(q, size, true)

# ---- small streams ----

# From a spring at a formation's foot, downhill in 1.5 m steps (turning gradually) to the nearest river or
# lake, or into a hollow where it ends as a puddle. Too short or too flat and it is dropped.
func brook(spring: Vector3) -> void:
	var dir := downhill(spring)
	if dir == Vector3.ZERO:
		return
	var p := spring+dir*7.5  # clear of its own formation
	var line := PackedVector3Array()
	var rising := 0
	for step in range(170):
		var fall := downhill(p)
		if fall != Vector3.ZERO:
			dir = (dir*0.65+fall*0.35+Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))).normalized()
		p.y = g.ground_surface_height(p)
		line.append(p)
		if g.freshwater_distance(p) < 1.2 or g.coast_depth(p) < 10.0 or g.karst.in_rock(p, 0.5):
			break
		var next := p+dir*1.5
		if g.ground_surface_height(next) > p.y+0.02:
			rising += 1
			if rising >= 3:
				puddles.append([p, rng.randf_range(1.2, 2.0)])
				break
		else:
			rising = 0
		p = next
	if line.size() < 10:
		return
	brooks.append(line)
	counts.brooks += 1
	for k in range(line.size()):
		var c: Vector3 = line[k]
		var width := lerpf(0.5, 1.3, float(k)/line.size())
		stamp(c, width*0.5+0.6, 1.0)
		if k%2 == 0:
			g.tree_sites.append(Vector3(c.x, width*0.5+0.8, c.z))
		if k%5 == 0 and rng.randf() < 0.6:  # stones along the edges
			var side := downhill(c).cross(Vector3.UP).normalized()*(width*0.5+rng.randf_range(0.1, 0.6))*(1.0 if rng.randf() < 0.5 else -1.0)
			var s := c+side
			s.y = g.ground_surface_height(s)
			g.karst.add_cobble(s, rng.randf_range(0.18, 0.45))

func downhill(p: Vector3) -> Vector3:
	var dx: float = g.ground_surface_height(p+Vector3(1, 0, 0))-g.ground_surface_height(p-Vector3(1, 0, 0))
	var dz: float = g.ground_surface_height(p+Vector3(0, 0, 1))-g.ground_surface_height(p-Vector3(0, 0, 1))
	var d := Vector3(-dx, 0, -dz)
	return d.normalized() if d.length() > 0.01 else Vector3.ZERO

# ---- puddles ----

func hollow(p: Vector3) -> void:
	if g.freshwater_distance(p) < 4.0 or g.karst.in_rock(p, 2.0) or g.trails.on(p, 1.5) or g.coast_depth(p) < 15.0:
		return
	var h: float = g.ground_surface_height(p)
	var r := rng.randf_range(1.6, 3.0)
	for k in range(10):
		var a := k*TAU/10.0
		if g.ground_surface_height(p+Vector3(cos(a), 0, sin(a))*(r+0.4)) < h+0.035:
			return
	p.y = h
	puddles.append([p, r])

# ---- drawing ----

func stamp(c: Vector3, radius: float, value: float) -> void:
	var cx := int(c.x+SIZE*0.5)
	var cz := int(c.z+SIZE*0.5)
	var span := ceili(radius)+1
	for dz in range(-span, span+1):
		for dx in range(-span, span+1):
			var x := cx+dx
			var z := cz+dz
			if x < 0 or z < 0 or x >= SIZE or z >= SIZE:
				continue
			var d := Vector2(x+0.5-SIZE*0.5-c.x, z+0.5-SIZE*0.5-c.z).length()
			var v := value*(1.0-smoothstep(radius*0.5, radius, d))
			if v > mask.get_pixel(x, z).r:
				mask.set_pixel(x, z, Color(v, 0, 0))

func build_water() -> void:
	var stream := SurfaceTool.new()
	stream.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line: PackedVector3Array in brooks:
		var rows: Array = []
		for k in range(line.size()):
			var c := line[k]
			var ahead := (line[mini(k+1, line.size()-1)]-line[maxi(k-1, 0)])
			ahead.y = 0.0
			ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
			var side := ahead.cross(Vector3.UP).normalized()
			var half := lerpf(0.5, 1.3, float(k)/line.size())*0.5*(0.85+0.3*sin(k*0.7))
			var left := c-side*half
			var right := c+side*half
			left.y = g.ground_surface_height(left)+0.04
			right.y = g.ground_surface_height(right)+0.04
			var mid := Vector3(c.x, maxf(c.y, (left.y+right.y)*0.5)+0.13, c.z)
			var colour := Color(0.5, 0.0, ahead.x*0.5+0.5, clampf(ahead.z*0.5+0.5, 0.0, 0.998))
			rows.append([left, mid, right, colour])
		for k in range(rows.size()-1):
			var a: Array = rows[k]
			var b: Array = rows[k+1]
			for tri in [[a[0], b[0], b[1]], [a[0], b[1], a[1]], [a[1], b[1], b[2]], [a[1], b[2], a[2]]]:
				for v in tri:
					stream.set_color(a[3])
					stream.set_normal(Vector3.UP)
					stream.add_vertex(v)
	var still := SurfaceTool.new()
	still.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pd in puddles:
		var c: Vector3 = pd[0]
		var r: float = pd[1]
		var level := c.y+0.05
		stamp(c, r+1.2, 0.55)
		for k in range(16):
			var a0 := k*TAU/16.0
			var a1 := (k+1)*TAU/16.0
			for v in [Vector3(c.x, level, c.z), Vector3(c.x+cos(a1)*r, level, c.z+sin(a1)*r), Vector3(c.x+cos(a0)*r, level, c.z+sin(a0)*r)]:
				still.set_color(Color(0, 0, 0.5, 0.5))
				still.set_normal(Vector3.UP)
				still.add_vertex(v)
		counts.puddles += 1
	for pair in [[stream, g.water.RIVER], [still, g.water.MARSH]]:
		var mesh: ArrayMesh = pair[0].commit()
		if mesh.get_surface_count() == 0:
			continue
		var view := MeshInstance3D.new()
		view.mesh = mesh
		var mat: ShaderMaterial = g.water.make_material(pair[1])
		view.material_override = mat
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_end = 160.0
		view.set_meta("decor_water", true)  # shallow decoration over ground the generator calls dry (test-water-fit skips it)
		g.add_child(view)
		g.waters.append(mat)

func texture() -> ImageTexture:
	return ImageTexture.create_from_image(mask)

# Ferns and moss along the streams and round the puddles (after the planting batches exist).
func decorate(plants: Dictionary) -> void:
	var saved: int = g.rng.state
	var green: Array = ["Tide Fern", "Lime Fern Carpet", "Moss Mound", "Lace Fern", "Broad-Leaf Carpet"].filter(func(k: String) -> bool: return g.flora.has(k))
	if green.is_empty():
		return
	for line: PackedVector3Array in brooks:
		for k in range(0, line.size(), 2):
			var c := line[k]
			for side in [-1.0, 1.0]:
				if rng.randf() > 0.55:
					continue
				var d: Vector3 = downhill(c).cross(Vector3.UP).normalized()*side*rng.randf_range(0.9, 2.2)
				var q: Vector3 = c+d
				q.y = g.ground_surface_height(q)-0.03
				g.add_jungle_plant(plants, green[rng.randi()%green.size()], Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.7, 1.2)), q))
	for pd in puddles:
		var c: Vector3 = pd[0]
		for k in range(rng.randi_range(4, 8)):
			var a := rng.randf()*TAU
			var q: Vector3 = c+Vector3(cos(a), 0, sin(a))*(pd[1]+rng.randf_range(0.3, 1.2))
			q.y = g.ground_surface_height(q)-0.03
			g.add_jungle_plant(plants, green[rng.randi()%green.size()], Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.7, 1.1)), q))
	g.rng.state = saved
