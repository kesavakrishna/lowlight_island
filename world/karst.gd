extends RefCounted
# Rockwork for the island, built in code (v8): sculpted limestone towers and sea stacks, boulders,
# pebbles and slabs along every stream and shore, layered limestone walls wherever the terrain is steep
# enough to be cliff, fallen rock at their feet, and outcrops and stones across the open ground.
# The island calls place_karst() before planting trees (towers reserve their ground in tree_sites),
# then dress_water(), scatter_stones() and skin_steep() after the terrain and plants exist.

const RockMesh := preload("res://world/rock_mesh.gd")

var g  # the island (island.gd)
var rng := RandomNumberGenerator.new()
var material := ShaderMaterial.new()
var model_material := ShaderMaterial.new()  # the same stone on the flora folder's rock models (their vertex colours are not ours)
var pebble_material := ShaderMaterial.new()  # loose pebbles: pale, hardly any moss
var rock_sites: Array[Vector3] = []    # x, footprint radius, z
var rock_cells := {}                   # 16 m cell -> indices into rock_sites
var boulder_meshes: Array[ArrayMesh] = []  # three kinds, two of each; the last two are bedded slabs
var pebble_meshes: Array[ArrayMesh] = []
var scree_meshes: Array[ArrayMesh] = []
var cobbles := {}                      # 48 m cell -> [[pose, mesh]], drawn without collision
var counts := {"towers": 0, "boulders": 0, "cobbles": 0, "wall_triangles": 0, "scree": 0, "outcrops": 0}

func setup(game) -> void:
	g = game
	rng.seed = int(g.world_seed) ^ 0x4b415253
	material.shader = preload("res://world/limestone.gdshader")
	model_material.shader = material.shader
	model_material.set_shader_parameter("from_model", true)
	# v9 (owner: heavy overgrowth): thicker moss on boulders, towers and cliff tops (pebbles stay mostly bare).
	material.set_shader_parameter("moss_amount", 1.6)
	model_material.set_shader_parameter("moss_amount", 1.6)
	pebble_material.shader = material.shader
	pebble_material.set_shader_parameter("moss_amount", 0.15)
	pebble_material.set_shader_parameter("pattern", 3.0)
	for stone in [material, model_material, pebble_material]:
		g.paint_ground(stone)
	for i in range(6):
		boulder_meshes.append(RockMesh.boulder(int(g.world_seed)+i*977, i/2))
	for i in range(3):
		pebble_meshes.append(RockMesh.pebbles(int(g.world_seed)+i*311+5))
	for i in range(4):
		var chips := RandomNumberGenerator.new()
		chips.seed = int(g.world_seed)+i*131+11
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		RockMesh.chip(st, chips, Vector3.ZERO, Vector3(1.1, 0.75, 0.9), 1, 8, 0.0, -0.6)
		scree_meshes.append(st.commit())
	for key in g.flora:
		var model = g.flora[key]
		if model is ArrayMesh:
			for i in model.get_surface_count():
				var mat = model.surface_get_material(i)
				if mat and mat.resource_name in ["Stone", "Rock"]:
					model.surface_set_material(i, model_material)

# ---- Reserved ground ----

var convex_shapes := {}

func reserve(p: Vector3, radius: float) -> void:
	rock_sites.append(Vector3(p.x, radius, p.z))
	var cell := Vector2i(floori(p.x/16.0), floori(p.z/16.0))
	var reach := ceili(radius/16.0)
	for x in range(-reach, reach+1):
		for z in range(-reach, reach+1):
			var key := cell+Vector2i(x, z)
			if not rock_cells.has(key):
				rock_cells[key] = []
			rock_cells[key].append(rock_sites.size()-1)

# Inside the footprint of a tower or a story site (plus margin).
func in_rock(p: Vector3, margin := 0.0) -> bool:
	var key := Vector2i(floori(p.x/16.0), floori(p.z/16.0))
	for i in rock_cells.get(key, []):
		var s: Vector3 = rock_sites[i]
		if Vector2(p.x-s.x, p.z-s.z).length() < s.y+margin:
			return true
	return false

