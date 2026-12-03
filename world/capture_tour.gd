extends SceneTree
# v8 island tour: player-height pictures across the whole island for an art audit. Every region, cliffs,
# limestone towers, a river, a lake, a waterfall, the summit view, the coast from the sea, close-ups of a
# tree and a boulder, dusk and night. Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_tour.gd -- <seed>
# Writes each view and contact sheets (8 views each) to world/review/tour/<seed>/.

const DAY_TIME := 80.0
const DUSK_TIME := 138.0
const NIGHT_TIME := 200.0

var g
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	call_deferred("run")

func eye(p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, maxf(g.ground_surface_height(p), g.gen.water_level_at(p))+lift, p.z)

func dry_land(p: Vector3) -> bool:
	return g.coast_depth(p) > 6.0 and g.freshwater_distance(p) > 3.0 and not g.karst.in_rock(p, 1.5) and g.ground_grade(p) < 0.6

# A random dry spot whose generator region is `r` (weight above 0.7).
func spot_in(r: int) -> Vector3:
	for attempt in range(4000):
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		if g.gen.weight(p, r) > 0.7 and dry_land(p) and g.tree_clearance(p, 1.0):
			return p
	return Vector3.INF

# A dry spot near cells carrying a topology flag, and the flagged point it faces.
func near_flag(flag: int, stand_off: float) -> Array:
	var cells: Array[Vector3] = []
	var N: int = g.gen.N
	for i in range(0, N*N, 7):
		if g.gen.topology[i] & flag:
			var c: Vector2 = g.gen.cell_pos(i%N, i/N)
			cells.append(Vector3(c.x, 0, c.y))
	cells.shuffle()
	for target in cells.slice(0, 300):
		for k in range(12):
			var d := Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))
			var p: Vector3 = target+d*stand_off
			if dry_land(p) and g.ground_surface_height(p) < g.ground_surface_height(target):
				return [p, target]
	return []

