extends Node
# Night population of Hollows, Veilcaps and Thornbacks for island.gd (v3).
# The crash-site Hollow stays in island.gd (update_creature, with full tree climbing); this node runs
# every other creature. Rules from the creature design:
#   Hollow    open ground; sees MOVEMENT in a gaze cone (still players are invisible past 3 m); light
#             draws it from far; very fast in the open, snagged under canopy; howl calls nearby creatures.
#   Veilcap   wet forest; dormant by day; feels footsteps through the ground (not on wood or in water);
#             spore burst marks you, root snare slows you; flashlight makes it flinch; slow.
#   Thornback guards a territory; sleeps by day; sees in a wide cone; warns, then charges in a line and is
#             stunned by trunks and rock; won't enter water; rams trees and shakes you off below 10 m.
# Fairness: at most two creatures chase at once, howls don't chain, a calm-down period follows a chase.
# Cost: only creatures within ACTIVE_RANGE think every frame; NEAR ones tick at 5 Hz; FAR ones sleep.

const SCENES := {"Hollow": preload("res://creatures/Hollow.scn"), "Veilcap": preload("res://creatures/Veilcap.scn"),
	"Thornback": preload("res://creatures/Thornback.scn")}
const LIBRARIES := {"Hollow": preload("res://creatures/Hollow_anims.res"), "Veilcap": preload("res://creatures/Veilcap_anims.res"),
	"Thornback": preload("res://creatures/Thornback_anims.res")}
const RECOIL := {"Hollow": "recoil", "Veilcap": "flinch", "Thornback": "stun"}  # what each does when shoved or burnt
const ACTIVE_RANGE := 80.0
const NEAR_RANGE := 250.0
const MAX_CHASERS := 2
const TERRITORY := 22.0

class Creature:
	var kind := ""
	var body: Node3D
	var anim: AnimationPlayer
	var home := Vector3.ZERO
	var night := 1            # first night it is out (Hollows join in waves)
	var state := "rest"
	var timer := 0.0
	var cooldown := 0.0
	var detection := 0.0
	var target := Vector3.ZERO
	var heading := 0.0
	var patrol := 0.0
	var tier := 2             # 0 active, 1 near, 2 far
	var tick := 0.0
	var clip := ""
	var flag := false         # one-shot effect inside a timed action (spores, snare, ram impact)
	var focus                 # the survivor it is dealing with (island.gd nearest_survivor)
	var personality := "wary" # bold: sees farther, gives up sooner; wary: sees less, searches longer; patient: searches longest
	var lessons := {}         # what it learned this run: "foliage" (checks cover up close), "decoy", "flare", "shove"
	var scars := 0            # marks from shoves and flares, so a returning creature can be recognised
	var lost_in_cover := false
	var ignoring := false     # ignoring the current decoy (it has learned them)
	var away := Vector3.ZERO  # reeling: which way,
	var thrown := 0.0         # and how many metres it still has to go
	var side := 1.0           # walking round something: which way it turned,
	var skirting := 0.0       # and for how many seconds it keeps to that

var game
var list: Array[Creature] = []
var rng := RandomNumberGenerator.new()
var last_player := Vector3.ZERO
var player_speed := 0.0
var calm := 0.0                # after a chase, creatures notice you more slowly
var tier_clock := 0.0
var siege_warned := false
# Set LOWLIGHT_SOLO_CREATURE=1 to run only the crash-site Hollow, for the older v2 checks that
# stage one creature and one player and must not be interrupted by the rest of the island.
var enabled := OS.get_environment("LOWLIGHT_SOLO_CREATURE") != "1"

func setup(island) -> void:
	game = island
	if not enabled:
		print("creature population: off (LOWLIGHT_SOLO_CREATURE=1)")
		return
	rng.seed = int(game.world_seed) * 7919 + 17
	var avoid: Array[Vector3] = [Vector3.ZERO, game.field, game.tree, game.cave, game.radio, game.dock]
	spawn_thornbacks(avoid)
	spawn_hollows(avoid)
	spawn_veilcaps(avoid)
	last_player = game.player.position
	print("creature population: %d Hollows, %d Veilcaps, %d Thornbacks" % [count("Hollow"), count("Veilcap"), count("Thornback")])

func count(kind: String) -> int:
	return list.filter(func(c: Creature) -> bool: return c.kind == kind).size()

# ---- spawning -----------------------------------------------------------------------------------

func land_point(u: float, v: float) -> Vector3:
	var p: Vector3 = game.axis * u + game.side * v
	p.y = game.ground_surface_height(p)
	return p

