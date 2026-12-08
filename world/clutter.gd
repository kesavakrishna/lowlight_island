extends RefCounted
# v8: ground clutter and marsh planting, built in code. Fallen logs, branches, leaf litter and surface
# roots on the forest floor; dense reeds, lily pads and mangrove root spikes in the wetlands. Small and
# without collision, batched per 48 m cell, with its own random draws.

const CELL := 48.0

var g
var rng := RandomNumberGenerator.new()
var logs: Array[ArrayMesh] = []
var sticks: Array[ArrayMesh] = []
var litter: Array[ArrayMesh] = []
var roots: Array[ArrayMesh] = []
var spikes: Array[ArrayMesh] = []
var pads: Array[ArrayMesh] = []
var batches := {}  # [mesh, cell] -> poses
var reaches := {}  # mesh -> draw distance
var counts := {"logs": 0, "sticks": 0, "litter": 0, "roots": 0, "reeds": 0, "lilies": 0, "spikes": 0}

func build(game) -> void:
	g = game
	rng.seed = int(g.world_seed) ^ 0x434c5554
	make_meshes()
	for group in [logs, sticks, litter, roots, spikes, pads]:  # cohesion pass: the leaves onto the shared plant material
		for mesh in group:
			g.nature.unify_mesh(mesh)
	forest_floor()
	marsh()
	flush()

# ---- meshes ----

# A tapered tube through `pts`, into a SurfaceTool, with a cap of pale cut wood at each open end.
func tube(st: SurfaceTool, pts: Array, radii: Array, sides: int, color: Color) -> void:
	var rings: Array = []
	for j in range(pts.size()):
		var ahead: Vector3 = (pts[mini(j+1, pts.size()-1)]-pts[maxi(j-1, 0)]).normalized()
		var u := ahead.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var w := ahead.cross(u)
		var ring: Array = []
		for k in range(sides):
			var out := u*cos(TAU*k/sides)+w*sin(TAU*k/sides)
			ring.append([pts[j]+out*float(radii[j])*(1.0+0.12*sin(k*2.7+j*1.9)), out])
		rings.append(ring)
	for j in range(rings.size()-1):
		for k in range(sides):
			var n := (k+1)%sides
			for v in [rings[j][k], rings[j+1][k], rings[j+1][n], rings[j][k], rings[j+1][n], rings[j][n]]:
				st.set_color(color)
				st.set_normal(v[1])
				st.add_vertex(v[0])
	for end in [0, rings.size()-1]:
		if float(radii[end]) < 0.07:
			continue
		var out: Vector3 = (pts[end]-pts[1 if end == 0 else end-1]).normalized()
		for k in range(sides):
			var a: Vector3 = rings[end][k][0]
			var b: Vector3 = rings[end][(k+1)%sides][0]
			var tri := [pts[end], a, b]
			if (a-pts[end]).cross(b-pts[end]).dot(out) > 0.0:
				tri = [pts[end], b, a]
			for v in tri:
				st.set_color(Color(0.42, 0.3, 0.17) if v == pts[end] else Color(0.3, 0.2, 0.12))
				st.set_normal(out)
				st.add_vertex(v)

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

