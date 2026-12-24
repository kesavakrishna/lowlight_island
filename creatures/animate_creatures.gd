extends SceneTree
# Builds one AnimationLibrary per creature: res://creatures/<Name>_anims.res.
# Tracks address bones by NAME ("Skeleton:<bone>") and store rotations only, plus a small hip offset,
# so any replacement mesh rigged to the same skeleton (same bone names and hierarchy, similar
# proportions, rest pose standing with arms hanging) plays them unchanged.
# Run: ../../work/godot/Godot_v4.5.1-stable_win64_console.exe --headless --path . --script creatures/animate_creatures.gd
#
# Conventions (rest bones are world-aligned; creatures face -Z):
#   +X rotation swings a hanging limb forward. For the upright trunk bones (TRUNK below) poses are
#   written as +X = lean/bow FORWARD, -X = arch back or look up; bake() converts them, because the
#   raw rotation tilts an upright bone the other way. Other upright parts (spines, stalks): -X = forward.
#   Poses are written for the right side; both() mirrors them (Y and Z flip) for the left.
#   For the right arm, +Z swings it outward; -Z curls right-hand fingers toward the palm.
#   A pose can also say where a hand or foot must be ("@hand_R", "@foot_R": metres from the creature's feet) and how
#   it is tilted ("@palm_R", "@sole_R"); settle() then bends the arm or leg to put it there, so nothing slides.

const KEYS_PER_SECOND := 20.0
const TRUNK := ["hips", "spine", "chest", "neck", "head"]
const FACE_HINGE := Vector3(0, 0.819, -0.574)  # the Lowlight's: the halves of his face swing round this

var rest := {}    # bone name -> local rest position
var parent := {}  # bone name -> its parent's name

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for creature in args if not args.is_empty() else ["Hollow", "Lowlight", "Veilcap", "Thornback"]:
		var scene: PackedScene = load("res://creatures/" + creature + ".scn")
		var root: Node3D = scene.instantiate()
		var skeleton: Skeleton3D = root.get_node("Skeleton")
		rest.clear()
		parent.clear()
		for i in range(skeleton.get_bone_count()):
			rest[skeleton.get_bone_name(i)] = skeleton.get_bone_rest(i).origin
			parent[skeleton.get_bone_name(i)] = skeleton.get_bone_name(skeleton.get_bone_parent(i)) if skeleton.get_bone_parent(i) >= 0 else ""
		var library := AnimationLibrary.new()
		var clips: Dictionary = call(creature.to_lower() + "_clips")
		for clip in clips:
			var spec: Array = clips[clip]
			library.add_animation(clip, bake(spec[0], spec[1], spec[2], skeleton))
		var err := ResourceSaver.save(library, "res://creatures/" + creature + "_anims.res")
		print("%s: %s, save %s" % [creature, ", ".join(PackedStringArray(clips.keys())), error_string(err)])
		root.free()
		if err != OK:
			quit(1)
			return
	quit()

# ---- baking -------------------------------------------------------------------------------------

func bake(length: float, loop: bool, pose: Callable, skeleton: Skeleton3D) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var steps := maxi(2, int(round(length * KEYS_PER_SECOND)))
	var frames := []
	var used := {}
	for i in range(steps + 1):
		var t := length * i / steps
		var p: Dictionary = pose.call(float(i) / steps, t).duplicate()  # settle() changes it, and key poses are shared
		settle(p)
		frames.append([t, p])
		for key in p:
			used[key] = true
	for key in used:
		var name: String = key
		if name == "@pos":
			var track := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(track, "Skeleton:hips")
			for f in frames:
				anim.position_track_insert_key(track, f[0], rest["hips"] + f[1].get("@pos", Vector3.ZERO))
		elif name.begins_with("@scale:"):
			var bone := name.substr(7)
			var track := anim.add_track(Animation.TYPE_SCALE_3D)
			anim.track_set_path(track, "Skeleton:" + bone)
			for f in frames:
				anim.scale_track_insert_key(track, f[0], Vector3.ONE * float(f[1].get(name, 1.0)))
		else:
			assert(skeleton.find_bone(name) >= 0, "unknown bone " + name)
			var track := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(track, "Skeleton:" + name)
			for f in frames:
				anim.rotation_track_insert_key(track, f[0], turn(name, f[1].get(name, Vector3.ZERO)))
	return anim

# ---- planting hands and feet --------------------------------------------------------------------

static func turn(bone: String, value) -> Quaternion:
	if value is Quaternion:
		return value
	if bone in TRUNK:
		value.x = -value.x
	return Quaternion.from_euler(value * (PI / 180.0))

# Where a bone is in this pose, measured from the creature's feet.
func place(p: Dictionary, bone: String) -> Transform3D:
	if bone == "":
		return Transform3D.IDENTITY
	var up := place(p, parent[bone])
	var at: Vector3 = rest[bone]
	if bone == "hips":
		at += p.get("@pos", Vector3.ZERO)
	return Transform3D(up.basis * Basis(turn(bone, p.get(bone, Vector3.ZERO))), up * at)

# Bends an arm or leg so that its end lands on `spot`, with the elbow or knee pushed toward `pole`.
func reach(p: Dictionary, upper: String, lower: String, end: String, spot: Vector3, pole: Vector3) -> void:
	var base := place(p, parent[upper])
	var joint: Vector3 = base * (rest[upper] as Vector3)
	var a: Vector3 = rest[lower]
	var b: Vector3 = rest[end]
	var far := clampf(joint.distance_to(spot), absf(a.length() - b.length()) + 0.01, a.length() + b.length() - 0.003)
	var way := (spot - joint).normalized()
	var bend := acos(clampf((a.length_squared() + far * far - b.length_squared()) / (2.0 * a.length() * far), -1.0, 1.0))
	var out := (pole - way * pole.dot(way)).normalized()
	var elbow := joint + (way * cos(bend) + out * sin(bend)) * a.length()
	p[upper] = Quaternion(a.normalized(), (base.basis.inverse() * (elbow - joint)).normalized())
	var bent := base.basis * Basis(p[upper] as Quaternion)
	p[lower] = Quaternion(b.normalized(), (bent.inverse() * (joint + way * far - elbow)).normalized())

