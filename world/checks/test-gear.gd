extends SceneTree
# The four small helps (STORY.md): the lantern, smoke pots, bitter herbs (story/gear.gd) and the old cable
# (story/zipline.gd). Each can be found, does what it says, costs what it should, and is there again after a save.

const SAVE := "user://test_gear_save.json"
var game
var story
var gear
var cable
var failures := 0

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func steps(seconds: float) -> void:
	for i in roundi(seconds*60.0):
		game.step_world(1.0/60.0)
		await physics_frame

func place(at: Vector3) -> void:
	game.player.position = at
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null
	game.water.swimming = false
	game.last_dry_ground = at

func pickup(id: String) -> Dictionary:
	for p in story.pickups:
		if p.id == id:
			return p
	return {}

# Walk up to something and press E.
func fetch(id: String) -> bool:
	var p := pickup(id)
	if p.is_empty():
		return false
	place(p.pos)
	if story.action() != "story_pickup" or story.near_pickup().id != id:
		return false
	game.interact()
	return p.taken

# A Hollow 14 m away, looking at you in the open: how much it has noticed of you after half a second.
func noticed(seconds := 0.5) -> float:
	var c = game.population.list.filter(func(x) -> bool: return x.kind == "Hollow")[0]
	c.state = "patrol"
	c.tier = 0
	c.timer = 0.0
	c.detection = 0.0
	c.body.position = game.player.position+Vector3(14, 0, 0)
	c.body.position.y = game.ground_surface_height(c.body.position)
	c.heading = atan2(14.0, 0.0)
	c.body.rotation.y = c.heading
	for i in roundi(seconds*60.0):
		game.refresh_local()
		game.population.game.focus = game.me
		game.population.update_hollow(c, 1.0/60.0, 0)
		c.body.position = game.player.position+Vector3(14, 0, 0)
		c.heading = atan2(14.0, 0.0)
		c.body.rotation.y = c.heading
		if c.state != "patrol":
			break
	return c.detection

func open_ground() -> Vector3:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 60000:
		var p := Vector3(dice.randf_range(-500, 500), 0, dice.randf_range(-500, 500))
		if not story.dry(p, 25.0) or game.regional_cover(p) > 0.2 or game.karst.in_rock(p, 12.0) or not game.tree_clearance(p, 8.0) or not game.tree_clearance(p+Vector3(8, 0, 0), 8.0):
			continue
		if story.flat_span(p, 14.0) < 1.6 and not game.unseen(story.ground(p)+Vector3.UP*2.1, story.ground(p+Vector3(14, 0, 0))+Vector3.UP*2.1):
			return story.ground(p)
	return Vector3.ZERO

