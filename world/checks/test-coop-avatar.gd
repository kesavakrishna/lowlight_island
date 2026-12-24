extends SceneTree
# Co-op teammates' bodies (net/coop.gd update_avatar) and the player state they are drawn from (pack_state,
# set_state): lying flat is drawn lying, like being down; a swimmer tips into the stroke with the head kept at
# eye height, and treads water upright; a rider stands on a raft turned the way their raft faces; and the swim
# and raft flags reach the other games, while a packet from an older build is refused.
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

func settle(coop, s) -> void:
	for i in range(120):
		coop.update_avatar(s, 1.0/60.0)

# The figure's head in its own frame (feet at the origin, facing -Z).
func head(a: Node3D) -> Vector3:
	var body: Node3D = a.get_node("Body")
	return body.transform*Vector3(0, 1.66, 0)

func run() -> void:
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = "user://test_coop_avatar_save.json"
	story_script.lore_path = "user://test_coop_avatar_lore.json"
	var game = load("res://island.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	var coop = load("res://net/coop.gd").new()
	coop.g = game
	var s = load("res://net/survivor.gd").new()
	s.peer = 7
	s.name = "Mate"
	s.position = game.player.position
	s.avatar = coop.make_avatar(s)
	var a: Node3D = s.avatar
	var body: Node3D = a.get_node("Body")
	var raft: Node3D = a.get_node("Raft")
	settle(coop, s)
	check(absf(body.rotation.x) < 0.01 and not raft.visible, "standing: upright, no raft")
	s.prone = true
	settle(coop, s)
	check(absf(body.rotation.x+PI*0.5) < 0.01 and head(a).y < 0.6, "lying flat: drawn lying (head %.2f m up)" % head(a).y)
	s.prone = false
	s.swimming = true
	s.speed = 2.0
	settle(coop, s)
	var h := head(a)
	check(absf(body.rotation.x+1.2) < 0.01 and absf(h.y-1.42) < 0.03 and absf(h.z) < 0.03,
		"swimming: tips into the stroke with the head at eye height (%.2f m up, %.2f m off)" % [h.y, h.z])
	s.speed = 0.0
	settle(coop, s)
	h = head(a)
	check(absf(body.rotation.x) < 0.01 and absf(h.y-1.42) < 0.03, "treading water: upright, head at eye height (%.2f m)" % h.y)
	s.swimming = false
	s.rafting = true
	s.yaw = 0.3
	s.raft_yaw = 1.0
	settle(coop, s)
	check(raft.visible and absf(angle_difference(raft.global_rotation.y, 1.0)) < 0.02 and absf(body.rotation.x) < 0.01,
		"on the raft: standing on a raft that faces its own way (%.2f)" % raft.global_rotation.y)
	# The packet: the local player's swim and raft state reach a teammate's record.
	game.water.swimming = true
	game.floaters.rafting = true
	game.floaters.raft = RigidBody3D.new()
	game.floaters.raft.rotation.y = 0.7
	game.refresh_local()
	check(game.me.swimming and game.me.rafting and is_equal_approx(game.me.raft_yaw, 0.7), "refresh_local reads swimming and the raft")
	var data: Array = coop.pack_state()
	var mate = load("res://net/survivor.gd").new()
	mate.peer = 9
	coop.by_peer[9] = mate
	coop.set_state(9, data.slice(0, 11))
	check(not mate.swimming and not mate.rafting, "a packet from an older build (11 fields) is refused")
	coop.set_state(9, data)
	check(mate.swimming and mate.rafting and is_equal_approx(mate.raft_yaw, 0.7), "swimming, the raft and its heading reach the teammate")
	game.floaters.raft.free()
	game.floaters.raft = null
	game.floaters.rafting = false
	game.water.swimming = false
	coop.free()
	print("RESULT ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
	quit(1 if failures > 0 else 0)