# Bends the limbs to every hand and foot spot in the pose, then takes the spots out of it.
func settle(p: Dictionary) -> void:
	for side_name in ["_R", "_L"]:
		var s := 1.0 if side_name == "_R" else -1.0
		if p.has("@foot" + side_name):
			reach(p, "thigh" + side_name, "shin" + side_name, "foot" + side_name, p["@foot" + side_name], Vector3(0.25 * s, 0, -1))
			var sole: Vector3 = p.get("@sole" + side_name, Vector3.ZERO)
			tilt(p, "foot" + side_name, Basis.from_euler(sole * (PI / 180.0)))
			p["toe" + side_name] = Vector3(maxf(-sole.x, 0.0) * 0.8, 0, 0)  # toes stay flat while the heel lifts
		if p.has("@hand" + side_name):
			reach(p, "uparm" + side_name, "forearm" + side_name, "hand" + side_name, p["@hand" + side_name], p.get("@elbow" + side_name, Vector3(0.9 * s, 0.2, 0.8)))
		if p.has("@palm" + side_name):
			# At zero the palm lies flat on the ground with the fingers pointing forward.
			var flat := Basis(Vector3(0, s, 0), Vector3(0, 0, 1), Vector3(s, 0, 0))
			tilt(p, "hand" + side_name, Basis.from_euler((p["@palm" + side_name] as Vector3) * (PI / 180.0)) * flat)
		for key in ["@foot", "@sole", "@hand", "@palm", "@elbow"]:
			p.erase(key + side_name)

# Turns a hand or foot to face a set way, whatever the limb above it does.
func tilt(p: Dictionary, bone: String, facing: Basis) -> void:
	p[bone] = (place(p, parent[bone]).basis.inverse() * facing).get_rotation_quaternion()

# Both feet flat where they stand, so that the knees take up whatever the hips do.
func stand(p: Dictionary) -> Dictionary:
	for side_name in ["_R", "_L"]:
		p["@foot" + side_name] = place({}, "foot" + side_name).origin
	return p

# Walking feet. Each one is planted while the ground carries it back, then swings forward. `travel` is how far the
# ground moves in one cycle, `planted` the share of the cycle that a foot is down, `drag` how badly the left leg limps.
func stride(p: Dictionary, x: float, travel: float, planted: float, lift: float, drag := 0.0) -> Dictionary:
	for right in [true, false]:
		var side_name := "_R" if right else "_L"
		var phase := fposmod(x + (0.0 if right else 0.5), 1.0)
		var half := travel * planted * 0.5
		var spot := place({}, "foot" + side_name).origin
		var lame := 0.0 if right else drag
		var pitch := 0.0
		if phase < planted:
			var t := phase / planted
			spot.z += lerpf(-half, half, t)
			pitch = lerpf(10.0 * (1.0 - smoothstep(0.0, 0.15, t)), -34.0, smoothstep(0.62, 1.0, t))
		else:
			var t := (phase - planted) / (1.0 - planted)
			spot.z += lerpf(half, -half, smoothstep(0.0, 1.0, t))
			spot.y += lift * (1.0 - 0.75 * lame) * sin(PI * t)
			pitch = lerpf(-34.0, 10.0, smoothstep(0.0, lerpf(0.75, 1.0, lame), t))
		spot.y += 0.16 * sin(deg_to_rad(maxf(-pitch, 0.0)))  # the heel lifts round the toes
		spot.x += (0.03 if right else -0.03) * lame
		p["@foot" + side_name] = spot
		p["@sole" + side_name] = Vector3(pitch, -34.0 * lame * (1.0 if right else -1.0), 0)
	return p

# ---- pose helpers -------------------------------------------------------------------------------

static func S(x: float) -> float:
	return sin(TAU * x)

static func C(x: float) -> float:
	return cos(TAU * x)

static func pos(x: float) -> float:
	return maxf(x, 0.0)

# A sudden jerk at moment `at` of the clip that dies away over `width`.
static func twitch(x: float, at: float, width := 0.08) -> float:
	var t := fposmod(x - at, 1.0) / width
	return 0.0 if t > 1.0 else minf(t * 5.0, 1.0) * (1.0 - smoothstep(0.2, 1.0, t))

# Right-side value on both sides; the left copy mirrors Y and Z.
static func both(p: Dictionary, bone: String, v: Vector3) -> void:
	p[bone + "_R"] = p.get(bone + "_R", Vector3.ZERO) + v
	p[bone + "_L"] = p.get(bone + "_L", Vector3.ZERO) + Vector3(v.x, -v.y, -v.z)

static func side(p: Dictionary, bone: String, right: bool, v: Vector3) -> void:
	var key := bone + ("_R" if right else "_L")
	p[key] = p.get(key, Vector3.ZERO) + (v if right else Vector3(v.x, -v.y, -v.z))

