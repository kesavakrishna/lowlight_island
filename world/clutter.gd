extends RefCounted
# What lies on the ground: rotten logs, branches, dead leaves and surface roots on the forest floor; dense reeds, lily
# pads and mangrove root spikes in the wetlands; driftwood, wreckage and shells along the beach. The models are the kit
# props/ground/ (the lily pads are built here). Batched per 48 m cell, with its own random draws.

const CELL := 48.0
const LOW := {"log_a": Vector2(1.9, 0.44), "log_b": Vector2(1.1, 0.38), "log_c": Vector2(2.3, 0.26), "log_d": Vector2(1.0, 0.5),
	"drift_a": Vector2(1.8, 0.36)}   # what you step over instead of walking through it: half its length, its height
const STEP_OVER := 16   # their collision layer: only the player meets it, no creature and no line of sight
const WALKABLE := deg_to_rad(48.0)   # the steepest ground the player walks up

var g
var rng := RandomNumberGenerator.new()
var logs: Array[Mesh] = []
var sticks: Array[Mesh] = []
var litter: Array[Mesh] = []
var roots: Array[Mesh] = []
var spikes: Array[Mesh] = []
var pads: Array[Mesh] = []
var batches := {}  # [mesh, cell] -> poses
var reaches := {}  # mesh -> draw distance
var low := {}      # mesh -> its LOW
var matter := ShaderMaterial.new()     # the kit's paint, for a thing that fades and gets wet
var counts := {"logs": 0, "sticks": 0, "litter": 0, "roots": 0, "reeds": 0, "lilies": 0, "spikes": 0, "beach": 0}

func build(game) -> void:
	g = game
	rng.seed = int(g.world_seed) ^ 0x434c5554
	matter.shader = preload("res://world/ground/debris.gdshader")
	matter.set_shader_parameter("paint", preload("res://props/ground/ground_color.jpg"))
	matter.set_shader_parameter("orm", preload("res://props/ground/ground_orm.jpg"))
	matter.set_shader_parameter("relief", preload("res://props/ground/ground_normal.jpg"))
	for group in [[logs, 110.0, ["log_a", "log_b", "log_c", "log_d"]], [sticks, 60.0, ["stick_a", "stick_b", "stick_c"]],
			[litter, 42.0, ["leaves_a", "leaves_b", "leaves_c"]], [roots, 70.0, ["roots_a", "roots_b", "roots_c"]], [spikes, 70.0, ["spikes_a", "spikes_b"]]]:
		for name in group[2]:
			group[0].append(piece(name, group[1]))
	make_lilies()
	forest_floor()
	marsh()
	shore()
	flush()

# One of the kit's models, and from how far it is seen.
func piece(name: String, reach: float) -> Mesh:
	var mesh: Mesh = g.props.meshes[name]
	reaches[mesh] = reach
	if LOW.has(name):
		low[mesh] = LOW[name]
	return mesh

# ---- meshes ----

func finish(st: SurfaceTool, mat: Material) -> ArrayMesh:
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh

func fresh() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

# A flat pointed leaf lying at `at`.
func flat_leaf(st: SurfaceTool, at: Vector3, yaw: float, size: float, color: Color, broad := 0.3) -> void:
	var along := Vector3(cos(yaw), rng.randf_range(-0.12, 0.22), sin(yaw))*size
	var across := Vector3(-sin(yaw), rng.randf_range(-0.2, 0.2), cos(yaw))*size*broad
	var mid := at+along*0.45+Vector3.UP*size*0.07
	for v in [at, mid-across, at+along, at, at+along, mid+across]:
		st.set_color(color)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)

