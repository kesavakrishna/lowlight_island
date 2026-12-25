extends Node3D
# Your own arms and head motion, all in code (owner, 5 December 2026: "my own player animations first").
# A child of the camera, so its space is camera space: -Z ahead, +X right, +Y up, metres.
#
# * The arms: player/survivor/Arms.glb, the same person your teammates see (player/teammate.gd), with a torn
#   sleeve in your own colour. Posed every frame by code: a two-bone IK reach to a wrist target, a hand
#   orientation and finger curls. No animation clips. The model rests with both arms straight ahead, palms down.
# * They show only while you are doing something: climbing (each hand grips the real bark, hand over hand,
#   anchored in the world while you move), swimming (breaststroke, treading water when still), whatever your
#   hands make a sound with (MOVES: taking, building, throwing, shoving, bandaging), doors and flares, the pull-up
#   at the top of a climb, catching yourself after a hard landing, and hands up when something catches you.
# * When your nerve goes, they shake.
# * The head: bob in step with the footsteps (world/sound.gd strides), a dip on landing, a slight lean into
#   strafes, a gentle rise and fall when swimming and a small rock with each hand-hold up a tree. Scaled
#   by the Head bob setting (ui/settings.gd). island.step_world reads head_offset and roll.
#
# The shader (player/survivor.gdshader) draws the arms nearer the eye than they are, so they never sink into
# bark or rock but still look exactly where they are.

const MODEL := preload("res://player/survivor/Arms.glb")

const UPPER := 0.29
const FORE := 0.255
const SHOULDER := Vector3(0.19, -0.31, 0.1)   # the right shoulder; the left mirrors it
# How far each finger (index, middle, ring, little) is fanned out in the model, in radians toward the thumb. Closing
# the hand takes it back.
const FAN := {"i": 0.087, "m": 0.021, "r": -0.045, "p": -0.122}
const FLEX := [1.4, 1.6, 0.9]                 # how far each finger joint bends in a fist
const THUMB_HINGE := Vector3(-0.722, -0.574, 0.388)   # the axis the thumb's own joints bend round

# Holding up a lantern, in the left hand. (Given for the right one, like every pose.)
const LANTERN := [Vector3(0.27, -0.07, -0.36), Vector3(-0.28, 0.12, -0.95), Vector3(-0.3, -0.95, -0.05), 0.92, 0.85]
const HIDDEN := [Vector3(0.24, -0.85, -0.12), Vector3(0.0, -0.5, -1.0), Vector3(0.0, -1.0, 0.2), 0.3, 0.3]

var g  # island.gd
var skeleton: Skeleton3D
var body: MeshInstance3D
var bone_index := {}                # name ("fore_R") -> index
var rest := {}                      # joint of the right arm ("fore") -> where it sits on the one before
# Current pose per hand (0 right, 1 left): [wrist, fingers dir, palm dir, curl, thumb], camera space.
var hand: Array = [HIDDEN.duplicate(), HIDDEN.duplicate()]
var state := "none"
var shown := 0.0                    # seconds the arms have had nothing to do

# Gestures (one-off moves): name and time into it.
var gesture := ""
var gesture_time := 0.0

# Climbing: each hand's grip on the bark, in the world.
var grip: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var gripping: Array[bool] = [false, false]
var reach_t: Array[float] = [1.0, 1.0]
var reach_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var climb_tree = null
var climb_was := false
var last_y := 0.0
var climb_vy := 0.0
var since_grip := 0.0
const REACH_TIME := 0.085   # seconds for a hand to move to its next hold
var climb_from_y := 0.0
var climb_started: Array[bool] = [false, false]   # each hand's first hold of this climb taken

var swim_phase := 0.0
var lean_in := 0.0          # 0..1: the shoulders lean into the trunk while climbing (it is 0.5 m from the eye)
const LEAN_SHIFT := Vector3(0.0, 0.05, -0.17)
var material: ShaderMaterial
var pull := 0.6             # the shader's depth pull; off in the water, so hands below the surface stay under it
var wet := 0.0              # 1 in the water, drying slowly afterwards
var clock := 0.0
var lantern := preload("res://player/lantern.gd").new()
var ignore_pause := false   # review captures (player/capture_arms.gd) drive the game without a captured mouse

# Head motion (read by island.step_world).
var head_offset := Vector3.ZERO
var roll := 0.0
var bob := Vector2.ZERO
var dip := 0.0
var dip_speed := 0.0
var roll_kick := 0.0
var lean := 0.0
var step_count := 0
var last_stride := 0.0
var walk_phase := 0.0             # 0 as your right foot lands, 0.5 as the left one does (player/own_body.gd keeps in step)
var was_on_floor := true
var fall_speed := 0.0

