extends SceneTree
# The crows, bats and crabs (world/wildlife.gd). They sit where they should; whoever comes near sends them up, the closer
# the louder; that is heard; and they come back when nobody is about.

var game
var life
var failures := 0

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func steps(seconds: float) -> void:
	for i in roundi(seconds*60.0):
		life.step(1.0/60.0)

func put_player(at: Vector3, noise := 0.0) -> void:
	game.player.position = at
	game.player.velocity = Vector3.ZERO
	game.sound.noise = noise
	game.refresh_local()

# Nothing else about: every creature far out at sea.
func clear_creatures() -> void:
	for c in game.population.list:
		c.body.hide()
	game.creature.hide()

# A flock on open ground, all of it sitting.
func ground_flock():
	for f in life.flocks:
		if f.gone < 0.0 and f.seats.all(func(p: Vector3) -> bool: return absf(p.y-game.ground_surface_height(p)) < 0.05):
			return f
	return null

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_wildlife_save.json"
	load("res://story/expedition.gd").lore_path = "user://test_wildlife_lore.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.set_physics_process(false)
	game.started = true
	life = game.wildlife
	clear_creatures()
	crows()
	bats()
	crabs()
	var began := Time.get_ticks_usec()
	steps(10.0)
	print("one step of all of them takes %.3f ms" % ((Time.get_ticks_usec()-began)/600000.0))
	for kind in ["caw", "flock", "bats", "crabs"]:
		report(game.sound.sound_set("life/"+kind).streams_count >= 4, "%s has %d recordings" % [kind, game.sound.sound_set("life/"+kind).streams_count])
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)

func crows() -> void:
	var dry: bool = life.flocks.all(func(f) -> bool: return f.seats.all(func(p: Vector3) -> bool: return p.y > game.ground_surface_height(p)-0.1))
	report(life.flocks.size() >= 20 and dry, "%d flocks, none of them in the ground" % life.flocks.size())
	var home: Vector3 = game.story.cabin
	report(life.flocks.any(func(f) -> bool: return f.at.distance_to(home) < 16.0 and f.at.y > game.ground_surface_height(f.at)+1.0), "some sit on the cabin's roof")
	report(life.circles.size() == 6, "they wheel over %d places" % life.circles.size())

	var flock = ground_flock()
	var bird: Vector3 = flock.seats[0]
	for p in flock.seats:
		if p.x > bird.x:
			bird = p
	put_player(bird+Vector3(5, 0, 0), 2.5)
	steps(1.0)
	report(flock.gone < 0.0, "crouched, you can pass 5 m from them")
	put_player(bird+Vector3(5, 0, 0), 7.0)
	steps(1.0)
	report(flock.gone > 0.0, "walking there, you can't")
	report(game.sound.noise >= life.HEARD, "and it is heard %.0f m away" % game.sound.noise)
	report(flock.view.visible and float(flock.view.get_instance_shader_parameter("fled")) > 0.0, "the whole flock is in the air")
	steps(22.0)
	report(not flock.view.visible, "after a while they are out of sight")
	game.player.position = bird+Vector3(60, 0, 0)
	game.camera.global_position = game.player.position+Vector3.UP*1.6
	game.camera.look_at(flock.at)
	put_player(game.player.position)
	steps(80.0)
	report(flock.gone > 75.0, "they don't come back while you watch")
	game.camera.look_at(game.player.position*2.0-flock.at)
	steps(1.0)
	report(flock.gone < 0.0 and flock.view.visible, "but behind your back they do")

	# A creature does the same, without your lifting a foot. (In a joining player's game this is all it knows of one:
	# where it is and how it moves.)
	var c = game.population.list.filter(func(x) -> bool: return x.kind == "Hollow")[0]
	c.clip = "walk"
	c.body.show()
	c.body.global_position = bird+Vector3(6, 0, 0)
	put_player(bird+Vector3(60, 0, 0))
	steps(1.0)
	report(flock.gone > 0.0 and game.sound.noise < 1.0, "a creature sends them up as well, and that isn't your noise")
	report(game.lamps.danger_at(bird) > 0.5, "and the lamps feel it")
	c.clip = "sleep"
	report(game.lamps.danger_at(bird) < 0.2, "asleep, it troubles nobody")
	c.body.hide()

	var first = null
	for f in life.flocks:
		if f.at.length() < 45.0:
			first = f
	if first != null:
		put_player(first.seats[0]+Vector3(2, 0, 0), 7.0)
		steps(0.6)
		report(first.gone > 0.0 and game.sound.noise < life.HEARD, "the ones on your own wreck don't give you away")

func bats() -> void:
	report(life.roosts.size() == 6, "%d roosts" % life.roosts.size())
	for roost in life.roosts:
		var way: PackedVector3Array = roost.view.material_override.get_shader_parameter("way")
		var turns: int = roost.view.material_override.get_shader_parameter("turns")
		var out := way[turns-1]
		report(turns <= 10 and out.y > game.ground_surface_height(out)+6.0 and game.story.indoor_at(out) == 0.0, "the way out from %s ends in the open sky" % roost.at.round())
	var mine = life.roosts[0]
	report(game.story.indoor_at(mine.at+Vector3.DOWN) > 0.5, "the first roost is inside the mine")
	put_player(mine.at+Vector3.DOWN*2.8+game.story.mine_dir*2.0)
	game.camera.global_position = game.player.position+Vector3.UP*1.6
	steps(0.1)
	report(mine.gone >= 0.0, "they wake when you walk in under them")
	steps(20.0)
	report(not mine.view.visible, "and they are gone")
	var last = life.roosts.back()
	report(last.nightly and not last.view.visible, "the nightly ones can't be seen by day")
	put_player(last.at+game.story.mine_dir*20.0)
	game.daylight = 0.31
	steps(0.1)
	game.daylight = 0.29
	steps(0.1)
	report(last.gone >= 0.0 and last.view.visible, "they stream out when night falls")

func crabs() -> void:
	report(life.crabs.size() > 150, "crabs in %d places" % life.crabs.size())
	var high := 0
	for p in life.crabs.values():
		if p.y > game.water.SEA_BASE+2.6:
			high += 1
	report(high == 0, "all of them by the tide line")
