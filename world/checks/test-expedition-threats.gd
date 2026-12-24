extends SceneTree
# Expedition stages 3-5 (story/threats.gd, story/weather.gd, story/sites.gd, saving): the island alert,
# falls and bandages, flares, the lighthouse siege, the Mire Stalker, the Canopy Gliders, the Lowlight,
# storms (lightning, flash flood, landslide), tides, the optional sites, the sinkhole and watchtower,
# saving and resuming, and the hidden ending. Runs with the full creature population.

var failures := 0
const SAVE := "user://test_expedition_save.json"
const LORE := "user://test_expedition_lore.json"

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func make(seed_value := 1057, resume := false):
	var script = load("res://island.gd")
	script.mode_read = true
	script.expedition_mode = true
	script.resume = resume
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = SAVE
	story_script.lore_path = LORE
	var game = load("res://island.tscn").instantiate()
	game.world_seed = seed_value
	root.add_child(game)
	await physics_frame
	if not resume:
		game.time = 60.0
	return game

func done(game) -> void:
	game.free()
	await process_frame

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

func open_ground(game, near: Vector3) -> Vector3:
	for k in range(400):
		var a := k*2.399
		var p: Vector3 = near+Vector3(cos(a), 0, sin(a))*(10.0+k*0.6)
		p.y = game.ground_surface_height(p)
		if game.coast_depth(p) > 10.0 and game.swamp_weight(p) < 0.1 and game.ground_grade(p) < 0.2 and game.canopy_cover(p) < 0.05 and game.tree_clearance(p, 3.0) and not game.karst.in_rock(p, 3.0) and game.story.indoor_at(p) == 0.0:
			return p
	return near

func pickup(game, id: String) -> Dictionary:
	for p in game.story.pickups:
		if p.id == id:
			return p
	return {}

