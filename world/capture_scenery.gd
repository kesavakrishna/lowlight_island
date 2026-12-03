extends SceneTree
# v9 beauty check (owner: the whole island should be full of beautiful views). Samples standing spots over
# the whole island, looks round from each in 8 directions and scores the view with a fan of rays:
#   * layering: a near frame (under 6 m), a middle ground (6-70 m), a far view (70-700 m) and some sky, in
#     proportions like the reference shots (a wall of trunks or an empty lawn both score low);
#   * water in view (rays that end under a water surface);
#   * relief: how much the far hits rise and fall (cliffs, ridges, falls).
# Prints the share of spots with a good view in some direction ("scenic coverage"), then captures the best
# views by day and by night and the worst by day, spread over the island. Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_scenery.gd -- <seed> [spots]
# Writes world/review/scenery/<seed>/ (best-N day.jpg, best-N night.jpg, worst-N.jpg, sheets).

const DAY_TIME := 80.0
const NIGHT_TIME := 200.0
const GOOD := 0.95  # a view at or above this counts as scenic

var g
var rng := RandomNumberGenerator.new()
var space: PhysicsDirectSpaceState3D

func _initialize() -> void:
	call_deferred("run")

func dry_spot(p: Vector3) -> bool:
	return g.coast_depth(p) > 6.0 and g.freshwater_distance(p) > 2.0 and not g.karst.in_rock(p, 1.0) and g.ground_grade(p) < 0.6 and g.tree_clearance(p, 1.0)

