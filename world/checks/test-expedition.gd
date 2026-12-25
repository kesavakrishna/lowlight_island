extends SceneTree
# Expedition mode (story/expedition.gd): sites, walking into them with player physics, every pickup,
# the underwater locker, rope climbs, fitting and lighting the lamp, the day wrap, the ship, and the two
# new ways to lose (the Hollow nest, running out of air). Run with LOWLIGHT_SOLO_CREATURE=1.

var failures := 0

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func make(seed_value: int):
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = "user://test_expedition_save.json"  # never touch a player's real save or journal
	story_script.lore_path = "user://test_expedition_lore.json"
	var game = load("res://island.tscn").instantiate()
	game.world_seed = seed_value
	root.add_child(game)
	await physics_frame
	game.time = 60.0  # daylight
	return game

func walk(game, target: Vector3, tolerance := 0.6) -> bool:
	var player: CharacterBody3D = game.player
	for step in range(1800):
		await physics_frame
		var delta := (target-player.position)*Vector3(1, 0, 1)
		if delta.length() < tolerance:
			return true
		player.velocity = delta.normalized()*game.WALK+Vector3.UP*(player.velocity.y-18.0/60.0)
		player.move_and_slide()
	print("  stopped at ", player.position, " heading to ", target)
	return false

func place(game, at: Vector3) -> void:
	game.player.position = at+Vector3.UP*0.15
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null

func steps(game, seconds: float) -> void:
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		if game.ended:
			return

func pickup(game, id: String) -> Dictionary:
	for p in game.story.pickups:
		if p.id == id:
			return p
	return {}

