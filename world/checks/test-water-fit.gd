extends SceneTree
# v8 water fit: does the drawn water sit in the ground? Samples every fresh-water triangle (vertices, edge
# midpoints, centre) against the real terrain and world/water.gd, and a grid over the land against the sea.
#   "hanging"   : drawn water above dry ground (water.body_at says there is no water there)
#   "deep over" : the same, by more than 1.7 m (you could walk under it)
#   "sea inland": land below the sea's surface that the sea plane would cover, but is not sea
# Run: engine/Godot_console.exe --headless --path . --script world/checks/test-water-fit.gd -- <seed>

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	g.set_meta("no_population", true)
	root.add_child(g)
	await physics_frame
	var w = g.water
	var points := 0
	var hanging := 0
	var deep := 0
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var examples: Array[Vector3] = []
	for child in g.get_children():
		if not (child is MeshInstance3D) or not (child.material_override is ShaderMaterial) or not g.waters.has(child.material_override) or child.has_meta("decor_water"):  # v9: the small forest streams and puddles are decoration
			continue
		var arrays: Array = (child as MeshInstance3D).mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for t in range(0, verts.size(), 3):
			var a: Vector3 = verts[t]
			var b: Vector3 = verts[t+1]
			var c: Vector3 = verts[t+2]
			for p: Vector3 in [a, b, c, (a+b)*0.5, (b+c)*0.5, (a+c)*0.5, (a+b+c)/3.0]:
				points += 1
				var ground: float = g.ground_surface_height(p)
				var over: float = p.y-ground
				if over < 0.1:
					continue
				var body: Dictionary = w.body_at(Vector3(p.x, ground, p.z))
				if body.type != w.NONE and body.surface > p.y-0.3:
					continue  # real water here, at about this level
				hanging += 1
				if over > 1.7:
					deep += 1
				if over > worst:
					worst = over
					worst_at = p
				if examples.size() < 12 and (examples.is_empty() or examples.back().distance_to(p) > 40.0):
					examples.append(p)
	print("fresh water: %d sample points, %d hanging (%.2f%%), %d over 1.7 m, worst %.2f m at %s" % [points, hanging, 100.0*hanging/maxf(points, 1), deep, worst, worst_at])
	for e in examples:
		print("   hanging at ", Vector3i(e))
	# The sea plane over low inland ground.
	var sea_inland := 0
	var sea_examples: Array[Vector3] = []
	for z in range(-1250, 1250, 4):
		for x in range(-1250, 1250, 4):
			var p := Vector3(x, 0, z)
			var ground: float = g.ground_surface_height(p)
			if ground > w.SEA_BASE+0.25:
				continue
			var body: Dictionary = w.body_at(Vector3(x, ground, z))
			if body.type == w.NONE:
				sea_inland += 1
				if sea_examples.size() < 8 and (sea_examples.is_empty() or sea_examples.back().distance_to(p) > 40.0):
					sea_examples.append(Vector3(x, ground, z))
	print("sea inland: %d cells of 4 m (%.0f m2)" % [sea_inland, sea_inland*16.0])
	for e in sea_examples:
		print("   sea over land at ", Vector3i(e), " ground %.2f" % e.y)
	quit(0)
