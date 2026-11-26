extends SceneTree
# Player-height pictures of the expedition sites for review: the keeper's cabin (outside and in),
# the lighthouse (dark by day, lit at night), the old mine (entrance and chamber), the flooded lab,
# under water at the locker, the summit weather station, the gorge camp and rope climb.
# Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_expedition.gd -- 1057 [folder]
# Pictures go to world/review/<seed>/expedition/ unless a folder is given.

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var script = load("res://island.gd")
	script.mode_read = true
	script.expedition_mode = true
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	g.set_physics_process(false)
	g.set_process(false)
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var folder: String = args[1] if args.size() > 1 else ProjectSettings.globalize_path("res://world/review/%d/expedition" % g.world_seed)
	DirAccess.make_dir_recursive_absolute(folder)
	var s = g.story
	var camera := Camera3D.new()
	camera.fov = 76
	g.add_child(camera)
	camera.current = true
	var right: Vector3 = s.cabin_dir.cross(Vector3.UP)
	var mouth: Vector3 = s.cell_center(s.mine_cells.back())
	var rope: Array = s.ropes[0] if not s.ropes.is_empty() else [s.camp, s.camp]
	var lab_flat := Vector3(s.lab.x, 0, s.lab.z)
	var lens: Vector3 = Vector3.ZERO
	for p in s.pickups:
		if p.id == "lens":
			lens = p.pos
	# [eye, look at, clock, indoor, lamp lit]
	var views := {
		"Cabin": [eye(g, s.cabin+s.cabin_dir*9.0+right*4.0), eye(g, s.cabin, 1.4), 90.0, 0.0, false],
		"Cabin-inside": [eye(g, s.cabin+s.cabin_dir*1.6, 2.0), eye(g, s.cabin-s.cabin_dir*2.0+right*0.6, 0.9), 90.0, 0.5, false],
		"Lighthouse": [eye(g, s.lighthouse-s.sea_dir*26.0+s.sea_dir.cross(Vector3.UP)*10.0), s.lighthouse+Vector3.UP*9.0, 90.0, 0.0, false],
		"Lighthouse-lit": [s.jetty_end+Vector3.UP*1.65, s.lighthouse+Vector3.UP*14.0, 200.0, 0.0, true],
		"Lighthouse-from-crash": [Vector3(0, g.ground_surface_height(Vector3.ZERO)+1.65, 0), s.lighthouse+Vector3.UP*17.0, 10.0, 0.0, true],
		"Mine": [eye(g, mouth+s.mine_dir*7.0, 2.2), eye(g, mouth, 1.3), 90.0, 0.0, false],
		"Mine-chamber": [s.cell_center(Vector2i(2, 0))+Vector3.UP*1.65, s.cell_center(Vector2i(0, 0))+Vector3.UP*0.6, 90.0, 1.0, false],
		"Lab": [eye(g, s.shore+s.lab_dir*3.0), Vector3(s.lab.x, 0.4, s.lab.z), 90.0, 0.0, false],
		"Underwater": [Vector3(lens.x, s.lab_floor+0.82, lens.z)+s.lab_dir*1.2, Vector3(lens.x, s.lab_floor+0.5, lens.z)-s.lab_dir*1.0, 90.0, 0.0, false],
		"Station": [eye(g, s.station+Vector3(-s.station.x, 0, -s.station.z).normalized()*11.0+Vector3(5, 0, 2)), eye(g, s.station, 1.4), 90.0, 0.0, false],
		"Camp-rope": [eye(g, s.camp+(s.camp-rope[0]).normalized()*6.0), eye(g, rope[0], 3.0), 90.0, 0.0, false],
	}
	for view in views:
		var pose: Array = views[view]
		camera.position = pose[0]
		camera.look_at(pose[1], Vector3.UP)
		g.player.position = pose[0]-Vector3.UP*1.65
		g.time = pose[2]
		g.indoor = pose[3]
		g.canopy_shade = g.canopy_cover(g.player.position)
		if pose[4]:
			s.lit = true
			s.lamp_light.show()
			s.beam.show()
			s.flare.show()
		s.water_veil.color.a = 0.0
		g.update_light()
		await shoot(view, folder)
	# Stage 3-5 views: optional sites, the lighthouse room, weather and the new creatures.
	var x = s.sites
	s.lit = false
	s.lamp_light.hide()
	s.beam.hide()
	s.flare.hide()
	var stalker: Dictionary = s.threats.stalkers[0]
	var extra := {
		"Lighthouse-room": [s.lighthouse+s.sea_dir*1.4+Vector3.UP*1.65, s.door_point()+Vector3.UP*1.2, 90.0, 0.7, ""],
		"Shipwreck": [eye(g, x.shipwreck+Vector3(9, 0, 5)), eye(g, x.shipwreck, 1.0), 90.0, 0.0, ""],
		"Sunken-plane": [eye(g, x.plane+Vector3(10, 0, 6), 2.2), Vector3(x.plane.x, 0.0, x.plane.z), 90.0, 0.0, ""],
		"Village": [eye(g, x.village+Vector3(14, 0, 7), 4.5), eye(g, x.village, 0.5), 90.0, 0.0, ""],
		"Watchtower": [eye(g, x.tower+Vector3(14, 0, 6)), eye(g, x.tower, 5.0), 90.0, 0.0, ""],
		"Sinkhole": [eye(g, x.sinkhole+Vector3(8, 0, 3), 2.6), eye(g, x.sinkhole, 0.0), 90.0, 0.0, ""],
		"Storm": [eye(g, open_spot(g, s.station), 1.65), eye(g, s.station, 2.0), 90.0, 0.0, "storm"],
		"Blood-moon": [eye(g, s.lighthouse-s.sea_dir*30.0), s.lighthouse+Vector3.UP*20.0, 200.0, 0.0, "blood"],
		"Mire-Stalker": [stalker.body.position+Vector3(4, 1.4, 3), stalker.body.position, 200.0, 0.0, "stalker"],
		"Lowlight": [eye(g, open_spot(g, s.cabin)), eye(g, open_spot(g, s.cabin), 0.0)+Vector3(0, 6, 0), 90.0, 0.0, "lowlight"],
	}
	for view in extra:
		var pose: Array = extra[view]
		camera.position = pose[0]
		g.player.position = pose[0]-Vector3.UP*1.65
		g.time = pose[2]
		g.indoor = pose[3]
		g.weather_dim = 1.0 if pose[4] == "storm" else 0.0
		s.weather.rain.emitting = pose[4] == "storm"
		s.weather.rain.global_position = pose[0]+Vector3.UP*9.0
		g.moon_tint = Color("d2483a") if pose[4] == "blood" else Color("9cbcf0")
		if pose[4] == "stalker":
			stalker.body.show()
			stalker.state = "stalk"
		if pose[4] == "lowlight":
			s.threats.spawn_lowlight(pose[0])
			var body: Node3D = s.threats.lowlight.body
			var ahead: Vector3 = pose[0]+Vector3(14, 0, 4)
			body.position = Vector3(ahead.x, g.ground_surface_height(ahead), ahead.z)
			body.look_at(Vector3(pose[0].x, body.position.y, pose[0].z), Vector3.UP, true)
			pose[1] = body.position+Vector3.UP*5.5
		camera.look_at(pose[1], Vector3.UP)
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
		await shoot(view, folder)
	quit()

func open_spot(g, near: Vector3) -> Vector3:
	for k in range(400):
		var a := k*2.399
		var p: Vector3 = near+Vector3(cos(a), 0, sin(a))*(20.0+k*0.5)
		if g.coast_depth(p) > 10.0 and g.canopy_cover(p) < 0.05 and g.tree_clearance(p, 6.0) and g.swamp_weight(p) < 0.1:
			return p
	return near

func shoot(view: String, folder: String) -> void:
	for i in range(30):
		await RenderingServer.frame_post_draw
	if true:
		var image := root.get_texture().get_image()
		if view == "Underwater":  # the HUD veil is hidden with the CanvasLayers; tint the picture the same way
			for y in range(image.get_height()):
				for x in range(image.get_width()):
					image.set_pixel(x, y, image.get_pixel(x, y).lerp(Color(0.08, 0.3, 0.32), 0.42))
		print(view, " ", error_string(image.save_jpg(folder+"/"+view+".jpg", 0.85)))