func setup(game) -> void:
	g = game
	name = "Arms"
	var model: Node3D = MODEL.instantiate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	body = model.find_children("*", "MeshInstance3D", true, false)[0]
	material = ShaderMaterial.new()
	material.shader = preload("res://player/survivor.gdshader")
	for map in ["color", "normal", "orm"]:
		material.set_shader_parameter(map + "_map", load("res://player/survivor/arms_%s.jpg" % map))
	material.set_shader_parameter("pull", pull)
	wear(g.me.jacket())
	body.material_override = material
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.extra_cull_margin = 4.0
	for i in range(skeleton.get_bone_count()):
		var bone := skeleton.get_bone_name(i)
		bone_index[bone] = i
		if bone.ends_with("_R"):
			rest[bone.trim_suffix("_R")] = skeleton.get_bone_rest(i).origin
	if g.story != null:
		g.add_child(lantern)
		lantern.setup(g, true)
	visible = false

func wear(jacket: Color) -> void:
	material.set_shader_parameter("jacket", jacket)

# ---------------------------------------------------------------- posing

static func aim(forward: Vector3, up: Vector3) -> Basis:
	var f := forward.normalized()
	var u := up - f*up.dot(f)
	if u.length_squared() < 1e-5:
		u = Vector3.UP - f*f.y
		if u.length_squared() < 1e-5:
			u = Vector3.BACK
	return Basis.looking_at(f, u.normalized())

# Bone transforms (camera space) for one arm reaching its wrist to `pose`.
func solve(side: int, pose: Array) -> Dictionary:
	var m := Vector3(side, 1, 1)
	var shoulder := SHOULDER + LEAN_SHIFT*lean_in
	var target: Vector3 = (pose[0] - shoulder*m)*m
	var f: Vector3 = (pose[1]*m).normalized()
	var p: Vector3 = pose[2]*m
	var curl: float = pose[3]
	var thumb: float = pose[4]
	var hand_basis := aim(f, -p)
	# Two-bone IK, the elbow out, down and a little back.
	var d := clampf(target.length(), 0.1, UPPER + FORE - 0.003)
	var dir := target.normalized() if target.length_squared() > 1e-6 else Vector3.FORWARD
	var pole := Vector3(0.75, -1.0, 0.35)
	var perp := (pole - dir*pole.dot(dir)).normalized()
	var cos_a := clampf((UPPER*UPPER + d*d - FORE*FORE)/(2.0*UPPER*d), -1.0, 1.0)
	var elbow := dir*UPPER*cos_a + perp*UPPER*sqrt(1.0 - cos_a*cos_a)
	var wrist := dir*d
	var out := {}
	out["upper"] = Transform3D(aim(elbow, hand_basis.y + Vector3.UP), Vector3.ZERO)
	out["fore"] = Transform3D(aim(wrist - elbow, hand_basis.y), elbow)
	var h := Transform3D(hand_basis, wrist)
	out["hand"] = h
	var t1 := h*Transform3D(Basis(Vector3(0, 0, 1), thumb*0.95)*Basis(Vector3.UP, -thumb*0.45), rest["t1"])
	var t2 := t1*Transform3D(Basis(THUMB_HINGE.normalized(), thumb*0.55), rest["t2"])
	out["t1"] = t1
	out["t2"] = t2
	out["t3"] = t2*Transform3D(Basis(THUMB_HINGE.normalized(), thumb*0.75), rest["t3"])
	var n := 0
	for k in FAN:
		var c := curl*(1.0 + 0.07*n)
		var hinge := Vector3.RIGHT.rotated(Vector3.UP, FAN[k])
		var f1 := h*Transform3D(Basis(Vector3.UP, -FAN[k]*curl)*Basis(hinge, -c*FLEX[0]), rest[k + "1"])
		var f2 := f1*Transform3D(Basis(hinge, -c*FLEX[1]), rest[k + "2"])
		out[k + "1"] = f1
		out[k + "2"] = f2
		out[k + "3"] = f2*Transform3D(Basis(hinge, -c*FLEX[2]), rest[k + "3"])
		n += 1
	# To camera space (the left arm is the right one mirrored).
	var flip := Basis.from_scale(m)
	var origin := shoulder*m
	for key in out:
		var t: Transform3D = out[key]
		out[key] = Transform3D(flip*t.basis*flip, origin + t.origin*m)
	return out

func apply_pose() -> void:
	for side in [1, -1]:
		var end := "_R" if side == 1 else "_L"
		var bones := solve(side, hand[0 if side == 1 else 1])
		for key in bones:
			var i: int = bone_index[key + end]
			var up := skeleton.get_bone_name(skeleton.get_bone_parent(i)).trim_suffix(end)
			var local: Transform3D = bones[key]
			if up in bones:
				local = (bones[up] as Transform3D).affine_inverse()*local
			skeleton.set_bone_pose_position(i, local.origin)
			skeleton.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())

