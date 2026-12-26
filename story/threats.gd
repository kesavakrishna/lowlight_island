extends RefCounted
# Expedition stages 3 and 4 (STORY.md): the island alert, hunters, the lighthouse siege on the final night,
# flares, and three new creatures.
#   Island alert  0..1. Rises with the flashlight and sprinting at night, with chases and flares, and has a
#                 floor that climbs each day (more on a blood moon). It sharpens every creature's senses
#                 (population.noticing via island.alert_boost) and above 0.6 sends Hollow hunters after you.
#                 The lit lamp holds it at 1.
#   Siege         Lit lamp + night: Hollows converge on the lighthouse door and hammer on it; planks reinforce it.
#   Mire Stalker  Rivers and marshes at night. Stalks anyone wading, lunges after a short wind-up. Leave the
#                 water and it gives up; it never comes near the fords.
#   Canopy Glider Jungle canopy at night. Circles anyone up a tree and swoops; unless you hold on (crouched
#                 at the trunk, or hidden in the leaves) it knocks you off, and the fall can injure or kill.
#   The Lowlight  A towering drowned man with a light in his ribs. Wakes when the alert peaks or the lamp is lit.
#                 Slow, relentless, hears movement and light from far; only hiding loses it, and a flare stuns it.
# The models and movements are in creatures/ (build_creatures.gd, animate_creatures.gd). The Lowlight's is his own
# (build_lowlight.gd), on the Hollow's skeleton, at three times the size.

var g   # island.gd
var s   # story/expedition.gd
var rng := RandomNumberGenerator.new()

var alert := 0.0
var hunters_tonight := 0
var hunter_timer := 20.0
var hunters_total := 0
var siege_timer := 0.0
var siege_tick := 0.0
var progress := {}                   # siege Hollow -> [closest distance to the door, seconds without progress]
var siege_spawned := 0
var spent := {}                      # siege Hollows that have given up on the door
var bouts := {}                      # siege Hollow -> seconds spent at the door
var knock_warn := 0.0
const SIEGE_WAVE_CAP := 6
const HOLLOW_BATTER := 1.0           # door points per second, quiet (x NOISE_MULT when you are not)
const LOWLIGHT_BATTER := 2.0
const NOISE_MULT := 4.0
const HOLLOW_BOUT := 20.0
const LOWLIGHT_BOUT := 25.0
var last_chasers := 0
var was_night := false
var flares_live: Array = []          # [light, seconds left]

var stalkers: Array = []
var stalker_warned := false
var gliders: Array = []
var glider_timer := 0.0
var glider_cooldown := 0.0
var glider_scared := 0.0
var knockdowns := 0                  # gliders that knocked a climber out of a tree (and holds that resisted)
var holds := 0
var lowlight: Dictionary = {}
var lowlight_day := 0

const STALKER_SPEED := 3.9
const LOWLIGHT_SPEED := 3.4
const FLARE_LIGHT := 16.0            # how bright a flare burns

func setup(game, story) -> void:
	g = game
	s = story
	rng.seed = int(g.world_seed)*31337+3

func build() -> void:
	build_stalkers()

# An AnimationPlayer with an empty "kill" clip, so catch_player() works for the procedural creatures.
func kill_anim(parent: Node) -> AnimationPlayer:
	var anim := AnimationPlayer.new()
	parent.add_child(anim)
	var lib := AnimationLibrary.new()
	var clip := Animation.new()
	clip.length = 1.0
	lib.add_animation("kill", clip)
	anim.add_animation_library("", lib)
	return anim

func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

func night() -> bool:
	return g.night_active()

func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x-b.x, a.z-b.z).length()

# ---- the island alert ---------------------------------------------------------------------------

func alert_floor() -> float:
	var floor_level := minf(0.12*(s.day-1), 0.45)
	if s.weather.blood_moon:
		floor_level += 0.35
	return minf(floor_level, 0.9)

