extends SceneTree
# Water update phases 2-3 (world/water.gd, world/floaters.gd): the seabed and the showcase lagoon, water
# bodies and flow, the sea's waves, swimming (floating, diving, breath, stamina, drowning), river
# currents, the refuge from land creatures, floating crates, the raft, and falling into deep water.

var failures := 0
const SAVE := "user://test_water_save.json"
const LORE := "user://test_water_lore.json"

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func make(seed_value := 1057):
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = SAVE
	story_script.lore_path = LORE
	var game = load("res://island.tscn").instantiate()
	game.world_seed = seed_value
	root.add_child(game)
	await physics_frame
	game.time = 60.0
	game.population.enabled = false
	return game

func done(game) -> void:
	game.free()
	await process_frame

func place(game, at: Vector3) -> void:
	game.player.position = at
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null
	game.water.swimming = false

func steps(game, seconds: float) -> void:
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		await physics_frame
		if game.ended:
			return

func deep_lagoon_spot(game, depth := 2.2) -> Vector3:
	var w = game.water
	for k in range(400):
		var a := 20.0+k*0.35
		var p: Vector3 = w.lagoon_center+w.lagoon_out*a+w.lagoon_along*(w.channel_b if k < 200 else w.channel_b+30.0)
		if w.depth_at(p) > depth and w.body_at(p).type == w.SEA:
			return p
	return Vector3.INF

