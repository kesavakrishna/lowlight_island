extends Node3D
# First-person bare arms and head motion, all in code (owner, 5 December 2026: "my own player animations
# first"). A child of the camera, so its space is camera space: -Z ahead, +X right, +Y up, metres.
#
# * The arms: one skinned mesh (creatures/creature_kit.gd, the creatures' own builder), two arms of
#   upper arm, forearm, hand, two-bone thumb and four two-bone fingers. Posed every frame by code: a
#   two-bone IK reach to a wrist target, a hand orientation and finger curls. No animation clips.
# * They show only while you are doing something: climbing (each hand grips the real bark, hand over hand,
#   anchored in the world while you move), swimming (breaststroke, treading water when still), picking up
#   planks, building, throwing a decoy, the pull-up at the top of a climb, catching yourself after a hard
#   landing, and hands up when something catches you.
# * The head: bob in step with the footsteps (world/sound.gd strides), a dip on landing, a slight lean into
#   strafes, a gentle rise and fall when swimming and a small rock with each hand-hold up a tree. Scaled
#   by the Head bob setting (ui/settings.gd). island.step_world reads head_offset and roll.
#
# The shader (player/arms.gdshader) draws the arms nearer the eye than they are, so they never sink into
# bark or rock but still look exactly where they are.

const Kit := preload("res://creatures/creature_kit.gd")

const UPPER := 0.29
const FORE := 0.255
const SHOULDER := Vector3(0.19, -0.31, 0.1)   # the right shoulder; the left mirrors it
# Rest geometry of the right arm: shoulder at the origin, along -Z, palm down, thumb toward -X.
const ELBOW := Vector3(0.0, 0.0, -0.29)
const WRIST := Vector3(0.0, 0.0, -0.545)
const KNUCKLES := Vector3(0.0, 0.0, -0.632)
# finger: [knuckle, first segment, second segment, radius, spread (rad)]
const FINGERS := {
	"i": [Vector3(-0.0285, 0.001, -0.632), 0.042, 0.040, 0.0094, -0.07],
	"m": [Vector3(-0.0095, 0.002, -0.636), 0.047, 0.044, 0.0099, -0.02],
	"r": [Vector3(0.0095, 0.001, -0.633), 0.044, 0.040, 0.0093, 0.03],
	"p": [Vector3(0.0272, -0.003, -0.624), 0.034, 0.031, 0.0082, 0.09],
}
const THUMB := [Vector3(-0.024, -0.009, -0.558), Vector3(-0.051, -0.017, -0.597), Vector3(-0.064, -0.021, -0.631)]

const SKIN := Color(0.66, 0.47, 0.36)
const PALM := Color(0.76, 0.57, 0.46)
const KNUCKLE := Color(0.62, 0.43, 0.33)
const TIP := Color(0.7, 0.48, 0.4)
const NAIL := Color(0.8, 0.67, 0.6)

const HIDDEN := [Vector3(0.24, -0.85, -0.12), Vector3(0.0, -0.5, -1.0), Vector3(0.0, -1.0, 0.2), 0.3, 0.3]

var g  # island.gd
var skeleton: Skeleton3D
var body: MeshInstance3D
var order: Array[String] = []       # bone names of one arm without the side prefix, parents first
var bone_index := {}                # full name -> index
# Current pose per hand (0 right, 1 left): [wrist, fingers dir, palm dir, curl, thumb], camera space.
var hand: Array = [HIDDEN.duplicate(), HIDDEN.duplicate()]
var state := "none"
var shown := 0.0                    # seconds the arms have had nothing to do

# Gestures (one-off moves): name and time into it.
var gesture := ""
var gesture_time := 0.0
var last_wood := 0
var last_decoys := 0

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
var clock := 0.0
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
var was_on_floor := true
var fall_speed := 0.0