# [score, layering, water, relief] for a view from eye towards heading (radians).
func view_score(eye: Vector3, heading: float) -> Array:
	var near := 0
	var mid := 0
	var far := 0
	var sky := 0
	var wet := 0
	var heights: Array[float] = []
	var total := 0
	for row in range(7):
		var pitch := deg_to_rad(lerpf(-18.0, 22.0, row/6.0))
		for col in range(12):
			var yaw := heading+deg_to_rad(lerpf(-36.0, 36.0, col/11.0))
			var dir := Vector3(cos(yaw)*cos(pitch), sin(pitch), sin(yaw)*cos(pitch))
			var q := PhysicsRayQueryParameters3D.create(eye, eye+dir*700.0)
			q.exclude = [g.player.get_rid()]
			var hit := space.intersect_ray(q)
			total += 1
			if hit.is_empty():
				# Over the sea the ray may pass the horizon without a hit: water if it dips below sea level.
				if dir.y < 0.0:
					wet += 1
					far += 1
				else:
					sky += 1
				continue
			var at: Vector3 = hit.position
			var d := eye.distance_to(at)
			if d < 6.0:
				near += 1
			elif d < 70.0:
				mid += 1
			else:
				far += 1
				heights.append(at.y)
			if g.water.surface_at(at) > at.y+0.05:
				wet += 1
	var t := float(total)
	var layering := 1.0-(absf(near/t-0.18)+absf(mid/t-0.35)+absf(far/t-0.2)+absf(sky/t-0.27))
	var water := minf(wet/t/0.12, 1.0)
	var relief := 0.0
	if heights.size() > 3:
		var mean := 0.0
		for h in heights: mean += h
		mean /= heights.size()
		var spread := 0.0
		for h in heights: spread += (h-mean)*(h-mean)
		relief = minf(sqrt(spread/heights.size())/20.0, 1.0)
	return [layering+0.3*water+0.3*relief, layering, water, relief]

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = "user://scenery_save.json"
	story_script.lore_path = "user://scenery_lore.json"
	g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	var spots := int(args[1]) if args.size() > 1 else 400
	rng.seed = g.world_seed+313
	root.add_child(g)
	await physics_frame
	for wait in range(600):
		if g.impostors.ready_to_show: break
		await process_frame
	g.set_physics_process(false)
	g.population.enabled = false
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	space = g.player.get_world_3d().direct_space_state
	var views: Array = []  # [score, eye, heading, parts]
	var scenic := 0
	var tried := 0
	for attempt in range(spots*30):
		if tried >= spots: break
		var p := Vector3(rng.randf_range(-800, 800), 0, rng.randf_range(-800, 800))
		if not dry_spot(p): continue
		tried += 1
		var eye := Vector3(p.x, g.ground_surface_height(p)+1.65, p.z)
		var best := [-INF]
		for k in range(8):
			var h := k*TAU/8.0
			var s := view_score(eye, h)
			if s[0] > best[0]:
				best = [s[0], eye, h, s]
		views.append(best)
		if best[0] >= GOOD: scenic += 1
	views.sort_custom(func(a, b): return a[0] > b[0])
	var bands := {}
	for v in views:
		var band := snappedf(v[0], 0.1)
		bands[band] = int(bands.get(band, 0))+1
	print("scenery: %d spots, scenic coverage %.0f%% (best view >= %.2f)" % [tried, 100.0*scenic/maxf(tried, 1), GOOD])
	print("score bands: ", bands)
	# Best views spread at least 120 m apart; the worst likewise.
	var picks := spread(views, 8)
	var worst := spread(views.duplicate().slice(views.size()-60) if views.size() > 60 else views.duplicate(), 4, true)
	var folder := ProjectSettings.globalize_path("res://world/review/scenery/%d" % g.world_seed)
	DirAccess.make_dir_recursive_absolute(folder)
	var camera: Camera3D = g.camera
	camera.fov = 76
	camera.far = 4000
	var shots: Array[Image] = []
	var jobs: Array = []
	for i in range(picks.size()):
		jobs.append(["best-%d day" % (i+1), picks[i], DAY_TIME])
		jobs.append(["best-%d night" % (i+1), picks[i], NIGHT_TIME])
	for i in range(worst.size()):
		jobs.append(["worst-%d" % (i+1), worst[i], DAY_TIME])
	for job in jobs:
		var v: Array = job[1]
		var eye: Vector3 = v[1]
		var h: float = v[2]
		g.player.global_position = eye-Vector3.UP*1.65  # the camera rides on the player: move the player first
		camera.global_position = eye
		camera.look_at(eye+Vector3(cos(h), 0.02, sin(h)), Vector3.UP)
		g.time = job[2]
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
		for f in range(45):
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_jpg(folder+"/"+job[0]+".jpg", 0.88)
		shots.append(image)
		var parts: Array = v[3]
		print("%s at %s: score %.2f (layering %.2f, water %.2f, relief %.2f)" % [job[0], Vector3i(eye), parts[0], parts[1], parts[2], parts[3]])
	var cell := Vector2i(800, 450)
	for sheet_index in range(ceili(shots.size()/8.0)):
		var part := shots.slice(sheet_index*8, sheet_index*8+8)
		var sheet := Image.create(cell.x*2, cell.y*ceili(part.size()/2.0), false, Image.FORMAT_RGB8)
		for i in range(part.size()):
			var small: Image = part[i]
			small.convert(Image.FORMAT_RGB8)
			small.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(small, Rect2i(Vector2i.ZERO, cell), Vector2i((i%2)*cell.x, (i/2)*cell.y))
		sheet.save_jpg(folder+"/sheet%d.jpg" % (sheet_index+1), 0.85)
	for path in ["user://scenery_save.json", "user://scenery_lore.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit()

# Up to n views from the list (in order), each at least 120 m from those already taken.
func spread(list: Array, n: int, from_end := false) -> Array:
	var taken: Array = []
	var order := list.duplicate()
	if from_end:
		order.reverse()
	for v in order:
		if taken.size() >= n: break
		var ok := true
		for t in taken:
			if Vector2(t[1].x-v[1].x, t[1].z-v[1].z).length() < 120.0:
				ok = false
				break
		if ok:
			taken.append(v)
	return taken
