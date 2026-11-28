extends RefCounted
# Karst rockwork for the island, built in code until the MODEL-LIST.md rock models arrive:
# limestone towers, domes and outcrops standing in the forest; mossy boulders, slabs and cobbles
# along every stream and shore; bedded cliff walls at the escarpments and the waterfall; and
# limestone blocks over any terrain steep enough to be cliff.
# The island calls place_karst() before planting trees (towers reserve their ground in tree_sites)
# and dress_water() / skin_steep() / cliff walls after the terrain exists.

var g  # the island (island.gd)
var rng := RandomNumberGenerator.new()
var material := ShaderMaterial.new()
var rock_sites: Array[Vector3] = []    # x, footprint radius, z
var rock_cells := {}                   # 16 m cell -> indices into rock_sites
var boulder_meshes: Array[ArrayMesh] = []
var cobbles := {}                      # 48 m cell -> Array[Transform3D], drawn without collision
var counts := {"towers": 0, "domes": 0, "outcrops": 0, "boulders": 0, "cobbles": 0, "blocks": 0}

func setup(game) -> void:
	g = game
	rng.seed = int(g.world_seed) ^ 0x4b415253
	material.shader = preload("res://world/limestone.gdshader")
	for i in range(6):
		boulder_meshes.append(boulder_mesh(i))
	# Unit block (1 m tall, about 1 m across) with flat top; scaled per instance over steep ground.

# ---- Mesh builders ----

# One triangle, wound so its front faces `want` (Godot's front faces are clockwise), with a flat normal.
func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, want: Vector3, foot_of: float) -> void:
	var n := (b-a).cross(c-a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(want) > 0.0:
		var t := b
		b = c
		c = t
	else:
		n = -n
	n = n.normalized()
	for p in [a, b, c]:
		st.set_normal(n)
		st.set_color(Color(0.0, clampf((p.y-foot_of)/2.0, 0.0, 1.0), 0.0, 1.0))
		st.add_vertex(p)

func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, foot_of: float) -> void:
	tri(st, a, b, c, want, foot_of)
	tri(st, a, c, d, want, foot_of)

