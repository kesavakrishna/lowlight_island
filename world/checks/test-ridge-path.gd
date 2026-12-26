extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var game=load("res://island.tscn").instantiate()
	game.world_seed=1057
	root.add_child(game)
	await physics_frame
	game.set_physics_process(false)
	var fails:=0
	for ridge in game.ridges:
		var center:=Vector3(ridge.x,0,ridge.z)
		var start:Vector3=center+game.side*71+game.axis*6*sin(71*.068)
		game.player.position=start+Vector3.UP*(game.ground_surface_height(start)+1.1)
		game.player.velocity=Vector3.ZERO
		var ok:=true
		for v in range(68,-1,-4):
			var target:Vector3=center+game.side*v+game.axis*6*sin(v*.068)
			var reached:=false
			for step in 150:
				await physics_frame
				var delta:Vector3=(target-game.player.position)*Vector3(1,0,1)
				if delta.length()<1:
					reached=true
					break
				game.player.velocity=delta.normalized()*4+Vector3.UP*(game.player.velocity.y-.3)
				game.clutter.walk(game.player)
			if !reached:
				ok=false
				print("Blocked at ",game.player.position," waypoint ",v)
				break
		print("PASS " if ok else "FAIL ","walk ridge ",ridge)
		if !ok:fails+=1
	game.free()
	quit(1 if fails else 0)
