extends SceneTree
# Multiplayer stage 1 (net/session.gd), with two copies of the game on this computer. Start the host, wait
# for "HOST READY" in its output, then start the joiner:
#   Godot_console.exe --headless --path . --script world/checks/test-multiplayer.gd -- --role=host
#   Godot_console.exe --headless --path . --script world/checks/test-multiplayer.gd -- --role=join
# Each prints PASS/FAIL lines and an island fingerprint ("ISLAND ..."); the two fingerprints must match.
# Checks: the joiner receives the host's seed and builds the same island, starts beside the host, each sees
# the other's figure with the right name and following their walk, the joiner's clock follows the host's,
# creatures are off, and saving is off.

var failures := 0
var role := "host"
var pictures := false
const SAVE := "user://test_multiplayer_save.json"
const LORE := "user://test_multiplayer_lore.json"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--pictures":
			pictures = true
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	detail += "  [%.1f]" % fmod(Time.get_unix_time_from_system(), 1000.0)  # wall clock, to line up the two logs
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func fingerprint(game) -> String:
	var heights := []
	for p in [Vector3(40, 0, -25), Vector3(-130, 0, 60), Vector3(210, 0, 180), Vector3(-300, 0, -260), game.field+Vector3(5, 0, 5)]:
		heights.append("%.3f" % game.ground_surface_height(p))
	return "seed=%d field=%s axis=%s nodes=%d heights=%s" % [game.world_seed, str(game.field.snapped(Vector3.ONE*0.01)), str(game.axis.snapped(Vector3.ONE*0.001)), game.get_child_count(), ",".join(heights)]

func walk(game, move: Vector3, seconds: float) -> void:
	game.scripted_move = move
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		await physics_frame
	game.scripted_move = Vector3.ZERO

func idle(game, seconds: float) -> void:
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		await physics_frame

func check() -> void:
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = SAVE
	story_script.lore_path = LORE
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var island_script = load("res://island.gd")
	island_script.net_request = {"mode": role, "name": "Hosty" if role == "host" else "Joiny", "address": "127.0.0.1"}
	var game = load("res://island.tscn").instantiate()
	if role == "host":
		game.world_seed = 1057
		game.time = 60.0 if pictures else 0.0  # daylight for pictures (the joiner takes the host's clock)
	root.add_child(game)
	# The joiner's _ready waits for the host's welcome before building.
	var waited := 0.0
	while game.population.get_parent() == null and waited < 240.0:
		await process_frame
		waited += 1.0/60.0
	await physics_frame
	var s = game.session
	report(s.active, "%s: the session is running" % role)
	if not s.active:
		quit(1)
		return
	print("ISLAND ", fingerprint(game))
	report(not game.population.enabled and game.population.list.is_empty(), "%s: no creatures in a session" % role)
	game.started = true
	var start: Vector3 = game.player.position
	if role == "host":
		print("HOST READY")
		report(game.world_seed == 1057, "host keeps its own seed")
		# Wait for the friend to arrive.
		waited = 0.0
		while s.remotes.is_empty() and waited < 420.0:
			await idle(game, 0.5)
			waited += 0.5
		report(s.remotes.size() == 1, "host sees one friend (after %.0f s)" % waited)
		if s.remotes.is_empty():
			quit(1)
			return
		var friend = s.remotes.values()[0]
		await idle(game, 1.0)
		report(friend.player_name == "Joiny", "host shows the friend's name (%s)" % friend.player_name)
		var apart: float = Vector2(friend.position.x-start.x, friend.position.z-start.z).length()
		report(apart > 0.8 and apart < 4.0, "the friend starts beside the host (%.1f m)" % apart)
		# Walk forward while the friend watches, then wait while the friend walks.
		await walk(game, Vector3(0, 0, -1), 6.0)
		print("host walked %.1f m" % game.player.position.distance_to(start))
		var friend_from: Vector3 = friend.position
		for i in range(16):
			await idle(game, 0.5)
			if pictures and i % 3 == 1:
				# Turn to the friend and take a picture (-- --pictures, on a windowed run).
				game.settings.visible = false  # (the pause panel shows: the test never captures the mouse)
				var aim: Vector3 = friend.position
				var front: Vector3 = aim-friend.global_basis.z*4.0+friend.global_basis.x*1.5  # in front of them, a little to the side
				game.player.position = Vector3(front.x, game.ground_surface_height(front)+0.05, front.z)
				game.player.look_at(Vector3(aim.x, game.player.position.y, aim.z))
				game.camera.look_at(aim+Vector3.UP*1.2)
				await process_frame
				await process_frame
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://world/review/multiplayer"))
				root.get_viewport().get_texture().get_image().save_png("res://world/review/multiplayer/friend_%d.png" % i)
		var moved: float = friend.position.distance_to(friend_from)
		report(moved > 3.0, "host sees the friend walk (%.1f m)" % moved)
		report(friend.position.distance_to(friend.target) < 0.5, "the friend's figure has caught up with their last position")
		report(friend.speed < 0.5, "the friend's figure stops when they stop (speed %.2f)" % friend.speed)
		var bone: int = friend.skeleton.find_bone("upperleg01.L")
		report(bone >= 0, "the friend's figure has legs to animate")
		await idle(game, 6.0)  # keep the session open while the joiner finishes
	else:
		report(game.world_seed == 1057, "the joiner builds the host's island (seed %d)" % game.world_seed)
		waited = 0.0
		while s.remotes.is_empty() and waited < 30.0:
			await idle(game, 0.5)
			waited += 0.5
		report(s.remotes.size() == 1, "joiner sees the host")
		if s.remotes.is_empty():
			quit(1)
			return
		var host = s.remotes.values()[0]
		report(host.player_name == "Hosty", "joiner shows the host's name (%s)" % host.player_name)
		# The host walks for 6 s after it sees us; watch it go.
		var host_from: Vector3 = host.position
		var max_speed := 0.0
		var leg_turn := 0.0
		var bone: int = host.skeleton.find_bone("upperleg01.L")
		var rest: Quaternion = host.skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		for i in range(16):
			await idle(game, 0.5)
			max_speed = maxf(max_speed, host.speed)
			leg_turn = maxf(leg_turn, rest.angle_to(host.skeleton.get_bone_pose_rotation(bone)))
		var moved: float = host.position.distance_to(host_from)
		report(moved > 8.0, "joiner sees the host walk (%.1f m)" % moved)
		report(max_speed > 3.0 and max_speed < 6.5, "the host's figure walks at walking pace (%.1f m/s)" % max_speed)
		report(leg_turn > deg_to_rad(10.0), "the host's legs swing (%.0f degrees)" % rad_to_deg(leg_turn))
		report(absf(s.last_gap) < 1.0, "the clock follows the host's (last correction %.2f)" % s.last_gap)
		var step_from: Vector3 = game.player.position
		await walk(game, Vector3(0, 0, -1), 4.0)  # after the host, toward it
		print("joiner walked %.1f m" % game.player.position.distance_to(step_from))
		await idle(game, 3.0)
		game.story.save_game()
		report(not FileAccess.file_exists(SAVE), "saving is off in a session")
		await idle(game, 20.0)  # stay until the host (slower when it draws pictures) has finished
	print("%s: %d failures" % [role, failures])
	game.free()
	await process_frame
	quit(1 if failures > 0 else 0)
