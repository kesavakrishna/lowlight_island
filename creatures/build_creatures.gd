extends SceneTree
# Builds the three creature scenes into res://creatures/: Hollow.scn, Veilcap.scn, Thornback.scn.
# Run from the game folder:
#   ../../work/godot/Godot_v4.5.1-stable_win64_console.exe --headless --path . --script creatures/build_creatures.gd
# Optional: -- --only Hollow

const Kit := preload("res://creatures/creature_kit.gd")
const SHADER := preload("res://creatures/creature.gdshader")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var only := ""
	if "--only" in args:
		only = args[args.find("--only") + 1]
	var builders := {"Hollow": hollow, "Veilcap": veilcap, "Thornback": thornback}
	for creature_name in builders:
		if only != "" and creature_name != only:
			continue
		var root: Node3D = builders[creature_name].call()
		var scene := PackedScene.new()
		if scene.pack(root) != OK:
			push_error("could not pack " + creature_name)
			quit(1)
			return
		var err := ResourceSaver.save(scene, "res://creatures/" + creature_name + ".scn", ResourceSaver.FLAG_COMPRESS)
		var skeleton: Skeleton3D = root.get_node("Skeleton")
		print("%s: %d bones, %d vertices, %d triangles, save %s" % [creature_name, skeleton.get_bone_count(),
			root.get_meta("vertex_count"), root.get_meta("triangle_count"), error_string(err)])
		root.free()
		if err != OK:
			quit(1)
			return
	quit()