# Stacked limestone beds around a jointed polygon. Every bed steps in or out a little, so the sides
# read as ledges and overhangs; `lean` slides the upper beds sideways; the top is a low mossy dome.
# dome_profile 0 = straight-sided tower, 1 = rounded dome.
func column_mesh(height: float, radius: float, sides: int, lean: Vector2, dome_profile: float, bed_min := 0.7, bed_max := 2.1, cap := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var joint: Array[float] = []
	for j in range(sides):
		joint.append(rng.randf_range(0.82, 1.14))
	var angles: Array[float] = []
	for j in range(sides):
		angles.append(TAU*(j+rng.randf_range(-0.28, 0.28))/sides)
	var top := height*(1.0-0.06*(1.0-dome_profile)) if cap else height
	var levels: Array[float] = [-height*0.08-0.6 if cap else -0.25]
	while levels.back() < top:
		levels.append(minf(levels.back()+rng.randf_range(bed_min, bed_max), top))
	if levels.size() < 3:
		levels = [levels[0], top*0.5, top]
	var rings: Array = []
	for k in range(levels.size()-1):
		var t := clampf(levels[k]/height, 0.0, 1.0)
		var taper := lerpf(1.0, 0.8, t)
		if dome_profile > 0.0:
			taper = lerpf(taper, sqrt(maxf(1.0-t*t, 0.04)), dome_profile)
		var step := rng.randf_range(0.9, 1.08)
		var centre := lean*t
		var ring := PackedVector3Array()
		for j in range(sides):
			var r := radius*taper*step*joint[j]*rng.randf_range(0.95, 1.05)
			ring.append(Vector3(centre.x+cos(angles[j])*r, 0.0, centre.y+sin(angles[j])*r))
		rings.append(ring)
	for k in range(rings.size()):
		var ring: PackedVector3Array = rings[k]
		var y0: float = levels[k]
		var y1: float = levels[k+1]
		var centre := Vector3.ZERO
		for p in ring:
			centre += p
		centre /= ring.size()
		for j in range(sides):
			var n := (j+1)%sides
			var a := ring[j]+Vector3.UP*y0
			var b := ring[n]+Vector3.UP*y0
			var out := (ring[j]+ring[n])*0.5-centre
			quad(st, a, b, b+Vector3.UP*(y1-y0), a+Vector3.UP*(y1-y0), out, 0.0)
		# The ledge (or overhang) where this bed meets the next.
		if k+1 < rings.size():
			var upper: PackedVector3Array = rings[k+1]
			# Ledges can twist (one corner steps out, the next in), so give them both faces.
			for j in range(sides):
				var n := (j+1)%sides
				for want in [Vector3.UP, Vector3.DOWN]:
					quad(st, ring[j]+Vector3.UP*y1, ring[n]+Vector3.UP*y1, upper[n]+Vector3.UP*y1, upper[j]+Vector3.UP*y1, want, 0.0)
	# Top: flat for blocks, otherwise a low, uneven crown of two shrinking rings and a peak.
	var last: PackedVector3Array = rings.back()
	var y: float = levels.back()
	var mid := Vector3.ZERO
	for p in last:
		mid += p
	mid /= last.size()
	if not cap:
		for j in range(sides):
			tri(st, last[j]+Vector3.UP*y, last[(j+1)%sides]+Vector3.UP*y, mid+Vector3.UP*y, Vector3.UP, 0.0)
		return st.commit()
	var prev := last
	for s in [0.8, 0.5]:
		var ring := PackedVector3Array()
		for p in prev:
			ring.append(mid+(p-mid)*(s/(0.8 if s < 0.6 else 1.0))*rng.randf_range(0.9, 1.08))
		var rise: float = radius*(0.07 if dome_profile < 0.5 else 0.06)*rng.randf_range(0.5, 1.4)
		for j in range(sides):
			var n := (j+1)%sides
			var a: Vector3 = prev[j]+Vector3.UP*y
			var b: Vector3 = prev[n]+Vector3.UP*y
			var out: Vector3 = (prev[j]+prev[n])*0.5-mid
			quad(st, a, b, ring[n]+Vector3.UP*(y+rise), ring[j]+Vector3.UP*(y+rise), out.normalized()+Vector3.UP*1.5, 0.0)
		prev = ring
		y += rise
	var peak := mid+Vector3.UP*(y+radius*0.03)
	for j in range(sides):
		tri(st, prev[j]+Vector3.UP*y, prev[(j+1)%sides]+Vector3.UP*y, peak, Vector3.UP, 0.0)
	return st.commit()

# Rounded, half-buried boulder with a flattened top; the noise seed makes each variant different.
func boulder_mesh(variant: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = int(g.world_seed)+variant*977
	noise.frequency = 1.6
	var sphere := SphereMesh.new()
	sphere.radial_segments = 16
	sphere.rings = 9
	var arrays := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	var flat := 0.12+0.08*(variant%3)
	for i in range(vertices.size()):
		var p := vertices[i]*2.0  # unit radius
		var chipped := 1.0+noise.get_noise_3dv(p)*0.28+noise.get_noise_3dv(p*3.1)*0.07
		p *= chipped
		p.y = minf(p.y, 1.0-flat+0.1*p.x)
		p.y = maxf(p.y, -0.8)
		vertices[i] = p*Vector3(1.0, 0.82, 1.0)
		colors.append(Color(0, clampf((vertices[i].y+0.35)/0.5, 0.0, 1.0), 0, 1))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(raw, 0)
	st.generate_normals()
	return st.commit()

# A bedded cliff wall along a line of foot points. `tops` are the absolute heights of the cliff top at
# each point, `out` the direction the face looks. Beds step in and out; the top folds back as a ledge
# so it sits on the terrain behind. Points with top <= foot leave a gap (a waterfall notch).
func cliff_wall(feet: PackedVector3Array, tops: PackedFloat32Array, out: Vector3, depth := 4.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := INF
	var high := -INF
	for i in range(feet.size()):
		low = minf(low, feet[i].y)
		high = maxf(high, tops[i])
	var levels: Array[float] = [low-1.2]
	while levels.back() < high:
		levels.append(levels.back()+rng.randf_range(0.6, 2.4))
	var shift: Array[float] = []
	for k in range(levels.size()):
		shift.append(rng.randf_range(-0.32, 0.32))
	# Joints: neighbouring columns move together in blocks of 2-4, so the face breaks into slabs.
	var joint: Array[float] = []
	var block_shift := 0.0
	for i in range(feet.size()):
		if i%rng.randi_range(2, 4) == 0:
			block_shift = rng.randf_range(-0.34, 0.34)
		joint.append(block_shift+rng.randf_range(-0.12, 0.12))
	for i in range(feet.size()-1):
		if tops[i] <= feet[i].y+0.3 or tops[i+1] <= feet[i+1].y+0.3:
			continue
		for k in range(levels.size()-1):
			var y0: float = levels[k]
			var y1: float = minf(levels[k+1], minf(tops[i], tops[i+1]))
			if y0 >= y1:
				break
			var a := Vector3(feet[i].x, y0, feet[i].z)+out*(shift[k]+joint[i])
			var b := Vector3(feet[i+1].x, y0, feet[i+1].z)+out*(shift[k]+joint[i+1])
			quad(st, a, b, Vector3(b.x, y1, b.z), Vector3(a.x, y1, a.z), out, low)
			if k+1 < levels.size()-1 and levels[k+1] < minf(tops[i], tops[i+1]):
				var a2 := Vector3(feet[i].x, y1, feet[i].z)+out*(shift[k+1]+joint[i])
				var b2 := Vector3(feet[i+1].x, y1, feet[i+1].z)+out*(shift[k+1]+joint[i+1])
				for want in [Vector3.UP, Vector3.DOWN]:
					quad(st, Vector3(a.x, y1, a.z), Vector3(b.x, y1, b.z), b2, a2, want, low)
		# Top ledge folding back over the terrain.
		var ta := minf(tops[i], tops[i+1])
		var k_top := levels.size()-1
		for k in range(levels.size()):
			if levels[k] >= ta:
				k_top = k
				break
		var s := shift[maxi(k_top-1, 0)]
		var a3 := Vector3(feet[i].x, tops[i], feet[i].z)+out*(s+joint[i])
		var b3 := Vector3(feet[i+1].x, tops[i+1], feet[i+1].z)+out*(s+joint[i+1])
		quad(st, a3, b3, b3-out*depth+Vector3.UP*0.25, a3-out*depth+Vector3.UP*0.25, Vector3.UP, low)
	return st.commit()

# ---- Placement ----

# convex: a solid hull (boulders, towers, stacks), so the player can never end up inside the rock; the
# hollow exact surface is kept only for shapes you walk into or along, like the waterfall's cliff wall.
var convex_shapes := {}

func add_rock_body(mesh: ArrayMesh, pose: Transform3D, solid := true, reach := 900.0, convex := false) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.transform = pose
	view.visibility_range_end = reach
	view.add_to_group("rocks")
	g.add_child(view)
	if solid:
		var body := StaticBody3D.new()
		var hit := CollisionShape3D.new()
		if convex:
			if not convex_shapes.has(mesh):
				convex_shapes[mesh] = mesh.create_convex_shape(true, false)
			hit.shape = convex_shapes[mesh]
		else:
			hit.shape = mesh.create_trimesh_shape()
		body.add_child(hit)
		body.transform = pose
		g.add_child(body)
	return view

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

# Inside the footprint of a tower, dome or outcrop (plus margin).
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

# Towers, domes and outcrops: mostly inside the forest and up in the karst uplands, never on a route.
func place_karst() -> void:
	# A few landmark towers to navigate by (owner's choice): at forest edges or up in the uplands,
	# never in the middle of a forest or out on the open plains.
	# World update: 4-7 towers of 60-120 m, standing in the karst core's valleys (or the uplands), 120 m apart,
	# so at least one is in view from most of the island.
	var wanted := {"towers": rng.randi_range(3, 5), "domes": 0, "outcrops": 0}  # World v7: a few giant towers, in the highlands
	for kind in ["towers", "domes", "outcrops"]:
		var tries := 0
		while counts[kind] < wanted[kind] and tries < 1400:
			tries += 1
			var p: Vector3 = g.axis*rng.randf_range(-1100.0, 1100.0)+g.side*rng.randf_range(-1100.0, 1100.0)
			var karst_core: float = g.gen.weight(p, g.gen.HIGH)-0.45  # World v7: towers stand in the highlands
			if karst_core < 0.0 or tries < 900 and g.gen.slope_at(p) > 0.5:
				continue
			var radius := 0.0
			var height := 0.0
			match kind:
				"towers":
					radius = rng.randf_range(13.0, 22.0)
					height = rng.randf_range(60.0, 120.0)
				"domes":
					radius = rng.randf_range(10.0, 15.0)
					height = rng.randf_range(8.0, 14.0)
				_:
					radius = rng.randf_range(2.6, 4.6)
					height = rng.randf_range(4.0, 8.0)
			if not site_ok(p, radius):
				continue
			var spread := true
			for s in rock_sites:
				if Vector2(p.x-s.x, p.z-s.z).length() < 120.0:
					spread = false
			if not spread:
				continue
			p.y = foot_height(p, radius)-0.3
			var lean := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))*(radius*0.25 if kind == "towers" else 0.3)
			var beds: Vector2 = {"towers": Vector2(0.8, 2.4), "domes": Vector2(1.0, 2.6), "outcrops": Vector2(0.45, 1.2)}[kind]
			var mesh := column_mesh(height, radius, 13 if kind != "outcrops" else 9, lean, 0.85 if kind == "domes" else (0.25 if kind == "outcrops" else 0.0), beds.x, beds.y)
			if kind=="towers":
				var name_key: String=["Karst Tower A","Karst Tower B"][counts.towers%2]
				var box: AABB=g.flora[name_key].get_aabb()
				var basis:=Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(radius*2/box.size.x,height/box.size.y,radius*2/box.size.z))
				# World update: limestone material and seen from anywhere on the island (2.5 km).
				add_rock_body(g.flora[name_key], Transform3D(basis,p), true, 2500.0, true)
			else:
				add_rock_body(mesh, Transform3D(Basis(Vector3.UP, rng.randf()*TAU), p))
			reserve(p, radius*1.08)
			g.tree_sites.append(Vector3(p.x, radius+1.5, p.z))
			counts[kind] += 1
	place_sea_stacks()

