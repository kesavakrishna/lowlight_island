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

const KEYS_PER_SECOND := 15.0
const TRUNK := ["hips", "spine", "chest", "neck", "head"]

var rest := {}  # bone name -> local rest position, for the hip offset track

func _initialize() -> void:
	for creature in ["Hollow", "Veilcap", "Thornback"]:
		var scene: PackedScene = load("res://creatures/" + creature + ".scn")
		var root: Node3D = scene.instantiate()
		var skeleton: Skeleton3D = root.get_node("Skeleton")
		rest.clear()
		for i in range(skeleton.get_bone_count()):
			rest[skeleton.get_bone_name(i)] = skeleton.get_bone_rest(i).origin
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
		var p: Dictionary = pose.call(float(i) / steps, t)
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
				var deg: Vector3 = f[1].get(name, Vector3.ZERO)
				if name in TRUNK:
					deg.x = -deg.x
				anim.rotation_track_insert_key(track, f[0], Quaternion.from_euler(deg * (PI / 180.0)))
	return anim

# ---- pose helpers -------------------------------------------------------------------------------

static func S(x: float) -> float:
	return sin(TAU * x)

static func C(x: float) -> float:
	return cos(TAU * x)

static func pos(x: float) -> float:
	return maxf(x, 0.0)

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
			out[String(k).trim_suffix("_R") + "_L"] = Vector3(v.x, -v.y, -v.z)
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