func check() -> void:
	var game = await make()
	var w = game.water
	var s = game.story
	# Seabed, lagoon and water bodies.
	var off: Vector3 = w.lagoon_center+w.lagoon_out*400.0
	report(game.elevation(game.axis*-600.0) < -15.0 or game.coast_depth(game.axis*-600.0) > -60.0, "the open sea shelves deep offshore")
	report(w.lagoon_on, "showcase lagoon placed at %s" % str(w.lagoon_center.round()))
	var inside: Vector3 = w.lagoon_center+w.lagoon_out*w.LAGOON_MID+w.lagoon_along*(w.channel_b+40.0)
	var crest := Vector3.INF  # the shallowest point of the reef ring (coral heads inside are deeper)
	for k in range(500):
		var q: Vector3 = w.lagoon_center+w.lagoon_out*(w.LAGOON_MID+k*0.3)+w.lagoon_along*(w.channel_b+50.0)
		if w.reef_mask(q) > 0.5 and (crest == Vector3.INF or w.depth_at(q) < w.depth_at(crest)):
			crest = q
	report(w.depth_at(inside) > 0.6 and w.depth_at(inside) < 3.6, "the lagoon is shallow (%.1f m)" % w.depth_at(inside))
	report(crest != Vector3.INF and w.depth_at(crest) < 0.9, "the reef crest is just awash (%.2f m)" % (w.depth_at(crest) if crest != Vector3.INF else -1.0))
	var beyond: Vector3 = w.lagoon_center+w.lagoon_out*(w.REEF_AT+45.0)+w.lagoon_along*(w.channel_b+40.0)
	report(w.depth_at(beyond) > 8.0, "beyond the reef it drops away (%.1f m)" % w.depth_at(beyond))
	var lake: Dictionary = w.body_at(game.lake_outlet)
	report(lake.type == w.LAKE, "the big lake is a lake")
	# World v7: a wading spot with a real current (rivers now have fords and raised banks, so a fixed
	# fraction can land on either): 0.5-1.3 m deep, flowing at least 0.8 m/s.
	var river_p: Vector3 = game.river_points([0.4])[0]
	for r in game.gen.rivers:
		var found := false
		for q: Vector3 in r.points:
			var b: Dictionary = w.body_at(q)
			if b.type == w.RIVER and b.flow.length() > 0.8 and w.depth_at(q) > 0.5 and w.depth_at(q) < 1.3:
				river_p = q
				found = true
				break
		if found:
			break
	var river: Dictionary = w.body_at(river_p)
	report(river.type == w.RIVER and river.flow.length() > 0.5, "rivers flow (%.1f m/s)" % river.flow.length())
	var h0: float = w.sea_surface(off)
	w.time += 2.7
	var h1: float = w.sea_surface(off)
	report(absf(h1-h0) > 0.02 and absf(h0-w.SEA_BASE) < 1.2, "the sea's waves move (%.2f -> %.2f)" % [h0, h1])
	# Swimming: float at the surface.
	var deep := deep_lagoon_spot(game, 3.5)  # deep enough to sink and to fall into (world v7)
	if deep == Vector3.INF:
		deep = deep_lagoon_spot(game)
	report(deep != Vector3.INF, "found swimming water in the lagoon (%.1f m)" % (w.depth_at(deep) if deep != Vector3.INF else 0.0))
	place(game, Vector3(deep.x, w.SEA_BASE-1.0, deep.z))
	await steps(game, 4.0)
	var head: float = game.player.position.y+1.42
	report(w.swimming and absf(head-w.surface_at(game.player.position)) < 0.45 and not game.ended, "afloat: head at the surface (%.2f m off)" % (head-w.surface_at(game.player.position)))
	# Dive with C and hold it: without the mask you run out of air.
	key(KEY_C, true)
	await steps(game, 2.0)
	var dived: float = game.player.position.y
	report(dived < w.SEA_BASE-1.4 and s.submerged, "C dives under (%.1f m)" % dived)
	await steps(game, 6.0)
	key(KEY_C, false)
	report(game.ended and game.notice.text.contains("air"), "without the mask you drown")
	await done(game)
	# No stamina: you sink.
	game = await make()
	w = game.water
	place(game, Vector3(deep.x, w.SEA_BASE-1.0, deep.z))
	game.story.items["mask"] = true
	await steps(game, 2.0)
	var floating: float = game.player.position.y
	game.stamina = 0.0
	await steps(game, 3.0)
	report(game.player.position.y < floating-0.8, "out of stamina you sink (%.2f -> %.2f)" % [floating, game.player.position.y])
	# Wading in a river: the current carries you downstream.
	place(game, river_p+Vector3.UP*0.2)
	await steps(game, 0.3)
	var start: Vector3 = game.player.position
	await steps(game, 3.0)
	var moved: Vector3 = game.player.position-start
	var flow_dir: Vector3 = w.body_at(start).flow.normalized()
	report(moved.dot(flow_dir) > 1.0, "the river current pushes you downstream (%.1f m)" % moved.dot(flow_dir))
	# The refuge: land creatures won't go into deep water.
	report(w.too_deep(deep) and not w.too_deep(w.lagoon_center-w.lagoon_out*8.0), "deep water is too deep for land creatures, the beach isn't")
	game.population.enabled = true
	var hollow = game.population.add("Hollow", w.lagoon_center-w.lagoon_out*2.0+Vector3.UP*0.0, 1)
	hollow.body.position.y = game.ground_surface_height(hollow.body.position)
	hollow.tier = 1
	for i in range(240):
		game.population.move(hollow, deep, 6.0, 1.0/30.0)
	report(not w.too_deep(hollow.body.position), "a Hollow chasing a swimmer stops at the water's edge (%.1f m deep)" % w.depth_at(hollow.body.position))
	game.population.enabled = false
	# A crate floats.
	var crate: RigidBody3D = game.floaters.make_crate(Vector3(deep.x+3.0, w.SEA_BASE+0.5, deep.z))
	game.player.position = crate.global_position+Vector3(4, 0, 0)
	for i in range(300):
		await physics_frame
	var crate_water: float = w.surface_at(crate.global_position)
	report(crate.global_position.y > crate_water-0.7 and crate.global_position.y < crate_water+0.6, "a crate floats (%.2f m from the surface)" % (crate.global_position.y-crate_water))
	# The raft: build at the water's edge, board, paddle, step off.
	var edge := Vector3.INF
	for along in [40.0, 20.0, 60.0, 0.0, 80.0, -20.0, 100.0]:  # World v7: several lines (a river or delta may cut one)
		for k in range(330):
			var q: Vector3 = w.lagoon_center+w.lagoon_out*(k*0.25-40.0)+w.lagoon_along*(w.channel_b+along)
			q.y = game.ground_surface_height(q)
			if w.body_at(q).type == w.NONE and w.depth_at(q+w.lagoon_out*6.0) > 0.6:
				edge = q
				break
		if edge != Vector3.INF:
			break
	report(edge != Vector3.INF, "found the lagoon's edge for the raft")
	place(game, edge+Vector3.UP*0.1)
	game.player.look_at(game.player.position+w.lagoon_out*5.0)
	game.wood = 6
	var build_key: String = game.action()
	game.interact()
	report(build_key == "build_raft" and game.floaters.raft != null and game.wood == 0, "build a raft from 6 planks at the water's edge (%s)" % build_key)
	for i in range(60):
		await physics_frame
	place(game, game.floaters.raft.global_position+w.lagoon_along*1.5)
	var board_key: String = game.action()
	game.interact()
	report(board_key == "board_raft" and game.floaters.rafting, "board the raft")
	game.camera.global_basis = Basis.looking_at(w.lagoon_out)
	var raft_start: Vector3 = game.floaters.raft.global_position
	for i in range(300):  # W held: the paddle stroke (movement keys need a captured mouse, so drive it directly)
		game.floaters.raft_step(1.0/60.0, Vector3(0, 0, -1))
		await physics_frame
	await steps(game, 5.0)
	var paddled: float = (game.floaters.raft.global_position-raft_start).dot(w.lagoon_out)
	report(paddled > 2.0, "paddle the raft where you look (%.1f m)" % paddled)
	report(game.player.position.distance_to(game.floaters.raft.global_position) < 1.0, "you ride on the raft")
	game.interact()
	report(not game.floaters.rafting, "step off the raft")
	await done(game)
	# Falling into deep water doesn't hurt.
	game = await make()
	w = game.water
	place(game, Vector3(deep.x, w.SEA_BASE+10.0, deep.z))
	await steps(game, 3.0)
	report(w.swimming and not game.story.injured and not game.ended, "a 10 m fall into deep water lands you swimming, unhurt")
	await done(game)
	for path in [SAVE, LORE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)
