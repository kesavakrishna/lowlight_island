extends RefCounted
# Expedition stage 5 (STORY.md): weather, tides and nightly events.
#   Each day rolls its weather (clear, storm or fog; day 1 is always clear) and its night (clear, fog or a
#   blood moon from day 2). Storms darken the sky and bring rain and lightning. Out in the open above 42 m
#   during a storm, lightning hunts you: get under cover (canopy, the station hut, the mine) within 10 s or
#   it strikes. Forty seconds into a storm the gorge floods: anyone by the plunge pool has 8 s to climb out
#   before the water sweeps them downstream and injures them. A storm may also bring a landslide that buries
#   one rope climb for good. Fog thickens the haze. A blood moon turns the moon red and raises the island
#   alert floor (more hunters). Two tides a day raise and lower the sea by half a metre, so the shoals to the
#   islets can only be waded near low tide.

var g   # island.gd
var s   # story/expedition.gd
var rng := RandomNumberGenerator.new()

var today := "clear"         # clear, storm, fog
var tonight := "clear"       # clear, fog, blood
var storm_start := -1.0      # game clock
var storm_end := -1.0
var landslide := false       # this storm buries a rope
var storm_on := false
var storm_time := 0.0        # seconds the current storm has run
var blood_moon := false
var lightning_timer := 4.0
var strike_warning := -1.0
var flood_warning := -1.0
var flooding := false
var tide := 0.0
var was_night := false
var rain: CPUParticles3D
var sea: MeshInstance3D
var pool: MeshInstance3D
var pool_y := 0.0

const STRIKE_HEIGHT := 42.0
const SEA_LEVEL := -1.22

func setup(game, story) -> void:
	g = game
	s = story
	rng.seed = int(g.world_seed)*7193+11

func build() -> void:
	for child in g.get_children():
		if child is MeshInstance3D and child.mesh is PlaneMesh:
			var size: Vector2 = child.mesh.size
			if size.x > 3000.0:
				sea = child
			elif Vector2(child.position.x-g.plunge_pool.x, child.position.z-g.plunge_pool.z).length() < 0.5:
				pool = child
				pool_y = child.position.y
	if sea == null:
		sea = g.water.sea_near  # the moving sea (world/water.gd); the tide reaches it through sea_level
	rain = CPUParticles3D.new()
	g.add_child(rain)
	rain.amount = 1400
	rain.lifetime = 0.9
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(16, 0.5, 16)
	rain.direction = Vector3.DOWN
	rain.spread = 4.0
	rain.initial_velocity_min = 14.0
	rain.initial_velocity_max = 18.0
	rain.gravity = Vector3(0, -12, 0)
	rain.local_coords = false
	var drop := BoxMesh.new()
	drop.size = Vector3(0.012, 0.42, 0.012)
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.75, 0.82, 0.9, 0.45)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = wet
	rain.mesh = drop
	rain.emitting = false
	roll(s.day)

# The day's weather and the coming night's event.
func roll(day: int) -> void:
	today = "clear"
	tonight = "clear"
	storm_start = -1.0
	storm_end = -1.0
	landslide = false
	if day > 1:
		var r := rng.randf()
		today = "storm" if r < 0.3 else ("fog" if r < 0.5 else "clear")
		var n := rng.randf()
		tonight = "blood" if n < 0.2 else ("fog" if n < 0.42 else "clear")
	if today == "storm":
		storm_start = rng.randf_range(g.FIRST_DAWN+20.0, 110.0)
		storm_end = storm_start+rng.randf_range(70.0, 110.0)
		landslide = rng.randf() < 0.5
	forecast()

func forecast() -> void:
	if s.day > 1:
		var words := {"storm": "Dark clouds are building. A storm is coming.", "fog": "A thick fog hangs over the island.", "clear": ""}
		if words[today] != "":
			g.show_message(words[today], 4.0)

func force_storm() -> void:  # tests
	today = "storm"
	storm_start = g.time-1.0
	storm_end = g.time+200.0
	landslide = true

func exposed() -> bool:
	var p: Vector3 = g.player.position
	return p.y > STRIKE_HEIGHT and g.canopy_cover(p) < 0.2 and s.indoor_at(p) < 0.3

func in_gorge() -> bool:
	var p: Vector3 = g.player.position
	return Vector2(p.x-g.plunge_pool.x, p.z-g.plunge_pool.z).length() < 36.0 and p.y < g.plunge_pool.y+3.5

