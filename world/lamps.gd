extends Node
# Lamps and flashlights that can't be trusted. They falter when something that hunts is close, which is often the only
# warning you get, and the more the island has noticed you, the more often they do it. While something hunts you they
# die altogether, one by one, as the dark spreads from the creature (world/mood.gd), and light again when it gives up.
# Each one also dips now and then for no reason, so you are never quite sure.

const WARNS_AT := 20.0        # metres between a lamp and a creature
const GIANT_WARNS_AT := 70.0  # the Lowlight is felt from much further away

class Lamp:
	var light: Light3D
	var bright := 0.0           # its brightness when all is well
	var glass: BaseMaterial3D   # the part you see glowing, or null,
	var glow := 0.0             # ...and how strongly
	var flame: MeshInstance3D   # its flame (world/life/flame.gdshader), or null
	var danger := 0.0           # how close something is, 0 to 1
	var rhythm := 0.0           # its own, so that no two falter together
	var blinks := false
	var dies := true            # false: it falters, but the dark can't put it out
	var life := 1.0             # 0 out, 1 burning
	var moths: MultiMeshInstance3D   # they scatter when it goes out, or when something comes too near
	var gathered := 1.0

var g                         # island.gd
var lamps: Array[Lamp] = []
var clock := 0.0
var wobble := FastNoiseLite.new()

func setup(game) -> void:
	g = game
	wobble.frequency = 1.0
	g.light.light_projector = torch_pattern()
	add(g.light, null, false, false)

func add(light: Light3D, glass: BaseMaterial3D = null, blinks := false, dies := true) -> void:
	var lamp := Lamp.new()
	lamp.light = light
	lamp.bright = light.light_energy
	lamp.glass = glass
	lamp.glow = glass.emission_energy_multiplier if glass != null else 0.0
	lamp.rhythm = lamps.size()*37.0
	lamp.blinks = blinks
	lamp.dies = dies
	lamps.append(lamp)

func _process(delta: float) -> void:
	clock += delta
	# Your eyes get used to a lit room. The same lamp looks far brighter from out in the dark.
	var eyes_used_to_it := lerpf(1.0, 0.3, smoothstep(0.0, 0.5, g.indoor))
	var about := hunters()
	for lamp in lamps:
		var at := lamp.light.global_position
		if not lamp.light.is_visible_in_tree() or lamp.light.distance_fade_enabled and at.distance_to(g.camera.global_position) > 75.0:
			continue  # nobody sees it
		burn(lamp, lamp.dies and g.mood.covers(at), delta)
		var danger := danger_at(at, WARNS_AT, about)
		lamp.danger = danger
		var level := brightness(clock+lamp.rhythm, danger)*guttering(lamp)
		if lamp.blinks and fmod(clock, 3.2) > 1.3:
			level = 0.0
		if lamp.light == g.light:
			# It weakens as something closes in on you, which also keeps a pale face from being burnt white.
			level *= torch_level()*lerpf(1.0, 0.2, smoothstep(0.8, 0.92, danger))*lerpf(1.0, 0.16, on_a_friend())
			g.spill.light_energy = 0.45*level
		elif lamp.light is OmniLight3D:
			level *= eyes_used_to_it
		lamp.light.light_energy = lamp.bright*level
		if lamp.glass != null:
			lamp.glass.emission_energy_multiplier = lamp.glow*level
		if lamp.flame != null:
			# It sinks as something comes near, and leans away from what the lamp hangs in: a draught, or the wind of a hunt.
			var pull: float = 0.004+0.016*maxf(g.mood.fury, smoothstep(0.35, 0.9, danger))
			var gust := Vector2(wobble.get_noise_1d(clock*0.9+lamp.rhythm), wobble.get_noise_1d(clock*0.9+lamp.rhythm+50.0))
			lamp.flame.set_instance_shader_parameter("draught", gust*2.0*pull)
			lamp.flame.set_instance_shader_parameter("burns", clampf(level*lerpf(1.0, 0.45, smoothstep(0.35, 0.95, danger)), 0.0, 1.0))
		if lamp.moths != null:
			lamp.gathered = move_toward(lamp.gathered, 1.0 if lamp.life > 0.5 and danger < 0.45 else 0.0, delta*(0.12 if lamp.gathered < 1.0 and danger < 0.45 else 1.1))
			lamp.moths.set_instance_shader_parameter("gathered", lamp.gathered)
	# The beam trails a little behind your eyes, as if you held the torch in your hand.
	var eyes: Basis = g.camera.global_basis.orthonormalized()
	g.light.global_basis = g.light.global_basis.orthonormalized().slerp(eyes, minf(delta*16.0, 1.0))