# World update: where the karst meets the sea, limestone stacks stand in the shallows offshore (Ha Long
# style): 3-6 of them, 20-55 m tall, off coasts next to the karst core, clear of the lagoon's channel,
# the dock and each other.
func place_sea_stacks() -> void:
	counts["stacks"] = 0
	var wanted := rng.randi_range(3, 6)
	var tries := 0
	while counts.stacks < wanted and tries < 3000:
		tries += 1
		var p: Vector3 = g.axis*rng.randf_range(-1200.0, 1200.0)+g.side*rng.randf_range(-1200.0, 1200.0)
		var depth: float = g.coast_depth(p)
		if depth > -8.0 or depth < -45.0 or (tries < 2400 and highland_near(p) < 0.25):  # World v7: off the highland coasts
			continue
		var bed: float = g.elevation(p)
		if bed < -9.0 or bed > -1.6:
			continue
		var w = g.water
		if w.lagoon_on and absf((p-w.lagoon_center).dot(w.lagoon_along)-w.channel_b) < 30.0 and (p-w.lagoon_center).dot(w.lagoon_out) > 0.0:
			continue
		if Vector2(p.x-g.dock.x, p.z-g.dock.z).length() < 80.0:
			continue
		var radius := rng.randf_range(7.0, 13.0)
		var close := false
		for s in rock_sites:
			if Vector2(p.x-s.x, p.z-s.z).length() < radius+s.y+40.0:
				close = true
		if close:
			continue
		var height := rng.randf_range(20.0, 55.0)
		var name_key: String = ["Karst Tower A", "Karst Tower B"][counts.stacks%2]
		var box: AABB = g.flora[name_key].get_aabb()
		var basis := Basis(Vector3.UP, rng.randf()*TAU)*Basis.from_scale(Vector3(radius*2/box.size.x, (height-bed)/box.size.y, radius*2/box.size.z))
		add_rock_body(g.flora[name_key], Transform3D(basis, Vector3(p.x, bed-0.5, p.z)), true, 2500.0, true)
		reserve(Vector3(p.x, bed, p.z), radius*1.08)
		counts.stacks += 1

