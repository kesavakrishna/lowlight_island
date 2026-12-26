# World sounds (sound pass, December 2026). Every recording is CC0 from Freesound (audio/CREDITS.md);
# audio/tools/ fetches and cuts them (recipe.json). One node, set up from island._ready:
#
#   buses     Master <- World <- Effects (the player), Ambience, Creatures; UI and Music straight to Master.
#             World carries the underwater low-pass and the reverb inside the mine, cabin and lighthouse.
#   player    footsteps by surface and gait, brushing through bushes, wading, swimming, splashes, landing,
#             climbing, breathing after a sprint, the flashlight click. step() runs from island.step_world.
#   ambience  beds that follow the land around you, the hour and the weather; rivers and waterfalls placed
#             where they are; birds, creaks and thunder as one-shots around you (_process).
#   noise     how far your own sounds carry, in metres. Creatures closer than that hear you
#             (island.update_creature, population.update_hollow).
#
# Sounds load as imported resources (what an exported build carries); a new file that hasn't been imported yet
# loads straight from disk, so it plays without an import step while working in the project. Each name
# below is a path under audio/ without extension: .ogg is used when present, else .wav (a recording fresh from
# process.mjs; audio/tools/compress.py turns it into an .ogg). A set is a folder of numbered takes (01, 02, ...),
# played in random order without repeats, with small changes in pitch and level.
extends Node

const DIR := "res://audio/"
const BUSES := ["World", "Effects", "Ambience", "Creatures", "UI", "Music"]

# Beds: name -> [file, level (dB at full weight)]. Their weights come from ambience_weights().
const BEDS := {
	"forest_day": ["amb/forest_day", -6.0],
	"open_day": ["amb/open_day", -8.0],
	"night": ["amb/night", -7.0],
	"night_open": ["amb/night_open", -8.0],
	"marsh_night": ["amb/marsh_night", -7.0],
	"cicadas": ["amb/cicadas", -12.0],
	"wind_leaves": ["amb/wind_leaves", -8.0],
	"wind_open": ["amb/wind_open", -9.0],
	"wind_strong": ["amb/wind_strong", -8.0],
	"surf": ["amb/surf", -5.0],
	"surf_big": ["amb/surf_big", -5.0],
	"rain_leaves": ["amb/rain_leaves", -5.0],
	"rain_open": ["amb/rain_open", -6.0],
	"underwater": ["amb/underwater", -6.0],
	"drips": ["amb/drips", -10.0],
}

# Footstep surfaces -> [set, extra dB, how far the step carries (x the gait's base noise)]
const SURFACES := {
	"grass": ["steps/grass", 0.0, 1.0],
	"forest": ["steps/forest", 0.0, 1.1],
	"leaves": ["steps/leaves", -2.0, 1.3],
	"gravel": ["steps/gravel", 0.0, 1.3],
	"pebbles": ["steps/pebbles", 0.0, 1.2],
	"mud": ["steps/mud", -1.0, 1.0],
	"sand": ["steps/sand", -1.0, 0.8],
	"wetsand": ["steps/wetsand", -1.0, 0.9],
	"rock": ["steps/rock", 0.0, 1.1],
	"wood": ["steps/wood", 0.0, 1.4],
	"shallow": ["steps/shallow", 0.0, 1.6],
	"wade": ["move/wade", 0.0, 1.6],
}

var g  # island.gd
var rng := RandomNumberGenerator.new()  # its own: the island's shared rng stays untouched
var sets := {}                          # name -> AudioStreamRandomizer
var pool: Array[AudioStreamPlayer] = []  # the player's own sounds (round robin)
var next_voice := 0
var played: Array[String] = []          # the player sounds started, newest last (checks read it; capped)
var beds := {}                          # name -> AudioStreamPlayer
var bed_level := {}                     # name -> eased linear weight
var breath := AudioStreamPlayer.new()
var rivers: Array[AudioStreamPlayer3D] = []
var river_sounds := {}                     # "river" / "stream" -> looping stream
var falls: Array[AudioStreamPlayer3D] = []
var shore: AudioStreamPlayer3D             # the sea, heard from where it is
var spots: Array[AudioStreamPlayer3D] = []
var next_spot := 0
var thunder := AudioStreamPlayer.new()

