extends Node3D
# World update: the island's grass and forest-floor herbs (world/grass.gdshader).
#   build()       bakes two island maps from the terrain tiles: ground height (2 m) and a grass mask
#                 (r grass, g tall grass, b forest herbs, a worn trail), shared as global shader textures
#                 that terrain.gdshader also reads (the ground under far grass is grass-coloured, trails are
#                 bare earth).
#   Three layers follow the player: near grass (0.45 m grid), outer grass (0.9 m grid, wider clumps) and
#   forest herbs (0.8 m grid of broad photo-leaf rosettes). set_reach() comes from the quality preset.
# Rules (owner's choices): short carpet grass near water, along trails and on hilltops; tall knee-to-waist
# grass in patches on slopes and plains; grass mixed with herbs on the forest floor; bare earth with leaf
# litter only on the worn trails. Grass is looks only (it does not hide you); it bends round the player and
# creatures (bend_0..3).

const SIZE := 1281          # 2 m cells, -1280..1280 m
const ORIGIN := -1280.0
const OUTER_REACH := 120.0  # the largest reach any preset uses

var g  # island.gd
var height_image: Image
var mask_image: Image
var layers := {}            # name -> [MultiMeshInstance3D, offsets sorted by distance]
var reach := 45.0
var tall_noise := FastNoiseLite.new()

func setup(game) -> void:
	g = game
	tall_noise.seed = g.world_seed+77
	tall_noise.frequency = 0.03

func build() -> void:
	bake_maps()
	var rects: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/textures/leaves.json"))
	var grass_shader := preload("res://world/grass.gdshader")
	var blades := clump_mesh(11, 0.15)
	var wide := clump_mesh(16, 0.3)
	var rosette := herb_mesh()
	for spec in [["near", blades, 0.34, false, 1.0], ["outer", wide, 0.8, false, 1.6], ["herbs", rosette, 0.8, true, 1.0]]:
		var mat := ShaderMaterial.new()
		mat.shader = grass_shader
		mat.set_shader_parameter("spacing", spec[2])
		mat.set_shader_parameter("herbs", spec[3])
		mat.set_shader_parameter("clump", spec[4])
		mat.set_shader_parameter("atlas_tall", preload("res://world/textures/grass_long.png"))
		mat.set_shader_parameter("atlas_curved", preload("res://world/textures/grass_curved.png"))
		mat.set_shader_parameter("atlas_short", preload("res://world/textures/leaves_broad.png") if spec[3] else preload("res://world/textures/grass_broad.png"))
		for slot in [["tall", "grass_long"], ["curved", "grass_curved"], ["short", "broad" if spec[3] else "grass_broad"]]:
			var list: Array = []
			for r in rects[slot[1]]:
				list.append(Vector4(r[0], r[1], r[2], r[3]))
			mat.set_shader_parameter("count_"+slot[0], mini(list.size(), 9))
			while list.size() < 9:
				list.append(list[list.size()%maxi(rects[slot[1]].size(), 1)])
			mat.set_shader_parameter("rects_"+slot[0], list.slice(0, 9))
		var offsets := grid(spec[2], OUTER_REACH)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = spec[1]
		multi.instance_count = offsets.size()
		# Speed pass: fill the transform buffer in one go (identity basis, offset in x and z) instead of
		# hundreds of thousands of set_instance_transform calls.
		var buffer := PackedFloat32Array()
		buffer.resize(offsets.size()*12)
		for i in range(offsets.size()):
			var b := i*12
			buffer[b] = 1.0
			buffer[b+3] = offsets[i].x
			buffer[b+5] = 1.0
			buffer[b+10] = 1.0
			buffer[b+11] = offsets[i].y
		multi.buffer = buffer
		multi.custom_aabb = AABB(Vector3(-3000, -200, -3000), Vector3(6000, 800, 6000))
		var view := MultiMeshInstance3D.new()
		view.multimesh = multi
		view.material_override = mat
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)
		layers[spec[0]] = [view, offsets]
	set_reach(reach)

