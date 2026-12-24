extends Node
# Lamps and flashlights that can't be trusted. They falter when something that hunts is close, which is often the only
# warning you get. Each one also dips now and then for no reason, so you are never quite sure.

const WARNS_AT := 20.0        # metres between a lamp and a creature
const GIANT_WARNS_AT := 70.0  # the Lowlight is felt from much further away

var g
var lamps := []               # [light, its brightness when all is well, its glass (a glowing material) or null, its own rhythm, does it blink]
var clock := 0.0
var wobble := FastNoiseLite.new()

func setup(game) -> void:
	g = game
	wobble.frequency = 1.0
	g.light.light_projector = torch_pattern()
	add(g.light)

func add(light: Light3D, glass: BaseMaterial3D = null, blinks := false) -> void:
	lamps.append([light, light.light_energy, glass, lamps.size() * 37.0, blinks])

func _process(delta: float) -> void:
	clock += delta
	for lamp in lamps:
		var light: Light3D = lamp[0]
		if light.is_visible_in_tree():
			var level := brightness(clock + lamp[3], danger_at(light.global_position))
			if lamp[4] and fmod(clock, 3.2) > 1.3:
				level = 0.0
			light.light_energy = lamp[1] * level
			if lamp[2] != null:
				lamp[2].emission_energy_multiplier = level
	# The beam trails a little behind your eyes, as if you held the torch in your hand.
	var eyes: Basis = g.camera.global_basis.orthonormalized()
	g.light.global_basis = g.light.global_basis.orthonormalized().slerp(eyes, minf(delta * 16.0, 1.0))

# 0 when nothing hunts within `reach` metres, 1 when it stands right there.
func danger_at(spot: Vector3, reach := WARNS_AT) -> float:
	var danger := 0.0
	if g.creature.visible:
		danger = 1.0 - g.creature.global_position.distance_to(spot) / reach
	for c in g.population.list:
		if c.body.visible and c.kind != "Veilcap" and c.state not in ["rest", "sleep"]:
			danger = maxf(danger, 1.0 - c.body.global_position.distance_to(spot) / reach)
	if g.story != null:
		for c in g.story.threats.stalkers + g.story.threats.gliders:
			if c.body.visible:
				danger = maxf(danger, 1.0 - c.body.global_position.distance_to(spot) / reach)
		if not g.story.threats.lowlight.is_empty():
			danger = maxf(danger, 1.0 - g.story.threats.lowlight.body.global_position.distance_to(spot) / GIANT_WARNS_AT)
	return maxf(danger, 0.0)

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
			bright *= 0.9 + 0.22 * dirt.get_noise_2d(x, y)
			picture.set_pixel(x, y, Color(bright, bright * 0.97, bright * 0.9))
	return ImageTexture.create_from_image(picture)
