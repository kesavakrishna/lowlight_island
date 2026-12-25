extends SceneTree
# Sound pass (world/sound.gd): every sound file loads, the buses and volume sliders exist, footsteps
# follow walking and the surface underfoot, crouching is quiet and sprinting loud (the noise creatures
# hear), the ambience follows day and night, and under water the world goes dull.

var failures := 0
const SAVE := "user://test_sound_save.json"
const LORE := "user://test_sound_lore.json"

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

# Walk forward for a while; returns the loudest noise heard and the footsteps played.
func walk(game, seconds: float, crouch := false) -> Array:
	game.crouched = crouch
	game.stamina = 100.0
	game.sound.played.clear()
	game.scripted_move = Vector3(0, 0, -1)
	var loudest := 0.0
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		loudest = maxf(loudest, game.sound.noise)
		await physics_frame
	game.scripted_move = Vector3.ZERO
	var footsteps: Array = game.sound.played.filter(func(p: String) -> bool: return p.begins_with("steps/"))
	return [loudest, footsteps]

func check() -> void:
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = SAVE
	story_script.lore_path = LORE
	var game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	var s = game.sound

	# Files and buses.
	var missing: Array[String] = []
	for name in s.SURFACES:
		if s.sound_set(s.SURFACES[name][0]).streams_count == 0:
			missing.append(s.SURFACES[name][0])
	for path in ["steps/rock_run", "move/land_rock", "move/bush", "move/splash", "move/cloth", "move/climb", "move/gasp", "move/click", "amb/birds", "amb/creak", "amb/thunder"]:
		if s.sound_set(path).streams_count == 0:
			missing.append(path)
	for name in s.BEDS:
		if not s.beds.has(name):
			missing.append(s.BEDS[name][0])
	for path in ["move/breath", "amb/river", "amb/stream", "amb/waterfall"]:
		if s.stream(path, true) == null:
			missing.append(path)
	report(missing.is_empty(), "every sound loads (missing: %s)" % [missing])
	var buses: Array = ["World", "Effects", "Ambience", "Creatures", "UI", "Music"].filter(func(b: String) -> bool: return AudioServer.get_bus_index(b) >= 0)
	report(buses.size() == 6, "audio buses: %s" % [buses])
	report(game.settings.mix.size() == 4 and game.howl.bus == "Creatures", "volume sliders for effects, ambience, creatures and music; the howl on the creature bus")

	# Footsteps and noise on open ground by the crash.
	game.time = 70.0
	var start: Vector3 = game.player.position
	place(game, start)
	await steps(game, 0.5)
	var walked: Array = await walk(game, 3.0)
	report(walked[1].size() >= 4, "walking 3 s plays footsteps (%d: %s)" % [walked[1].size(), walked[1].slice(0, 3)])
	report(walked[0] >= 3.0 and walked[0] <= 9.0, "a walking step carries a few metres (%.1f m)" % walked[0])
	place(game, start)
	await steps(game, 0.5)
	var crept: Array = await walk(game, 3.0, true)
	report(crept[1].size() >= 2 and crept[0] < 4.0, "crouching steps are quiet (%d steps, %.1f m)" % [crept[1].size(), crept[0]])
	game.crouched = false
	place(game, start)
	await steps(game, 0.5)
	# Sprinting needs the Shift key, which a scripted walk cannot hold: play a running step directly.
	s.noise = 0.0
	s.surface_now = "grass"
	s.footstep(4.0, true)
	report(s.noise >= 12.0, "a running step carries far (%.1f m)" % s.noise)

	# Surfaces: water, beach.
	var wet_spot := Vector3.INF
	var sand_spot := Vector3.INF
	for k in range(4000):
		var a := k*0.618*TAU
		var r := 30.0+k*0.18
		var q: Vector3 = start+Vector3(cos(a), 0, sin(a))*r
		q.y = game.ground_surface_height(q)
		var d: float = game.water.depth_at(q)
		if wet_spot == Vector3.INF and d > 0.15 and d < 0.6:
			wet_spot = q
		var coast: float = game.gen.coast_at(q)
		if sand_spot == Vector3.INF and coast > 3.0 and coast < 8.0 and game.water.depth_at(q) == 0.0:
			sand_spot = q
	if wet_spot != Vector3.INF:
		place(game, wet_spot+Vector3.UP*0.05)
		await steps(game, 0.3)
		report(s.surface() in ["shallow", "wade"], "in shallow water the steps splash (%s, depth %.2f)" % [s.surface(), game.water.depth_at(wet_spot)])
	else:
		report(false, "found shallow water to stand in")
	if sand_spot != Vector3.INF:
		place(game, sand_spot+Vector3.UP*0.05)
		await steps(game, 0.3)
		report(s.surface() in ["sand", "wetsand", "rock", "pebbles"], "on the beach the steps are sand (%s)" % s.surface())

	# Ambience: day and night beds, under water.
	place(game, start)
	game.time = 90.0
	game.update_light()
	await steps(game, 0.6)
	var w: Dictionary = s.ambience_weights()
	report(float(w.forest_day)+float(w.open_day) > 0.5 and float(w.night)+float(w.night_open) < 0.1, "midday: the day beds play, not the night ones (day %.2f, night %.2f)" % [float(w.forest_day)+float(w.open_day), float(w.night)+float(w.night_open)])
	game.time = 200.0
	game.update_light()
	game.creature.position = start+Vector3(300, 0, 0)  # out of the way: the insects go quiet near it
	await steps(game, 0.6)
	w = s.ambience_weights()
	report(float(w.night)+float(w.night_open) > 0.5 and float(w.forest_day)+float(w.open_day) < 0.1, "night: crickets and the night forest (night %.2f)" % [float(w.night)+float(w.night_open)])
	game.creature.position = start+Vector3(5, 0, 0)
	game.creature.show()
	w = s.ambience_weights()
	report(float(w.night)+float(w.night_open) < 0.3, "the insects fall silent when something hunts nearby (night %.2f)" % [float(w.night)+float(w.night_open)])

	# The surf comes from the sea.
	var wide := 0.0
	for i in 40:
		var inland := Vector3(sin(i*2.4), 0, cos(i*2.4))*(150.0+i*8.0)
		var coast: float = game.gen.coast_at(inland)
		if coast < 60.0 or coast > 200.0:
			continue
		game.player.position = inland+Vector3.UP*game.ground_surface_height(inland)
		s.update_shore()
		wide = maxf(wide, absf(game.gen.coast_at(s.shore.global_position)))
	report(wide > 0.0 and wide < 45.0, "inland the surf is heard from the shore (at most %.0f m off)" % wide)
	place(game, start)

	# The creatures' voices.
	var lost: Array[String] = []
	for kind in game.voices.HEARD:
		var moves: AnimationLibrary = load("res://creatures/%s_anims.res" % kind)
		for clip in game.voices.HEARD[kind]:
			if not moves.has_animation(clip):
				lost.append("%s/%s" % [kind, clip])
			for sound in game.voices.HEARD[kind][clip]:
				if s.sound_set("creatures/"+sound[0]).streams_count == 0:
					lost.append(sound[0])
	report(lost.is_empty(), "every movement that is heard exists, and so does its sound (missing: %s)" % [lost])
	game.creature_anim.play("run")
	for i in range(60):
		await process_frame
	report(game.voices.speakers.any(func(x: Array) -> bool: return x[1] != null), "a Hollow running past is heard")
	game.water.set_process(false)  # it would set underwater from the camera every frame
	game.water.underwater = true
	for i in range(60):
		await process_frame
		game.water.underwater = true
	var world := AudioServer.get_bus_index("World")
	report(AudioServer.is_bus_effect_enabled(world, 0) and float(s.ambience_weights().underwater) > 0.5, "under water the world goes dull and the underwater bed plays")

	game.free()
	await process_frame
	print("RESULT %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)