func make_meshes() -> void:
	var wood: Material = g.bark_material
	var leaves := StandardMaterial3D.new()
	leaves.vertex_color_use_as_albedo = true
	leaves.vertex_color_is_srgb = true
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.roughness = 0.95
	for i in range(4):  # logs: 1 m long, scaled per instance
		var st := fresh()
		var length := rng.randf_range(2.6, 4.8)
		var thick := rng.randf_range(0.17, 0.3)
		var pts: Array = []
		var radii: Array = []
		var kink := rng.randf_range(-0.35, 0.35)
		for j in range(5):
			var t := j/4.0
			pts.append(Vector3((t-0.5)*length, sin(t*PI*1.3)*0.07, sin(t*PI)*kink))
			radii.append(thick*(1.12-0.38*t))
		var tone := Color(0.17, 0.12, 0.07).lightened(rng.randf_range(0.0, 0.12))
		tube(st, pts, radii, 9, tone)
		for j in range(rng.randi_range(1, 3)):
			var from: Vector3 = pts[rng.randi_range(1, 3)]
			var to := from+Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.15, 0.7), rng.randf_range(-0.7, 0.7))
			tube(st, [from, from.lerp(to, 0.5)+Vector3.UP*0.08, to], [thick*0.34, thick*0.22, 0.035], 6, tone)
		logs.append(finish(st, wood))
	for i in range(3):  # fallen branches with side twigs and a few leaves
		var st := fresh()
		var pts: Array = [Vector3(-0.9, 0.04, 0), Vector3(-0.3, 0.07, rng.randf_range(-0.2, 0.2)), Vector3(0.3, 0.05, rng.randf_range(-0.2, 0.2)), Vector3(0.95, 0.09, rng.randf_range(-0.3, 0.3))]
		tube(st, pts, [0.055, 0.045, 0.03, 0.012], 5, Color(0.2, 0.14, 0.08))
		for j in range(4):
			var from: Vector3 = pts[1+j%3]
			var to := from+Vector3(rng.randf_range(0.1, 0.5), rng.randf_range(0.02, 0.28), rng.randf_range(0.25, 0.55)*(1.0 if j%2 else -1.0))
			tube(st, [from, from.lerp(to, 0.5), to], [0.024, 0.015, 0.006], 4, Color(0.22, 0.16, 0.09))
		sticks.append(finish(st, wood))
	var fallen := [Color(0.34, 0.24, 0.12), Color(0.27, 0.18, 0.10), Color(0.37, 0.31, 0.15), Color(0.22, 0.26, 0.12), Color(0.29, 0.16, 0.09), Color(0.21, 0.16, 0.10)]
	for i in range(4):  # litter patches
		var st := fresh()
		for j in range(52):
			var a := rng.randf()*TAU
			var r := sqrt(rng.randf())*0.95
			flat_leaf(st, Vector3(cos(a)*r, rng.randf_range(0.012, 0.055), sin(a)*r), rng.randf()*TAU, rng.randf_range(0.09, 0.2), fallen[rng.randi()%fallen.size()].darkened(rng.randf_range(0.0, 0.25)), 0.17)
		litter.append(finish(st, leaves))
	for i in range(3):  # surface roots fanning out round a foot
		var st := fresh()
		for j in range(5):
			var a := TAU*j/5.0+rng.randf_range(-0.4, 0.4)
			var d := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-d.z, 0, d.x)*rng.randf_range(-0.4, 0.4)
			var reach := rng.randf_range(1.5, 2.8)
			tube(st, [d*0.25+Vector3.UP*0.3, d*0.8+side*0.5+Vector3.UP*0.09, d*reach*0.7+side+Vector3.UP*0.05, d*reach+side*0.5+Vector3.DOWN*0.1], [0.2, 0.12, 0.07, 0.02], 6, Color(0.18, 0.13, 0.08))
		roots.append(finish(st, wood))
	for i in range(2):  # mangrove breathing roots: a clump of spikes out of the mud
		var st := fresh()
		for j in range(16):
			var a := rng.randf()*TAU
			var foot := Vector3(cos(a), 0, sin(a))*sqrt(rng.randf())*0.9
			var tall := rng.randf_range(0.14, 0.42)
			tube(st, [foot+Vector3.DOWN*0.08, foot+Vector3(rng.randf_range(-0.04, 0.04), tall*0.6, rng.randf_range(-0.04, 0.04)), foot+Vector3.UP*tall], [0.038, 0.022, 0.008], 5, Color(0.19, 0.13, 0.09))
		spikes.append(finish(st, wood))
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
	for list in [[logs, 110.0], [sticks, 60.0], [litter, 42.0], [roots, 70.0], [spikes, 70.0], [pads, 130.0]]:
		for mesh in list[0]:
			reaches[mesh] = list[1]

# ---- placement ----

func add(mesh: ArrayMesh, pose: Transform3D) -> void:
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

func pick(list: Array[ArrayMesh]) -> ArrayMesh:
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
			if rng.randf() < 0.045 and g.tree_clearance(p, 1.4):
				add(pick(logs), lying(p, rng.randf()*TAU, rng.randf_range(0.75, 1.35), 0.13))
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

func flush() -> void:
	for key in batches:
		var mesh: ArrayMesh = key[0]
		var poses: Array = batches[key]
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
