extends Node3D
# A smoke pot: thrown like a decoy, it lands and pours out a cloud for 20 seconds. Creatures can't see through the
# cloud, or into or out of it (island.gd sight_blocked() asks hides()); sound passes. Every game in a co-op run
# draws the same cloud, and the host's creatures go by its own copy.

const FLIES := 0.8          # seconds in the air
const LASTS := 20.0         # seconds of smoke, once it lands
const RADIUS := 4.0         # metres, once it has spread
const SPREADS := 3.0        # seconds to spread
const THINS := 3.0          # the last seconds, when it thins out

var g                       # island.gd
var from := Vector3.ZERO
var to := Vector3.ZERO
var age := 0.0
var pot := MeshInstance3D.new()
var puffs := CPUParticles3D.new()
var hiss := AudioStreamPlayer3D.new()

func fly(game, start: Vector3, landing: Vector3) -> void:
	g = game
	from = start
	to = landing
	g.add_child(self)
	position = from
	var can := CylinderMesh.new()
	can.top_radius = 0.055
	can.bottom_radius = 0.06
	can.height = 0.13
	var tin := StandardMaterial3D.new()
	tin.albedo_color = Color("4a4d45")
	tin.metallic = 0.6
	tin.roughness = 0.55
	can.material = tin
	pot.mesh = can
	add_child(pot)
	add_child(hiss)
	hiss.bus = "Effects"
	hiss.unit_size = 6.0
	hiss.max_distance = 40.0
	hiss.stream = g.sound.sound_set("actions/flare")
	hiss.pitch_scale = 0.62
	g.add_child(puffs)  # not a child of the pot: the cloud stays put while the pot tumbles
	puffs.position = to+Vector3.UP*0.3
	puffs.emitting = false
	puffs.amount = 70
	puffs.lifetime = 7.0
	puffs.preprocess = 0.0
	puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puffs.emission_sphere_radius = 0.4
	puffs.direction = Vector3.UP
	puffs.spread = 75.0
	puffs.initial_velocity_min = 0.6
	puffs.initial_velocity_max = 1.6
	puffs.gravity = Vector3(0.0, 0.12, 0.0)
	puffs.damping_min = 0.4
	puffs.damping_max = 0.8
	puffs.scale_amount_min = 1.6
	puffs.scale_amount_max = 2.8
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	puffs.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.62, 0.62, 0.6, 0.0))
	fade.set_color(1, Color(0.5, 0.5, 0.48, 0.0))
	fade.add_point(0.15, Color(0.62, 0.62, 0.6, 0.62))
	fade.add_point(0.7, Color(0.56, 0.56, 0.54, 0.45))
	puffs.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var edge := Gradient.new()
	edge.set_color(0, Color(1, 1, 1, 1))
	edge.set_color(1, Color(1, 1, 1, 0))
	soft.gradient = edge
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = soft
	look.roughness = 1.0
	look.disable_receive_shadows = true
	quad.material = look
	puffs.mesh = quad

# How far the cloud reaches now: 0 in the air and once it is gone.
func reach() -> float:
	var smoking := age-FLIES
	if smoking <= 0.0 or smoking > LASTS:
		return 0.0
	return RADIUS*minf(smoking/SPREADS, 1.0)*clampf((LASTS-smoking)/THINS, 0.0, 1.0)

# Whether the cloud stands between two points (or round either of them).
func hides(a: Vector3, b: Vector3) -> bool:
	var r := reach()
	if r <= 0.0:
		return false
	var middle := to+Vector3.UP*1.2
	var ab := b-a
	var t := clampf((middle-a).dot(ab)/maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return (a+ab*t).distance_to(middle) < r

func _process(delta: float) -> void:
	var before := age
	age += delta
	if age < FLIES:
		var along := age/FLIES
		position = from.lerp(to, along)+Vector3.UP*5.6*along*(1.0-along)
		pot.rotation = Vector3(age*9.0, 0.0, age*5.0)
		return
	position = to
	pot.rotation = Vector3(PI*0.5, 0.0, 0.3)  # lying on its side, pouring
	pot.position.y = 0.06
	if before < FLIES:
		puffs.emitting = true
	if not hiss.playing and age-FLIES < LASTS-THINS:
		hiss.play()  # a 4.5 s fizz, again and again while it pours
	puffs.emission_sphere_radius = maxf(reach()*0.55, 0.4)
	if age-FLIES > LASTS-puffs.lifetime*0.5 and puffs.emitting:
		puffs.emitting = false  # the last puffs drift off as the cloud thins
	if age-FLIES > LASTS+puffs.lifetime:
		puffs.queue_free()
		queue_free()
		g.smoke_clouds.erase(self)