func chasers() -> int:
	var n: int = 1 if g.chase else 0
	for c in g.population.list:
		if c.state in ["chase", "howl", "pounce", "warn", "charge"]:
			n += 1
	return n

func update_alert(delta: float, speed: float) -> void:
	var n := night()
	if n and not was_night:
		hunters_tonight = 0
		hunter_timer = 25.0
	was_night = n
	if s.lit and n:
		alert = 1.0
		return
	var rise := 0.0
	if n:
		g.refresh_local()
		g.me.speed = speed if g.coop == null else g.me.speed
		for f in g.survivors:
			if not f.active():
				continue
			if f.light:
				rise += 0.006  # half what it was before the nights went dark: you need it now
			if f.speed > 5.5:
				rise += 0.015
	var now := chasers()
	if now > last_chasers:
		alert += 0.08
	last_chasers = now
	if rise > 0.0:
		alert += rise*delta
	else:
		alert = move_toward(alert, alert_floor(), delta*(0.004 if n else 0.02))
	alert = clampf(maxf(alert, alert_floor()), 0.0, 1.0)

func raise(amount: float) -> void:
	alert = clampf(alert+amount, 0.0, 1.0)

# A Hollow sent to find someone: spawned out on dry open ground, already investigating the spot.
func spawn_hunter(center: Vector3, near: float, far: float, goal: Vector3):
	var pop = g.population
	if not pop.enabled:
		return null
	for attempt in range(40):
		var a := rng.randf()*TAU
		var p := center+Vector3(cos(a), 0, sin(a))*rng.randf_range(near, far)
		p.y = g.ground_surface_height(p)
		if g.coast_depth(p) < 8.0 or g.swamp_weight(p) > 0.25 or p.y < -0.2 or s.indoor_at(p) > 0.0:
			continue
		var c = pop.add("Hollow", p, 1)
		c.state = "investigate"
		c.target = goal
		c.timer = 0.0
		hunters_total += 1
		return c
	return null

func update_hunters(delta: float) -> void:
	if not night() or s.lit or alert < 0.6:
		return
	hunter_timer -= delta
	var cap := 6 if s.weather.blood_moon else 4
	if hunter_timer <= 0.0 and hunters_tonight < cap and hunters_total < 24:
		hunter_timer = 45.0
		var crew: Array = g.survivors.filter(func(f) -> bool: return f.active())
		if crew.is_empty():
			return
		var f = crew[rng.randi() % crew.size()]
		if spawn_hunter(f.position, 70.0, 100.0, f.position) != null:
			hunters_tonight += 1
			g.tell(f, "Something is coming to look for you.", 3.0)

# ---- the lighthouse siege -----------------------------------------------------------------------

func door_outside() -> Vector3:
	return s.lighthouse-s.sea_dir*3.4

# Is the Lowlight close enough to beat on the door?
func at_the_door() -> bool:
	return not lowlight.is_empty() and lowlight.away <= 0.0 and flat_distance(lowlight.body.position, door_outside()) < 4.5 and s.door_closed and not s.door_broken

