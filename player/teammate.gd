extends Node3D
# A teammate's body in this game (co-op, net/coop.gd): someone who has slept rough for days, in the same jacket as the
# hands you see yourself (player/arms.gd). It is drawn from the record their own game sends (net/survivor.gd): where
# they are, where they look and what they are doing. Model, textures and movements are in player/survivor/; the
# movements come from player/animate_survivor.gd.

const MODEL := preload("res://player/survivor/Survivor.glb")
const MOVES := preload("res://player/survivor/Survivor_anims.res")
const SPEEDS: Dictionary = preload("res://player/animate_survivor.gd").SPEEDS
const SKIN := preload("res://player/survivor.gdshader")
const Prefs := preload("res://ui/prefs.gd")
const Arms := preload("res://player/arms.gd")
const GAITS := ["walk", "run", "creep", "carry"]   # a foot comes down a quarter and three quarters through these
const LENS := Vector3(0.094, 0.091, -0.13)  # the lamp on their chest strap, from the chest bone

var g   # island.gd
var s   # their record (net/survivor.gd)
var skeleton: Skeleton3D
var skin: ShaderMaterial
var anim := AnimationPlayer.new()
var clip := ""
var raft: Node3D
var load_: Node3D                # the lighthouse battery, in both arms
var lamp := SpotLight3D.new()
var lens := MeshInstance3D.new()
var tag := Label3D.new()
var feet := AudioStreamPlayer3D.new()
var facing := 0.0                # which way the feet point; the head may be turned elsewhere
var wet := 0.0
var doing := ""                  # what their hands are busy with, and for how long
var doing_time := 0.0

func setup(game, record) -> void:
	g = game
	s = record
	name = "Avatar%d" % s.peer
	g.add_child(self)
	facing = s.yaw
	dress(self, s.jacket())
	raft = g.props.put("raft", self, Vector3(0, -0.26, 0))
	raft.hide()
	load_ = g.props.put("power_core", self, Vector3(0, 0.84, -0.36))
	load_.hide()
	lamp.spot_range = 30
	lamp.spot_angle = g.light.spot_angle
	lamp.light_energy = g.TORCH_LIGHT
	lamp.spot_attenuation = g.TORCH_FALL
	lamp.light_color = g.light.light_color
	lamp.light_volumetric_fog_energy = g.light.light_volumetric_fog_energy
	lamp.light_projector = g.light.light_projector
	lamp.hide()
	add_child(lamp)
	g.lamps.add(lamp, null, false, false)  # theirs to lose: their own game says when it dies
	tag.text = s.name
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 28
	tag.pixel_size = 0.004
	tag.outline_size = 6
	tag.hide()
	add_child(tag)
	feet.bus = "Effects"
	feet.unit_size = 5.0
	feet.max_distance = 45.0
	add_child(feet)

# Puts the model under `at` and gets its movements ready. (Also used by the preview, player/preview_teammate.gd.)
func dress(at: Node3D, jacket: Color) -> void:
	var model := MODEL.instantiate()
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	at.add_child(model)
	skin = ShaderMaterial.new()
	skin.shader = SKIN
	for map in ["color", "normal", "orm"]:
		skin.set_shader_parameter(map + "_map", load("res://player/survivor/survivor_%s.jpg" % map))
	skin.set_shader_parameter("jacket", jacket)
	body.material_override = skin
	body.extra_cull_margin = 1.0
	body.layers |= preload("res://world/props.gd").LAMP_BLOCKER  # a lantern throws their shadow on the wall
	skeleton.name = "Skeleton"
	model.add_child(anim)
	anim.root_node = anim.get_path_to(skeleton.get_parent())
	anim.add_animation_library("", MOVES)
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# The lit glass of the lamp.
	var strap := BoneAttachment3D.new()
	strap.bone_name = "chest"
	skeleton.add_child(strap)
	var glass := SphereMesh.new()
	glass.radius = 0.023
	glass.height = 0.046
	glass.radial_segments = 12
	glass.rings = 6
	lens.mesh = glass
	lens.position = LENS
	lens.scale.z = 0.25
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(5.0, 4.4, 3.4)
	lens.material_override = lit
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.hide()
	strap.add_child(lens)