# player state
var noise := 0.0           # metres
var stride_left := 0.2
var air_time := 0.0
var fall_speed := 0.0
var was_on_floor := true
var climb_timer := 0.0
var stroke_timer := 0.0
var under_time := 0.0
var light_was := false
var surface_now := "grass"
var breath_level := 0.0
var fear := 0.0            # 0 calm, 1 heart in your throat (eased mood.scare())
var heart_timer := 0.0

# ambience state
var weights := {}
var sense_timer := 0.0
var bird_timer := 8.0
var creak_timer := 20.0
var thunder_delay := -1.0
var thunder_near := 0.0
var gust := 0.0
var river_points := PackedVector3Array()   # y = water level
var river_size := PackedFloat32Array()     # channel width (m)
var fall_spots: Array[Vector4] = []        # xyz, drop
var bush_cells := {}                       # Vector2i (2 m cells) -> true
var underwater := 0.0
var indoor := 0.0

static func ensure_buses() -> void:
	for name in BUSES:
		if AudioServer.get_bus_index(name) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count-1
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, "Master" if name in ["World", "UI", "Music"] else "World")
		if name == "World":
			var low := AudioEffectLowPassFilter.new()
			low.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(i, low)      # 0: under water
			var room := AudioEffectReverb.new()
			room.room_size = 0.55
			room.damping = 0.6
			room.wet = 0.0
			room.dry = 1.0
			AudioServer.add_bus_effect(i, room)     # 1: indoors
			AudioServer.set_bus_effect_enabled(i, 0, false)
			AudioServer.set_bus_effect_enabled(i, 1, false)
		if name == "Creatures":
			var limiter := AudioEffectHardLimiter.new()  # three Hollows shrieking at once must not crackle
			limiter.ceiling_db = -3.0
			AudioServer.add_bus_effect(i, limiter)

func setup(game) -> void:
	g = game
	rng.seed = int(g.world_seed)*31+7
	ensure_buses()
	for k in range(8):
		var voice := AudioStreamPlayer.new()
		voice.bus = "Effects"
		add_child(voice)
		pool.append(voice)
	for name in BEDS:
		var s := stream(BEDS[name][0], true)
		if s == null:
			continue
		var bed := AudioStreamPlayer.new()
		bed.stream = s
		bed.bus = "UI" if name == "underwater" else "Ambience"  # under water is heard through the water, not the World low-pass
		bed.volume_db = -80.0
		add_child(bed)
		beds[name] = bed
		bed_level[name] = 0.0
	breath.stream = stream("move/breath", true)
	breath.bus = "Effects"
	breath.volume_db = -80.0
	add_child(breath)
	thunder.stream = sound_set("amb/thunder", 1.05, 3.0)
	thunder.bus = "Ambience"
	add_child(thunder)
	river_sounds = {"river": stream("amb/river", true), "stream": stream("amb/stream", true)}
	for k in range(3):
		rivers.append(emitter(river_sounds.stream, 12.0, 75.0))
	for k in range(2):
		falls.append(emitter(stream("amb/waterfall", true), 22.0, 140.0))
	shore = emitter(stream("amb/surf", true), 26.0, 230.0)
	for k in range(4):
		var spot := emitter(null, 10.0, 90.0)
		spot.autoplay = false
		spots.append(spot)
	# Where the water runs: every river point, with its width, and the falls.
	for river in g.gen.rivers:
		var points: PackedVector3Array = river.points
		for j in range(0, points.size(), 2):
			river_points.append(points[j])
			river_size.append(float(river.widths[j]) if river.has("widths") and j < river.widths.size() else 4.0)
	for fl in g.gen.falls:
		fall_spots.append(Vector4(fl.foot.x, fl.foot.y, fl.foot.z, fl.drop))
	if g.fall_height > 0.0:
		fall_spots.append(Vector4(g.plunge_pool.x, g.plunge_pool.y, g.plunge_pool.z, g.fall_height))
	for p in g.bushes:
		bush_cells[Vector2i(floori(p.x/2.0), floori(p.z/2.0))] = true
	for p in g.cover:
		for dx in range(-1, 1):
			for dz in range(-1, 1):
				bush_cells[Vector2i(floori(p.x/2.0)+dx, floori(p.z/2.0)+dz)] = true
	g.howl.bus = "Creatures"