static func P(pos: Vector3, fingers: Vector3, palm: Vector3, curl := 0.2, thumb := 0.3) -> Array:
	return [pos, fingers.normalized(), palm.normalized(), curl, thumb]

static func mirrored(pose: Array) -> Array:
	var m := Vector3(-1, 1, 1)
	return [pose[0]*m, pose[1]*m, pose[2]*m, pose[3], pose[4]]

# Part of the way round from one direction to another. (Vector3.slerp complains when they are nearly the same.)
static func turned(a: Vector3, b: Vector3, t: float) -> Vector3:
	var between := a.lerp(b, t)
	return between.normalized() if between.length_squared() > 0.0001 else b

static func blend(a: Array, b: Array, t: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], t), turned(a[1], b[1], t), turned(a[2], b[2], t),
		lerpf(a[3], b[3], t), lerpf(a[4], b[4], t)]

# Every one-off move, in the order that co-op sends them (net/coop.gd): teammates' bodies make the same moves.
const GESTURES := ["", "grab", "place", "take", "throw", "shove", "push", "pry", "wrap", "snap", "raise", "land", "mantle", "help", "rub"]
# What your hands do when they make one of world/sound.gd's action sounds.
const MOVES := {"planks": "grab", "metal": "grab", "hammer": "place", "throw": "throw", "shove": "shove",
	"take": "take", "bandage": "wrap", "glow_stick": "snap", "pry": "pry", "lantern": "take", "lantern_out": "take", "smoke_pot": "place", "herbs": "rub"}

func did(sound: String) -> void:
	if sound in MOVES:
		play(MOVES[sound])