func clear_of(p: Vector3, avoid: Array[Vector3], radius: float) -> bool:
	return avoid.all(func(a: Vector3) -> bool: return Vector2(a.x - p.x, a.z - p.z).length() > radius)

func on_dry_land(p: Vector3, margin: float) -> bool:
	return game.coast_depth(p) > margin and game.swamp_weight(p) < 0.25 and p.y > -0.2

const PERSONALITIES := ["bold", "wary", "patient"]

func sight_scale(c: Creature) -> float:
	return {"bold": 1.15, "wary": 0.9, "patient": 1.0}.get(c.personality, 1.0)

func search_scale(c: Creature) -> float:
	return {"bold": 0.7, "wary": 1.3, "patient": 1.8}.get(c.personality, 1.0)

# Hidden from this creature: cover only works past the distance at which it has learned to check it.
func hidden_from(c: Creature) -> bool:
	if not player_hidden():
		return false
	return c.body.position.distance_to(game.focus.position) > 3.0 + 3.0 * float(c.lessons.get("foliage", 0))

func learn(c: Creature, lesson: String) -> void:
	c.lessons[lesson] = mini(int(c.lessons.get(lesson, 0)) + 1, 3)

# A mark on the creature's hide (shove or flare burn); every game in a co-op run draws the same scars.
func scar(c: Creature, how: String) -> void:
	learn(c, how)
	if c.scars >= 3:
		return
	if game.coop != null and game.coop.is_host:
		game.coop.world_event("scar", [list.find(c)])
	else:
		add_scar(c)

func add_scar(c: Creature) -> void:
	c.scars += 1
	(c.body.get_node("Skeleton/Body") as MeshInstance3D).set_instance_shader_parameter("scars", float(c.scars))

# For the run report: what each creature learned.
func memory_report() -> Array:
	var out: Array = []
	for c in list:
		if not c.lessons.is_empty() or c.scars > 0:
			out.append({"kind": c.kind, "personality": c.personality, "lessons": c.lessons, "scars": c.scars})
	return out

func add(kind: String, at: Vector3, night: int) -> Creature:
	var c := Creature.new()
	c.kind = kind
	c.home = at
	c.night = night
	c.body = SCENES[kind].instantiate()
	c.body.position = at
	c.heading = rng.randf() * TAU
	c.body.rotation.y = c.heading
	c.patrol = rng.randf() * TAU
	game.add_child(c.body)
	c.anim = AnimationPlayer.new()
	c.body.add_child(c.anim)
	c.anim.add_animation_library("", LIBRARIES[kind])
	game.voices.give(kind, c.body, c.anim)
	if kind == "Hollow":
		game.wardrobe.dress_from(c.body, at)
	c.body.hide()
	list.append(c)
	c.personality = PERSONALITIES[absi(hash(Vector2i(list.size(), int(game.world_seed) % 100000))) % PERSONALITIES.size()]
	return c

func spawn_thornbacks(avoid: Array[Vector3]) -> void:
	var sites: Array[Vector3] = []
	for ridge in game.ridges:
		sites.append(Vector3(ridge.x, 0, ridge.z) + game.side * 24.0)
	sites.append(game.lake_outlet + game.outlet_direction * 30.0)
	if game.fall_height > 0.0:
		sites.append(game.swamps[1] + game.axis * (game.basin_sizes[1].x + 10.0))
	for patch in game.jungles:
		if patch.w > 28.0:
			sites.append(Vector3(patch.x, 0, patch.z))
	for i in range(120):
		sites.append(land_point(rng.randf_range(-150, 1020), rng.randf_range(-520, 520)))
	var wanted := rng.randi_range(4, 6)
	var homes: Array[Vector3] = []
	# Landmark sites first, then open search; relax the spacing if an island is cramped (at least 3).
	for spacing in [90.0, 65.0]:
		for site in sites:
			if homes.size() >= (wanted if spacing > 80.0 else 3):
				break
			var p := land_point(site.dot(game.axis), site.dot(game.side))
			if not on_dry_land(p, 10.0) or not clear_of(p, avoid, 48.0) or not clear_of(p, homes, spacing) or game.ground_grade(p) > 0.45:
				continue
			homes.append(p)
			add("Thornback", p, 1)

func territories() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c in list:
		if c.kind == "Thornback":
			out.append(c.home)
	return out