# ---- loading ------------------------------------------------------------------------------------
func stream(path: String, loop := false) -> AudioStream:
	var base := DIR+path
	for ext in [".ogg", ".wav"]:
		var s: AudioStream = null
		if ResourceLoader.exists(base+ext):
			s = (load(base+ext) as AudioStream).duplicate()  # a copy, so looping one use doesn't loop the others
		elif FileAccess.file_exists(base+ext):
			s = AudioStreamOggVorbis.load_from_file(base+ext) if ext == ".ogg" else AudioStreamWAV.load_from_file(base+ext)
		if s == null:
			continue
		if s is AudioStreamOggVorbis:
			s.loop = loop
		elif loop:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length()*s.mix_rate)  # in frames, whatever the compression
		return s
	return null

func sound_set(path: String, pitch := 1.06, level := 2.0) -> AudioStreamRandomizer:
	if sets.has(path):
		return sets[path]
	var r := AudioStreamRandomizer.new()
	r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	r.random_pitch = pitch
	r.random_volume_offset_db = level
	for i in range(1, 60):
		var s := stream("%s/%02d" % [path, i])
		if s == null:
			break
		r.add_stream(-1, s)
	if r.streams_count == 0:
		var single := stream(path)  # a set of one: audio/<path>.ogg
		if single != null:
			r.add_stream(-1, single)
	sets[path] = r
	return r

func emitter(s: AudioStream, unit: float, reach: float) -> AudioStreamPlayer3D:
	var e := AudioStreamPlayer3D.new()
	e.stream = s
	e.bus = "Ambience"
	e.unit_size = unit
	e.max_distance = reach
	e.attenuation_filter_cutoff_hz = 6000.0  # far sounds lose their top
	e.volume_db = -80.0
	add_child(e)
	return e

# One of the player's own sounds.
func play(path: String, db := 0.0, pitch := 1.0) -> void:
	var s := sound_set(path)
	if s.streams_count == 0:
		return
	var voice := pool[next_voice]
	next_voice = (next_voice+1) % pool.size()
	voice.stream = s
	voice.volume_db = db
	voice.pitch_scale = pitch
	voice.play()
	played.append(path)
	if played.size() > 64:
		played.remove_at(0)

# Something you do with your hands (audio/actions/). `carries` is how far away it is heard, in metres.
func act(what: String, db := 0.0, carries := 0.0) -> void:
	if g.quiet:
		return  # a co-op run being replayed after a reconnect
	play("actions/"+what, db)
	g.arms.did(what)
	noise = maxf(noise, carries)