func update_siege(delta: float) -> void:
	if not (s.lit and night()):
		return
	siege_timer -= delta
	if siege_timer <= 0.0 and siege_spawned < SIEGE_WAVE_CAP and hunters_total < 24:
		siege_timer = 30.0
		for k in range(2):
			if spawn_hunter(s.lighthouse, 35.0, 60.0, door_outside()) != null:
				siege_spawned += 1
	var door := door_outside()
	siege_tick -= delta
	# Quiet (crouched, light off) inside, they only scratch at the door; noise makes them batter it.
	var noise := 1.0
	for f in g.survivors:
		if f.active() and flat_distance(f.position, s.lighthouse) < 30.0 and not (f.crouched and not f.light):
			noise = NOISE_MULT
	var batter := 0.0
	for c in g.population.list:
		if c.kind != "Hollow" or not g.population.night_out(c) or spent.has(c):
			continue
		var d := flat_distance(c.body.position, door)
		if siege_tick <= 0.0 and d < 150.0 and c.state in ["rest", "patrol", "listen", "search", "investigate"]:
			c.state = "investigate"
			c.target = door
		# A Hollow that has got no nearer for 12 s, whatever is in its way, pushes straight on: the siege always arrives.
		if c.state == "investigate" and c.target == door and d > 2.5:
			var track: Array = progress.get(c, [d, 0.0])
			track[1] = track[1]+delta if d > track[0]-0.05 else 0.0
			track[0] = minf(track[0], d)
			progress[c] = track
			if track[1] > 12.0:
				var dir := Vector3(door.x-c.body.position.x, 0, door.z-c.body.position.z).normalized()
				var next: Vector3 = c.body.position+dir*2.6*delta
				next.y = g.ground_surface_height(next)
				c.body.position = next
				c.heading = atan2(-dir.x, -dir.z)
				c.body.rotation.y = c.heading
				g.population.play(c, "walk")
		var hammering: bool = d < 2.8 and s.door_closed and not s.door_broken
		if c.state == "batter" and not hammering:
			c.state = "investigate"
			c.target = door
		if hammering:
			batter += HOLLOW_BATTER*noise
			c.timer = 0.0
			if c.state in ["investigate", "search"]:
				c.state = "batter"
				c.target = s.lighthouse
			bouts[c] = float(bouts.get(c, 0.0))+delta
			if bouts[c] > HOLLOW_BOUT:  # it gives up and wanders off for good
				spent[c] = true
				g.population.end_chase(c, "patrol")
				c.home = s.ground(door-s.sea_dir*rng.randf_range(90.0, 140.0)+Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40)))
	if siege_tick <= 0.0:
		siege_tick = 1.0
	if at_the_door():
		batter += LOWLIGHT_BATTER*noise
		lowlight.bout += delta
		if lowlight.bout > LOWLIGHT_BOUT:  # it stalks off for a while, then comes back
			lowlight.bout = 0.0
			lowlight.away = 35.0
			lowlight.target = s.ground(door-s.sea_dir*80.0)
	if batter > 0.0:
		knock_warn -= delta
		if knock_warn <= 0.0:
			knock_warn = 12.0
			g.say_all("Something is at the door." if noise == 1.0 else "They can hear you. Something is battering the door!", 3.0)
		s.door_hp -= batter*delta
		if s.inside_lighthouse(g.player.position):
			g.shake = maxf(g.shake, 0.12 if noise == 1.0 else 0.3)
		if s.door_hp <= 0.0:
			s.break_door()

# ---- flares -------------------------------------------------------------------------------------

func use_flare() -> void:
	if s.flares <= 0:
		g.show_message("No flares left.", 2.0)
		return
	s.flares -= 1
	var p: Vector3 = g.player.position
	g.arms.play("raise")
	g.hint("flare", "The flare drives back everything near you for a few seconds. Use them to run.", true)
	if g.coop != null:
		g.coop.request("flare", [p])
		g.coop.send_inventory()
		return
	flare_light(p)
	flare_effect(p)

func flare_light(p: Vector3) -> void:
	g.sound.spot("actions/flare", p+Vector3.UP, 2.0)
	var light := OmniLight3D.new()
	g.add_child(light)
	light.position = p+Vector3.UP*6.0
	light.light_color = Color("ff5a3c")
	light.light_energy = FLARE_LIGHT
	light.omni_range = 30.0
	flares_live.append([light, 8.0])

