extends SceneTree
# The keeper's lantern, the smoke pots, the scent herbs and the machete (story/tools.gd, world/smoke.gd), and the old cable
# across the gorge (story/zipline.gd): each lies where the owner put it, does what it says, and keeps through a save.
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-tools.gd

var failures := 0
var game
var s

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func steps(seconds: float) -> void:
	for i in range(roundi(seconds*60.0)):
		game.step_world(1.0/60.0)
		await physics_frame

func place(at: Vector3) -> void:
	game.player.position = at+Vector3.UP*0.15
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null

func pickup(id: String) -> Dictionary:
	for p in s.pickups:
		if p.id == id:
			return p
	return {}

# Two points 24 m apart on open, dry, level ground with nothing between eye and eye, near `centre`.
func open_line(centre: Vector3) -> Array:
	for ring in [20.0, 40.0, 60.0, 90.0]:
		for k in 16:
			var a: Vector3 = s.ground(centre+Vector3(cos(k*TAU/16.0), 0, sin(k*TAU/16.0))*ring)
			for j in 8:
				var b: Vector3 = s.ground(a+Vector3(cos(j*TAU/8.0), 0, sin(j*TAU/8.0))*24.0)
				if game.water.depth_at(a) > 0.0 or game.water.depth_at(b) > 0.0 or absf(a.y-b.y) > 2.0:
					continue
				if not game.blocked(a+Vector3.UP*1.65, b+Vector3.UP*1.9, 5) and not game.blocked(a+Vector3.UP*0.45, b+Vector3.UP*1.8, 5):
					return [a, b]
	return []

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_tools_save.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.time = 200.0
	game.test_invisible = true   # the crash-site Hollow must not catch us mid-check; none of what's checked here asks
	s = game.story
	var t = s.tools

	# Where they lie.
	var lantern := pickup("lantern")
	var pots := pickup("smoke_pots")
	var machete := pickup("machete")
	var herbs: Array = s.pickups.filter(func(p: Dictionary) -> bool: return p.item == "herbs")
	report(not lantern.is_empty() and lantern.pos.distance_to(s.cabin) < 4.0, "the keeper's lantern is in his cabin")
	report(not pots.is_empty() and pots.pos.distance_to(s.camp) < 4.0, "two smoke pots are at the gorge camp")
	report(not machete.is_empty() and machete.pos.distance_to(s.sites.village) < 5.0, "the machete is at the abandoned village")
	report(herbs.size() >= 3 and herbs.all(func(p: Dictionary) -> bool: return game.swamp_weight(p.pos) > 0.0 and game.water.depth_at(p.pos) == 0.0),
		"herbs grow on lake and marsh shores, out of the water (%d bunches)" % herbs.size())
	report(game.fallen_trunks.size() > 10, "fallen trunks lie about to chop (%d)" % game.fallen_trunks.size())
	if lantern.is_empty() or pots.is_empty() or machete.is_empty() or herbs.is_empty():
		quit(1)
		return

	# Taking them.
	for p in [lantern, pots, machete, herbs[0]]:
		s.take(p)
	report(t.lantern and t.smoke_pots == 2 and t.machete and t.herbs == 1, "taking them gives the lantern, two smoke pots, the machete and a bunch of herbs")
	report(s.gear_names().has("the keeper's lantern (L)") and s.gear_names().has("a machete"), "Tab lists the lantern and the machete")

	var line := open_line(s.camp)
	report(not line.is_empty(), "found open ground to watch from")
	if line.is_empty():
		quit(1)
		return
	var here: Vector3 = line[0]
	var there: Vector3 = line[1]

	# Smoke: a cloud between you and a creature hides you from it, not from its ears, and thins away.
	place(here)
	game.refresh_local()
	game.focus = game.me
	var hollow = game.population.add("Hollow", there, 1)
	hollow.state = "patrol"
	var pop = game.population
	report(pop.line_of_sight(hollow, 2.1), "in the open, a creature 24 m away can see you")
	var middle: Vector3 = here.lerp(there, 0.5)
	game.smoke(middle+Vector3.UP*2.0, s.ground(middle))
	await steps(4.0)
	game.refresh_local()
	report(not pop.line_of_sight(hollow, 2.1), "a smoke pot's cloud between you hides you")
	report(not game.blocked(hollow.body.position+Vector3.UP*2.1, game.me.eye, 5), "...but walls and sound go by the plain test: the smoke is not a wall")
	report(game.in_smoke(s.ground(middle)) and not game.in_smoke(here), "standing in the cloud counts as hidden; beside it doesn't")
	await steps(25.0)
	report(pop.line_of_sight(hollow, 2.1) and game.smoke_clouds.is_empty(), "after about 20 s the cloud is gone and you are seen again")
	t.throw_smoke()
	report(t.smoke_pots == 1 and game.smoke_clouds.size() == 1, "5 throws a smoke pot from your hand")

	# Herbs: noticed 40% later, until dawn.
	game.refresh_local()
	game.focus = game.me
	var plain: float = pop.noticing()
	t.rub_herbs()
	game.refresh_local()
	game.focus = game.me
	var rubbed: float = pop.noticing()
	report(t.scented and t.herbs == 0 and absf(rubbed/plain-1.0/1.4) < 0.01, "rubbed with herbs, creatures notice you 40%% more slowly (%.2f of the rate)" % (rubbed/plain))
	s.new_day()
	game.refresh_local()
	report(not t.scented and not game.me.scented, "the smell wears off at dawn")

	# The lantern: stood down it lights you hands-free, and creatures that can see it come to look.
	game.time = 200.0
	place(here)
	game.light.visible = false
	t.toggle_lantern()
	report(t.lantern_at != null and not t.lantern, "L stands the lantern on the ground, lit")
	game.refresh_local()
	report(game.me.light, "standing in its light, you are lit (as if your flashlight were on)")
	place(s.ground(here.lerp(there, 0.4)))
	game.refresh_local()
	report(not game.me.light, "9 m away, you are not")
	hollow.state = "patrol"
	t.lure_to_lantern()
	report(hollow.state == "investigate" and hollow.target.distance_to(t.lantern_at) < 1.0, "a creature 24 m off that can see the lantern goes to look")
	game.smoke(here.lerp(there, 0.5)+Vector3.UP*2.0, s.ground(here.lerp(there, 0.5)))
	await steps(4.0)
	hollow.state = "patrol"
	t.lure_to_lantern()
	report(hollow.state == "patrol", "...but not through smoke")
	var saved_at: Vector3 = t.lantern_at
	place(here)
	t.toggle_lantern()
	report(t.lantern and t.lantern_at == null and t.lantern_node == null, "L beside it picks it up again")

	# The machete: two planks from a fallen trunk, once.
	var trunk: Array = game.fallen_trunks[0]
	var along: Vector3 = trunk[1]-trunk[0]
	var beside: Vector3 = s.ground(trunk[0].lerp(trunk[1], 0.5)+along.cross(Vector3.UP).normalized()*(trunk[2]-0.5))
	place(beside)
	var planks: int = game.wood
	report(s.action() == "chop", "beside a fallen trunk with the machete, E chops")
	s.interact("chop")
	await steps(t.CHOP_TIME+0.5)
	report(game.wood == planks+2 and t.chopped.has(0), "chopping gives two planks (%d -> %d)" % [planks, game.wood])
	report(t.near_trunk() != 0, "...and that trunk has no more in it")

	# The old cable: tied with the camp's rope, a fast, loud ride down across the water.
	var z = s.zipline
	report(z.exists(), "the old cable spans the gorge by the waterfall")
	if z.exists():
		var run := Vector2(z.bottom.x-z.top.x, z.bottom.z-z.top.z).length()
		report(run > 30.0 and z.top.y > z.bottom.y, "it runs %.0f m down to lower ground (%.1f m below)" % [run, z.top.y-z.bottom.y])
		place(z.top)
		s.items.erase("grapple")
		report(s.action() == "zip_fix" and s.label("zip_fix").contains("needs a rope"), "its pulley's line has rotted through: it needs a rope")
		s.interact("zip_fix")
		report(not z.fixed, "...and without one it stays broken")
		s.items["grapple"] = true
		s.interact("zip_fix")
		report(z.fixed and s.items.has("grapple") and s.action() == "zip_ride", "the camp's rope mends it, and you keep the rope")
		var loudest := 0.0
		s.interact("zip_ride")
		var took := 0.0
		while not game.climb_path.is_empty() and took < run/z.RIDE_SPEED+6.0:
			await steps(0.25)
			took += 0.25
			loudest = maxf(loudest, game.sound.noise)
		await steps(1.0)
		report(game.player.position.distance_to(z.bottom) < 3.5, "the ride sets you down across the water (%.1f m from the low post, %.1f s)" % [game.player.position.distance_to(z.bottom), took])
		report(took < run/z.RIDE_SPEED+3.0, "...fast: %.1f s for %.0f m" % [took, run])
		report(loudest >= z.SQUEAL_CARRIES-3.0, "the pulley's squeal carries %.0f m" % loudest)   # sampled a moment after a squeal, as it fades
		report(game.climb_speed == game.CLIMB_SPEED and not z.riding, "climbing is back to its usual speed afterwards")

	# Keeping them.
	t.stand_lantern(saved_at, game.me.peer)
	s.save_game()
	var data = JSON.parse_string(FileAccess.get_file_as_string("user://test_tools_save.json"))
	t.lift_lantern(-1)
	t.chopped.clear()
	t.smoke_pots = 0
	t.machete = false
	s.zipline.fixed = false
	t.set_gear(data.tools)
	t.set_world(data.tools)
	s.zipline.set_world(data.tools)
	report(t.smoke_pots == 1 and t.machete and not t.lantern and t.lantern_at != null and t.lantern_at.distance_to(saved_at) < 0.01 and t.chopped.has(0)
		and s.zipline.fixed == s.zipline.exists(), "a save keeps the gear, where the lantern stands, which trunks are chopped, and the mended cable")

	print("%d failures" % failures)
	quit(1 if failures > 0 else 0)
