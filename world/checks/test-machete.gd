extends SceneTree
# The keeper's machete (story/machete.gd): it lies at the abandoned village, chops two planks out of a fallen trunk,
# once per trunk, and a save keeps which trunks are chopped.
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-machete.gd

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

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_machete_save.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.time = 80.0
	game.test_invisible = true   # the crash-site Hollow must not catch us mid-check
	s = game.story
	var m = s.machete

	var blade: Dictionary = {}
	for p in s.pickups:
		if p.id == "machete":
			blade = p
	report(not blade.is_empty() and blade.pos.distance_to(s.sites.village) < 5.0, "the machete is at the abandoned village")
	report(game.fallen_trunks.size() > 10, "fallen trunks lie about to chop (%d)" % game.fallen_trunks.size())
	if blade.is_empty() or game.fallen_trunks.is_empty():
		print("%d failures" % failures)
		quit(1)
		return

	var trunk: Array = game.fallen_trunks[0]
	var along: Vector3 = trunk[1]-trunk[0]
	var beside: Vector3 = s.ground(trunk[0].lerp(trunk[1], 0.5)+along.cross(Vector3.UP).normalized()*(trunk[2]-0.5))
	place(beside)
	await steps(0.2)
	report(s.action() != "chop", "without the machete a trunk is only a trunk")

	s.take(blade)
	report(s.items.has("machete") and s.gear_names().has("a machete"), "taking it: Tab lists a machete")
	place(beside)
	await steps(0.2)
	var planks: int = game.wood
	report(s.action() == "chop", "beside a fallen trunk with the machete, E chops")
	s.interact("chop")
	await steps(m.CHOP_TIME+0.5)
	report(game.wood == planks+2 and m.chopped.has(0), "chopping gives two planks (%d -> %d)" % [planks, game.wood])
	report(m.near_trunk() != 0, "...and that trunk has no more in it")

	s.save_game()
	var data = JSON.parse_string(FileAccess.get_file_as_string("user://test_machete_save.json"))
	m.chopped.clear()
	m.set_world(data.get("machete", {}))
	report(m.chopped.has(0) and "machete" in data.get("items", []), "a save keeps the machete and which trunks are chopped")

	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)
