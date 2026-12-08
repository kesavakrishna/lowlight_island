extends SceneTree
# Review pictures of another player's figure (net/session.gd Remote), without a second copy of the game:
# a figure fed made-up states on open ground, as if a friend were walking, crouching, running, swimming,
# and walking at night with the flashlight on. Windowed:
#   Godot_console.exe --path . --windowed --resolution 1600x900 --script net/preview_remote.gd
# Writes world/review/multiplayer/figure_*.png.

const OUT := "res://world/review/multiplayer"

func _initialize() -> void:
	call_deferred("run")

func open_spot(game) -> Vector3:
	# Open, fairly level ground near the start: no canopy overhead and no big height change around.
	for r in range(20, 400, 10):
		for k in range(24):
			var a := k*TAU/24.0
			var p := Vector3(cos(a)*r, 0, sin(a)*r)
			var h: float = game.ground_surface_height(p)
			if h < 2.0 or game.canopy_cover(p) > 0.1 or game.water.depth_at(p+Vector3.UP*(h+0.2)) > 0.0:
				continue
			var level := true
			for d in [Vector3(6, 0, 0), Vector3(-6, 0, 0), Vector3(0, 0, 6), Vector3(0, 0, -6)]:
				if absf(game.ground_surface_height(p+d)-h) > 1.0 or game.canopy_cover(p+d) > 0.1:
					level = false
			if level:
				return Vector3(p.x, h, p.z)
	return Vector3.ZERO

func run() -> void:
	var game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	game.population.enabled = false
	root.add_child(game)
	await physics_frame
	game.started = true
	game.settings.visible = false
	game.hud.visible = false
	game.prompt.visible = false
	game.notice.visible = false
	var spot := open_spot(game)
	print("open ground at ", spot)
	var session = game.session
	session.passenger = load(session.PASSENGER)
	var figure = session.Remote.new()
	figure.setup(session.passenger.instantiate(), "Sam")
	session.add_child(figure)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	# The viewer stands 4.5 m away, looking at the figure from its front-left.
	var shots := [
		["walk", 60.0, 0, 4.7, Vector3(-1, 0, 0)],
		["run", 60.0, 0, 6.9, Vector3(-1, 0, 0)],
		["crouch", 60.0, 1, 2.25, Vector3(-1, 0, 0)],
		["stand", 60.0, 0, 0.0, Vector3(-1, 0, 0)],
		["night_flashlight", 0.0, 4, 4.7, Vector3(-1, 0, 0)],
	]
	for shot in shots:
		game.time = shot[1]
		game.update_light(game.time)
		var dir: Vector3 = shot[4]
		var yaw := atan2(-dir.x, -dir.z)
		var pos := spot
		figure.fresh = true
		var steps := 50
		for i in range(steps):
			pos += dir*float(shot[3])/20.0
			pos.y = game.ground_surface_height(pos)
			figure.receive(pos, yaw, -0.1, shot[2])
			for f in range(3):
				await process_frame
		# Look from the front-left of where the figure is now.
		var eye: Vector3 = figure.position+dir*3.6+Vector3(0, 0, 2.6)
		eye.y = game.ground_surface_height(eye)
		game.player.position = eye
		game.player.look_at(Vector3(figure.position.x, eye.y, figure.position.z))
		game.camera.position.y = 1.55
		game.camera.look_at(figure.position+Vector3.UP*0.9)
		for f in range(3):
			figure.receive(pos, yaw, -0.1, shot[2])
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/figure_%s.png" % [OUT, shot[0]])
		print("picture ", shot[0])
	game.free()
	await process_frame
	quit()
