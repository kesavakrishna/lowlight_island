extends Node
# The music, and the sudden sounds. audio/tools/make_music.py makes them all. There is hardly any music, because
# silence is worse, and every piece tells you something true:
#
#   night        you are alone in the dark. It stays a minute or two, then leaves you with nothing
#   near         something is noticing you. It grows with your heartbeat (world/sound.gd `fear`)
#   hunt         something is after you (world/mood.gd `fury`)
#   under        you are in the mine or the nest
#   signal       the great lamp burns, and everything on the island is coming
#   dusk, dawn   once each, as the light goes and as it comes back
#
# The scares: a blow when something starts to hunt you (seen), another when you turn and a creature is standing right
# there (there), and a chord that sinks once it has lost you (lost). On a quiet night something also snaps, falls or
# groans out in the trees. That is nothing at all, so it never happens with a creature about: what the insects and the
# lamps tell you has to stay true.

const LOOPS := {"night": -8.0, "near": -8.0, "hunt": -4.0, "under": -8.0, "signal": -4.0}  # dB at their loudest
const QUIET_FOR := 45.0       # metres round you that must be empty before the forest plays tricks

var g                         # island.gd
var rng := RandomNumberGenerator.new()
var loops := {}               # name -> AudioStreamPlayer
var level := {}               # name -> how loud it is now, 0 to 1
var single := AudioStreamPlayer.new()   # dusk and dawn
var scare := AudioStreamPlayer.new()
var clock := 0.0
var last_scare := -60.0
var last_seen := {}           # creature -> when you last had it in front of you
var look_again := 0.0
var night_plays := false
var night_timer := 60.0
var trick_timer := 90.0
var was_dark := true          # the first night has already fallen when you wake up
var was_hunted := false
var was_calm := true

func setup(game) -> void:
	g = game
	rng.seed = int(g.world_seed)*13+5
	for name in LOOPS:
		var player := AudioStreamPlayer.new()
		player.stream = g.sound.stream("music/"+name, true)
		player.bus = "Music"
		player.volume_db = -80.0
		add_child(player)
		loops[name] = player
		level[name] = 0.0
	for player in [single, scare]:
		player.bus = "Music"
		add_child(player)

func _process(delta: float) -> void:
	if g == null or loops.is_empty():
		return
	var playing: bool = g.started and not g.ended
	var goal := levels() if playing else {}
	for name in loops:
		var to := float(goal.get(name, 0.0))
		var rate := 0.7 if name == "hunt" or not playing else 0.22
		level[name] = move_toward(level[name], to, delta*(rate if to > level[name] else rate*0.5))
		g.sound.set_level(loops[name], level[name], LOOPS[name])
	if not playing:
		return
	clock += delta
	night_timer -= delta
	if night_timer <= 0.0:
		night_plays = not night_plays
		night_timer = rng.randf_range(70.0, 110.0) if night_plays else rng.randf_range(100.0, 220.0)
	watch_the_sky()
	watch_the_hunt()
	look_again -= delta
	if look_again <= 0.0:
		look_again = 0.15
		look_for_creatures()
	trick_timer -= delta
	if trick_timer <= 0.0:
		trick_timer = rng.randf_range(50.0, 150.0)
		play_a_trick()

# How loud each loop should be right now.
func levels() -> Dictionary:
	var siege: bool = g.story != null and g.story.lit and g.night_active()
	var hunt := 0.0 if siege else smoothstep(0.2, 1.0, g.mood.fury)
	var calm := 1.0-hunt
	var near := smoothstep(0.12, 0.8, g.sound.fear)*calm*(0.0 if siege else 1.0)
	var under: float = smoothstep(0.75, 1.0, g.indoor)*calm
	return {"signal": float(siege), "hunt": hunt, "near": near, "under": under,
		"night": float(night_plays and not siege)*smoothstep(0.35, 0.1, g.daylight)*(1.0-near)*calm*(1.0-under)}

func watch_the_sky() -> void:
	var dark: bool = g.daylight < (0.45 if was_dark else 0.35)
	if dark == was_dark:
		return
	was_dark = dark
	if g.mood.fury == 0.0:
		once("dusk" if dark else "dawn")

func once(name: String) -> void:
	single.stream = g.sound.stream("music/"+name)
	single.volume_db = -5.0
	single.play()

func watch_the_hunt() -> void:
	var calm: bool = g.mood.fury == 0.0
	if was_calm and not calm:
		strike("seen", 20.0)
	was_calm = calm
	if was_hunted and not g.mood.was_hunted:
		strike("lost", 0.0)
	was_hunted = g.mood.was_hunted

# One of the scares, unless there was another less than `rest` seconds ago. Too many, and you stop jumping.
func strike(name: String, rest: float) -> bool:
	if clock-last_scare < rest or g.quiet:
		return false
	last_scare = clock
	scare.stream = g.sound.sound_set("scares/"+name, 1.04, 1.0)
	scare.volume_db = -3.0
	scare.play()
	return true

# You turn round, and it is standing there.
func look_for_creatures() -> void:
	var eye: Vector3 = g.camera.global_position
	var ahead: Vector3 = -g.camera.global_basis.z
	var can_see: bool = g.daylight > 0.4 or g.light.visible and g.mood.torch_out <= 0.0
	for body in creatures():
		var to: Vector3 = body.global_position+Vector3.UP*1.2*body.scale.y-eye
		var reach := (12.0 if can_see else 5.0)*body.scale.y
		if to.length() > reach or to.normalized().dot(ahead) < 0.8 or behind_something(eye, to):
			continue
		if clock-float(last_seen.get(body, -60.0)) > 15.0:
			strike("there", 25.0)
		last_seen[body] = clock

func behind_something(eye: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(eye, eye+to*0.92, 1)
	return not g.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Every creature that could hurt you, as long as it is there to be seen.
func creatures() -> Array[Node3D]:
	var bodies: Array[Node3D] = []
	if g.creature.visible:
		bodies.append(g.creature)
	for c in g.population.list:
		if c.body.visible and c.kind != "Veilcap":
			bodies.append(c.body)
	if g.story != null:
		for c in g.story.sleepers+g.story.threats.stalkers+g.story.threats.gliders:
			if c.body.visible:
				bodies.append(c.body)
		if not g.story.threats.lowlight.is_empty():
			bodies.append(g.story.threats.lowlight.body)
	return bodies

func play_a_trick() -> void:
	var here: Vector3 = g.player.position
	if g.daylight > 0.3 or g.indoor > 0.3 or g.water.swimming or g.sound.fear > 0.05:
		return
	for body in creatures():
		if body.global_position.distance_to(here) < QUIET_FOR:
			return
	var behind: Vector3 = Vector3(g.camera.global_basis.z.x, 0, g.camera.global_basis.z.z).normalized().rotated(Vector3.UP, rng.randf_range(-0.9, 0.9))
	match rng.randi() % 3:
		0: g.sound.spot("scares/snap", here+behind*rng.randf_range(10.0, 20.0), -2.0)
		1: g.sound.spot("scares/fall", here+behind*rng.randf_range(35.0, 60.0), 4.0)
		2: g.sound.spot("scares/groan", here+behind*rng.randf_range(25.0, 45.0)+Vector3.UP*4.0, 2.0)
