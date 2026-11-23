extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ",detail)
	if not ok: failures += 1

func walk(game, target: Vector3, tolerance: float) -> float:
	var player: CharacterBody3D = game.player
	var speed: float = 3.05 if game.carrying else game.WALK
	for step in range(5400):
		await physics_frame
		var delta := (target-player.position)*Vector3(1,0,1)
		if delta.length()<tolerance: return step/60.0
		player.velocity = delta.normalized()*speed + Vector3.UP*(player.velocity.y-18.0/60.0)
		player.move_and_slide()
	print("Stopped at ",player.position," heading to ",target)
	return INF

func pictures(game, seed_value: int) -> void:
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.current = true
	for layer in game.find_children("*","CanvasLayer",true,false): layer.hide()
	var reach: float = game.outlet_length*.58
	for view in ["Map","Riverbank","Grove"]:
		game.time = 90
		game.update_light()
		if view=="Map":
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.keep_aspect = Camera3D.KEEP_WIDTH
			camera.size = 1510
			camera.far = 2400
			var center: Vector3 = game.axis*415
			camera.position = center+Vector3.UP*1200
			camera.look_at(center,-game.side)
			game.atmosphere.fog_enabled = false
		else:
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			game.atmosphere.fog_enabled = true
			var pos: Vector3 = game.outlet_point(reach)+game.outlet_side*15 if view=="Riverbank" else game.side*7+game.axis*3
			camera.position = pos+Vector3.UP*(game.ground_surface_height(pos)+1.75)
			camera.look_at(game.outlet_point(reach+35)+Vector3.UP*1.1 if view=="Riverbank" else game.tree+Vector3.UP*9)
		for i in 5: await RenderingServer.frame_post_draw
		var frame_start := Time.get_ticks_usec()
		for i in 15: await RenderingServer.frame_post_draw
		print(view," sample FPS ",snappedf(15000000.0/maxf(1,Time.get_ticks_usec()-frame_start),.1))
		var path := "res://../ForestStudy-v2/.godot/coast-review/playable-%d-%s.jpg" % [seed_value,view]
		report(root.get_texture().get_image().save_jpg(path,.91)==OK,"capture "+view)
	game.camera.current = true
	camera.free()

func check() -> void:
	for seed_value in [1057,80313,92745]:
		var start := Time.get_ticks_msec()
		var game = load("res://island.tscn").instantiate()
		game.world_seed = seed_value
		root.add_child(game)
		await physics_frame
		await physics_frame
		print("Seed ",seed_value," world build ms ",Time.get_ticks_msec()-start)
		if "--pictures" in OS.get_cmdline_user_args():
			await pictures(game,seed_value)
		var span := 0
		for x in range(-240,1101,5):
			for z in range(-550,551,10):
				if game.coast_depth(game.axis*x+game.side*z)>0:
					span+=5
					break
		report(span>=1100 and span<=1320,"seed %d mainland and islets span %d m" % [seed_value,span])
		var seen := {}
		var models := {}
		for kind in game.coast_models: models[game.flora[kind]] = kind
		for node in game.get_children():
			var model: Mesh
			if node is MeshInstance3D: model=node.mesh
			elif node is MultiMeshInstance3D and node.multimesh: model=node.multimesh.mesh
			if model and models.has(model): seen[models[model]]=true
		var missing: Array = game.coast_models.filter(func(kind): return not seen.has(kind))
		report(missing.is_empty(),"coastal models present %d/23, missing %s" % [seen.size(),missing])
		var tip: Vector4 = game.landforms[4]
		var coast_start: Vector3 = game.axis*(tip.x+34)+game.side*(tip.y+game.islet_side*tip.w*.78)
		var coast_end: Vector3 = game.axis*game.landforms[-1].x+game.side*game.landforms[-1].y
		var low := INF
		for step in 80:
			low = minf(low,game.ground_surface_height(coast_start.lerp(coast_end,step/79.0)))
		report(low> -1.3 and low< -1.21,"shoal route stays above deep water (lowest %.2f m)" % low)
		var seconds := 0.0
		seconds += await walk(game,game.battery.position,1.8)
		game.interact()
		report(game.carrying,"walk from crash to battery")
		seconds += await walk(game,game.radio,2.25)
		game.interact()
		report(game.powered,"carry battery to radio")
		seconds += await walk(game,game.axis*18,1.1)
		seconds += await walk(game,-game.axis*14-game.side*3,1.1)
		seconds += await walk(game,game.dock,3.3)
		report(seconds<game.NIGHT,"physical rescue route takes %.1f s before the boarding window" % seconds)
		game.time = game.NIGHT+.1
		game.interact()
		report(game.ended,"board at dawn")
		game.free()
		await process_frame
	quit(1 if failures else 0)