# Host: everything near the flare backs off.
func flare_effect(p: Vector3) -> void:
	raise(0.12)
	var pop = g.population
	for c in pop.list:
		if c.body.position.distance_to(p) < 22.0 and c.state != "rest":
			var away: Vector3 = (c.body.position-p)*Vector3(1, 0, 1)
			pop.reel(c, away.normalized(), 25.0/(1.0+float(c.lessons.get("flare", 0))))   # used to flares, it backs off less
			if c.body.position.distance_to(p) < 10.0:
				pop.scar(c, "flare")
			else:
				pop.learn(c, "flare")
	if g.creature.visible and g.creature.position.distance_to(p) < 22.0:
		g.chase = false
		g.detection = 0.0
		g.target = g.creature.position+((g.creature.position-p)*Vector3(1, 0, 1)).normalized()*25.0
		g.investigate = 6.0
		g.creature_reels()
	for sl in s.sleepers:
		if sl.state in ["wake", "chase"] and sl.body.position.distance_to(p) < 22.0:
			sl.state = "return"
			sl.anim.play("walk", 0.3)
	for st in stalkers:
		if st.body.position.distance_to(p) < 22.0:
			st.state = "lurk"
			st.cooldown = 12.0
	if not gliders.is_empty():
		glider_scared = 40.0
	if not lowlight.is_empty() and lowlight.body.position.distance_to(p) < 30.0:
		lowlight.stun = 7.0
		lowlight.dazzled = true

# ---- Mire Stalkers ------------------------------------------------------------------------------

func water_at(p: Vector3) -> bool:
	return g.swamp_weight(p) > 0.55 or g.freshwater_distance(p) < -0.5

func surface_at(p: Vector3) -> float:
	var level: float = s.water_level_at(p)
	if level > -INF and g.swamp_weight(p) > 0.3:
		return level
	return g.water.surface_at(p)  # world v7: the generator's rivers

var found_fords: Array = []
func fords() -> Array:
	if found_fords.is_empty():   # (the rivers stay where they are, and the stalkers ask all the time)
		found_fords = g.river_points([0.52])  # world v7: one crossing on each of the two biggest rivers
	return found_fords

func near_ford(p: Vector3) -> bool:
	for f in fords():
		if flat_distance(p, f) < 14.0:
			return true
	return false

func build_stalkers() -> void:
	var homes: Array = []
	for i in range(g.swamps.size()):
		homes.append(g.swamps[i])
	homes.append_array(g.river_points([0.3, 0.75], 3))  # world v7: along the biggest rivers
	for home in homes:
		var p := Vector3(home.x, 0, home.z)
		if not water_at(p) or near_ford(p):
			continue
		stalkers.append(make_stalker(p))

func make_stalker(home: Vector3) -> Dictionary:
	var made := animated("MireStalker")
	var body: Node3D = made[0]
	body.position = Vector3(home.x, surface_at(home)-0.1, home.z)
	body.scale = Vector3.ONE*1.15
	var st := {"body": body, "anim": made[1], "home": home, "state": "sleep", "timer": 0.0, "heading": rng.randf()*TAU, "cooldown": 0.0}
	act(st, "swim")
	st.anim.seek(rng.randf()*2.8)  # so that no two of them move together
	appear(st, false)
	return st

# A creature's model and its movements, with its eyes shining.
func animated(kind: String) -> Array:
	var body: Node3D = load("res://creatures/%s.scn" % kind).instantiate()
	g.add_child(body)
	(body.get_node("Skeleton/Body").material_override as ShaderMaterial).set_shader_parameter("glow", 1.0)
	var anim := AnimationPlayer.new()
	body.add_child(anim)
	anim.add_animation_library("", load("res://creatures/%s_anims.res" % kind))
	g.voices.give(kind, body, anim)
	return [body, anim]

func act(who: Dictionary, clip: String) -> void:
	if who.get("clip") != clip:
		who.clip = clip
		who.anim.play(clip, 0.25)

func appear(who: Dictionary, there: bool) -> void:
	who.body.visible = there
	who.anim.active = there

func player_in_water(f = null) -> bool:
	if f == null:
		f = g.me
	var p: Vector3 = f.position
	if p.y > surface_at(p)+0.15:
		return false  # on boards or a bank above the water
	return f.wading or g.freshwater_distance(p) < -0.3