func step(delta: float) -> void:
	var t: float = g.time
	var n: bool = g.night_active()
	if n and not was_night:
		var events := {"fog": "Fog rolls in with the dark.", "blood": "The moon rises red. Everything is hunting tonight.", "clear": ""}
		if events[tonight] != "":
			g.show_message(events[tonight], 4.0)
	was_night = n
	var was_storm := storm_on
	storm_on = today == "storm" and t >= storm_start and t < storm_end
	if storm_on and not was_storm:
		g.show_message("The storm breaks. Stay off the high ground.", 4.0)
	storm_time = storm_time+delta if storm_on else 0.0
	g.weather_dim = move_toward(g.weather_dim, 1.0 if storm_on else 0.0, delta*0.2)
	var fog := (0.010 if today == "fog" and not n else 0.0)+(0.018 if tonight == "fog" and n else 0.0)
	g.fog_extra = move_toward(g.fog_extra, fog, delta*0.004)
	blood_moon = tonight == "blood" and n
	g.moon_tint = Color("d2483a") if blood_moon else Color("9cbcf0")
	rain.emitting = g.weather_dim > 0.35 and s.indoor_at(g.player.position) < 0.3
	rain.global_position = g.player.global_position+Vector3.UP*9.0
	# Lightning flashes, and the strike that finds anyone exposed up high.
	g.flash = maxf(g.flash-delta*5.0, 0.0)
	if storm_on:
		lightning_timer -= delta
		if lightning_timer <= 0.0:
			lightning_timer = rng.randf_range(5.0, 14.0)
			g.flash = 1.0
	var hurtable: bool = not (g.me.down or g.me.escaped)
	if storm_on and exposed() and not g.test_invisible and hurtable:
		if strike_warning < 0.0:
			strike_warning = 10.0
			g.show_message("Your hair stands on end. Lightning! Get off the high ground or under cover!", 4.0)
		strike_warning -= delta
		if strike_warning <= 0.0:
			g.flash = 1.0
			strike_warning = -1.0
			g.lose("Lightning struck you on the exposed heights.")
			return
	else:
		strike_warning = -1.0
	# Flash flood in the gorge.
	var was_flooding := flooding
	flooding = storm_on and storm_time > 40.0
	if pool != null:
		pool.position.y = move_toward(pool.position.y, pool_y+(1.3 if flooding else 0.0), delta*0.25)
	if flooding and not was_flooding and in_gorge():
		g.show_message("The river is rising fast! Climb out of the gorge!", 4.0)
	if flooding and in_gorge() and not g.test_invisible and hurtable:
		if flood_warning < 0.0:
			flood_warning = 8.0
		flood_warning -= delta
		if flood_warning <= 0.0:
			flood_warning = -1.0
			swept_away()
	else:
		flood_warning = -1.0
	# A landslide buries one rope climb.
	if storm_on and landslide and storm_time > 60.0 and s.host():
		landslide = false
		s.collapse_rope()
	# Tides: two a day, half a metre either way.
	tide = sin(t*TAU/((g.NIGHT-2.0-g.FIRST_DAWN)*0.5))
	g.sea_offset = 0.3*tide  # v9: smaller (owner: the tide flooded the lowered shores)

func swept_away() -> void:
	var down: Vector3 = -g.side
	var land: Vector3 = g.plunge_pool+down*45.0
	for k in range(30):
		var q: Vector3 = land+g.axis*(k%2*2-1)*k*2.0
		if g.freshwater_distance(q) > 3.0 and g.coast_depth(q) > 5.0:
			land = q
			break
	g.player.position = Vector3(land.x, g.ground_surface_height(land)+0.2, land.z)
	g.player.velocity = Vector3.ZERO
	g.climb_path.clear()
	g.perch = null
	s.injure("The flood sweeps you down the gorge and throws you onto the rocks.")

func tide_word() -> String:
	var rising: bool = cos(g.time*TAU/((g.NIGHT-2.0-g.FIRST_DAWN)*0.5)) > 0.0
	if tide > 0.7:
		return "high"
	if tide < -0.7:
		return "low"
	return "rising" if rising else "falling"

# "Fog. The tide is falling."
func words() -> String:
	var sky: String = {"storm": "Storm" if storm_on else ("A storm is coming" if today == "storm" and g.time < storm_start else "Clear sky"), "fog": "Fog", "clear": "Clear sky"}[today]
	if g.night_active():
		sky = {"blood": "Blood moon", "fog": "Fog", "clear": sky}[tonight]
	return "%s. The tide is %s." % [sky, tide_word()]

func warnings() -> Array:
	var out: Array = []
	if strike_warning >= 0.0:
		out.append("LIGHTNING. Get off the high ground, or under cover")
	if flood_warning >= 0.0:
		out.append("The river is rising. Climb out of the gorge")
	return out
