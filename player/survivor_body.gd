extends Node3D
# The survivor's body and how it moves: your teammates' (player/teammate.gd) and your own (player/own_body.gd).
# `s` is the record of whoever it is (net/survivor.gd): where they are, where they look, what they are doing. Model,
# textures and movements are in player/survivor/; the movements come from player/animate_survivor.gd.

const MODEL := preload("res://player/survivor/Survivor.glb")
const MOVES := preload("res://player/survivor/Survivor_anims.res")
const SPEEDS: Dictionary = preload("res://player/animate_survivor.gd").SPEEDS
const SKIN := preload("res://player/survivor.gdshader")
const Arms := preload("res://player/arms.gd")
const GAITS := ["walk", "run", "creep", "carry"]   # a foot comes down a quarter and three quarters through these
const ON_FEET := ["idle", "walk", "run", "crouch", "creep", "hold", "carry"]
const LYING := ["prone", "crawl", "down"]
const LENS := Vector3(0.094, 0.091, -0.13)  # the lamp on the chest strap, from the chest bone
const OUTFITS := ["", "drifter", "caver", "courier"]  # by player: the first has only what everyone has

var g   # island.gd
var s   # their record (net/survivor.gd)
var skeleton: Skeleton3D
var body: MeshInstance3D
var skin: ShaderMaterial
var anim := AnimationPlayer.new()
var clip := ""
var speed := 0.0                 # metres per second over the ground
var airborne := false
var lens := MeshInstance3D.new()
var facing := 0.0                # which way the feet point; the head may be turned elsewhere
var wet := 0.0
var held_up := 0.0               # 1 with a lantern in the left hand
var ground := {"_R": 0.0, "_L": 0.0}   # how much higher the ground is under each foot than under the body

# Puts the model under this node and gets its movements ready. (Also used by player/preview_teammate.gd.)
func dress(jacket: Color) -> void:
	var model := MODEL.instantiate()
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	body = model.find_children("*", "MeshInstance3D", true, false)[0]
	add_child(model)
	skin = coat(SKIN, jacket)
	body.material_override = skin
	body.extra_cull_margin = 1.0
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

# What is theirs alone, so that you know your friends by their shape in the dark: a hat and a cape, a helmet and rope,
# a scarf and a radio. Null for the first player.
func outfit(slot: int) -> MeshInstance3D:
	var who: String = OUTFITS[slot%OUTFITS.size()]
	if who == "":
		return null
	var rack: Node = preload("res://player/survivor/Outfits.glb").instantiate()
	var gear: MeshInstance3D = rack.find_child(who, true, false)
	gear.owner = null
	gear.get_parent().remove_child(gear)
	rack.free()
	var paint := ORMMaterial3D.new()
	paint.albedo_texture = preload("res://player/survivor/outfits_color.jpg")
	paint.orm_texture = preload("res://player/survivor/outfits_orm.jpg")
	paint.normal_enabled = true
	paint.normal_texture = preload("res://player/survivor/outfits_normal.jpg")
	skeleton.add_child(gear)
	gear.skeleton = NodePath("..")
	gear.material_override = paint
	gear.extra_cull_margin = 1.0
	return gear