func hollow_clips() -> Dictionary:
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
	var run := func(x: float, _t: float) -> Dictionary:
		var p := gait(x, 44.0, 85.0, 38.0, 35.0)
		p["spine"] = Vector3(12, 8 * S(x), 0)
		p["chest"] = Vector3(14, 0, 0)
		p["hips"] = Vector3(4, -8 * S(x), 0)
		p["neck"] = Vector3(-10, 0, 0)
		p["head"] = Vector3(-22, 0, 0)
		p["@pos"] = Vector3(0, -0.06 + 0.05 * C(x * 2.0), 0)
		return add(p, fingers.call(18.0))
	var idle := func(x: float, _t: float) -> Dictionary:
		var p := {"chest": Vector3(2 * S(x), 0, 0), "head": Vector3(-3, 6 * S(x * 0.5 + 0.1), 3 * S(x)), "spine": Vector3(1.5 * S(x), 0, 0)}
		both(p, "uparm", Vector3(2 * S(x), 0, 3))
		both(p, "forearm", Vector3(8, 0, 0))
		return add(p, fingers.call(12.0 + 6.0 * S(x * 2.0)))
	var scan := func(x: float, _t: float) -> Dictionary:
		var p := {"neck": Vector3(0, 22 * S(x), 0), "head": Vector3(-8, 50 * S(x), 6 * S(x)), "chest": Vector3(0, 10 * S(x), 0)}
		both(p, "forearm", Vector3(8, 0, 0))
		return add(p, fingers.call(12.0))
	var listen := func(x: float, _t: float) -> Dictionary:
		var p := {"head": Vector3(-14, 8, 18 + 2 * S(x)), "neck": Vector3(-6, 0, 6), "chest": Vector3(6, 0, 0), "jaw": Vector3(-6, 0, 0)}
		both(p, "uparm", Vector3(16, 0, 10))
		both(p, "forearm", Vector3(28, 0, 0))
		return add(p, fingers.call(28.0))
	var crouch := {"thigh_R": Vector3(55, 0, 6), "shin_R": Vector3(-95, 0, 0), "foot_R": Vector3(40, 0, 0),
		"chest": Vector3(30, 0, 0), "spine": Vector3(18, 0, 0), "head": Vector3(-40, 0, 0), "uparm_R": Vector3(-40, 0, 20),
		"forearm_R": Vector3(30, 0, 0), "@pos": Vector3(0, -0.42, 0.08)}
	var leap := {"thigh_R": Vector3(-12, 0, 4), "shin_R": Vector3(-10, 0, 0), "foot_R": Vector3(-25, 0, 0),
		"chest": Vector3(22, 0, 0), "spine": Vector3(8, 0, 0), "head": Vector3(-30, 0, 0), "uparm_R": Vector3(105, 0, 18),
		"forearm_R": Vector3(10, 0, 0), "jaw": Vector3(-30, 0, 0), "@pos": Vector3(0, 0.18, 0)}
	var pounce := func(x: float, _t: float) -> Dictionary:
		var p := keyed([[0.0, {}], [0.32, R(crouch)], [0.5, R(leap)], [0.72, R(crouch)], [1.0, {}]], x)
		return add(p, fingers.call(40.0 * sin(PI * x)))
	var howl := func(x: float, _t: float) -> Dictionary:
		var peak := R({"head": Vector3(-48, 0, 0), "neck": Vector3(-24, 0, 0), "jaw": Vector3(-38, 0, 0), "chest": Vector3(-12, 0, 0),
			"uparm_R": Vector3(10, 0, 28), "forearm_R": Vector3(20, 0, 0)})
		var p := keyed([[0.0, {}], [0.25, peak], [0.75, peak], [1.0, {}]], x)
		p["head"] = p.get("head", Vector3.ZERO) + Vector3(0, 0, 3 * S(x * 6.0) * sin(PI * x))
		return add(p, fingers.call(35.0 * sin(PI * x)))
	var climb := func(x: float, _t: float) -> Dictionary:
		var p := {"chest": Vector3(-4, 0, 0), "head": Vector3(-28, 0, 0), "neck": Vector3(-8, 0, 0), "@pos": Vector3(0, 0, 0.05)}
		for right in [true, false]:
			var ph := x + (0.0 if right else 0.5)
			side(p, "uparm", right, Vector3(150 + 22 * S(ph), 0, 14))
			side(p, "forearm", right, Vector3(-28 - 22 * pos(-S(ph)), 0, 0))
			side(p, "thigh", right, Vector3(62 + 26 * S(ph + 0.5), 0, 12))
			side(p, "shin", right, Vector3(-95 - 18 * S(ph + 0.5), 0, 0))
			side(p, "foot", right, Vector3(30, 0, 0))
		return add(p, fingers.call(45.0))
	var break_door := func(x: float, _t: float) -> Dictionary:
		var up := R({"uparm_R": Vector3(155, 0, 12), "forearm_R": Vector3(30, 0, 0), "chest": Vector3(-10, 0, 0), "head": Vector3(-20, 0, 0)})
		var hit := R({"uparm_R": Vector3(45, 0, 8), "forearm_R": Vector3(10, 0, 0), "chest": Vector3(32, 0, 0), "spine": Vector3(10, 0, 0), "head": Vector3(-30, 0, 0), "@pos": Vector3(0, -0.08, 0)})
		return add(keyed([[0.0, up], [0.55, up], [0.72, hit], [1.0, up]], x), fingers.call(50.0))
	var reach := R({"chest": Vector3(34, 0, 0), "spine": Vector3(12, 0, 0), "head": Vector3(-38, 0, 0), "jaw": Vector3(-42, 0, 0),
		"uparm_R": Vector3(92, -10, 30), "forearm_R": Vector3(15, 0, 0), "@pos": Vector3(0, -0.12, 0)})
	var grab := R({"chest": Vector3(30, 0, 0), "spine": Vector3(10, 0, 0), "head": Vector3(-30, 0, 0), "jaw": Vector3(-48, 0, 0),
		"uparm_R": Vector3(82, -18, -4), "forearm_R": Vector3(45, 0, 0), "@pos": Vector3(0, -0.12, 0)})
	var kill := func(x: float, _t: float) -> Dictionary:
		var p := keyed([[0.0, {}], [0.22, reach], [0.4, grab], [1.0, grab]], x)
		p["head"] = p.get("head", Vector3.ZERO) + Vector3(0, 0, 4 * S(x * 5.0) * smoothstep(0.4, 0.6, x))
		return add(p, fingers.call(lerpf(10.0, 70.0, smoothstep(0.25, 0.42, x))))
	return {"idle": [3.0, true, idle], "walk": [0.95, true, walk], "run": [0.6, true, run], "scan": [4.0, true, scan],
		"listen": [2.0, true, listen], "pounce": [1.1, false, pounce], "howl": [2.2, false, howl], "climb": [1.2, true, climb],
		"break_door": [1.0, true, break_door], "kill": [1.8, false, kill]}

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
