extends SceneTree
# Which part of the world costs the frame rate? Medium preset, several views, each measured with one part
# switched off at a time, plus the renderer's counts (draw calls, objects, triangles). Needs a window,
# vsync off:
#   engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_parts.gd -- 1057 [preset]

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, maxf(g.ground_surface_height(p), g.gen.water_level_at(p))+lift, p.z)

func measure() -> String:
	for i in range(40):
		await process_frame
	var start := Time.get_ticks_usec()
	for i in range(180):
		await process_frame
	var fps := 180.0/((Time.get_ticks_usec()-start)/1e6)
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var objects := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	return "%6.1f fps  %5d calls  %5d objects  %6.2f M tris" % [fps, calls, objects, tris/1e6]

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
	g.settings.preset = args[1] if args.size() > 1 else "Medium"
	g.settings.fullscreen = false
	g.settings.apply()
	var camera := Camera3D.new()
	camera.fov = 76
	g.add_child(camera)
	camera.current = true
	var jungle: Vector3 = Vector3(g.jungles[0].x, 0, g.jungles[0].z) if not g.jungles.is_empty() else g.story.cabin
	var views := {"Crash": [eye(g, Vector3.ZERO), eye(g, g.axis*40.0+g.side*10.0, 1.0)], "Jungle": [eye(g, jungle), eye(g, jungle+g.axis*20.0, 2.0)]}
	if not g.plains.is_empty():
		var plain: Vector3 = g.plains[0]
		var centre: Vector3 = g.axis*plain.x+g.side*plain.y
		views["Plain"] = [eye(g, centre-g.axis*plain.z*0.6), eye(g, centre+g.axis*plain.z, 3.0)]
	var far: Array = g.get_tree().get_nodes_in_group("canopy_horizon")
	var multis: Array = g.find_children("*", "MultiMeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.visible)
	var meshes: Array = g.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return n.visible)  # only the shown ones
	var bodies: Array = g.find_children("*", "StaticBody3D", true, false)
	var shadows := {}
	for n in multis: shadows[n] = n.cast_shadow
	print("nodes (shown): %d MultiMeshInstance3D, %d MeshInstance3D, %d StaticBody3D" % [multis.size(), meshes.size(), bodies.size()])
	var instances := 0
	for m in multis:
		if m.multimesh:
			instances += m.multimesh.instance_count
	print("multimesh instances ", instances)
	for view in views:
		camera.position = views[view][0]
		camera.look_at(views[view][1], Vector3.UP)
		g.player.position = views[view][0]-Vector3.UP*1.65
		g.time = 80.0
		g.update_light()
		print(view, " all on       ", await measure())
		for n in far: n.visible = false
		print(view, " no far       ", await measure())
		for n in far: n.visible = true
		g.grass_layer.visible = false
		print(view, " no grass     ", await measure())
		g.grass_layer.visible = true
		for n in meshes: n.visible = false
		print(view, " no meshes    ", await measure())
		for n in meshes: n.visible = true
		for n in multis: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		print(view, " no batch sh  ", await measure())
		for n in multis: n.visible = false
		print(view, " no batches   ", await measure())
		for n in multis:
			n.visible = true
			n.cast_shadow = shadows[n]
		g.sun.shadow_enabled = false
		print(view, " no sun sh    ", await measure())
		g.sun.shadow_enabled = true
	quit()
