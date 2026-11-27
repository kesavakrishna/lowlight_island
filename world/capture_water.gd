extends SceneTree
# Pictures of the water for review (water update, phases 2-3). Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_water.gd -- 1057 [folder]
# Views: the lagoon from the beach (day, sunset, night), from above, underwater on the reef, the open sea,
# a river, the waterfall, the lake, swimming at the surface, and the raft.

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	g.set_physics_process(false)
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var folder: String = args[1] if args.size() > 1 else ProjectSettings.globalize_path("res://world/review/%d/water" % g.world_seed)
	DirAccess.make_dir_recursive_absolute(folder)
	var w = g.water
	var camera: Camera3D = g.camera
	camera.fov = 76
	var out: Vector3 = w.lagoon_out
	var along: Vector3 = w.lagoon_along
	var shore: Vector3 = w.lagoon_center
	var beach := shore-out*6.0
	var reef_spot: Vector3 = shore+out*60.0
	for k in range(200):
		var q: Vector3 = shore+out*(30.0+k*0.3)+along*(k%2*2-1)*k*0.5
		if w.reef_mask(q) > 0.5 and w.depth_at(q-out*4.0) > 2.4:
			reef_spot = q
			break
	var wall_spot: Vector3 = shore+out*(w.REEF_AT+40.0)+along*(w.channel_b+40.0)
	for k in range(300):
		var q: Vector3 = shore+out*(w.REEF_AT-10.0+k*0.5)+along*(w.channel_b+40.0)
		if w.depth_at(q) > 9.0:
			wall_spot = q+out*6.0
			break
	var wall_floor: float = g.ground_surface_height(wall_spot)
	var v_river: float = lerpf(g.river_origin(1.0), g.river_mouth[0], 0.45)
	var river: Vector3 = g.axis*g.river_center(v_river)+g.side*v_river
	var fall_top: Vector3 = g.axis*g.fall_river_u+g.side*g.fall_edge
	# [camera position, look at, clock, setup]
	var views := {
		"Lagoon-day": [eye(g, beach, 1.7), shore+out*70.0+Vector3.UP*-1.0, 88.0, ""],
		"Lagoon-sunset": [eye(g, beach, 1.7), shore+out*120.0+along*20.0+Vector3.UP*1.0, 138.0, ""],
		"Lagoon-night": [eye(g, beach, 1.7), shore+out*40.0+Vector3.UP*-1.0, 200.0, "wake"],
		"Lagoon-above": [shore+out*30.0+Vector3.UP*45.0, shore+out*110.0+Vector3.UP*-1.2, 90.0, ""],
		"Reef-underwater": [Vector3(wall_spot.x, wall_floor+3.5, wall_spot.z), wall_spot-out*22.0+Vector3.UP*(wall_floor+6.0-wall_spot.y), 90.0, ""],
		"Channel-underwater": [shore+out*(w.REEF_AT-6.0)+along*w.channel_b+Vector3.UP*-3.4, shore+out*(w.REEF_AT+30.0)+along*w.channel_b+Vector3.UP*-5.0, 90.0, ""],
		"Surface-swim": [shore+out*45.0+Vector3.UP*(-1.22+0.15), shore+out*110.0+along*30.0+Vector3.UP*-1.0, 100.0, ""],
		"Open-sea": [eye(g, shore-out*2.0, 4.0), shore+out*400.0+Vector3.UP*-1.2, 70.0, ""],
		"River": [eye(g, river+g.axis*12.0, 1.8), river+g.side*25.0, 90.0, ""],
		"Waterfall": [eye(g, g.plunge_pool-g.side*22.0+g.axis*5.0), Vector3(fall_top.x, g.plunge_pool.y+g.fall_height*0.5, fall_top.z), 85.0, ""],
		"Lake": [eye(g, g.lake_outlet+Vector3(g.basin_sizes.back().x*1.1, 0, 0)), g.lake_outlet, 95.0, ""],
		"Raft": [shore+out*35.0+along*6.0+Vector3.UP*1.6, shore+out*40.0, 90.0, "raft"],
	}
	for view in views:
		var pose: Array = views[view]
		g.player.global_position = pose[0]-Vector3.UP*1.65  # the camera rides on the player: move the player first
		camera.global_position = pose[0]
		camera.look_at(pose[1], Vector3.UP)
		g.time = pose[2]
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
		if pose[3] == "raft" and g.floaters.raft == null:
			g.floaters.raft = g.floaters.build_raft(shore+out*40.0+Vector3.UP*-0.9)
		for i in range(40):
			if pose[3] == "wake" and i%3 == 0:
				var t := float(i)/40.0
				w.add_drop(shore+out*(10.0+t*20.0)+along*sin(t*6.0)*3.0+Vector3.UP*-1.2, 0.6, 1.4)
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		print(view, " ", error_string(image.save_jpg(folder+"/"+view+".jpg", 0.85)))
	quit()
