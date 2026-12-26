extends SceneTree
# Speed pass: the faster lookups give exactly the answers of the full scans they replaced, the generator, whose
# loops are ready for worker threads, builds the same ground every time, and the merged distant plants are the same plants.
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-speed.gd
var g
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ")+what)
	if not ok:
		failures += 1

# The old nearby_tree: every tree, foot or trunk point within 3.6 m, the first one on a tie.
func scan_nearby(p: Vector3):
	var closest = null
	var best := 3.6
	for site in g.perches:
		var distance := minf(p.distance_to(site.base), p.distance_to(site.trunk))
		if distance < best:
			closest = site
			best = distance
	return closest

# The old tree_perch_at without a collider underfoot: the nearest trunk whose crown reaches you.
func scan_standing(pos: Vector3):
	var best = null
	var best_distance := INF
	for root in g.perches:
		var d := Vector2(pos.x-root.trunk.x, pos.z-root.trunk.z).length()
		if d < root.reach and d < best_distance:
			best = root
			best_distance = d
	if best != null and best.higher != null and absf(pos.y-best.higher.seat.y) < absf(pos.y-best.seat.y):
		return best.higher
	return best

func run() -> void:
	g = load("res://island.tscn").instantiate()
	g.world_seed = 1057
	root.add_child(g)
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var same := 0
	var standing_same := 0
	var found := 0
	var tried := 0
	g.player.position = Vector3(0, 500, 0)  # tree_perch_at only reads the collider underfoot at the player's own position
	for site in g.perches:
		for k in 3:
			var p: Vector3 = (site.base if k < 2 else site.trunk)+Vector3(rng.randf_range(-6, 6), rng.randf_range(-2, 2), rng.randf_range(-6, 6))
			var keep: Vector3 = g.player.position
			g.player.position = p
			var near = g.nearby_tree()
			g.player.position = keep
			tried += 1
			if near == scan_nearby(p):
				same += 1
			if scan_nearby(p) != null:
				found += 1
			if g.tree_perch_at(p) == scan_standing(p):
				standing_same += 1
	check(same == tried and found > tried/4, "the climb prompt finds the same tree as the full scan: %d/%d (%d in reach)" % [same, tried, found])
	check(standing_same == tried, "the tree you stand in is the same as the full scan's: %d/%d" % [standing_same, tried])
	var owners_same := 0
	var colliders := 0
	for site in g.perches:
		for fork in [site, site.higher]:
			if fork == null:
				continue
			for rid in fork.wood:
				colliders += 1
				var first := -1
				for i in g.perches.size():
					var r = g.perches[i]
					if rid in r.wood or (r.higher != null and rid in r.higher.wood):
						first = i
						break
				if g.perch_of_wood.get(rid, -2) == first:
					owners_same += 1
	check(owners_same == colliders and colliders > 0, "each branch collider belongs to the same tree as before: %d/%d" % [owners_same, colliders])
	var keep_preset: String = g.settings.preset
	var reach_of := {}
	for preset in ["Low", "Medium", "High", "Ultra"]:
		g.settings.preset = preset
		g.settings.apply()
		reach_of[preset] = g.caster_views.map(func(c: Node) -> float: return c.visibility_range_end)
	g.settings.preset = keep_preset
	g.settings.apply()
	var all_at := func(preset: String, d: float) -> bool: return reach_of[preset].all(func(r: float) -> bool: return is_equal_approx(r, d))
	check(not g.caster_views.is_empty() and all_at.call("Low", 130.0) and all_at.call("Medium", 160.0) and all_at.call("High", 230.0) and all_at.call("Ultra", 230.0),
		"the shadow-only trees reach 60 m past each preset's shadows, at most the 230 m they had (%d batches)" % g.caster_views.size())
	# Load time: bare() tests only the floors near you; the old one tested every floor.
	var floors: Array = g.trails.floors
	var bare_same := 0
	var under_floors := 0
	for k in 20000:
		var p := Vector3(rng.randf_range(-800, 800), 0, rng.randf_range(-800, 800))
		if k % 2 == 1 and not floors.is_empty():  # half of them by a floor's edge
			var f: Array = floors[(k/2) % floors.size()]
			p = f[0]+Vector3(rng.randf_range(-1.3, 1.3), 0, rng.randf_range(-1.3, 1.3))*f[1]
		var old: bool = g.trails.on(p) or floors.any(func(f: Array) -> bool: return Vector2(p.x-f[0].x, p.z-f[0].z).length() < f[1])
		if g.trails.bare(p) == old:
			bare_same += 1
		if old and not g.trails.on(p):
			under_floors += 1
	check(bare_same == 20000 and under_floors > 0, "bare ground is the same as the full scan's: %d/20000 (%d under floors)" % [bare_same, under_floors])
	# Drawing: the distant plant models are batched over 3 x 3 cells. Per species they must be the near plants that swap
	# to them: as many, at the same places (the sum of their positions) and with the same tints. A headless run's
	# renderer keeps no plant positions or tints, so there only the counts are compared (run it in a window for all).
	var windowed := DisplayServer.get_name() != "headless"
	var species_of := {}
	for k in g.flora:
		if g.flora[k] is Mesh:
			species_of[g.flora[k]] = String(k).trim_suffix(" distant")
	var tally := func(nodes: Array) -> Dictionary:
		var t := {}
		for n in nodes:
			var s: String = species_of[n.multimesh.mesh]
			if not t.has(s):
				t[s] = [0, Vector3.ZERO, Color(0, 0, 0, 0)]
			for i in n.multimesh.instance_count:
				t[s][0] += 1
				t[s][1] += (n.transform*n.multimesh.get_instance_transform(i)).origin
				t[s][2] += n.multimesh.get_instance_color(i)
		return t
	var near_t: Dictionary = tally.call(g.plant_chunks.filter(func(c: Node) -> bool: return c.has_meta("swap")))
	var far_nodes: Array = g.get_children().filter(func(c: Node) -> bool: return c is MultiMeshInstance3D and is_equal_approx(g.nature.fade_of(c).z, 19.99))
	var far_t: Dictionary = tally.call(far_nodes)
	var same_species := 0
	var near_count := 0
	for sp in near_t:
		var n: Array = near_t[sp]
		var f: Array = far_t.get(sp, [0, Vector3.INF, Color()])
		near_count += n[0]
		var tint_gap := Vector4(f[2].r-n[2].r, f[2].g-n[2].g, f[2].b-n[2].b, f[2].a-n[2].a).length()
		if f[0] == n[0] and (not windowed or f[1].distance_to(n[1]) < 0.001*n[0] and tint_gap < 0.001*n[0]):
			same_species += 1
	check(same_species == near_t.size() and near_t.size() == far_t.size() and near_count > 0,
		"the distant plant models are the near plants that swap to them: %d/%d species, %d plants in %d batches (were %d)%s" % [same_species, near_t.size(), near_count, far_nodes.size(),
		g.plant_chunks.filter(func(c: Node) -> bool: return c.has_meta("swap")).size(), "" if windowed else " (counts only: headless)"])
	# Drawing: whole squares of batches are switched off while out of reach (world/out_of_reach.gd). Whatever could be drawn
	# from where the eye is must be on, straight after a jump across the island and at every step of a run.
	var batches := []   # [a square, a batch's centre, how far it is drawn]
	for part in g.out_of_reach.turns:
		for s in part:
			for n in s[3]:
				batches.append([s, (n.global_transform*n.get_aabb()).get_center(), n.visibility_range_end+n.visibility_range_end_margin])
	var missing := 0
	var off := 0
	for i in 60:
		var eye: Vector3 = Vector3(rng.randf_range(-700, 700), rng.randf_range(1, 80), rng.randf_range(-700, 700)) if i%12 == 0 else g.out_of_reach.eyes[0]
		var way := Vector3.FORWARD.rotated(Vector3.UP, rng.randf()*TAU)
		for step in rng.randi_range(1, 30):
			eye += way*0.6   # faster than anything carries you
			g.out_of_reach.look(eye)
		for b in batches:
			if b[0][4]:
				off += 1
				if eye.distance_to(b[1]) <= b[2]:
					missing += 1
	check(missing == 0 and off > 30*batches.size(), "nothing within reach is ever switched off: %d missing, %d of %d batches off on average" % [missing, off/60, batches.size()])
	# The engine measures how far off a thing is from the middle of its box, so one that is wider than it is seen from is
	# gone while you stand at its edge (the small streams, the spores and the fish were). Headless, batches have no box.
	var gone := {}
	for n in g.find_children("*", "GeometryInstance3D", true, false):
		if n is MeshInstance3D and g.nature.fade_of(n).y > 0.0:
			continue   # a big tree's near model: its far model takes over
		var box: Vector3 = (n.global_transform*n.get_aabb()).size
		if n.visibility_range_end > 0.0 and Vector2(box.x, box.z).length()*0.5 > n.visibility_range_end:
			var look: String = n.material_override.shader.resource_path.get_file() if n.material_override is ShaderMaterial else ""
			gone["%s %s, %.0f m wide, seen from %.0f m" % [n.get_class(), look, maxf(box.x, box.z), n.visibility_range_end]] = true
	check(gone.is_empty(), "nothing is gone while you stand at its edge: %s%s" % [gone.keys().slice(0, 5), "" if windowed else " (single meshes only: headless)"])
	# Load time: a race between the generator's threads (when each_row runs them) would make two builds of one seed differ.
	var a = load("res://world/generator/worldgen.gd").new()
	var b = load("res://world/generator/worldgen.gd").new()
	a.build(1057)
	b.build(1057)
	var differ := []
	var compared := 0
	for prop in a.get_property_list():
		var v = a.get(prop.name)
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or typeof(v) == TYPE_OBJECT or prop.name == "noise":  # (the noise makers)
			continue
		compared += 1
		if v != b.get(prop.name):
			differ.append(prop.name)
	check(differ.is_empty() and compared > 10 and a.rng.state == b.rng.state,
		"two builds of one island's ground agree to the last bit (%d grids and lists; differing: %s)" % [compared, differ])
	var t := Time.get_ticks_usec()
	for i in 500:
		g.nearby_tree()
		g.tree_perch_at(g.perches[i % g.perches.size()].seat)
	print("both lookups: %.3f ms a tick (were about 2.8 ms)" % ((Time.get_ticks_usec()-t)/1000.0/500))
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)
