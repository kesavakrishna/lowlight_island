extends SceneTree
# Scans fixed islands for the two checks that failed now and then on random islands: the cave's interior is
# open (smoke_island.gd "cave has usable interior") and every jungle canopy crossing can be walked
# (test-jungle-v2.gd). Prints the seed and what blocks it, so a failure can be replayed.
# Usage: --script world/checks/scan-flaky.gd -- FIRST_SEED COUNT
var failures := 0

func _initialize(): call_deferred("scan")

func blocker(g, from: Vector3, to: Vector3) -> String:
	var hit: Dictionary = g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if hit.is_empty():
		return ""
	var body: Node = hit.collider
	return "%s (%s) at %s" % [body.name, body.get_parent().name if body.get_parent() else "", hit.position.snapped(Vector3.ONE * 0.1)]

# The jungle check's walk: follow the crossing with player physics; true if the player gets 90% across.
func walk(g, a: Vector3, b: Vector3) -> bool:
	var dir := (b-a)*Vector3(1,0,1)
	var along := dir.normalized()
	var across := along.cross(Vector3.UP)
	var start := 0.09
	g.player.position = a.lerp(b,start)+across*(0.55*sin(start*TAU))+Vector3.UP*(0.85*sin(start*TAU)+0.36)
	g.player.velocity = Vector3.ZERO
	for i in range(900):
		await physics_frame
		var t: float = (g.player.position-a).dot(along)/dir.length()
		if t > 0.90:
			return true
		var target := a.lerp(b,t+0.03)+across*0.55*sin((t+0.03)*TAU)
		var move: Vector3 = ((target-g.player.position)*Vector3(1,0,1)).normalized()*4.0
		g.player.velocity = move+Vector3.UP*(g.player.velocity.y-18/60.0)
		g.player.move_and_slide()
		if g.player.position.y < a.lerp(b,t).y-3:
			break
	var t: float = (g.player.position-a).dot(along)/dir.length()
	print("  stuck at t=%.2f, blocked ahead by: %s" % [t, blocker(g, g.player.position+Vector3.UP*0.9, g.player.position+Vector3.UP*0.9+along*1.5)])
	return false

func scan():
	var args := OS.get_cmdline_user_args()
	var first := int(args[0]) if args.size() > 0 else 1
	var count := int(args[1]) if args.size() > 1 else 10
	for seed_value in range(first, first + count):
		var g = load("res://island.tscn").instantiate()
		g.world_seed = seed_value
		root.add_child(g)
		await physics_frame
		await physics_frame
		var what: String = blocker(g, g.hideouts.cave_pose * Vector3(0, 1, -4), g.hideouts.cave_pose * Vector3(0, 1, 1))
		if what != "":
			failures += 1
			print("FAIL seed %d: cave interior blocked by %s" % [seed_value, what])
		else:
			print("PASS seed %d: cave interior open" % seed_value)
		for span in g.jungle_bridges:
			var ok: bool = await walk(g, span[0], span[1])
			if not ok:
				failures += 1
				print("FAIL seed %d: jungle crossing %s -> %s not walkable" % [seed_value, span[0].snapped(Vector3.ONE * 0.1), span[1].snapped(Vector3.ONE * 0.1)])
		print("seed %d: %d jungle crossings checked" % [seed_value, g.jungle_bridges.size()])
		g.queue_free()
		await process_frame
	quit(1 if failures else 0)
