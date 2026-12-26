extends SceneTree
# Every log you step over (world/clutter.gd LOW), small and big, is walked over uphill and downhill on every slope it may
# lie on. No island is built: each gets a strip of ground and a walker of its own, so this takes seconds.
const SLOPES := [0, 10, 20, 28, 35]   # clutter.clear() lets them lie on up to 35 degrees

func _initialize() -> void:
	call_deferred("test")

func test() -> void:
	var clutter = preload("res://world/clutter.gd").new()
	var yard := Node3D.new()
	root.add_child(yard)
	clutter.g = yard
	var lanes := []
	for name in clutter.LOW:
		for size in [0.75, 1.3]:
			for slope in SLOPES:
				for way in [-1.0, 1.0]:   # downhill, uphill
					var tilt := Basis(Vector3.RIGHT, deg_to_rad(slope))   # the ground rises toward -z
					var at := Vector3(lanes.size()*20.0, 0, 0)
					var ground := StaticBody3D.new()
					ground.add_child(solid(BoxShape3D.new(), 0.0))
					ground.get_child(0).shape.size = Vector3(12, 2, 30)
					ground.transform = Transform3D(tilt, at-tilt.y)
					yard.add_child(ground)
					var mesh := BoxMesh.new()
					clutter.low[mesh] = clutter.LOW[name]
					clutter.step_over(mesh, [Transform3D(tilt.scaled_local(Vector3.ONE*size), at)])
					var walker := CharacterBody3D.new()   # as island.gd makes the player
					walker.collision_mask = 1 | clutter.STEP_OVER
					walker.add_child(solid(CapsuleShape3D.new(), 0.55))
					walker.get_child(0).shape.radius = 0.33
					walker.get_child(0).shape.height = 1.1
					walker.floor_snap_length = 0.34
					walker.floor_max_angle = clutter.WALKABLE
					yard.add_child(walker)
					walker.position = at+tilt*Vector3(0.1, 0.1, way*2.5)
					lanes.append({"walker": walker, "way": way, "goal": -1.5*cos(deg_to_rad(slope)), "over": false,
						"name": "%s x%.2f, %d degrees %s" % [name, size, slope, "uphill" if way > 0.0 else "downhill"]})
	await physics_frame
	for frame in 240:   # 4 s each
		await physics_frame
		for lane in lanes:
			var walker: CharacterBody3D = lane.walker
			lane.over = lane.over or walker.position.z*lane.way < lane.goal
			if not lane.over:
				walker.velocity = Vector3(0, walker.velocity.y-18.0/60.0, -lane.way*4.7)
				clutter.walk(walker)
	var stopped := lanes.filter(func(lane): return not lane.over).map(func(lane): return lane.name)
	print("%s you can walk over every log, uphill and downhill (%d of %d)" % ["PASS" if stopped.is_empty() else "FAIL", lanes.size()-stopped.size(), lanes.size()])
	if not stopped.is_empty():
		print("  stopped by ", stopped)
	var lax := lanes.filter(func(lane): return not is_equal_approx(lane.walker.floor_max_angle, clutter.WALKABLE)).size()
	print("%s past the log, a steep slope is a wall again (%d not)" % ["PASS" if lax == 0 else "FAIL", lax])
	quit(0 if stopped.is_empty() and lax == 0 else 1)

func solid(shape: Shape3D, up: float) -> CollisionShape3D:
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position.y = up
	return holder