# One-off moves: [time, pose or null (lowered)]. Both hands do the same, mirrored, unless `left` says otherwise.
static func gesture_keys(gesture_name: String, left: bool) -> Array:
	match gesture_name:
		"grab":  # picking up planks with both hands
			var down := P(Vector3(0.14, -0.25, -0.5), Vector3(0, -0.7, -0.7), Vector3(0, -1, 0.15), 0.08, 0.15)
			var hold := P(Vector3(0.13, -0.28, -0.52), Vector3(0, -0.6, -0.8), Vector3(0, -1, 0.15), 0.7, 0.7)
			var lift := P(Vector3(0.17, -0.19, -0.4), Vector3(0, -0.2, -1), Vector3(-0.3, -1, 0), 0.7, 0.7)
			return [[0.0, null], [0.26, down], [0.4, hold], [0.62, lift], [0.95, null]]
		"place":  # setting a plank or a door down and pressing it in
			var reach := P(Vector3(0.14, -0.2, -0.5), Vector3(0, -0.2, -1), Vector3(0, -1, 0.1), 0.25, 0.3)
			var press := P(Vector3(0.14, -0.25, -0.56), Vector3(0, -0.3, -1), Vector3(0, -1, 0.2), 0.2, 0.25)
			return [[0.0, null], [0.28, reach], [0.48, press], [0.85, null]]
		"take":  # one hand goes out and closes on something small
			if left:
				return [[0.0, null], [0.9, null]]
			var out := P(Vector3(0.09, -0.17, -0.5), Vector3(-0.15, -0.3, -1), Vector3(-0.5, -1, 0), 0.12, 0.1)
			var close := P(Vector3(0.08, -0.18, -0.53), Vector3(-0.15, -0.3, -1), Vector3(-0.5, -1, 0), 0.62, 0.75)
			var back := P(Vector3(0.16, -0.24, -0.34), Vector3(-0.35, 0.1, -1), Vector3(-0.8, -0.5, 0.3), 0.62, 0.75)
			return [[0.0, null], [0.24, out], [0.38, close], [0.62, back], [0.9, null]]
		"throw":
			if left:  # the free hand comes forward for balance
				var forward := P(Vector3(0.2, -0.22, -0.45), Vector3(0, -0.2, -1), Vector3(0.3, -1, 0), 0.35, 0.3)
				return [[0.0, null], [0.24, forward], [0.42, forward], [0.8, null]]
			var wind := P(Vector3(0.27, -0.12, 0.0), Vector3(0, 0.7, 0.6), Vector3(0, 0, -1), 0.7, 0.7)
			var release := P(Vector3(0.1, -0.1, -0.58), Vector3(0, 0.15, -1), Vector3(0, -1, 0), 0.05, 0.2)
			return [[0.0, null], [0.22, wind], [0.36, release], [0.8, null]]
		"shove":  # both palms, hard
			var gather := P(Vector3(0.15, -0.2, -0.26), Vector3(-0.1, 1, -0.1), Vector3(0, 0.1, -1), 0.2, 0.25)
			var thrust := P(Vector3(0.12, -0.13, -0.6), Vector3(0.12, 1, 0.15), Vector3(0, 0, -1), 0.06, 0.1)
			return [[0.0, gather], [0.12, thrust], [0.24, thrust], [0.6, null]]
		"push":  # a door, with one palm
			if left:
				return [[0.0, null], [0.75, null]]
			var palm := P(Vector3(0.1, -0.12, -0.42), Vector3(-0.1, 1, -0.05), Vector3(0, 0, -1), 0.12, 0.15)
			var through := P(Vector3(0.1, -0.12, -0.58), Vector3(-0.1, 1, 0.1), Vector3(0, 0, -1), 0.06, 0.1)
			return [[0.0, null], [0.18, palm], [0.42, through], [0.75, null]]
		"pry":  # both hands round something that won't come loose
			var grab := P(Vector3(0.07, -0.18, -0.5), Vector3(-0.5, 0.1, -1), Vector3(-0.2, -1, 0.1), 0.8, 0.8)
			var pull := P(Vector3(0.09, -0.22, -0.36), Vector3(-0.5, 0.2, -1), Vector3(-0.2, -1, 0.1), 0.85, 0.85)
			return [[0.0, null], [0.2, grab], [0.36, pull], [0.5, grab], [0.68, pull], [0.8, grab], [0.95, pull], [1.25, null]]
		"wrap":  # a bandage round the left forearm
			if left:
				var held := P(Vector3(-0.02, -0.2, -0.42), Vector3(-0.85, 0.35, -0.5), Vector3(0.1, -1, -0.2), 0.35, 0.35)
				return [[0.0, null], [0.3, held], [1.7, held], [2.0, null]]
			var keys := [[0.0, null]]
			for turn in range(9):
				var a := TAU*turn/4.0
				keys.append([0.3 + turn*0.16, P(Vector3(0.05, -0.2 + 0.07*cos(a), -0.42 + 0.08*sin(a)), Vector3(-0.8, -0.3*cos(a), -0.6), Vector3(0, -cos(a), -sin(a) - 0.01), 0.6, 0.7)])
			keys.append([2.0, null])
			return keys
		"snap":  # a glow stick, broken between two fists and let go
			var ready := P(Vector3(0.055, -0.17, -0.42), Vector3(-0.35, 0.45, -1), Vector3(-1, -0.4, 0.2), 0.85, 0.75)
			var broken := P(Vector3(0.07, -0.19, -0.44), Vector3(-0.1, 0.05, -1), Vector3(-0.9, -0.7, 0.2), 0.85, 0.75)
			if left:
				return [[0.0, null], [0.24, ready], [0.36, broken], [0.7, null]]
			var drop := P(Vector3(0.09, -0.24, -0.5), Vector3(0, -0.4, -1), Vector3(0, -1, 0), 0.1, 0.1)
			return [[0.0, null], [0.24, ready], [0.36, broken], [0.6, drop], [0.95, null]]
		"raise":  # a flare, held up at arm's length
			if left:
				return [[0.0, null], [1.6, null]]
			var high := P(Vector3(0.17, 0.06, -0.42), Vector3(-0.15, 1, -0.15), Vector3(-0.6, 0, -1), 0.8, 0.8)
			return [[0.0, null], [0.22, high], [1.2, high], [1.6, null]]
		"rub":  # bitter leaves, crushed into the sleeve and then the chest
			if left:
				var held := P(Vector3(-0.02, -0.21, -0.42), Vector3(-0.85, 0.3, -0.5), Vector3(0.1, -1, -0.2), 0.35, 0.35)
				return [[0.0, null], [0.28, held], [1.35, held], [1.7, null]]
			var keys := [[0.0, null]]
			for stroke in 5:
				keys.append([0.3 + stroke*0.2, P(Vector3(-0.1 if stroke % 2 == 0 else 0.1, -0.16, -0.42 if stroke % 2 == 0 else -0.36), Vector3(-0.85, 0.1, -0.6), Vector3(0, -1, -0.15), 0.45, 0.5)])
			keys.append([1.45, P(Vector3(0.02, -0.26, -0.24), Vector3(-0.9, 0.2, -0.3), Vector3(0, -0.1, 1), 0.3, 0.4)])
			keys.append([1.9, null])
			return keys
		"help":  # getting a friend back on their feet
			var hold := P(Vector3(0.15, -0.3, -0.52), Vector3(-0.1, -0.5, -1), Vector3(-0.8, -0.5, 0), 0.4, 0.4)
			var heave := P(Vector3(0.16, -0.24, -0.46), Vector3(-0.1, -0.2, -1), Vector3(-0.8, -0.5, 0), 0.55, 0.5)
			return [[0.0, null], [0.3, hold], [0.9, heave], [1.3, hold], [1.9, heave], [2.3, heave], [2.7, null]]
		"land":  # catching yourself after a hard landing
			var out := P(Vector3(0.22, -0.24, -0.44), Vector3(0.25, -0.2, -1), Vector3(0, -1, 0.1), 0.12, 0.2)
			return [[0.0, null], [0.1, out], [0.22, out], [0.6, null]]
		"mantle":  # the pull-up at the top of a climb: palms press down on the branch
			var over := P(Vector3(0.17, -0.14, -0.46), Vector3(0, -0.2, -1), Vector3(0, -1, 0), 0.35, 0.3)
			var push := P(Vector3(0.17, -0.28, -0.42), Vector3(0, -0.4, -1), Vector3(0, -1, 0.1), 0.25, 0.25)
			return [[0.0, over], [0.24, push], [0.62, null]]
	return [[0.0, null]]