func check() -> void:
	for seed_value in [1057, 92745, 80313]:
		var game = await make(seed_value)
		var s = game.story
		var extra := ["lantern", "smoke_pots", "machete", "page_skiff", "motor_head", "petrol", "oars"]   # the gear and the skiff: test-tools, test-skiff
		var own: Array = s.pickups.filter(func(p: Dictionary) -> bool: return not (p.id in extra or p.id.begins_with("herbs_")))
		report(s != null and own.size() == 22, "seed %d expedition built, %d pickups (and %d of the gear and the skiff), %d rope climbs" % [seed_value, own.size(), s.pickups.size()-own.size(), s.ropes.size()])
		report(s.ropes.size() >= 1, "seed %d at least one rope climb" % seed_value)
		report(s.skiff.exists() and s.skiff.at.distance_to(s.lighthouse) > 150.0, "seed %d has the keeper's skiff on a far beach" % seed_value)
		var sites := {"cabin": s.cabin, "lighthouse": s.lighthouse, "station": s.station, "camp": s.camp, "hut": s.hut}
		var bad: Array = []
		for name_key in sites:
			var p: Vector3 = sites[name_key]
			if game.coast_depth(p) < 3.0 or game.swamp_weight(p) > 0.3 or p.y < -0.2:
				bad.append(name_key)
		report(bad.is_empty(), "seed %d sites on dry land %s (lighthouse %d m, station %.0f m high, mine %d m)" % [seed_value, bad,
			Vector2(s.lighthouse.x, s.lighthouse.z).length(), s.station.y, Vector2(s.mine_start.x, s.mine_start.z).length()])
		report(game.swamp_weight(s.lab) > 0.9 and s.lab_floor <= -1.12, "seed %d lab in the lake, floor %.2f" % [seed_value, s.lab_floor])

		# Walk into the cabin and up to the journal.
		var right: Vector3 = s.cabin_dir.cross(Vector3.UP)
		place(game, s.ground(s.cabin+s.cabin_dir*5.5))
		var inside: bool = await walk(game, s.cabin+s.cabin_dir*0.6)
		inside = inside and await walk(game, pickup(game, "journal").pos, 1.0)
		report(inside and s.sheltered(game.player.position), "seed %d walk in through the cabin door to the journal" % seed_value)

		# Walk the mine from outside the entrance to the core.
		var route: Array = s.mine_cells.duplicate()
		route.reverse()
		place(game, s.cell_center(route[0])+s.mine_dir*4.5)
		var through := true
		for c in route.slice(0, route.size()-6)+[Vector2i(1, 0)]:  # down the tunnel, into the chamber by its middle (no corner-cutting)
			var reached: bool = await walk(game, s.cell_center(c))
			through = through and reached
		var at_core: bool = await walk(game, s.cell_center(Vector2i(0, 0)), 1.2)
		through = through and at_core
		report(through and s.indoor_at(game.player.position) > 0.9, "seed %d walk the mine tunnel to the core (dark inside)" % seed_value)

		# Walk the lab walkway and down the ramp to the locker.
		place(game, s.ground(s.shore+s.lab_dir*2.0))
		var lab_ok: bool = await walk(game, Vector3(s.lab.x, 0, s.lab.z)+s.lab_dir*3.4)
		var at_locker: bool = await walk(game, pickup(game, "lens").pos, 0.8)
		lab_ok = lab_ok and at_locker
		report(lab_ok and absf(game.player.position.y-s.lab_floor) < 0.4, "seed %d walkway and ramp to the locker (standing at %.2f)" % [seed_value, game.player.position.y])

		# Every pickup.
		for id in ["page_wreck", "journal", "rope", "mask", "page_hut", "page_lab", "core", "page_mine", "fuel", "binoculars", "page_station", "page_camp"]:
			var p := pickup(game, id)
			place(game, p.pos)
			game.interact()
		report(s.pages.size() >= 7 and s.items.has("grapple") and s.items.has("mask") and s.items.has("core") and s.items.has("fuel"),
			"seed %d pickups: %d pages, items %s" % [seed_value, s.pages.size(), s.items.keys()])
		report(game.carrying, "seed %d the fuel can is a heavy load (no sprinting)" % seed_value)

		# The lens: crouched under water at the locker for six seconds, with the mask.
		place(game, Vector3(pickup(game, "lens").pos.x, s.lab_floor, pickup(game, "lens").pos.z))
		game.crouched = true
		steps(game, 0.5)
		game.interact()
		steps(game, 6.5)
		report(s.items.has("lens") and not game.ended and s.submerged, "seed %d pried the lens free under water (breath %d%%)" % [seed_value, roundi(s.breath*100)])
		game.crouched = false

		# Rope climbs.
		for r in s.ropes:
			place(game, r[0])
			game.interact()
			var started: bool = not game.climb_path.is_empty()
			steps(game, 12.0)
			steps(game, 1.0)
			var top: Vector3 = r[1]
			var near := Vector2(game.player.position.x-top.x, game.player.position.z-top.z).length()
			report(started and near < 2.0 and game.player.position.y > top.y-1.0, "seed %d rope up %.1f m (ends %.1f m from the top)" % [seed_value, top.y-r[0].y, near])

		# Fit the parts, light the lamp, sit out a night, board at dawn.
		place(game, s.lighthouse_door)
		report(game.action() == "install", "seed %d lighthouse offers to fit the parts" % seed_value)
		game.interact()
		report(game.action() == "light", "seed %d lighthouse ready to light" % seed_value)
		game.interact()
		place(game, s.jetty_end.lerp(s.lighthouse, 0.3)+Vector3.UP*1.0)
		steps(game, 1.0)
		report(absf(game.player.position.y-0.3) < 0.3 or game.player.position.y > 0.3, "seed %d stand on the jetty (y %.2f)" % [seed_value, game.player.position.y])
		var day: int = s.day
		game.time = game.DAY+20.0
		steps(game, 0.2)
		game.time = game.NIGHT-2.05
		steps(game, 0.5)
		report(s.day == day+1 and game.time < game.DAY and s.ship_ready, "seed %d the clock wraps to day %d and the ship arrives" % [seed_value, s.day])
		place(game, s.jetty_end)
		report(game.action() == "board", "seed %d board at the jetty" % seed_value)
		game.interact()
		report(game.ended and game.notice.text.begins_with("ESCAPED"), "seed %d escaped" % seed_value)
		game.free()
		await process_frame

	# The Hollow nest wakes to a flashlight and catches you.
	var nest = await make(1057)
	var st = nest.story
	place(nest, st.cell_center(Vector2i(1, 0)))
	nest.light.visible = true
	steps(nest, 2.5)
	var awake: bool = st.sleepers.any(func(x) -> bool: return x.state != "sleep")
	steps(nest, 6.0)
	report(awake and nest.ended and nest.notice.text.contains("Hollow"), "nest wakes to the flashlight and catches the player")
	nest.free()
	await process_frame
	# Crouched, light off, still: the nest sleeps on.
	nest = await make(1057)
	st = nest.story
	place(nest, st.cell_center(Vector2i(1, 0)))
	nest.crouched = true
	steps(nest, 5.0)
	report(not nest.ended and st.sleepers.all(func(x) -> bool: return x.state == "sleep"), "crouched in the dark beside the nest, nothing wakes (stir %d%%)" % roundi(st.stir*100))
	nest.free()
	await process_frame
	# No mask: you can't hold your breath long enough.
	var drown = await make(1057)
	var sd = drown.story
	var lens: Dictionary = {}
	for p in sd.pickups:
		if p.id == "lens":
			lens = p
	place(drown, Vector3(lens.pos.x, sd.lab_floor, lens.pos.z))
	drown.crouched = true
	steps(drown, 0.5)
	drown.interact()
	steps(drown, 7.0)
	report(drown.ended and drown.notice.text.contains("air") and not sd.items.has("lens"), "without the mask you run out of air before the locker opens")
	drown.free()
	await process_frame
	quit(1 if failures else 0)
