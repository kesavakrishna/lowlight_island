extends SceneTree
# The arms on their own, for shaping the model and poses quickly (no island). Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script player/preview_arms.gd -- [folder]
# Writes first-person views of each pose and an outside view of the model.

class Stub:
	var me := preload("res://net/survivor.gd").new()
	var started := false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://world/review/arms-preview")
	DirAccess.make_dir_recursive_absolute(folder)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.55, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	ground.mesh = plane
	ground.position.y = -1.65
	root.add_child(ground)
	var eye := Camera3D.new()
	eye.fov = 76
	eye.near = 0.05
	root.add_child(eye)
	eye.current = true
	var arms = load("res://player/arms.gd").new()
	eye.add_child(arms)
	arms.setup(Stub.new())
	arms.visible = true
	var poses := {
		"Rest-forward": [arms.P(Vector3(0.16, -0.26, -0.42), Vector3(0, 0, -1), Vector3(0, -1, 0), 0.15, 0.2)],
		"Climb-grip": [arms.P(Vector3(0.14, -0.05, -0.4), Vector3(-0.2, 1, 0.1), Vector3(0, 0, -1), 0.55, 0.6),
			arms.P(Vector3(-0.12, -0.28, -0.42), Vector3(0.2, 1, 0.1), Vector3(0, 0, -1), 0.55, 0.6)],
		"Fist": [arms.P(Vector3(0.16, -0.24, -0.4), Vector3(0, 0.2, -1), Vector3(-0.4, -1, 0), 1.0, 1.0)],
		"Guard": [arms.P(Vector3(0.12, -0.1, -0.34), Vector3(0.05, 1.0, -0.25), Vector3(0, 0.1, -1), 0.3, 0.35)],
	}
	# One-off moves, each caught at its clearest moment (seconds in).
	for move in [["grab", 0.6], ["take", 0.38], ["place", 0.45], ["throw", 0.36], ["shove", 0.18], ["push", 0.4],
			["pry", 0.36], ["wrap", 0.62], ["snap", 0.24], ["raise", 0.8], ["land", 0.15], ["mantle", 0.2]]:
		var pose := []
		for left in [false, true]:
			var at = arms.gesture_pose(move[0], left, move[1])
			pose.append(at if at != null else (arms.mirrored(arms.HIDDEN) if left else arms.HIDDEN))
		poses[move[0]] = pose
	for view in poses:
		var pose: Array = poses[view]
		arms.hand[0] = pose[0]
		arms.hand[1] = pose[1] if pose.size() > 1 else arms.mirrored(pose[0])
		arms.apply_pose()
		for i in range(4):
			await RenderingServer.frame_post_draw
		print(view, " ", error_string(root.get_texture().get_image().save_jpg(folder + "/" + view + ".jpg", 0.9)))
	# From outside: the same hands, seen from the side and from the front.
	var outside := Camera3D.new()
	outside.fov = 40
	root.add_child(outside)
	arms.hand[0] = poses["Rest-forward"][0]
	arms.hand[1] = arms.mirrored(poses["Rest-forward"][0])
	arms.apply_pose()
	for view in [["Outside-side", Vector3(1.4, 0.1, -0.3)], ["Outside-front", Vector3(0.0, 0.05, -1.6)], ["Outside-above", Vector3(0.2, 1.2, -0.45)], ["Fist-front", Vector3(0.05, -0.1, -1.2)], ["Fist-side", Vector3(-0.9, -0.2, -0.5)]]:
		if view[0].begins_with("Fist"):
			arms.hand[0] = poses["Fist"][0]
			arms.hand[1] = arms.mirrored(poses["Fist"][0])
			arms.apply_pose()
		outside.position = view[1]
		outside.look_at(Vector3(0.0, -0.25, -0.35), Vector3.UP if view[0] != "Outside-above" else Vector3.FORWARD)
		outside.current = true
		for i in range(4):
			await RenderingServer.frame_post_draw
		print(view[0], " ", error_string(root.get_texture().get_image().save_jpg(folder + "/" + view[0] + ".jpg", 0.9)))
	quit()
