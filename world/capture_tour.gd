extends SceneTree
# v8 island tour: player-height pictures across the whole island for an art audit. Every region, cliffs,
# limestone towers, a river, a lake, a waterfall, the summit view, the coast from the sea, close-ups of a
# tree and a boulder, dusk and night. Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_tour.gd -- <seed>
# Writes each view and contact sheets (8 views each) to world/review/tour/<seed>/.

const DAY_TIME := 80.0
const DUSK_TIME := 138.0
const NIGHT_TIME := 200.0

var g
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	call_deferred("run")

func eye(p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, maxf(g.ground_surface_height(p), g.gen.water_level_at(p))+lift, p.z)

func dry_land(p: Vector3) -> bool:
	return g.coast_depth(p) > 6.0 and g.freshwater_distance(p) > 3.0 and not g.karst.in_rock(p, 1.5) and g.ground_grade(p) < 0.6

# A random dry spot whose generator region is `r` (weight above 0.7).
func spot_in(r: int) -> Vector3:
	for attempt in range(4000):
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		if g.gen.weight(p, r) > 0.7 and dry_land(p) and g.tree_clearance(p, 1.0):
			return p
	return Vector3.INF

# The world position of the first placed model of `kind` (a single model or one in a batch).
func instance_of(kind: String) -> Vector3:
	if not g.flora.has(kind):
		return Vector3.INF
	var shape: Mesh = g.flora[kind]
	for node in g.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D and node.mesh == shape:
			return node.global_position
		if node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh == shape and node.multimesh.instance_count > 0:
			return node.global_transform*node.multimesh.get_instance_transform(0).origin
	return Vector3.INF

# A river node whose level drops more than 0.8 m to a wet neighbour, and a dry stand 12 m off it.
func steep_river() -> Array:
	var gen = g.gen
	var N: int = gen.N
	for i in range(N+1, N*N-N-1):
		if gen.water_kind[i] != gen.RIVER:
			continue
		for o in [1, N]:
			if gen.water_kind[i+o] != 0 and absf(gen.water_level[i]-gen.water_level[i+o]) > 0.8:
				var c: Vector2 = gen.cell_pos(i%N, i/N)
				var t := Vector3(c.x, gen.water_level[i], c.y)
				for k in range(12):
					var p := t+Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))*12.0
					if dry_land(p):
						return [p, t]
	return []

# A dry spot near cells carrying a topology flag, and the flagged point it faces.
func near_flag(flag: int, stand_off: float) -> Array:
	var cells: Array[Vector3] = []
	var N: int = g.gen.N
	for i in range(0, N*N, 7):
		if g.gen.topology[i] & flag:
			var c: Vector2 = g.gen.cell_pos(i%N, i/N)
			cells.append(Vector3(c.x, 0, c.y))
	cells.shuffle()
	for target in cells.slice(0, 300):
		for k in range(12):
			var d := Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))
			var p: Vector3 = target+d*stand_off
			if dry_land(p) and g.ground_surface_height(p) < g.ground_surface_height(target):
				return [p, target]
	return []