# ---- the player ---------------------------------------------------------------------------------
# From island.step_world after the move.
func step(delta: float, sprinting: bool) -> void:
	var player: CharacterBody3D = g.player
	var w = g.water
	noise = maxf(noise-delta*14.0, 0.0)
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	var on_floor := player.is_on_floor()
	var climbing: bool = not g.climb_path.is_empty()
	# Landing and jumping.
	if not on_floor and not climbing and not w.swimming:
		air_time += delta
		fall_speed = maxf(fall_speed, -player.velocity.y)
		if was_on_floor and player.velocity.y > 3.0:
			play("move/cloth", -10.0)
			footstep(-6.0, false)
	elif on_floor and not was_on_floor and air_time > 0.25 and fall_speed > 3.5:
		var hard := clampf((fall_speed-3.5)/8.0, 0.0, 1.0)
		surface_now = surface()
		if surface_now == "rock":
			play("move/land_rock", lerpf(-6.0, 2.0, hard))
		else:
			footstep(lerpf(0.0, 5.0, hard), false, 0.92)
			footstep(lerpf(-6.0, 1.0, hard), false, 0.85)
		play("move/cloth", -8.0)
		noise = maxf(noise, lerpf(6.0, 14.0, hard))
	if on_floor or climbing or w.swimming:
		air_time = 0.0
		fall_speed = 0.0
	was_on_floor = on_floor
	# Footsteps: one per stride, by distance walked.
	if on_floor and not climbing and not w.swimming and not g.floaters.rafting and flat > 0.6:
		stride_left -= flat*delta
		if stride_left <= 0.0:
			stride_left = clampf(0.9+flat*0.22, 1.1, 2.6)
			surface_now = surface()
			footstep(4.0 if sprinting else (-9.0 if g.crouched else 0.0), sprinting)
	else:
		stride_left = minf(stride_left, 0.25)  # the first step comes soon after you set off
	# Climbing: bark under the hands.
	if climbing:
		climb_timer -= delta
		if climb_timer <= 0.0:
			climb_timer = 0.42
			play("move/climb", -8.0, rng.randf_range(0.9, 1.1))
			noise = maxf(noise, 4.0)
	# Swimming strokes, paddling, the splash in, the gasp up.
	if w.swimming or (g.floaters.rafting and g.floaters.raft != null and g.floaters.raft.linear_velocity.length() > 0.4):
		var moving: bool = flat > 0.4 or absf(player.velocity.y) > 0.6 or g.floaters.rafting
		stroke_timer -= delta
		if moving and stroke_timer <= 0.0:
			var fast: bool = flat > 2.6
			stroke_timer = 0.34 if fast else 0.6
			play("move/wade", (-2.0 if fast else -7.0)-(10.0 if w.head_under else 0.0), rng.randf_range(0.85, 1.0))
			noise = maxf(noise, 9.0 if fast else 5.0)
	if w.splash_pending > 0.0:
		var hard := clampf(w.splash_pending/10.0, 0.0, 1.0)
		play("move/splash", lerpf(-12.0, 0.0, hard))
		noise = maxf(noise, lerpf(8.0, 18.0, hard))
		w.splash_pending = 0.0
	if w.head_under:
		under_time += delta
	else:
		if under_time > 3.5:
			play("move/gasp", -6.0 if under_time > 10.0 else -12.0)
		under_time = 0.0
	# Breathing hard after sprinting or a hard swim.
	var tired := 1.0-smoothstep(12.0, 50.0, float(g.stamina))
	breath_level = move_toward(breath_level, tired if (sprinting or breath_level > 0.05 or w.swimming) and not w.head_under else 0.0, delta*0.6)
	set_level(breath, breath_level, -9.0)
	# The flashlight.
	if g.light.visible != light_was:
		light_was = g.light.visible
		play("move/click", -6.0)
	# Your heart: the more something has noticed you, the harder and faster it beats. Nothing on the screen tells you.
	var scare: float = g.mood.scare()
	fear = move_toward(fear, scare, delta*(1.2 if scare > fear else 0.15))
	heart_timer -= delta
	if fear > 0.1 and heart_timer <= 0.0:
		heart_timer = lerpf(1.05, 0.4, fear)
		play("actions/heart", lerpf(-24.0, -4.0, fear))

