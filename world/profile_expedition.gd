extends SceneTree
# Frame-rate measurement for the quality presets (water update, phase 0). Needs a window, vsync off:
#   engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_expedition.gd -- 1057 [presets] [views]
# For each preset and each heavy view it warms up, then times 240 frames and prints the average fps and
# the 1% low (the 99th-percentile frame time as fps). Target: Medium holds 60 fps on a GTX 1650.

const WARMUP := 150
const FRAMES := 240

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	for wait in range(600):  # world v7: let the far-tree impostors render first
		if g.impostors.ready_to_show: break
		await process_frame
	print("impostors ", g.impostors.atlases.size(), " species, ", g.impostors.layers.size(), " batches")
	g.set_physics_process(false)
	g.started = true
	var s = g.story
	var camera := Camera3D.new()
	camera.fov = 76
	g.add_child(camera)
	camera.current = true
	var jungle: Vector3 = Vector3(g.jungles[0].x, 0, g.jungles[0].z) if not g.jungles.is_empty() else s.cabin
	var lake: Vector3 = Vector3(s.lab.x, 0, s.lab.z)
	var views := {
		"Crash": [eye(g, Vector3.ZERO), eye(g, g.axis*40.0+g.side*10.0, 1.0), 20.0],
		"Jungle": [eye(g, jungle), eye(g, jungle+g.axis*20.0, 2.0), 90.0],
		"Lake": [eye(g, s.shore+s.lab_dir*4.0), Vector3(lake.x, 0.5, lake.z), 90.0],
		"Summit": [eye(g, s.station+Vector3(6, 0, 4)), eye(g, Vector3.ZERO, 0.0), 90.0],
		"Lighthouse night": [eye(g, s.lighthouse-s.sea_dir*30.0), s.lighthouse+Vector3.UP*10.0, 200.0],
		"Lagoon": [eye(g, g.water.lagoon_center-g.water.lagoon_out*6.0, 1.7), g.water.lagoon_center+g.water.lagoon_out*70.0+Vector3.UP*-1.0, 88.0],
		"Underwater": [g.water.lagoon_center+g.water.lagoon_out*(g.water.REEF_AT-6.0)+g.water.lagoon_along*g.water.channel_b+Vector3.UP*-3.4, g.water.lagoon_center+g.water.lagoon_out*(g.water.REEF_AT+30.0)+g.water.lagoon_along*g.water.channel_b+Vector3.UP*-5.0, 90.0],
	}
	if not g.plains.is_empty():  # World v7: a long view across a grassland with its outcrops
		var plain: Vector3 = g.plains[0]
		var centre: Vector3 = g.axis*plain.x+g.side*plain.y
		views["Plain"] = [eye(g, centre-g.axis*plain.z*0.6), eye(g, centre+g.axis*plain.z, 3.0), 82.0]
	var lines: Array[String] = ["GPU: %s" % RenderingServer.get_video_adapter_name(), "%-18s %-8s %8s %8s" % ["view", "preset", "avg fps", "1% low"]]
	var presets: Array = Array(args).filter(func(a: String) -> bool: return a in g.settings.PRESET_NAMES)
	var only: Array = Array(args).filter(func(a: String) -> bool: return views.has(a))
	for view in views.keys():
		if not only.is_empty() and not only.has(view):
			views.erase(view)
	for preset in (presets if not presets.is_empty() else g.settings.PRESET_NAMES):
		g.settings.preset = preset
		g.settings.fullscreen = false
		g.settings.apply()
		for view in views:
			var pose: Array = views[view]
			camera.position = pose[0]
			camera.look_at(pose[1], Vector3.UP)
			g.player.position = pose[0]-Vector3.UP*1.65
			g.time = pose[2]
			g.canopy_shade = g.canopy_cover(g.player.position)
			g.update_light()
			for i in range(WARMUP):
				await process_frame
			var times: Array[float] = []
			var last := Time.get_ticks_usec()
			for i in range(FRAMES):
				await process_frame
				var now := Time.get_ticks_usec()
				times.append((now-last)/1000.0)
				last = now
			var total := 0.0
			for t in times:
				total += t
			times.sort()
			var worst: float = times[int(times.size()*0.99)-1]
			lines.append("%-18s %-8s %8.1f %8.1f" % [view, preset, 1000.0*times.size()/total, 1000.0/worst])
	for line in lines:
		print(line)
	quit()
