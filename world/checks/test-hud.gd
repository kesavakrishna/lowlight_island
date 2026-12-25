extends SceneTree
# What is on the screen (ui/hud.gd): nothing when nothing is going on, a word when something is, and never how much a
# creature has noticed you, which you hear as your own heartbeat. Also the sounds of what your hands do, and the decoy.

var failures := 0
var game
var hud

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func steps(seconds: float) -> void:
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		await physics_frame

func place(at: Vector3) -> void:
	game.player.position = at
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null

func heard(what: String) -> int:
	return game.sound.played.count("actions/"+what)

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_hud_save.json"
	load("res://story/expedition.gd").lore_path = "user://test_hud_lore.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.started = true
	game.time = 60.0
	hud = game.hud
	var s = game.story

	# Calm, by day, in the open.
	place(game.field+Vector3.UP*0.3)
	await steps(0.5)
	report(hud.goal != "" and hud.goal_time > 0.0, "what to do next shows at the start (\"%s\")" % hud.goal)
	await steps(10.0)
	report(hud.goal_time == 0.0 and hud.rows.is_empty() and hud.troubles.is_empty() and hud.gauges.is_empty() and hud.changes.is_empty(),
		"ten quiet seconds later the screen is empty %s %s" % [hud.rows, hud.troubles])

	# Things that happen to you.
	game.stamina = 40.0
	await steps(0.1)
	report(hud.gauges.has("stamina"), "your breath shows once you've been running")
	game.stamina = 100.0
	s.injured = true
	game.snare_time = 1.0
	await steps(0.1)
	report(hud.troubles.size() == 2, "roots and a wound are named %s" % [hud.troubles.map(func(t: Array) -> String: return t[0])])
	s.injured = false
	game.snare_time = 0.0

	# Planks: what E does, the sound, and how many you have now.
	var cache: Node3D = game.supply_caches.filter(func(c: Node3D) -> bool: return c.visible)[0]
	place(cache.position+Vector3(1.0, 0.4, 0.6))
	await steps(0.3)
	report(not hud.rows.is_empty() and hud.rows[0][1] == "Take the planks", "beside planks: %s" % [hud.rows])
	game.interact()
	await steps(0.1)
	report(hud.changes.has("planks") and hud.counted("planks") == "4 planks" and heard("planks") == 1, "taking them shows \"%s\" and is heard" % hud.counted("planks"))
	await steps(5.0)
	report(hud.changes.is_empty(), "and goes away again")

	# How much you've been noticed is only ever heard.
	game.sound.played.clear()
	await steps(3.0)
	report(heard("heart") == 0, "your heart is quiet when nothing is near")
	game.time = 180.0
	for i in 180:
		game.detection = 0.7
		game.chase = false
		game.step_world(1.0/60.0)
		await physics_frame
	report(heard("heart") >= 3 and hud.troubles.is_empty(), "something half sees you: %d heartbeats in 3 s, and nothing on the screen" % heard("heart"))
	game.detection = 0.0
	game.time = 60.0

	# The decoy, thrown by day.
	place(game.field+Vector3.UP*0.3)
	await steps(0.3)
	var before := get_nodes_named("decoy")
	game.throw_decoy()
	await steps(0.4)
	var clocks := get_nodes_named("decoy")
	report(game.decoys == 1 and clocks.size() == before.size()+1 and heard("throw") == 1, "a thrown decoy flies")
	if clocks.size() > before.size():
		var clock = clocks.back()
		await steps(2.0)
		var off: float = absf(clock.to.y-game.ground_surface_height(clock.to))
		report(clock.age > 1.5 and clock.position.distance_to(clock.to) < 0.3 and off < 0.6, "it lies %.1f m away on the ground (%.2f m off it)" % [clock.position.distance_to(game.player.position), off])
		report(clock.voice.stream == game.sound.sound_set("actions/clock_ring"), "and rings")

	# Pages and the map.
	s.pages.assign([0, 1, 2])
	s.show_journal(1)
	s.journal.turn(1)
	report(s.journal.visible and s.journal.shown == 2 and s.journal.pages.size() == 3, "the journal opens and its pages turn")
	s.journal.hide()
	game.island_map.toggle()
	game.island_map._process(0.0)
	var on_paper: bool = game.island_map.places().all(func(p: Array) -> bool: return game.island_map.chart.get_rect().has_point(game.island_map.to_map(p[1])))
	report(on_paper and game.island_map.places().size() == 8, "every place is on the map")
	game.island_map.toggle()
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)

func get_nodes_named(script_name: String) -> Array:
	return game.get_children().filter(func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path.get_file() == script_name+".gd")