func footstep(db: float, running: bool, pitch := 1.0) -> void:
	var s: Array = SURFACES.get(surface_now, SURFACES.grass)
	var path: String = s[0]
	if surface_now == "rock" and running:
		path = "steps/rock_run"
	if sound_set(path).streams_count == 0:
		path = "steps/grass"
	play(path, db+float(s[1]), pitch*rng.randf_range(0.97, 1.03))
	# Forest floor: dry leaves on top now and then.
	if surface_now == "forest" and rng.randf() < 0.35:
		play("steps/leaves", db-7.0)
	var base: float = 14.0 if running else (1.5 if g.crouched else (7.0 if g.carrying else 5.0))
	noise = maxf(noise, base*float(s[2]))
	if running:
		play("move/cloth", -16.0)
	# Pushing through bushes and tall grass.
	var p: Vector3 = g.player.position
	if bush_cells.has(Vector2i(floori(p.x/2.0), floori(p.z/2.0))):
		play("move/bush", db-(4.0 if g.crouched else 1.0), rng.randf_range(0.9, 1.1))
		noise = maxf(noise, 16.0 if running else (2.5 if g.crouched else 7.0))

# What is underfoot.
func surface() -> String:
	var player: CharacterBody3D = g.player
	var p: Vector3 = player.position
	var wet: Dictionary = g.water.feet_in_water()
	if not wet.is_empty():
		return "shallow" if float(wet.depth) < 0.35 else "wade"
	var on_terrain := false
	var other := false
	for i in range(player.get_slide_collision_count()):
		var hit := player.get_slide_collision(i).get_collider()
		if hit == g.terrain_body:
			on_terrain = true
		elif hit is Node and (hit as Node).has_meta("climbable"):
			return "wood"
		elif hit != null:
			other = true
	if other and not on_terrain:
		return "rock"  # boulders, cliff shells, towers, story stonework
	var ground := ground_at(p)
	if ground in ["forest", "grass"] and player.get_floor_normal().y < 0.8 and g.gen.weight(p, g.gen.HIGH) > 0.4:
		return "rock"
	return ground

# What the open ground is made of.
func ground_at(p: Vector3) -> String:
	var gen = g.gen
	if g.trails.on(p, 0.2):
		return "pebbles"
	var coast: float = gen.coast_at(p)
	if gen.weight(p, gen.BEACH) > 0.5 or coast < 14.0:
		return "wetsand" if coast < 9.0 or p.y < g.water.SEA_BASE+1.4 else "sand"
	if gen.weight(p, gen.WET) > 0.55:
		return "mud"
	if gen.fresh_distance_at(p) < 5.0:
		return "gravel"
	return "forest" if g.regional_cover(p) > 0.5 else "grass"

# A teammate's step, heard from where they are (player/teammate.gd). In the dark you can't tell whose it is.
func step_of(feet: AudioStreamPlayer3D, s) -> void:
	var under := "wade" if s.wading else ("wood" if s.perch != null else ground_at(s.position))
	feet.stream = sound_set(SURFACES[under][0])
	feet.volume_db = float(SURFACES[under][1]) + (4.0 if s.speed > 5.8 else (-9.0 if s.crouched else 0.0))
	feet.play()

# ---- ambience -----------------------------------------------------------------------------------
func _process(delta: float) -> void:
	if g == null or g.player == null or not g.player.is_inside_tree():
		return
	sense_timer -= delta
	if sense_timer <= 0.0:
		sense_timer = 0.25
		weights = ambience_weights()
		update_water()
		update_shore()
	var blend := minf(delta*0.8, 1.0)
	for name in beds:
		bed_level[name] = lerpf(bed_level[name], float(weights.get(name, 0.0)), blend)
		set_level(beds[name], bed_level[name], BEDS[name][1])
	# Under water: everything else dulls; indoors: a room.
	underwater = move_toward(underwater, 1.0 if g.water.underwater else 0.0, delta*4.0)
	indoor = float(g.indoor)
	var world := AudioServer.get_bus_index("World")
	AudioServer.set_bus_effect_enabled(world, 0, underwater > 0.01)
	(AudioServer.get_bus_effect(world, 0) as AudioEffectLowPassFilter).cutoff_hz = lerpf(20000.0, 450.0, sqrt(underwater))
	AudioServer.set_bus_volume_db(world, -8.0*underwater)
	AudioServer.set_bus_effect_enabled(world, 1, indoor > 0.05)
	(AudioServer.get_bus_effect(world, 1) as AudioEffectReverb).wet = 0.3*indoor
	update_spots(delta)

