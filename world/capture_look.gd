extends SceneTree
# World update review pictures: the views the owner compares with the reference shots. Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_look.gd -- <seed> <folder name>
# Writes each view and a contact sheet (sheet.jpg, 2 columns) to world/review/look/<folder name>/.

func _initialize() -> void:
	call_deferred("run")

func eye(g, p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, maxf(g.ground_surface_height(p), g.gen.water_level_at(p))+lift, p.z)  # v7: stand above deep water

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
	for wait in range(600):  # world v7: let the far-tree impostors render first
		if g.impostors.ready_to_show: break
		await process_frame
	print("impostors ", g.impostors.atlases.size(), " species, ", g.impostors.layers.size(), " batches")
	g.set_physics_process(false)
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var folder := ProjectSettings.globalize_path("res://world/review/look/%s" % (args[1] if args.size() > 1 else str(g.world_seed)))
	DirAccess.make_dir_recursive_absolute(folder)
	var camera: Camera3D = g.camera
	camera.fov = 76
	camera.far = 4000
	# World v7: a stream view on the biggest river, looking downstream.
	var along: Array = g.river_points([0.45, 0.5])
	var river: Vector3 = along[0]
	var ahead: Vector3 = along[1]
	var side_step: Vector3 = (ahead-river).cross(Vector3.UP).normalized()*7.0
	river += side_step
	ahead += side_step*0.3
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
	# World v7: a far view from the highest dry ground on the island, looking across it toward the far coast,
	# and a plains vista at eye height across the biggest grassland.
	var top_i := 0
	for i in range(g.gen.N*g.gen.N):
		if g.gen.water_kind[i] == 0 and g.gen.height[i] > g.gen.height[top_i]:
			top_i = i
	var summit: Vector2 = g.gen.cell_pos(top_i%g.gen.N, top_i/g.gen.N)
	var peak := Vector3(summit.x, 0, summit.y)
	var across: Vector3 = (Vector3.ZERO-peak).normalized() if peak.length() > 50.0 else Vector3(1, 0, 0)
	views["Vista"] = [eye(g, peak, 32.0), eye(g, peak+across*700.0, -20.0), 80.0]  # above the canopy
	var widest: Vector2 = Vector2.ZERO
	for s in g.gen.seeds:
		if s[1] == g.gen.GRASS and g.gen.weight(Vector3(s[0].x, 0, s[0].y), g.gen.GRASS) > 0.7 and (widest == Vector2.ZERO or g.gen.fresh_distance_at(Vector3(s[0].x, 0, s[0].y)) > g.gen.fresh_distance_at(Vector3(widest.x, 0, widest.y))):
			widest = s[0]
	var meadow := Vector3(widest.x, 0, widest.y)
	# A few metres up, looking across the plain toward the nearest landmark tower (or the summit).
	var landmark := peak
	var landmark_d := INF
	for s in g.karst.rock_sites:
		if s.y > 10.0 and Vector2(s.x-meadow.x, s.z-meadow.z).length() < landmark_d:
			landmark_d = Vector2(s.x-meadow.x, s.z-meadow.z).length()
			landmark = Vector3(s.x, 0, s.z)
	views["PlainsVista"] = [eye(g, meadow, 4.0), eye(g, landmark, 25.0), 78.0]
	if not g.gen.falls.is_empty():  # world v7: the biggest waterfall, from downstream
		var best: Dictionary = g.gen.falls[0]
		for f in g.gen.falls:
			if f.drop > best.drop: best = f
		views["Waterfall"] = [eye(g, best.foot+best.dir*22.0+best.dir.cross(Vector3.UP)*6.0, 2.0), best.top.lerp(best.foot, 0.5), 85.0]
	# World v7: a gorge, standing in the river where it runs deepest into the highlands, looking downstream.
	var gorge_score := 0.0
	for r in g.gen.rivers:
		var pts: PackedVector3Array = r.points
		for k in range(0, pts.size()-12, 4):
			var score: float = g.gen.weight(pts[k], g.gen.HIGH)
			if score > gorge_score:
				gorge_score = score
				views["Gorge"] = [pts[k]+Vector3.UP*1.8, pts[k+12]+Vector3.UP*1.0, 84.0]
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