func setup(game) -> void:
	g = game
	name = "Arms"
	var kit := Kit.new()
	for side in [1, -1]:
		add_bones(kit, side)
	kit.finish_bones()
	for side in [1, -1]:
		add_geometry(kit, side)
	material = ShaderMaterial.new()
	material.shader = preload("res://player/arms.gdshader")
	var built: Node3D = kit.build_scene("Arms", material)
	skeleton = built.get_node("Skeleton")
	body = skeleton.get_node("Body")
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.extra_cull_margin = 4.0
	add_child(built)
	for i in range(skeleton.get_bone_count()):
		bone_index[skeleton.get_bone_name(i)] = i
	order.assign(["upper", "fore", "hand", "t1", "t2"])
	for f in FINGERS:
		order.append(f + "1")
		order.append(f + "2")
	last_wood = g.wood
	last_decoys = g.decoys
	visible = false

# ---------------------------------------------------------------- the model

static func mirror(p: Vector3, side: int) -> Vector3:
	return SHOULDER*Vector3(side, 1, 1) + p*Vector3(side, 1, 1)

func add_bones(kit, side: int) -> void:
	var pre := "r_" if side == 1 else "l_"
	kit.bone(pre+"upper", "", mirror(Vector3.ZERO, side))
	kit.bone(pre+"fore", pre+"upper", mirror(ELBOW, side))
	kit.bone(pre+"hand", pre+"fore", mirror(WRIST, side), mirror(KNUCKLES, side))
	kit.bone(pre+"t1", pre+"hand", mirror(THUMB[0], side))
	kit.bone(pre+"t2", pre+"t1", mirror(THUMB[1], side), mirror(THUMB[2], side))
	for f in FINGERS:
		var k: Vector3 = FINGERS[f][0]
		var mid := k + Vector3(0, 0, -FINGERS[f][1])
		kit.bone(pre+f+"1", pre+"hand", mirror(k, side))
		kit.bone(pre+f+"2", pre+f+"1", mirror(mid, side), mirror(mid + Vector3(0, 0, -FINGERS[f][2]), side))