func set_level(player: Node, level: float, db: float) -> void:
	var on := level > 0.003
	if on and not player.playing:
		player.play(rng.randf_range(0.0, maxf(player.stream.get_length()-1.0, 0.0)) if player.stream != null else 0.0)
	player.stream_paused = not on
	player.volume_db = linear_to_db(maxf(level, 0.0001))+db

# Bed weights (0..1) from the land around you, the hour and the weather.
func ambience_weights() -> Dictionary:
	var gen = g.gen
	var p: Vector3 = g.player.position
	var day: float = g.daylight
	var night := 1.0-day
	var forest: float = maxf(g.regional_cover(p), g.canopy_shade)
	var open := 1.0-forest
	var marsh: float = clampf(gen.weight(p, gen.WET)+(1.0-smoothstep(4.0, 45.0, gen.fresh_distance_at(p)))*0.6, 0.0, 1.0)
	var coast: float = 1.0-smoothstep(12.0, 60.0, maxf(gen.coast_at(p), 0.0))   # further inland: update_shore()
	var rain: float = g.weather_dim
	var storm: float = smoothstep(0.3, 1.0, rain)
	var height := smoothstep(25.0, 120.0, p.y)
	gust = lerpf(gust, rng.randf(), 0.02)
	var fury: float = g.mood.fury  # something is hunting you: the wind gets up
	var wind := clampf(0.3+0.5*height+0.6*storm+0.6*fury+0.25*(gust-0.5), 0.0, 1.0)
	var inside := clampf(indoor, 0.0, 1.0)
	var out := 1.0-inside*0.85
	# The insects and frogs fall silent when something that hunts is near: often the first warning you get.
	var calm: float = 1.0-0.9*smoothstep(0.0, 0.45, g.lamps.danger_at(p, 36.0))
	var w := {
		"forest_day": forest*day*(1.0-0.6*storm),
		"open_day": open*day*(1.0-0.6*storm),
		"night": forest*night*(1.0-0.4*storm)*calm,
		"night_open": open*night*(1.0-0.4*storm)*calm,
		"marsh_night": marsh*night*(1.0-0.5*storm)*calm,
		"cicadas": clampf(day*night*4.0, 0.0, 1.0)*(0.4+0.6*forest)*(1.0-storm)*calm,
		"wind_leaves": forest*wind,
		"wind_open": open*(0.5+0.5*wind),
		"wind_strong": maxf(maxf(height, storm), 0.8*fury)*wind,
		"surf": coast*(1.0-storm),
		"surf_big": coast*storm,
		"rain_leaves": rain*maxf(forest, inside),
		"rain_open": rain*open*(1.0-inside),
		"underwater": underwater,
		"drips": smoothstep(0.75, 1.0, inside),  # deep inside: the mine (the cabin and lighthouse are drier)
	}
	for name in w:
		if name not in ["underwater", "drips"]:
			w[name] = float(w[name])*out
	return w

# By the water the surf is all around you (the bed). Inland it comes from the nearest beach, so in the dark you can walk
# away from it, or toward it.
func update_shore() -> void:
	var p: Vector3 = g.player.position
	var gen = g.gen
	var far := maxf(gen.coast_at(p), 0.0)
	var inland := Vector3(gen.coast_at(p+Vector3(10, 0, 0))-gen.coast_at(p-Vector3(10, 0, 0)), 0, gen.coast_at(p+Vector3(0, 0, 10))-gen.coast_at(p-Vector3(0, 0, 10))).normalized()
	shore.global_position = Vector3(p.x, g.water.SEA_BASE+1.0, p.z)-inland*far
	set_level(shore, smoothstep(12.0, 60.0, far)*(1.0-indoor*0.85), lerpf(-3.0, 3.0, g.weather_dim))

