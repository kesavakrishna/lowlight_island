extends SceneTree
# Player-height pictures of the karst world for review: the waterfall, a limestone tower, a stream,
# a lake shore, the forest trail, the forest at night, and the island from above.
# Needs a window:
#   ../../work/godot/Godot_v4.5.1-stable_win64.exe --path . --windowed --resolution 1600x900 --script world/capture_world.gd -- 1057
# Pictures go to world/review/<seed>/.

func _initialize() -> void:
	call_deferred("run")

func ground(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	g.set_physics_process(false)
	g.set_process(false)
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var folder := "res://world/review/%d" % g.world_seed
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var camera := Camera3D.new()
	camera.fov = 76
	g.add_child(camera)
	camera.current = true
	print("karst ", g.karst.counts)
	var views := {}
	# Waterfall: from downstream of the plunge pool, looking up at the cliff.
	var fall_top: Vector3 = g.axis*g.fall_river_u+g.side*g.fall_edge
	var from_pool: Vector3 = g.plunge_pool-g.side*24.0+g.axis*6.0
	views["Waterfall"] = [ground(g, from_pool), Vector3(fall_top.x, g.fall_height*0.55+g.plunge_pool.y, fall_top.z), 82.0]
	# The tallest tower, from 35 m away on open ground.
	var best := Vector3.ZERO
	for s in g.karst.rock_sites:
		if s.y > best.y:
			best = s
	var tower := Vector3(best.x, 0, best.z)
	for k in range(12):
		var dir := Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))
		var eye := tower+dir*(best.y+30.0)
		if not g.karst.in_rock(eye, 2.0) and g.coast_depth(eye) > 5.0:
			views["Tower"] = [ground(g, eye), ground(g, tower, 14.0), 82.0]
			break
	# A stream, looking along it from the bank.
	var v: float = lerpf(g.river_origin(1.0), g.river_mouth[0], 0.3)
	var c: Vector3 = g.axis*g.river_center(v)+g.side*v
	var ahead: Vector3 = g.axis*g.river_center(v+25.0)+g.side*(v+25.0)
	views["Stream"] = [ground(g, c+g.axis*4.0), ground(g, ahead, 0.4), 82.0]
	# The big lake from its shore.
	var lake: Vector3 = g.swamps[g.swamps.size()-1]
	var size: Vector2 = g.basin_sizes[g.swamps.size()-1]
	var shore: Vector3 = lake+Vector3(size.x*1.15, 0, 0)
	views["Lake"] = [ground(g, shore), ground(g, lake-Vector3(size.x, 0, 0), 2.0), 82.0]
	# Forest trail and forest at night.
	var mid := int(g.forest_walk.size()/2)
	views["Forest"] = [ground(g, g.forest_walk[mid]), ground(g, g.forest_walk[mini(mid+4, g.forest_walk.size()-1)], 2.4), 82.0]
	views["Night"] = [ground(g, g.forest_walk[mid]), ground(g, g.forest_walk[mini(mid+4, g.forest_walk.size()-1)], 2.4), 200.0]
	if not g.plains.is_empty():
		var plain: Vector3 = g.plains[0]
		var centre: Vector3 = g.axis*plain.x+g.side*plain.y
		views["Plain"] = [ground(g, centre-g.axis*plain.z*0.5), ground(g, centre+g.axis*plain.z, 3.0), 82.0]
	var grove_eye:Vector3=g.night_basin-g.side*7.5+g.axis*2.0
	views["Glow-Grove"]=[ground(g,grove_eye),ground(g,g.night_basin,1.8),200.0]
	var high: Vector3 = g.axis*250.0
	views["Overview"] = [ground(g, high, 80.0), ground(g, g.axis*650.0, 0.0), 82.0]
	views["Map"] = [g.axis*410+Vector3.UP*1200, g.axis*410, 82.0]
	for view in views:
		var pose: Array = views[view]
		if view == "Map":
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = 1520
			camera.far = 2600
			g.atmosphere.fog_enabled = false
		camera.position = pose[0]
		camera.look_at(pose[1], -g.side if view == "Map" else Vector3.UP)
		g.player.position = pose[0]-Vector3.UP*1.65
		g.time = pose[2]
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
		for i in range(30):
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		print(view, " ", error_string(image.save_jpg(folder+"/"+view+".jpg", 0.88)))
	quit()

