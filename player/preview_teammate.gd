extends SceneTree
# A teammate's body on its own, for shaping the model and its movements quickly (no island). Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 640x480 --script player/preview_teammate.gd -- FOLDER SHOT...
# A shot is name:movement:moment:turn[:distance:height:look at:lens], with the moment from 0 to 1 through the movement,
# the turn in degrees (0 looks them in the face) and the rest in metres and degrees. Without shots: every movement.
# idle+shove shows a one-off move of the hands (player/arms.gd) instead, the moment from 0 to 1 through that.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://world/review/teammate")
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("14181a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8fa0a8")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_enabled = true
	sky.environment = env
	root.add_child(sky)
	for spec in [[Vector3(-38, 215, 0), Color("ffe9cf"), 2.2], [Vector3(-20, 20, 0), Color("8fb4d8"), 2.0]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = spec[0]
		sun.light_color = spec[1]
		sun.light_energy = spec[2]
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 12.0
		root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(30, 30)
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color("2c3230")
	ground.material_override = dirt
	root.add_child(ground)
	var mate = load("res://player/teammate.gd").new()
	root.add_child(mate)
	mate.dress(mate, load("res://net/survivor.gd").JACKETS[0])
	mate.lens.show()
	var camera := Camera3D.new()
	root.add_child(camera)
	var shots := Array(args.slice(1))
	if shots.is_empty():
		for movement in mate.anim.get_animation_list():
			for k in 4:
				shots.append("%s_%d:%s:%f:%d" % [movement, k, movement, k/4.0, 55])
	for shot in shots:
		var part: PackedStringArray = shot.split(":")
		var number := func(i: int, or_else: float) -> float: return float(part[i]) if part.size() > i else or_else
		var moment: float = number.call(2, 0.0)
		var hands := part[1].get_slice("+", 1) if "+" in part[1] else ""
		var movement := part[1].get_slice("+", 0)
		mate.anim.play(movement)
		mate.anim.seek(0.0 if hands != "" else moment*mate.anim.get_animation(movement).length, true)
		if hands != "":
			mate.use_hands(hands, moment*mate.Arms.gesture_length(hands), 0.0, 0.0)
		var turn := deg_to_rad(number.call(3, 0.0))
		var far: float = number.call(4, 4.2)
		camera.fov = number.call(7, 30.0)
		camera.position = Vector3(sin(turn)*far, number.call(5, 1.3), -cos(turn)*far)
		camera.look_at(Vector3(0, number.call(6, 0.95), 0))
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [folder, part[0]])
	quit()