func spawn_hollows(avoid: Array[Vector3]) -> void:
	var guarded := territories()
	var homes: Array[Vector3] = []
	for attempt in range(1500):
		if homes.size() >= 8:
			break
		var p := land_point(rng.randf_range(-200, 1040), rng.randf_range(-560, 560))
		if not on_dry_land(p, 14.0) or game.canopy_cover(p) > 0.05 or not game.tree_clearance(p, 7.0) or game.ground_grade(p) > 0.35:
			continue
		# First-night Hollows keep their loops off the start and the objectives; later ones roam closer.
		var night := 1 if homes.size() < 5 else 2
		if not clear_of(p, avoid, 70.0 if night == 1 else 40.0) or not clear_of(p, homes, 95.0) or not clear_of(p, guarded, TERRITORY * 1.8):
			continue
		homes.append(p)
		add("Hollow", p, night)

func spawn_veilcaps(avoid: Array[Vector3]) -> void:
	var centres: Array[Vector3] = []
	for patch in game.jungles:
		centres.append(game.jungle_point(patch))
	for i in range(game.swamps.size()):
		var a := rng.randf() * TAU
		var marsh: Vector3 = game.swamps[i]
		centres.append(marsh + Vector3(cos(a) * game.basin_sizes[i].x, 0, sin(a) * game.basin_sizes[i].y) * 1.35)
	for i in range(20):
		var p := land_point(rng.randf_range(150, 1000), rng.randf_range(-450, 450))
		if game.canopy_cover(p) > 0.4 or game.terrain_noise.get_noise_2d(p.x * 0.41, p.z * 0.41) > 0.2:
			centres.append(p)
	for i in range(centres.size() - 1, 0, -1):   # seeded shuffle: every co-op game must place the same Veilcaps
		var j := rng.randi_range(0, i)
		var swap = centres[i]
		centres[i] = centres[j]
		centres[j] = swap
	var placed: Array[Vector3] = []
	for centre in centres:
		if placed.size() >= 16:
			break
		var base := land_point(centre.dot(game.axis), centre.dot(game.side))
		if not clear_of(base, avoid, 32.0) or not clear_of(base, placed, 40.0) or game.coast_depth(base) < 8.0:
			continue
		for k in range(rng.randi_range(2, 4)):
			var p: Vector3 = base + Vector3(rng.randf_range(-7, 7), 0, rng.randf_range(-7, 7))
			p.y = game.ground_surface_height(p)
			if game.swamp_weight(p) > 0.45 or p.y < -0.25 or not game.tree_clearance(p, 1.2):
				continue
			placed.append(p)
			add("Veilcap", p, 1)

# ---- per-frame update ----------------------------------------------------------------------------

func set_glow(darkness: float) -> void:
	for kind in SCENES:
		for c in list:
			if c.kind == kind:
				var mat := (c.body.get_node("Skeleton/Body") as MeshInstance3D).material_override as ShaderMaterial
				mat.set_shader_parameter("glow", darkness)
				break

# Is it up and about? It goes by what you see, because that is all a joining player's game is told (net/coop.gd).
func up(c: Creature) -> bool:
	return c.body.visible and c.clip not in ["sleep", "dormant"]

func night_out(c: Creature) -> bool:
	return game.night_active() and (c.night == 1 or game.second_night())

func update(delta: float) -> void:
	game.refresh_local()
	game.focus = game.me
	if not enabled:
		return
	var p: Vector3 = game.player.position
	game.me.speed = Vector2(p.x - last_player.x, p.z - last_player.z).length() / maxf(delta, 1e-4)
	last_player = p
	calm = maxf(calm - delta, 0.0)
	tier_clock -= delta
	if tier_clock <= 0.0:
		tier_clock = 0.5
		for c in list:
			var near = game.nearest_survivor(c.body.position)
			var d: float = c.body.position.distance_to(near.position if near != null else p)
			c.tier = 0 if d < ACTIVE_RANGE else (1 if d < NEAR_RANGE else 2)
			var shown := c.tier < 2 and (night_out(c) or c.kind != "Hollow")
			c.body.visible = shown
			if not shown and c.anim.is_playing():
				c.anim.pause()
	var chasers: int = 1 if game.chase else 0
	for c in list:
		if c.state in ["chase", "warn", "charge"]:
			chasers += 1
	for c in list:
		if c.tier == 2:
			continue
		var step := delta
		if c.tier == 1:
			c.tick += delta
			if c.tick < 0.2:
				continue
			step = c.tick
		c.tick = 0.0
		# Each creature deals with the nearest survivor, and keeps after the one it is already hunting.
		var f = game.nearest_survivor(c.body.position, c.focus if c.state in ["chase", "warn", "charge", "pounce", "siege", "howl"] else null)
		if f == null:
			continue
		c.focus = f
		game.focus = f
		player_speed = f.speed
		if c.state in ["recoil", "kill"]:
			update_busy(c, step)
			continue
		match c.kind:
			"Hollow": update_hollow(c, step, chasers)
			"Veilcap": update_veilcap(c, step, chasers)
			"Thornback": update_thornback(c, step, chasers)