static func add(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for k in b:
		if k.begins_with("@scale:"):
			out[k] = float(out.get(k, 1.0)) * float(b[k])
		else:
			out[k] = out.get(k, Vector3.ZERO) + b[k]
	return out

# Key poses [[time 0..1, pose], ...] eased between with smoothstep; missing bones count as rest.
static func keyed(keys: Array, x: float) -> Dictionary:
	if x <= keys[0][0]:
		return keys[0][1]
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if x <= b[0]:
			var t := smoothstep(0.0, 1.0, (x - a[0]) / maxf(b[0] - a[0], 1e-5))
			var out := {}
			for k in a[1]:
				out[k] = a[1][k]
			for k in b[1]:
				if not out.has(k):
					out[k] = 1.0 if String(k).begins_with("@scale:") else Vector3.ZERO
			for k in out.keys():
				var from = out[k]
				var to = b[1].get(k, 1.0 if String(k).begins_with("@scale:") else Vector3.ZERO)
				out[k] = lerp(from, to, t)
			return out
	return keys[keys.size() - 1][1]

static func R(bone_pose: Dictionary) -> Dictionary:
	# Mirror every "_R" entry of an authored pose onto "_L" as well.
	var out := bone_pose.duplicate()
	for k in bone_pose:
		if String(k).ends_with("_R"):
			var v: Vector3 = bone_pose[k]
			var is_place: bool = String(k).begins_with("@hand") or String(k).begins_with("@foot") or String(k).begins_with("@elbow")
			out[String(k).trim_suffix("_R") + "_L"] = Vector3(-v.x, v.y, v.z) if is_place else Vector3(v.x, -v.y, -v.z)
	return out

# Two-legged gait: legs half a cycle apart, arms counter-swinging. a = amplitudes.
static func gait(x: float, thigh: float, knee: float, arm: float, elbow: float) -> Dictionary:
	var p := {}
	for right in [true, false]:
		var ph := x + (0.0 if right else 0.5)
		var swing := S(ph)
		var lift := pos(C(ph))  # leg moving forward: knee bends
		side(p, "thigh", right, Vector3(thigh * swing, 0, 0))
		side(p, "shin", right, Vector3(-(6.0 + knee * pow(lift, 1.3)), 0, 0))
		side(p, "foot", right, Vector3(-0.45 * thigh * swing + 0.4 * knee * pow(lift, 1.3) * 0.5, 0, 0))
		side(p, "uparm", right, Vector3(-arm * swing, 0, 4.0))
		side(p, "forearm", right, Vector3(elbow * (0.6 + 0.4 * pos(-swing)), 0, 0))
	return p

# ---- HOLLOW -------------------------------------------------------------------------------------
# Someone emptied out: slack and lopsided until something moves. It limps and twitches upright, and hunts on all fours.

func hollow_clips() -> Dictionary:
	# Fingers never keep still. `ripple` runs through them one after the other.
	var fingers := func(p: Dictionary, curl: float, ripple := 0.0, spread := 0.0) -> Dictionary:
		for f in range(4):
			var c := curl + ripple * sin(TAU * f / 5.0)
			both(p, "finger%d" % f, Vector3((f - 1.5) * spread, 0, -c))
			both(p, "fingertip%d" % f, Vector3(0, 0, -c * 1.25))
		both(p, "thumb", Vector3(0, 0, -curl * 0.5))
		return p
	var slump := {"hips": Vector3(3, 0, 3), "spine": Vector3(10, 0, -4), "chest": Vector3(14, 3, -3), "neck": Vector3(8, 0, 8),
		"head": Vector3(2, 0, 15), "jaw": Vector3(9, 0, 0), "uparm_R": Vector3(-10, 0, 4), "uparm_L": Vector3(2, 0, -3),
		"forearm_R": Vector3(7, 0, 0), "forearm_L": Vector3(20, 0, 0), "@pos": Vector3(0.03, -0.055, 0)}
	var idle := func(x: float, t: float) -> Dictionary:
		var snap := twitch(x, 0.36, 0.06) - 0.6 * twitch(x, 0.41, 0.05)
		var shudder := twitch(x, 0.78, 0.16)
		var p := add(slump, {"chest": Vector3(2.5 * S(x * 3.0), 3 * S(x), 5 * S(t * 7.0) * shudder), "spine": Vector3(1.5 * S(x * 3.0), 0, 2 * S(x)),
			"neck": Vector3(-6 * snap, -14 * snap, 0), "head": Vector3(-8 * snap, 10 * S(x + 0.2), -36 * snap + 6 * S(t * 8.0) * shudder),
			"jaw": Vector3(3 * S(x * 3.0) + 18 * twitch(x, 0.37, 0.04) + 18 * twitch(x, 0.42, 0.04), 0, 0),
			"clav_L": Vector3(0, 0, -9 * shudder), "uparm_L": Vector3(9 * shudder, 0, 0), "@pos": Vector3(0.02 * S(x), 0, 0)})
		return fingers.call(stand(p), 16.0 + 26.0 * twitch(x, 0.56, 0.1), 12.0 * S(x * 4.0))
	var walk := func(x: float, _t: float) -> Dictionary:
		# 2.25 m/s. The left leg drags, so the body drops onto it and swings it round.
		var p := add(slump, {"@pos": Vector3(0.05 * S(x + 0.02), -0.045 + 0.028 * C(x * 2.0) - 0.03 * pos(-S(x)), 0),
			"hips": Vector3(2, -8 * C(x), 5 * S(x)), "spine": Vector3(2 + 2 * C(x * 2.0), 6 * C(x), -5 * S(x)), "chest": Vector3(2, 6 * C(x - 0.05), -4 * S(x - 0.05)),
			"neck": Vector3(-4, 0, -5 * S(x - 0.12)), "head": Vector3(-8 + 4 * C(x * 2.0 - 0.15), -4 * C(x), -9 * S(x - 0.15)), "jaw": Vector3(-5 * C(x * 2.0 - 0.1), 0, 0),
			"uparm_R": Vector3(12 + 12 * C(x - 0.08), 0, 2), "forearm_R": Vector3(9 + 9 * C(x - 0.16), 0, 0), "uparm_L": Vector3(4 - 10 * C(x - 0.08), 0, 0), "forearm_L": Vector3(34 - 6 * C(x), 0, 0)})
		stride(p, x + 0.25, 2.25 * 0.9, 0.56, 0.13, 0.8)
		return fingers.call(p, 18.0, 6.0 * S(x))
	var run := func(x: float, _t: float) -> Dictionary:
		# 7.2 m/s on all fours: the feet land together and throw it forward, then the hands catch and pull the ground back.
		var bunched := C(x - 0.92)
		var p := {"@pos": Vector3(0, -0.4 + 0.075 * C(x - 0.56), 0.46), "hips": Vector3(62 + 11 * C(x - 0.6) - 8 * bunched, 0, 3 * S(x)), "spine": Vector3(8 + 11 * bunched, 0, 0),
			"chest": Vector3(4 + 9 * bunched, 0, -3 * S(x)), "neck": Vector3(-32 - 5 * bunched, 0, 0), "head": Vector3(-42 - 10 * C(x - 0.6), 5 * S(x), 6 * S(x)), "jaw": Vector3(-12 - 12 * C(x - 0.55), 0, 0)}
		for side_name in ["_R", "_L"]:
			var s := 1.0 if side_name == "_R" else -1.0
			gallop(p, "@foot", "@sole", side_name, x + (0.0 if s > 0.0 else -0.07), Vector3(0.21 * s, 0.13, 0.42), 0.27, 0.34)
			gallop(p, "@hand", "@palm", side_name, x - 0.47 + (0.0 if s > 0.0 else 0.08), Vector3(0.24 * s, 0.06, -0.42), 0.27, 0.3)
		return fingers.call(p, 14.0, 0.0, 9.0)
	var scan := func(x: float, t: float) -> Dictionary:
		# It has no eyes, so it searches by jerking its head from side to side and sniffing.
		var look := keyed([[0.0, {"head": Vector3(0, 0, 0)}], [0.05, {"head": Vector3(-6, -34, -8)}], [0.2, {"head": Vector3(-6, -38, -10)}], [0.24, {"head": Vector3(2, -58, 6)}], [0.42, {"head": Vector3(2, -54, 10)}],
			[0.49, {"head": Vector3(-10, 26, 14)}], [0.62, {"head": Vector3(-8, 30, 16)}], [0.66, {"head": Vector3(4, 60, -6)}], [0.9, {"head": Vector3(2, 54, -4)}], [1.0, {"head": Vector3(0, 0, 0)}]], x)
		var yaw: float = look["head"].y
		var sniff := twitch(x, 0.27, 0.05) + twitch(x, 0.33, 0.05) + twitch(x, 0.7, 0.05) + twitch(x, 0.76, 0.05)
		var p := add(add(slump, look), {"neck": Vector3(-10 - 5 * sniff, yaw * 0.3, -8), "head": Vector3(-14 - 9 * sniff, 0, -15), "chest": Vector3(-4 - 3 * sniff, yaw * 0.22, 0), "spine": Vector3(-3, yaw * 0.12, 0), "jaw": Vector3(12 * sniff, 0, 0),
			"uparm_R": Vector3(6, 0, 3), "forearm_R": Vector3(10, 0, 0)})
		return fingers.call(stand(p), 20.0, 14.0 * S(t * 1.5))
	var listen := func(x: float, t: float) -> Dictionary:
		# Dead still, an ear turned to you, one hand half raised. Only the fingers and the teeth move.
		var p := {"hips": Vector3(5, 0, 0), "spine": Vector3(8, -4, 0), "chest": Vector3(9 + S(x), -9, 4), "neck": Vector3(-4, -8, 13), "head": Vector3(-10 + 0.7 * S(t * 9.0), 16, 27 + 3 * S(x)),
			"jaw": Vector3(20 + 10 * twitch(x, 0.3, 0.05) + 10 * twitch(x, 0.36, 0.05) + 10 * twitch(x, 0.42, 0.05), 0, 0), "uparm_R": Vector3(34, 0, 14), "forearm_R": Vector3(62, 0, 0), "uparm_L": Vector3(-6, 0, -6), "forearm_L": Vector3(14, 0, 0), "@pos": Vector3(-0.02, -0.09, 0)}
		return fingers.call(stand(p), 24.0, 16.0 * S(x * 2.0), 5.0)
	# Low on hands and feet, and at full stretch in the air.
	var crouch := R({"@pos": Vector3(0, -0.52, 0.36), "hips": Vector3(58, 0, 0), "spine": Vector3(16, 0, 0), "chest": Vector3(12, 0, 0), "neck": Vector3(-34, 0, 0), "head": Vector3(-46, 0, 0), "jaw": Vector3(-6, 0, 0),
		"@foot_R": Vector3(0.2, 0.14, 0.34), "@sole_R": Vector3(-24, -10, 0), "@hand_R": Vector3(0.3, 0.06, -0.42), "@palm_R": Vector3(0, -14, 0)})
	var leap := R({"@pos": Vector3(0, -0.06, 0.18), "hips": Vector3(54, 0, 0), "spine": Vector3(4, 0, 0), "chest": Vector3(-6, 0, 0), "neck": Vector3(-22, 0, 0), "head": Vector3(-34, 0, 0), "jaw": Vector3(-30, 0, 0),
		"@foot_R": Vector3(0.17, 0.62, 1.02), "@sole_R": Vector3(-70, 0, 0), "@hand_R": Vector3(0.3, 1.34, -1.02), "@palm_R": Vector3(58, -8, 0)})
	var pounce := func(x: float, _t: float) -> Dictionary:
		var p := keyed([[0.0, crouch], [0.26, add(crouch, {"@pos": Vector3(0, -0.07, 0.07)})], [0.44, leap], [0.56, leap], [0.72, crouch], [1.0, crouch]], x)
		return fingers.call(p, lerpf(12.0, -4.0, smoothstep(0.26, 0.44, x)) + 40.0 * smoothstep(0.55, 0.7, x) * (1.0 - smoothstep(0.85, 1.0, x)), 0.0, 10.0)
	var howl := func(x: float, t: float) -> Dictionary:
		var gather := R({"hips": Vector3(12, 0, 0), "spine": Vector3(26, 0, 0), "chest": Vector3(28, 0, 0), "neck": Vector3(20, 0, 0), "head": Vector3(24, 0, 0), "jaw": Vector3(24, 0, 0), "uparm_R": Vector3(26, 0, -4), "forearm_R": Vector3(70, 0, 0), "@pos": Vector3(0, -0.24, 0.05)})
		var peak := R({"hips": Vector3(-6, 0, 0), "spine": Vector3(-14, 0, 0), "chest": Vector3(-20, 0, 0), "neck": Vector3(-26, 0, 0), "head": Vector3(-42, 0, 0), "jaw": Vector3(-42, 0, 0), "uparm_R": Vector3(-34, 0, 40), "forearm_R": Vector3(22, 0, 0), "@pos": Vector3(0, -0.05, -0.02)})
		var p := keyed([[0.0, slump], [0.18, gather], [0.32, peak], [0.8, peak], [1.0, slump]], x)
		var shake := smoothstep(0.28, 0.36, x) * (1.0 - smoothstep(0.74, 0.86, x))
		p = add(p, {"chest": Vector3(1.6 * S(t * 11.0), 0, 0) * shake, "head": Vector3(2.0 * S(t * 11.0 + 0.2), 5 * S(t * 2.3), 5 * S(t * 3.1)) * shake, "jaw": Vector3(4 * S(t * 9.0), 0, 0) * shake})
		return fingers.call(stand(p), lerpf(26.0, 2.0, shake), 0.0, 14.0 * shake)
	var climb := func(x: float, _t: float) -> Dictionary:
		# Hand over hand in quick grabs: each arm waits, then snatches the next hold.
		var p := {"hips": Vector3(6, 0, 7 * S(x)), "chest": Vector3(-6, 8 * S(x), -6 * S(x)), "neck": Vector3(-20, 0, 0), "head": Vector3(-30, 0, 8 * S(x - 0.1)), "jaw": Vector3(-8, 0, 0), "@pos": Vector3(0, 0.03 * C(x * 2.0), 0.08)}
		for right in [true, false]:
			var ph := fposmod(x + (0.0 if right else 0.5), 1.0)
			var up := smoothstep(0.0, 0.22, ph) - (ph - 0.22) / 0.78 * float(ph > 0.22)  # snatches up, then hauls down slowly
			side(p, "uparm", right, Vector3(122 + 46 * up, 0, 16 - 6 * up))
			side(p, "forearm", right, Vector3(-52 + 34 * up, 0, 0))
			side(p, "thigh", right, Vector3(92 - 38 * up, 0, 22))
			side(p, "shin", right, Vector3(-112 + 38 * up, 0, 0))
			side(p, "foot", right, Vector3(26, 0, 0))
		return fingers.call(p, 48.0)
	var break_door := func(x: float, _t: float) -> Dictionary:
		# Right fist, left fist, then its whole head and chest.
		var wind_r := {"chest": Vector3(-6, -30, 0), "spine": Vector3(2, -10, 0), "head": Vector3(-6, 22, 0), "uparm_R": Vector3(150, 0, 26), "forearm_R": Vector3(46, 0, 0), "uparm_L": Vector3(66, 0, -8), "forearm_L": Vector3(30, 0, 0), "@pos": Vector3(0, -0.08, 0.06)}
		var hit_r := {"chest": Vector3(20, 28, 0), "spine": Vector3(10, 10, 0), "head": Vector3(-18, -16, 0), "uparm_R": Vector3(86, 0, 2), "forearm_R": Vector3(6, 0, 0), "uparm_L": Vector3(120, 0, -20), "forearm_L": Vector3(52, 0, 0), "@pos": Vector3(0, -0.1, -0.08)}
		var hit_l := {"chest": Vector3(20, -28, 0), "spine": Vector3(10, -10, 0), "head": Vector3(-18, 16, 0), "uparm_L": Vector3(86, 0, -2), "forearm_L": Vector3(6, 0, 0), "uparm_R": Vector3(96, 0, 18), "forearm_R": Vector3(40, 0, 0), "@pos": Vector3(0, -0.1, -0.08)}
		var ram := R({"chest": Vector3(38, 0, 0), "spine": Vector3(14, 0, 0), "head": Vector3(16, 0, 0), "jaw": Vector3(-22, 0, 0), "uparm_R": Vector3(74, 0, 24), "forearm_R": Vector3(34, 0, 0), "@pos": Vector3(0, -0.12, -0.14)})
		return fingers.call(stand(keyed([[0.0, wind_r], [0.14, wind_r], [0.22, hit_r], [0.4, hit_r], [0.48, hit_l], [0.6, hit_l], [0.72, add(wind_r, {"chest": Vector3(-14, 30, 0)})], [0.82, ram], [0.88, ram], [1.0, wind_r]], x)), 58.0)
	var kill := func(x: float, t: float) -> Dictionary:
		# Both hands close round your head and draw it into its mouth.
		var grab := R({"@pos": Vector3(0, -0.2, -0.05), "hips": Vector3(10, 0, 0), "spine": Vector3(14, 0, 0), "chest": Vector3(18, 0, 0), "neck": Vector3(-6, 0, 0), "head": Vector3(-24, 0, 14), "jaw": Vector3(-14, 0, 0), "@hand_R": Vector3(0.36, 1.56, -0.96), "@palm_R": Vector3(16, 6, -84), "@elbow_R": Vector3(1, -0.4, 0.2)})
		var pull := R({"@pos": Vector3(0, -0.02, -0.12), "hips": Vector3(12, 0, 0), "spine": Vector3(16, 0, 0), "chest": Vector3(20, 0, 0), "neck": Vector3(-12, 0, 0), "head": Vector3(-34, 0, -8), "jaw": Vector3(-48, 0, 0), "@hand_R": Vector3(0.29, 1.54, -0.9), "@palm_R": Vector3(14, 14, -84), "@elbow_R": Vector3(1, -0.4, 0.2)})
		var start := {"@hand_R": Vector3(0.37, 0.95, -0.12), "@palm_R": Vector3(-80, 0, 0), "@hand_L": Vector3(-0.37, 0.95, -0.12), "@palm_L": Vector3(-80, 0, 0), "@elbow_R": Vector3(1, 0, 0.6), "@elbow_L": Vector3(-1, 0, 0.6)}
		var p := keyed([[0.0, start], [0.16, grab], [0.42, grab], [0.56, pull], [1.0, pull]], x)
		var shake := smoothstep(0.5, 0.6, x)
		p = add(p, {"head": Vector3(3 * S(t * 7.0), 6 * S(t * 3.3), 9 * S(t * 4.1)) * shake, "jaw": Vector3(6 * S(t * 6.0), 0, 0) * shake})
		return fingers.call(stand(p), lerpf(-6.0, 34.0, smoothstep(0.14, 0.24, x)), 0.0, 8.0)
	return {"idle": [6.0, true, idle], "walk": [0.9, true, walk], "run": [0.6, true, run], "scan": [5.0, true, scan],
		"listen": [3.0, true, listen], "pounce": [1.1, false, pounce], "howl": [2.2, false, howl], "climb": [1.2, true, climb],
		"break_door": [1.2, true, break_door], "kill": [1.8, false, kill]}

# One hand or foot of a gallop at 7.2 m/s in 0.6 s: planted for a quarter of the cycle, then thrown forward again.
func gallop(p: Dictionary, spot: String, slant: String, side_name: String, x: float, at: Vector3, planted: float, lift: float) -> void:
	var phase := fposmod(x, 1.0)
	var half := 7.2 * 0.6 * planted * 0.5
	var t := phase / planted if phase < planted else (phase - planted) / (1.0 - planted)
	if phase < planted:
		p[spot + side_name] = at + Vector3(0, 0.0, lerpf(-half, half, t))
		p[slant + side_name] = Vector3(-14 - 40 * smoothstep(0.6, 1.0, t), 0, 0)
	else:
		p[spot + side_name] = at + Vector3(0, lift * sin(PI * t), lerpf(half, -half, smoothstep(0.0, 1.0, t)))
		p[slant + side_name] = Vector3(lerpf(-54, 8, smoothstep(0.3, 0.95, t)) - 40 * sin(PI * t), 0, 0)

# ---- LOWLIGHT -----------------------------------------------------------------------------------
# The boss: heavy, slow and sure of itself. Its steps sound where lowlight_presence() (story/threats.gd) expects them.

func lowlight_clips() -> Dictionary:
	var fingers := func(curl: float) -> Dictionary:
		var p := {}
		for f in range(4):
			both(p, "finger%d" % f, Vector3(0, 0, -curl))
			both(p, "fingertip%d" % f, Vector3(0, 0, -curl * 1.3))
		both(p, "thumb", Vector3(0, 0, -curl * 0.5))
		return p
	var walk := func(x: float, _t: float) -> Dictionary:
		var p := gait(x, 26.0, 48.0, 20.0, 14.0)
		p["spine"] = Vector3(4, 6 * S(x), 0)
		p["hips"] = Vector3(0, -6 * S(x), 2 * S(x * 2.0))
		p["chest"] = Vector3(4, 0, 0)
		p["head"] = Vector3(-6 + 2 * S(x * 2.0), -4 * S(x), 0)
		p["@pos"] = Vector3(0, -0.025 + 0.025 * C(x * 2.0), 0)
		return add(p, fingers.call(10.0))
	var idle := func(x: float, _t: float) -> Dictionary:
		var p := {"chest": Vector3(2 * S(x), 0, 0), "head": Vector3(-3, 6 * S(x * 0.5 + 0.1), 3 * S(x)), "spine": Vector3(1.5 * S(x), 0, 0)}
		both(p, "uparm", Vector3(2 * S(x), 0, 3))
		both(p, "forearm", Vector3(8, 0, 0))
		return add(p, fingers.call(12.0 + 6.0 * S(x * 2.0)))
	var scan := func(x: float, _t: float) -> Dictionary:
		var p := {"neck": Vector3(0, 22 * S(x), 0), "head": Vector3(-8, 50 * S(x), 6 * S(x)), "chest": Vector3(0, 10 * S(x), 0)}
		both(p, "forearm", Vector3(8, 0, 0))
		return add(p, fingers.call(12.0))
	var howl := func(x: float, _t: float) -> Dictionary:
		var peak := R({"head": Vector3(-48, 0, 0), "neck": Vector3(-24, 0, 0), "jaw": Vector3(-38, 0, 0), "chest": Vector3(-12, 0, 0),
			"uparm_R": Vector3(10, 0, 28), "forearm_R": Vector3(20, 0, 0)})
		var p := keyed([[0.0, {}], [0.25, peak], [0.75, peak], [1.0, {}]], x)
		p["head"] = p.get("head", Vector3.ZERO) + Vector3(0, 0, 3 * S(x * 6.0) * sin(PI * x))
		return add(p, fingers.call(35.0 * sin(PI * x)))
	var reach := R({"chest": Vector3(34, 0, 0), "spine": Vector3(12, 0, 0), "head": Vector3(-38, 0, 0), "jaw": Vector3(-42, 0, 0),
		"uparm_R": Vector3(92, -10, 30), "forearm_R": Vector3(15, 0, 0), "@pos": Vector3(0, -0.12, 0)})
	var grab := R({"chest": Vector3(30, 0, 0), "spine": Vector3(10, 0, 0), "head": Vector3(-30, 0, 0), "jaw": Vector3(-48, 0, 0),
		"uparm_R": Vector3(82, -18, -4), "forearm_R": Vector3(45, 0, 0), "@pos": Vector3(0, -0.12, 0)})
	var kill := func(x: float, _t: float) -> Dictionary:
		var p := keyed([[0.0, {}], [0.22, reach], [0.4, grab], [1.0, grab]], x)
		p["head"] = p.get("head", Vector3.ZERO) + Vector3(0, 0, 4 * S(x * 5.0) * smoothstep(0.4, 0.6, x))
		return add(p, fingers.call(lerpf(10.0, 70.0, smoothstep(0.25, 0.42, x))))
	return {"idle": [3.0, true, faced(idle)], "walk": [0.95, true, faced(walk)], "scan": [4.0, true, faced(scan)],
		"howl": [2.2, false, faced(howl)], "kill": [1.8, false, faced(kill)]}

# The two halves of his face swing apart as his jaw drops. The rest of the time they slowly breathe.
func faced(pose: Callable) -> Callable:
	return func(x: float, t: float) -> Dictionary:
		var p: Dictionary = pose.call(x, t)
		var open := 4.0 + 3.0 * S(x) + 0.75 * absf(p.get("jaw", Vector3.ZERO).x)
		p["jaw_left"] = Quaternion(FACE_HINGE, deg_to_rad(open))
		p["jaw_right"] = Quaternion(FACE_HINGE, deg_to_rad(-open))
		return p

# ---- VEILCAP ------------------------------------------------------------------------------------

func veilcap_clips() -> Dictionary:
	# Slow drift of the roots and caps, added to every clip. Whole cycles per clip so loops are seamless.
	var drift := func(t: float, length: float, amount: float) -> Dictionary:
		var p := {}
		var f := maxf(1.0, round(length * 0.4)) / length
		for c in range(6):
			p["roots%da" % c] = Vector3(7 * sin(TAU * (f * t + c * 0.17)), 0, 5 * sin(TAU * (f * t + c * 0.29))) * amount
			p["roots%db" % c] = Vector3(11 * sin(TAU * (f * t + c * 0.17 + 0.2)), 0, 7 * sin(TAU * (f * t + c * 0.29 + 0.25))) * amount
		for c in range(5):
			p["stalk%d" % c] = Vector3(3 * sin(TAU * (f * t + c * 0.21)), 0, 2.5 * sin(TAU * (f * t + c * 0.37))) * amount
		return p
	var hands := func(curl: float) -> Dictionary:
		var p := {}
		for f in range(3):
			both(p, "finger%d" % f, Vector3(0, 0, -curl))
		both(p, "thumb", Vector3(0, 0, -curl * 0.5))
		return p
	var rooted := R({"head": Vector3(26, 0, 6), "neck": Vector3(10, 0, 0), "chest": Vector3(6, 0, 0),
		"uparm_R": Vector3(-6, 0, 14), "forearm_R": Vector3(14, 0, 0), "thigh_R": Vector3(0, 0, 3)})
	var dormant := func(x: float, t: float) -> Dictionary:
		return add(add(rooted, drift.call(t, 6.0, 0.4)), hands.call(25.0))
	var idle := func(x: float, t: float) -> Dictionary:
		var p := {"spine": Vector3(0, 0, 2 * S(x)), "head": Vector3(4, 8 * S(x * 0.5), 6 * S(x)), "chest": Vector3(1.5 * S(x), 0, 0)}
		both(p, "forearm", Vector3(10, 0, 0))
		both(p, "uparm", Vector3(0, 0, 6))
		return add(add(p, drift.call(t, 4.0, 1.0)), hands.call(18.0))
	var wake := func(x: float, t: float) -> Dictionary:
		var p := keyed([[0.0, rooted], [0.7, R({"head": Vector3(-6, 0, -8), "chest": Vector3(-6, 0, 0), "uparm_R": Vector3(0, 0, 8)})], [1.0, {}]], x)
		var shiver := smoothstep(0.1, 0.4, x) * (1.0 - smoothstep(0.6, 1.0, x))
		for c in range(5):
			p["stalk%d" % c] = p.get("stalk%d" % c, Vector3.ZERO) + Vector3(5 * S(t * 9.0 + c * 0.3), 0, 4 * S(t * 11.0 + c * 0.5)) * shiver
		return add(add(p, drift.call(t, 2.5, 1.0)), hands.call(20.0))
	var walk := func(x: float, t: float) -> Dictionary:
		var p := gait(x, 18.0, 30.0, 6.0, 10.0)
		p["spine"] = Vector3(0, 4 * S(x), 3 * S(x))
		p["head"] = Vector3(2, -4 * S(x), -3 * S(x))
		p["@pos"] = Vector3(0.02 * S(x), -0.012 + 0.012 * C(x * 2.0), 0)
		return add(add(p, drift.call(t, 1.6, 1.3)), hands.call(18.0))
	var shield := R({"uparm_R": Vector3(78, -30, -6), "forearm_R": Vector3(70, 0, 0), "head": Vector3(22, 0, 0), "neck": Vector3(10, 0, 0),
		"chest": Vector3(14, 0, 0), "spine": Vector3(6, 0, 0)})
	for c in range(5):
		shield["@scale:cap%d" % c] = 0.62
		shield["stalk%d" % c] = Vector3(14, 0, 0)
	var flinch := func(x: float, t: float) -> Dictionary:
		return add(add(keyed([[0.0, {}], [0.25, shield], [1.0, shield]], x), drift.call(t, 1.2, 0.3)), hands.call(40.0))
	var gather := R({"chest": Vector3(14, 0, 0), "head": Vector3(14, 0, 0), "uparm_R": Vector3(20, -20, -8), "forearm_R": Vector3(50, 0, 0),
		"thigh_R": Vector3(18, 0, 0), "shin_R": Vector3(-30, 0, 0), "@pos": Vector3(0, -0.08, 0)})
	var burst := R({"chest": Vector3(-22, 0, 0), "spine": Vector3(-8, 0, 0), "head": Vector3(-26, 0, 0), "uparm_R": Vector3(10, 0, 72),
		"forearm_R": Vector3(8, 0, 0)})
	for c in range(5):
		burst["@scale:cap%d" % c] = 1.15
	var spore_burst := func(x: float, t: float) -> Dictionary:
		var p := keyed([[0.0, {}], [0.35, gather], [0.5, burst], [0.8, burst], [1.0, {}]], x)
		var shake := smoothstep(0.42, 0.5, x) * (1.0 - smoothstep(0.75, 0.95, x))
		for c in range(5):
			p["stalk%d" % c] = p.get("stalk%d" % c, Vector3.ZERO) + Vector3(9 * S(t * 14.0 + c * 0.3), 0, 8 * S(t * 12.0 + c * 0.6)) * shake
		return add(add(p, drift.call(t, 2.0, 1.0)), hands.call(lerpf(20.0, 0.0, shake)))
	var thrust := R({"chest": Vector3(34, 0, 0), "spine": Vector3(14, 0, 0), "head": Vector3(10, 0, 0), "uparm_R": Vector3(48, -8, 14),
		"forearm_R": Vector3(8, 0, 0), "thigh_R": Vector3(30, 0, 0), "shin_R": Vector3(-50, 0, 0), "foot_R": Vector3(20, 0, 0), "@pos": Vector3(0, -0.14, 0)})
	for c in range(6):
		thrust["roots%da" % c] = Vector3(48, 0, 0)
		thrust["roots%db" % c] = Vector3(30, 0, 0)
	var root_snare := func(x: float, t: float) -> Dictionary:
		return add(add(keyed([[0.0, {}], [0.3, gather], [0.5, thrust], [0.85, thrust], [1.0, {}]], x), drift.call(t, 1.8, 0.6)), hands.call(5.0))
	var embrace := R({"chest": Vector3(24, 0, 0), "head": Vector3(30, 0, 0), "neck": Vector3(12, 0, 0), "uparm_R": Vector3(84, -34, -20),
		"forearm_R": Vector3(58, -10, 0), "@pos": Vector3(0, -0.05, 0)})
	for c in range(6):
		embrace["roots%da" % c] = Vector3(66, 0, -15)
		embrace["roots%db" % c] = Vector3(55, 0, 0)
	for c in range(5):
		embrace["stalk%d" % c] = Vector3(-22, 0, 0)
	var kill := func(x: float, t: float) -> Dictionary:
		return add(add(keyed([[0.0, {}], [0.35, embrace], [1.0, embrace]], x), drift.call(t, 2.0, 0.5)), hands.call(lerpf(15.0, 60.0, smoothstep(0.2, 0.4, x))))
	return {"dormant": [6.0, true, dormant], "wake": [2.5, false, wake], "idle": [4.0, true, idle], "walk": [1.6, true, walk],
		"flinch": [1.2, false, flinch], "spore_burst": [2.0, false, spore_burst], "root_snare": [1.8, false, root_snare], "kill": [2.0, false, kill]}

# ---- THORNBACK ----------------------------------------------------------------------------------

func thornback_clips() -> Dictionary:
	var claws := func(curl: float) -> Dictionary:
		var p := {}
		for c in range(3):
			both(p, "claw%d" % c, Vector3(curl, 0, 0))
		both(p, "shand", Vector3(curl * 0.5, 0, 0))
		return p
	var heavy := func(x: float, thigh: float, knee: float, arm: float) -> Dictionary:
		var p := {}
		for right in [true, false]:
			var ph := x + (0.0 if right else 0.5)
			var swing := S(ph)
			var lift := pow(pos(C(ph)), 1.4)
			side(p, "thigh", right, Vector3(thigh * swing, 0, 0))
			side(p, "shin", right, Vector3(knee * lift, 0, 0))
			side(p, "foot", right, Vector3(-0.5 * thigh * swing - knee * lift * 0.8, 0, 0))
			side(p, "toe", right, Vector3(18 * lift, 0, 0))
			side(p, "uparm", right, Vector3(-arm * swing, 0, 6))
			side(p, "forearm", right, Vector3(12 + 10 * pos(swing), 0, 0))
			side(p, "sarm", right, Vector3(10 + 8 * swing, 0, 0))
		return p
	var walk := func(x: float, _t: float) -> Dictionary:
		var p: Dictionary = heavy.call(x, 22.0, 30.0, 18.0)
		p["hips"] = Vector3(0, -5 * S(x), 5 * S(x))
		p["chest"] = Vector3(4, 7 * S(x), -3 * S(x))
		p["head"] = Vector3(-4, -6 * S(x), 0)
		p["@pos"] = Vector3(0.03 * S(x), -0.04 + 0.04 * C(x * 2.0), 0)
		return add(p, claws.call(8.0))
	var idle := func(x: float, _t: float) -> Dictionary:
		var p := {"chest": Vector3(3 * S(x), 0, 0), "head": Vector3(-2, 5 * S(x * 0.5), 0), "jaw": Vector3(-3 - 3 * S(x), 0, 0)}
		both(p, "thornA", Vector3(2 * S(x), 0, 0))
		both(p, "forearm", Vector3(10, 0, 0))
		return add(p, claws.call(6.0 + 4.0 * S(x)))
	var look_around := func(x: float, _t: float) -> Dictionary:
		var p := {"neck": Vector3(0, 16 * S(x), 0), "head": Vector3(-4, 46 * S(x), 4 * S(x)), "chest": Vector3(0, 12 * S(x), 0)}
		both(p, "forearm", Vector3(10, 0, 0))
		return add(p, claws.call(8.0))
	var curled := R({"@pos": Vector3(0, -0.38, 0.05), "thigh_R": Vector3(62, 0, 8), "shin_R": Vector3(40, 0, 0), "foot_R": Vector3(-78, 0, 0),
		"chest": Vector3(34, 0, 0), "spine": Vector3(14, 0, 0), "neck": Vector3(16, 0, 0), "head": Vector3(26, 0, 0),
		"uparm_R": Vector3(30, 0, 4), "forearm_R": Vector3(40, 0, 0), "thornA_R": Vector3(10, 0, 0)})
	var sleep := func(x: float, _t: float) -> Dictionary:
		return add(curled, {"chest": Vector3(2 * S(x), 0, 0), "head": Vector3(0, 0, 2 * S(x))})
	var wake := func(x: float, _t: float) -> Dictionary:
		var stretch := R({"chest": Vector3(-14, 0, 0), "head": Vector3(-24, 0, 0), "jaw": Vector3(-26, 0, 0), "uparm_R": Vector3(10, 0, 26), "thornA_R": Vector3(8, 0, 0)})
		return keyed([[0.0, curled], [0.6, stretch], [1.0, {}]], x)
	var charge := func(x: float, _t: float) -> Dictionary:
		var p: Dictionary = heavy.call(x, 42.0, 55.0, 36.0)
		p["spine"] = Vector3(14, 6 * S(x), 0)
		p["chest"] = Vector3(24, 0, -4 * S(x))
		p["neck"] = Vector3(-10, 0, 0)
		p["head"] = Vector3(-26, 0, 0)
		p["jaw"] = Vector3(-12, 0, 0)
		both(p, "thornA", Vector3(-52, 0, 0))
		p["@pos"] = Vector3(0, -0.1 + 0.06 * C(x * 2.0), 0)
		return add(p, claws.call(20.0))
	var warned := R({"@pos": Vector3(0, -0.12, 0.18), "chest": Vector3(36, 0, 0), "spine": Vector3(10, 0, 0), "head": Vector3(-32, 0, 0),
		"thornA_R": Vector3(-56, 0, 0), "thornB_R": Vector3(-10, 0, 0), "uparm_R": Vector3(-14, 0, 24), "forearm_R": Vector3(20, 0, 0),
		"sarm_R": Vector3(50, 0, 10), "sfore_R": Vector3(30, 0, 0), "thigh_R": Vector3(34, 0, 0), "shin_R": Vector3(24, 0, 0), "foot_R": Vector3(-46, 0, 0)})
	var ram_warning := func(x: float, _t: float) -> Dictionary:
		var p := keyed([[0.0, {}], [0.55, warned], [1.0, warned]], x)
		p["head"] = p.get("head", Vector3.ZERO) + Vector3(0, 0, 2 * S(x * 4.0))
		return add(p, claws.call(25.0))
	var impact := R({"@pos": Vector3(0, -0.16, -0.32), "chest": Vector3(52, 0, 0), "spine": Vector3(18, 0, 0), "head": Vector3(14, 0, 0),
		"thornA_R": Vector3(-58, 0, 0), "uparm_R": Vector3(-34, 0, 18), "forearm_R": Vector3(10, 0, 0), "thigh_R": Vector3(10, 0, 0),
		"shin_R": Vector3(10, 0, 0), "foot_R": Vector3(-30, 0, 0)})
	var ram := func(x: float, _t: float) -> Dictionary:
		return add(keyed([[0.0, warned], [0.35, impact], [0.55, impact], [1.0, {}]], x), claws.call(25.0))
	var stun := func(x: float, _t: float) -> Dictionary:
		var fade := sin(PI * x)
		var p := {"head": Vector3(14 * fade, 10 * S(x * 2.0) * fade, 16 * S(x * 3.0) * fade), "neck": Vector3(10 * fade, 0, 6 * S(x * 3.0 + 0.2) * fade),
			"chest": Vector3(10 * fade, 0, 5 * S(x * 2.0) * fade), "jaw": Vector3(-20 * fade, 0, 0), "@pos": Vector3(0.05 * S(x * 2.0) * fade, -0.06 * fade, 0)}
		both(p, "uparm", Vector3(6 * fade, 0, 10 * fade))
		both(p, "forearm", Vector3(4, 0, 0))
		return add(p, claws.call(2.0))
	var wind := {"uparm_R": Vector3(120, 0, 52), "forearm_R": Vector3(40, 0, 0), "chest": Vector3(-6, -26, 0), "spine": Vector3(0, -10, 0), "head": Vector3(-10, 20, 0)}
	var strike := {"uparm_R": Vector3(62, 0, -34), "forearm_R": Vector3(8, 0, 0), "chest": Vector3(22, 30, 0), "spine": Vector3(6, 12, 0), "head": Vector3(-20, -10, 0), "@pos": Vector3(0, -0.06, -0.12)}
	var swipe := func(x: float, _t: float) -> Dictionary:
		return add(keyed([[0.0, {}], [0.4, wind], [0.58, strike], [0.75, strike], [1.0, {}]], x), claws.call(30.0))
	var overhead := R({"uparm_R": Vector3(165, 0, 18), "forearm_R": Vector3(20, 0, 0), "chest": Vector3(-14, 0, 0), "head": Vector3(-26, 0, 0), "jaw": Vector3(-24, 0, 0)})
	var slam := R({"uparm_R": Vector3(70, 0, 6), "forearm_R": Vector3(10, 0, 0), "chest": Vector3(46, 0, 0), "spine": Vector3(14, 0, 0), "head": Vector3(-24, 0, 0),
		"thigh_R": Vector3(32, 0, 0), "shin_R": Vector3(26, 0, 0), "foot_R": Vector3(-50, 0, 0), "@pos": Vector3(0, -0.2, -0.05)})
	var smash := func(x: float, _t: float) -> Dictionary:
		return add(keyed([[0.0, {}], [0.45, overhead], [0.62, slam], [0.8, slam], [1.0, {}]], x), claws.call(35.0))
	var lunge := R({"chest": Vector3(46, 0, 0), "spine": Vector3(14, 0, 0), "head": Vector3(-36, 0, 0), "jaw": Vector3(-20, 0, 0),
		"uparm_R": Vector3(92, 0, 20), "forearm_R": Vector3(14, 0, 0), "@pos": Vector3(0, -0.1, -0.3)})
	var pin := R({"chest": Vector3(62, 0, 0), "spine": Vector3(20, 0, 0), "neck": Vector3(10, 0, 0), "head": Vector3(6, 0, 0), "jaw": Vector3(-34, 0, 0),
		"uparm_R": Vector3(72, 0, 30), "forearm_R": Vector3(30, 0, 0), "sarm_R": Vector3(96, 0, -10), "sfore_R": Vector3(20, 0, 0),
		"thigh_R": Vector3(48, 0, 6), "shin_R": Vector3(36, 0, 0), "foot_R": Vector3(-70, 0, 0), "@pos": Vector3(0, -0.34, -0.25)})
	var kill := func(x: float, _t: float) -> Dictionary:
		return add(keyed([[0.0, {}], [0.2, lunge], [0.45, pin], [1.0, pin]], x), claws.call(lerpf(10.0, 45.0, smoothstep(0.3, 0.5, x))))
	return {"idle": [4.0, true, idle], "walk": [1.3, true, walk], "look_around": [4.0, true, look_around], "sleep": [5.0, true, sleep],
		"wake": [2.0, false, wake], "charge": [0.62, true, charge], "ram_warning": [1.0, false, ram_warning], "ram": [0.7, false, ram],
		"stun": [1.6, false, stun], "swipe": [0.9, false, swipe], "smash": [1.2, false, smash], "kill": [2.2, false, kill]}
