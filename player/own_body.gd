extends "res://player/survivor_body.gd"
# Your own body: what you see when you look down, and the shadow you throw. The same survivor your teammates see.
#
# * You see it without the head (you are inside it) and without the arms (player/arms.gd draws those). Its neck is just
#   behind the camera, so that your feet are where you expect them.
# * The shadow has all of it. The sun, the moon and every lamp throw it, but your own flashlight doesn't: it shines past
#   you. Your flashlight would also burn your knees white from so close, so a weaker one lights them instead.

const SEEN := 64      # render layers: the body you look down at,
const SHADE := 128    # ...and the one that only throws a shadow
const EYES := 0.2     # metres from the neck forward to the camera

var shade: MeshInstance3D
var gear: MeshInstance3D    # your hat or helmet, in the shadow only
var knees := SpotLight3D.new()
var before := Vector3.ZERO
var shift := Vector3.ZERO   # from the middle of the player to where the model stands, so that its neck is behind the camera

func setup(game) -> void:
	g = game
	s = g.me
	name = "OwnBody"
	g.add_child(self)
	dress(s.jacket())
	shade = body.duplicate()
	body.get_parent().add_child(shade)
	shade.skeleton = body.skeleton
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.layers = SHADE | g.props.LAMP_BLOCKER
	skin = coat(preload("res://player/own_body.gdshader"), s.jacket())
	body.material_override = skin
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.layers = SEEN
	lens.layers = SEEN
	fill_belly()
	g.light.shadow_caster_mask = ~(SHADE | g.props.LAMP_BLOCKER)   # (whatever else blocks a lamp is on layer 1 as well)
	g.light.light_cull_mask = ~SEEN
	g.spill.light_cull_mask = ~SEEN
	knees.light_cull_mask = SEEN
	knees.spot_range = 3.0
	knees.spot_angle = g.light.spot_angle + 12.0
	knees.light_color = g.light.light_color
	knees.light_volumetric_fog_energy = 0.0
	g.light.add_child(knees)
	hide()

# Something dark in the belly, so that you can't look down your collar and out between your legs.
func fill_belly() -> void:
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color("0a0605")
	var disc := MeshInstance3D.new()
	disc.mesh = CylinderMesh.new()
	disc.mesh.top_radius = 0.11
	disc.mesh.bottom_radius = 0.11
	disc.mesh.height = 0.01
	disc.material_override = dark
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hips := BoneAttachment3D.new()
	hips.bone_name = "hips"
	skeleton.add_child(hips)
	hips.add_child(disc)

# In co-op, once it is known which of the players you are.
func wear(jacket: Color) -> void:
	skin.set_shader_parameter("jacket", jacket)
	if gear != null:
		gear.queue_free()
	gear = outfit(s.slot)
	if gear != null:
		gear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		gear.layers = shade.layers

# From island.step_world, after the camera has moved.
func step(delta: float) -> void:
	var player: CharacterBody3D = g.player
	var eye: Vector3 = g.camera.global_position - g.camera.global_basis.x*g.lean*0.42   # (leaning bends the back, below)
	var in_my_head: bool = eye.distance_to(player.position + Vector3.UP*g.eye_height) < 1.0 and g.camera.fov > 40.0   # not through the binoculars
	visible = in_my_head and not s.escaped and g.kill_creature == null
	if not visible:
		before = player.position
		return
	var motion := (player.position - before)/maxf(delta, 0.001)
	before = player.position
	if motion.length() > 40.0:
		motion = Vector3.ZERO  # moved there by the story, not on foot
	speed = Vector2(motion.x, motion.z).length()
	position = player.position + shift
	airborne = not player.is_on_floor() and not s.climbing and not s.swimming and rise_at(Vector3.ZERO, -1.0) < -0.25
	move(delta, motion)
	var off: Vector3 = eye - skeleton.to_global(bone_place("neck").origin) + global_basis.z*EYES
	shift += Vector3(off.x, 0, off.z)*minf(delta*14.0, 1.0)
	position = player.position + shift
	lens.visible = g.light.visible
	knees.visible = g.light.visible
	knees.light_energy = g.light.light_energy*0.07

# Your feet keep time with the steps you hear and the bob of your head (player/arms.gd).
func pace(motion: Vector3) -> float:
	var usual := super(motion)
	if clip not in ["walk", "run", "carry"] or usual < 0.0:
		return usual
	var behind := wrapf(g.arms.walk_phase + 0.75 - through(), -0.5, 0.5)
	return usual + behind*anim.current_animation_length*6.0

# You stand straighter than your friends see you, or your own chest would hide your legs. Peeking round a corner bends
# your side.
func look() -> void:
	super()
	if clip in LYING or clip == "swim":
		return
	for part in [["spine", 0.14], ["chest", 0.2]]:
		var bone := skeleton.find_bone(part[0])
		var bent := Quaternion(Vector3.RIGHT, part[1])*Quaternion(Vector3.BACK, -g.lean*0.2)
		skeleton.set_bone_pose_rotation(bone, bent*skeleton.get_bone_pose_rotation(bone))