func steer_stalker(st: Dictionary, goal: Vector3, speed: float, delta: float) -> void:
	var body: Node3D = st.body
	var dir := Vector3(goal.x-body.position.x, 0, goal.z-body.position.z)
	var dist := dir.length()
	if dist < 0.1:
		return
	dir /= dist
	for degrees in [0.0, 30.0, -30.0, 60.0, -60.0]:
		var step: Vector3 = dir.rotated(Vector3.UP, deg_to_rad(degrees))*minf(speed*delta, dist)
		var next: Vector3 = body.position+step
		if water_at(next) and not near_ford(next):
			body.position = Vector3(next.x, surface_at(next)-0.1, next.z)
			st.heading = rotate_toward(st.heading, atan2(-step.x, -step.z), 5.0*delta)
			body.rotation.y = st.heading
			return

func update_stalkers(delta: float) -> void:
	g.refresh_local()
	var any_stalking := false
	var warn_who = null
	var wet := {}  # speed pass: each survivor in the water or not, asked once a step (the same for every stalker)
	for st in stalkers:
		var body: Node3D = st.body
		st.cooldown = maxf(st.cooldown-delta, 0.0)
		var f = g.nearest_survivor(body.position, st.get("focus") if st.state in ["stalk", "lunge"] else null)
		if f == null:
			f = g.me
		st.focus = f
		var p: Vector3 = f.position
		var d := flat_distance(body.position, p)
		if not night():
			if st.state != "sleep":
				st.state = "sleep"
				appear(st, false)
			continue
		appear(st, d <= 260.0)
		if d > 260.0:
			continue
		if st.anim.current_animation == "kill":  # it has someone (co-op: the others play on)
			continue
		if not wet.has(f):
			wet[f] = player_in_water(f)
		var in_water: bool = wet[f] and f.active()
		act(st, {"stalk": "stalk", "lunge": "lunge"}.get(st.state, "swim"))
		st.timer += delta
		match st.state:
			"sleep", "lurk":
				st.state = "lurk"
				var goal: Vector3 = st.home+Vector3(cos(st.timer*0.15), 0, sin(st.timer*0.15))*6.0
				steer_stalker(st, goal, 0.8, delta)
				if in_water and d < 28.0 and st.cooldown <= 0.0 and not f.invisible:
					st.state = "stalk"
					st.timer = 0.0
			"stalk":
				any_stalking = true
				warn_who = f
				steer_stalker(st, p, STALKER_SPEED, delta)
				if not in_water or f.invisible:
					if st.timer > 3.0 or f.invisible:
						st.state = "lurk"
						st.cooldown = 6.0
				else:
					st.timer = 0.0
				if d < 2.4 and in_water:
					st.state = "lunge"
					st.timer = 0.0
			"lunge":
				any_stalking = true
				body.position.y = surface_at(body.position)+minf(st.timer, 0.9)*0.5
				if st.timer > 0.9:
					if d < 2.9 and player_in_water(f) and not f.invisible:
						g.catch_survivor(f, body, st.anim, "Mire Stalker")
						var close: Vector3 = p+(body.position-p)*Vector3(1, 0, 1)*minf(1.2/maxf(d, 0.1), 1.0)
						g.create_tween().tween_property(body, "position", Vector3(close.x, body.position.y, close.z), 0.4)
						if g.coop == null:
							return
					st.state = "lurk"
					st.cooldown = 8.0
	if any_stalking and not stalker_warned:
		stalker_warned = true
		g.tell(warn_who, "Something is moving in the water towards you. GET OUT.", 3.0)
	elif not any_stalking:
		stalker_warned = false

func stalking() -> bool:
	return stalkers.any(func(st: Dictionary) -> bool: return st.state in ["stalk", "lunge"] and near_you(st, 45.0))

# In co-op it may be a teammate's trouble, on the other side of the island.
func near_you(creature: Dictionary, reach: float) -> bool:
	return creature.body.global_position.distance_to(g.player.global_position) < reach

# ---- Canopy Gliders -----------------------------------------------------------------------------