func play(c: Creature, clip: String, blend := 0.25, speed := 1.0) -> void:
	c.anim.speed_scale = speed
	if c.clip != clip or not c.anim.is_playing():
		c.clip = clip
		c.anim.play(clip, blend)

func face(c: Creature, to: Vector3, rate: float, delta: float) -> void:
	var dir := Vector2(to.x - c.body.position.x, to.z - c.body.position.z)
	if dir.length() < 0.05:
		return
	var want := atan2(-dir.x, -dir.y)
	c.heading = rotate_toward(c.heading, want, rate * delta)
	c.body.rotation.y = c.heading

func forward(c: Creature) -> Vector3:
	return Vector3(-sin(c.heading), 0, -cos(c.heading))

# Walk toward goal; steers round trunks and rocks when close to the player, glides cheaply when far.
func move(c: Creature, goal: Vector3, speed: float, delta: float, avoid_water := false) -> bool:
	var pos := c.body.position
	var dir := Vector3(goal.x - pos.x, 0, goal.z - pos.z)
	var dist := dir.length()
	if dist < 0.15:
		return false
	var unit := dir / dist
	var step := minf(speed * delta, dist)
	var chosen := unit
	if c.tier == 0:
		c.skirting = maxf(c.skirting - delta, 0.0)
		chosen = way_round(c, unit)
		if chosen == Vector3.ZERO:
			return false
	var next := pos + chosen * step
	next.y = game.ground_surface_height(next)
	if avoid_water and (game.swamp_weight(next) > 0.35 or next.y < -0.3):
		return false
	if game.coast_depth(next) < 3.0 or game.water.too_deep(next):  # deep water is a refuge from land creatures
		return false
	c.body.position = next
	face(c, next + chosen, 6.0, delta)
	return true

# The way past whatever is in front of it, or ZERO if there is none. For a while it keeps to the side it chose first:
# changing its mind at every step, it would dither in front of a wide trunk until it gave up.
func way_round(c: Creature, unit: Vector3) -> Vector3:
	var chest := c.body.position + Vector3.UP
	for degrees in [0.0, 30.0, 60.0, 90.0, 120.0]:
		for side in ([c.side] if c.skirting > 0.0 else [c.side, -c.side]):
			var steer := unit.rotated(Vector3.UP, deg_to_rad(degrees * side))
			if not game.blocked(chest, chest + steer * 0.8):
				if degrees > 0.0:
					c.side = side
					c.skirting = 1.5
				return steer
	c.side = -c.side   # a dead end: try the other way round
	c.skirting = 0.0
	return Vector3.ZERO

# Shared senses ----------------------------------------------------------------------------------

func player_hidden() -> bool:
	var f = game.focus
	return f.crouched and not f.light and (f.foliage or f.leafy)

func line_of_sight(c: Creature, eye: float) -> bool:
	return not game.unseen(c.body.position + Vector3.UP * eye, game.focus.eye)

func in_cone(c: Creature, half_angle_deg: float) -> bool:
	var to: Vector3 = game.focus.position - c.body.position
	to.y = 0.0
	if to.length() < 0.5:
		return true
	return forward(c).dot(to.normalized()) > cos(deg_to_rad(half_angle_deg))

func can_chase(chasers: int) -> bool:
	return chasers < MAX_CHASERS

func noticing() -> float:
	return (0.5 if calm > 0.0 else 1.0)*(1.0+game.alert_boost())*(0.5 if game.focus != null and game.focus.masked else 1.0)

func catch_if_close(c: Creature, reach: float) -> bool:
	if game.ended or game.focus.invisible:
		return false
	var d: float = c.body.position.distance_to(game.focus.position)
	if d < reach and not game.blocked(c.body.position + Vector3.UP, game.focus.eye, 5):   # (smoke won't save you from this close)
		game.catch_survivor(game.focus, c.body, c.anim, c.kind)
		return true
	return false

func end_chase(c: Creature, next_state: String) -> void:
	if c.state in ["chase", "warn", "charge", "siege"]:
		calm = 20.0
	c.state = next_state
	c.timer = 0.0
	c.detection = 0.0

# Shoved, or burnt by a flare: it is thrown back some metres, then goes off that way, `far` metres.
func reel(c: Creature, away: Vector3, far: float, thrown := 0.0) -> void:
	end_chase(c, "recoil")
	c.away = away
	c.thrown = thrown
	c.target = c.body.position + away * far