func site_ok(p: Vector3, radius: float) -> bool:
	if g.coast_depth(p) < radius+25.0 or g.freshwater_distance(p) < radius+8.0 or g.reserved_lowland(p):
		return false
	for landmark in [Vector3.ZERO, g.field, g.tree, g.cave, g.radio, g.dock]:
		if Vector2(p.x-landmark.x, p.z-landmark.z).length() < radius+(70.0 if landmark == Vector3.ZERO else 40.0):
			return false
	if p.dot(g.axis) < 170.0 and absf(p.dot(g.side)) < radius+28.0:
		return false  # keep the rescue corridor open
	if g.on_cliff_approach(p) or g.near_jungle_bridge(p, radius+8.0) or not g.tree_clearance(p, radius+3.0):
		return false
	for k in range(9):
		var q: Vector3 = p if k == 8 else p+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*(radius+4.0)
		if g.on_forest_walk(q) or g.coast_depth(q) < 8.0:
			return false
	for s in rock_sites:
		if Vector2(p.x-s.x, p.z-s.z).length() < radius+s.y+9.0:
			return false
	if g.fall_height > 0.0 and g.plateau_weight(p) > 0.02 and g.plateau_weight(p) < 0.98:
		return false
	return true

func foot_height(p: Vector3, radius: float) -> float:
	var y: float = g.ground_surface_height(p)
	for k in range(10):
		var q := p+Vector3(cos(k*TAU/10.0), 0, sin(k*TAU/10.0))*radius*0.92
		y = minf(y, g.ground_surface_height(q))
	return y

# ---- Towers and sea stacks ----

# A few giant landmark towers to navigate by (owner's choice), standing in the highlands, 120 m apart.
func place_karst() -> void:
	var wanted := rng.randi_range(3, 5)
	var tries := 0
	while counts.towers < wanted and tries < 1400:
		tries += 1
		var p: Vector3 = g.axis*rng.randf_range(-1100.0, 1100.0)+g.side*rng.randf_range(-1100.0, 1100.0)
		if g.gen.weight(p, g.gen.HIGH) < 0.45 or tries < 900 and g.gen.slope_at(p) > 0.5:
			continue
		var radius := rng.randf_range(13.0, 22.0)
		var height := rng.randf_range(60.0, 120.0)
		if not site_ok(p, radius):
			continue
		var spread := true
		for s in rock_sites:
			if Vector2(p.x-s.x, p.z-s.z).length() < 120.0:
				spread = false
		if not spread:
			continue
		p.y = foot_height(p, radius*1.3)-0.3
		var lean := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))*radius*0.25
		add_tower(p, radius*0.9, height, lean)
		reserve(p, radius*1.3)
		g.tree_sites.append(Vector3(p.x, radius*1.3+1.5, p.z))
		counts.towers += 1
	place_sea_stacks()

# One sculpted tower with stacked convex collision (so nobody can end up inside it), shrubs on its crown
# and ledges, and moss curtains hanging down its faces.
func add_tower(p: Vector3, radius: float, height: float, lean: Vector2) -> void:
	var made: Dictionary = RockMesh.tower(rng.randi(), height, radius, lean)
	var view := MeshInstance3D.new()
	view.mesh = made.mesh
	view.material_override = material
	view.position = p
	view.visibility_range_end = 2500.0  # seen from anywhere on the island
	view.add_to_group("rocks")
	g.add_child(view)
	var body := StaticBody3D.new()
	body.position = p
	for hull in made.hulls:
		var hit := CollisionShape3D.new()
		var shape := ConvexPolygonShape3D.new()
		shape.points = hull
		hit.shape = shape
		body.add_child(hit)
	g.add_child(body)
	var growth := {}  # model -> poses
	var crown := p.y+height*0.97
	for ledge in made.ledges:
		var at: Vector3 = p+ledge
		var out := Vector3(ledge.x-lean.x, 0, ledge.z-lean.y).normalized()
		var kind := ""
		var size := 1.0
		var turn := Basis(Vector3.UP, rng.randf()*TAU)
		if at.y >= crown:
			if rng.randf() < 0.3:
				kind = "Windswept Coastal Tree distant"
				size = rng.randf_range(0.25, 0.5)
			else:
				kind = ["Windbreak Scrub", "Stone Heather", "Windbreak Scrub - spreading"][rng.randi()%3]
				size = rng.randf_range(1.1, 2.4)
		elif rng.randf() < 0.5:
			kind = "Trailing Moss Curtain" if rng.randf() < 0.65 else "Hanging Root Veil"
			size = rng.randf_range(1.0, 2.2)
			if out.length_squared() > 0.5:
				turn = Basis.looking_at(-out, Vector3.UP)
			at += out*0.35
		else:
			kind = ["Windbreak Scrub", "Stone Heather - spreading"][rng.randi()%2]
			size = rng.randf_range(0.8, 1.5)
		if not g.flora.has(kind):
			continue
		if not growth.has(kind):
			growth[kind] = []
		growth[kind].append(Transform3D(turn.scaled(Vector3.ONE*size), at))
	for kind in growth:
		batch(g.flora[kind], growth[kind], null, 900.0, true)