func make_glider(at: Vector3) -> Dictionary:
	var made := animated("CanopyGlider")
	var gl := {"body": made[0], "anim": made[1], "angle": rng.randf()*TAU, "radius": rng.randf_range(4.5, 7.5),
		"height": rng.randf_range(2.5, 5.0), "state": "circle", "timer": 0.0}
	gl.body.position = at
	act(gl, "circle")
	gl.anim.seek(rng.randf()*2.4)
	return gl

var glider_target = null           # the survivor the gliders circle

func up_a_jungle_tree(f = null) -> bool:
	if f == null:
		return g.perch != null and g.canopy_cover(g.player.position) > 0.3
	return f.perch != null and f.canopy > 0.3 and f.active()

func update_gliders(delta: float) -> void:
	glider_cooldown = maxf(glider_cooldown-delta, 0.0)
	glider_scared = maxf(glider_scared-delta, 0.0)
	g.refresh_local()
	if glider_target == null or not up_a_jungle_tree(glider_target):
		glider_target = null
		for f in g.survivors:
			if up_a_jungle_tree(f) and not f.invisible:
				glider_target = f
				break
	var f = glider_target if glider_target != null else g.me
	var p: Vector3 = f.eye
	var wanted: bool = night() and glider_target != null and glider_scared <= 0.0
	if gliders.is_empty():
		if wanted and glider_cooldown <= 0.0:
			for k in range(rng.randi_range(2, 3)):
				var a := rng.randf()*TAU
				gliders.append(make_glider(p+Vector3(cos(a)*14.0, 9.0, sin(a)*14.0)))
			glider_timer = 5.0
			g.tell(f, "Wings in the canopy above you.", 3.0)
		return
	var leaving: bool = not night() or glider_scared > 0.0 or glider_target == null or f.canopy < 0.15 or f.invisible
	glider_timer -= delta
	var swooper := -1
	if glider_timer <= 0.0 and not leaving and f.perch != null:
		glider_timer = rng.randf_range(6.0, 9.0)
		swooper = rng.randi()%gliders.size()
	for i in range(gliders.size()-1, -1, -1):
		var gl: Dictionary = gliders[i]
		var root: Node3D = gl.body
		var before := root.position
		gl.timer += delta
		if leaving:
			act(gl, "leave")
			root.position += Vector3.UP*6.0*delta
			if gl.timer > 6.0:
				root.queue_free()
				gliders.remove_at(i)
			continue
		if i == swooper:
			gl.state = "swoop"
			gl.timer = 0.0
		match gl.state:
			"circle":
				gl.angle += delta*0.9
				var goal: Vector3 = p+Vector3(cos(gl.angle)*gl.radius, gl.height, sin(gl.angle)*gl.radius)
				root.position = root.position.move_toward(goal, delta*7.0)
			"swoop":
				root.position = root.position.move_toward(p, delta*14.0)
				if root.position.distance_to(p) < 0.9:
					g.affect(f, "glider", 0.0)
					gl.state = "circle"
					gl.timer = 0.0
				elif gl.timer > 3.0:
					gl.state = "circle"
		act(gl, gl.state)
		# It looks where it flies, so while it circles you are always on its right, where its head is turned.
		var way: Vector3 = (root.position-before)*Vector3(1, 0, 1)
		if way.length() > 0.2*delta:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(-way.x, -way.z), minf(delta*8.0, 1.0))
	if leaving and gliders.is_empty():
		glider_cooldown = 30.0

func glider_hit() -> void:
	if g.perch != null:
		var holding: bool = g.crouched and (g.near_trunk() or (g.perch_leafy() and not g.light.visible))
		if holding:
			holds += 1
			g.show_message("Claws rake the bark beside you. You hold on.", 2.0)
			g.shake = 0.3
			return
		knockdowns += 1
		var out: Vector3 = g.away_from_trunk()
		g.perch = null
		g.climb_path.clear()
		g.placing_screen = false
		g.player.position += out*1.3+Vector3.UP*0.2
		g.player.velocity = Vector3.ZERO
		g.shake = 0.5
		g.show_message("A glider slams into you. You fall!", 2.5)
	else:
		g.stamina = maxf(g.stamina-25.0, 0.0)
		g.show_message("Claws rake your shoulder.", 2.0)