func add_cobble(p: Vector3, size: float, flat := 0.55) -> void:
	var key := Vector2i(floori(p.x/48.0), floori(p.z/48.0))
	if not cobbles.has(key):
		cobbles[key] = []
	var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3(size*rng.randf_range(0.8, 1.3), size*flat, size))
	cobbles[key].append([Transform3D(basis, p), rng.randi()%boulder_meshes.size()])
	counts.cobbles += 1

func add_boulder(p: Vector3, size: float, solid: bool) -> void:
	if in_rock(p, size):
		return
	var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3(size*rng.randf_range(0.9, 1.4), size*rng.randf_range(0.75, 1.0), size))
	var mesh_index := rng.randi()%boulder_meshes.size()
	var pose := Transform3D(basis, p-Vector3.UP*size*0.22)
	# Speed pass: the rock is drawn from a per-cell MultiMesh (flush_boulders); only its collision is a node.
	if boulders_flushed:
		add_rock_body(boulder_meshes[mesh_index], pose, solid and size > 1.1, 260.0, true)
	else:
		var key := Vector2i(floori(p.x/64.0), floori(p.z/64.0))
		if not boulders.has(key):
			boulders[key] = []
		boulders[key].append([pose, mesh_index])
		if solid and size > 1.1:
			add_rock_collision(boulder_meshes[mesh_index], pose)
	counts.boulders += 1