# Limestone stacks in the shallows off the highland coasts (Ha Long style): 3-6 of them, 20-55 m tall,
# clear of the lagoon's channel, the dock and each other.
func place_sea_stacks() -> void:
	counts["stacks"] = 0
	var wanted := rng.randi_range(3, 6)
	var tries := 0
	while counts.stacks < wanted and tries < 3000:
		tries += 1
		var p: Vector3 = g.axis*rng.randf_range(-1200.0, 1200.0)+g.side*rng.randf_range(-1200.0, 1200.0)
		var depth: float = g.coast_depth(p)
		if depth > -8.0 or depth < -45.0 or (tries < 2400 and highland_near(p) < 0.25):  # off the highland coasts
			continue
		var bed: float = g.elevation(p)
		if bed < -9.0 or bed > -1.6:
			continue
		var w = g.water
		if w.lagoon_on and absf((p-w.lagoon_center).dot(w.lagoon_along)-w.channel_b) < 30.0 and (p-w.lagoon_center).dot(w.lagoon_out) > 0.0:
			continue
		if Vector2(p.x-g.dock.x, p.z-g.dock.z).length() < 80.0:
			continue
		var radius := rng.randf_range(5.5, 9.5)
		var close := false
		for s in rock_sites:
			if Vector2(p.x-s.x, p.z-s.z).length() < radius+s.y+40.0:
				close = true
		if close:
			continue
		var height := rng.randf_range(20.0, 48.0)
		var lean := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))*radius*0.3
		add_tower(Vector3(p.x, bed-0.5, p.z), radius, height-bed, lean)
		reserve(Vector3(p.x, bed, p.z), radius*1.4)
		counts.stacks += 1

# World v7: the strongest highland weight within about 90 m (sea stacks stand off the highland coasts).
func highland_near(p: Vector3) -> float:
	var best := 0.0
	for k in range(8):
		for r in [45.0, 90.0]:
			best = maxf(best, g.gen.weight(p+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*r, g.gen.HIGH))
	return best

# ---- Boulders and pebbles ----

func add_cobble(p: Vector3, size: float, flat := 0.55) -> void:
	var key := Vector2i(floori(p.x/48.0), floori(p.z/48.0))
	if not cobbles.has(key):
		cobbles[key] = []
	var slab := flat < 0.4  # a single flat stone rather than a handful of pebbles
	var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3(size*rng.randf_range(0.8, 1.3), size*(flat if slab else flat*1.5), size))
	var mesh: ArrayMesh = boulder_meshes[4+rng.randi()%2] if slab else pebble_meshes[rng.randi()%pebble_meshes.size()]
	if g.trails.on_floor(p):  # (after the draws, so the other stones stay where they were)
		return
	cobbles[key].append([Transform3D(basis, p), mesh])
	counts.cobbles += 1

func add_boulder(p: Vector3, size: float, solid: bool) -> void:
	if in_rock(p, size):
		return
	var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3(size*rng.randf_range(0.9, 1.35), size*rng.randf_range(0.8, 1.1), size))
	var mesh: ArrayMesh = boulder_meshes[rng.randi()%boulder_meshes.size()]
	# v9 (owner: rocks should feel solid): bedded deeper and tilted with the slope, not perched on it.
	var dx: float = g.ground_surface_height(p+Vector3(1.5, 0, 0))-g.ground_surface_height(p-Vector3(1.5, 0, 0))
	var dz: float = g.ground_surface_height(p+Vector3(0, 0, 1.5))-g.ground_surface_height(p-Vector3(0, 0, 1.5))
	var slope_normal := Vector3(-dx/3.0, 1.0, -dz/3.0).normalized()
	basis = Basis(Quaternion(Vector3.UP, Vector3.UP.slerp(slope_normal, 0.7).normalized()))*basis
	var pose := Transform3D(basis, p-Vector3.UP*size*0.32)
	# Drawn from a per-cell MultiMesh (flush_boulders); only its collision is a node.
	if boulders_flushed:
		batch(mesh, [pose], material, 260.0, true)
	else:
		var key := Vector2i(floori(p.x/64.0), floori(p.z/64.0))
		if not boulders.has(key):
			boulders[key] = []
		boulders[key].append([pose, mesh])
	if solid and size > 1.1:
		add_rock_collision(mesh, pose)
	counts.boulders += 1

func near_fall(p: Vector3, margin := 1.4) -> bool:
	var q := Vector2(p.x, p.z)
	for f in g.gen.falls:
		var a := Vector2(f.top.x, f.top.z)
		var b := Vector2(f.foot.x, f.foot.z)
		if q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < float(f.width)*0.5+margin:
			return true
	return false

