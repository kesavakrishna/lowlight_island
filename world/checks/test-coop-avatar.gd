extends SceneTree
# Co-op teammates' bodies (player/teammate.gd) and the player state they are drawn from (net/coop.gd pack_state,
# set_state): each thing a teammate does has its own movement, with their head where their own eyes are, their feet on
# the ground and their hands clear of it; the head turns before the feet; their lamp follows their look; a rider stands
# on a raft turned the way their raft faces; and the swim and raft flags reach the other games, while a packet from an
# older build is refused.
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-coop-avatar.gd

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS ", what)
	else:
		failures += 1
		print("FAIL ", what)

func settle(body, seconds := 2.0) -> void:
	for i in range(roundi(seconds*60.0)):
		body.step(1.0/60.0)

func bone(body, name: String) -> Vector3:
	return body.skeleton.global_transform*body.skeleton.get_bone_global_pose(body.skeleton.find_bone(name)).origin

func run() -> void:
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = "user://test_coop_avatar_save.json"
	story_script.lore_path = "user://test_coop_avatar_lore.json"
	var game = load("res://island.tscn").instantiate()
	game.world_seed = 1057   # flat ground at the crash; on a random island this failed now and then because it stood on a slope
	root.add_child(game)
	await physics_frame
	var coop = load("res://net/coop.gd").new()
	coop.g = game
	var s = load("res://net/survivor.gd").new()
	s.peer = 7
	s.name = "Mate"
	s.position = game.player.position
	s.position.y = game.ground_surface_height(s.position)
	s.avatar = coop.make_avatar(s)
	var body = s.avatar
	body.position = s.position
	# What they do, the movement it gives, and how high their eyes are then in their own game (island.gd eye_height).
	for row in [["standing", {}, "idle", 1.65], ["walking", {"speed": 4.7}, "walk", 1.65], ["sprinting", {"speed": 6.9}, "run", 1.65], ["crouched", {"crouched": true}, "crouch", 0.82],
			["sneaking", {"crouched": true, "speed": 2.2}, "creep", 0.82], ["lying flat", {"prone": true}, "prone", 0.42], ["crawling", {"prone": true, "speed": 1.1}, "crawl", 0.42],
			["swimming", {"swimming": true, "speed": 2.0}, "swim", 1.42], ["treading water", {"swimming": true}, "tread", 1.42], ["carrying the battery", {"carrying": true, "speed": 3.0}, "carry", 1.65],
			["caught", {"down": true}, "down", 0.35]]:
		for flag in ["crouched", "prone", "swimming", "carrying", "down"]:
			s.set(flag, row[1].get(flag, false))
		s.speed = row[1].get("speed", 0.0)
		settle(body, 1.0)
		var high := 0.0
		var lowest := INF
		for i in range(60):
			body.step(1.0/60.0)
			high += (body.head().y + 0.09 - s.position.y)/60.0   # the eyes are 9 cm above the joint of the head
			for foot in ["foot_R", "foot_L", "hand_R", "hand_L"]:
				lowest = minf(lowest, bone(body, foot).y - s.position.y)
		check(body.clip == row[2] and absf(high - row[3]) < 0.2, "%s: plays %s, eyes %.2f m up (%.2f in their own game)" % [row[0], body.clip, high, row[3]])
		if not s.swimming:
			check(lowest > -0.02, "%s: hands and feet stay above the ground (lowest %.2f m)" % [row[0], lowest])
	s.down = false
	s.speed = 0.0
	# On a bank: the uphill foot stands higher, and neither hangs in the air.
	var flat: Vector3 = s.position
	for i in 4000:
		var at := Vector3(sin(i*1.7), 0, cos(i*1.7))*(20.0+i*0.1)
		var rise: float = game.ground_surface_height(at+Vector3.RIGHT*0.3)-game.ground_surface_height(at-Vector3.RIGHT*0.3)
		if rise > 0.25 and rise < 0.35 and not game.karst.in_rock(at, 2.0) and game.tree_clearance(at, 2.0) and game.water.depth_at(at) <= 0.0:
			s.position = Vector3(at.x, game.ground_surface_height(at), at.z)
			break
	s.yaw = 0.0
	body.position = s.position
	settle(body)
	var over := []
	for foot in ["foot_R", "foot_L"]:
		over.append(bone(body, foot).y-game.ground_surface_height(bone(body, foot)))
	check(s.position != flat and bone(body, "foot_R").y > bone(body, "foot_L").y+0.05 and maxf(absf(over[0]-0.09), absf(over[1]-0.09)) < 0.05,
		"on a bank both feet find the ground (ankles %.2f and %.2f m above it)" % over)
	s.position = flat
	body.position = flat
	settle(body)
	s.speed = 4.7
	var steps := 0
	for i in range(120):
		body.feet.stream = null
		body.step(1.0/60.0)
		steps += int(body.feet.stream != null)
	check(steps >= 5 and steps <= 7, "you hear them walk: %d steps in two seconds" % steps)
	s.speed = 0.0
	settle(body)
	s.doing = "shove"
	settle(body, 0.2)
	var before: Vector3 = body.global_transform.affine_inverse()*((bone(body, "hand_R") + bone(body, "hand_L"))*0.5)
	check(before.z < -0.4 and before.y > 1.1, "a shove: you see both their hands come up and out (%.2f m ahead, %.2f m up)" % [-before.z, before.y])
	s.doing = ""
	settle(body)
	check(body.doing == "", "and go back down")
	s.light = true
	s.pitch = 0.3
	settle(body)
	check(body.lamp.visible and absf(body.lamp.global_rotation.x - 0.3) < 0.01 and body.lamp.global_position.distance_to(body.lens.global_position) < 0.05, "their lamp shines from the chest strap along their look")
	var feet: float = body.rotation.y
	var nose: Vector3 = body.skeleton.get_bone_global_pose(body.skeleton.find_bone("head")).basis.z
	s.yaw += 0.6
	settle(body)
	var turned: float = nose.angle_to(body.skeleton.get_bone_global_pose(body.skeleton.find_bone("head")).basis.z)
	check(absf(angle_difference(feet, body.rotation.y)) < 0.01 and turned > 0.3, "a small turn moves the head, not the feet (head %.2f)" % turned)
	s.yaw += 1.0
	settle(body)
	check(absf(angle_difference(feet, body.rotation.y)) > 0.5, "a big turn moves the feet too (%.2f)" % angle_difference(feet, body.rotation.y))
	s.rafting = true
	s.raft_yaw = 1.0
	settle(body)
	check(body.clip == "ride" and body.raft.visible and absf(angle_difference(body.raft.global_rotation.y, 1.0)) < 0.02,
		"on the raft: standing on a raft that faces its own way (%.2f)" % body.raft.global_rotation.y)
	# The packet: the local player's swim and raft state reach a teammate's record.
	game.water.swimming = true
	game.floaters.rafting = true
	game.floaters.raft = RigidBody3D.new()
	game.floaters.raft.rotation.y = 0.7
	game.arms.play("throw")
	game.refresh_local()
	check(game.me.swimming and game.me.rafting and is_equal_approx(game.me.raft_yaw, 0.7), "refresh_local reads swimming and the raft")
	var data: Array = coop.pack_state()
	var mate = load("res://net/survivor.gd").new()
	mate.peer = 9
	coop.by_peer[9] = mate
	coop.set_state(9, data.slice(0, 12))
	check(not mate.swimming and not mate.rafting, "a packet from an older build (12 fields) is refused")
	coop.set_state(9, data)
	check(mate.swimming and mate.rafting and is_equal_approx(mate.raft_yaw, 0.7), "swimming, the raft and its heading reach the teammate")
	check(mate.doing == "throw", "what your hands do reaches them too (%s)" % mate.doing)
	game.floaters.raft.free()
	game.floaters.raft = null
	game.floaters.rafting = false
	game.water.swimming = false
	# What a creature has noticed reaches the player it has noticed, and nobody else: their heart warns them (world/mood.gd).
	var c = game.population.list[0]
	c.body.show()
	mate.slot = 1
	c.focus = mate
	c.detection = 0.6
	var sent: Array = coop.snapshot()
	game.started = true
	game.me.slot = 1
	coop._rpc_snap(sent)
	check(c.focus == game.me and game.mood.scare() > 0.55, "a joining player's heart hears what a creature has noticed (%.2f)" % game.mood.scare())
	game.me.slot = 2
	coop._rpc_snap(sent)
	check(c.focus == null and game.mood.scare() < 0.1, "and a third player's heart stays calm (%.2f)" % game.mood.scare())
	coop.free()
	print("RESULT ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
	quit(1 if failures > 0 else 0)