func material(params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	for key in params:
		mat.set_shader_parameter(key, params[key])
	return mat

static func side_name(s: float) -> String:
	return "_R" if s > 0.0 else "_L"

static func bump(x: float, centre: float, width: float) -> float:
	var d := (x - centre) / width
	return exp(-d * d)

# ---------------------------------------------------------------------------------------------
# HOLLOW: 2.4 m, gaunt, eyeless, vertical mouth, very long arms, split spine ridge.
# Ash-white with a cold blue undertone so it catches moonlight; maroon spine and mouth.
# ---------------------------------------------------------------------------------------------
func hollow() -> Node3D:
	var SKIN := Color(0.70, 0.72, 0.745, 0.0)
	var HEAD := Color(0.74, 0.755, 0.775, 0.0)
	var SPINE := Color(0.33, 0.075, 0.085, 0.0)
	var MOUTH := Color(0.2, 0.035, 0.045, 0.0)
	var NAIL := Color(0.56, 0.5, 0.35, 0.0)
	var nail_tip := func(q: float) -> Color: return SKIN.lerp(NAIL, smoothstep(0.75, 0.95, q))
	var k := Kit.new()
	k.bone("root", "", Vector3.ZERO)
	k.bone("hips", "root", Vector3(0, 1.2, 0.02))
	k.bone("spine", "hips", Vector3(0, 1.45, 0.01))
	k.bone("chest", "spine", Vector3(0, 1.72, -0.05))
	k.bone("neck", "chest", Vector3(0, 1.96, -0.155))
	k.bone("head", "neck", Vector3(0, 2.09, -0.23), Vector3(0, 2.37, -0.31))
	k.bone("jaw", "head", Vector3(0, 2.13, -0.25), Vector3(0, 2.08, -0.40))
	for s in [1.0, -1.0]:
		var x := side_name(s)
		k.bone("clav" + x, "chest", Vector3(s * 0.06, 1.89, -0.11))
		k.bone("uparm" + x, "clav" + x, Vector3(s * 0.25, 1.88, -0.09))
		k.bone("forearm" + x, "uparm" + x, Vector3(s * 0.33, 1.40, -0.05))
		k.bone("hand" + x, "forearm" + x, Vector3(s * 0.37, 0.94, -0.06), Vector3(s * 0.37, 0.84, -0.06))
		for f in range(4):
			var z := -0.06 + (-0.034 + f * 0.0227)
			var reach: float = [0.9, 1.0, 0.97, 0.82][f]
			k.bone("finger%d%s" % [f, x], "hand" + x, Vector3(s * 0.372, 0.835, z), Vector3(s * 0.364, 0.835 - 0.12 * reach, z - 0.012))
			k.bone("fingertip%d%s" % [f, x], "finger%d%s" % [f, x], Vector3(s * 0.364, 0.835 - 0.12 * reach, z - 0.012), Vector3(s * 0.347, 0.835 - 0.23 * reach, z - 0.035))
		k.bone("thumb" + x, "hand" + x, Vector3(s * 0.365, 0.9, -0.095), Vector3(s * 0.35, 0.78, -0.145))
		k.bone("thigh" + x, "hips", Vector3(s * 0.12, 1.17, 0.02))
		k.bone("shin" + x, "thigh" + x, Vector3(s * 0.135, 0.66, -0.035))
		k.bone("foot" + x, "shin" + x, Vector3(s * 0.145, 0.11, 0.03))
		k.bone("toe" + x, "foot" + x, Vector3(s * 0.15, 0.035, -0.13), Vector3(s * 0.155, 0.02, -0.25))
	k.finish_bones()

	# Torso: narrow waist, hollow belly, ribs on the flanks, an open spine down the back.
	var torso_fx := func(_s: float, a: float, c: Vector3) -> Array:
		var y := c.y
		var front := maxf(sin(a), 0.0)
		var back := maxf(-sin(a), 0.0)
		var flank := absf(cos(a))
		var r := 1.0
		var ribs := smoothstep(1.47, 1.56, y) * (1.0 - smoothstep(1.78, 1.87, y))
		r += ribs * 0.04 * maxf(0.0, sin(y * 95.0)) * (0.3 + 0.7 * flank) * (1.0 - back * 0.85)
		r -= smoothstep(1.27, 1.37, y) * (1.0 - smoothstep(1.46, 1.53, y)) * front * 0.17
		r += smoothstep(1.62, 1.75, y) * back * flank * 0.05  # shoulder blades
		var groove := smoothstep(0.82, 0.98, back) * smoothstep(1.12, 1.25, y) * (1.0 - smoothstep(1.98, 2.04, y))
		r += groove * (0.035 * maxf(0.0, sin(y * 72.0)) - 0.045)
		var col = SKIN.lerp(SPINE, smoothstep(0.93, 0.995, back) * smoothstep(1.1, 1.22, y) * (1.0 - smoothstep(1.97, 2.03, y))) if back > 0.85 else null
		return [r, col]
	k.loft([Vector3(0, 1.06, 0.03), Vector3(0, 1.2, 0.03), Vector3(0, 1.35, 0.03), Vector3(0, 1.45, 0.02), Vector3(0, 1.58, -0.01),
			Vector3(0, 1.72, -0.05), Vector3(0, 1.84, -0.09), Vector3(0, 1.93, -0.125), Vector3(0, 2.0, -0.165)],
		[Vector2(0.13, 0.1), Vector2(0.165, 0.11), Vector2(0.135, 0.095), Vector2(0.105, 0.085), Vector2(0.13, 0.1),
			Vector2(0.165, 0.12), Vector2(0.195, 0.115), Vector2(0.16, 0.1), Vector2(0.06, 0.06)],
		SKIN, ["hips", "spine", "chest", "neck"], 28, true, false, torso_fx, 6)
	k.loft([Vector3(0, 1.94, -0.15), Vector3(0, 2.03, -0.2), Vector3(0, 2.12, -0.25)], [0.056, 0.05, 0.05],
		SKIN, ["chest", "neck", "head"], 14, false, false)

	# Head: tall bald dome, no eyes (only shallow pits), a vertical mouth on the lower face.
	var head_fx := func(u: Vector3) -> Array:
		var front := maxf(-u.z, 0.0)
		var r := 1.0
		var col = HEAD
		var m := Vector2(u.x / 0.32, (u.y + 0.5) / 0.42).length()
		if front > 0.25:
			var inside := 1.0 - smoothstep(0.72, 1.0, m)
			r -= inside * 0.3 * front
			r += 0.045 * smoothstep(0.8, 1.0, m) * (1.0 - smoothstep(1.0, 1.3, m)) * front
			col = HEAD.lerp(MOUTH, inside)
		for side in [-1.0, 1.0]:
			var pit := 1.0 - smoothstep(0.0, 0.22, Vector2(u.x - side * 0.4, u.y - 0.06).length())
			r -= pit * 0.06 * front
			col = col.lerp(HEAD.darkened(0.35), pit * front)
		r -= 0.05 * bump(u.y, -0.15, 0.2) * absf(u.x) * front  # sunken cheeks
		return [r, col]
	k.blob(Vector3(0, 2.22, -0.29), Vector3(0.098, 0.148, 0.118), HEAD, ["head", "jaw"], Basis(Vector3.RIGHT, 0.12), 24, 18, head_fx)

	for s in [1.0, -1.0]:
		var x := side_name(s)
		var arm_fx := func(_s: float, a: float, c: Vector3) -> Array:
			var back := maxf(-sin(a), 0.0)
			return [1.0 + 0.22 * bump(c.y, 1.4, 0.05) * back + 0.08 * bump(c.y, 1.62, 0.12), null]
		k.blob(Vector3(s * 0.235, 1.87, -0.09), Vector3(0.075, 0.075, 0.07), SKIN, ["clav" + x, "uparm" + x], Basis(), 14, 10)
		k.loft([Vector3(s * 0.1, 1.9, -0.11), Vector3(s * 0.25, 1.88, -0.09), Vector3(s * 0.3, 1.65, -0.07), Vector3(s * 0.33, 1.4, -0.05),
				Vector3(s * 0.355, 1.17, -0.05), Vector3(s * 0.37, 0.95, -0.06)],
			[0.05, 0.062, 0.044, 0.04, 0.042, 0.029], SKIN, ["chest", "clav" + x, "uparm" + x, "forearm" + x, "hand" + x], 14, false, false, arm_fx, 5)
		k.blob(Vector3(s * 0.372, 0.885, -0.06), Vector3(0.021, 0.064, 0.047), SKIN, ["forearm" + x, "hand" + x], Basis(), 12, 10)
		for f in range(4):
			var base: Vector3 = k.heads[k.id("finger%d%s" % [f, x])]
			var mid: Vector3 = k.heads[k.id("fingertip%d%s" % [f, x])]
			var tip: Vector3 = k.tails[k.id("fingertip%d%s" % [f, x])]
			k.loft([base + Vector3(0, 0.03, 0), base, mid, tip], [0.012, 0.012, 0.0095, 0.004], nail_tip,
				["hand" + x, "finger%d%s" % [f, x], "fingertip%d%s" % [f, x]], 7, false, true, Callable(), 4)
		k.loft([Vector3(s * 0.37, 0.92, -0.08), Vector3(s * 0.365, 0.9, -0.095), Vector3(s * 0.358, 0.84, -0.125), Vector3(s * 0.35, 0.78, -0.145)],
			[0.013, 0.013, 0.01, 0.004], nail_tip, ["hand" + x, "thumb" + x], 7, false, true)
		var leg_fx := func(_s: float, a: float, c: Vector3) -> Array:
			var front := maxf(sin(a), 0.0)
			var back := maxf(-sin(a), 0.0)
			return [1.0 + 0.28 * bump(c.y, 0.66, 0.05) * front + 0.18 * bump(c.y, 0.5, 0.09) * back, null]
		k.blob(Vector3(s * 0.085, 1.2, 0.045), Vector3(0.08, 0.08, 0.065), SKIN, ["hips", "thigh" + x], Basis(), 14, 10)
		k.loft([Vector3(s * 0.095, 1.3, 0.02), Vector3(s * 0.125, 1.0, 0.0), Vector3(s * 0.135, 0.8, -0.02), Vector3(s * 0.135, 0.66, -0.035),
				Vector3(s * 0.14, 0.47, -0.01), Vector3(s * 0.142, 0.28, 0.02), Vector3(s * 0.145, 0.1, 0.03)],
			[0.085, 0.072, 0.056, 0.047, 0.055, 0.038, 0.03], SKIN, ["hips", "thigh" + x, "shin" + x, "foot" + x], 16, true, false, leg_fx, 5)
		k.loft([Vector3(s * 0.145, 0.06, 0.08), Vector3(s * 0.145, 0.075, 0.025), Vector3(s * 0.148, 0.042, -0.07), Vector3(s * 0.15, 0.03, -0.125)],
			[Vector2(0.03, 0.03), Vector2(0.038, 0.034), Vector2(0.044, 0.022), Vector2(0.044, 0.016)], SKIN, ["shin" + x, "foot" + x, "toe" + x], 12, true, false)
		for t in range(4):
			var off := (t - 1.5) * 0.021
			var reach: float = [0.08, 0.1, 0.095, 0.075][t]
			k.loft([Vector3(s * (0.15 + off), 0.03, -0.11), Vector3(s * (0.15 + off * 1.2), 0.026, -0.13 - reach * 0.5), Vector3(s * (0.15 + off * 1.45), 0.012, -0.13 - reach)],
				[0.011, 0.009, 0.004], nail_tip, ["foot" + x, "toe" + x], 7, false, true, Callable(), 3)
	return k.build_scene("Hollow", material({
		"grain": 16.0, "variation": 0.28, "mottle_color": Color(0.46, 0.49, 0.54), "mottle": 0.4, "mottle_scale": 5.0,
		"wet": 0.3, "wrinkle": 0.75}))

# ---------------------------------------------------------------------------------------------
# VEILCAP: slender faceless figure, mushroom caps from the shoulders and back, root tendrils
# hanging from the arms, thorn growths on the shins. Ivory body with grey-green mottling, dusky
# violet-brown caps with teal luminous gills, dark umber roots.
# ---------------------------------------------------------------------------------------------
func veilcap() -> Node3D:
	var BODY := Color(0.8, 0.77, 0.68, 0.0)
	var STALK := Color(0.73, 0.7, 0.6, 0.0)
	var CAP := Color(0.36, 0.26, 0.31, 0.1)
	var CAP_RIM := Color(0.55, 0.44, 0.43, 0.1)
	var GILL := Color(0.3, 0.86, 0.78, 1.0)
	var GILL_DARK := Color(0.14, 0.32, 0.31, 0.6)
	var ROOT := Color(0.25, 0.17, 0.11, 0.0)
	var THORN := Color(0.33, 0.24, 0.17, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	var k := Kit.new()
	k.bone("root", "", Vector3.ZERO)
	k.bone("hips", "root", Vector3(0, 1.06, 0.0))
	k.bone("spine", "hips", Vector3(0, 1.3, 0.0))
	k.bone("chest", "spine", Vector3(0, 1.53, -0.01))
	k.bone("neck", "chest", Vector3(0, 1.7, -0.02))
	k.bone("head", "neck", Vector3(0, 1.79, -0.03), Vector3(0, 1.98, -0.04))
	# Caps: [stalk base, stalk bend, cap centre, cap radius]
	var caps := [
		[Vector3(-0.09, 1.6, 0.07), Vector3(-0.2, 2.0, 0.13), Vector3(-0.29, 2.36, 0.1), 0.36],
		[Vector3(0.1, 1.6, 0.07), Vector3(0.22, 1.92, 0.1), Vector3(0.33, 2.2, 0.05), 0.27],
		[Vector3(0.07, 1.46, 0.09), Vector3(0.28, 1.68, 0.14), Vector3(0.46, 1.86, 0.12), 0.2],
		[Vector3(-0.06, 1.48, 0.09), Vector3(-0.25, 1.66, 0.16), Vector3(-0.44, 1.82, 0.17), 0.18],
		[Vector3(0.0, 1.64, 0.07), Vector3(0.02, 1.86, 0.16), Vector3(0.06, 2.02, 0.2), 0.14],
	]
	for i in range(caps.size()):
		k.bone("stalk%d" % i, "chest", caps[i][0], caps[i][1])
		k.bone("cap%d" % i, "stalk%d" % i, caps[i][1], caps[i][2])
	# Root clusters hang from the forearms and the upper back: [parent, start, direction, length]
	var clusters := []
	for s in [1.0, -1.0]:
		var x := side_name(s)
		k.bone("clav" + x, "chest", Vector3(s * 0.05, 1.63, -0.02))
		k.bone("uparm" + x, "clav" + x, Vector3(s * 0.19, 1.63, -0.01))
		k.bone("forearm" + x, "uparm" + x, Vector3(s * 0.26, 1.25, 0.0))
		k.bone("hand" + x, "forearm" + x, Vector3(s * 0.3, 0.9, -0.01), Vector3(s * 0.3, 0.8, -0.01))
		for f in range(3):
			var z := -0.01 + (f - 1) * 0.022
			k.bone("finger%d%s" % [f, x], "hand" + x, Vector3(s * 0.302, 0.81, z), Vector3(s * 0.292, 0.66, z - 0.02))
		k.bone("thumb" + x, "hand" + x, Vector3(s * 0.295, 0.86, -0.04), Vector3(s * 0.285, 0.77, -0.075))
		k.bone("thigh" + x, "hips", Vector3(s * 0.1, 1.02, 0.0))
		k.bone("shin" + x, "thigh" + x, Vector3(s * 0.11, 0.55, -0.02))
		k.bone("foot" + x, "shin" + x, Vector3(s * 0.115, 0.09, 0.02))
		k.bone("toe" + x, "foot" + x, Vector3(s * 0.12, 0.025, -0.1), Vector3(s * 0.125, 0.015, -0.2))
		clusters.append(["forearm" + x, Vector3(s * 0.27, 1.21, 0.02), Vector3(s * 0.55, -1.0, 0.15).normalized(), 0.78])
		clusters.append(["forearm" + x, Vector3(s * 0.29, 1.02, 0.0), Vector3(s * 0.35, -1.0, -0.1).normalized(), 0.62])
		clusters.append(["chest", Vector3(s * 0.12, 1.55, 0.08), Vector3(s * 0.45, -1.0, 0.35).normalized(), 0.9])
	for c in range(clusters.size()):
		var cl: Array = clusters[c]
		var start: Vector3 = cl[1]
		var dir: Vector3 = cl[2]
		k.bone("roots%da" % c, cl[0], start, start + dir * cl[3] * 0.5)
		k.bone("roots%db" % c, "roots%da" % c, start + dir * cl[3] * 0.5, start + dir * cl[3])
	k.finish_bones()

	k.loft([Vector3(0, 0.94, 0.0), Vector3(0, 1.0, 0.0), Vector3(0, 1.08, 0.0), Vector3(0, 1.27, 0.0), Vector3(0, 1.43, -0.005),
			Vector3(0, 1.53, -0.01), Vector3(0, 1.62, -0.015), Vector3(0, 1.7, -0.02)],
		[Vector2(0.12, 0.09), Vector2(0.15, 0.1), Vector2(0.16, 0.105), Vector2(0.1, 0.075), Vector2(0.125, 0.09),
			Vector2(0.135, 0.095), Vector2(0.15, 0.08), Vector2(0.045, 0.045)],
		BODY, ["hips", "spine", "chest", "neck"], 24, true, false, Callable(), 6)
	k.loft([Vector3(0, 1.66, -0.015), Vector3(0, 1.74, -0.025), Vector3(0, 1.8, -0.03)], [0.042, 0.037, 0.04], BODY, ["chest", "neck", "head"], 12, false, false)
	k.blob(Vector3(0, 1.865, -0.035), Vector3(0.083, 0.108, 0.093), BODY, ["head"], Basis(Vector3.RIGHT, -0.08), 20, 14)

	for i in range(caps.size()):
		var cap: Array = caps[i]
		var base: Vector3 = cap[0]
		var bend: Vector3 = cap[1]
		var top: Vector3 = cap[2]
		var radius: float = cap[3]
		var stalk_r := 0.022 + radius * 0.05
		k.loft([base - (bend - base).normalized() * 0.05, base, bend, top], [stalk_r * 1.5, stalk_r * 1.35, stalk_r, stalk_r * 0.9],
			STALK, ["chest", "stalk%d" % i, "cap%d" % i], 10, false, false, Callable(), 5)
		var up := (top - bend).normalized()
		var across := up.cross(Vector3.FORWARD).normalized()
		var basis := Basis(across, up, across.cross(up))
		var cap_fx := func(u: Vector3) -> Array:
			if u.y < 0.0:
				var stripe := 0.5 + 0.5 * sin(atan2(u.z, u.x) * 38.0)
				var col := GILL_DARK.lerp(GILL, stripe * smoothstep(0.15, 0.6, Vector2(u.x, u.z).length()))
				return [1.0, col, Vector3(1.0, 0.28, 1.0)]
			var rim := 1.0 - smoothstep(0.0, 0.35, u.y)
			return [1.0, CAP.lerp(CAP_RIM, rim * 0.8), Vector3(1.0, 0.55 + 0.25 * u.y, 1.0)]
		k.blob(top, Vector3(radius, radius * 0.62, radius), CAP, ["cap%d" % i], basis, 26, 14, cap_fx)

	for s in [1.0, -1.0]:
		var x := side_name(s)
		k.blob(Vector3(s * 0.18, 1.62, -0.01), Vector3(0.06, 0.06, 0.058), BODY, ["clav" + x, "uparm" + x], Basis(), 12, 9)
		k.loft([Vector3(s * 0.08, 1.63, -0.02), Vector3(s * 0.19, 1.63, -0.01), Vector3(s * 0.23, 1.44, -0.005), Vector3(s * 0.26, 1.25, 0.0),
				Vector3(s * 0.28, 1.07, -0.005), Vector3(s * 0.3, 0.9, -0.01)],
			[0.04, 0.05, 0.038, 0.033, 0.036, 0.024], BODY, ["chest", "clav" + x, "uparm" + x, "forearm" + x, "hand" + x], 12, false, false, Callable(), 5)
		k.blob(Vector3(s * 0.302, 0.85, -0.01), Vector3(0.018, 0.05, 0.038), BODY, ["forearm" + x, "hand" + x], Basis(), 10, 8)
		for f in range(3):
			var fid := k.id("finger%d%s" % [f, x])
			k.loft([k.heads[fid] + Vector3(0, 0.02, 0), k.heads[fid], (k.heads[fid] + k.tails[fid]) * 0.5 + Vector3(-s * 0.004, 0, 0), k.tails[fid]],
				[0.009, 0.009, 0.007, 0.0025], BODY, ["hand" + x, "finger%d%s" % [f, x]], 6, false, true, Callable(), 3)
		var thumb := k.id("thumb" + x)
		k.loft([k.heads[thumb], k.tails[thumb]], [0.009, 0.003], BODY, ["hand" + x, "thumb" + x], 6, false, true, Callable(), 3)
		k.loft([Vector3(s * 0.08, 1.14, 0.0), Vector3(s * 0.105, 0.82, -0.01), Vector3(s * 0.11, 0.55, -0.02), Vector3(s * 0.112, 0.33, 0.0),
				Vector3(s * 0.115, 0.09, 0.02)],
			[0.074, 0.058, 0.04, 0.043, 0.026], BODY, ["hips", "thigh" + x, "shin" + x, "foot" + x], 14, true, false, Callable(), 5)
		k.loft([Vector3(s * 0.115, 0.05, 0.055), Vector3(s * 0.115, 0.06, 0.01), Vector3(s * 0.118, 0.03, -0.07)],
			[Vector2(0.025, 0.025), Vector2(0.03, 0.028), Vector2(0.035, 0.014)], BODY, ["shin" + x, "foot" + x, "toe" + x], 10, true, false)
		# Root-like toes spreading over the ground.
		for t in range(5):
			var ang := (t - 2) * 0.32
			var dir := Vector3(sin(ang) * s, 0, -cos(ang))
			var start := Vector3(s * 0.118, 0.025, -0.07)
			k.loft([start, start + dir * 0.07 + Vector3(0, -0.008, 0), start + dir * 0.15 + Vector3(0, -0.016, 0)],
				[0.009, 0.006, 0.0015], BODY.lerp(ROOT, 0.5), ["foot" + x, "toe" + x], 6, false, true, Callable(), 3)
		# Thorn growths up the shins and forearms.
		for t in range(9):
			var on_shin := t < 6
			var y := (0.18 + t * 0.07) if on_shin else (1.04 + (t - 6) * 0.08)
			var axis_x: float = (0.112 if on_shin else 0.285) * s
			var ang := rng.randf_range(-1.6, 1.6)
			var out := Vector3(cos(ang) * s, rng.randf_range(0.1, 0.5), -sin(ang) * 0.8).normalized()
			var base := Vector3(axis_x, y, 0.0) + Vector3(out.x, 0, out.z).normalized() * (0.03 if on_shin else 0.02)
			var length := rng.randf_range(0.04, 0.09)
			k.spike([base - out * 0.01, base + out * length * 0.5, base + out * length], 0.011, THORN,
				["shin" + x if on_shin else "forearm" + x], 6, 2)

	# Branching roots: a main strand with side branches and short spiky twigs.
	for c in range(clusters.size()):
		var cl: Array = clusters[c]
		var start: Vector3 = cl[1]
		var dir: Vector3 = cl[2]
		var length: float = cl[3]
		var cand := [cl[0], "roots%da" % c, "roots%db" % c]
		var lateral := dir.cross(Vector3.UP).normalized()
		var main: Array[Vector3] = []
		for i in range(7):
			var f := i / 6.0
			main.append(start + dir * length * f + lateral * sin(f * 7.0 + c) * 0.035 * f + Vector3(0, 0, cos(f * 5.0 + c) * 0.025 * f))
		var main_sizes := []
		for i in range(7):
			main_sizes.append(lerpf(0.017, 0.002, i / 6.0))
		k.loft(main, main_sizes, ROOT, cand, 7, false, true, Callable(), 3)
		for b in range(5):
			var i := 1 + b
			var from: Vector3 = main[mini(i, 5)]
			var side := lateral * (1.0 if b % 2 == 0 else -1.0)
			var bdir := (dir * 0.6 + side * rng.randf_range(0.5, 0.9) + Vector3(0, rng.randf_range(-0.2, 0.2), rng.randf_range(-0.3, 0.3))).normalized()
			var blen := rng.randf_range(0.18, 0.34) * (1.0 - i / 9.0)
			var mid := from + bdir * blen * 0.5 + Vector3(0, -0.02, 0)
			var tip := from + bdir * blen + Vector3(0, -0.05, 0)
			k.loft([from, mid, tip], [lerpf(0.012, 0.004, i / 6.0), 0.005, 0.0012], ROOT, cand, 6, false, false, Callable(), 3)
			for twig in range(2):
				var tdir := (bdir + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.4, 0.5), rng.randf_range(-0.6, 0.6))).normalized()
				var tfrom: Vector3 = mid.lerp(tip, 0.3 + twig * 0.35)
				k.spike([tfrom, tfrom + tdir * 0.035, tfrom + tdir * 0.07], 0.004, ROOT, cand, 5, 2)
	return k.build_scene("Veilcap", material({
		"grain": 13.0, "variation": 0.24, "mottle_color": Color(0.55, 0.6, 0.5), "mottle": 0.4, "mottle_scale": 4.0,
		"wet": 0.35, "wrinkle": 0.45, "glow_floor": 0.0}))