func add_geometry(kit, side: int) -> void:
	var pre := "r_" if side == 1 else "l_"
	var at := func(p: Vector3) -> Vector3: return mirror(p, side)
	# Arm: a little lighter on the inside of the forearm.
	var arm_fx := func(s: float, a: float, _c: Vector3) -> Array:
		return [1.0, SKIN.lerp(PALM, clampf(-sin(a), 0.0, 1.0)*0.35*smoothstep(0.35, 0.8, s))]
	kit.loft([at.call(Vector3(0, 0.004, 0.04)), at.call(Vector3(0, 0, -0.1)), at.call(Vector3(0, -0.002, -0.24)),
		at.call(ELBOW + Vector3(0, 0.002, 0)), at.call(Vector3(0, -0.004, -0.36)), at.call(Vector3(0, -0.002, -0.46)),
		at.call(WRIST + Vector3(0, 0, -0.018))],
		[Vector2(0.054, 0.056), Vector2(0.053, 0.055), Vector2(0.046, 0.048), Vector2(0.044, 0.042),
		Vector2(0.05, 0.042), Vector2(0.04, 0.031), Vector2(0.031, 0.018)],
		SKIN, [pre+"upper", pre+"fore", pre+"hand"], 14, true, false, arm_fx, 4)
	# Palm: flat and wide, the knuckle end bending with the fingers. Lighter underneath.
	var palm_fx := func(_s: float, a: float, _c: Vector3) -> Array:
		return [1.0, SKIN.lerp(PALM, clampf(-sin(a)*1.4, 0.0, 1.0))]
	kit.loft([at.call(Vector3(0, -0.001, -0.528)), at.call(Vector3(0.002, 0, -0.575)), at.call(Vector3(0.001, 0.001, -0.61)),
		at.call(Vector3(0, 0, -0.63))],
		[Vector2(0.034, 0.021), Vector2(0.041, 0.019), Vector2(0.044, 0.016), Vector2(0.041, 0.0128)],
		SKIN, [pre+"fore", pre+"hand"], 16, true, true, palm_fx, 4, 0.5)
	# The ball of the thumb.
	kit.blob(at.call(Vector3(-0.021, -0.009, -0.574)), Vector3(0.016, 0.012, 0.024), SKIN.lerp(PALM, 0.4), [pre+"hand", pre+"t1"], Basis(), 12, 8)
	for f in FINGERS:
		var k: Vector3 = FINGERS[f][0]
		var r: float = FINGERS[f][3]
		var mid := k + Vector3(0, 0, -FINGERS[f][1])
		var tip := mid + Vector3(0, 0, -FINGERS[f][2])
		var finger_fx := func(s: float, a: float, _c: Vector3) -> Array:
			return [1.0, SKIN.lerp(TIP, smoothstep(0.6, 1.0, s)).lerp(PALM, clampf(-sin(a), 0.0, 1.0)*0.5)]
		kit.loft([at.call(k + Vector3(0, 0, 0.014)), at.call(k), at.call(mid), at.call(tip + Vector3(0, 0, 0.004))],
			[Vector2(r*1.05, r*0.9), Vector2(r, r*0.86), Vector2(r*0.93, r*0.8), Vector2(r*0.82, r*0.72)],
			SKIN, [pre+"hand", pre+f+"1", pre+f+"2"], 10, false, true, finger_fx, 3, 0.9)
		kit.blob(at.call(k + Vector3(0, r*0.62, 0.002)), Vector3(r*0.8, r*0.5, r*0.85), KNUCKLE, [pre+f+"1"], Basis(), 8, 6)
		kit.blob(at.call(tip + Vector3(0, r*0.6, 0.0115)), Vector3(r*0.74, r*0.22, 0.0118), NAIL, [pre+f+"2"], Basis(), 8, 6)
	var thumb_fx := func(s: float, a: float, _c: Vector3) -> Array:
		return [1.0, SKIN.lerp(TIP, smoothstep(0.6, 1.0, s)).lerp(PALM, clampf(-sin(a), 0.0, 1.0)*0.4)]
	kit.loft([at.call(THUMB[0] + Vector3(0.008, 0.004, 0.008)), at.call(THUMB[0]), at.call(THUMB[1]), at.call(THUMB[2] + Vector3(-0.002, -0.001, -0.004))],
		[0.0142, 0.0136, 0.0116, 0.0098], SKIN, [pre+"hand", pre+"t1", pre+"t2"], 10, false, true, thumb_fx, 3, 0.9)
	var t_dir: Vector3 = (at.call(THUMB[2]) - at.call(THUMB[1])).normalized()
	var t_up := Vector3(-0.55*side, 0.83, 0.0).normalized()
	kit.blob(at.call(THUMB[2]) - t_dir*0.008 + t_up*0.0085, Vector3(0.0088, 0.0022, 0.0105), NAIL, [pre+"t2"], Basis.looking_at(t_dir, t_up), 8, 6)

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
	var t1 := h*Transform3D(Basis(Vector3(0, 0, 1), thumb*0.95)*Basis(Vector3.UP, -thumb*0.45), THUMB[0] - WRIST)
	out["t1"] = t1
	out["t2"] = t1*Transform3D(Basis(Vector3(0.6, 0.0, 0.8).normalized(), -thumb*0.7), THUMB[1] - THUMB[0])
	var n := 0
	for k in FINGERS:
		var c := curl*(1.0 + 0.07*n)
		var spread: float = FINGERS[k][4]*(1.0 - curl*0.8)
		var f1 := h*Transform3D(Basis(Vector3.UP, -spread)*Basis(Vector3.RIGHT, -c*1.45), FINGERS[k][0] - WRIST)
		out[k + "1"] = f1
		out[k + "2"] = f1*Transform3D(Basis(Vector3.RIGHT, -c*1.65), Vector3(0, 0, -FINGERS[k][1]))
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
		var pre := "r_" if side == 1 else "l_"
		var bones := solve(side, hand[0 if side == 1 else 1])
		for key in order:
			var i: int = bone_index[pre + key]
			var parent := skeleton.get_bone_parent(i)
			var local: Transform3D = bones[key]
			if parent >= 0:
				var parent_key := skeleton.get_bone_name(parent).substr(2)
				local = (bones[parent_key] as Transform3D).affine_inverse()*local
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