var fords: Array = []  # river crossings kept clear of rock (World v7: from the generator's rivers)

func keep_open(p: Vector3) -> bool:
	if g.on_ridge_path(p,6) or g.on_forest_walk(p) or g.near_jungle_bridge(p, 6.0):
		return true
	if fords.is_empty():
		fords = g.river_points([0.52])
	for crossing in fords:
		if Vector2(p.x-crossing.x, p.z-crossing.z).length() < 16.0:
			return true
	return Vector2(p.x-g.dock.x, p.z-g.dock.z).length() < 14.0

# Stone along every watercourse and shore: cobble beds you can see through clear water, pebble
# beaches on alternate banks, mossy boulders sitting half in the water, and big ones on the banks.
func dress_water() -> void:
	var stations: Array = []  # [centre, across, half_width, water_y]
	for r in g.gen.rivers:  # World v7: every generator river wide enough to read, a station every ~10 m
		var pts: PackedVector3Array = r.points
		var widths: PackedFloat32Array = r.widths
		var since := 10.0
		for k in range(1, pts.size()-1):
			since += Vector2(pts[k].x-pts[k-1].x, pts[k].z-pts[k-1].z).length()
			if since < 10.0 or widths[k] < 5.0:
				continue
			since = 0.0
			var along := Vector3(pts[k+1].x-pts[k-1].x, 0, pts[k+1].z-pts[k-1].z).normalized()
			var run: float = maxf(Vector2(pts[k+1].x-pts[k-1].x, pts[k+1].z-pts[k-1].z).length(), 0.5)
			stations.append([Vector3(pts[k].x, 0, pts[k].z), along.cross(Vector3.UP), widths[k]*0.5, pts[k].y, (pts[k-1].y-pts[k+1].y)/run])
	var beach_side := 1.0
	for n in range(stations.size()):
		var st: Array = stations[n]
		var centre: Vector3 = st[0]
		var across: Vector3 = st[1]
		var half: float = st[2]
		if n%7 == 0:
			beach_side = -beach_side
		if keep_open(centre):
			continue
		for j in range(10):
			var off := rng.randf_range(-half, half)*0.9
			var q := centre+across*off+Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)).slide(across)
			q.y = g.ground_surface_height(q)
			add_cobble(q, rng.randf_range(0.12, 0.34))
		# Rapids (owner, round 2): on steep reaches and in highland gorges, boulders stand in the water.
		var rate: float = st[4]
		if rate > 0.03 or g.gen.weight(centre, g.gen.HIGH) > 0.5:
			for j in range(rng.randi_range(1, 3)):
				var q: Vector3 = centre+across*rng.randf_range(-half, half)*0.7
				q.y = g.ground_surface_height(q)
				add_boulder(q, rng.randf_range(0.8, 1.7), true)
		for bank in [-1.0, 1.0]:
			var edge: Vector3 = centre+across*bank*(half+rng.randf_range(0.5, 3.5))
			edge.y = g.ground_surface_height(edge)
			if keep_open(edge) or g.coast_depth(edge) < 4.0:
				continue
			if bank == beach_side:
				for j in range(9):
					var q: Vector3 = edge+across*bank*rng.randf_range(-2.5, 3.5)+Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)).slide(across)
					q.y = g.ground_surface_height(q)
					add_cobble(q, rng.randf_range(0.14, 0.42))
			elif rng.randf() < 0.6:
				add_boulder(edge, rng.randf_range(0.7, 2.3), true)
			if rng.randf() < 0.18:
				var slab: Vector3 = centre+across*bank*half*rng.randf_range(0.3, 0.7)
				slab.y = g.ground_surface_height(slab)
				add_cobble(slab, rng.randf_range(0.9, 1.6), 0.28)
	# Lakes and marsh shores: rock rims broken by pebble beaches.
	for i in range(g.swamps.size()):
		var centre: Vector3 = g.swamps[i]
		var size: Vector2 = g.basin_sizes[i]
		var stations_n := int(clampf((size.x+size.y)*0.9, 18.0, 90.0))
		var beach_from := rng.randf()*TAU
		for k in range(stations_n):
			var a := TAU*k/stations_n+rng.randf_range(-0.05, 0.05)
			var dir := Vector3(cos(a), 0, sin(a))
			var rim: float = g.shore_scale(i, a)*rng.randf_range(0.98, 1.12)
			var q := centre+Vector3(dir.x*size.x, 0, dir.z*size.y)*rim
			q.y = g.ground_surface_height(q)
			if keep_open(q) or g.coast_depth(q) < 4.0:
				continue
			var in_beach := fposmod(a-beach_from, TAU) < 1.1 or fposmod(a-beach_from-PI, TAU) < 0.7
			if in_beach:
				for j in range(6):
					var c: Vector3 = q+Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2.5, 2.5))
					c.y = g.ground_surface_height(c)
					add_cobble(c, rng.randf_range(0.14, 0.4))
			elif rng.randf() < 0.55:
				add_boulder(q, rng.randf_range(0.8, 2.6), true)
	# v9: wherever a stream steps down a metre or more between neighbouring cells (a cascade without a
	# waterfall curtain), boulders break the falling water. Drawn from their own seed, and the shared rng is
	# put back afterwards, so nothing placed later changes.
	var saved := rng.state
	rng.seed = int(g.world_seed)+5153
	var gen = g.gen
	var n: int = gen.N
	for i in range(n+1, n*n-n-1):
		if gen.water_kind[i] != gen.RIVER:
			continue
		for o in [1, n]:
			var j: int = i+o
			if gen.water_kind[j] == 0 or absf(gen.water_level[i]-gen.water_level[j]) < 1.0 or rng.randf() > 0.7:
				continue
			var a: Vector2 = gen.cell_pos(i%n, i/n)
			var b: Vector2 = gen.cell_pos(j%n, j/n)
			var q := Vector3(lerpf(a.x, b.x, 0.5)+rng.randf_range(-1.6, 1.6), 0, lerpf(a.y, b.y, 0.5)+rng.randf_range(-1.6, 1.6))
			if keep_open(q) or near_fall(q, 2.0):
				continue
			q.y = g.ground_surface_height(q)
			add_boulder(q, rng.randf_range(0.6, 1.25), true)
	rng.state = saved

