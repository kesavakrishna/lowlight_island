extends Node3D
# The decoy: a wind-up alarm clock. You throw it, it lands, hops, and rings until its spring runs down. This is only what
# you see and hear of it; which creatures go to look is creatures/population.gd's decoy().

const FLIES := 0.8          # seconds in the air,
const HOPS := 0.55          # hopping about,
const RINGS := 6.2          # and ringing

var g                       # island.gd
var from := Vector3.ZERO
var to := Vector3.ZERO
var age := 0.0
var clock: MeshInstance3D
var voice := AudioStreamPlayer3D.new()
var facing := randf_range(0.0, TAU)

func fly(game, start: Vector3, landing: Vector3) -> void:
	g = game
	from = start
	to = landing
	g.add_child(self)
	clock = g.props.put("clock", self, Vector3.ZERO)
	add_child(voice)
	voice.bus = "Effects"
	voice.unit_size = 14.0
	voice.max_distance = 110.0
	voice.attenuation_filter_cutoff_hz = 7000.0
	position = from

func _process(delta: float) -> void:
	var before := age
	age += delta
	if age < FLIES:
		var along := age/FLIES
		position = from.lerp(to, along)+Vector3.UP*5.6*along*(1.0-along)
		clock.rotation = Vector3(age*11.0, facing, age*4.0)
		return
	var landed := age-FLIES
	position = to
	if before < FLIES:
		say("actions/clock_land", 0.0)
	# It hops twice, lower each time, and comes to rest leaning on one leg.
	var hop := clampf(landed/HOPS, 0.0, 1.0)
	position.y += absf(cos(hop*PI*1.5))*0.32*(1.0-hop)
	clock.rotation = Vector3(lerpf(2.2, 0.0, hop), facing, lerpf(-0.9, 0.16, hop))
	var ringing := landed-HOPS
	if ringing < 0.0:
		return
	if before-FLIES-HOPS < 0.0:
		say("actions/clock_ring", 5.0)
	# It shivers while it rings, less and less as the spring gives out.
	var shake := clampf((RINGS-ringing)/3.0, 0.0, 1.0)
	clock.rotation += Vector3(randf_range(-0.06, 0.06), randf_range(-0.1, 0.1), randf_range(-0.06, 0.06))*shake
	clock.position = Vector3(randf_range(-0.006, 0.006), 0.0, randf_range(-0.006, 0.006))*shake
	if ringing > RINGS:
		set_process(false)

func say(what: String, loudness: float) -> void:
	voice.stream = g.sound.sound_set(what)
	voice.volume_db = loudness
	voice.play()
