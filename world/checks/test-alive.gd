extends SceneTree
# What moves by itself in the places people left: flames, hanging lamps (world/hanging.gd), cloth (world/cloth.gd), the
# ship and the skiff on the water; and that the forest's small streams can be seen from beside them.
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-alive.gd

var failures := 0
var game
var s

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

# The furthest a lamp swings in so many seconds, in degrees.
func swings(hung, seconds: float) -> float:
	var most := 0.0
	for i in roundi(seconds*60.0):
		game.hanging._process(1.0/60.0)
		most = maxf(most, hung.lean.length())
	return rad_to_deg(most)

func look_from(at: Vector3) -> void:
	game.player.position = at
	game.camera.global_position = at+Vector3.UP*1.6

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_alive_save.json"
	load("res://story/expedition.gd").lore_path = "user://test_alive_lore.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.set_physics_process(false)
	for n in [game.hanging, game.lamps, game.mood]:
		n.set_process(false)
	s = game.story

	# Flames.
	var burning: Array = game.lamps.lamps.filter(func(l) -> bool: return l.flame != null)
	report(burning.size() >= 15, "%d flames burn on the island" % burning.size())
	var cabin_lamp = game.hanging.things.filter(func(h) -> bool: return h.lamp != null and h.item.global_position.distance_to(s.cabin_floor) < 2.5)[0]
	var out: Vector3 = s.cabin_floor+s.cabin_dir*1.2
	look_from(out)
	game.lamps._process(1.0/60.0)
	var calm: float = cabin_lamp.lamp.flame.get_instance_shader_parameter("burns")
	var hollow = game.population.add("Hollow", s.ground(out+s.cabin_dir*2.0), 1)
	hollow.body.show()
	var low := 1.0
	for i in 60:
		game.lamps._process(1.0/60.0)
		low = minf(low, cabin_lamp.lamp.flame.get_instance_shader_parameter("burns"))
	report(low < calm*0.7, "the flame sinks when a Hollow stands near (%.2f, then %.2f)" % [calm, low])

	# Hanging lamps.
	report(swings(cabin_lamp, 12.0) > 3.0, "...and the lamp over the table starts to rock")
	hollow.body.global_position += s.cabin_dir*400.0
	hollow.body.hide()
	game.lamps._process(1.0/60.0)
	swings(cabin_lamp, 30.0)
	var still := swings(cabin_lamp, 10.0)
	report(still > 0.02 and still < 2.5, "alone, it hardly moves (%.1f degrees)" % still)
	var post = game.hanging.things.filter(func(h) -> bool: return h.airy == 1.0 and h.item.global_position.distance_to(s.cabin) < 16.0)[0]
	look_from(s.ground(post.item.global_position+s.cabin_dir*3.0))
	var breeze := swings(post, 15.0)
	game.weather_dim = 1.0
	var storm := swings(post, 15.0)
	report(breeze < 6.0 and storm > breeze*2.0 and storm < 41.0, "the lamp by the path sways %.0f degrees on a calm day, %.0f in a storm" % [breeze, storm])
	report(post.hook.distance_to(post.item.global_transform*(post.rest.affine_inverse()*post.hook)) < 0.01, "...and stays on its hook")
	report(post.lamp.light.global_position.distance_to(post.item.global_position) < 0.25, "its light swings with it")
	look_from(s.ground(post.item.global_position+s.cabin_dir*25.0))
	game.hanging._process(1.0/60.0)
	report(post.lamp.light.global_position.is_equal_approx(post.glow), "...but only close by: far off its shadows needn't be drawn again")
	game.weather_dim = 0.0

	# Cloth: tied where it is tied, loose where it hangs.
	for prop: String in game.props.Cloth.LOOSE:
		var mesh: Mesh = game.props.meshes[prop]
		var free := 0
		var tied := 0
		for c: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
			free += int(c.a > 0.5)
			tied += int(c.a < 0.1)
		report(free > 50 and tied > 50 and mesh.surface_get_material(0) is ShaderMaterial, "%s: %d points move freely, %d are held" % [prop, free, tied])

	# The boats.
	var skiff = s.skiff
	skiff.floated = true
	skiff.boat.position = Vector3(skiff.afloat_at.x, game.water.surface_at(skiff.afloat_at)+skiff.DEPTH-0.3, skiff.afloat_at.z)
	var tips := 0.0
	var lowest := INF
	var highest := 0.0
	for i in 900:
		game.water.time += 1.0/60.0
		skiff.ride(1.0/60.0)
		if i > 600:   # clear of the sand
			tips = maxf(tips, rad_to_deg(skiff.boat.basis.y.angle_to(Vector3.UP)))
			for along in [-1.6, 0.0, 1.6]:
				var out_of_it: float = skiff.boat.position.y-game.water.sea_surface(skiff.boat.position+skiff.sea*along)
				lowest = minf(lowest, out_of_it)
				highest = maxf(highest, out_of_it)
	report(tips > 1.5 and tips < 15.0, "afloat, the skiff rocks (%.1f degrees)" % tips)
	report(lowest > 0.36 and highest < 0.85, "...and rides the waves: her side stands %.2f to %.2f m out of the water" % [lowest, highest])
	s.build_ship()
	var least := INF
	var greatest := -INF
	for i in 900:
		game.water.time += 1.0/60.0
		s.dressing._process(1.0/60.0)
		least = minf(least, s.dressing.hull.position.y)
		greatest = maxf(greatest, s.dressing.hull.position.y)
	report(greatest-least > 0.01 and greatest-least < 0.8, "the ship lifts %.2f m on the swell at the jetty" % (greatest-least))

	# The ground draws the small streams' water where its map says so (terrain.gdshader, from 0.55).
	var places := 0
	var dry := 0
	for line: PackedVector3Array in game.forest_features.brooks:
		for p in line:
			places += 1
			var x := p.x+1023.5   # between the four nearest pixels, as the shader reads it
			var z := p.z+1023.5
			var there := func(i: int, j: int) -> float: return game.forest_features.mask.get_pixel(floori(x)+i, floori(z)+j).r
			dry += int(lerpf(lerpf(there.call(0, 0), there.call(1, 0), x-floorf(x)), lerpf(there.call(0, 1), there.call(1, 1), x-floorf(x)), z-floorf(z)) < 0.55)
	report(places > 100 and dry == 0, "%d of %d places along the small streams have water" % [places-dry, places])

	for path in ["user://test_alive_save.json", "user://test_alive_lore.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)
