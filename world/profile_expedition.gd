extends SceneTree
# Frame-rate measurement for the quality presets (water update, phase 0). Needs a window, vsync off:
#   engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_expedition.gd -- 1057 [presets] [views]
# For each preset and each heavy view it warms up, then times 240 frames and prints the average fps and
# the 1% low (the 99th-percentile frame time as fps). Target: Medium holds 60 fps on a GTX 1650.
# Then it measures two of the views again, each time without one thing, to show what takes the time.
# The easy way: double-click Measure-Speed.cmd. It measures Medium and Low, and opens world/speed.txt with the results.

const WARMUP := 150
const FRAMES := 240

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

# The average fps and the 1% low, of whatever is in view now.
func measure() -> Array:
	for i in range(WARMUP):
		await process_frame
	var times: Array[float] = []
	var total := 0.0
	var last := Time.get_ticks_usec()
	for i in range(FRAMES):
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now-last)/1000.0)
		total += times.back()
		last = now
	times.sort()
	return [1000.0*times.size()/total, 1000.0/times[int(times.size()*0.99)-1]]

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
		"Crash night torch": [eye(g, Vector3.ZERO), eye(g, g.axis*40.0+g.side*10.0, 1.0), 200.0, true],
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
	var lines: Array[String] = ["GPU: %s, %d x %d, island %d" % [RenderingServer.get_video_adapter_name(), root.size.x, root.size.y, g.world_seed],
		"%-18s %-8s %8s %8s" % ["view", "preset", "avg fps", "1% low"]]
	var presets: Array = Array(args).filter(func(a: String) -> bool: return a in g.settings.PRESET_NAMES)
	var only: Array = Array(args).filter(func(a: String) -> bool: return views.has(a))
	for view in views.keys():
		if not only.is_empty() and not only.has(view):
			views.erase(view)
	var go := func(view: String) -> void:
		var pose: Array = views[view]
		camera.position = pose[0]
		camera.look_at(pose[1], Vector3.UP)
		g.player.position = pose[0]-Vector3.UP*1.65
		g.time = pose[2]
		g.light.visible = pose.size() > 3   # the flashlight, held where the view looks
		g.camera.global_transform = camera.global_transform
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
	var use := func(preset: String) -> void:
		g.settings.preset = preset
		g.settings.fullscreen = false
		g.settings.apply()
	if presets.is_empty():
		presets = g.settings.PRESET_NAMES
	for preset in presets:
		use.call(preset)
		for view in views:
			go.call(view)
			var got: Array = await measure()
			lines.append("%-18s %-8s %8.1f %8.1f" % [view, preset, got[0], got[1]])
	use.call(presets[0])
	var plants: Array = g.find_children("*", "MultiMeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.visible)
	var smooth: int = root.msaa_3d
	var parts := {
		"nothing left out": func(_on: bool) -> void: pass,
		"without shadows": func(on: bool) -> void:
			for lamp in [g.sun, g.moon, g.light]:
				lamp.shadow_enabled = on,
		"without mist": func(on: bool) -> void: g.atmosphere.volumetric_fog_enabled = on,
		"without SSAO": func(on: bool) -> void: g.atmosphere.ssao_enabled = on,
		"without MSAA": func(on: bool) -> void: root.msaa_3d = smooth if on else Viewport.MSAA_DISABLED,
		"without plants": func(on: bool) -> void:
			for batch in plants:
				batch.visible = on,
		"at half the pixels": func(on: bool) -> void: root.scaling_3d_scale = 1.0 if on else 0.707,
	}
	for view in ["Crash night torch", "Summit"].filter(func(v: String) -> bool: return views.has(v)):
		go.call(view)
		lines.append("%s, %s:" % [view, presets[0]])
		for part in parts:
			parts[part].call(false)
			lines.append("  %-20s %8.1f fps" % [part, (await measure())[0]])
			parts[part].call(true)
	for line in lines:
		print(line)
	var file := FileAccess.open("res://world/speed.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines)+"\n")
	quit()