# Rivers and waterfalls: the three nearest stretches of river and the two nearest falls carry an emitter.
func update_water() -> void:
	var p: Vector3 = g.player.position
	var picked: Array[int] = []
	for k in range(rivers.size()):
		var best := -1
		var best_d := 80.0*80.0
		for i in range(river_points.size()):
			var d := p.distance_squared_to(river_points[i])
			if d >= best_d:
				continue
			var apart := true
			for j in picked:
				if river_points[j].distance_squared_to(river_points[i]) < 30.0*30.0:
					apart = false
					break
			if apart:
				best = i
				best_d = d
		var e := rivers[k]
		if best < 0:
			set_level(e, 0.0, 0.0)
			continue
		picked.append(best)
		# Broad rivers rush; knee-deep streams babble.
		var kind := "river" if river_size[best] > 7.0 else "stream"
		if river_sounds[kind] != null and e.stream != river_sounds[kind]:
			e.stream = river_sounds[kind]
			e.volume_db = -80.0
		var to := river_points[best]+Vector3.UP*0.3
		e.global_position = to if e.volume_db < -60.0 else e.global_position.lerp(to, 0.35)
		set_level(e, clampf(river_size[best]/10.0, 0.35, 1.0), -4.0)
	var order := range(fall_spots.size())
	order.sort_custom(func(a: int, b: int) -> bool: return p.distance_squared_to(Vector3(fall_spots[a].x, fall_spots[a].y, fall_spots[a].z)) < p.distance_squared_to(Vector3(fall_spots[b].x, fall_spots[b].y, fall_spots[b].z)))
	for k in range(falls.size()):
		if k >= order.size():
			set_level(falls[k], 0.0, 0.0)
			continue
		var f: Vector4 = fall_spots[order[k]]
		falls[k].global_position = Vector3(f.x, f.y+1.0, f.z)
		set_level(falls[k], clampf(f.w/8.0, 0.4, 1.0), 0.0)

# Birds in the day, creaking trunks in the wind, thunder after the lightning.
func update_spots(delta: float) -> void:
	var p: Vector3 = g.player.position
	var day: float = g.daylight
	bird_timer -= delta
	if bird_timer <= 0.0:
		bird_timer = rng.randf_range(5.0, 16.0)
		if day > 0.4 and g.weather_dim < 0.5 and underwater < 0.5 and indoor < 0.5:
			spot("amb/birds", p+Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()*rng.randf_range(14.0, 40.0)+Vector3.UP*rng.randf_range(6.0, 14.0), -4.0)
	creak_timer -= delta
	if creak_timer <= 0.0:
		creak_timer = rng.randf_range(14.0, 35.0)
		if float(weights.get("wind_leaves", 0.0)) > 0.35 and indoor < 0.5:
			spot("amb/creak", p+Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()*rng.randf_range(8.0, 22.0)+Vector3.UP*5.0, -8.0)
	if thunder_delay >= 0.0:
		thunder_delay -= delta
		if thunder_delay < 0.0:
			thunder.volume_db = lerpf(-10.0, 0.0, thunder_near)
			thunder.play()

# Lightning struck this many metres away: the sound comes after it, softer the farther it was.
func thunder_after(away: float) -> void:
	thunder_delay = away/340.0
	thunder_near = 1.0-clampf(away/950.0, 0.0, 1.0)

func spot(path: String, at: Vector3, db: float) -> void:
	var s := sound_set(path, 1.08, 3.0)
	if s.streams_count == 0 or g.quiet:
		return
	var e := spots[next_spot]
	next_spot = (next_spot+1) % spots.size()
	e.stream = s
	e.global_position = at
	e.volume_db = db
	e.play()