# It has someone (co-op: the others play on), or it is reeling. Nothing else matters to it until that is over.
func update_busy(c: Creature, delta: float) -> void:
	c.timer += delta
	var clip: String = "kill" if c.state == "kill" else RECOIL[c.kind]
	var step := minf(c.thrown, 6.0 * delta)
	if step > 0.0:
		c.thrown -= step
		c.body.position += c.away * step
		c.body.position.y = game.ground_surface_height(c.body.position)
	if c.timer < minf(c.anim.get_animation(clip).length, 0.9 if c.state == "recoil" else INF):
		play(c, clip, 0.08)
		return
	c.timer = 0.0
	if c.kind == "Veilcap":
		c.state = "idle"
	else:
		c.state = "investigate" if c.state == "recoil" else "patrol"

# Creatures within reach of a howl or decoy go and look; they never howl back (no chains).
func alert(at: Vector3, reach: float, except: Creature = null, from_decoy := false) -> void:
	for c in list:
		if c == except or not night_out(c) or c.state in ["chase", "warn", "charge", "siege", "howl", "kill", "recoil"]:
			continue
		if from_decoy and c.ignoring:
			continue
		if c.body.position.distance_to(at) > reach:
			continue
		if c.kind == "Thornback" and Vector2(at.x - c.home.x, at.z - c.home.z).length() > TERRITORY * 1.3:
			continue
		if c.kind == "Veilcap":
			c.detection = maxf(c.detection, 0.6)
			continue
		c.state = "investigate"
		c.target = at
		c.timer = 0.0

# Creatures near a decoy go to look, unless they've learned decoys; returns how many ignored it.
func decoy(at: Vector3) -> int:
	var ignored := 0
	for c in list:
		if c.body.position.distance_to(at) < 45.0 and night_out(c) and c.lessons.get("decoy", 0) > 0 and rng.randf() < 0.45 * float(c.lessons.decoy):
			c.ignoring = true   # skipped by alert() below
			ignored += 1
	for c in list:
		if c.body.position.distance_to(at) < 45.0 and night_out(c) and not c.ignoring:
			learn(c, "decoy")
	alert(at, 45.0, null, true)
	for c in list:
		c.ignoring = false
	return ignored

# ---- HOLLOW -------------------------------------------------------------------------------------