# ---------------------------------------------------------------------------------------------
# THORNBACK: wide armoured brute, two branching bone spines on the back, small second arms,
# two amber eyes, hooked claws. Dark wet bark-brown plates with moss edges, bone-yellow claws.
# ---------------------------------------------------------------------------------------------
func thornback() -> Node3D:
	var BODY := Color(0.29, 0.22, 0.16, 0.0)
	var PLATE := Color(0.35, 0.27, 0.19, 0.0)
	var EDGE := Color(0.47, 0.39, 0.27, 0.0)
	var BELLY := Color(0.4, 0.33, 0.24, 0.0)
	var BONE := Color(0.79, 0.71, 0.52, 0.0)
	var BONE_DARK := Color(0.33, 0.26, 0.18, 0.0)
	var EYE := Color(1.0, 0.6, 0.15, 1.0)
	var MOUTH := Color(0.12, 0.05, 0.04, 0.0)
	var claw_tint := func(q: float) -> Color: return BONE_DARK.lerp(BONE, smoothstep(0.1, 0.45, q))
	var k := Kit.new()
	k.bone("root", "", Vector3.ZERO)
	k.bone("hips", "root", Vector3(0, 1.05, 0.1))
	k.bone("spine", "hips", Vector3(0, 1.35, 0.06))
	k.bone("chest", "spine", Vector3(0, 1.62, -0.04))
	k.bone("neck", "chest", Vector3(0, 1.78, -0.2))
	k.bone("head", "neck", Vector3(0, 1.86, -0.32), Vector3(0, 1.92, -0.62))
	k.bone("jaw", "head", Vector3(0, 1.8, -0.36), Vector3(0, 1.76, -0.6))
	for s in [1.0, -1.0]:
		var x := side_name(s)
		k.bone("thornA" + x, "chest", Vector3(s * 0.17, 1.8, 0.2))
		k.bone("thornB" + x, "thornA" + x, Vector3(s * 0.33, 2.45, 0.28), Vector3(s * 0.42, 2.9, 0.24))
		k.bone("clav" + x, "chest", Vector3(s * 0.18, 1.74, -0.02))
		k.bone("uparm" + x, "clav" + x, Vector3(s * 0.48, 1.72, 0.0))
		k.bone("forearm" + x, "uparm" + x, Vector3(s * 0.6, 1.24, -0.08))
		k.bone("hand" + x, "forearm" + x, Vector3(s * 0.65, 0.82, -0.12), Vector3(s * 0.66, 0.68, -0.14))
		for c in range(3):
			var z := -0.12 + (c - 1) * 0.07
			k.bone("claw%d%s" % [c, x], "hand" + x, Vector3(s * (0.66 - absf(c - 1) * 0.01), 0.7, z), Vector3(s * 0.66, 0.36, z - 0.22))
		k.bone("sarm" + x, "chest", Vector3(s * 0.19, 1.47, -0.17))
		k.bone("sfore" + x, "sarm" + x, Vector3(s * 0.27, 1.32, -0.28))
		k.bone("shand" + x, "sfore" + x, Vector3(s * 0.29, 1.16, -0.37), Vector3(s * 0.29, 1.06, -0.42))
		k.bone("thigh" + x, "hips", Vector3(s * 0.21, 1.03, 0.1))
		k.bone("shin" + x, "thigh" + x, Vector3(s * 0.29, 0.62, -0.12))
		k.bone("foot" + x, "shin" + x, Vector3(s * 0.3, 0.3, 0.16))
		k.bone("toe" + x, "foot" + x, Vector3(s * 0.32, 0.07, -0.06), Vector3(s * 0.33, 0.02, -0.3))
	k.finish_bones()

	# Banded armour: raised plate edges at regular intervals along a part.
	var bands := func(count: float, height: float) -> Callable:
		return func(s: float, a: float, _c: Vector3) -> Array:
			var phase := fposmod(s * count, 1.0)
			var ridge := smoothstep(0.55, 0.7, phase) * (1.0 - smoothstep(0.88, 1.0, phase))
			var back := maxf(-sin(a), 0.0)
			return [1.0 + ridge * height * (0.6 + 0.4 * back), PLATE.lerp(EDGE, ridge * 0.45)]
	var torso_fx := func(_s: float, a: float, c: Vector3) -> Array:
		var front := maxf(sin(a), 0.0)
		var back := maxf(-sin(a), 0.0)
		var phase := fposmod(c.y * 7.0, 1.0)
		var ridge := smoothstep(0.55, 0.7, phase) * (1.0 - smoothstep(0.88, 1.0, phase))
		var r := 1.0 + ridge * 0.05 * back + 0.06 * smoothstep(1.5, 1.7, c.y) * back
		var col := BODY.lerp(EDGE, ridge * back * 0.6)
		if front > 0.55:
			var belly_band := smoothstep(0.5, 0.62, fposmod(c.y * 9.0, 1.0))
			col = BELLY.lerp(BELLY.darkened(0.3), belly_band)
			r -= belly_band * 0.025
		return [r, col]
	k.loft([Vector3(0, 0.92, 0.12), Vector3(0, 1.08, 0.13), Vector3(0, 1.3, 0.1), Vector3(0, 1.5, 0.04), Vector3(0, 1.66, -0.04),
			Vector3(0, 1.78, -0.13), Vector3(0, 1.86, -0.24)],
		[Vector2(0.21, 0.16), Vector2(0.25, 0.19), Vector2(0.24, 0.2), Vector2(0.32, 0.25), Vector2(0.4, 0.27), Vector2(0.3, 0.22), Vector2(0.15, 0.13)],
		BODY, ["hips", "spine", "chest", "neck"], 28, true, false, torso_fx, 6)
	# Overlapping carapace plates down the back, with a row of short spikes along the ridge.
	var back_surface := [0.31, 0.3, 0.285, 0.255, 0.2]
	for i in range(5):
		var y := 1.2 + i * 0.13
		var z: float = back_surface[i] - 0.015
		var plate_fx := func(u: Vector3) -> Array:
			return [1.0, PLATE.lerp(EDGE, smoothstep(0.55, 0.9, Vector2(u.x, u.y).length()) * 0.7)]
		k.blob(Vector3(0, y, z), Vector3(0.21 + i * 0.025, 0.1, 0.045), PLATE, ["hips", "spine", "chest"], Basis(Vector3.RIGHT, 0.2 + i * 0.1), 18, 10, plate_fx)
		k.spike([Vector3(0, y + 0.03, z + 0.01), Vector3(0, y + 0.08, z + 0.07), Vector3(0, y + 0.11, z + 0.13)], 0.028, BONE_DARK.lerp(BONE, 0.5), ["hips", "spine", "chest"], 6, 2)
	k.loft([Vector3(0, 1.68, -0.08), Vector3(0, 1.79, -0.2), Vector3(0, 1.86, -0.3)], [0.17, 0.15, 0.12], BODY, ["chest", "neck", "head"], 16, false, false)

	# Head: arrowhead crest, heavy brows, two amber eyes, toothed jaw.
	var head_fx := func(u: Vector3) -> Array:
		var front := maxf(-u.z, 0.0)
		var r := 1.0 + 0.22 * exp(-u.x * u.x * 70.0) * maxf(u.y, 0.0)
		r -= 0.18 * smoothstep(0.5, 1.0, front) * absf(u.x)
		var col := PLATE.lerp(EDGE, exp(-u.x * u.x * 70.0) * maxf(u.y, 0.0))
		if u.y < -0.3 and front > 0.2:
			col = MOUTH
		return [r, col]
	k.blob(Vector3(0, 1.89, -0.44), Vector3(0.15, 0.15, 0.24), PLATE, ["neck", "head"], Basis(Vector3.RIGHT, -0.12), 22, 16, head_fx)
	k.spike([Vector3(0, 1.99, -0.47), Vector3(0, 2.1, -0.38), Vector3(0, 2.24, -0.25)], 0.07, BONE_DARK.lerp(BONE, 0.65), ["head"], 8, 3)
	k.blob(Vector3(0, 1.79, -0.5), Vector3(0.12, 0.055, 0.17), BODY, ["jaw"], Basis(Vector3.RIGHT, 0.15), 16, 8)
	for s in [1.0, -1.0]:
		k.blob(Vector3(s * 0.098, 1.93, -0.58), Vector3(0.034, 0.028, 0.034), EYE, ["head"], Basis(), 12, 8)
		k.blob(Vector3(s * 0.1, 1.966, -0.565), Vector3(0.058, 0.024, 0.05), PLATE.lerp(EDGE, 0.4), ["head"], Basis(Vector3.FORWARD, -s * 0.3), 12, 6)
		for t in range(4):
			var tz := -0.47 - t * 0.05
			var tx: float = s * (0.1 - t * 0.019)
			k.spike([Vector3(tx, 1.835, tz), Vector3(tx, 1.805, tz - 0.005), Vector3(tx, 1.78, tz - 0.01)], 0.012, BONE, ["head"], 5, 2)
			k.spike([Vector3(tx * 0.9, 1.81, tz - 0.02), Vector3(tx * 0.9, 1.835, tz - 0.025), Vector3(tx * 0.9, 1.855, tz - 0.03)], 0.01, BONE, ["jaw"], 5, 2)

	for s in [1.0, -1.0]:
		var x := side_name(s)
		# Back spines that branch into a cross of tines at the top.
		var thorn_fx := func(sv: float, _a: float, _c: Vector3) -> Array:
			return [1.0 + 0.25 * exp(-pow((fposmod(sv * 4.0, 1.0) - 0.5) / 0.08, 2.0)), BONE_DARK.lerp(BONE, smoothstep(0.0, 0.5, sv))]
		var top := Vector3(s * 0.42, 2.9, 0.24)
		k.loft([Vector3(s * 0.12, 1.72, 0.14), Vector3(s * 0.17, 1.82, 0.2), Vector3(s * 0.26, 2.15, 0.27), Vector3(s * 0.33, 2.45, 0.28), top],
			[0.08, 0.07, 0.05, 0.04, 0.03], BONE, ["chest", "thornA" + x, "thornB" + x], 10, false, false, thorn_fx, 5)
		k.blob(top, Vector3(0.045, 0.05, 0.045), BONE, ["thornB" + x], Basis(), 10, 8)
		for tine in [Vector3(0, 0.2, -0.01), Vector3(s * 0.19, 0.05, 0.0), Vector3(-s * 0.15, 0.07, 0.02), Vector3(0.0, 0.04, 0.17), Vector3(s * 0.04, -0.06, -0.14)]:
			k.spike([top, top + tine * 0.55 + Vector3(0, 0.02, 0), top + tine], 0.028, BONE, ["thornB" + x], 7, 3)
		# Shoulder pauldron.
		var pauldron_fx := func(u: Vector3) -> Array:
			var ridge := smoothstep(0.6, 0.75, fposmod(u.y * 2.5 + 0.2, 1.0))
			return [1.0 + ridge * 0.07, PLATE.lerp(EDGE, ridge * 0.8)]
		k.blob(Vector3(s * 0.43, 1.82, 0.01), Vector3(0.2, 0.15, 0.22), PLATE, ["clav" + x, "uparm" + x, "chest"], Basis(Vector3.FORWARD, s * 0.35), 20, 12, pauldron_fx)
		# Main arms: thick, banded, ending in three hooked claws.
		k.loft([Vector3(s * 0.28, 1.74, 0.0), Vector3(s * 0.48, 1.72, 0.0), Vector3(s * 0.55, 1.48, -0.04), Vector3(s * 0.6, 1.24, -0.08),
				Vector3(s * 0.63, 1.02, -0.1), Vector3(s * 0.65, 0.82, -0.12)],
			[0.13, 0.135, 0.105, 0.095, 0.1, 0.075], PLATE, ["chest", "clav" + x, "uparm" + x, "forearm" + x, "hand" + x], 16, false, false, bands.call(9.0, 0.06), 5)
		for sp in range(3):
			var y := 1.16 - sp * 0.12
			var base := Vector3(s * (0.6 + sp * 0.015 + 0.06), y, -0.06 + sp * 0.01)
			k.spike([base, base + Vector3(s * 0.08, 0.03, 0.06), base + Vector3(s * 0.14, 0.05, 0.11)], 0.025, BONE_DARK.lerp(BONE, 0.6), ["forearm" + x], 6, 2)
		k.blob(Vector3(s * 0.655, 0.76, -0.12), Vector3(0.09, 0.1, 0.1), PLATE, ["forearm" + x, "hand" + x], Basis(), 14, 10)
		for c in range(3):
			var cid := k.id("claw%d%s" % [c, x])
			var base: Vector3 = k.heads[cid]
			var fan: float = s * (c - 1)
			k.spike([base + Vector3(0, 0.05, 0.02), base, base + Vector3(fan * 0.02, -0.14, -0.04), base + Vector3(fan * 0.05, -0.27, -0.13), base + Vector3(fan * 0.08, -0.33, -0.25)],
				0.036, claw_tint, ["hand" + x, "claw%d%s" % [c, x]], 8, 4)
		# Small second arms under the main ones.
		k.loft([Vector3(s * 0.15, 1.5, -0.12), Vector3(s * 0.19, 1.47, -0.17), Vector3(s * 0.27, 1.32, -0.28), Vector3(s * 0.29, 1.16, -0.37)],
			[0.05, 0.048, 0.038, 0.03], BODY, ["chest", "sarm" + x, "sfore" + x, "shand" + x], 10, false, false, bands.call(5.0, 0.12), 4)
		for c in range(2):
			var base := Vector3(s * (0.29 + (c - 0.5) * 0.03), 1.13, -0.39)
			k.spike([base + Vector3(0, 0.03, 0.01), base, base + Vector3(0, -0.07, -0.03), base + Vector3(0, -0.12, -0.09)], 0.016, BONE, ["shand" + x], 6, 3)
		# Digitigrade legs: thick thighs, forward knee, high hock, clawed toes.
		k.loft([Vector3(s * 0.18, 1.1, 0.1), Vector3(s * 0.22, 1.0, 0.08), Vector3(s * 0.27, 0.82, -0.02), Vector3(s * 0.29, 0.62, -0.12),
				Vector3(s * 0.295, 0.45, 0.02), Vector3(s * 0.3, 0.3, 0.16), Vector3(s * 0.31, 0.16, 0.05), Vector3(s * 0.32, 0.07, -0.06)],
			[0.16, 0.17, 0.15, 0.1, 0.085, 0.07, 0.062, 0.06], PLATE, ["hips", "thigh" + x, "shin" + x, "foot" + x, "toe" + x], 16, false, true, bands.call(8.0, 0.07), 5)
		k.spike([Vector3(s * 0.3, 0.3, 0.16), Vector3(s * 0.3, 0.27, 0.24), Vector3(s * 0.3, 0.21, 0.3)], 0.03, BONE, ["foot" + x], 6, 2)
		for t in range(3):
			var off := (t - 1) * 0.055
			var base := Vector3(s * (0.32 + off), 0.07, -0.08)
			k.spike([base + Vector3(0, 0.02, 0.03), base, base + Vector3(s * off * 0.4, -0.01, -0.12), base + Vector3(s * off * 0.6, -0.05, -0.2)],
				0.03, claw_tint, ["foot" + x, "toe" + x], 7, 3)
	return k.build_scene("Thornback", material({
		"grain": 9.0, "variation": 0.4, "mottle_color": Color(0.16, 0.13, 0.1), "mottle": 0.5, "mottle_scale": 3.0,
		"moss_color": Color(0.21, 0.27, 0.12), "moss": 0.65, "wet": 0.4, "wrinkle": 0.6, "glow_floor": 0.35}))