func run() -> void:
	var args := OS.get_cmdline_user_args()
	g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	rng.seed = g.world_seed+99
	root.add_child(g)
	await physics_frame
	for wait in range(600):
		if g.impostors.ready_to_show: break
		await process_frame
	g.set_physics_process(false)
	g.population.enabled = false
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var folder := ProjectSettings.globalize_path("res://world/review/tour/%d" % g.world_seed)
	DirAccess.make_dir_recursive_absolute(folder)
	var camera: Camera3D = g.camera
	camera.fov = 76
	camera.far = 4000
	var views := {}  # name -> [eye, target, time]
	var names := ["Grassland", "Forest", "Wetland", "Highland", "Beach"]
	for r in range(5):
		for n in range(2):
			var p := spot_in(r)
			if p == Vector3.INF: continue
			var a := rng.randf()*TAU
			views["%s %d" % [names[r], n+1]] = [eye(p), eye(p+Vector3(cos(a), 0, sin(a))*60.0, 1.2), DAY_TIME]
	var cliff := near_flag(g.gen.T_CLIFF, 28.0)
	if not cliff.is_empty():
		views["Cliff face"] = [eye(cliff[0]), eye(cliff[1], 3.0), DAY_TIME]
	var steep := near_flag(g.gen.T_STEEP, 18.0)
	if not steep.is_empty():
		views["Steep slope"] = [eye(steep[0]), eye(steep[1], 2.0), DAY_TIME]
	# The biggest limestone rock, from 45 m.
	var big := Vector3.ZERO
	for s in g.karst.rock_sites:
		if s.y > big.y: big = s
	if big.y > 0.0:
		var c := Vector3(big.x, 0, big.z)
		for k in range(16):
			var p := c+Vector3(cos(k*TAU/16.0), 0, sin(k*TAU/16.0))*(big.y+40.0)
			if dry_land(p):
				views["Limestone tower"] = [eye(p), eye(c, 12.0), DAY_TIME]
				break
	var along: Array = g.river_points([0.3, 0.36])
	views["River"] = [eye(along[0]+Vector3(6, 0, 0)), eye(along[1], 0.5), DAY_TIME]
	if not g.gen.lakes.is_empty():
		var lake: Dictionary = g.gen.lakes[0]
		var lc: Vector3 = lake.center
		for k in range(24):
			var p: Vector3 = lc+Vector3(cos(k*TAU/24.0), 0, sin(k*TAU/24.0))*(maxf(lake.radius.x, lake.radius.y)+14.0)
			if dry_land(p):
				views["Lake shore"] = [eye(p), eye(Vector3(lc.x, 0, lc.z), 0.5), DAY_TIME]
				break
	if not g.gen.falls.is_empty():
		var f: Dictionary = g.gen.falls[0]
		views["Waterfall"] = [eye(f.foot+f.dir*20.0), f.top.lerp(f.foot, 0.4), DAY_TIME]
	# The summit, looking across the island (far trees and impostors).
	var top := Vector3.ZERO
	var top_h := -INF
	for i in range(3000):
		var p := Vector3(rng.randf_range(-800, 800), 0, rng.randf_range(-800, 800))
		var h: float = g.ground_surface_height(p)
		if h > top_h and dry_land(p):
			top_h = h
			top = p
	views["Summit view"] = [eye(top, 2.0), Vector3(0, 10, 0), DAY_TIME]
	# The island from the sea: 160 m off the lagoon, at boat height.
	var off: Vector3 = g.water.lagoon_center+g.water.lagoon_out*160.0
	views["From the sea"] = [Vector3(off.x, 2.5, off.z), Vector3(g.water.lagoon_center.x, 12.0, g.water.lagoon_center.z), DAY_TIME]
	# Close-ups: a forest tree trunk and a boulder.
	var forest := spot_in(1)
	if forest != Vector3.INF:
		views["Tree close-up"] = [eye(forest, 1.2), eye(forest+Vector3(5, 0, 2), 6.0), DAY_TIME]
	for many in g.find_children("*", "MultiMeshInstance3D", true, false):
		if views.has("Boulder close-up"): break
		var batch: MultiMesh = many.multimesh
		if not batch.mesh is ArrayMesh or not g.karst.boulder_meshes.has(batch.mesh): continue
		for i in range(batch.instance_count):
			var pose: Transform3D = batch.get_instance_transform(i)
			var size := pose.basis.get_scale().x
			var boulder: Vector3 = many.position+pose.origin
			var p := boulder+Vector3(size*2.0+2.0, 0, 0)
			if size > 2.2 and dry_land(p) and g.tree_clearance(p, 1.0):
				views["Boulder close-up"] = [eye(p), eye(boulder, 0.8), DAY_TIME]
				break
	views["Crash site"] = [eye(Vector3(6, 0, 4)), eye(Vector3(-40, 0, -30), 1.0), DAY_TIME]
	# A trail, looking along it (the first stretch found beyond the crash).
	if g.trails.built:
		for k in range(400):
			var a := k*0.7
			var p := Vector3(cos(a), 0, sin(a))*(60.0+k*0.8)
			if not g.trails.on(p) or not dry_land(p): continue
			for n in range(24):
				var q: Vector3 = p+Vector3(cos(n*TAU/24.0), 0, sin(n*TAU/24.0))*14.0
				if g.trails.on(q) and g.trails.on(p.lerp(q, 0.5), 1.5):
					views["Trail"] = [eye(p), eye(q, 0.3), DAY_TIME]
					break
			if views.has("Trail"): break
	# v9: a giant tree (world/giants.gd), from 24 m, looking up into its limbs.
	for s in g.giants.sites:
		var base: Vector3 = s[0].origin
		for k in range(12):
			var p := base+Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))*24.0
			if dry_land(p) and g.tree_clearance(p, 1.0):
				views["Giant"] = [eye(p), base+Vector3.UP*9.0, DAY_TIME]
				break
		if views.has("Giant"): break
	var plain := spot_in(0)
	if plain != Vector3.INF:
		views["Dusk plain"] = [eye(plain), eye(plain+Vector3(70, 0, 20), 2.0), DUSK_TIME]
	var edge := spot_in(1)
	if edge != Vector3.INF:
		views["Night forest"] = [eye(edge), eye(edge+Vector3(30, 0, 10), 2.0), NIGHT_TIME]
	var shots: Array[Image] = []
	var labels: Array[String] = []
	for view in views:
		var pose: Array = views[view]
		g.player.global_position = pose[0]-Vector3.UP*1.65  # the camera rides on the player: move the player first
		camera.global_position = pose[0]
		camera.look_at(pose[1], Vector3.UP)
		g.time = pose[2]
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
		for i in range(45):
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_jpg(folder+"/"+view+".jpg", 0.88)
		shots.append(image)
		labels.append(view)
		print(view, " at ", Vector3i(pose[0]))
	var cell := Vector2i(800, 450)
	for sheet_index in range(ceili(shots.size()/8.0)):
		var part := shots.slice(sheet_index*8, sheet_index*8+8)
		var sheet := Image.create(cell.x*2, cell.y*ceili(part.size()/2.0), false, Image.FORMAT_RGB8)
		for i in range(part.size()):
			var small: Image = part[i]
			small.convert(Image.FORMAT_RGB8)
			small.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(small, Rect2i(Vector2i.ZERO, cell), Vector2i((i%2)*cell.x, (i/2)*cell.y))
		sheet.save_jpg(folder+"/sheet%d.jpg" % (sheet_index+1), 0.85)
		print("sheet %d: %s" % [sheet_index+1, ", ".join(labels.slice(sheet_index*8, sheet_index*8+8))])
	quit()