func near_fall(p: Vector3) -> bool:
	if g.fall_height <= 0.0:
		return false
	return absf(p.dot(g.side)-g.fall_edge) < 9.0 and absf(p.dot(g.axis)-g.swamps[1].dot(g.axis)) < 52.0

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

# Limestone blocks over terrain steep enough to be cliff: the uplands, gorge sides and ridge flanks.
# Beds are drawn in world height, so neighbouring blocks line up into continuous strata.
func steepness(p: Vector3) -> float:
	var dx: float = g.ground_surface_height(p+Vector3(1.5, 0, 0))-g.ground_surface_height(p-Vector3(1.5, 0, 0))
	var dz: float = g.ground_surface_height(p+Vector3(0, 0, 1.5))-g.ground_surface_height(p-Vector3(0, 0, 1.5))
	return Vector2(dx, dz).length()/3.0

func skin_steep() -> void:
	var blocks := {}
	var step := 6.0
	var u := -1100.0
	while u < 1100.0:
		var v := -1100.0
		while v < 1100.0:
			var p: Vector3 = g.axis*(u+rng.randf_range(-2, 2))+g.side*(v+rng.randf_range(-2, 2))
			v += step
			if g.coast_depth(p) < 3.0:
				continue
			var h: float = g.ground_surface_height(p)
			var dx: float = g.ground_surface_height(p+Vector3(1.5, 0, 0))-g.ground_surface_height(p-Vector3(1.5, 0, 0))
			var dz: float = g.ground_surface_height(p+Vector3(0, 0, 1.5))-g.ground_surface_height(p-Vector3(0, 0, 1.5))
			var grad := Vector2(dx, dz)/3.0
			if grad.length() < 1.6 or keep_open(p) or near_fall(p) or in_rock(p, 5.0):  # (v7: and clear of story sites) only near-vertical faces (~58 degrees and up)
				continue
			var uphill := Vector3(grad.x, 0, grad.y).normalized()
			# Only where the cliff runs on to both sides, so no lone blocks stick out of a slope.
			var along := uphill.cross(Vector3.UP)
			if steepness(p+along*4.0) < 1.4 or steepness(p-along*4.0) < 1.4:
				continue
			# Exposed strata: the block's flat top sits level with the ground just uphill, its face
			# stands out of the slope, and its foot is buried in the ground below.
			var top: float = g.ground_surface_height(p+uphill*2.5)+0.15
			var bottom: float = g.ground_surface_height(p-uphill*3.0)-1.2
			var width := rng.randf_range(5.0, 8.0)
			var tall := maxf(top-bottom, 1.5)
			# Speed-pass fix (organic cliffs): irregular rounded rocks instead of boxes, turned and tilted a
			# little, sunk into the slope, sometimes with a second smaller one overlapping it.
			var key := Vector2i(floori(p.x/64.0), floori(p.z/64.0))
			if not blocks.has(key):
				blocks[key] = []
			for piece in range(2 if rng.randf() < 0.45 else 1):
				var s := 1.0 if piece == 0 else rng.randf_range(0.45, 0.7)
				var turn := Basis(Vector3.UP, rng.randf_range(-0.4, 0.4))*Basis(Vector3.RIGHT, rng.randf_range(-0.18, 0.18))
				var basis := (Basis.looking_at(-uphill, Vector3.UP)*turn).scaled(Vector3(width*s*rng.randf_range(0.85, 1.15), tall*s*rng.randf_range(0.95, 1.15), rng.randf_range(4.0, 6.0)*s))
				var shift: Vector3 = uphill.cross(Vector3.UP)*rng.randf_range(-2.0, 2.0)*float(piece)
				blocks[key].append([Transform3D(basis, Vector3(p.x, bottom+tall*s*0.5, p.z)+uphill*0.3+shift), rng.randi()%boulder_meshes.size()])
				counts.blocks += 1
		u += step
	for key in blocks:
		var by_mesh := {}
		for entry in blocks[key]:
			if not by_mesh.has(entry[1]):
				by_mesh[entry[1]] = []
			by_mesh[entry[1]].append(entry[0])
		for m in by_mesh:
			var poses: Array = by_mesh[m]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = boulder_meshes[m]
			batch.instance_count = poses.size()
			var centre: Vector3 = poses[0].origin
			for i in range(poses.size()):
				var t: Transform3D = poses[i]
				t.origin -= centre
				batch.set_instance_transform(i, t)
			var view := MultiMeshInstance3D.new()
			view.multimesh = batch
			view.material_override = material
			view.position = centre
			view.visibility_range_end = 520.0
			g.add_child(view)

