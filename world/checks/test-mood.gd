extends SceneTree
# The island's mood (world/mood.gd): while a creature hunts you the lamps die one by one, nearest the creature first, the
# mist closes in, the wind gets up, the flashlight cuts out and the cabin door slams and jams (world/doors.gd). When the
# creature gives up, all of it comes back. Nothing on the screen says so in numbers.

var failures := 0
var game
var hollow      # population.gd Creature: it stands where we put it and does what we say
var went_out := []   # the cabin's lamps, in the order they died
var came_back := []  # ...and in the order they lit again

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func steps(seconds: float, lamps := []) -> void:
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		await physics_frame
		for lamp in lamps:
			if lamp.life == 0.0 and lamp not in went_out:
				went_out.append(lamp)
			if lamp.life == 1.0 and lamp in went_out and lamp not in came_back:
				came_back.append(lamp)

func place(at: Vector3) -> void:
	game.player.position = at+Vector3.UP*0.15
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_mood_save.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.time = 200.0
	var s = game.story
	var door = game.doors.doors[0]
	var out: Vector3 = s.cabin_dir
	place(s.ground(s.cabin+out*10.0))
	hollow = game.population.add("Hollow", s.ground(s.cabin+out*32.0), 1)
	hollow.clip = "walk"
	hollow.body.visible = true
	game.light.visible = true
	var lamps: Array = game.lamps.lamps.filter(func(lamp) -> bool: return lamp.dies and lamp.light.is_visible_in_tree() and lamp.light.global_position.distance_to(s.cabin) < 18.0)

	await steps(3.0, lamps)
	var mist: float = game.atmosphere.volumetric_fog_density
	var fill: float = game.atmosphere.ambient_light_energy
	var wind: float = game.sound.ambience_weights()["wind_leaves"]
	report(game.mood.fury == 0.0 and went_out.is_empty() and door.jammed == 0.0 and game.me.light, "a creature that only walks by leaves everything as it was")
	report(lamps.size() >= 3, "the cabin has a lamp inside and lanterns on the way to it (%d)" % lamps.size())

	# It sees you and runs.
	hollow.clip = "run"
	await steps(1.6, lamps)
	report(game.mood.fury == 1.0, "the island is furious while something hunts you")
	report(game.atmosphere.volumetric_fog_density > mist*1.5 and game.atmosphere.ambient_light_energy < fill*0.5, "mist closes in and the night gets darker (mist %.3f to %.3f)" % [mist, game.atmosphere.volumetric_fog_density])
	report(game.sound.ambience_weights()["wind_leaves"] > wind+0.2, "the wind gets up")
	report(door.jammed == 0.0, "the door waits until you are nearly there")
	place(s.ground(door.middle+out*5.0))
	await steps(0.1, lamps)
	report(door.jammed > 0.0 and door.block.collision_layer == 1, "then it slams in your face")
	place(door.middle+out*1.0)
	report(s.action() == "jammed", "you can try the jammed door (%s)" % s.label(s.action()))
	place(s.ground(s.cabin+out*10.0))
	var failed := false
	var worked_again := false
	for i in 90:
		await steps(0.15, lamps)
		if game.mood.torch_out > 0.0:
			game.refresh_local()
			failed = failed or not game.me.light
		elif failed:
			game.refresh_local()
			worked_again = worked_again or game.me.light
	report(failed and worked_again, "the flashlight cuts out and comes back, and gives nobody away while it is dead")
	report(door.jammed <= 0.0 and door.block.collision_layer == 0 and door.rest > 0.0, "the door opens again, and leaves you alone for a while")
	var by_distance := lamps.duplicate()
	by_distance.sort_custom(func(a, b) -> bool: return a.light.global_position.distance_to(hollow.body.position) < b.light.global_position.distance_to(hollow.body.position))
	report(went_out == by_distance, "the lamps die one by one, nearest the creature first (%d of %d)" % [went_out.size(), lamps.size()])

	# It gives up.
	hollow.clip = "walk"
	await steps(12.0, lamps)
	by_distance.reverse()
	report(came_back == by_distance, "they light again one by one when it gives up (%d of %d)" % [came_back.size(), lamps.size()])
	report(game.mood.fury == 0.0 and absf(game.atmosphere.volumetric_fog_density-mist) < mist*0.35, "the mist draws back and the island is calm")

	# Never on anyone.
	door.rest = 0.0
	place(door.middle)
	await steps(0.1)
	hollow.clip = "run"
	await steps(2.0)
	report(door.jammed <= 0.0, "a door never slams on someone standing in it")

	report(game.lamps.lamps.all(func(lamp) -> bool: return not lamp.dies or lamp.light not in [s.lamp_light, s.beam, game.light]), "the lighthouse lamp and your flashlight are never put out for good")
	s.threats.alert = 0.8
	game.detection = 0.5
	game.update_hud(0.1)
	report(not game.hud.troubles.any(func(t: Array) -> bool: return "alert" in t[0].to_lower() or "aware" in t[0].to_lower() or "%" in t[0]), "how much you've been noticed is never on the screen")
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)