# The reach of the grass (m); herbs reach two thirds of it, the near layer covers the first 20 m.
func set_reach(r: float) -> void:
	reach = r
	if layers.is_empty():
		return
	for key in layers:
		var view: MultiMeshInstance3D = layers[key][0]
		var offsets: PackedVector2Array = layers[key][1]
		var limit: float = {"near": minf(20.0, r), "outer": r, "herbs": r*0.66}[key]
		var mat: ShaderMaterial = view.material_override
		mat.set_shader_parameter("reach", limit)
		mat.set_shader_parameter("inner", 18.0 if key == "outer" else 0.0)
		var count := offsets.size()
		for i in range(offsets.size()):
			if offsets[i].length() > limit+1.0:
				count = i
				break
		view.multimesh.visible_instance_count = count
		view.visible = count > 0 and not (key == "outer" and r <= 24.0)

func grid(step: float, limit: float) -> PackedVector2Array:
	var cells: Array[Vector2] = []
	var n := int(ceil(limit/step))
	for z in range(-n, n+1):
		for x in range(-n, n+1):
			var p := Vector2(x, z)*step
			if p.length() <= limit:
				cells.append(p)
	cells.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
	return PackedVector2Array(cells)

func _process(_delta: float) -> void:
	if not g.player.is_inside_tree():
		return  # the island is still being built (the loading screen draws frames meanwhile)
	var centre: Vector3 = g.player.global_position
	RenderingServer.global_shader_parameter_set("grass_center", centre)
	var benders: Array[Vector4] = [Vector4(centre.x, centre.y, centre.z, 1.1)]
	if g.creature.visible:
		benders.append(Vector4(g.creature.global_position.x, g.creature.global_position.y, g.creature.global_position.z, 1.6))
	if g.population != null:
		var near: Array = []
		for c in g.population.list:
			if is_instance_valid(c.body) and c.body.visible and c.body.global_position.distance_squared_to(centre) < 900.0:
				near.append(c.body.global_position)
		near.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(centre) < b.distance_squared_to(centre))
		for p in near:
			if benders.size() < 4:
				benders.append(Vector4(p.x, p.y, p.z, 1.6))
	for i in range(4):
		RenderingServer.global_shader_parameter_set("bend_%d" % i, benders[i] if i < benders.size() else Vector4(0, -1000, 0, 0))

