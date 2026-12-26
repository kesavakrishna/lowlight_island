extends SceneTree
# What a storm looks like (world/storm.gd) and the last scene of a run (world/ending.gd): rain falls outside and not
# indoors or under water, everything gets wet and dries again, a bolt strikes somewhere and is gone in half a second; and
# every ending plays to its end, in every kind of place, cleans up after itself and can be skipped with a key.
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-endings.gd

var failures := 0
var game

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func place(at: Vector3) -> void:
	game.player.global_position = game.story.ground(at)+Vector3.UP*0.1
	game.camera.global_position = game.player.global_position+Vector3.UP*1.65

# Somewhere on the island that `suits`.
func find(suits: Callable) -> Vector3:
	var luck := RandomNumberGenerator.new()
	luck.seed = 9
	for i in 100000:
		var p := Vector3(luck.randf_range(-650, 650), 0, luck.randf_range(-650, 650))
		if suits.call(p):
			return p
	return Vector3.INF

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_endings_save.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.set_physics_process(false)
	var s = game.story
	var open := find(func(p: Vector3) -> bool: return game.gen.coast_at(p) > 40.0 and game.regional_cover(p) < 0.1 and game.water.depth_at(p) <= 0.0 and game.tree_clearance(p, 6.0) and not game.karst.in_rock(p, 5.0))
	var steep := find(func(p: Vector3) -> bool: return game.gen.coast_at(p) > 40.0 and game.ground_grade(p) > 0.5 and game.water.depth_at(p) <= 0.0 and game.tree_clearance(p, 3.0))
	var deep := find(func(p: Vector3) -> bool: return game.water.depth_at(p) > 2.0 and game.water.depth_at(p) < 4.0)
	var marsh := find(func(p: Vector3) -> bool: return game.water.depth_at(p) > 0.3 and game.water.depth_at(p) < 0.7 and game.swamp_weight(p) > 0.5)

	# ---- a storm ----
	var storm = s.weather.storm
	place(open)
	storm.step(0.1, 0.0, 0.0)
	report(not storm.raining and not storm.rain.visible and not storm.splashes.visible, "a fair day is dry")
	for i in 120:
		storm.step(1.0/60.0, 1.0, 0.0)
	report(storm.raining and storm.rain.visible and storm.splashes.visible and storm.leaves.visible, "in a storm it rains, drops burst and leaves fly")
	report(storm.soaked > 0.02 and storm.soaked < 0.2, "the ground gets wet bit by bit (%.2f after 2 s)" % storm.soaked)
	for i in 60:
		storm.step(1.0, 1.0, 0.0)
	report(is_equal_approx(storm.soaked, 1.0), "after a minute all is wet")
	for i in 60:
		storm.step(1.0, 0.0, 0.0)
	report(not storm.raining and storm.soaked > 0.5, "when the rain stops it is still wet (%.2f a minute later)" % storm.soaked)
	game.player.global_position = s.cell_center(s.mine_cells[1])+Vector3.UP*0.2
	storm.step(0.1, 1.0, 0.0)
	report(not storm.rain.visible, "no rain falls down in the mine")
	place(open)
	var near := INF
	var far := 0.0
	for i in 30:
		var away: float = storm.strike()
		near = minf(near, away)
		far = maxf(far, away)
	storm.flicker(0.01)
	var lit: bool = storm.bolt.visible and storm.glare.visible and game.flash > 0.4
	for i in 40:
		storm.flicker(1.0/60.0)
	report(near >= 180.0 and far <= 950.0 and lit, "lightning strikes 180 to 950 m away and lights the island (%.0f to %.0f)" % [near, far])
	report(not storm.bolt.visible and not storm.glare.visible and game.flash == 0.0, "and is gone within half a second")
	report(storm.strike(game.player.global_position) < 3.0, "it can strike right where you stand")
	for i in 40:
		await process_frame
	report(not storm.bolt.visible and game.flash == 0.0, "and goes out by itself, also when the run is over")
	game.time = 172.0
	var seen := [0, 0]   # with a steady nerve, and with hardly any left
	for i in 20:
		game.nerve = 1.0 if i < 10 else 0.2
		storm.strike()
		game.glimpse()
		seen[0 if i < 10 else 1] += int(game.glimpsed != null)
		for k in 30:
			storm.flicker(1.0/60.0)
		game.update_phantom(0.0)
	report(seen[0] == 0 and seen[1] >= 5 and game.glimpsed == null, "at night, with your nerve going, the flash shows someone (%d of 10), and then nobody" % seen[1])
	game.nerve = 1.0
	await process_frame

	# ---- the end ----
	var ending = game.ending
	ending.setup(game)
	if s.ship == null:
		s.build_ship()
	for scene in [["ship", open, "leaving on the ship"], ["skiff", open, "leaving on the skiff"], ["", open, "taken in the open"], ["", steep, "taken on a hillside"], ["", marsh, "taken in the marsh"],
			["", deep, "drowned"], ["", s.cabin_floor, "taken in the cabin"]]:
		if scene[1] == Vector3.INF:
			report(false, "no place for: "+scene[2])
			continue
		place(scene[1])
		if scene[1] == s.cabin_floor:
			game.player.global_position = s.cabin_floor+Vector3.UP*0.1
		var before: int = game.get_child_count()
		var frames := Engine.get_process_frames()
		var shots := 0
		ending.play(scene[0])
		var most := 0
		var buried := 0.0
		var stayed := 0   # Hollows still there the morning after, when only you should be
		while ending.running and Engine.get_process_frames()-frames < 60*30:
			most = maxi(most, ending.cast.size())
			if ending.view.current:
				shots += 1
				buried = maxf(buried, ending.buried())
				if ending.cast.any(func(thing) -> bool: return thing.has_method("outfit")):
					stayed = maxi(stayed, ending.cast.filter(func(thing) -> bool: return thing.visible and thing.has_node("Moves")).size())
			await process_frame
		await process_frame
		var took := (Engine.get_process_frames()-frames)/60.0
		report(not ending.running and most > 0 and shots > 60 and took > 8.0 and took < 20.0, "%s: plays to its end (%.0f s, %d in it)" % [scene[2], took, most])
		report(ending.cast.is_empty() and game.get_child_count() == before, "%s: leaves nothing behind" % scene[2])
		report(buried < 0.01, "%s: you never see through the ground (%.2f m)" % [scene[2], buried])
		if scene[0] == "":
			report(stayed == 0, "%s: in the morning nobody else is there" % scene[2])
	place(open)
	ending.play("")
	for i in 60:
		await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	ending._input(key)
	report(not ending.running, "any key skips it")
	for i in 150:
		await process_frame
	report(ending.cast.is_empty() and not ending.running, "and nothing of it comes back")
	game.finish(false, "a test")
	report(not ending.running, "it never plays in a check")
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)
