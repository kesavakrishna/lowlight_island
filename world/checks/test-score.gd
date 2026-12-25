extends SceneTree
# The music and the scares (world/score.gd): each piece plays when what it stands for is true and stops when it isn't,
# a scare comes once and not again for a while, and the forest plays no tricks on you with a creature about.

const NAMES := ["music/dusk", "music/dawn", "scares/seen", "scares/there", "scares/lost", "scares/snap", "scares/fall", "scares/groan"]
var game
var score
var failures := 0

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func listen(seconds: float) -> void:
	for i in roundi(seconds*20.0):
		score._process(0.05)

func playing(name: String) -> bool:
	return score.level[name] > 0.5 and score.loops[name].playing and not score.loops[name].stream_paused

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_score_save.json"
	load("res://story/expedition.gd").lore_path = "user://test_score_lore.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.set_physics_process(false)
	score = game.score
	score.set_process(false)
	game.started = true
	game.creature.hide()
	var missing := []
	for name in NAMES:
		if game.sound.sound_set(name).streams_count == 0:
			missing.append(name)
	for name in score.LOOPS:
		if score.loops[name].stream == null:
			missing.append(name)
	report(missing.is_empty(), "every piece is there (%s)" % ", ".join(missing))

	game.daylight = 0.0
	listen(5.0)
	report(score.levels().values().max() == 0.0, "the night begins with silence")
	score.night_plays = true
	score.night_timer = 100.0
	listen(8.0)
	report(playing("night"), "then the night music comes")

	game.sound.fear = 0.6
	listen(8.0)
	report(playing("near") and not playing("night"), "something is noticing you: it gives way to the rising chord")
	game.mood.fury = 1.0
	game.mood.was_hunted = true
	listen(0.1)
	report(score.last_scare == score.clock or score.clock-score.last_scare < 0.2, "a blow as the hunt begins")
	var first: float = score.last_scare
	listen(5.0)
	report(playing("hunt") and score.level.near < 0.5, "the hunt drums")
	game.mood.fury = 0.0
	listen(1.0)
	game.mood.fury = 1.0
	listen(1.0)
	report(score.last_scare == first, "no second blow when it finds you again straight away")
	game.mood.fury = 0.0
	game.mood.was_hunted = false
	game.sound.fear = 0.0
	listen(0.1)
	report(score.last_scare > first, "a sinking chord when it has lost you")
	listen(12.0)
	report(not playing("hunt") and not playing("near"), "and the drums stop")

	# Turn round, and it is standing there.
	listen(30.0)
	first = score.last_scare
	game.daylight = 1.0
	score.was_dark = false
	var ahead: Vector3 = -game.camera.global_basis.z
	game.creature.show()
	game.creature.global_position = game.player.position-ahead*6.0
	listen(1.0)
	report(score.last_scare == first, "a creature behind you makes no sound")
	game.creature.global_position = game.player.position+ahead*6.0
	await physics_frame
	game.daylight = 1.0   # that frame let the island redo its light from the clock, which says night
	listen(0.5)
	report(score.last_scare > first, "turn round, and there it is")
	game.creature.hide()
	game.daylight = 0.0
	score.was_dark = true

	# Tricks in the trees.
	var spots: int = game.sound.next_spot
	for i in 20:
		score.play_a_trick()
	report(game.sound.spots.any(func(e): return e.stream == game.sound.sound_set("scares/fall") or e.stream == game.sound.sound_set("scares/snap")), "on a quiet night something falls out in the trees")
	game.creature.show()
	game.creature.global_position = game.player.position+Vector3(30, 0, 0)
	spots = game.sound.next_spot
	for i in 9:
		score.play_a_trick()
	report(game.sound.next_spot == spots, "never with a creature about")
	game.creature.hide()

	# Dusk, dawn, and the great lamp.
	game.daylight = 1.0
	listen(0.1)
	report(score.single.playing and score.single.stream.resource_path != "" or score.single.stream != null, "the morning has its tune")
	game.time = game.DAY+30.0
	game.daylight = 0.0
	game.story.lit = true
	listen(8.0)
	report(playing("signal") and not playing("night"), "the lamp burns at night: the tune on the horns (%s)" % score.level)
	game.ended = true
	listen(8.0)
	report(score.level.values().max() == 0.0, "it all stops when the run is over")
	print("score checks: %d failed" % failures)
	quit(1 if failures > 0 else 0)