# Blades: each a curved strip (base, middle, tip), leaning outward, 1 m tall before scaling. UV runs across
# the blade (x) and base to tip (y); UV2.x picks the photo blade.
func clump_mesh(count: int, spread: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = count*31
	for b in range(count):
		var a := rng.randf()*TAU
		var base := Vector3(cos(a), 0, sin(a))*spread*sqrt(rng.randf())
		var lean := Vector3(cos(a+rng.randf_range(-0.6, 0.6)), 0, sin(a+rng.randf_range(-0.6, 0.6)))*rng.randf_range(0.12, 0.38)
		var side := Vector3(-lean.z, 0, lean.x).normalized() if lean.length() > 0.01 else Vector3.RIGHT
		side = side.rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
		var width := rng.randf_range(0.045, 0.075)
		var tall := rng.randf_range(0.7, 1.0)
		var pick := rng.randf()
		var rows: Array = []
		for k in range(3):
			var t := k/2.0
			var mid := base+lean*t*t+Vector3.UP*tall*t
			var w := width*(1.0-0.55*t)
			rows.append([mid-side*w, mid+side*w, t])
		for k in range(2):
			var r0: Array = rows[k]
			var r1: Array = rows[k+1]
			for corner in [[r0[0], 0.0, r0[2]], [r1[0], 0.0, r1[2]], [r1[1], 1.0, r1[2]], [r0[0], 0.0, r0[2]], [r1[1], 1.0, r1[2]], [r0[1], 1.0, r0[2]]]:
				st.set_uv(Vector2(corner[1], corner[2]))
				st.set_uv2(Vector2(pick, 0))
				st.set_normal((Vector3.UP*0.5+lean.normalized()).normalized())
				st.add_vertex(corner[0])
	st.index()  # shared corners: about half the vertices to transform
	return st.commit()

# Forest-floor herb: a rosette of broad leaves on short stalks, 0.5 m across before scaling.
func herb_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for l in range(7):
		var a := l*2.399+rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		var rise := rng.randf_range(0.35, 0.95)
		var stalk := Vector3.UP*rng.randf_range(0.05, 0.3)
		var length := rng.randf_range(0.16, 0.26)
		var width := length*rng.randf_range(0.45, 0.6)
		var along := (dir*cos(rise)+Vector3.UP*sin(rise)).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		var pick := rng.randf()
		var base := dir*0.03+stalk
		var rows: Array = []
		for k in range(3):
			var t := k/2.0
			var mid := base+along*length*t-Vector3.UP*length*0.35*t*t
			var w := width*(0.5 if k == 1 else 0.05)
			rows.append([mid-side*w, mid+side*w, t])
		var normal := side.cross(along).normalized()
		if normal.y < 0.0:
			normal = -normal
		for k in range(2):
			var r0: Array = rows[k]
			var r1: Array = rows[k+1]
			for corner in [[r0[0], 0.0, r0[2]], [r1[0], 0.0, r1[2]], [r1[1], 1.0, r1[2]], [r0[0], 0.0, r0[2]], [r1[1], 1.0, r1[2]], [r0[1], 1.0, r0[2]]]:
				st.set_uv(Vector2(corner[1], corner[2]))
				st.set_uv2(Vector2(pick, 0))
				st.set_normal(normal)
				st.add_vertex(corner[0])
	st.index()
	return st.commit()

# Height (2 m) straight from the terrain tiles; the mask from their vertex colours (r forest closure,
# g near fresh water, b near the coast) plus slope, water, trails, rocks and buildings. Plain arrays, and
# sea cells are skipped at once, so this takes about a second.
var heights_grid := PackedFloat32Array()

func height_at(x: int, z: int) -> float:
	return heights_grid[clampi(z, 0, SIZE-1)*SIZE+clampi(x, 0, SIZE-1)]

func bake_maps() -> void:
	heights_grid.resize(SIZE*SIZE)
	heights_grid.fill(-30.0)
	for key: Vector2i in g.height_tiles:
		var heights: PackedFloat32Array = g.height_tiles[key]
		var base := Vector2i(key.x*64+640, key.y*64+640)
		for z in range(65):
			var row := (base.y+z)*SIZE+base.x
			for x in range(65):
				heights_grid[row+x] = heights[z*65+x]
	var mask := PackedByteArray()
	mask.resize(SIZE*SIZE*4)
	var sea: float = g.water.SEA_BASE
	# Speed pass: the generator's grids as locals, read by index (no per-cell calls or Vector3s).
	var gen = g.gen
	var g_kind: PackedByteArray = gen.water_kind
	var g_level: PackedFloat32Array = gen.water_level
	var g_grass: PackedFloat32Array = gen.weights[gen.GRASS]
	var gn: int = gen.N
	var g_origin: float = gen.ORIGIN
	var g_cell: float = gen.CELL
	var hg := heights_grid
	for key: Vector2i in g.terrain_colors:
		var colors: PackedColorArray = g.terrain_colors[key]
		var base := Vector2i(key.x*64+640, key.y*64+640)
		for z in range(65):
			for x in range(65):
				var px := base.x+x
				var pz := base.y+z
				if px <= 0 or pz <= 0 or px >= SIZE-1 or pz >= SIZE-1:
					continue
				var y := heights_grid[pz*SIZE+px]
				if y < sea+0.25:
					continue
				var wx := ORIGIN+px*2.0
				var wz := ORIGIN+pz*2.0
				# Under fresh water (world v7: the generator's rivers, lakes and pools): nothing grows.
				var gi: int = clampi(roundi((wz-g_origin)/g_cell), 0, gn-1)*gn+clampi(roundi((wx-g_origin)/g_cell), 0, gn-1)
				if g_kind[gi] != 0 and y < g_level[gi]+0.08:
					continue
				var c: Color = colors[z*65+x]
				var row := pz*SIZE
				var slope := Vector2(hg[row+px+1]-hg[row+px-1], hg[row+SIZE+px]-hg[row-SIZE+px]).length()/4.0
				var closure := c.r
				var grass := 1.0-smoothstep(0.7, 0.95, c.b)            # none on the beach sand
				grass *= 1.0-smoothstep(0.9, 1.15, slope)               # none on rock faces (world v7: grass right up to where the rock starts, about 47 degrees)
				grass *= lerpf(1.0, 0.8, closure)                       # mixed with herbs in the forest
				var mean := (height_at(px+8, pz)+height_at(px-8, pz)+height_at(px, pz+8)+height_at(px, pz-8))*0.25
				var hill := smoothstep(4.0, 14.0, y-mean)               # hilltops keep a short carpet
				var plain: float = smoothstep(0.45, 0.85, g_grass[gi])  # = g.plain_weight, nearest cell
				var tall := smoothstep(0.0, 0.45, tall_noise.get_noise_2d(wx, wz)+0.15+0.6*smoothstep(0.12, 0.5, slope)+0.35*plain)  # more on slopes and plains
				tall *= (1.0-smoothstep(0.5, 0.9, c.g))*(1.0-hill)*(1.0-0.5*closure)
				var herbs := smoothstep(0.35, 0.8, closure)*(1.0-smoothstep(0.9, 1.15, slope))*0.95
				var trail := 0.0  # the forest walk is drawn into the mask below, as a narrow path
				if trail < 1.0 and closure > 0.4 and not g.jungle_trails.is_empty() and g.trail_distance(Vector3(wx, 0, wz), g.jungle_trails) < 1.6:
					trail = 1.0
				if trail > 0.0:
					tall = 0.0
				var i := (pz*SIZE+px)*4
				mask[i] = int(grass*255.0)
				mask[i+1] = int(tall*255.0)
				mask[i+2] = int(herbs*255.0)
				mask[i+3] = int(trail*255.0)
	# The forest walk: a worn path about 2.5 m wide with soft edges along its line (the island's 3 m
	# trail cells are much wider than the path itself).
	for i in range(g.forest_walk.size()-1):
		var a: Vector3 = g.forest_walk[i]
		var b: Vector3 = g.forest_walk[i+1]
		var steps := int(a.distance_to(b)/1.0)+1
		for s in range(steps+1):
			var p := a.lerp(b, float(s)/steps)
			var centre := Vector2i(int((p.x-ORIGIN)/2.0), int((p.z-ORIGIN)/2.0))
			for z in range(-2, 3):
				for x in range(-2, 3):
					var q := centre+Vector2i(x, z)
					if q.x < 0 or q.y < 0 or q.x >= SIZE or q.y >= SIZE:
						continue
					var d := Vector2(ORIGIN+q.x*2.0-p.x, ORIGIN+q.y*2.0-p.z).length()
					var worn := int((1.0-smoothstep(1.0, 2.2, d))*255.0)
					var k := (q.y*SIZE+q.x)*4
					if worn > mask[k+3]:
						mask[k+3] = worn
						mask[k+1] = 0
	# Rock footprints (towers, stacks, waterfall clearings) and the story's buildings stay clear.
	var clear: Array = []
	for s in g.karst.rock_sites:
		clear.append(Vector3(s.x, s.y+1.0, s.z))
	if g.story != null:
		for p in [g.story.cabin, g.story.lighthouse, g.story.station, g.story.hut, g.story.camp, g.story.lab]:
			clear.append(Vector3(p.x, 9.0, p.z))
	for c in clear:
		var r := int(ceil(c.y/2.0))
		var centre := Vector2i(int((c.x-ORIGIN)/2.0), int((c.z-ORIGIN)/2.0))
		for z in range(-r, r+1):
			for x in range(-r, r+1):
				var q := centre+Vector2i(x, z)
				if q.x >= 0 and q.y >= 0 and q.x < SIZE and q.y < SIZE and Vector2(x, z).length()*2.0 < c.y:
					var i := (q.y*SIZE+q.x)*4
					mask[i] = 0
					mask[i+1] = 0
					mask[i+2] = 0
	height_image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights_grid.to_byte_array())
	mask_image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, mask)
	RenderingServer.global_shader_parameter_set("grass_height", ImageTexture.create_from_image(height_image))
	RenderingServer.global_shader_parameter_set("grass_mask", ImageTexture.create_from_image(mask_image))
	RenderingServer.global_shader_parameter_set("grass_rect", Vector4(ORIGIN-1.0, ORIGIN-1.0, SIZE*2.0, SIZE*2.0))
	g.terrain_colors.clear()  # only needed for this bake