# ---- Cliff walls ----
# Wherever the terrain is steep enough to be cliff, a shell of layered limestone follows it: the ground
# is cut into beds at island-wide heights (gently warped), and each bed is pushed out into a near-vertical
# face with a ledge above it, broken into jointed blocks. Where the slope eases, the shell sinks into the
# ground. Beds line up across the whole island because they are measured in world height.

const WALL_FROM := 1.1   # grade (rise per metre) where rock starts to show, about 48 degrees
const WALL_FULL := 1.65  # and where it stands out fully, about 59 degrees

var beds := PackedFloat32Array()
var warp := FastNoiseLite.new()
var joints := FastNoiseLite.new()
var corners := {}  # Vector2i (1 m grid) -> [position, downhill, grade, weight, bed coordinate]

func corner(x: int, z: int) -> Array:
	var key := Vector2i(x, z)
	if corners.has(key):
		return corners[key]
	var p := Vector3(x, 0, z)
	p.y = g.ground_surface_height(p)
	var dx: float = g.ground_surface_height(p+Vector3(1.6, 0, 0))-g.ground_surface_height(p-Vector3(1.6, 0, 0))
	var dz: float = g.ground_surface_height(p+Vector3(0, 0, 1.6))-g.ground_surface_height(p-Vector3(0, 0, 1.6))
	var grad := Vector2(dx, dz)/3.2
	var steep := grad.length()
	var weight := smoothstep(WALL_FROM, WALL_FULL, steep)
	if weight > 0.0 and (keep_open(p) or in_rock(p, 2.0) or near_fall(p) or on_climb(p) or g.water.too_deep(p) or g.freshwater_distance(p) < 0.3):
		weight = 0.0
	var out := Vector3(-grad.x, 0, -grad.y).normalized()
	var found := [p, out, steep, weight, p.y+warp.get_noise_2d(p.x, p.z)*2.2]
	corners[key] = found
	return found

# The story's rope climbs run straight up a face; the rock keeps clear of them.
func on_climb(p: Vector3) -> bool:
	if g.story == null:
		return false
	var q := Vector2(p.x, p.z)
	for rope in g.story.ropes:
		var a := Vector2(rope[0].x, rope[0].z)
		var b := Vector2(rope[1].x, rope[1].z)
		if q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < 3.2:
			return true
	return false

# Where a point of the terrain goes when it belongs to bed `k`.
func bed_point(v: Array, k: int) -> Vector3:
	var p: Vector3 = v[0]
	var thick := beds[k+1]-beds[k]
	var jut := 0.12+0.34*(joints.get_noise_3d(p.x, k*37.0, p.z)*0.5+0.5)
	var move := clampf((float(v[4])-(beds[k]+thick*0.4))/maxf(float(v[2]), 1.4)+jut, -0.7, 1.15)
	var weight: float = v[3]
	return p+(v[1] as Vector3)*(move*weight-(1.0-weight)*0.4)