func update_hollow(c: Creature, delta: float, chasers: int) -> void:
	if not night_out(c):
		if c.state != "rest":
			end_chase(c, "rest")
			c.body.position = c.home
		return
	var p: Vector3 = game.focus.position
	var dist := c.body.position.distance_to(p)
	c.timer += delta
	c.cooldown = maxf(c.cooldown - delta, 0.0)
	# Senses: movement inside the gaze cone, light from far, glowing spores from farther.
	var sees := false
	if c.tier == 0 and not game.focus.invisible:
		var sight: float = 45.0 * (1.0 - 0.6 * game.canopy_cover(p)) * (1.8 if game.focus.spores else 1.0) * sight_scale(c) * (0.6 if game.focus.prone else 1.0)
		var lit: bool = game.focus.light
		if lit:
			sight = 70.0 * (game.story.gear.SEEN_FURTHER if game.focus.lantern else 1.0)
		if dist < sight and in_cone(c, 65.0) and line_of_sight(c, 2.1):
			var moving: bool = player_speed > 0.35 or game.focus.climbing
			if lit or game.focus.spores or dist < 3.0 or (moving and not hidden_from(c)):
				sees = true
				var rate := 3.5 if (lit or player_speed > 5.5) else (0.9 if player_speed > 2.6 else 0.4)
				rate *= clampf(1.6 - dist / sight, 0.35, 1.6) * noticing()
				c.detection = minf(c.detection + rate * delta, 1.0)
	if not sees:
		c.detection = maxf(c.detection - 0.5 * delta, 0.0)
	# Hearing (sound pass): a sound of yours that carries this far (world/sound.gd noise) brings a patrolling
	# Hollow over to look, to about where it came from.
	if c.tier == 0 and c.state in ["rest", "patrol"] and not game.focus.invisible and dist < game.focus.noise:
		c.state = "investigate"
		c.target = p + Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))
		c.timer = 0.0
	match c.state:
		"rest", "patrol":
			c.state = "patrol"
			if c.detection > 0.35:
				c.state = "listen"
				c.timer = 0.0
			elif fmod(c.timer, 16.0) > 11.0:
				# Stop and sweep the head across the field: the gaze cone sweeps with it.
				play(c, "scan")
				c.heading += sin(c.timer * 1.2) * 0.9 * delta
				c.body.rotation.y = c.heading
			else:
				c.patrol += delta * 0.07
				var goal := c.home + Vector3(cos(c.patrol), 0, sin(c.patrol)) * 30.0
				play(c, "walk" if move(c, goal, 2.25, delta) else "idle")
		"listen":
			play(c, "listen")
			face(c, p, 1.5, delta)
			if c.detection >= 1.0:
				if can_chase(chasers):
					c.state = "howl" if c.cooldown <= 0.0 else "chase"
					c.timer = 0.0
					c.target = p
				else:
					c.state = "investigate"
					c.target = p
			elif c.detection <= 0.0 and c.timer > 3.0:
				c.state = "patrol"
		"howl":
			play(c, "howl", 0.15)
			face(c, p, 4.0, delta)
			if c.timer > 0.4 and not c.flag:
				c.flag = true
				game.creature_howl(c.body.position)
				alert(c.body.position, 70.0, c)
			if c.timer > 1.3:
				c.flag = false
				c.cooldown = 30.0
				c.state = "chase"
				c.timer = 0.0
		"chase":
			if sees:
				c.target = p
			var snagged: bool = game.canopy_cover(c.body.position) > 0.3
			var speed := 3.0 if snagged else 7.2
			if dist < 4.5 and sees and c.cooldown < 25.0:
				c.state = "pounce"
				c.timer = 0.0
			elif game.focus.perch != null and p.y - game.ground_surface_height(p) > 2.0:
				c.state = "siege"
				c.timer = 0.0
			else:
				play(c, "run" if not snagged else "walk", 0.2, 1.0 if not snagged else 1.3)
				move(c, c.target, speed, delta)
				if catch_if_close(c, 1.2):
					return
				# Lost: reached the last place it saw movement without seeing more.
				if not sees and c.body.position.distance_to(c.target) < 1.0:
					c.lost_in_cover = player_hidden() and dist < 15.0
					end_chase(c, "search")
		"pounce":
			play(c, "pounce", 0.1)
			face(c, p, 5.0, delta)
			if c.timer > 0.32 and c.timer < 0.6:
				move(c, p, 9.0, delta)
				if catch_if_close(c, 1.5):
					return
			if c.timer > 1.1:
				c.cooldown = 30.0
				c.state = "chase"
				c.timer = 0.0
		"siege":
			# Only the crash-site Hollow climbs; the others wait at the foot of the tree.
			var foot: Vector3 = game.focus.perch.trunk if game.focus.perch != null else c.target
			play(c, "listen" if c.body.position.distance_to(foot) < 2.2 else "run")
			if c.body.position.distance_to(foot) >= 2.2:
				move(c, foot, 5.0, delta)
			else:
				face(c, p, 3.0, delta)
			if game.focus.perch == null:
				c.state = "chase"
			elif (player_hidden() and c.timer > 12.0) or c.timer > 30.0:
				end_chase(c, "patrol")
		"batter":
			# Fists and forehead on the lighthouse door (story/threats.gd sends it there and calls it off).
			play(c, "break_door")
			face(c, c.target, 4.0, delta)
			if c.detection >= 1.0 and can_chase(chasers):
				c.state = "chase"
		"investigate", "search":
			if c.state == "investigate" and c.body.position.distance_to(c.target) > 1.2:
				play(c, "walk")
				move(c, c.target, 2.6, delta)
				if c.detection >= 1.0 and can_chase(chasers):
					c.state = "chase"
			else:
				if c.state == "investigate":
					c.state = "search"
					c.timer = 0.0
				play(c, "scan")
				c.heading += sin(c.timer * 1.4) * 1.1 * delta
				c.body.rotation.y = c.heading
				if c.detection >= 1.0 and can_chase(chasers):
					c.state = "chase"
				elif c.timer > 6.0 * search_scale(c):
					if c.lost_in_cover:
						learn(c, "foliage")   # next time it checks the bushes up close
						c.lost_in_cover = false
					end_chase(c, "patrol")

# ---- VEILCAP ------------------------------------------------------------------------------------

