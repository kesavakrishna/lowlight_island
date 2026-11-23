extends SceneTree

func _initialize() -> void:
	call_deferred("walk")

func walk() -> void:
	var g=load("res://island.tscn").instantiate()
	g.world_seed=1057
	root.add_child(g)
	await physics_frame
	var path: PackedVector3Array=g.forest_walk
	g.set_physics_process(false)
	g.player.position=path[0]+Vector3.UP*(g.ground_surface_height(path[0])+.1)
	var frames:=0
	for i in range(1,path.size()):
		var arrived:=false
		for step in 210:
			await physics_frame
			var dir: Vector3=(path[i]-g.player.position)*Vector3(1,0,1)
			if dir.length()<.65:
				arrived=true
				break
			g.player.velocity=dir.normalized()*g.WALK+Vector3.UP*(g.player.velocity.y-18.0/60.0)
			g.player.move_and_slide()
			frames+=1
		if not arrived:
			print("Blocked at waypoint ",i," / ",path.size()," pos ",g.player.position," target ",path[i])
			for j in g.player.get_slide_collision_count():
				var col=g.player.get_slide_collision(j)
				print("contact ",col.get_collider().name," at ",col.get_position()," normal ",col.get_normal())
			quit(1)
			return
	print("Physical forest crossing ",(path.size()-1)*8," m in ",frames/60.0," s")
	quit()

