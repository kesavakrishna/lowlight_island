extends SceneTree
# Which part of the world costs the frame rate? Medium preset, the jungle and crash views, measured with
# one part switched off at a time. Needs a window, vsync off:
#   engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_parts.gd -- 1057

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

func measure() -> float:
	for i in range(40):
		await process_frame
	var start := Time.get_ticks_usec()
	for i in range(180):
		await process_frame
	return 180.0/((Time.get_ticks_usec()-start)/1e6)

func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	g.set_physics_process(false)
	g.started = true
	g.settings.preset = "Medium"
	g.settings.fullscreen = false
	g.settings.apply()
	var camera := Camera3D.new()
	camera.fov = 76
	g.add_child(camera)
	camera.current = true
	var jungle: Vector3 = Vector3(g.jungles[0].x, 0, g.jungles[0].z) if not g.jungles.is_empty() else g.story.cabin
	var views := {"Crash": [eye(g, Vector3.ZERO), eye(g, g.axis*40.0+g.side*10.0, 1.0)], "Jungle": [eye(g, jungle), eye(g, jungle+g.axis*20.0, 2.0)]}
	var far: Array = g.get_tree().get_nodes_in_group("canopy_horizon")
	var multis: Array = g.find_children("*", "MultiMeshInstance3D", true, false)
	for view in views:
		camera.position = views[view][0]
		camera.look_at(views[view][1], Vector3.UP)
		g.player.position = views[view][0]-Vector3.UP*1.65
		g.time = 80.0
		g.update_light()
		print(view, " all on      ", "%.1f" % await measure())
		for n in far: n.visible = false
		print(view, " no far      ", "%.1f" % await measure())
		for n in far: n.visible = true
		g.atmosphere.ssao_enabled = false
		print(view, " no ssao     ", "%.1f" % await measure())
		g.atmosphere.ssao_enabled = true
		for n in multis: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		print(view, " no batch sh ", "%.1f" % await measure())
		for n in multis: n.visible = false
		print(view, " no batches  ", "%.1f" % await measure())
		for n in multis:
			n.visible = true
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		g.sun.shadow_enabled = false
		print(view, " no sun sh   ", "%.1f" % await measure())
		g.sun.shadow_enabled = true
	quit()