static func coat(shader: Shader, jacket: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	for map in ["color", "normal", "orm"]:
		material.set_shader_parameter(map + "_map", load("res://player/survivor/survivor_%s.jpg" % map))
	material.set_shader_parameter("jacket", jacket)
	return material

# What they are doing, as one of the movements.
func pick() -> String:
	var moving := speed > 0.4
	if s.down:
		return "down"
	if s.climbing:
		return "climb"
	if s.riding:
		return "hang"
	if s.rafting:
		return "ride"
	if s.swimming:
		return "swim" if speed > 0.6 else "tread"
	if airborne:
		return "air"
	if s.prone:
		return "crawl" if moving else "prone"
	if s.carrying:
		return "carry" if moving else "hold"
	if s.crouched or s.doing == "help":   # down on one knee beside a friend
		return "creep" if moving else "crouch"
	if not moving:
		return "idle"
	return "run" if speed > (SPEEDS.walk + SPEEDS.run)*0.5 else "walk"

# One step of whatever they are doing. `motion` is how fast the body itself moves, in metres per second.
func move(delta: float, motion: Vector3) -> void:
	turn_body(delta)
	var want := pick()
	if want != clip:
		clip = want
		anim.play(clip, 0.45 if clip == "down" else 0.22)
	anim.advance(delta*pace(motion))
	look()
	stand_on_ground(delta)
	hold_lantern(delta)
	wet = 1.0 if s.swimming else maxf(wet - delta/90.0, 0.0)
	skin.set_shader_parameter("wet", wet)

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
	return clampf(speed/SPEEDS[clip], 0.3, 1.7)*(-1.0 if back and not s.swimming else 1.0)

# Standing still, the head turns first and the feet follow when it has gone far enough. On a tree they face the trunk.
func turn_body(delta: float) -> void:
	var goal: float = s.yaw
	if s.climbing and s.perch != null:
		var trunk: Vector3 = s.perch.trunk - s.position
		goal = atan2(-trunk.x, -trunk.z)
	elif speed < 0.4 and not s.down:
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

# ---- the ground under them ----------------------------------------------------------------------

# The movements are made for flat ground. On slopes, rocks and roots each foot goes to the ground it finds, and the
# hips come down until the lower one reaches. Someone lying down tilts with the slope.
func stand_on_ground(delta: float) -> void:
	var tilt := 0.0
	if clip in LYING:
		tilt = atan2(rise_at(-global_basis.z*0.3) - rise_at(global_basis.z*1.4), 1.7)
	skeleton.rotation.x = lerp_angle(skeleton.rotation.x, tilt, minf(delta*8.0, 1.0))
	if clip not in ON_FEET:
		return
	var feet := {}
	for end in ground:
		feet[end] = bone_place("foot" + end)
		var under: Vector3 = skeleton.global_basis*feet[end].origin
		ground[end] = lerpf(ground[end], rise_at(Vector3(under.x, 0, under.z)), minf(delta*14.0, 1.0))
	var hips := skeleton.find_bone("hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + Vector3.UP*clampf(minf(ground._R, ground._L), -0.35, 0.1))
	for end in ground:
		var ankle: Transform3D = feet[end]
		bend("thigh" + end, "shin" + end, "foot" + end, ankle.origin + Vector3.UP*ground[end], Vector3(0.2 if end == "_R" else -0.2, 0, -1), 1.0)
		turn_bone(skeleton.find_bone("foot" + end), ankle.basis, 1.0)

# How much higher (or lower) the ground is `away` from the middle of the body than where the body stands; `none` if
# there is no ground within reach.
func rise_at(away: Vector3, none := 0.0) -> float:
	var from := global_position + away + Vector3.UP*0.5
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN*1.1, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return clampf(hit.position.y - global_position.y, -0.45, 0.45) if not hit.is_empty() else none

# ---- arms and legs ------------------------------------------------------------------------------

# Their hands make the same one-off moves as yours do in your own view (player/arms.gd), on top of the movement:
# the poses are given from the eye, so they are put before this body's own eyes. `turned` and `up` are where it looks.
func use_hands(gesture: String, t: float, turned: float, up: float) -> void:
	var strength := smoothstep(0.0, 0.12, t)*smoothstep(Arms.gesture_length(gesture), Arms.gesture_length(gesture) - 0.22, t)
	for left in [false, true]:
		var pose = Arms.gesture_pose(gesture, left, t)
		if pose != null:
			pose_hand(left, pose, turned, up, strength)

func pose_hand(left: bool, pose: Array, turned: float, up: float, strength: float) -> void:
	var view := Transform3D(Basis(Vector3.UP, clampf(turned, -1.3, 1.3))*Basis(Vector3.RIGHT, clampf(up, -0.8, 0.6)), eyes())
	reach(left, view*(pose[0] as Vector3), view.basis*pose[1], view.basis*pose[2], pose[3], strength)

func hold_lantern(delta: float) -> void:
	held_up = move_toward(held_up, float(s.lantern), delta*4.0)
	if held_up > 0.0:
		pose_hand(true, Arms.mirrored(Arms.LANTERN), angle_difference(facing, s.yaw), s.pitch*0.4, smoothstep(0.0, 1.0, held_up))

# Where the handle of a lantern is in their left hand, in the world.
func left_fist() -> Vector3:
	return skeleton.to_global(bone_place("hand_L")*Vector3(0, -0.075, 0.0))

# Bends one arm so that its wrist comes to `wrist`, with the fingers and the palm facing as given.
func reach(left: bool, wrist: Vector3, fingers: Vector3, palm: Vector3, curl: float, strength: float) -> void:
	var end := "_L" if left else "_R"
	var out := -1.0 if left else 1.0
	# At rest the arm hangs with the back of the hand outward; each part is turned from that to where it must point.
	var knuckles := rest_of("finger1" + end)
	var back := (rest_of("finger3" + end) - rest_of("finger0" + end)).cross(knuckles)
	back *= signf(back.x*out)
	var elbow := bend("uparm" + end, "forearm" + end, "hand" + end, wrist, Vector3(0.75*out, -1.0, 0.35), 0.0)
	aim_bone("uparm" + end, rest_of("forearm" + end), back, elbow[1] - elbow[0], Vector3.UP - palm, strength)
	aim_bone("forearm" + end, rest_of("hand" + end), back, elbow[2] - elbow[1], -palm, strength)
	aim_bone("hand" + end, knuckles, back, fingers, -palm, strength)
	for f in 4:
		for part in ["finger%d", "fingertip%d"]:
			var bone := skeleton.find_bone(part % f + end)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(Quaternion(Vector3.BACK, -out*curl*1.4), strength))

# Bends an arm or a leg so that its end comes to `spot`, the elbow or knee pushed toward `pole`. Returns where the
# shoulder, the elbow and the wrist then are (or the hip, the knee and the ankle).
func bend(upper: String, lower: String, end: String, spot: Vector3, pole: Vector3, strength: float) -> Array:
	var a := rest_of(lower)
	var b := rest_of(end)
	var top := bone_place(upper).origin
	var way := (spot - top).normalized()
	var far := clampf(top.distance_to(spot), 0.12, a.length() + b.length() - 0.004)
	var angle := acos(clampf((a.length_squared() + far*far - b.length_squared())/(2.0*a.length()*far), -1.0, 1.0))
	var side := (pole - way*pole.dot(way)).normalized()
	var joint := top + (way*cos(angle) + side*sin(angle))*a.length()
	var tip := top + way*far
	if strength > 0.0:
		for part in [[upper, a, joint - top], [lower, b, tip - joint]]:   # turned as little as it takes, so nothing twists
			var bone := skeleton.find_bone(part[0])
			var now := bone_place(part[0]).basis
			var from: Vector3 = (now*part[1]).normalized()
			turn_bone(bone, Basis(Quaternion(from, part[2].normalized()))*now, strength)
	return [top, joint, tip]

# Turns a bone whose rest points along `from` (with `from_up` above it) until it points along `to`.
func aim_bone(name_: String, from: Vector3, from_up: Vector3, to: Vector3, to_up: Vector3, strength: float) -> void:
	turn_bone(skeleton.find_bone(name_), Basis.looking_at(to, to_up)*Basis.looking_at(from, from_up).inverse(), strength)

func turn_bone(bone: int, facing_: Basis, strength: float) -> void:
	var over := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var pose := (over.inverse()*facing_).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(pose, strength))

func rest_of(name_: String) -> Vector3:
	return skeleton.get_bone_rest(skeleton.find_bone(name_)).origin

func bone_place(name_: String) -> Transform3D:
	return skeleton.get_bone_global_pose(skeleton.find_bone(name_))

# The point between the eyes, seen from the skeleton.
func eyes() -> Vector3:
	return bone_place("head")*Vector3(0, 0.09, -0.09)

# Where the head is, in the world (the checks measure it).
func head() -> Vector3:
	return skeleton.global_transform*bone_place("head").origin