func mix_corner(a: Array, b: Array, t: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector3).lerp(b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t), lerpf(a[4], b[4], t)]

# The part of a polygon on one side of bed height `level` (above it when side = 1, below when -1).
func clip(poly: Array, level: float, side: float) -> Array:
	var kept: Array = []
	for i in range(poly.size()):
		var a: Array = poly[i]
		var b: Array = poly[(i+1)%poly.size()]
		var da: float = (a[4]-level)*side
		var db: float = (b[4]-level)*side
		if da >= 0.0:
			kept.append(a)
		if (da > 0.0 and db < 0.0) or (da < 0.0 and db > 0.0):
			kept.append(mix_corner(a, b, da/(da-db)))
	return kept

func wall_triangle(st: SurfaceTool, points: Array, want: Vector3, shades: Array) -> void:
	var a: Vector3 = points[0]
	var n: Vector3 = (points[1]-a).cross(points[2]-a)
	if n.length_squared() < 1e-8:
		return
	var order := [0, 1, 2]
	if n.dot(want) > 0.0:  # Godot's front faces are clockwise
		order = [0, 2, 1]
	else:
		n = -n
	n = n.normalized()
	for i in order:
		st.set_normal(n)
		st.set_color(Color(shades[i], 1.0, 0.0, 1.0))
		st.add_vertex(points[i])
	counts.wall_triangles += 1

func skin_steep() -> void:
	var levels := RandomNumberGenerator.new()
	levels.seed = int(g.world_seed) ^ 0x5354524154
	beds.append(-30.0)
	while beds[beds.size()-1] < 190.0:
		beds.append(beds[beds.size()-1]+(levels.randf_range(2.2, 3.4) if levels.randf() < 0.3 else levels.randf_range(0.8, 1.9)))
	warp.seed = int(g.world_seed)+61
	warp.frequency = 0.035
	joints.seed = int(g.world_seed)+67
	joints.noise_type = FastNoiseLite.TYPE_CELLULAR
	joints.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	joints.frequency = 0.42
	var talus := RandomNumberGenerator.new()
	talus.seed = int(g.world_seed) ^ 0x54414c5553
	var scree := {}
	var walls := {}  # 64 m cell -> SurfaceTool
	var solids := {}  # 64 m cell -> StaticBody3D
	for tile in g.height_tiles:
		var heights: PackedFloat32Array = g.height_tiles[tile]
		for cz in range(64):
			for cx in range(64):
				var i := cz*65+cx
				var a := heights[i]
				var b := heights[i+1]
				var c := heights[i+65]
				var d := heights[i+66]
				if maxf(maxf(a, b), maxf(c, d))-minf(minf(a, b), minf(c, d)) < 1.9:
					continue
				var x0: int = tile.x*128+cx*2
				var z0: int = tile.y*128+cz*2
				if g.coast_depth(Vector3(x0+1, 0, z0+1)) < -1.0:
					continue
				var cell := Vector2i(floori(x0/64.0), floori(z0/64.0))
				for sz in range(2):
					for sx in range(2):
						var v00 := corner(x0+sx, z0+sz)
						var v10 := corner(x0+sx+1, z0+sz)
						var v01 := corner(x0+sx, z0+sz+1)
						var v11 := corner(x0+sx+1, z0+sz+1)
						for face in [[v00, v10, v01], [v10, v11, v01]]:
							if maxf(maxf(face[0][3], face[1][3]), face[2][3]) < 0.04:
								continue
							if not walls.has(cell):
								var made := SurfaceTool.new()
								made.begin(Mesh.PRIMITIVE_TRIANGLES)
								walls[cell] = made
							wall_face(walls[cell], face, cell, solids)
						# Fallen rock: below the steep faces, where the ground levels out.
						if v00[3] > 0.6 and talus.randf() < 0.16:
							var at: Vector3 = v00[0]+(v00[1] as Vector3)*talus.randf_range(1.5, 6.5)+Vector3(talus.randf_range(-1, 1), 0, talus.randf_range(-1, 1))
							at.y = g.ground_surface_height(at)
							if g.ground_grade(at) < 0.95 and stone_ground(at, 1.0):
								add_scree(scree, talus, at, 0.2+pow(talus.randf(), 2.5)*1.3)
	for cell in walls:
		var view := MeshInstance3D.new()
		view.mesh = walls[cell].commit()
		view.material_override = material
		view.visibility_range_end = 900.0
		view.add_to_group("rocks")
		g.add_child(view)
	flush(scree, 150.0, true)
	corners.clear()