# ---- the Lowlight -------------------------------------------------------------------------------

# How far you can walk from `center` in one direction before the water is up to your knees. The lighthouse usually
# has a small island of its own, so on the night of the lamp the drowned keeper starts at its shore, as if he
# had walked up out of the sea.
func dry_reach(center: Vector3, way: Vector3) -> float:
	var far := 0.0
	while far < 140.0 and g.water.depth_at(center+way*(far+2.0)) < 0.5:
		far += 2.0
	return far

func spawn_lowlight(center: Vector3) -> void:
	for attempt in range(60):
		var a := rng.randf()*TAU
		var way := Vector3(cos(a), 0, sin(a))
		# Farther out after each refusal: there can be only sea and shore within 140 m.
		var far := rng.randf_range(110.0, 140.0)+attempt*5.0
		if s.lit:
			far = minf(far, dry_reach(center, way))
			if far < 50.0:
				continue
		var p := center+way*far
		p.y = g.ground_surface_height(p)
		if not s.lit and (g.coast_depth(p) < 10.0 or g.swamp_weight(p) > 0.3 or p.y < -0.2):
			continue
		var body: Node3D = preload("res://creatures/Lowlight.scn").instantiate()
		g.add_child(body)
		body.position = p
		body.scale = Vector3.ONE*3.2
		var anim := AnimationPlayer.new()
		body.add_child(anim)
		anim.add_animation_library("", preload("res://creatures/Lowlight_anims.res"))
		g.voices.give("Lowlight", body, anim)
		anim.play("walk")
		anim.speed_scale = 0.5
		lowlight = {"body": body, "anim": anim, "target": center, "state": "hunt", "timer": 0.0, "stun": 0.0,
			"howl": 6.0, "foot": "", "heading": 0.0, "bout": 0.0, "away": 0.0, "dazzled": false}
		lowlight_day = s.day
		g.say_all("The ground shudders. Something enormous has woken.", 4.0)
		return

# What you notice of him nearby: his breathing, and the thud and shake each time a foot lands.
# Every player's game does this for itself, around its own player.
func lowlight_presence() -> void:
	var body: Node3D = lowlight.body
	var breath: AudioStreamPlayer3D = body.get_node("Skeleton/Chest/Breath")
	if not breath.playing:
		breath.play()
	if lowlight.anim.current_animation != "walk":
		return
	# In the 0.95 s walk clip, his right foot lands at 0.31 s and his left half a clip later.
	var foot := "StepRight" if wrapf(lowlight.anim.current_animation_position-0.31, 0.0, 0.95) < 0.475 else "StepLeft"
	if foot == lowlight.foot:
		return
	lowlight.foot = foot
	body.get_node(foot).play()
	var d := flat_distance(body.position, g.player.position)
	if d < 45.0:
		g.shake = maxf(g.shake, 0.35*(1.0-d/45.0))

