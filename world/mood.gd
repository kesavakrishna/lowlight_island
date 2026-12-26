extends Node
# The island's mood. No number on the screen tells you that something is after you: the island does. While a creature
# hunts, the lamps die one by one, toward you; mist and wind close in; a door slams; your flashlight cuts out. When it
# gives up, everything comes back, more slowly than it went.
#
# Who reads it: world/lamps.gd (lamps and your flashlight), island.gd update_light() (darkness, mist, wind),
# world/sound.gd (insects, wind and your heartbeat) and world/doors.gd.
# Every player's game works it out for itself from the creatures it sees moving, so co-op needs no messages. Only the
# doors are the host's to slam, because they stand in everyone's way.

# The movements of a creature that is after someone.
const HUNTING := ["howl", "run", "pounce", "climb", "break_door", "ram_warning", "charge", "ram", "lunge", "swoop"]
const FELT := 45.0            # metres: a hunt further away than this is somebody else's
const DARK_SPREADS := 14.0    # metres a second: how fast the dark runs out from the creature,
const DARK_DRAWS_BACK := 6.0  # ...and how fast it goes home once the creature has given up

var g                         # island.gd
var fury := 0.0               # 0 calm, 1 something is hunting you
var dark := 0.0               # how far the dark has spread, in metres,
var hunter := Vector3.ZERO    # ...from the creature, or from where it gave up
var torch_out := 0.0          # seconds until your flashlight works again,
var torch_lasts := 0.0        # ...and how long it will last until it fails
var was_hunted := false

func step(delta: float) -> void:
	var hunt := nearest_hunt(g.player.position)
	if hunt != Vector3.INF:
		if fury == 0.0:
			torch_lasts = randf_range(1.5, 3.0)
		hunter = hunt
		fury = minf(fury+delta/1.5, 1.0)
		dark = minf(dark+delta*DARK_SPREADS, FELT)
		was_hunted = was_hunted or fury == 1.0
	else:
		fury = maxf(fury-delta/7.0, 0.0)
		dark = maxf(dark-delta*DARK_DRAWS_BACK, 0.0)
		if was_hunted and fury == 0.0:
			was_hunted = false
			# Only once, and only afterwards: a hint in the middle of it would spoil it.
			g.hint("hunt", "It has given up. When the lamps die and the wind gets up, something is hunting you. When they light again, you are safe for now.")
	torch_out = maxf(torch_out-delta, 0.0)
	if hunt != Vector3.INF and g.light.visible:
		torch_lasts -= delta
		if torch_lasts <= 0.0:
			torch_out = randf_range(0.8, 1.9)
			torch_lasts = torch_out+randf_range(6.0, 12.0)
			g.sound.play("move/click", -14.0, 1.5)

# How far something has got in noticing you, 0 to 1. You only ever hear it, as your own heart (world/sound.gd).
func scare() -> float:
	var most := fury
	if g.hunted == null or g.hunted == g.me:
		most = maxf(most, g.detection)
	for c in g.population.list:
		if c.focus == g.me and c.body.visible:
			most = maxf(most, c.detection)
	if g.story != null:
		most = maxf(most, g.story.nest_stirs())
	return clampf(most, 0.0, 1.0)

# Has the dark reached this place?
func covers(spot: Vector3) -> bool:
	return dark > 0.0 and spot.distance_to(hunter) < dark

# Where the nearest creature on the hunt is, within `reach` metres of `at`. INF if there is none.
func nearest_hunt(at: Vector3, reach := FELT) -> Vector3:
	var found := Vector3.INF
	for body in hunters():
		var away: float = body.global_position.distance_to(at)
		if away < reach:
			reach = away
			found = body.global_position
	return found

# The bodies of all creatures that are after someone right now.
func hunters() -> Array[Node3D]:
	var bodies: Array[Node3D] = []
	if g.creature.visible and g.creature_anim.current_animation in HUNTING:
		bodies.append(g.creature)
	for c in g.population.list:
		if c.body.visible and c.clip in HUNTING:
			bodies.append(c.body)
	if g.story != null:
		var threats = g.story.threats
		for c in g.story.sleepers+threats.stalkers+threats.gliders:
			if c.body.visible and c.anim.current_animation in HUNTING:
				bodies.append(c.body)
		# The Lowlight is always hunting, unless a flare has just blinded him.
		if not threats.lowlight.is_empty() and threats.lowlight.anim.current_animation != "recoil":
			bodies.append(threats.lowlight.body)
	return bodies