static func gesture_pose(gesture_name: String, left: bool, t: float):
	var keys := gesture_keys(gesture_name, left)
	if t >= keys.back()[0]:
		return null
	for k in range(keys.size() - 1):
		var a: Array = keys[k]
		var b: Array = keys[k + 1]
		if t <= b[0]:
			if a[1] == null and b[1] == null:
				return null
			var u := smoothstep(0.0, 1.0, (t - a[0])/maxf(b[0] - a[0], 0.001))
			var pa = a[1] if a[1] != null else HIDDEN
			var pb = b[1] if b[1] != null else HIDDEN
			var pose := blend(pa, pb, u)
			return mirrored(pose) if left else pose
	return null

static func gesture_length(gesture_name: String) -> float:
	return gesture_keys(gesture_name, false).back()[0]

func play(gesture_name: String) -> void:
	gesture = gesture_name
	gesture_time = 0.0

# ---------------------------------------------------------------- per step (from island.step_world)

func step(delta: float, move: Vector3) -> void:
	var player: CharacterBody3D = g.player
	var climbing: bool = not g.climb_path.is_empty()
	var swimming: bool = g.water.swimming
	var on_floor := player.is_on_floor()
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	clock += delta
	var helping: bool = g.coop != null and g.coop.revive_target != null
	if helping and gesture != "help":
		play("help")
	elif gesture == "help" and not helping:
		gesture = ""
	# Landing.
	if climbing or swimming:
		fall_speed = 0.0
	elif not on_floor:
		fall_speed = maxf(fall_speed, -player.velocity.y)
	elif not was_on_floor:
		if fall_speed > 3.0:
			dip_speed -= minf(fall_speed*0.08, 1.0)
		if fall_speed > 7.5 and gesture == "":
			play("land")
		fall_speed = 0.0
	was_on_floor = on_floor or climbing or swimming
	# Bob in step with the footsteps: lowest as each foot lands (world/sound.gd counts the strides).
	var bob_target := Vector2.ZERO
	var stride: float = g.sound.stride_left
	if stride > last_stride + 0.3:
		step_count += 1
	last_stride = stride
	if on_floor and not climbing and not swimming and flat > 0.3:
		var length := clampf(0.9 + flat*0.22, 1.1, 2.6)
		var u := 1.0 - clampf(stride/length, 0.0, 1.0)
		walk_phase = 0.5*(u + step_count % 2)
		var amount := clampf(flat/3.6, 0.0, 1.0)*(0.012 if g.crouched else 0.026) + clampf((flat - 4.0)/3.0, 0.0, 1.0)*0.02
		bob_target.y = -0.5*amount*cos(TAU*u)
		bob_target.x = amount*0.55*sin(PI*u)*(1.0 if step_count % 2 == 0 else -1.0)
	elif swimming:
		bob_target.y = 0.028*sin(clock*1.7)
		bob_target.x = 0.012*sin(clock*0.85)
	elif on_floor and not climbing:
		bob_target.y = 0.0035*sin(clock*1.35)  # breathing while standing still
	bob = bob.lerp(bob_target, 1.0 - exp(-delta*14.0))
	# The landing dip springs back.
	dip_speed += (-dip*150.0 - dip_speed*15.0)*delta
	dip += dip_speed*delta
	dip = clampf(dip, -0.18, 0.05)
	# Lean into strafes; a small rock with each hand-hold up a tree; a sway in the water.
	var lean_target := -move.x*0.016 if on_floor and not climbing else 0.0
	if swimming:
		lean_target = 0.012*sin(clock*1.1)
	lean = lerpf(lean, lean_target, 1.0 - exp(-delta*6.0))
	roll_kick = lerpf(roll_kick, 0.0, 1.0 - exp(-delta*7.0))
	var strength: float = g.settings.head_bob
	head_offset = Vector3(bob.x, bob.y + dip, 0.0)*strength
	roll = (lean + roll_kick)*strength

# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if g == null or skeleton == null:
		return
	if not g.started or (not g.ended and not ignore_pause and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		return  # paused: the hands hold still
	var camera: Camera3D = g.camera
	var player: CharacterBody3D = g.player
	var climbing: bool = not g.climb_path.is_empty()
	if gesture != "":
		gesture_time += delta
		if gesture_time > gesture_length(gesture):
			gesture = ""
	# The pull-up when a climb ends on a branch.
	if climb_was and not climbing:
		if g.player.position.y > climb_from_y + 1.0 and g.perch != null:
			play("mantle")
		gripping[0] = false
		gripping[1] = false
	climb_was = climbing
	var targets: Array = [HIDDEN, mirrored(HIDDEN)]
	var rate := 12.0
	if g.ended and g.kill_creature != null:
		state = "guard"
		var guard := P(Vector3(0.12, -0.1, -0.34), Vector3(0.05, 1.0, -0.25), Vector3(0, 0.1, -1), 0.3, 0.35)
		targets = [guard, mirrored(guard)]
		rate = 9.0
	elif climbing:
		state = "climb"
		targets = climb(delta, camera, player)
		rate = 40.0
	elif g.me.riding:
		state = "ride"
		targets = [hold_bar(1), hold_bar(-1)]
		rate = 40.0
	elif g.water.swimming and not g.floaters.rafting:
		state = "swim"
		targets = swim(delta, player)
		rate = 10.0
	elif gesture != "":
		state = gesture
		var r = gesture_pose(gesture, false, gesture_time)
		var l = gesture_pose(gesture, true, gesture_time)
		targets = [r if r != null else HIDDEN, l if l != null else mirrored(HIDDEN)]
		rate = 22.0
	else:
		state = "none"
	# The lantern stays up in the left hand while the right one does something. It takes both to do more.
	var lit: bool = g.me.lantern and not g.ended and (gesture == "" or gesture_pose(gesture, true, gesture_time) == null)
	if lit:
		targets[1] = mirrored(LANTERN)
	lean_in = move_toward(lean_in, 1.0 if state == "climb" else 0.0, delta*3.0)
	var want := 1.0 if state == "swim" else 0.6
	if want != pull:
		pull = move_toward(pull, want, delta*2.0)
		material.set_shader_parameter("pull", pull)
	wet = 1.0 if state == "swim" else maxf(wet - delta/90.0, 0.0)
	material.set_shader_parameter("wet", wet)
	var k := 1.0 - exp(-delta*rate)
	var shiver := smoothstep(0.55, 0.1, g.nerve)*0.0045
	for i in range(2):
		hand[i] = blend(hand[i], targets[i], k)
		hand[i][0] += Vector3(sin(clock*41.0 + i*2.0), sin(clock*53.0 + i), 0.0)*shiver
	shown = 0.0 if state != "none" else shown + delta
	var lowered: bool = (hand[0][0] as Vector3).y < -0.72 and (hand[1][0] as Vector3).y < -0.72
	visible = lit or not (state == "none" and lowered and shown > 0.2)
	if visible:
		apply_pose()
	lantern.visible = g.me.lantern and not g.ended
	if lantern.visible:
		lantern.in_hand(lit)
		lantern.hang(skeleton.global_transform*skeleton.get_bone_global_pose(bone_index["hand_L"])*Vector3(0, -0.02, -0.075), camera.global_rotation.y, delta)

# A hand on the bar of the old cable's pulley (story/zipline.gd).
func hold_bar(side: int) -> Array:
	var at: Vector3 = g.camera.to_local(g.story.zipline.pulley.to_global(Vector3(side*-0.13, -0.33, 0)))
	var up: Vector3 = g.camera.global_basis.inverse()*Vector3.UP
	var ahead: Vector3 = g.camera.global_basis.inverse()*g.story.zipline.direction()
	if at.z > 0.1 or at.y > 0.2:   # you are looking back or down: they are out of your sight
		return HIDDEN if side == 1 else mirrored(HIDDEN)
	return P(at-up*0.03-ahead*0.05, up*0.55+ahead, up*-0.9+ahead*0.35, 0.95, 0.85)

# Hand over hand up (or down) the bark. Each hand holds its grip in the world while you move; when a
# hold drops too far below (or rises too far above, climbing down) or out of reach, that hand lets go
# and reaches for a new one, never both at once.
func climb(delta: float, camera: Camera3D, player: CharacterBody3D) -> Array:
	if g.perch != null:
		climb_tree = g.perch
	var y := player.position.y
	if not climb_was:
		climb_started = [false, false]
		gripping[0] = false
		gripping[1] = false
		reach_t[0] = 1.0
		reach_t[1] = 1.0
		climb_from_y = y
		last_y = y
		climb_vy = 0.0
		since_grip = 0.0
	climb_vy = lerpf(climb_vy, (y - last_y)/maxf(delta, 0.001), 0.25)
	last_y = y
	since_grip += delta
	var view := camera.global_transform.affine_inverse()
	var eye := camera.global_position
	var going := 1 if climb_vy > 0.3 else (-1 if climb_vy < -0.3 else 0)
	# Grab where needed: first hold for each hand, or the worst-placed hold once no hand is moving.
	var reaching := reach_t[0] < 1.0 or reach_t[1] < 1.0
	for i in range(2):
		if not gripping[i] and reach_t[i] >= 1.0 and (i == 0 or gripping[0] or reach_t[0] < 1.0 or since_grip > 0.08):
			reaching = start_reach(i, eye, -0.05 if i == 0 else -0.32, not climb_started[i]) or reaching
	if not reaching and since_grip > 0.02:
		var worst := -1
		var worst_score := 0.0
		for i in range(2):
			var c: Vector3 = view*grip[i]
			var shoulder := (SHOULDER + LEAN_SHIFT*lean_in)*Vector3(1 if i == 0 else -1, 1, 1)
			var score := 0.0
			if going > 0:
				score = -0.62 - c.y
			elif going < 0:
				score = c.y - 0.12
			score = maxf(score, c.distance_to(shoulder) - 0.6)
			if score > worst_score:
				worst_score = score
				worst = i
		if worst >= 0:
			start_reach(worst, eye, 0.22 if going > 0 else (-0.5 if going < 0 else -0.15), false)
	var out := []
	for i in range(2):
		var side := 1 if i == 0 else -1
		var shoulder := (SHOULDER + LEAN_SHIFT*lean_in)*Vector3(side, 1, 1)
		if not gripping[i] and reach_t[i] >= 1.0:  # no hold in reach yet (still coming in from the foot of the tree)
			out.append(HIDDEN if side == 1 else mirrored(HIDDEN))
			continue
		var world := grip[i]
		var open := 0.0
		if reach_t[i] < 1.0:
			reach_t[i] = minf(reach_t[i] + delta/REACH_TIME, 1.0)
			var u := smoothstep(0.0, 1.0, reach_t[i])
			var away := eye - grip[i]
			away.y = 0.0
			world = reach_from[i].lerp(grip[i], u) + away.normalized()*0.07*sin(PI*u) + Vector3.UP*0.03*sin(PI*u)
			open = sin(PI*u)
			if reach_t[i] >= 1.0:
				gripping[i] = true
				roll_kick += 0.012*side
		var toward := trunk_centre(grip[i]) - grip[i]
		toward.y = 0.0
		toward = toward.normalized() if toward.length_squared() > 1e-6 else -camera.global_basis.z
		var right := camera.global_basis.x
		var fingers := (Vector3.UP + toward*0.15 - right*side*0.22).normalized()
		var c := view*world
		var pose := P(c - (view.basis*toward)*0.035 - (view.basis*fingers)*0.05, view.basis*fingers, view.basis*toward,
			lerpf(0.55, 0.12, open), lerpf(0.6, 0.25, open))
		# A hand never stretches past the arm's length; a hold that has slipped out of reach is let go.
		var wrist: Vector3 = pose[0]
		if wrist.distance_to(shoulder) > UPPER + FORE:
			pose[0] = shoulder + (wrist - shoulder).limit_length(UPPER + FORE)
			if reach_t[i] >= 1.0 and wrist.distance_to(shoulder) > UPPER + FORE + 0.14:
				gripping[i] = false
		if c.z > -0.12:  # the trunk is behind you: keep that hand down until it comes round
			pose = HIDDEN if side == 1 else mirrored(HIDDEN)
		out.append(pose)
	return out

# Reach for a new hold; false (and nothing changes) when the bark there is out of reach.
func start_reach(i: int, eye: Vector3, height: float, first: bool) -> bool:
	var side := 1 if i == 0 else -1
	# The highest (or, climbing down, lowest) hold the arm can reach, trying 12 cm steps back toward the shoulder.
	var shoulder := (SHOULDER + LEAN_SHIFT*lean_in)*Vector3(side, 1, 1)
	# Aimed where the body will be when the hand lands (the climb is quick: 3.8 m/s).
	var lead := Vector3.UP*climb_vy*REACH_TIME
	var view: Transform3D = g.camera.global_transform.translated(lead).affine_inverse()
	eye += lead
	var hold := Vector3.ZERO
	var found := false
	for k in range(5):
		var y := eye.y + height - signf(height + 0.26)*0.12*k
		hold = bark_point(y, side, eye)
		if (view*hold).distance_to(shoulder) <= UPPER + FORE + 0.06:
			found = true
			break
	if not found:
		return false
	reach_from[i] = grip[i] if gripping[i] else g.camera.global_transform*(HIDDEN[0]*Vector3(side, 1, 1))
	if first:
		reach_from[i] = g.camera.global_transform*Vector3(0.2*side, -0.45, -0.3)
	climb_started[i] = true
	grip[i] = hold
	gripping[i] = false
	reach_t[i] = 0.0
	since_grip = 0.0
	return true

func trunk_centre(p: Vector3) -> Vector3:
	if climb_tree != null and g.skeletons.has(climb_tree.kind):
		var at: Array = g.trunk_at(climb_tree, p.y)
		return at[0]
	if climb_tree != null:
		return Vector3(climb_tree.trunk.x, p.y, climb_tree.trunk.z)
	return p + (-g.camera.global_basis.z)*0.3

# A point on the bark at height y, beside the body on that hand's side.
func bark_point(y: float, side: int, eye: Vector3) -> Vector3:
	var right: Vector3 = g.camera.global_basis.x
	right.y = 0.0
	right = right.normalized()
	if climb_tree != null and g.skeletons.has(climb_tree.kind):
		var at: Array = g.trunk_at(climb_tree, y)
		var centre: Vector3 = at[0]
		var radius: float = at[1]
		var radial := Vector3(eye.x - centre.x, 0.0, eye.z - centre.z)
		radial = radial.normalized() if radial.length_squared() > 1e-6 else -right.cross(Vector3.UP)
		var d := radial*radius + right*side*minf(0.17, radius*0.8)
		d.y = 0.0
		return Vector3(centre.x, y, centre.z) + d.normalized()*radius
	# No trunk profile (the treehouse ladder): feel for the wood straight ahead.
	var ahead: Vector3 = -g.camera.global_basis.z
	if climb_tree != null:
		ahead = Vector3(climb_tree.trunk.x - eye.x, 0.0, climb_tree.trunk.z - eye.z)
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length_squared() > 1e-6 else Vector3.FORWARD
	var from := Vector3(eye.x, y, eye.z) + right*side*0.17
	var query := PhysicsRayQueryParameters3D.create(from, from + ahead*1.2, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else from + ahead*0.45

# Breaststroke while moving; slow sculling to tread water when still.
func swim(delta: float, player: CharacterBody3D) -> Array:
	var moving := Vector2(player.velocity.x, player.velocity.z).length() > 0.5
	var out := []
	if moving:
		swim_phase = fmod(swim_phase + delta*0.8, 1.0)
		var keys := [
			[0.0, P(Vector3(0.06, -0.3, -0.34), Vector3(0, 0.1, -1), Vector3(0.2, -1, 0), 0.1, 0.15)],
			[0.35, P(Vector3(0.07, -0.25, -0.6), Vector3(0, 0.0, -1), Vector3(0.75, -0.6, 0), 0.05, 0.1)],
			[0.62, P(Vector3(0.36, -0.32, -0.44), Vector3(0.6, -0.1, -0.8), Vector3(0.3, -0.3, 0.9), 0.12, 0.15)],
			[0.85, P(Vector3(0.16, -0.36, -0.32), Vector3(-0.3, 0.1, -1), Vector3(-0.6, 0.4, 0.5), 0.2, 0.2)],
			[1.0, P(Vector3(0.06, -0.3, -0.34), Vector3(0, 0.1, -1), Vector3(0.2, -1, 0), 0.1, 0.15)],
		]
		var pose: Array = keys[0][1]
		for k in range(keys.size() - 1):
			if swim_phase <= keys[k + 1][0]:
				var u: float = smoothstep(0.0, 1.0, (swim_phase - keys[k][0])/(keys[k + 1][0] - keys[k][0]))
				pose = blend(keys[k][1], keys[k + 1][1], u)
				break
		out = [pose, mirrored(pose)]
	else:
		for side in [1, -1]:
			var t := clock*2.2 + (0.0 if side == 1 else PI)
			var pose := P(Vector3(0.22 + 0.05*sin(t), -0.38 + 0.015*cos(t), -0.44), Vector3(0.2, -0.1, -1),
				Vector3(0.45*cos(t), -1, 0), 0.15, 0.2)
			out.append(pose if side == 1 else mirrored(pose))
	return out