# What they are doing, as one of the movements.
func pick() -> String:
	var moving: bool = s.speed > 0.4
	if s.down:
		return "down"
	if s.climbing:
		return "climb"
	if s.rafting:
		return "ride"
	if s.swimming:
		return "swim" if s.speed > 0.6 else "tread"
	if s.prone:
		return "crawl" if moving else "prone"
	if s.carrying:
		return "carry" if moving else "hold"
	if s.crouched or s.doing == "help":   # down on one knee beside a friend
		return "creep" if moving else "crouch"
	if not moving:
		return "idle"
	return "run" if s.speed > (SPEEDS.walk + SPEEDS.run)*0.5 else "walk"

func step(delta: float) -> void:
	visible = not s.escaped and not s.away
	var before := position
	position = position.lerp(s.position, minf(delta*14.0, 1.0))
	if position.distance_to(s.position) > 6.0:
		position = s.position
	var motion := (position - before)/maxf(delta, 0.001)
	turn_body(delta)
	var want := pick()
	if want != clip:
		clip = want
		anim.play(clip, 0.45 if clip == "down" else 0.22)
	var was := fposmod(through() + 0.25, 0.5)
	anim.advance(delta*pace(motion))
	if clip in GAITS and absf(fposmod(through() + 0.25, 0.5) - was) > 0.25:
		g.sound.step_of(feet, s)
	look()
	if s.doing != "" and s.doing != doing:
		doing = s.doing
		doing_time = 0.0
	if doing != "":
		doing_time += delta
		if clip not in ["down", "climb", "swim", "tread"]:
			use_hands(doing, doing_time, angle_difference(facing, s.yaw), s.pitch)
		if doing_time > Arms.gesture_length(doing):
			doing = ""
	wet = 1.0 if s.swimming else maxf(wet - delta/90.0, 0.0)
	skin.set_shader_parameter("wet", wet)
	raft.visible = s.rafting
	raft.rotation.y = s.raft_yaw - rotation.y
	load_.visible = s.carrying
	lamp.visible = s.light and not s.down
	lens.visible = lamp.visible
	lamp.global_position = lens.global_position
	lamp.global_rotation = Vector3(s.pitch, s.yaw, 0)
	name_tag()

# How far through the movement they are, 0 to 1.
func through() -> float:
	return anim.current_animation_position/anim.current_animation_length

# How fast to play the movement, so that the feet keep up with the ground. Backwards when they back away.
func pace(motion: Vector3) -> float:
	if not SPEEDS.has(clip):
		return 1.0
	if clip == "climb":
		return clampf(motion.y/SPEEDS.climb, -1.6, 1.6)
	var back := motion.dot(global_basis.z) > 0.5
	return clampf(s.speed/SPEEDS[clip], 0.3, 1.7)*(-1.0 if back and not s.swimming else 1.0)

# Standing still, the head turns first and the feet follow when it has gone far enough. On a tree they face the trunk.
func turn_body(delta: float) -> void:
	var goal: float = s.yaw
	if s.climbing and s.perch != null:
		var trunk: Vector3 = s.perch.trunk - s.position
		goal = atan2(-trunk.x, -trunk.z)
	elif s.speed < 0.4 and not s.down:
		var off := angle_difference(s.yaw, facing)
		goal = s.yaw + signf(off)*0.7 if absf(off) > 0.7 else facing
	facing = lerp_angle(facing, goal, minf(delta*9.0, 1.0))
	rotation.y = facing

# Turns the neck and head to where they look, on top of the movement.
func look() -> void:
	if s.down:
		return
	var side := clampf(angle_difference(facing, s.yaw), -1.3, 1.3)
	var up := clampf(s.pitch, -1.0, 1.0)
	for part in [["chest", 0.2], ["neck", 0.35], ["head", 0.45]]:
		var bone := skeleton.find_bone(part[0])
		var over := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
		var turned := Basis(Vector3.UP, side*part[1])*Basis(Vector3.RIGHT, up*part[1])
		var pose := Basis(skeleton.get_bone_pose_rotation(bone))
		skeleton.set_bone_pose_rotation(bone, (over.inverse()*turned*over*pose).get_rotation_quaternion())

