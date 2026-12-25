extends Node
# Smoke from a smoke pot (story/gear.gd). Nothing sees through it: not in, not out, not across. A creature that loses you
# in it goes to where it saw you last, so don't stay.

const LASTS := 28.0   # seconds,
const GROWS := 3.0    # ...of which it takes this long to fill the air,
const FADES := 7.0    # ...and this long to drift off
const WIDE := 5.5     # metres from the middle to the edge

class Cloud:
	var middle := Vector3.ZERO
	var age := 0.0
	var fog: FogVolume
	var embers: OmniLight3D

	# How far it reaches at this moment.
	func reach() -> float:
		return WIDE*smoothstep(0.0, GROWS, age)*(1.0-smoothstep(LASTS-FADES, LASTS, age))

var g                         # island.gd
var clouds: Array[Cloud] = []
var wisps := NoiseTexture3D.new()   # so that it is thicker here and thinner there

func setup(game) -> void:
	g = game
	var noise := FastNoiseLite.new()
	noise.frequency = 0.06
	wisps.noise = noise
	wisps.seamless = true
	wisps.width = 32
	wisps.height = 32
	wisps.depth = 32

# Sets a pot down at `at`, already smouldering.
func add(at: Vector3) -> void:
	var cloud := Cloud.new()
	cloud.middle = at+Vector3.UP*1.4
	var pot: Node3D = g.props.put("smoke_pot", g, at, Vector3(0, at.x*90.0, 0))   # it stays there, burnt out
	cloud.embers = OmniLight3D.new()
	cloud.embers.light_color = Color("ff7a30")
	cloud.embers.omni_range = 3.0
	pot.add_child(cloud.embers)
	cloud.embers.position.y = 0.25
	cloud.fog = FogVolume.new()
	cloud.fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	cloud.fog.material = ShaderMaterial.new()
	cloud.fog.material.shader = preload("res://world/smoke.gdshader")
	cloud.fog.material.set_shader_parameter("wisps", wisps)
	g.add_child(cloud.fog)
	clouds.append(cloud)
	step(0.0)

func step(delta: float) -> void:
	for cloud: Cloud in clouds.duplicate():
		cloud.age += delta
		if cloud.age > LASTS:
			cloud.fog.queue_free()
			cloud.embers.queue_free()
			clouds.erase(cloud)
			continue
		var wide: float = cloud.reach()
		var sky := Color("8b8f88")*lerpf(0.02, 0.4, g.daylight)
		cloud.fog.material.set_shader_parameter("age", cloud.age)
		cloud.fog.material.set_shader_parameter("thickness", 2.4*smoothstep(0.0, WIDE*0.6, wide))
		cloud.fog.material.set_shader_parameter("sky", Vector3(sky.r, sky.g, sky.b))
		cloud.fog.material.set_shader_parameter("pale", lerpf(0.25, 1.0, g.daylight))
		cloud.fog.size = Vector3(wide*2.6+0.5, wide*1.7+0.5, wide*2.6+0.5)
		cloud.fog.position = cloud.middle+Vector3.UP*maxf(cloud.age-LASTS+FADES, 0.0)*0.25
		cloud.embers.light_energy = (0.7+0.25*sin(cloud.age*11.0)*sin(cloud.age*4.7))*(1.0-smoothstep(LASTS*0.6, LASTS, cloud.age))

# Is there smoke between these two points?
func hides(from: Vector3, to: Vector3) -> bool:
	return clouds.any(func(cloud: Cloud) -> bool:
		return Geometry3D.get_closest_point_to_segment(cloud.middle, from, to).distance_to(cloud.middle) < cloud.reach()*0.8)

func inside(p: Vector3) -> bool:
	return hides(p+Vector3.UP*1.2, p+Vector3.UP*1.2)
