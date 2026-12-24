extends SceneTree
# World update: where does the player get wedged? Walks the player from many random dry spots in random
# directions (turning every few seconds) and lists every place the safety net (island.unstick) had to free
# them, with what they were pressed against. Headless:
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-stuck.gd -- [seed] [walks]
# Passes when fewer than 1 in 10 walks needed freeing (it reports every case either way).

const SAVE := "user://test_stuck_save.json"
const LORE := "user://test_stuck_lore.json"

func _initialize() -> void:
	call_deferred("check")

func colliders(game) -> String:
	var names := {}
	for i in range(game.player.get_slide_collision_count()):
		var hit: Object = game.player.get_slide_collision(i).get_collider()
		var label := "?"
		if hit is Node:
			var node := hit as Node
			label = str(node.get_meta("asset")) if node.has_meta("asset") else node.get_class()
			if node == game.terrain_body:
				label = "terrain"
			elif node.has_meta("climbable"):
				label = "tree"
		names[label] = true
	return ", ".join(names.keys())

func check() -> void:
	var args := OS.get_cmdline_user_args()
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = SAVE
	story_script.lore_path = LORE
	var game = load("res://island.tscn").instantiate()
	game.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.test_invisible = true
	var walks := int(args[1]) if args.size() > 1 else 50
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var freed := 0
	var done := 0
	var tries := 0
	while done < walks and tries < walks*40:
		tries += 1
		var start: Vector3 = game.axis*rng.randf_range(-220.0, 900.0)+game.side*rng.randf_range(-450.0, 450.0)
		if game.coast_depth(start) < 10.0 or game.water.too_deep(start) or game.karst.in_rock(start, 1.0) or game.ground_grade(start) > 0.6 or not game.tree_clearance(start, 1.0):  # not inside a trunk
			continue
		start.y = game.ground_surface_height(start)+0.1
		game.player.position = start
		game.player.velocity = Vector3.ZERO
		game.climb_path.clear()
		game.perch = null
		game.water.swimming = false
		game.stuck_from = start
		game.stuck_time = 0.0
		done += 1
		for frame in range(60*12):
			if frame%240 == 0:
				var a := rng.randf()*TAU
				game.player.look_at(game.player.position+Vector3(cos(a), 0, sin(a)), Vector3.UP)
			game.scripted_move = Vector3(0, 0, -1)
			var before: Vector3 = game.player.position
			var count: int = game.unstuck_count
			var touching := colliders(game)
			game.step_world(1.0/60.0)
			await physics_frame
			if game.unstuck_count > count:
				freed += 1
				print("STUCK at %s (ground %.1f, grade %.2f) against: %s" % [str(before.round()), game.ground_surface_height(before), game.ground_grade(before), touching])
				break
			if game.water.swimming or game.ended:
				break
		game.scripted_move = Vector3.ZERO
	var ok := freed*10 < done
	print("%s %d walks of 12 s, %d needed freeing" % ["PASS" if ok else "FAIL", done, freed])
	for path in [SAVE, LORE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(0 if ok else 1)
