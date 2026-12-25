extends "res://player/survivor_body.gd"
# A teammate's body in this game (co-op, net/coop.gd): someone who has slept rough for days, in the same jacket as the
# hands you see yourself (player/arms.gd). It is drawn from the record their own game sends. Here is what only a teammate
# has: a lamp that lights your game too, a raft, the battery in both arms, a name, and steps you can hear.

const Prefs := preload("res://ui/prefs.gd")

var raft: Node3D
var load_: Node3D                # the lighthouse battery, in both arms
var lamp := SpotLight3D.new()
var lantern := preload("res://player/lantern.gd").new()
var tag := Label3D.new()
var feet := AudioStreamPlayer3D.new()
var doing := ""                  # what their hands are busy with, and for how long
var doing_time := 0.0

func setup(game, record) -> void:
	g = game
	s = record
	name = "Avatar%d" % s.peer
	g.add_child(self)
	facing = s.yaw
	dress(s.jacket())
	for part in [body, outfit(s.slot)]:
		if part != null:
			part.layers |= g.props.LAMP_BLOCKER  # a lantern throws their shadow on the wall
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
	if g.story != null:
		g.add_child(lantern)
		lantern.setup(g, false)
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

func step(delta: float) -> void:
	visible = not s.escaped and not s.away
	var before := position
	position = position.lerp(s.position, minf(delta*14.0, 1.0))
	if position.distance_to(s.position) > 6.0:
		position = s.position
	var motion := (position - before)/maxf(delta, 0.001)
	speed = s.speed
	airborne = absf(motion.y) > 1.5 and rise_at(Vector3.ZERO, -1.0) < -0.3
	var was := fposmod(through() + 0.25, 0.5) if clip != "" else 0.0
	move(delta, motion)
	if clip in GAITS and absf(fposmod(through() + 0.25, 0.5) - was) > 0.25:
		g.sound.step_of(feet, s)
	busy_hands(delta)
	raft.visible = s.rafting
	raft.rotation.y = s.raft_yaw - rotation.y
	load_.visible = s.carrying
	lantern.visible = visible and s.lantern
	if lantern.visible:
		lantern.hang(left_fist(), rotation.y, delta)
	lamp.visible = s.light and not s.lantern and not s.down
	lens.visible = lamp.visible
	lamp.global_position = lens.global_position
	lamp.global_rotation = Vector3(s.pitch, s.yaw, 0)
	name_tag()

func busy_hands(delta: float) -> void:
	if s.doing != "" and s.doing != doing:
		doing = s.doing
		doing_time = 0.0
	if doing == "":
		return
	doing_time += delta
	if clip not in ["down", "climb", "swim", "tread", "hang"]:
		use_hands(doing, doing_time, angle_difference(facing, s.yaw), s.pitch)
	if doing_time > Arms.gesture_length(doing):
		doing = ""

# Who it is: when you hold the status key, when they need you, or when you look straight at them from close by.
func name_tag() -> void:
	var eye: Vector3 = g.camera.global_position
	var to := global_position + Vector3.UP*1.2 - eye
	var met: bool = to.length() < 7.0 and to.normalized().dot(-g.camera.global_basis.z) > 0.985
	tag.visible = s.down or met or Prefs.pressed("status")
	tag.position.y = 0.9 if s.down or s.prone else 2.0
	tag.text = s.name + ("  (down)" if s.down else "")
	tag.modulate.a = 0.8