func make_lilies() -> void:
	var leaves := StandardMaterial3D.new()
	leaves.vertex_color_use_as_albedo = true
	leaves.vertex_color_is_srgb = true
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.roughness = 0.95
	for i in range(3):  # lily pads: a notched, slightly cupped disc or three, one with a flower
		var st := fresh()
		for n in range(3):
			var at := Vector3.ZERO if n == 0 else Vector3(cos(n*2.6), 0, sin(n*2.6))*rng.randf_range(0.42, 0.62)
			var r := 0.3 if n == 0 else rng.randf_range(0.14, 0.24)
			var turn := rng.randf()*TAU
			var green := Color(0.17, 0.31, 0.11).lerp(Color(0.36, 0.42, 0.14), rng.randf())
			for k in range(10):
				var a := turn+0.25+(TAU-0.5)*k/10.0
				var b := turn+0.25+(TAU-0.5)*(k+1)/10.0
				for v in [[at+Vector3.UP*0.006, green.darkened(0.18)], [at+Vector3(cos(a)*r, 0.018+n*0.002, sin(a)*r), green], [at+Vector3(cos(b)*r, 0.018+n*0.002, sin(b)*r), green.lightened(0.06)]]:
					st.set_color(v[1])
					st.set_normal(Vector3.UP)
					st.add_vertex(v[0])
		if i == 0:
			for k in range(9):
				flat_leaf(st, Vector3(0.05, 0.05, 0.02), k*TAU/9.0, 0.13, Color(0.93, 0.8, 0.86).darkened(0.1*(k%2)))
			for k in range(5):
				flat_leaf(st, Vector3(0.05, 0.09, 0.02), k*TAU/5.0+0.3, 0.06, Color(0.95, 0.76, 0.2))
		pads.append(finish(st, leaves))
		g.nature.unify_mesh(pads[i])
		reaches[pads[i]] = 130.0

# ---- placement ----

func add(mesh: Mesh, pose: Transform3D) -> void:
	var key := [mesh, Vector2i(floori(pose.origin.x/CELL), floori(pose.origin.z/CELL))]
	if not batches.has(key):
		batches[key] = []
	batches[key].append(pose)

# Lying on the ground: turned by `yaw`, then tipped to the slope under it.
func lying(p: Vector3, yaw: float, size: float, lift := 0.0) -> Transform3D:
	var up := Vector3(g.ground_surface_height(p-Vector3(0.7, 0, 0))-g.ground_surface_height(p+Vector3(0.7, 0, 0)), 1.4,
		g.ground_surface_height(p-Vector3(0, 0, 0.7))-g.ground_surface_height(p+Vector3(0, 0, 0.7))).normalized()
	var x := Vector3(cos(yaw), 0, sin(yaw)).slide(up).normalized()
	p.y = g.ground_surface_height(p)+lift
	return Transform3D(Basis(x, up, x.cross(up)).scaled_local(Vector3.ONE*size), p)

func clear(p: Vector3) -> bool:
	return g.coast_depth(p) > 5.0 and not g.karst.in_rock(p, 1.0) and not g.trails.on(p, 0.8) and g.ground_grade(p) < 0.7

func pick(list: Array[Mesh]) -> Mesh:
	return list[rng.randi()%list.size()]