# One 1 m terrain triangle, cut into beds; the cut edges get ledges.
func wall_face(st: SurfaceTool, face: Array, cell: Vector2i, solids: Dictionary) -> void:
	var low := minf(minf(face[0][4], face[1][4]), face[2][4])
	var high := maxf(maxf(face[0][4], face[1][4]), face[2][4])
	var k := maxi(beds.bsearch(low)-1, 0)
	var out: Vector3 = ((face[0][1] as Vector3)+(face[1][1] as Vector3)+(face[2][1] as Vector3)).normalized()
	while k+2 < beds.size() and beds[k] < high:
		var poly := clip(clip(face, beds[k], 1.0), beds[k+1], -1.0)
		if poly.size() >= 3:
			var moved: Array[Vector3] = []
			var shade: Array[float] = []
			for v in poly:
				moved.append(bed_point(v, k))
				shade.append(lerpf(0.62, 1.0, smoothstep(0.0, 0.55, (v[4]-beds[k])/(beds[k+1]-beds[k]))))
			for j in range(1, poly.size()-1):
				wall_triangle(st, [moved[0], moved[j], moved[j+1]], out+Vector3.UP*0.5, [shade[0], shade[j], shade[j+1]])
			wall_solid(poly, moved, out, cell, solids)
			# The ledge where this bed meets the one above (or an overhang, if the upper one juts further).
			if beds[k+1] < high:
				var edge: Array = poly.filter(func(v: Array) -> bool: return absf(v[4]-beds[k+1]) < 0.001)
				if edge.size() >= 2:
					var a0 := bed_point(edge[0], k)
					var b0 := bed_point(edge[1], k)
					var a1 := bed_point(edge[0], k+1)
					var b1 := bed_point(edge[1], k+1)
					var facing := Vector3.UP if (a0+b0-a1-b1).dot(out) >= 0.0 else Vector3.DOWN
					wall_triangle(st, [a0, b0, b1], facing+out*0.05, [1.0, 1.0, 0.7])
					wall_triangle(st, [a0, b1, a1], facing+out*0.05, [1.0, 0.7, 0.7])
		k += 1

# Convex collision for the parts of a wall a walker can reach, so nobody sees into the rock from its foot.
func wall_solid(poly: Array, moved: Array[Vector3], out: Vector3, cell: Vector2i, solids: Dictionary) -> void:
	var jut := 0.0
	var mid := Vector3.ZERO
	for i in range(poly.size()):
		jut = maxf(jut, (moved[i]-(poly[i][0] as Vector3)).dot(out))
		mid += poly[i][0]
	mid /= poly.size()
	if jut < 0.3:
		return
	var below := mid+out*2.6
	if mid.y-g.ground_surface_height(below) > 4.2 or g.ground_grade(below) > 1.15:
		return
	var points := PackedVector3Array(moved)
	for v in poly:
		points.append((v[0] as Vector3)-out*0.4)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var hit := CollisionShape3D.new()
	hit.shape = shape
	if not solids.has(cell):
		var body := StaticBody3D.new()
		g.add_child(body)
		solids[cell] = body
	solids[cell].add_child(hit)

# ---- Loose rock ----

# One angular fallen stone (or, past 0.8 m, a solid boulder).
func add_scree(into: Dictionary, own: RandomNumberGenerator, p: Vector3, size: float) -> void:
	var mesh: ArrayMesh = boulder_meshes[own.randi()%boulder_meshes.size()] if size > 0.8 else scree_meshes[own.randi()%scree_meshes.size()]
	var tilt := Basis(Vector3.UP, own.randf()*TAU)*Basis(Vector3.RIGHT, own.randf_range(-0.35, 0.35))
	var pose := Transform3D(tilt.scaled(Vector3(size*own.randf_range(0.8, 1.35), size*own.randf_range(0.65, 1.05), size)), p+Vector3.UP*size*0.12)
	var key := Vector2i(floori(p.x/64.0), floori(p.z/64.0))
	if not into.has(key):
		into[key] = []
	into[key].append([pose, mesh])
	if size > 0.8:
		add_rock_collision(mesh, pose)
	counts.scree += 1