var boulders := {}  # speed pass: 64 m cell -> [[pose, mesh index]], drawn as MultiMeshes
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

func flush_boulders() -> void:
	boulders_flushed = true
	for key in boulders:
		var by_mesh := {}
		for entry in boulders[key]:
			if not by_mesh.has(entry[1]):
				by_mesh[entry[1]] = []
			by_mesh[entry[1]].append(entry[0])
		for m in by_mesh:
			var poses: Array = by_mesh[m]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = boulder_meshes[m]
			batch.instance_count = poses.size()
			var centre: Vector3 = poses[0].origin
			for i in range(poses.size()):
				var t: Transform3D = poses[i]
				t.origin -= centre
				batch.set_instance_transform(i, t)
			var view := MultiMeshInstance3D.new()
			view.multimesh = batch
			view.material_override = material
			view.position = centre
			view.visibility_range_end = 300.0
			view.visibility_range_end_margin = 10.0
			g.add_child(view)
	boulders.clear()

func flush_cobbles() -> void:
	for key in cobbles:
		var by_mesh := {}
		for entry in cobbles[key]:
			if not by_mesh.has(entry[1]):
				by_mesh[entry[1]] = []
			by_mesh[entry[1]].append(entry[0])
		for m in by_mesh:
			var poses: Array = by_mesh[m]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = boulder_meshes[m]
			batch.instance_count = poses.size()
			var centre: Vector3 = poses[0].origin
			for i in range(poses.size()):
				var t: Transform3D = poses[i]
				t.origin -= centre
				batch.set_instance_transform(i, t)
			var view := MultiMeshInstance3D.new()
			view.multimesh = batch
			view.material_override = material
			view.position = centre
			view.visibility_range_end = 110.0
			view.visibility_range_end_margin = 8.0
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.add_child(view)
	cobbles.clear()

# World v7: the strongest highland weight within about 90 m (sea stacks stand off the highland coasts).
func highland_near(p: Vector3) -> float:
	var best := 0.0
	for k in range(8):
		for r in [45.0, 90.0]:
			best = maxf(best, g.gen.weight(p+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*r, g.gen.HIGH))
	return best