# Their hands make the same one-off moves as yours do in your own view (player/arms.gd), on top of the movement:
# the poses are given from the eye, so they are put before this body's own eyes. `turned` and `up` are where it looks.
func use_hands(gesture: String, t: float, turned: float, up: float) -> void:
	var strength := smoothstep(0.0, 0.12, t)*smoothstep(Arms.gesture_length(gesture), Arms.gesture_length(gesture) - 0.22, t)
	var eye := skeleton.get_bone_global_pose(skeleton.find_bone("head"))*Vector3(0, 0.09, -0.09)
	var view := Transform3D(Basis(Vector3.UP, clampf(turned, -1.3, 1.3))*Basis(Vector3.RIGHT, clampf(up, -0.8, 0.6)), eye)
	for left in [false, true]:
		var pose = Arms.gesture_pose(gesture, left, t)
		if pose != null:
			reach(left, view*(pose[0] as Vector3), view.basis*pose[1], view.basis*pose[2], pose[3], strength)

# Bends one arm so that its wrist comes to `wrist`, with the fingers and the palm facing as given.
func reach(left: bool, wrist: Vector3, fingers: Vector3, palm: Vector3, curl: float, strength: float) -> void:
	var end := "_L" if left else "_R"
	var out := -1.0 if left else 1.0
	var upper := skeleton.find_bone("uparm" + end)
	var fore := skeleton.find_bone("forearm" + end)
	var hand := skeleton.find_bone("hand" + end)
	var a := skeleton.get_bone_rest(fore).origin
	var b := skeleton.get_bone_rest(hand).origin
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var way := (wrist - shoulder).normalized()
	var far := clampf(shoulder.distance_to(wrist), 0.12, a.length() + b.length() - 0.004)
	var bend := acos(clampf((a.length_squared() + far*far - b.length_squared())/(2.0*a.length()*far), -1.0, 1.0))
	var pole := Vector3(0.75*out, -1.0, 0.35)
	var side := (pole - way*pole.dot(way)).normalized()
	var elbow := shoulder + (way*cos(bend) + side*sin(bend))*a.length()
	# At rest the arm hangs with the back of the hand outward; each part is turned from that to where it must point.
	var knuckles := skeleton.get_bone_rest(skeleton.find_bone("finger1" + end)).origin
	var across := skeleton.get_bone_rest(skeleton.find_bone("finger3" + end)).origin - skeleton.get_bone_rest(skeleton.find_bone("finger0" + end)).origin
	var back := across.cross(knuckles)
	back *= signf(back.x*out)
	aim_bone(upper, a, back, elbow - shoulder, Vector3.UP - palm, strength)
	aim_bone(fore, b, back, shoulder + way*far - elbow, -palm, strength)
	aim_bone(hand, knuckles, back, fingers, -palm, strength)
	for f in 4:
		for part in ["finger%d", "fingertip%d"]:
			var bone := skeleton.find_bone(part % f + end)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(Quaternion(Vector3.BACK, -out*curl*1.4), strength))

# Turns a bone whose rest points along `from` (with `from_up` above it) until it points along `to`.
func aim_bone(bone: int, from: Vector3, from_up: Vector3, to: Vector3, to_up: Vector3, strength: float) -> void:
	var turned := Basis.looking_at(to, to_up)*Basis.looking_at(from, from_up).inverse()
	var over := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var pose := (over.inverse()*turned).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(pose, strength))

# Who it is: when you hold the status key, when they need you, or when you look straight at them from close by.
func name_tag() -> void:
	var eye: Vector3 = g.camera.global_position
	var to := global_position + Vector3.UP*1.2 - eye
	var met: bool = to.length() < 7.0 and to.normalized().dot(-g.camera.global_basis.z) > 0.985
	tag.visible = s.down or met or Prefs.pressed("status")
	tag.position.y = 0.9 if s.down or s.prone else 2.0
	tag.text = s.name + ("  (down)" if s.down else "")
	tag.modulate.a = 0.8

# Where the head is, in the world (the checks measure it).
func head() -> Vector3:
	return skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin
