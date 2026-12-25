extends SceneTree
# First-person arms and head motion (player/arms.gd): the model is built, the arms stay down while you
# do nothing, the head bobs with walking and lands with a dip (and the Head bob setting turns that off),
# planks picked up bring the hands in, climbing grips the real bark hand over hand and ends with a pull-up,
# swimming strokes with the hands kept under the water, and getting caught puts the hands up.

var failures := 0
const SAVE := "user://test_arms_save.json"
const LORE := "user://test_arms_lore.json"

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func steps(game, seconds: float) -> void:
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		await physics_frame

func place(game, at: Vector3) -> void:
	game.player.position = at
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null
	game.water.swimming = false

func check() -> void:
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = SAVE
	story_script.lore_path = LORE
	var game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.test_invisible = true
	game.started = true
	var a = game.arms
	a.ignore_pause = true
	var start: Vector3 = game.player.position

	# The model.
	report(a.skeleton.get_bone_count() == 37, "arm skeleton has 37 bones (%d)" % a.skeleton.get_bone_count())
	report(int(a.body.mesh.get_surface_count()) == 1 and a.body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "one skinned mesh, casting no shadow")

	# Nothing to do: the arms stay down.
	await steps(game, 1.0)
	report(not a.visible and a.state == "none", "arms hidden while idle")

	# Walking bobs the head; strafing leans it; the setting turns both off.
	game.stamina = 100.0
	var low := 0.0
	var high := 0.0
	var lean := 0.0
	game.scripted_move = Vector3(0.6, 0, -1)
	for i in range(150):
		game.step_world(1.0/60.0)
		low = minf(low, a.head_offset.y)
		high = maxf(high, a.head_offset.y)
		lean = maxf(lean, absf(game.camera.rotation.z))
		await physics_frame
	report(high - low > 0.012 and high - low < 0.06, "walking bobs the head (%.3f m)" % (high - low))
	report(lean > 0.004, "strafing leans the head (%.4f rad)" % lean)
	game.settings.head_bob = 0.0
	var off := 0.0
	for i in range(60):
		game.step_world(1.0/60.0)
		off = maxf(off, a.head_offset.length() + absf(a.roll))
		await physics_frame
	report(off < 0.0005, "Head bob 0 keeps the head still (%.4f)" % off)
	game.settings.head_bob = 1.0
	game.scripted_move = Vector3.ZERO

	# A drop lands with a dip.
	place(game, start + Vector3.UP*3.5)
	var dip := 0.0
	for i in range(90):
		game.step_world(1.0/60.0)
		dip = minf(dip, a.head_offset.y)
		await physics_frame
	report(dip < -0.02, "landing dips the head (%.3f m)" % dip)

	# Planks picked up: the hands come in, then go down again.
	place(game, start)
	await steps(game, 0.5)
	game.sound.act("planks")
	await steps(game, 0.35)
	report(a.state == "grab" and a.visible, "picking up planks shows the hands (%s)" % a.state)
	await steps(game, 1.4)
	report(not a.visible, "the hands go down afterwards")
	var missing := []
	for what in a.MOVES:
		if a.gesture_length(a.MOVES[what]) < 0.3:
			missing.append(what)
		if game.sound.sound_set("actions/"+what).streams_count == 0:
			missing.append("sound "+what)
	report(missing.is_empty(), "everything your hands make a sound with has a movement (%s)" % ", ".join(missing))

	# Climbing: hand over hand on the real bark, then the pull-up onto the branch.
	var site = null
	var best := INF
	for s in game.perches:
		if s == game.landmark_perch or not game.skeletons.has(s.kind) or game.water.too_deep(s.base):
			continue
		var d: float = s.base.distance_to(start)
		if d < best and s.climb_anchor.y - s.base.y > 4.0:
			best = d
			site = s
	report(site != null, "found a tree to climb")
	if site != null:
		place(game, site.base)
		game.player.look_at(Vector3(site.trunk.x, site.base.y, site.trunk.z), Vector3.UP)
		await steps(game, 0.1)
		game.perch = null  # the foot of the trunk stands on the tree's own root wood
		game.interact()
		var holds := 0
		var on_bark := true
		var worst := 0.0
		var max_reach := 0.0
		var climbed := false
		for i in range(900):
			if game.climb_path.is_empty():
				break
			game.step_world(1.0/60.0)
			await physics_frame
			climbed = climbed or a.state == "climb"
			for h in range(2):
				if a.gripping[h] and a.reach_t[h] >= 1.0:
					var at: Array = game.trunk_at(site, a.grip[h].y)
					var c: Vector3 = at[0]
					var off_bark := absf(Vector2(a.grip[h].x - c.x, a.grip[h].z - c.z).length() - float(at[1]))
					worst = maxf(worst, off_bark)
					on_bark = on_bark and off_bark < 0.05
			if a.reach_t[0] < 0.2 or a.reach_t[1] < 0.2:
				holds += 1
			var wrist: Vector3 = a.hand[0][0]
			if a.gripping[0] or a.reach_t[0] < 1.0:  # holding or reaching (lowered out of view, the arm hangs straight)
				max_reach = maxf(max_reach, wrist.distance_to(a.SHOULDER + a.LEAN_SHIFT*a.lean_in))
		report(climbed, "climbing shows the hands")
		report(holds > 10, "hand over hand: new holds taken (%d frames reaching)" % holds)
		report(on_bark, "every hold is on the bark (worst %.3f m off)" % worst)
		report(max_reach <= a.UPPER + a.FORE + 0.02, "arms never stretch beyond their length (%.3f m)" % max_reach)
		await steps(game, 0.1)
		report(a.state == "mantle", "the climb ends with a pull-up (%s)" % a.state)
		await steps(game, 1.0)

	# Swimming: strokes, and the depth pull off so hands below the surface stay under it.
	var w = game.water
	var spot: Vector3 = w.lagoon_center + w.lagoon_out*40.0
	place(game, Vector3(spot.x, w.surface_at(spot) - 1.25, spot.z))
	game.scripted_move = Vector3(0, 0, -1)
	await steps(game, 1.2)
	game.scripted_move = Vector3.ZERO
	report(a.state == "swim" and a.visible, "swimming shows the strokes (%s)" % a.state)
	report(is_equal_approx(a.pull, 1.0), "in the water the arms are drawn at their true depth (pull %.2f)" % a.pull)

	# Caught: hands up.
	place(game, start)
	await steps(game, 0.3)
	game.ended = true
	game.kill_creature = game.creature
	for i in range(30):
		await process_frame
	report(a.state == "guard" and a.visible, "caught: the hands come up (%s)" % a.state)

	for path in [SAVE, LORE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("arms checks: %d failed" % failures)
	quit(1 if failures > 0 else 0)
