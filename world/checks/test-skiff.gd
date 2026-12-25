extends SceneTree
# The keeper's skiff (story/skiff.gd): it lies on a far beach with the keeper's note in it; its three parts lie where the
# note says; fitted, it starts only after dark; its motor brings the creatures; it floats after the warm-up and drifts off
# without you if nobody boards; boarding gives the skiff's own ending; a save keeps what is fitted.
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-skiff.gd

var failures := 0
var game
var s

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
	game.player.position = at+Vector3.UP*0.15
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null

func pickup(id: String) -> Dictionary:
	for p in s.pickups:
		if p.id == id:
			return p
	return {}

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x-b.x, a.z-b.z).length()

# Beside the boat on its landward side, wherever it is now.
func by_boat(sk) -> Vector3:
	return s.ground(sk.boat.global_position-sk.sea*2.0)

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_skiff_save.json"
	load("res://story/expedition.gd").lore_path = "user://test_skiff_lore.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.test_invisible = true   # the crash-site Hollow must not catch us mid-check
	s = game.story
	var sk = s.skiff

	# Where it lies, and the note in it.
	report(sk.exists(), "the skiff lies on the island")
	if not sk.exists():
		quit(1)
		return
	report(game.coast_depth(sk.at) < 9.5 and game.water.depth_at(sk.at) == 0.0 and sk.at.distance_to(s.lighthouse) > 150.0
		and flat(sk.at, game.dock) > 150.0, "...pulled up on a sea beach, far off: %.0f m from the lighthouse, %.0f m from the crash"
		% [sk.at.distance_to(s.lighthouse), flat(sk.at, game.dock)])
	report(game.water.depth_at(sk.afloat_at) > 0.6 and flat(sk.afloat_at, sk.at) < 40.0, "the night tide floats it %.0f m out" % flat(sk.afloat_at, sk.at))
	var note := pickup("page_skiff")
	report(not note.is_empty() and flat(note.pos, sk.at) < 1.5, "the keeper's note is in it")
	s.take(note)
	report(s.pages.has(sk.NOTE) and s.journal.visible, "reading it opens the journal at the note")
	s.journal.hide()
	if not s.pages.has(1):
		s.pages.append(1)   # the leads list the parts once you have the keeper's journal too
	var leads: Array = s.leads()
	var named := leads.filter(func(l: Array) -> bool: return [l[0], l[1]] in [["Motor head", "the old wreck"], ["Petrol", "the plane in the marsh"], ["Oars", "the fisherman's hut"]])
	report(named.size() == 3, "Tab lists the three parts and where the note says they are")

	# The parts, where it says.
	var head := pickup("motor_head")
	var petrol := pickup("petrol")
	var oars := pickup("oars")
	report(not head.is_empty() and flat(head.pos, s.sites.shipwreck) < 6.0, "the motor head is at the old wreck")
	report(not petrol.is_empty() and flat(petrol.pos, s.sites.plane) < 3.0, "the petrol is in the plane in the marsh")
	report(not oars.is_empty() and flat(oars.pos, s.hut) < 2.5, "the oars are in the fisherman's hut")
	if head.is_empty() or petrol.is_empty() or oars.is_empty():
		quit(1)
		return
	for p in [head, petrol, oars]:
		s.take(p)
	report(s.items.has("motor_head") and s.items.has("petrol") and s.items.has("oars") and game.carrying, "you carry all three (the full can is heavy)")
	report("the can of petrol" in s.gear_names(), "Tab lists what you carry")

	# Fitting them.
	place(by_boat(sk))
	report(s.action() == "skiff_fit" and s.label("skiff_fit").contains("the motor head"), "at the skiff, E fits what you carry")
	s.interact("skiff_fit")
	report(sk.fitted.size() == 3 and not s.items.has("petrol") and not game.carrying and sk.shown.motor_head.visible and sk.shown.oars.visible,
		"all three fitted: the motor on the transom, the oars along the thwarts")

	# By day it won't go.
	game.time = 80.0
	report(s.action() == "skiff_start" and s.label("skiff_start").contains("dark"), "by day: wait for dark")
	s.interact("skiff_start")
	report(sk.clock < 0.0, "...and the motor stays cold")

	# After dark: the noise.
	game.time = 150.0
	var away: Vector3 = s.ground(sk.at-sk.sea*150.0)
	var hollow = game.population.add("Hollow", away, 1)
	hollow.state = "patrol"
	report(s.label("skiff_start").contains("everything will hear"), "after dark: start the motor")
	s.interact("skiff_start")
	report(sk.clock > 0.0 and sk.motor.playing, "it catches")
	await steps(1.0)
	report(hollow.state == "investigate" and flat(hollow.target, sk.boat.global_position) < 2.0,
		"a creature 150 m away comes for the noise")
	await steps(10.0)
	report(not sk.afloat() and s.action() == "" and s.goal().contains("warming"), "it warms up for a while before it floats")
	await steps(sk.WARM_UP-11.0+0.5)
	report(sk.afloat() and s.goal().contains("aboard"), "after %.0f s it's afloat" % sk.WARM_UP)
	await steps(4.5)
	report(flat(sk.boat.global_position, sk.afloat_at) < 0.5, "...out on the water")
	place(by_boat(sk))
	report(s.action() == "skiff_board", "E climbs aboard")

	# Keeping what is fitted.
	s.save_game()
	var data = JSON.parse_string(FileAccess.get_file_as_string("user://test_skiff_save.json"))
	var kept: Dictionary = sk.fitted.duplicate()
	sk.fitted.clear()
	sk.set_world(data.get("skiff", {}))
	report(sk.fitted.size() == 3, "a save keeps the parts fitted")
	sk.fitted = kept

	# Nobody aboard: it drifts off.
	sk.clock = 0.5
	await steps(1.5)
	report(sk.gone and game.notice.text.contains("without you") and s.action() == "", "nobody aboard when the time is up: it drifts out without you")

	# Aboard: the skiff's own ending. (Put it back on the water first.)
	for t in get_processed_tweens():
		t.kill()
	sk.gone = false
	sk.boat.show()
	sk.boat.position = Vector3(sk.afloat_at.x, game.water.surface_at(sk.afloat_at)+sk.DEPTH-0.3, sk.afloat_at.z)
	sk.body.get_child(0).disabled = false
	sk.clock = 20.0
	place(by_boat(sk))
	s.interact("skiff_board")
	report(game.ended and game.notice.text.contains("skiff") and not game.notice.text.contains("every page"), "boarding ends the run with the skiff's own ending")

	for path in ["user://test_skiff_save.json", "user://test_skiff_lore.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)