func run() -> void:
	var args := OS.get_cmdline_user_args()
	g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	rng.seed = g.world_seed+99
	root.add_child(g)
	await physics_frame
	for wait in range(600):
		if g.impostors.ready_to_show: break
		await process_frame
	g.set_physics_process(false)
	g.population.enabled = false
	for item in g.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var folder := ProjectSettings.globalize_path("res://world/review/tour/%d" % g.world_seed)
	DirAccess.make_dir_recursive_absolute(folder)
	var camera: Camera3D = g.camera
	camera.fov = 76
	camera.far = 4000
	var views := {}  # name -> [eye, target, time]
	var names := ["Grassland", "Forest", "Wetland", "Highland", "Beach"]
	for r in range(5):
		for n in range(2):
			var p := spot_in(r)
			if p == Vector3.INF: continue
			var a := rng.randf()*TAU
			views["%s %d" % [names[r], n+1]] = [eye(p), eye(p+Vector3(cos(a), 0, sin(a))*60.0, 1.2), DAY_TIME]
	var cliff := near_flag(g.gen.T_CLIFF, 28.0)
	if not cliff.is_empty():
		views["Cliff face"] = [eye(cliff[0]), eye(cliff[1], 3.0), DAY_TIME]
	var steep := near_flag(g.gen.T_STEEP, 18.0)
	if not steep.is_empty():
		views["Steep slope"] = [eye(steep[0]), eye(steep[1], 2.0), DAY_TIME]
	# The biggest limestone rock, from 45 m.
	var big := Vector3.ZERO
	for s in g.karst.rock_sites:
		if s.y > big.y: big = s
	if big.y > 0.0:
		var c := Vector3(big.x, 0, big.z)
		for k in range(16):
			var p := c+Vector3(cos(k*TAU/16.0), 0, sin(k*TAU/16.0))*(big.y+40.0)
			if dry_land(p):
				views["Limestone tower"] = [eye(p), eye(c, 12.0), DAY_TIME]
				break
	var along: Array = g.river_points([0.3, 0.36])
	views["River"] = [eye(along[0]+Vector3(6, 0, 0)), eye(along[1], 0.5), DAY_TIME]
	if not g.gen.lakes.is_empty():
		var lake: Dictionary = g.gen.lakes[0]
		var lc: Vector3 = lake.center
		for k in range(24):
			var p: Vector3 = lc+Vector3(cos(k*TAU/24.0), 0, sin(k*TAU/24.0))*(maxf(lake.radius.x, lake.radius.y)+14.0)
			if dry_land(p):
				views["Lake shore"] = [eye(p), eye(Vector3(lc.x, 0, lc.z), 0.5), DAY_TIME]
				break
	if not g.gen.falls.is_empty():
		var f: Dictionary = g.gen.falls[0]
		views["Waterfall"] = [eye(f.foot+f.dir*20.0), f.top.lerp(f.foot, 0.4), DAY_TIME]
	# The summit, looking across the island (far trees and impostors).
	var top := Vector3.ZERO
	var top_h := -INF
	for i in range(3000):
		var p := Vector3(rng.randf_range(-800, 800), 0, rng.randf_range(-800, 800))
		var h: float = g.ground_surface_height(p)
		if h > top_h and dry_land(p):
			top_h = h
			top = p
	views["Summit view"] = [eye(top, 2.0), Vector3(0, 10, 0), DAY_TIME]
	# The island from the sea: 160 m off the lagoon, at boat height.
	var off: Vector3 = g.water.lagoon_center+g.water.lagoon_out*160.0
	views["From the sea"] = [Vector3(off.x, 2.5, off.z), Vector3(g.water.lagoon_center.x, 12.0, g.water.lagoon_center.z), DAY_TIME]
	# Close-ups: a forest tree trunk and a boulder.
	var forest := spot_in(1)
	if forest != Vector3.INF:
		views["Tree close-up"] = [eye(forest, 1.2), eye(forest+Vector3(5, 0, 2), 6.0), DAY_TIME]
	for many in g.find_children("*", "MultiMeshInstance3D", true, false):
		if views.has("Boulder close-up"): break
		var batch: MultiMesh = many.multimesh
		if not batch.mesh is ArrayMesh or not g.karst.boulder_meshes.has(batch.mesh): continue
		for i in range(batch.instance_count):
			var pose: Transform3D = batch.get_instance_transform(i)
			var size := pose.basis.get_scale().x
			var boulder: Vector3 = many.position+pose.origin
			var p := boulder+Vector3(size*2.0+2.0, 0, 0)
			if size > 2.2 and dry_land(p) and g.tree_clearance(p, 1.0):
				views["Boulder close-up"] = [eye(p), eye(boulder, 0.8), DAY_TIME]
				break
	views["Crash site"] = [eye(Vector3(6, 0, 4)), eye(Vector3(-40, 0, -30), 1.0), DAY_TIME]
	# A trail, looking along it (the first stretch found beyond the crash).
	if g.trails.built:
		for k in range(400):
			var a := k*0.7
			var p := Vector3(cos(a), 0, sin(a))*(60.0+k*0.8)
			if not g.trails.on(p) or not dry_land(p): continue
			for n in range(24):
				var q: Vector3 = p+Vector3(cos(n*TAU/24.0), 0, sin(n*TAU/24.0))*14.0
				if g.trails.on(q) and g.trails.on(p.lerp(q, 0.5), 1.5):
					views["Trail"] = [eye(p), eye(q, 0.3), DAY_TIME]
					break
			if views.has("Trail"): break
	# v9: a giant tree (world/giants.gd), from 24 m, looking up into its limbs.
	for s in g.giants.sites:
		var base: Vector3 = s[0].origin
		for k in range(12):
			var p := base+Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))*24.0
			if dry_land(p) and g.tree_clearance(p, 1.0):
				views["Giant"] = [eye(p), base+Vector3.UP*9.0, DAY_TIME]
				break
		if views.has("Giant"): break
	# v9: a small forest stream, a forest rock formation and a puddle (world/forest_features.gd).
	var ff = g.forest_features
	if not ff.brooks.is_empty():
		var line: PackedVector3Array = ff.brooks[0]
		var k := mini(12, line.size()-6)
		var ahead: Vector3 = (line[k+5]-line[k]).normalized()
		views["Forest stream"] = [eye(line[k]-ahead*2.0+ahead.cross(Vector3.UP)*1.0, 2.6), line[k+4], DAY_TIME]
	if not ff.formations.is_empty():
		var s: Vector3 = ff.formations[ff.formations.size()/2]
		for k in range(12):
			var p := s+Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))*9.0
			if dry_land(p) and g.tree_clearance(p, 1.0):
				views["Forest rocks"] = [eye(p, 2.8), s+Vector3.UP*0.8, DAY_TIME]
				break
	if not ff.puddles.is_empty():
		var pd: Array = ff.puddles[0]
		var c: Vector3 = pd[0]
		views["Puddle"] = [eye(c+Vector3(pd[1]+2.5, 0, 1.0), 2.6), c, DAY_TIME]
	var plain := spot_in(0)
	if plain != Vector3.INF:
		views["Dusk plain"] = [eye(plain), eye(plain+Vector3(70, 0, 20), 2.0), DUSK_TIME]
	# Verdant review: low views across open plains, and plain-to-forest edges (out of the plain, into the trees, and along).
	var edges := 0
	for attempt in range(6000):
		if edges >= 2: break
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		var f: float = g.gen.weight(p, 1)
		if f < 0.4 or f > 0.6 or not dry_land(p) or not g.tree_clearance(p, 1.0): continue
		var grad := Vector3(g.gen.weight(p+Vector3(4, 0, 0), 1)-g.gen.weight(p-Vector3(4, 0, 0), 1), 0, g.gen.weight(p+Vector3(0, 0, 4), 1)-g.gen.weight(p-Vector3(0, 0, 4), 1))
		if grad.length() < 0.02: continue
		grad = grad.normalized()
		var back := p-grad*22.0
		if not dry_land(back) or g.gen.weight(back, 1) > 0.3: continue
		edges += 1
		views["Edge into forest %d" % edges] = [eye(back), eye(p+grad*25.0, 1.0), DAY_TIME]
		var side := p-grad*6.0
		for back_off in [6.0, 9.0, 12.0, 15.0, 18.0]:
			side = p-grad*back_off
			if g.tree_clearance(side, 3.0): break
		if g.tree_clearance(side, 3.0):
			views["Edge along %d" % edges] = [eye(side), eye(side+grad.cross(Vector3.UP)*50.0+grad*8.0, 0.6), DAY_TIME]
	for n in range(2):
		var open := spot_in(0)
		if open != Vector3.INF:
			var a := rng.randf()*TAU
			views["Plain low %d" % (n+1)] = [eye(open, 1.1), eye(open+Vector3(cos(a), 0, sin(a))*40.0, 0.2), DAY_TIME]
	var edge := spot_in(1)
	if edge != Vector3.INF:
		views["Night forest"] = [eye(edge), eye(edge+Vector3(30, 0, 10), 2.0), NIGHT_TIME]
	# v9 review: the waterfall's pool up close, a steep river reach, the swamp, the glow and a strangler fig.
	if not g.gen.falls.is_empty():
		var f: Dictionary = g.gen.falls[0]
		var side_on: Vector3 = f.dir.cross(Vector3.UP)
		views["Fall pool"] = [eye(f.foot+f.dir*9.0+side_on*7.0, 1.6), f.foot, DAY_TIME]
		views["Fall night"] = [eye(f.foot+f.dir*14.0, 1.6), f.top.lerp(f.foot, 0.5), NIGHT_TIME]
	var steep_reach := steep_river()
	if steep_reach.size() == 2:
		views["River steep"] = [eye(steep_reach[0], 1.7), steep_reach[1], DAY_TIME]
	# The swamp: the middle of the largest stretch of marsh water, seen from 14 m off it.
	var gen = g.gen
	var best := Vector3.INF
	var best_n := 0
	for i in range(0, gen.N*gen.N, 3):
		if gen.water_kind[i] != gen.MARSH:
			continue
		var c: Vector2 = gen.cell_pos(i%gen.N, i/gen.N)
		var n := 0
		for k in range(16):
			var q := Vector3(c.x+cos(k*0.39)*float(k), 0, c.y+sin(k*0.39)*float(k))
			if gen.water_kind_at(q) == gen.MARSH:
				n += 1
		if n > best_n:
			best_n = n
			best = Vector3(c.x, 0, c.y)
	if best != Vector3.INF:
		for k in range(16):
			var p := best+Vector3(cos(k*TAU/16.0), 0, sin(k*TAU/16.0))*14.0
			if gen.water_kind_at(p) == 0:
				views["Swamp water"] = [eye(p, 1.7), best+Vector3(0, gen.water_level_at(best), 0), DAY_TIME]
				views["Swamp dusk"] = [eye(p, 1.7), best+Vector3(0, gen.water_level_at(best), 0), DUSK_TIME]
				break
	for kind in ["Stilt Mangrove", "Stilt-root Mangrove"]:
		var m := instance_of(kind)
		if m != Vector3.INF:
			var p := m+Vector3(9, 0, 6)
			views["Swamp " + kind] = [eye(p, 1.7), m+Vector3.UP*2.0, DUSK_TIME]
	var mush := instance_of("Giant Glow Mushroom A")
	if mush != Vector3.INF:
		views["Glow night"] = [eye(mush+Vector3(6, 0, 3), 1.6), mush+Vector3.UP*1.5, NIGHT_TIME]
	# Cohesion pass: the mossiest climbable tree on dry forest ground (world/nature.gd's moss field).
	var mossy := Vector3.INF
	var most := 0.5
	for site in g.perches:
		var p: Vector3 = site.pose.origin
		var m: float = g.nature.moss_at(p)
		if m > most and g.gen.weight(p, g.gen.FOREST) > 0.5 and dry_land(p+Vector3(6, 0, 3)):
			most = m
			mossy = p
	if mossy != Vector3.INF:
		views["Mossy grove"] = [eye(mossy+Vector3(6, 0, 3), 1.6), mossy+Vector3.UP*2.5, DAY_TIME]
	var fig := instance_of("Strangler Fig")
	if fig != Vector3.INF:
		views["Strangler fig"] = [eye(fig+Vector3(5, 0, 3), 1.6), fig+Vector3.UP*6.0, DAY_TIME]
	# Verdant pass: each of the new trees, from about 16 m.
	for kind in ["Canopy Monarch", "Parasol Tree", "Cloud Puff Tree", "Tiered Glade Tree", "Twin Fig", "Blossom Tree", "Fan Crown Palm"]:
		var at := instance_of(kind)
		if at != Vector3.INF:
			var tall: float = g.skeletons[kind].height
			views[kind] = [eye(at+Vector3(cos(at.x), 0, sin(at.x))*maxf(tall*0.75, 12.0), 1.6), at+Vector3.UP*tall*0.5, DAY_TIME]
	var shots: Array[Image] = []
	var labels: Array[String] = []
	var only: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray()  # optional: names to keep
	for view in views:
		if not only.is_empty() and not Array(only).any(func(w: String) -> bool: return view.contains(w)):
			continue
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
		labels.append(view)
		print(view, " at ", Vector3i(pose[0]))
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
		print("sheet %d: %s" % [sheet_index+1, ", ".join(labels.slice(sheet_index*8, sheet_index*8+8))])
	quit()
