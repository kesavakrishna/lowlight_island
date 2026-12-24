extends SceneTree
# Pictures of the first-person arms for review (player/arms.gd). Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script player/capture_arms.gd -- 1057 [parts]
# parts: a comma list of gestures, climb, swim, caught (default: all). Pictures go to world/review/<seed>/arms.
# Drives the real game step (island.step_world) frame by frame: climbing a tree hand over hand, the pull-up
# at the top, swimming, treading water, picking up planks, building, throwing a decoy, a hard landing,
# and hands up when caught.

var g
var folder := ""

func _initialize() -> void:
	call_deferred("run")

func frames(n: int, aim_tree = null) -> void:
	for i in range(n):
		g.time = 92.0
		g.step_world(1.0/60.0)
		if aim_tree != null:
			var at: Array = g.trunk_at(aim_tree, g.player.position.y) if g.skeletons.has(aim_tree.kind) else [aim_tree.trunk, 0.5]
			var c: Vector3 = at[0]
			var p: Vector3 = g.player.global_position
			if Vector2(c.x - p.x, c.z - p.z).length() > 0.05:
				g.player.look_at(Vector3(c.x, p.y, c.z), Vector3.UP)
		await RenderingServer.frame_post_draw

func shot(view: String) -> void:
	await RenderingServer.frame_post_draw
	var a = g.arms
	var detail := ""
	if a.state == "climb":
		var view_inv: Transform3D = g.camera.global_transform.affine_inverse()
		detail = " grips %s %s reach %s" % [view_inv*a.grip[0], view_inv*a.grip[1], a.reach_t]
	print(view, ": ", a.state, " visible=", a.visible, " wrists ", a.hand[0][0], " ", a.hand[1][0], detail, " ",
		error_string(root.get_texture().get_image().save_jpg(folder + "/" + view + ".jpg", 0.88)))

func run() -> void:
	var args := OS.get_cmdline_user_args()
	g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	var parts: PackedStringArray = (args[1] if args.size() > 1 else "gestures,climb,swim,caught").split(",")
	root.add_child(g)
	await physics_frame
	g.set_physics_process(false)
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	folder = ProjectSettings.globalize_path("res://world/review/%d/arms" % g.world_seed)
	DirAccess.make_dir_recursive_absolute(folder)
	g.started = true
	g.test_invisible = true
	g.arms.ignore_pause = true
	var camera: Camera3D = g.camera
	var start: Vector3 = g.player.global_position

	if "gestures" in parts:  # on open ground, at noon
		camera.rotation.x = -0.25
		await frames(20)
		g.wood += 4
		await frames(23)
		await shot("1-Grab")
		await frames(40)
		g.wood -= 1
		await frames(28)
		await shot("2-Build")
		await frames(40)
		g.decoys = 2
		await frames(2)
		g.decoys -= 1
		await frames(20)
		await shot("3-Throw")
		await frames(40)
		camera.rotation.x = -0.1
		g.arms.play("land")
		await frames(9)
		await shot("4-Landing")
		await frames(40)

	if "climb" in parts:  # a real tree with a fitted trunk, hand over hand
		var site = null
		var best := INF
		for s in g.perches:
			if s == g.landmark_perch or not g.skeletons.has(s.kind) or g.water.too_deep(s.base):
				continue
			var d: float = s.base.distance_to(start)
			if d < best and s.climb_anchor.y - s.base.y > 4.0:
				best = d
				site = s
		if site != null:
			g.perch = null
			g.player.global_position = site.base
			g.last_dry_ground = site.base
			g.player.velocity = Vector3.ZERO
			var c: Vector3 = site.trunk
			g.player.look_at(Vector3(c.x, site.base.y, c.z), Vector3.UP)
			camera.rotation.x = 0.3
			await frames(2)
			g.perch = null  # the foot of the trunk stands on the tree's own root wood
			print("action: ", g.action())
			g.interact()
			print("climb: ", g.climb_path.size(), " points, ", snappedf(site.climb_anchor.y - site.base.y, 0.1), " m")
			await frames(36, site)
			await shot("5-Climb")
			await frames(9, site)
			await shot("6-Climb-next-hold")
			camera.rotation.x = 0.0
			for i in range(900):
				if g.climb_path.is_empty():
					break
				await frames(1, site)
			await frames(8)
			camera.rotation.x = -0.35
			await frames(2)
			await shot("7-Pull-up")
			await frames(50)
			g.interact()  # climb down
			camera.rotation.x = 0.1
			await frames(30, site)
			await shot("8-Climb-down")
			for i in range(900):
				if g.climb_path.is_empty():
					break
				await frames(1, site)

	if "swim" in parts:  # in the lagoon
		var w = g.water
		var spot: Vector3 = w.lagoon_center + w.lagoon_out*40.0
		g.player.global_position = Vector3(spot.x, w.surface_at(spot) - 1.25, spot.z)
		g.player.velocity = Vector3.ZERO
		g.player.look_at(g.player.global_position + w.lagoon_out*10.0 + w.lagoon_along*4.0, Vector3.UP)
		camera.rotation.x = -0.12
		await frames(30)
		print("swimming: ", w.swimming, " depth ", w.depth_at(spot), " raft ", g.floaters.rafting, " perch ", g.perch, " path ", g.climb_path.size(), " at ", g.player.global_position)
		g.scripted_move = Vector3(0, 0, -1)
		await frames(40)
		await shot("9-Swim-stroke")
		await frames(30)
		await shot("10-Swim-sweep")
		g.scripted_move = Vector3.ZERO
		await frames(70)
		await shot("11-Treading-water")

	if "caught" in parts:
		g.player.global_position = start
		g.player.velocity = Vector3.ZERO
		await frames(10)
		g.ended = true
		g.kill_creature = g.creature
		g.creature.global_position = start - g.player.global_basis.z*2.2
		g.creature.show()
		for i in range(40):
			await RenderingServer.frame_post_draw
		await shot("12-Caught")
	quit()
