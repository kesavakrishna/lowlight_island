extends "res://creatures/animate_creatures.gd"
# Builds the survivor's movements, player/survivor/Survivor_anims.res, the same way as the creatures' (read the top of
# creatures/animate_creatures.gd first). player/survivor_body.gd plays them. Run from the game folder:
#   engine/Godot_console.exe --headless --path . --script player/animate_survivor.gd
#
# Days without sleep: bent under the pack, limping on the left leg, one arm pressed to the ribs. Each walking clip is
# made for the speed in SPEEDS (metres per second), and survivor_body.gd plays it faster or slower to match.

const SPEEDS := {"walk": 4.7, "run": 6.9, "creep": 2.25, "crawl": 1.1, "carry": 3.05, "swim": 2.2, "climb": 3.8}
const CYCLE := {"walk": 0.7, "run": 0.66, "creep": 0.85, "crawl": 0.9, "carry": 0.8}   # seconds for two steps

func _initialize() -> void:
	var model: Node3D = load("res://player/survivor/Survivor.glb").instantiate()
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var ok := write(skeleton, "survivor_clips", "res://player/survivor/Survivor_anims.res")
	model.free()
	quit(0 if ok else 1)

func survivor_clips() -> Dictionary:
	var tired := {"hips": Vector3(4, 0, 0), "spine": Vector3(8, 0, -2), "chest": Vector3(14, 0, -2), "neck": Vector3(10, 0, 3), "head": Vector3(-14, 0, 3),
		"uparm_R": Vector3(4, 0, -6), "forearm_R": Vector3(16, 0, 0), "@pos": Vector3(0.015, -0.03, 0)}
	# The bandaged arm, held against the ribs.
	var hurt := {"@hand_L": Vector3(-0.03, 1.13, -0.2), "@palm_L": Vector3(-12, -84, 90), "@elbow_L": Vector3(-1, -0.5, 0.5)}

	var idle := func(x: float, t: float) -> Dictionary:
		var breath := S(x * 4.0)
		var glance := smoothstep(0.42, 0.45, x) * (1.0 - smoothstep(0.6, 0.68, x))   # something moved, over there
		var shiver := twitch(x, 0.8, 0.12)
		var p := add(add(tired, hurt), {"spine": Vector3(1.5 * breath, 4 * glance, 0), "chest": Vector3(3 * breath, 14 * glance, 1.5 * S(t * 9.0) * shiver),
			"neck": Vector3(-3 * breath - 5 * glance, 20 * glance, 0), "head": Vector3(-2 * breath - 4 * glance + 3 * S(x), 30 * glance + 4 * S(x + 0.3), 3 * S(x)),
			"clav_R": Vector3(0, 0, -2.5 * breath - 5 * shiver), "clav_L": Vector3(0, 0, 2.5 * breath + 5 * shiver), "@pos": Vector3(0.012 * S(x), 0.004 * breath, 0),
			"@hand_L": Vector3(0, 0.006 * breath, -0.012 * breath)})
		return grip(stand(p), 22.0, 5.0 * S(x * 2.0))

	var walk := func(x: float, _t: float) -> Dictionary:
		var p := add(add(tired, hurt), {"@pos": Vector3(0.022 * S(x), -0.03 + 0.036 * C(x * 2.0 + 0.08), 0), "hips": Vector3(4, -8 * C(x), 3 * S(x)), "spine": Vector3(2 + 1.5 * C(x * 2.0), 6 * C(x), -2 * S(x)),
			"chest": Vector3(2, 9 * C(x - 0.04), -2 * S(x)), "neck": Vector3(-4, -3 * C(x), 0), "head": Vector3(-4 + 2.5 * C(x * 2.0 - 0.15), -5 * C(x), -3 * S(x - 0.1)),
			"uparm_R": Vector3(-2 - 24 * S(x + 0.25), 0, 0), "forearm_R": Vector3(24 - 14 * S(x + 0.2), 0, 0), "@hand_L": Vector3(0.01 * C(x), -0.03 + 0.012 * C(x * 2.0), 0.01)})
		stride(p, x + 0.25, SPEEDS.walk * CYCLE.walk, 0.32, 0.17, 0.3)
		return grip(p, 26.0, 4.0 * S(x))

	var run := func(x: float, _t: float) -> Dictionary:
		var p := add(tired, {"@pos": Vector3(0.012 * S(x), -0.035 + 0.045 * C(x * 2.0 + 0.1), 0), "hips": Vector3(6, -11 * C(x), 2 * S(x)), "spine": Vector3(3, 8 * C(x), 0), "chest": Vector3(2, 12 * C(x - 0.04), 0),
			"neck": Vector3(-10, -4 * C(x), 0), "head": Vector3(-14 + 3 * C(x * 2.0 - 0.1), -7 * C(x), 0)})
		for right in [true, false]:
			var swing := S(x + (0.25 if right else 0.75))
			side(p, "uparm", right, Vector3(-4 - 46 * swing, 0, 2 if right else -6))
			side(p, "forearm", right, Vector3(62 - 22 * swing, 0, 0))
		stride(p, x + 0.25, SPEEDS.run * CYCLE.run, 0.24, 0.3, 0.1)
		return grip(p, 40.0)

	# Folded up small behind cover, the eyes 0.82 m from the ground.
	var low := {"@pos": Vector3(0, -0.5, 0.13), "hips": Vector3(30, 0, 0), "spine": Vector3(20, 0, 0), "chest": Vector3(20, 0, 0), "neck": Vector3(-12, 0, 0), "head": Vector3(-30, 0, 0),
		"@foot_R": Vector3(0.17, 0.088, -0.12), "@sole_R": Vector3(0, -14, 0), "@foot_L": Vector3(-0.15, 0.13, 0.2), "@sole_L": Vector3(-30, 10, 0),
		"@hand_R": Vector3(0.24, 0.4, -0.36), "@palm_R": Vector3(-30, 24, 0), "@elbow_R": Vector3(1, -0.2, 0.4), "@hand_L": Vector3(-0.2, 0.44, -0.33), "@palm_L": Vector3(-34, -30, 0), "@elbow_L": Vector3(-1, -0.2, 0.4)}
	var crouch := func(x: float, t: float) -> Dictionary:
		var breath := S(x * 4.0)
		var p := add(low, {"spine": Vector3(1.5 * breath, 0, 0), "chest": Vector3(2.5 * breath, 5 * S(x), 0), "head": Vector3(-2 * breath, 22 * S(x) * absf(S(x)), 3 * S(x + 0.2)), "@pos": Vector3(0.01 * S(x), 0.006 * breath, 0),
			"clav_R": Vector3(0, 0, -2 * breath - 4 * twitch(x, 0.7, 0.1)), "clav_L": Vector3(0, 0, 2 * breath + 4 * twitch(x, 0.7, 0.1) * S(t * 7.0))})
		return grip(p, 18.0, 4.0 * S(x * 3.0))
	var creep := func(x: float, _t: float) -> Dictionary:
		var p := add(low, {"@pos": Vector3(0.03 * S(x), 0.03 + 0.012 * C(x * 2.0), 0), "hips": Vector3(2, -8 * C(x), 4 * S(x)), "spine": Vector3(0, 6 * C(x), -3 * S(x)), "chest": Vector3(0, 8 * C(x), 0), "head": Vector3(-2, -6 * C(x), -2 * S(x)),
			"@hand_R": Vector3(0, 0.03 * C(x), -0.1 * S(x + 0.25)), "@hand_L": Vector3(0, -0.03 * C(x), 0.1 * S(x + 0.25))})
		stride(p, x + 0.25, SPEEDS.creep * CYCLE.creep, 0.52, 0.11, 0.2)
		return grip(p, 18.0)

	# Flat on the belly, propped on the elbows, the eyes 0.42 m up.
	var flat := R({"@pos": Vector3(0, -0.815, 0.62), "hips": Vector3(84, 0, 0), "spine": Vector3(-16, 0, 0), "chest": Vector3(-18, 0, 0), "neck": Vector3(-20, 0, 0), "head": Vector3(-26, 0, 0),
		"thigh_R": Vector3(-6, 0, 8), "shin_R": Vector3(-4, 0, 0), "foot_R": Vector3(-52, 0, 0), "@hand_R": Vector3(0.15, 0.045, -0.36), "@palm_R": Vector3(0, 28, 0), "@elbow_R": Vector3(0.7, -1, 0.5)})
	var prone := func(x: float, _t: float) -> Dictionary:
		var breath := S(x * 4.0)
		return grip(add(flat, {"spine": Vector3(1.2 * breath, 0, 0), "chest": Vector3(1.5 * breath, 0, 0), "head": Vector3(-1.5 * breath, 18 * S(x) * absf(S(x)), 0)}), 14.0, 4.0 * S(x * 3.0))
	var crawl := func(x: float, _t: float) -> Dictionary:
		var p := add(flat, {"hips": Vector3(0, 9 * S(x), 6 * S(x)), "spine": Vector3(0, -8 * S(x), 0), "chest": Vector3(0, -8 * S(x), 5 * S(x)), "head": Vector3(0, 8 * S(x), 0), "@pos": Vector3(0.02 * S(x), 0.01 * C(x * 2.0), 0)})
		for right in [true, false]:
			var s := 1.0 if right else -1.0
			var ph := x + (0.0 if right else 0.5)
			gallop(p, "@hand", "@palm", "_R" if right else "_L", ph, Vector3(0.19 * s, 0.045, -0.3), 0.55, 0.07, SPEEDS.crawl * CYCLE.crawl)
			var push := pos(S(ph + 0.35))
			side(p, "thigh", right, Vector3(34 * push, 0, 26 * push))
			side(p, "shin", right, Vector3(-74 * push, 0, 0))
		return grip(p, 14.0)

	# In deep water the head stays 1.42 m above the point the game calls their feet.
	var float_up := {"@pos": Vector3(0, -0.2, 0.05), "hips": Vector3(14, 0, 0), "spine": Vector3(6, 0, 0), "chest": Vector3(4, 0, 0), "neck": Vector3(-10, 0, 0), "head": Vector3(-14, 0, 0)}
	var tread := func(x: float, _t: float) -> Dictionary:
		var p := add(float_up, {"@pos": Vector3(0, 0.02 * C(x * 2.0), 0), "head": Vector3(-3 * C(x * 2.0), 10 * S(x), 0)})
		for right in [true, false]:
			var s := 1.0 if right else -1.0
			var ph := x + (0.0 if right else 0.5)
			side(p, "thigh", right, Vector3(46 + 22 * S(ph), 0, 14))
			side(p, "shin", right, Vector3(-62 + 30 * C(ph), 0, 0))
			side(p, "foot", right, Vector3(-24, 0, 0))
			p["@hand" + ("_R" if right else "_L")] = Vector3((0.4 + 0.1 * C(ph)) * s, 1.0 + 0.03 * S(ph * 2.0), -0.34 + 0.12 * S(ph))
			p["@palm" + ("_R" if right else "_L")] = Vector3(0, -30 * s, 24 * C(ph) * s)
			p["@elbow" + ("_R" if right else "_L")] = Vector3(s, -0.3, 0.6)
		return grip(p, 6.0, 0.0, 3.0)
	var swim := func(x: float, _t: float) -> Dictionary:
		# Breaststroke: reach, sweep out, tuck in, kick.
		var p := {"@pos": Vector3(0, 0.14 + 0.03 * C(x - 0.7), 0.6), "hips": Vector3(74 - 8 * C(x - 0.7), 0, 0), "spine": Vector3(-6 - 5 * C(x - 0.7), 0, 0), "chest": Vector3(-10 - 6 * C(x - 0.7), 0, 0), "neck": Vector3(-20, 0, 0), "head": Vector3(-26 - 4 * C(x - 0.7), 0, 0)}
		var hands := keyed([[0.0, {"at": Vector3(0.08, 1.2, -0.36)}], [0.35, {"at": Vector3(0.09, 1.28, -0.74)}], [0.62, {"at": Vector3(0.6, 1.2, -0.14)}], [0.85, {"at": Vector3(0.24, 1.08, -0.06)}], [1.0, {"at": Vector3(0.08, 1.2, -0.36)}]], x)
		var tuck := smoothstep(0.72, 0.98, x) + 1.0 - smoothstep(0.05, 0.22, x)
		p["@hand_R"] = hands["at"]
		p["@palm_R"] = Vector3(8, 0, -40 * pos(S(x - 0.35)))
		p["@elbow_R"] = Vector3(1, -0.2, 0.7)
		p = R(p)
		both(p, "thigh", Vector3(4 + 62 * tuck, 0, 6 + 30 * tuck))
		both(p, "shin", Vector3(-6 - 96 * tuck, 0, 0))
		both(p, "foot", Vector3(-46 + 60 * tuck, 0, 0))
		return grip(p, 6.0)

	var climb := func(x: float, _t: float) -> Dictionary:
		# Hand over hand up a trunk 0.4 m in front of them.
		var p := {"@pos": Vector3(0.02 * S(x), 0.0, -0.02), "hips": Vector3(8, 4 * S(x), 5 * S(x)), "spine": Vector3(4, 0, -4 * S(x)), "chest": Vector3(0, -7 * S(x), -4 * S(x)), "neck": Vector3(-10, 0, 0), "head": Vector3(-22, 0, 4 * S(x))}
		for right in [true, false]:
			var end := "_R" if right else "_L"
			var s := 1.0 if right else -1.0
			var ph := fposmod(x + (0.0 if right else 0.5), 1.0)
			var up := smoothstep(0.0, 0.3, ph) - maxf((ph - 0.3) / 0.7, 0.0)     # snatches the next hold, then hauls down on it
			p["@hand" + end] = Vector3(0.12 * s, 1.2 + 0.68 * up, -0.4)
			p["@palm" + end] = Vector3(84, 0, 0)
			p["@elbow" + end] = Vector3(s, -0.8, 0.5)
			var step := smoothstep(0.5, 0.8, ph) - maxf((fposmod(ph + 0.2, 1.0)) / 0.7, 0.0) * float(ph < 0.5 or ph > 0.8)
			p["@foot" + end] = Vector3(0.15 * s, 0.34 + 0.2 * clampf(step, -1.0, 1.0), -0.25)
			p["@sole" + end] = Vector3(24, -30 * s, 0)
		return grip(p, 34.0)

	var ride := func(x: float, _t: float) -> Dictionary:
		# On the raft: knees bent, giving with every wave.
		var p := add(tired, {"@pos": Vector3(0.03 * S(x), -0.07 + 0.012 * C(x * 2.0), 0), "hips": Vector3(4 + 2 * C(x), 0, 4 * S(x)), "chest": Vector3(0, 0, -5 * S(x)), "head": Vector3(0, 0, 3 * S(x)),
			"uparm_R": Vector3(12, 0, 14 + 6 * S(x)), "forearm_R": Vector3(20, 0, 0), "uparm_L": Vector3(12, 0, -8 + 6 * S(x)), "forearm_L": Vector3(24, 0, 0)})
		p["@foot_R"] = Vector3(0.22, 0.088, -0.06)
		p["@sole_R"] = Vector3(0, -20, 0)
		p["@foot_L"] = Vector3(-0.22, 0.088, 0.12)
		p["@sole_L"] = Vector3(0, 24, 0)
		return grip(p, 20.0)

	# The lighthouse battery, hugged to the belly with both arms.
	var load_ := R({"@hand_R": Vector3(0.2, 0.93, -0.36), "@palm_R": Vector3(10, 34, -62), "@elbow_R": Vector3(1, -0.3, 0.7), "spine": Vector3(-8, 0, 0), "chest": Vector3(-8, 0, 0)})
	var hold := func(x: float, _t: float) -> Dictionary:
		var breath := S(x * 4.0)
		return grip(stand(add(add(tired, load_), {"chest": Vector3(3 * breath, 0, 0), "head": Vector3(-2 * breath, 9 * S(x), 0), "@hand_R": Vector3(0, 0.006 * breath, 0), "@hand_L": Vector3(0, 0.006 * breath, 0), "@pos": Vector3(0.01 * S(x), -0.03, 0.02)})), 30.0)
	var carry := func(x: float, _t: float) -> Dictionary:
		var bounce := 0.016 * C(x * 2.0 + 0.08)
		var p := add(add(tired, load_), {"@pos": Vector3(0.03 * S(x), -0.07 + bounce, 0.02), "hips": Vector3(2, -5 * C(x), 4 * S(x)), "spine": Vector3(1.5 * C(x * 2.0), 3 * C(x), -3 * S(x)), "chest": Vector3(0, 3 * C(x), -2 * S(x)),
			"head": Vector3(2 * C(x * 2.0), -2 * C(x), 0), "@hand_R": Vector3(0, bounce, 0), "@hand_L": Vector3(0, bounce, 0)})
		stride(p, x + 0.25, SPEEDS.carry * CYCLE.carry, 0.44, 0.11, 0.45)
		return grip(p, 30.0)

	# Off the ground: a jump, or a drop. The legs feel for the earth and the arms fly out for balance.
	var air := func(x: float, _t: float) -> Dictionary:
		var p := add(tired, {"hips": Vector3(2, 0, 0), "spine": Vector3(4, 0, 0), "chest": Vector3(2, 0, 0), "head": Vector3(-4, 0, 0),
			"thigh_R": Vector3(38 + 5 * S(x), 0, 5), "shin_R": Vector3(-46 + 6 * C(x), 0, 0), "foot_R": Vector3(-14, 0, 0),
			"thigh_L": Vector3(6 - 5 * S(x), 0, -4), "shin_L": Vector3(-42 - 6 * C(x), 0, 0), "foot_L": Vector3(-24, 0, 0)})
		both(p, "uparm", Vector3(-12 + 5 * S(x * 2.0), 0, 36))
		both(p, "forearm", Vector3(26, 0, 0))
		return grip(p, 12.0)

	# Hanging from the bar of the old cable's pulley by both hands, with nothing under the boots. They hang lower and
	# further forward than the game's idea of where they are: that one keeps your own eyes level with the bar.
	var hang := func(x: float, t: float) -> Dictionary:
		var p := R({"@hand_R": Vector3(0.13, 1.6, -0.32), "@palm_R": Vector3(76, 0, 0), "@elbow_R": Vector3(1, -0.5, 0.3)})
		p = add(p, {"@pos": Vector3(0.012 * S(x), -0.3 + 0.006 * S(t * 5.0), -0.2), "hips": Vector3(-10 + 3 * S(x), 0, 4 * S(x)), "spine": Vector3(4, 0, -2 * S(x)), "chest": Vector3(6, 0, 0), "neck": Vector3(4, 0, 0), "head": Vector3(2, 6 * S(x + 0.2), 0),
			"thigh_R": Vector3(22 + 7 * S(x), 0, 3), "shin_R": Vector3(-38 + 8 * C(x), 0, 0), "foot_R": Vector3(-30, 0, 0), "thigh_L": Vector3(8 - 8 * S(x + 0.1), 0, -3), "shin_L": Vector3(-30 - 9 * C(x + 0.1), 0, 0), "foot_L": Vector3(-36, 0, 0)})
		return grip(p, 44.0)

	# Caught. Face down in the dirt, one knee drawn up beside them, one hand still reaching for you.
	var knee_out := (Basis(Vector3.BACK, 0.62)*Basis(Vector3.UP, -1.35)).get_rotation_quaternion()
	var down := func(x: float, t: float) -> Dictionary:
		var reach_out := smoothstep(0.1, 0.24, x) * (1.0 - smoothstep(0.62, 0.8, x))
		var breath := S(x * 5.0)
		var p := {"@pos": Vector3(0.02, -0.835, 0.5), "hips": Vector3(88, 10, 6), "spine": Vector3(-3 - 4 * reach_out + breath, 4, 0), "chest": Vector3(-2 - 9 * reach_out + 1.5 * breath, -6, 4), "neck": Vector3(-8 - 22 * reach_out, 0, 8), "head": Vector3(-6 - 30 * reach_out, 24 - 20 * reach_out, 14),
			"thigh_R": knee_out, "shin_R": Vector3(-66, 0, 0), "foot_R": Vector3(-36, 0, 0), "thigh_L": Vector3(-2, 0, -6), "shin_L": Vector3(-6, 0, 0), "foot_L": Vector3(-50, 0, 0),
			"@hand_R": Vector3(0.24, 0.04, -0.34).lerp(Vector3(0.15, 0.1 + 0.012 * S(t * 6.0), -0.72), reach_out), "@palm_R": Vector3(12 * reach_out, 0, 0), "@elbow_R": Vector3(1, -0.6, 0.3),
			"@hand_L": Vector3(-0.3, 0.04, 0.06), "@palm_L": Vector3(0, -40, 0), "@elbow_L": Vector3(-1, -0.4, 0.6)}
		p = grip(p, 24.0, 5.0 * S(x * 2.0))
		for f in range(4):
			side(p, "finger%d" % f, true, Vector3(0, 0, 20.0 * reach_out - 22.0 * twitch(x, 0.84 + 0.02 * f, 0.1)))
		return p
	return {"idle": [5.0, true, idle], "walk": [CYCLE.walk, true, walk], "run": [CYCLE.run, true, run], "crouch": [5.0, true, crouch], "creep": [CYCLE.creep, true, creep], "prone": [5.0, true, prone], "crawl": [CYCLE.crawl, true, crawl],
		"tread": [1.6, true, tread], "swim": [1.25, true, swim], "climb": [0.55, true, climb], "ride": [3.2, true, ride], "hold": [5.0, true, hold], "carry": [CYCLE.carry, true, carry], "air": [0.8, true, air], "hang": [1.9, true, hang], "down": [4.5, true, down]}