func update_veilcap(c: Creature, delta: float, chasers: int) -> void:
	var p: Vector3 = game.focus.position
	var dist := c.body.position.distance_to(p)
	c.timer += delta
	c.cooldown = maxf(c.cooldown - delta, 0.0)
	var night := night_out(c)
	# Feels footsteps through the soil: not from wood, not from water, barely from a crouch.
	var felt := false
	if c.tier == 0 and not game.focus.invisible and game.focus.perch == null and not game.focus.wading and p.y - game.ground_surface_height(p) < 0.45:
		var reach := 24.0 if player_speed > 5.5 else (10.0 if player_speed > 2.6 else (3.0 if player_speed > 0.3 else 0.0))
		if not night:
			reach = minf(reach, 1.6)
		felt = dist < reach
	if felt:
		c.detection = minf(c.detection + 1.4 * delta * noticing(), 1.0)
	else:
		c.detection = maxf(c.detection - 0.35 * delta, 0.0)
	# A flashlight held on it makes the caps close.
	if game.focus.light and dist < 14.0 and c.state not in ["flinch", "burst", "kill"]:
		var cam_fwd: Vector3 = game.focus.look
		var to: Vector3 = (c.body.position + Vector3.UP * 1.6 - game.focus.eye).normalized()
		if cam_fwd.dot(to) > 0.95:
			c.state = "flinch"
			c.timer = 0.0
	match c.state:
		"rest", "dormant":
			c.state = "dormant"
			play(c, "dormant", 0.6)
			if c.detection >= 0.5:
				c.state = "wake"
				c.timer = 0.0
			elif night and c.timer > 4.0:
				c.state = "wake"
				c.timer = 0.0
		"wake":
			play(c, "wake", 0.3)
			if c.timer > 2.4:
				c.state = "hunt" if c.detection >= 1.0 else "idle"
				c.timer = 0.0
		"idle":
			if not night and c.detection < 0.2:
				c.state = "dormant"
				return
			if c.detection >= 1.0:
				c.state = "hunt"
				c.timer = 0.0
			elif fmod(c.timer, 22.0) > 16.0:
				var goal := c.home + Vector3(cos(c.patrol + c.timer * 0.1), 0, sin(c.patrol + c.timer * 0.1)) * 5.0
				play(c, "walk" if move(c, goal, 0.8, delta) else "idle", 0.4, 0.62)  # her walk covers 1.3 m a second
			else:
				play(c, "idle", 0.4)
		"hunt":
			face(c, p, 1.2, delta)
			if catch_if_close(c, 1.3):
				return
			if dist < 7.0 and c.cooldown <= 0.0:
				c.state = "burst"
				c.timer = 0.0
				c.flag = false
			elif dist < 12.0 and dist > 3.0 and c.cooldown <= 6.0 and c.cooldown > 0.0 and not c.flag:
				c.state = "snare"
				c.timer = 0.0
			elif c.detection <= 0.0:
				c.state = "idle"
				c.timer = 0.0
			else:
				play(c, "walk" if move(c, p, 1.3, delta) else "idle", 0.3)
		"burst":
			play(c, "spore_burst", 0.15)
			if c.timer > 1.0 and not c.flag:
				c.flag = true
				if dist < 7.5 and not game.focus.invisible:
					game.affect(game.focus, "spores", 18.0)
			if c.timer > 2.0:
				c.cooldown = 14.0
				c.flag = false
				c.state = "hunt"
				c.timer = 0.0
		"snare":
			play(c, "root_snare", 0.15)
			if c.timer > 0.9 and not c.flag:
				c.flag = true
				if dist < 12.5 and game.focus.perch == null and not game.focus.invisible:
					game.affect(game.focus, "snare", 3.0)
			if c.timer > 1.8:
				c.state = "hunt"
				c.timer = 0.0
		"flinch":
			play(c, "flinch", 0.1)
			if c.timer > 3.0:
				c.state = "hunt" if c.detection > 0.5 else "idle"
				c.timer = 0.0

# ---- THORNBACK ----------------------------------------------------------------------------------