func forest_floor() -> void:
	var step := 5.0
	var x := -880.0
	while x < 880.0:
		var z := -880.0
		while z < 880.0:
			var p := Vector3(x+rng.randf_range(-2.4, 2.4), 0, z+rng.randf_range(-2.4, 2.4))
			z += step
			if g.coast_depth(p) < 5.0:
				continue
			var cover: float = g.regional_cover(p)
			if cover < 0.4:
				if rng.randf() < 0.02 and clear(p) and g.freshwater_distance(p) > 1.0:
					add(pick(sticks), lying(p, rng.randf()*TAU, rng.randf_range(0.7, 1.2)))
					counts.sticks += 1
				continue
			if g.freshwater_distance(p) < 1.2 or not clear(p):
				continue
			if rng.randf() < 0.75*cover:
				add(pick(litter), lying(p, rng.randf()*TAU, rng.randf_range(0.7, 1.7)))
				counts.litter += 1
			if rng.randf() < 0.22:
				var q := p+Vector3(rng.randf_range(-2.2, 2.2), 0, rng.randf_range(-2.2, 2.2))
				add(pick(sticks), lying(q, rng.randf()*TAU, rng.randf_range(0.6, 1.3)))
				counts.sticks += 1
			if rng.randf() < 0.045 and g.tree_clearance(p, 1.4) and not g.on_forest_walk(p):
				add(pick(logs), lying(p, rng.randf()*TAU, rng.randf_range(0.75, 1.3)))
				counts.logs += 1
		x += step
	# Surface roots round the bigger trunks.
	for site: Vector3 in g.tree_sites:
		if site.y < 3.0 or site.y > 6.9 or rng.randf() > 0.7:
			continue
		var p := Vector3(site.x, 0, site.z)
		if g.karst.in_rock(p, 0.0) or g.freshwater_distance(p) < 2.0 or g.ground_grade(p) > 0.5:
			continue
		add(pick(roots), lying(p, rng.randf()*TAU, rng.randf_range(0.8, 1.35) if site.y < 6.0 else rng.randf_range(1.4, 1.9), -0.05))
		counts.roots += 1

func marsh() -> void:
	var reed_chunks := {}
	var cattail_chunks := {}
	var N: int = g.gen.N
	var wet: PackedFloat32Array = g.gen.weights[g.gen.WET]
	for i in range(N*N):
		if g.gen.coast[i] < 1.0 or wet[i] < 0.3 and (g.gen.fresh_dist[i] > 5.0 or rng.randf() > 0.12):
			continue
		var c: Vector2 = g.gen.cell_pos(i%N, i/N)
		var lush := smoothstep(0.25, 0.75, wet[i])
		for n in range(2):
			var p := Vector3(c.x+rng.randf_range(-2.0, 2.0), 0, c.y+rng.randf_range(-2.0, 2.0))
			var depth: float = g.water.depth_at(p) if g.coast_depth(p) > 1.0 else 99.0
			var near: float = g.freshwater_distance(p)
			if g.karst.in_rock(p, 0.5) or g.trails.on(p, 0.6) or depth > 1.2:
				continue
			if depth > 0.12:
				# Lily pads on the open water.
				if rng.randf() < 0.14+0.3*lush:
					var surface: float = g.water.surface_at(p)
					add(pick(pads), Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.8, 1.6)), Vector3(p.x, surface+0.012, p.z)))
					counts.lilies += 1
			# Reed beds in the shallows and along the edge, thinning out over the wet ground.
			var odds := 0.0
			if depth > 0.0 and depth < 0.5:
				odds = 0.12+0.2*lush
			elif depth <= 0.0 and near < 3.5:
				odds = 0.2+0.4*lush
			elif depth <= 0.0:
				odds = 0.13*lush
			if rng.randf() < odds:
				for k in range(rng.randi_range(3, 8)):
					var q := p+Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-1.1, 1.1))
					q.y = g.ground_surface_height(q)-0.04
					var tall := rng.randf_range(0.8, 1.7)
					var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3(rng.randf_range(0.8, 1.3), tall, rng.randf_range(0.8, 1.3)))
					g.add_vegetation(cattail_chunks if k == 0 and rng.randf() < 0.4 else reed_chunks, Transform3D(basis, q), Color("42542f").lerp(Color("8a8a50"), rng.randf()))
					counts.reeds += 1
			if lush > 0.5 and depth < 0.15 and near < 6.0 and rng.randf() < 0.055:
				add(pick(spikes), lying(p, rng.randf()*TAU, rng.randf_range(0.7, 1.4)))
				counts.spikes += 1
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://grass.gdshader")
	g.build_vegetation(reed_chunks, g.marsh_reed_mesh(false), mat, 75.0)
	g.build_vegetation(cattail_chunks, g.marsh_reed_mesh(true), mat, 70.0)