func check() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	# ---- alert, falls, bandages, flares, weather, tides, sites, sinkhole, tower, saving -----------
	var game = await make()
	var s = game.story
	game.population.enabled = false
	var spot: Vector3 = open_ground(game, Vector3(60, 0, 40))
	place(game, spot)
	game.time = 150.0
	var before: float = s.threats.alert
	game.light.visible = true
	steps(game, 10.0)
	game.light.visible = false
	report(s.threats.alert > before+0.1 and game.alert_boost() > 0.0, "flashlight at night raises the island alert (%.2f -> %.2f)" % [before, s.threats.alert])
	game.time = 60.0
	place(game, spot+Vector3.UP*7.0)
	steps(game, 2.0)
	report(s.injured and not game.ended and s.speed_factor() < 1.0 and s.heavy(), "a 7 m fall injures (slower, no sprinting)")
	var bandages: int = s.bandages
	s.use_bandage()
	report(not s.injured and s.bandages == bandages-1, "a bandage heals the injury")
	s.flares = 1
	var alert_before: float = s.threats.alert
	s.threats.use_flare()
	report(s.flares == 0 and s.threats.alert > alert_before, "firing a flare uses it and raises the alert")
	# Storm, landslide.
	place(game, spot)
	s.weather.force_storm()
	steps(game, 4.0)
	report(s.weather.storm_on and game.weather_dim > 0.3 and s.weather.rain.emitting, "a storm darkens the sky and rains (dim %.2f)" % game.weather_dim)
	s.weather.storm_time = 61.0
	steps(game, 0.1)
	report(s.collapsed.size() == 1, "a storm landslide buries a rope climb")
	var buried: Array = s.ropes[s.collapsed[0]]
	place(game, buried[0])
	report(game.action() != "rope", "a buried rope can't be climbed")
	s.weather.today = "clear"
	steps(game, 0.2)
	# Tides.
	var period: float = (game.NIGHT-2.0-game.FIRST_DAWN)*0.5
	game.time = period*1.25
	steps(game, 0.05)
	var high: float = game.sea_offset
	game.time = period*1.75
	steps(game, 0.05)
	report(high > 0.45 and game.sea_offset < -0.45 and s.weather.sea != null, "tides raise and lower the sea (%.2f / %.2f)" % [high, game.sea_offset])
	game.time = 60.0
	# Optional sites: all on dry land (the plane in its marsh), every pickup.
	var x = s.sites
	var bad: Array = []
	for name_key in ["shipwreck", "village", "tower", "sinkhole"]:
		var p: Vector3 = x.get(name_key)
		if game.coast_depth(p) < 1.5 or game.swamp_weight(p) > 0.3 or not p.is_finite():
			bad.append(name_key)
	report(bad.is_empty() and game.swamp_weight(x.plane) > 0.5, "optional sites placed (bad: %s)" % str(bad))
	var wood: int = game.wood
	for id in ["flaregun", "decoys", "page_ship", "bandages_plane", "page_plane", "planks_village", "glowsticks", "bandage_village", "page_village"]:
		place(game, pickup(game, id).pos)
		game.interact()
	report(s.flares == 3 and game.wood == wood+6 and s.glowsticks == 6 and s.pages.size() == 3, "optional pickups: flares %d, planks +%d, glow sticks %d, pages %d" % [s.flares, game.wood-wood, s.glowsticks, s.pages.size()])
	s.drop_glowstick()
	report(s.glowsticks == 5, "drop a glow stick")
	# Sinkhole into the mine and back.
	place(game, s.ground(x.sinkhole+Vector3(6.2, 0, 0)))
	var down_key: String = game.action()
	game.interact()
	var in_mine: bool = s.indoor_at(game.player.position) > 0.9
	place(game, x.chamber_rope)
	var up_key: String = game.action()
	game.interact()
	report(down_key == "sink_down" and in_mine and up_key == "sink_up" and Vector2(game.player.position.x-x.sinkhole.x, game.player.position.z-x.sinkhole.z).length() < 8.0,
		"sinkhole rope drops into the mine chamber and climbs back out")
	# Watchtower climb and spotting.
	place(game, s.ground(x.tower+Vector3.RIGHT*2.4))
	var tower_key: String = game.action()
	game.interact()
	steps(game, 6.0)
	var up: bool = x.on_tower()
	x.spot()
	report(tower_key == "tower_up" and up, "climb the watchtower (spotted %d creatures)" % x.spotted)
	# Save, resume.
	s.day = 3
	game.time = 100.0
	s.injured = true
	s.collapsed.clear()
	s.collapse_rope(0, true)
	var where: Vector3 = game.player.position
	s.save_game()
	await done(game)
	var again = await make(1057, true)
	var r = again.story
	report(r.day == 3 and absf(again.time-100.0) < 0.01 and r.injured and r.flares == 3 and r.pages.size() == 3 and r.collapsed.has(0)
		and again.player.position.distance_to(where) < 0.5 and r.items.has("flaregun") and pickup(again, "flaregun").taken,
		"save and resume: day %d, %d pages, injured %s" % [r.day, r.pages.size(), r.injured])
	report(r.remembered_pages().size() >= 3, "found pages are remembered across expeditions")
	# Hidden ending: every page.
	for i in range(r.PAGES.size()):
		if not r.pages.has(i):
			r.pages.append(i)
	r.interact("board")
	report(again.ended and again.notice.text.contains("every page"), "all pages give the hidden ending")
	await done(again)

	# ---- the lighthouse siege on the final night -------------------------------------------------
	game = await make()
	s = game.story
	for part in ["core", "lens", "fuel"]:
		s.items[part] = true
	place(game, s.lighthouse_door)
	game.interact()
	game.interact()
	report(s.lit, "lamp lit")
	game.time = 150.0
	place(game, s.lighthouse+s.sea_dir*0.8)
	game.wood = 3
	place(game, s.door_point()+s.sea_dir*1.2)
	var close_key: String = game.action()
	game.interact()
	report(close_key == "lh_close" and s.door_closed, "close the lighthouse door from inside")
	var reinforce_key: String = game.action()
	game.interact()
	report(reinforce_key == "lh_reinforce" and s.door_hp > s.DOOR_START, "reinforce the door with a plank (%d)" % roundi(s.door_hp))
	s.door_hp = s.DOOR_MAX  # a fully prepared door (6 more planks)
	place(game, s.lighthouse+s.sea_dir*0.8)
	game.crouched = true    # quiet: crouched, light off
	var hp: float = s.door_hp
	var lowest := hp
	var woke := false
	while game.night_active() and not game.ended:
		steps(game, 1.0)
		lowest = minf(lowest, s.door_hp)
		woke = woke or not s.threats.lowlight.is_empty()
	steps(game, 1.0)
	report(s.threats.hunters_total > 0 and woke, "the lit lamp brings hunters (%d) and wakes the Lowlight" % s.threats.hunters_total)
	report(lowest < hp and s.threats.spent.size() > 0, "Hollows besiege the door, then give up (%d gave up, door %d -> %d)" % [s.threats.spent.size(), roundi(hp), roundi(lowest)])
	report(not game.ended and not s.door_broken and s.ship_ready, "quiet behind a fully reinforced door, you hold the lighthouse until the ship comes at dawn")
	await done(game)

	# ---- Mire Stalker -----------------------------------------------------------------------------
	game = await make()
	s = game.story
	game.population.enabled = false
	game.time = 150.0
	var water := Vector3.INF
	var lurker: Dictionary = {}
	for st in s.threats.stalkers:
		for k in range(200):
			var a := k*2.399
			var q: Vector3 = st.home+Vector3(cos(a), 0, sin(a))*(3.0+k*0.08)
			q.y = game.ground_surface_height(q)
			if s.threats.water_at(q) and q.y > -1.25 and q.y < s.threats.surface_at(q)-0.2 and not s.threats.near_ford(q):
				water = q
				lurker = st
				break
		if water != Vector3.INF:
			break
	report(water != Vector3.INF, "found wading water by a Stalker")
	place(game, water)
	steps(game, 12.0)
	report(game.ended and game.notice.text.contains("Mire Stalker"), "a Mire Stalker takes a player wading at night")
	await done(game)
	game = await make()
	s = game.story
	game.population.enabled = false
	game.time = 60.0
	place(game, water)
	steps(game, 8.0)
	report(not game.ended, "the same water is safe by day")
	await done(game)

	# ---- Canopy Gliders ---------------------------------------------------------------------------
	var knocked := false
	var held := true
	for crouch in [false, true]:
		game = await make()
		s = game.story
		game.population.enabled = false
		game.time = 150.0
		var tree = null
		for site in game.perches:
			if site != game.landmark_perch and game.canopy_cover(site.seat) > 0.35 and site.seat.y-game.ground_surface_height(site.seat) > 3.0:
				tree = site
				break
		place(game, tree.seat)
		game.crouched = crouch
		for i in range(25*60):
			game.perch = tree  # stay up the tree, at the trunk
			game.player.position = tree.seat
			game.player.velocity = Vector3.ZERO
			game.step_world(1.0/60.0)
			if game.ended or s.threats.knockdowns > 0 or s.threats.holds > 1:
				break
		if crouch:
			held = s.threats.knockdowns == 0 and s.threats.holds > 0
		else:
			knocked = s.threats.knockdowns > 0
		print("  (gliders, crouched %s: %d knockdowns, %d holds)" % [crouch, s.threats.knockdowns, s.threats.holds])
		await done(game)
	report(knocked, "gliders knock a standing climber out of a jungle tree at night")
	report(held, "crouched at the trunk, the climber holds on")

	# ---- the Lowlight ------------------------------------------------------------------------------
	game = await make()
	s = game.story
	game.population.enabled = false
	place(game, open_ground(game, Vector3(-80, 0, 30)))
	game.time = 150.0
	s.threats.alert = 1.0
	steps(game, 1.0)
	var awake: bool = not s.threats.lowlight.is_empty()
	s.flares = 1
	var body: Node3D = s.threats.lowlight.body if awake else null
	report(awake and body.get_node("Skeleton/Chest/Breath").playing and body.get_node(s.threats.lowlight.foot).playing, "the Lowlight can be heard breathing and walking")
	if awake:
		body.position = game.player.position+Vector3(12, 0, 0)
		s.threats.use_flare()
	var stunned: bool = awake and s.threats.lowlight.stun > 0.0
	if awake:
		s.threats.lowlight.stun = 0.0
		body.position = game.player.position+Vector3(2.5, 0, 0)
		body.position.y = game.ground_surface_height(body.position)
	steps(game, 2.0)
	report(awake and stunned and game.ended and game.notice.text.contains("Lowlight"), "the Lowlight wakes at full alert, a flare stuns it, and up close it kills")
	await done(game)

	# ---- lightning on the heights, the flash flood ---------------------------------------------------
	game = await make()
	s = game.story
	game.population.enabled = false
	var summit := Vector3.INF
	for k in range(3000):
		var a := k*2.399
		var q: Vector3 = s.station+Vector3(cos(a), 0, sin(a))*(6.0+k*0.07)
		q.y = game.ground_surface_height(q)
		if q.y > s.weather.STRIKE_HEIGHT+3.0 and game.canopy_cover(q) < 0.1 and s.indoor_at(q) == 0.0 and game.ground_grade(q) < 0.4 and game.tree_clearance(q, 2.0) and not game.karst.in_rock(q, 2.0):
			summit = q
			break
	place(game, summit)
	s.weather.force_storm()
	steps(game, 12.0)
	report(summit != Vector3.INF and game.ended and game.notice.text.contains("Lightning"), "lightning strikes a player exposed on the heights (%.0f m)" % summit.y)
	await done(game)
	game = await make()
	s = game.story
	game.population.enabled = false
	place(game, s.station)
	s.weather.force_storm()
	steps(game, 12.0)
	report(not game.ended, "sheltering in the station hut is safe from lightning")
	await done(game)
	game = await make()
	s = game.story
	game.population.enabled = false
	var gorge := Vector3.INF
	for k in range(300):
		var a := k*2.399
		var q: Vector3 = game.plunge_pool+Vector3(cos(a), 0, sin(a))*(14.0+k*0.05)
		q.y = game.ground_surface_height(q)
		if game.freshwater_distance(q) > 1.0 and q.y < game.plunge_pool.y+3.0 and q.y > game.plunge_pool.y-0.2 and game.coast_depth(q) > 4.0:
			gorge = q
			break
	place(game, gorge)
	s.weather.force_storm()
	s.weather.storm_time = 41.0
	steps(game, 10.0)
	report(gorge != Vector3.INF and s.injured and Vector2(game.player.position.x-game.plunge_pool.x, game.player.position.z-game.plunge_pool.z).length() > 30.0,
		"the flash flood sweeps a player out of the gorge and injures them")
	await done(game)

	for path in [SAVE, LORE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)