# Rock across the whole island (owner's v8 choice: more rock work everywhere): outcrops on the highlands
# and plains, mossy stones in the forest, loose rock on steep ground and above the beaches.
func scatter_stones() -> void:
	var own := RandomNumberGenerator.new()
	own.seed = int(g.world_seed) ^ 0x53544f4e45
	var loose := {}
	var step := 19.0
	var x := -1000.0
	while x < 1000.0:
		var z := -1000.0
		while z < 1000.0:
			var p := Vector3(x+own.randf_range(-8, 8), 0, z+own.randf_range(-8, 8))
			z += step
			var depth: float = g.coast_depth(p)
			if depth < 1.5:
				continue
			p.y = g.ground_surface_height(p)
			var steep: float = g.ground_grade(p)
			var high: float = g.gen.weight(p, g.gen.HIGH)
			var grass: float = g.gen.weight(p, g.gen.GRASS)
			var wood: float = g.gen.weight(p, g.gen.FOREST)
			var shore := depth < 14.0
			var outcrop := high*0.42+grass*0.1+wood*0.14+(0.12 if shore else 0.0)+(0.2 if steep > 0.45 else 0.0)
			var stones := high*0.5+grass*0.22+wood*0.28+(0.45 if shore else 0.0)+(0.5 if steep > 0.45 else 0.0)
			if own.randf() < outcrop and steep < 0.9:
				var size := own.randf_range(1.2, 2.2)+(own.randf_range(0.4, 1.6) if high > 0.5 else 0.0)
				if stone_ground(p, size+1.0) and g.tree_clearance(p, size+0.8):
					# A leaning stack: one big stone, one or two smaller against it, chips round the foot.
					add_boulder(p, size, true)
					for n in range(own.randi_range(1, 2)):
						var a := own.randf()*TAU
						var q := p+Vector3(cos(a), 0, sin(a))*size*own.randf_range(0.9, 1.3)
						q.y = g.ground_surface_height(q)
						if stone_ground(q, size*0.6) and g.tree_clearance(q, size*0.6):
							add_boulder(q, size*own.randf_range(0.45, 0.65), true)
					for n in range(own.randi_range(3, 7)):
						var a := own.randf()*TAU
						var q := p+Vector3(cos(a), 0, sin(a))*(size*1.3+own.randf_range(0.2, 3.0))
						q.y = g.ground_surface_height(q)
						if stone_ground(q, 0.5):
							add_scree(loose, own, q, own.randf_range(0.14, 0.5))
					counts.outcrops += 1
			if own.randf() < stones:
				var heart := p+Vector3(own.randf_range(-7, 7), 0, own.randf_range(-7, 7))
				for n in range(own.randi_range(2, 7)):
					var q := heart+Vector3(own.randf_range(-3.5, 3.5), 0, own.randf_range(-3.5, 3.5))
					q.y = g.ground_surface_height(q)
					if stone_ground(q, 0.8):
						add_scree(loose, own, q, 0.12+pow(own.randf(), 2.0)*0.55)
		x += step
	flush(loose, 110.0, false)

func stone_ground(p: Vector3, margin: float) -> bool:
	if g.coast_depth(p) < 0.8 or keep_open(p) or in_rock(p, margin) or on_climb(p) or g.trails.on(p, margin*0.5) or Vector2(p.x, p.z).length() < 18.0:
		return false
	for landmark in [g.field, g.tree, g.cave, g.radio, g.dock]:
		if Vector2(p.x-landmark.x, p.z-landmark.z).length() < margin+9.0:
			return false
	return g.freshwater_distance(p) > margin

# ---- Drawing ----

var boulders := {}  # 64 m cell -> [[pose, mesh]], drawn as MultiMeshes
var boulders_flushed := false

func add_rock_collision(mesh: ArrayMesh, pose: Transform3D) -> void:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	if not convex_shapes.has(mesh):
		convex_shapes[mesh] = mesh.create_convex_shape(true, false)
	hit.shape = convex_shapes[mesh]
	body.add_child(hit)
	body.transform = pose
	g.add_child(body)

# One MultiMesh for a list of poses of one mesh.
func batch(mesh: Mesh, poses: Array, override: Material, reach: float, shadows: bool) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = poses.size()
	var centre: Vector3 = poses[0].origin
	for i in range(poses.size()):
		var t: Transform3D = poses[i]
		t.origin -= centre
		many.set_instance_transform(i, t)
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = override
	view.position = centre
	view.visibility_range_end = reach
	view.visibility_range_end_margin = 8.0
	if not shadows:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(view)

func flush(cells: Dictionary, reach: float, shadows: bool, look: Material = null) -> void:
	for key in cells:
		var by_mesh := {}
		for entry in cells[key]:
			if not by_mesh.has(entry[1]):
				by_mesh[entry[1]] = []
			by_mesh[entry[1]].append(entry[0])
		for mesh in by_mesh:
			batch(mesh, by_mesh[mesh], look if look else material, reach, shadows)
	cells.clear()

func flush_boulders() -> void:
	boulders_flushed = true
	flush(boulders, 320.0, true)

func flush_cobbles() -> void:
	flush(cobbles, 110.0, false, pebble_material)