# What the sea leaves along the beach, between the tide line and the first grass.
func shore() -> void:
	var finds: Array[Mesh] = []
	for find in [["drift_a", 110.0, 2], ["drift_b", 90.0, 4], ["drift_c", 60.0, 5], ["planks", 60.0, 3], ["husks", 45.0, 3], ["shells", 35.0, 6],
			["bottle", 35.0, 1], ["carapace", 60.0, 1]]:
		var mesh := piece(find[0], find[1])
		for i in find[2]:
			finds.append(mesh)
	for attempt in 45000:
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		var coast: float = g.coast_depth(p)
		if coast < 0.0 or coast > 14.0 or g.freshwater_distance(p) < 5.0 or g.karst.in_rock(p, 1.5) or not g.tree_clearance(p, 1.2) or g.ground_grade(p) > 0.4:
			continue
		var above: float = g.ground_surface_height(p)-g.gen.SEA
		if above > 0.35 and above < 1.7:
			add(pick(finds), lying(p, rng.randf()*TAU, rng.randf_range(0.8, 1.25)))
			counts.beach += 1

# Low, with gently sloping sides: you walk up one side of a log and down the other (on a steep hillside thanks to walk()).
func step_over(mesh: Mesh, poses: Array) -> void:
	var long: float = low[mesh].x
	var high: float = low[mesh].y
	var body := StaticBody3D.new()
	body.collision_layer = STEP_OVER
	body.collision_mask = 0
	for pose: Transform3D in poses:
		var points := PackedVector3Array()
		var size := pose.basis.get_scale().x
		for end in [-1.0, 1.0]:
			for side in [-1.0, 1.0]:
				points.append(Vector3(end*(long+high*1.6), -0.1, side*high*2.3)*size)
				points.append(Vector3(end*(long-high*0.3), high, side*high*0.3)*size)
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		var holder := CollisionShape3D.new()
		holder.shape = shape
		holder.transform = pose.orthonormalized()
		body.add_child(holder)
	g.add_child(body)

# The player's move_and_slide(). A log you touch counts as floor: a hillside tips its sides steeper than WALKABLE, and
# they stopped you like a wall.
func walk(player: CharacterBody3D) -> void:
	player.move_and_slide()
	player.floor_max_angle = WALKABLE
	for i in player.get_slide_collision_count():
		var hit = player.get_slide_collision(i).get_collider()
		if hit is StaticBody3D and hit.collision_layer == STEP_OVER:
			player.floor_max_angle = deg_to_rad(85.0)

func flush() -> void:
	for key in batches:
		var mesh: Mesh = key[0]
		var poses: Array = batches[key]
		if low.has(mesh):
			step_over(mesh, poses)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = poses.size()
		# v9 pop-in fix: the batch sits at its cell's centre and reaches its distance plus the cell's half
		# diagonal (so nothing vanishes nearer than its reach), fading out instead of popping.
		var centre := Vector3((key[1].x+0.5)*CELL, poses[0].origin.y, (key[1].y+0.5)*CELL)
		for i in range(poses.size()):
			var t: Transform3D = poses[i]
			t.origin -= centre
			many.set_instance_transform(i, t)
		var view := MultiMeshInstance3D.new()
		view.multimesh = many
		view.position = centre
		if not mesh in pads:
			view.material_override = matter
		# Cohesion pass: each piece fades by its own distance with the shared dither (world/nature.gd).
		var end: float = reaches[mesh]*g.plant_share+CELL*0.35
		g.nature.fade(view, end-8.0, end)
		if reaches[mesh] < 70.0:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.set_meta("reach", reaches[mesh])
		view.set_meta("cell", CELL*0.35)
		view.set_meta("spread", CELL*0.7071)
		view.set_meta("margin", 8.0)
		g.plant_chunks.append(view)  # scaled with the preset's plant distance
		g.add_child(view)
	batches.clear()
