extends RefCounted
# v8: subtle worn trails (owner's choice) linking the crash, the story sites and the river crossings.
# Planned on the generator's 4 m grid once the story sites are reserved (easy slopes, shallow fords, a
# wandering line, later trails reusing earlier ones), then painted into a 1 m mask that terrain.gdshader
# shows as bare earth and that planting, grass and stones keep off.

const SIZE := 2048     # mask pixels, 1 m each
const HALF := 1024.0

var g
var mask := Image.create(SIZE, SIZE, false, Image.FORMAT_R8)
var built := false
var length := 0.0
var floors: Array = []  # [middle, radius] of every building and wreck: bare ground too, though no path
var lines: Array = []  # v9: each trail's smoothed centre line (night_glow.gd lines them with glowing plants)

func build(game) -> void:
	g = game
	mask.fill(Color.BLACK)
	var stops := stops_to_link()
	if stops.size() < 2:
		return
	var N: int = g.gen.N
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, N, N)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var meander := FastNoiseLite.new()
	meander.seed = int(g.world_seed)+8191
	meander.frequency = 0.021
	for z in range(N):
		for x in range(N):
			var i := z*N+x
			if g.gen.coast[i] < 2.0:
				grid.set_point_solid(Vector2i(x, z), true)
				continue
			var c: Vector2 = g.gen.cell_pos(x, z)
			var p := Vector3(c.x, 0, c.y)
			var weight := 1.0+maxf(meander.get_noise_2d(c.x, c.y), 0.0)*2.2
			var steep: float = g.gen.slope_at(p)
			var depth: float = g.gen.water_level_at(p)-g.gen.height_at(p) if g.gen.water_kind_at(p) != 0 else 0.0
			if steep > 0.95 or depth > 1.1:
				grid.set_point_solid(Vector2i(x, z), true)
				continue
			weight += steep*steep*22.0
			if depth > 0.05:
				weight += 6.0
			grid.set_point_weight_scale(Vector2i(x, z), weight)
	# Join each stop to the nearest one already on the network, nearest first.
	var joined: Array = [stops.pop_front()]
	while not stops.is_empty():
		var best := INF
		var from := Vector3.ZERO
		var pick := 0
		for k in range(stops.size()):
			for other: Vector3 in joined:
				var d := other.distance_squared_to(stops[k])
				if d < best:
					best = d
					from = other
					pick = k
		var to: Vector3 = stops[pick]
		stops.remove_at(pick)
		joined.append(to)
		var a := open_cell(grid, from)
		var b := open_cell(grid, to)
		var cells := grid.get_id_path(a, b)
		if cells.size() < 2:
			continue  # an islet or a walled-off ledge: no trail there
		var line := PackedVector2Array()
		for cell in cells:
			line.append(g.gen.cell_pos(cell.x, cell.y))
			grid.set_point_weight_scale(cell, 0.45)  # later trails follow this one
		paint(line)
	built = true

# The places worth walking to: the crash and the story's sites.
func stops_to_link() -> Array:
	var stops: Array = [Vector3(0, 0, 0)]
	var story = g.story
	if story != null:
		for p: Vector3 in [story.cabin, story.camp, story.station, story.shore, story.lighthouse_door, story.sites.shipwreck, story.sites.village, story.sites.tower, story.sites.sinkhole]:
			if p != Vector3.ZERO and p.is_finite():
				stops.append(p)
		if not story.mine_cells.is_empty():
			stops.append(story.cell_center(story.mine_cells.back())+story.mine_dir*4.0)
	# Verdant pass (owner: fewer trails): only the story's sites are linked; the river fords no longer get
	# trails of their own.
	return stops

func open_cell(grid: AStarGrid2D, p: Vector3) -> Vector2i:
	var N: int = g.gen.N
	var at := Vector2i(clampi(roundi((p.x-g.gen.ORIGIN)/g.gen.CELL), 0, N-1), clampi(roundi((p.z-g.gen.ORIGIN)/g.gen.CELL), 0, N-1))
	for reach in range(0, 12):
		for dz in range(-reach, reach+1):
			for dx in range(-reach, reach+1):
				var c := at+Vector2i(dx, dz)
				if grid.region.has_point(c) and not grid.is_point_solid(c):
					return c
	return at

