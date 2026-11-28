extends SceneTree
# World update review pictures: the views the owner compares with the reference shots. Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_look.gd -- <seed> <folder name>
# Writes each view and a contact sheet (sheet.jpg, 2 columns) to world/review/look/<folder name>/.

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

# The highest dry ground within reach of a point (a natural lookout).
func lookout(g, around: Vector3, reach: float) -> Vector3:
	var best := around
	var best_h := -INF
	for k in range(160):
		var a := k*2.399
		var r := reach*sqrt((k+0.5)/160.0)
		var q := around+Vector3(cos(a), 0, sin(a))*r
		var h: float = g.ground_surface_height(q)
		if h > best_h and g.coast_depth(q) > 8.0 and not g.karst.in_rock(q, 1.5):
			best_h = h
			best = q
	return best

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	g.set_physics_process(false)
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var folder := ProjectSettings.globalize_path("res://world/review/look/%s" % (args[1] if args.size() > 1 else str(g.world_seed)))
	DirAccess.make_dir_recursive_absolute(folder)
	var camera: Camera3D = g.camera
	camera.fov = 76
	camera.far = 4000
	var v: float = lerpf(g.river_origin(1.0), g.river_mouth[0], 0.3)
	var river: Vector3 = g.axis*g.river_center(v)+g.side*v
	var ahead: Vector3 = g.axis*g.river_center(v+30.0)+g.side*(v+30.0)
	var mid := int(g.forest_walk.size()/2)
	var walk: Vector3 = g.forest_walk[mid]
	var walk_on: Vector3 = g.forest_walk[mini(mid+4, g.forest_walk.size()-1)]
	var marsh: Vector3 = g.swamps[0]
	var marsh_size: Vector2 = g.basin_sizes[0]
	var high := lookout(g, g.axis*300.0, 260.0)
	var w = g.water
	var views := {
		"Stream": [eye(g, river+g.axis*5.0), eye(g, ahead, 0.6), 80.0],
		"Forest": [eye(g, walk), eye(g, walk_on, 2.4), 75.0],
		"Marsh": [eye(g, marsh+Vector3(marsh_size.x*1.05, 0, 0)), eye(g, marsh-Vector3(marsh_size.x, 0, 0), 1.0), 90.0],
		"Overlook": [eye(g, high, 2.0), eye(g, Vector3.ZERO, 0.0), 70.0],
		"Lagoon": [eye(g, w.lagoon_center-w.lagoon_out*6.0, 1.7), w.lagoon_center+w.lagoon_out*70.0+Vector3.UP*-1.0, 88.0],
		"Night": [eye(g, walk), eye(g, walk_on, 2.4), 200.0],
		"Floor": [eye(g, walk+g.side*9.0), eye(g, walk_on+g.side*9.0, 0.2), 75.0],
		"MarshNight": [eye(g, marsh+Vector3(marsh_size.x*1.05, 0, 0)), eye(g, marsh-Vector3(marsh_size.x, 0, 0), 1.0), 205.0],
		"Aerial": [g.axis*-60.0+g.side*-140.0+Vector3.UP*160.0, g.axis*350.0+Vector3.UP*20.0, 85.0],
	}
	print("cascades %d, karst %s" % [g.cascades.size(), str(g.karst.counts)])
	if not g.cascades.is_empty():
		var c: Array = g.cascades[0]
		views["Cascade"] = [eye(g, c[1]+c[3]*15.0, 1.8), Vector3(c[0].x, lerpf(c[0].y, c[2], 0.5), c[0].z), 85.0]
	if not g.plains.is_empty():
		var plain: Vector3 = g.plains[0]
		var centre: Vector3 = g.axis*plain.x+g.side*plain.y
		views["Plain"] = [eye(g, centre-g.axis*plain.z*0.6), eye(g, centre+g.axis*plain.z, 3.0), 82.0]
	# A valley view toward the tallest tower, from open ground about 2.5 tower heights away.
	var best := Vector3.ZERO
	for s in g.karst.rock_sites:
		if s.y > best.y:
			best = s
	var tower := Vector3(best.x, 0, best.z)
	for k in range(24):
		var dir := Vector3(cos(k*TAU/24.0), 0, sin(k*TAU/24.0))
		var spot := tower+dir*140.0
		if g.coast_depth(spot) > 5.0 and g.karst_lift(spot, g.coast_depth(spot), spot.dot(g.axis)) < 2.0:
			views["Valley"] = [eye(g, spot), eye(g, tower, 30.0), 78.0]
			break
	if args.has("nowater"):
		for m in g.find_children("*", "MeshInstance3D", true, false):
			if m.material_override in g.waters:
				m.visible = false
	if args.has("nograss"):
		g.grass_layer.visible = false
	var only: Array = Array(args).filter(func(a: String) -> bool: return views.has(a))
	if not only.is_empty():
		for view in views.keys():
			if not only.has(view):
				views.erase(view)
	var shots: Array[Image] = []
	for view in views:
		var pose: Array = views[view]
		g.player.global_position = pose[0]-Vector3.UP*1.65  # the camera rides on the player: move the player first
		camera.global_position = pose[0]
		camera.look_at(pose[1], Vector3.UP)
		g.time = pose[2]
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
		for i in range(45):
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_jpg(folder+"/"+view+".jpg", 0.88)
		shots.append(image)
		print(view)
	var cell := Vector2i(800, 450)
	var sheet := Image.create(cell.x*2, cell.y*ceili(shots.size()/2.0), false, Image.FORMAT_RGB8)
	for i in range(shots.size()):
		var small := shots[i]
		small.convert(Image.FORMAT_RGB8)
		small.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(Vector2i.ZERO, cell), Vector2i((i%2)*cell.x, (i/2)*cell.y))
	sheet.save_jpg(folder+"/sheet.jpg", 0.85)
	print("sheet ", folder)
	quit()