# How squarely your beam is on a teammate close to you, 0 to 1. You lower it a little, as you would.
func on_a_friend() -> float:
	var most := 0.0
	for s in g.survivors:
		if s.avatar != null and s.avatar.visible:
			var to: Vector3 = s.avatar.head()-g.camera.global_position
			most = maxf(most, smoothstep(11.0, 2.5, to.length())*smoothstep(0.88, 0.97, to.normalized().dot(-g.camera.global_basis.z)))
	return most

# A lamp goes out quickly and comes back slowly.
func burn(lamp: Lamp, smothered: bool, delta: float) -> void:
	var before := lamp.life
	lamp.life = move_toward(lamp.life, 0.0 if smothered else 1.0, delta*(3.0 if smothered else 0.6))
	if lamp.life < 0.5 and before >= 0.5 and lamp.light.global_position.distance_to(g.player.position) < 30.0:
		g.sound.spot("creatures/house/lamp_out", lamp.light.global_position, -4.0)

# A flame that is dying, or only just catching.
func guttering(lamp: Lamp) -> float:
	if lamp.life == 0.0 or lamp.life == 1.0:
		return lamp.life
	return lamp.life*(0.6+0.4*sin(clock*47.0+lamp.rhythm))

# Your flashlight stutters before it dies and again as it comes back.
func torch_level() -> float:
	if g.mood.torch_out <= 0.0:
		return 1.0
	return 1.0 if g.mood.torch_out < 0.25 and fmod(clock, 0.12) < 0.05 else 0.0

# 0 when nothing hunts within `reach` metres, 1 when it stands right there.
func danger_at(spot: Vector3, reach := WARNS_AT, about := hunters()) -> float:
	var danger: float = 0.35*g.story.threats.alert if g.story != null else 0.0  # the whole island is restless
	for h in about:
		danger = maxf(danger, 1.0 - h[0].distance_to(spot) / (GIANT_WARNS_AT if h[1] else reach))
	return danger

# Everything that is up and hunts: [where it is, is it the giant?].
func hunters() -> Array:
	var out := []
	if g.creature.visible:
		out.append([g.creature.global_position, false])
	for c in g.population.list:
		if c.kind != "Veilcap" and g.population.up(c):
			out.append([c.body.global_position, false])
	if g.story != null:
		for c in g.story.threats.stalkers + g.story.threats.gliders:
			if c.body.visible:
				out.append([c.body.global_position, false])
		if not g.story.threats.lowlight.is_empty():
			out.append([g.story.threats.lowlight.body.global_position, true])
	return out

# A tired hum, a rare dip of its own, and hard cut-outs that come thicker as the danger closes in.
func brightness(t: float, danger: float) -> float:
	var level := 0.96 + 0.04 * sin(t * 41.0)
	if wobble.get_noise_1d(t * 0.35) > 0.62:
		level *= 0.7 + 0.3 * sin(t * 63.0)
	if danger > 0.0 and wobble.get_noise_1d(t * 9.0) > lerpf(0.5, -0.15, danger):
		level *= 0.12
	return level

# What a worn torch throws: a bright heart, a dim ring round it, a soft edge, and dirt on the glass.
func torch_pattern() -> ImageTexture:
	const SIZE := 256
	var picture := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var dirt := FastNoiseLite.new()
	dirt.frequency = 0.03
	for x in SIZE:
		for y in SIZE:
			var far := Vector2(x, y).distance_to(Vector2.ONE * SIZE * 0.5) / (SIZE * 0.5)
			var bright := 0.75 * exp(-far * far * 14.0) + 0.3 * (1.0 - smoothstep(0.55, 0.97, far))
			bright += 0.1 * smoothstep(0.62, 0.72, far) * (1.0 - smoothstep(0.74, 0.86, far))
			bright *= 0.95 + 0.1 * dirt.get_noise_2d(x, y)
			picture.set_pixel(x, y, Color(bright, bright * 0.97, bright * 0.9))
	return ImageTexture.create_from_image(picture)