func paint(line: PackedVector2Array) -> void:
	for turn in range(4):  # round off the grid's corners
		for k in range(1, line.size()-1):
			line[k] = line[k]*0.5+(line[k-1]+line[k+1])*0.25
	lines.append(line)
	var wobble := FastNoiseLite.new()
	wobble.seed = int(g.world_seed)+5077
	wobble.frequency = 0.09
	for k in range(line.size()-1):
		var a := line[k]
		var b := line[k+1]
		var steps := maxi(1, ceili(a.distance_to(b)/0.5))
		var across := (b-a).orthogonal().normalized()
		length += a.distance_to(b)
		for s in range(steps):
			var q := a.lerp(b, float(s)/steps)
			q += across*wobble.get_noise_2d(q.x, q.y)*1.5
			stamp(q, 1.1+wobble.get_noise_2d(q.y+200.0, q.x)*0.35)  # Verdant pass: narrower (was 1.5 +- 0.5)

func stamp(q: Vector2, radius: float) -> void:
	var cx := int(q.x+HALF)
	var cz := int(q.y+HALF)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var x := cx+dx
			var z := cz+dz
			if x < 0 or z < 0 or x >= SIZE or z >= SIZE:
				continue
			var d := Vector2(x+0.5-HALF, z+0.5-HALF).distance_to(q)
			var v := 1.0-smoothstep(radius*0.35, radius*1.35, d)
			if v > mask.get_pixel(x, z).r:
				mask.set_pixel(x, z, Color(v, 0, 0))

# On a trail, or within `margin` metres of one.
func on(p: Vector3, margin := 0.0) -> bool:
	if not built:
		return false
	for k in range(1 if margin <= 0.0 else 9):
		var q := p if k == 0 else p+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*margin
		var x := int(q.x+HALF)
		var z := int(q.z+HALF)
		if x >= 0 and z >= 0 and x < SIZE and z < SIZE and mask.get_pixel(x, z).r > 0.4:
			return true
	return false

# Where no grass grows: on a trail, or under somebody's floor.
func bare(p: Vector3) -> bool:
	return on(p) or on_floor(p)

# Inside one of the story's places: a room, the mine, the sinkhole.
func on_floor(p: Vector3) -> bool:
	if floor_cells_count != floors.size():  # floors are only ever added
		index_floors()
	for f in floor_cells.get(Vector2i(floori(p.x/16.0), floori(p.z/16.0)), []):
		if Vector2(p.x-f[0].x, p.z-f[0].z).length() < f[1]:
			return true
	return false

# Load time: the floors by 16 m cell, so bare() (asked 180,000 times a build) tests the few floors nearby,
# not all of them.
var floor_cells := {}
var floor_cells_count := -1

func index_floors() -> void:
	floor_cells.clear()
	for f in floors:
		for x in range(floori((f[0].x-f[1])/16.0), floori((f[0].x+f[1])/16.0)+1):
			for z in range(floori((f[0].z-f[1])/16.0), floori((f[0].z+f[1])/16.0)+1):
				if not floor_cells.has(Vector2i(x, z)):
					floor_cells[Vector2i(x, z)] = []
				floor_cells[Vector2i(x, z)].append(f)
	floor_cells_count = floors.size()

# The trails and the trodden ground under the buildings, for the shaders that draw the ground and its plants.
func texture() -> ImageTexture:
	var picture: Image = mask.duplicate()
	for f in floors:  # (kept inside the picture: on some islands the lighthouse stands past its edge, 1,026 m out)
		for x in range(maxi(int(f[0].x+HALF-f[1])-1, 0), mini(int(f[0].x+HALF+f[1])+2, SIZE)):
			for z in range(maxi(int(f[0].z+HALF-f[1])-1, 0), mini(int(f[0].z+HALF+f[1])+2, SIZE)):
				var worn := smoothstep(f[1]+1.0, f[1]-0.5, Vector2(x-HALF-f[0].x, z-HALF-f[0].z).length())
				picture.set_pixel(x, z, Color(maxf(picture.get_pixel(x, z).r, worn), 0, 0))
	return ImageTexture.create_from_image(picture)