func update_lowlight(delta: float) -> void:
	g.refresh_local()
	if lowlight.is_empty():
		if night() and lowlight_day != s.day and (alert >= 0.95 or s.lit):
			var near = g.nearest_survivor(s.lighthouse)
			spawn_lowlight(s.lighthouse if s.lit or near == null else near.position)
		return
	var body: Node3D = lowlight.body
	if not night():
		body.queue_free()
		lowlight = {}
		g.say_all("With the light, the enormous thing is gone.", 3.0)
		return
	var f = g.nearest_survivor(body.position)
	if f == null:
		f = g.me
	var p: Vector3 = f.position
	var d := flat_distance(body.position, p)
	lowlight.timer += delta
	lowlight.howl -= delta
	if lowlight.howl <= 0.0:
		lowlight.howl = 30.0
		g.creature_howl(body.position, true)
	if lowlight.stun > 0.0:
		lowlight.stun -= delta
		if lowlight.anim.current_animation != "kill":
			lowlight.anim.speed_scale = 0.5
			lowlight.anim.play("recoil" if lowlight.dazzled else "scan", 0.3)
		return
	var hidden: bool = (f.crouched and not f.light and (f.foliage or f.leafy)) or f.invisible or g.smoke.inside(f.position)
	var moving: bool = f.speed > 0.6
	lowlight.away = maxf(lowlight.away-delta, 0.0)
	if s.lit and s.inside_lighthouse(p) and s.door_closed and not s.door_broken:
		if lowlight.away <= 0.0:
			lowlight.target = door_outside()
	elif not hidden and d < 170.0 and (f.light or moving or d < 25.0):
		lowlight.target = p
	var goal: Vector3 = lowlight.target
	var dir := Vector3(goal.x-body.position.x, 0, goal.z-body.position.z)
	if dir.length() > 1.5:
		dir = dir.normalized()
		var chest := body.position+Vector3.UP*2.5
		var clip := "scan"  # if every way is blocked he stands and looks around
		for degrees in [0.0, 35.0, -35.0, 70.0, -70.0]:
			var steer := dir.rotated(Vector3.UP, deg_to_rad(degrees))
			if not g.blocked(chest, chest+steer*2.0):
				var next: Vector3 = body.position+steer*LOWLIGHT_SPEED*delta
				if g.water.too_deep(next):
					continue  # deep water is a refuge, even from the Lowlight
				next.y = g.ground_surface_height(next)
				body.position = next
				lowlight.heading = rotate_toward(lowlight.heading, atan2(-steer.x, -steer.z), 2.0*delta)
				body.rotation.y = lowlight.heading
				clip = "walk"
				break
		if lowlight.anim.current_animation != clip:
			lowlight.anim.play(clip, 0.4)
			lowlight.anim.speed_scale = 0.5   # after a catch it would still be at full speed
	else:
		var hammering: bool = at_the_door()
		lowlight.anim.play("break_door" if hammering else "scan", 0.4)
		if hammering:
			lowlight.heading = rotate_toward(lowlight.heading, atan2(-s.sea_dir.x, -s.sea_dir.z), 2.0*delta)
			body.rotation.y = lowlight.heading
		if lowlight.timer > 8.0:
			lowlight.timer = 0.0
			lowlight.target = p if d < 80.0 else body.position+Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-60, 60))
	if d < 3.4 and not f.invisible and f.active() and not g.blocked(body.position+Vector3.UP*4.0, f.eye):
		lowlight.anim.speed_scale = 1.0
		g.catch_survivor(f, body, lowlight.anim, "Lowlight")
		if g.coop != null:
			lowlight.stun = 6.0
			lowlight.dazzled = false
			lowlight.target = body.position+(body.position-p).normalized()*30.0

# ---- per step and HUD ---------------------------------------------------------------------------

func step(delta: float, speed: float) -> void:
	update_alert(delta, speed)
	update_hunters(delta)
	update_siege(delta)
	update_stalkers(delta)
	update_gliders(delta)
	update_lowlight(delta)
	local_step(delta)

# Every game: the Lowlight's sounds, and flare lights burning down (a co-op client runs only this; the host runs the rest).
func local_step(delta: float) -> void:
	if not lowlight.is_empty():
		lowlight_presence()
	for i in range(flares_live.size()-1, -1, -1):
		flares_live[i][1] -= delta
		var light: OmniLight3D = flares_live[i][0]
		light.light_energy = FLARE_LIGHT*clampf(flares_live[i][1]/3.0, 0.0, 1.0)
		if flares_live[i][1] <= 0.0:
			light.queue_free()
			flares_live.remove_at(i)

func warnings() -> Array:
	var out: Array = []
	if stalking():
		out.append("Something is in the water with you")
	if gliders.any(near_you.bind(30.0)):
		out.append("Gliders are circling. Crouch at the trunk to hold on")
	return out