# One-off moves: [time, right hand pose or null (lowered)]; the left hand mirrors unless given its own
# track in GESTURE_LEFT.
static func gesture_keys(gesture_name: String, left: bool) -> Array:
	match gesture_name:
		"grab":  # picking up planks with both hands
			var down := P(Vector3(0.14, -0.3, -0.48), Vector3(0, -0.75, -0.66), Vector3(0, -1, 0.15), 0.08, 0.15)
			var hold := P(Vector3(0.13, -0.33, -0.5), Vector3(0, -0.75, -0.66), Vector3(0, -1, 0.15), 0.7, 0.7)
			var lift := P(Vector3(0.17, -0.22, -0.38), Vector3(0, -0.3, -1), Vector3(-0.3, -1, 0), 0.7, 0.7)
			return [[0.0, null], [0.26, down], [0.4, hold], [0.62, lift], [0.95, null]]
		"place":  # setting a plank or a door down and pressing it in
			var reach := P(Vector3(0.14, -0.26, -0.5), Vector3(0, -0.4, -1), Vector3(0, -1, 0.1), 0.25, 0.3)
			var press := P(Vector3(0.14, -0.3, -0.55), Vector3(0, -0.5, -1), Vector3(0, -1, 0.2), 0.2, 0.25)
			return [[0.0, null], [0.28, reach], [0.48, press], [0.85, null]]
		"throw":
			if left:  # the free hand comes forward for balance
				var forward := P(Vector3(0.2, -0.26, -0.45), Vector3(0, -0.2, -1), Vector3(0.3, -1, 0), 0.35, 0.3)
				return [[0.0, null], [0.24, forward], [0.42, forward], [0.8, null]]
			var wind := P(Vector3(0.27, -0.12, 0.0), Vector3(0, 0.7, 0.6), Vector3(0, 0, -1), 0.7, 0.7)
			var release := P(Vector3(0.1, -0.1, -0.58), Vector3(0, 0.15, -1), Vector3(0, -1, 0), 0.05, 0.2)
			return [[0.0, null], [0.22, wind], [0.36, release], [0.8, null]]
		"land":  # catching yourself after a hard landing
			var out := P(Vector3(0.25, -0.3, -0.4), Vector3(0.3, -0.3, -1), Vector3(0, -1, 0.1), 0.12, 0.2)
			return [[0.0, null], [0.1, out], [0.22, out], [0.6, null]]
		"mantle":  # the pull-up at the top of a climb: palms press down on the branch
			var over := P(Vector3(0.17, -0.16, -0.46), Vector3(0, -0.2, -1), Vector3(0, -1, 0), 0.35, 0.3)
			var push := P(Vector3(0.17, -0.32, -0.4), Vector3(0, -0.4, -1), Vector3(0, -1, 0.1), 0.25, 0.25)
			return [[0.0, over], [0.24, push], [0.62, null]]
	return [[0.0, null]]

func gesture_pose(gesture_name: String, left: bool, t: float):
	var keys := gesture_keys(gesture_name, left)
	if t >= keys.back()[0]:
		return null
	for k in range(keys.size() - 1):
		var a: Array = keys[k]
		var b: Array = keys[k + 1]
		if t <= b[0]:
			var u := smoothstep(0.0, 1.0, (t - a[0])/maxf(b[0] - a[0], 0.001))
			var pa = a[1] if a[1] != null else HIDDEN
			var pb = b[1] if b[1] != null else HIDDEN
			var pose := blend(pa, pb, u)
			return mirrored(pose) if left else pose
	return null

func gesture_length(gesture_name: String) -> float:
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
	# Things done since the last step become gestures.
	if g.wood > last_wood:
		play("grab")
	elif g.wood < last_wood:
		play("place")
	if g.decoys < last_decoys:
		play("throw")
	last_wood = g.wood
	last_decoys = g.decoys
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
	lean_in = move_toward(lean_in, 1.0 if state == "climb" else 0.0, delta*3.0)
	var want := 1.0 if state == "swim" else 0.6
	if want != pull:
		pull = move_toward(pull, want, delta*2.0)
		material.set_shader_parameter("pull", pull)
	var k := 1.0 - exp(-delta*rate)
	for i in range(2):
		hand[i] = blend(hand[i], targets[i], k)
	shown = 0.0 if state != "none" else shown + delta
	var lowered: bool = (hand[0][0] as Vector3).y < -0.72 and (hand[1][0] as Vector3).y < -0.72
	visible = not (state == "none" and lowered and shown > 0.2)
	if visible:
		apply_pose()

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