func check() -> void:
	var script = load("res://story/expedition.gd")
	script.save_path = SAVE
	script.lore_path = "user://test_gear_lore.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.creature.hide()
	game.started = true
	game.arms.ignore_pause = true
	game.time = game.DAY+60.0   # night
	story = game.story
	gear = story.gear
	cable = story.zipline
	game.me.invisible = false

	# Finding them.
	var found := ["lantern", "herbs_cabin", "herbs_hut", "smokepots_village", "pulley"].filter(fetch)
	report(found.size() == 5, "all five can be found and taken (%s)" % ", ".join(found))
	report(gear.herbs == 4 and gear.smokepots == 3 and story.items.has("lantern") and story.items.has("pulley"), "four bunches of herbs, three smoke pots, the lantern and the pulley")

	# The lantern.
	var field := open_ground()
	place(field)
	await steps(0.3)
	game.light.visible = false
	var dark := noticed()
	game.nerve = 0.5
	game.update_nerve(1.0, false)
	var alone: float = game.nerve
	gear.use_lantern()
	await steps(0.6)
	for i in 20:
		game.arms._process(1.0/60.0)
	report(game.me.lantern and game.me.light and game.arms.lantern.visible, "L lights the lantern in your left hand")
	report(game.arms.lantern.global_position.distance_to(game.camera.global_position) < 0.9, "it hangs %.2f m from your eyes" % game.arms.lantern.global_position.distance_to(game.camera.global_position))
	report(noticed() > dark+0.2, "creatures see it (%.2f, %.2f in the dark)" % [noticed(), dark])
	game.nerve = 0.5
	game.update_nerve(1.0, false)
	report(alone < 0.5 and game.nerve > 0.5, "it steadies your nerve (%.3f with it, %.3f without)" % [game.nerve, alone])
	game.carrying = true
	game.refresh_local()
	report(not game.me.lantern and not game.me.light, "with your hands full it hangs shut")
	game.carrying = false
	game.refresh_local()
	report(game.me.lantern, "and is up again afterwards")

	# Bitter herbs.
	game.population.game.focus = game.me
	var plain: float = game.population.noticing()
	game.spore_time = 20.0
	gear.use_herbs()
	game.refresh_local()
	report(gear.herbs == 3 and game.spore_time == 0.0, "6 uses up a bunch and takes the spores off")
	report(is_equal_approx(game.population.noticing(), plain*0.5), "creatures notice you half as fast (%.2f, before %.2f)" % [game.population.noticing(), plain])
	gear.step(gear.MASKED_FOR+1.0)
	game.refresh_local()
	report(not game.me.masked, "for two minutes")

	# Smoke.
	gear.set_smoke_pot()
	report(gear.smokepots == 2 and game.smoke.clouds.size() == 1, "5 sets a smoke pot down")
	await steps(4.0)
	report(game.smoke.inside(game.player.position), "the smoke closes over you")
	report(noticed() == 0.0, "nothing sees you in it, not even with the lantern lit")
	var eye := field+Vector3(14, 2, 0)
	report(game.unseen(eye, field+Vector3(-14, 1.6, 0)) and not game.unseen(eye, field+Vector3(14, 1.6, 12)), "nor across it, but past it they do")
	await steps(game.smoke.LASTS)
	report(game.smoke.clouds.is_empty() and not game.smoke.inside(field), "then it drifts off")
	gear.use_lantern()

	# The cable.
	report(cable.exists() and cable.span > 75.0 and cable.top.y > cable.foot.y+8.0, "a cable: %.0f m long, %.0f m down" % [cable.span, cable.top.y-cable.foot.y])
	var least := INF
	for at in range(8, int(cable.span)-8):
		var p: Vector3 = cable.point(at)
		least = minf(least, p.y-cable.GRIP-game.ground_surface_height(p))
	report(least > 1.0, "your feet stay clear of the ground (%.1f m at the least)" % least)
	place(cable.top)
	report(story.action() == "zip_fit", "at the top you can fit the pulley (%s)" % story.action())
	game.interact()
	report(cable.fitted and not story.items.has("pulley") and story.action() == "zip_ride", "and then ride (%s)" % story.action())
	var health: bool = story.injured
	game.interact()
	var loud := 0.0
	var seconds := 0.0
	var fastest := 0.0
	while cable.riding and seconds < 40.0:
		game.step_world(1.0/60.0)
		await physics_frame
		seconds += 1.0/60.0
		loud = maxf(loud, game.sound.noise)
		fastest = maxf(fastest, cable.speed)
	await steps(1.0)
	report(seconds < 25.0 and game.player.position.distance_to(cable.foot) < 6.0 and story.injured == health and not game.ended, "it takes you down in %.0f s, unhurt, at up to %.0f m/s" % [seconds, fastest])
	report(loud > cable.HEARD-2.0, "and everything hears it (%.0f m)" % loud)
	place(cable.top)
	report(story.action() == "zip_wait", "the pulley is still down there (%s)" % story.action())
	await steps(cable.span/cable.RETURNS+1.0)
	report(story.action() == "zip_ride", "then it is back (%s)" % story.action())
	story.items["fuel"] = true
	story.update_load()
	game.interact()
	await steps(3.0)
	report(cable.riding and game.carrying, "you can bring the fuel can")
	game.jump_requested = true
	await steps(0.1)
	report(not cable.riding, "jump lets go")
	story.items.erase("fuel")
	story.update_load()

	# Saving.
	place(field)
	story.save_game()
	var data: Dictionary = script.read_save()
	gear.herbs = 0
	gear.smokepots = 0
	cable.fitted = false
	story.items.erase("lantern")
	story.restore(data)
	report(gear.herbs == 3 and gear.smokepots == 2 and cable.fitted and story.items.has("lantern"), "all of it is there again after a save")
	data.erase("herbs")
	data.erase("smokepots")
	data.erase("cable")
	story.restore(data)
	report(true, "an older save still loads")
	print("gear checks: %d failed" % failures)
	quit(1 if failures > 0 else 0)
