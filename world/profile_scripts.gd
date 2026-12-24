extends SceneTree
# Speed pass: what the per-frame code costs at a view, timed call by call (no rendering noise). Every node's
# _process (the island's with its light update, as in play when the clock runs) and the game step
# (step_world, 60 times a second). Needs a window:
#   engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_scripts.gd -- 1057

const FRAMES := 240

var g

func _initialize() -> void:
	call_deferred("run")

func eye(p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	g.set_physics_process(false)
	g.started = true
	var s = g.story
	var jungle: Vector3 = Vector3(g.jungles[0].x, 0, g.jungles[0].z) if not g.jungles.is_empty() else s.cabin
	var views := {"Crash": [eye(Vector3.ZERO), eye(g.axis*40.0+g.side*10.0, 1.0), 20.0],
		"Jungle": [eye(jungle), eye(jungle+g.axis*20.0, 2.0), 90.0],
		"Summit": [eye(s.station+Vector3(6, 0, 4)), eye(Vector3.ZERO, 0.0), 90.0],
		"Crash night": [eye(Vector3.ZERO), eye(g.axis*40.0+g.side*10.0, 1.0), 200.0]}
	var lines: Array[String] = []
	for view in views:
		var pose: Array = views[view]
		g.player.position = pose[0]-Vector3.UP*1.65
		g.player.velocity = Vector3.ZERO
		g.camera.look_at(pose[1], Vector3.UP)
		g.time = pose[2]
		for i in range(60):
			await process_frame
		var nodes: Array = [g]+g.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.is_processing())
		var cost := {}
		for n in nodes:
			n.set_process(false)
			cost[n] = 0
		var stepping := 0
		var light := 0
		for i in range(FRAMES):
			await process_frame
			for n in nodes:
				if n == g:
					g.last_light_time = -1.0  # in play the clock moves every frame
				var t := Time.get_ticks_usec()
				n._process(1.0/60.0)
				cost[n] += Time.get_ticks_usec()-t
			var t2 := Time.get_ticks_usec()
			g.step_world(1.0/60.0)
			stepping += Time.get_ticks_usec()-t2
			g.time = pose[2]
			g.player.position = pose[0]-Vector3.UP*1.65
			var t3 := Time.get_ticks_usec()
			g.update_light(g.time)
			light += Time.get_ticks_usec()-t3
		for n in nodes:
			n.set_process(true)
		lines.append(view)
		lines.append("  %-34s %7.3f ms per call" % ["step_world (60 a second)", stepping/1000.0/FRAMES])
		lines.append("  %-34s %7.3f ms" % ["update_light (each frame)", light/1000.0/FRAMES])
		var order := nodes.duplicate()
		order.sort_custom(func(a, b) -> bool: return cost[a] > cost[b])
		for n in order:
			var what: String = (n.get_script().resource_path.get_file() if n.get_script() != null else String(n.name)) + " _process"
			lines.append("  %-34s %7.3f ms" % [what, cost[n]/1000.0/FRAMES])
	for line in lines:
		print(line)
	quit()