func update_thornback(c: Creature, delta: float, chasers: int) -> void:
	var p: Vector3 = game.focus.position
	var dist := c.body.position.distance_to(p)
	var from_home := Vector2(p.x - c.home.x, p.z - c.home.z).length()
	c.timer += delta
	var night := night_out(c)
	var sees := false
	if c.tier == 0 and not game.focus.invisible and from_home < TERRITORY * 1.45:
		var awake := night or c.state not in ["rest", "sleep"]
		var sight: float = (24.0 if awake else 3.5) * (1.6 if game.focus.spores else 1.0)
		var noticed: bool = not hidden_from(c) and (awake or (player_speed > 1.0 and not game.focus.crouched))
		if dist < sight and (in_cone(c, 60.0) or not awake or dist < 2.0) and noticed and line_of_sight(c, 1.9):
			sees = true
			var rate: float = 3.0 if game.focus.light else (0.6 if game.focus.crouched else 1.3)
			c.detection = minf(c.detection + rate * delta * noticing() * (3.0 if not awake else 1.0), 1.0)
	if not sees:
		c.detection = maxf(c.detection - 0.4 * delta, 0.0)
	var in_tree: bool = game.focus.perch != null and Vector2(game.focus.perch.trunk.x - c.home.x, game.focus.perch.trunk.z - c.home.z).length() < TERRITORY * 1.3
	match c.state:
		"rest", "sleep":
			c.state = "sleep"
			play(c, "sleep", 0.6)
			if c.detection >= 1.0 or (night and c.timer > 3.0):
				c.state = "wake"
				c.timer = 0.0
		"wake":
			play(c, "wake", 0.3)
			if c.timer > 1.9:
				c.state = "patrol" if c.detection < 1.0 else "warn"
				c.timer = 0.0
		"patrol":
			if not night and c.detection < 0.2:
				if move(c, c.home, 1.6, delta, true):
					play(c, "walk")
				else:
					c.state = "sleep"
				return
			if c.detection >= 1.0:
				if in_tree:
					c.state = "siege"
				elif can_chase(chasers):
					c.state = "warn"
				else:
					c.state = "look"
				c.timer = 0.0
			elif fmod(c.timer, 15.0) > 11.0:
				play(c, "look_around")
				c.heading += sin(c.timer * 1.1) * 0.7 * delta
				c.body.rotation.y = c.heading
			else:
				c.patrol += delta * 0.06
				var goal := c.home + Vector3(cos(c.patrol), 0, sin(c.patrol)) * TERRITORY * 0.65
				play(c, "walk" if move(c, goal, 1.6, delta, true) else "idle")
		"look", "investigate", "search":
			if c.state == "investigate" and c.body.position.distance_to(c.target) > 1.5:
				play(c, "walk")
				if not move(c, c.target, 1.8, delta, true):
					c.state = "look"
			else:
				play(c, "look_around")
				c.heading += sin(c.timer * 1.1) * 0.7 * delta
				c.body.rotation.y = c.heading
			if c.detection >= 1.0 and can_chase(chasers):
				c.state = "siege" if in_tree else "warn"
				c.timer = 0.0
			elif c.timer > 6.0 and c.state != "investigate":
				end_chase(c, "patrol")
		"warn":
			# The tell: a step back, spines lowered. Then the charge.
			play(c, "ram_warning", 0.15)
			face(c, p, 3.0, delta)
			if from_home > TERRITORY * 1.45:
				end_chase(c, "patrol")
			elif in_tree:
				c.state = "siege"
				c.timer = 0.0
			elif c.timer > 0.85:
				c.state = "charge"
				c.timer = 0.0
		"charge":
			play(c, "charge", 0.1)
			face(c, p, 1.0, delta)  # turns badly: side-step it
			var ahead := c.body.position + Vector3.UP * 1.2
			if game.blocked(ahead, ahead + forward(c) * 1.1):
				if catch_if_close(c, 1.7):
					return
				c.state = "stun"
				c.timer = 0.0
				return
			var moved := move(c, c.body.position + forward(c) * 3.0, 7.6, delta, true)
			if catch_if_close(c, 1.4):
				return
			if not moved or c.timer > 3.0 or from_home > TERRITORY * 1.45:
				c.state = "warn" if (sees and from_home < TERRITORY * 1.45) else "look"
				c.timer = 0.0
		"stun":
			play(c, "stun", 0.1)
			if c.timer > 2.5:
				c.state = "look"
				c.timer = 0.0
		"siege":
			siege(c, p, delta)

# Rams the tree the player is in. Below 10 m a ram shakes you off unless you hold on near the trunk,
# crouched. Higher up it can only wait; hidden in leaves long enough, it gives up.
func siege(c: Creature, p: Vector3, delta: float) -> void:
	if game.focus.perch == null:
		c.state = "warn" if c.detection > 0.5 else "look"
		c.timer = 0.0
		return
	var trunk: Vector3 = game.focus.perch.trunk
	if c.body.position.distance_to(trunk) > 2.4:
		play(c, "walk", 0.2, 1.4)
		if not move(c, trunk, 2.6, delta, true):
			end_chase(c, "patrol")
		return
	face(c, trunk, 3.0, delta)
	var height: float = p.y - game.ground_surface_height(trunk)
	var cycle := fmod(c.timer, 3.4)
	if cycle < 1.0:
		play(c, "ram_warning", 0.15)
		c.flag = false
		if not siege_warned:
			siege_warned = true
			game.tell(game.focus, "It lowers its spines at your tree. Hold on near the trunk!")
	elif cycle < 1.7:
		play(c, "ram", 0.1)
		if cycle > 1.25 and not c.flag:
			c.flag = true
			game.affect(game.focus, "ram", height)
	else:
		play(c, "idle", 0.3)
	if (player_hidden() and c.timer > 20.0) or c.timer > 45.0:
		siege_warned = false
		end_chase(c, "patrol")
