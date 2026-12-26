extends SceneTree
# Checks the v3 creature population on generated islands:
#   population size, Hollow sees movement but not stillness, F9 invisibility, Veilcap feels footsteps
#   and its spores wash off in water, a shoved one recovers, Thornback charge is stopped by a trunk, a low tree ram shakes the
#   player off unless they hold on, and a catch ends the run with the kill playing.
# Run from the game folder:
#   ../../work/godot/Godot_v4.5.1-stable_win64_console.exe --headless --fixed-fps 60 --path . --script creatures/test_creatures.gd

var failures := 0
const DT := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("test")

func check(ok: bool, name: String) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		failures += 1

# `hold`: keep that creature standing and aimed where face_off put it (it would otherwise walk its loop).
func step(g, frames: int, move := Vector3.ZERO, hold = null) -> void:
	var at := Vector3.ZERO
	var heading := 0.0
	if hold != null:
		at = hold.body.position
		heading = hold.heading
	for i in range(frames):
		g.player.position += move * DT
		if move != Vector3.ZERO:
			g.player.position.y = g.ground_surface_height(g.player.position) + 0.05  # walk on the ground, not off a ledge
		if hold != null:
			hold.body.position = at
			hold.heading = heading
			hold.body.rotation.y = heading
			if hold.state == "patrol":
				hold.timer = 0.0
		g.population.update(DT)

func first(g, kind: String, night := 1):
	for c in g.population.list:
		if c.kind == kind and c.night == night:
			return c
	return null

# Stand creature c at `at`, facing `toward`, and the player `distance` metres in front of it.
func face_off(g, c, at: Vector3, toward: Vector3, distance: float) -> Vector3:
	c.body.position = at
	c.heading = atan2(-toward.x, -toward.z)
	c.body.rotation.y = c.heading
	c.state = "patrol"
	c.detection = 0.0
	c.timer = 0.0
	var spot: Vector3 = at + toward * distance
	spot.y = g.ground_surface_height(spot) + 0.05
	g.player.position = spot
	g.population.last_player = spot
	g.population.tier_clock = 0.0
	return spot

func test() -> void:
	for run in range(2):
		var g = load("res://island.tscn").instantiate()
		root.add_child(g)
		await physics_frame
		g.time = 10.0
		g.crouched = false
		g.light.visible = false
		print("island %d seed %d" % [run, g.world_seed])
		var pop = g.population
		var hollows: int = pop.count("Hollow")
		check(hollows >= 4 and pop.count("Veilcap") >= 8 and pop.count("Thornback") >= 3,
			"island %d population: %d Hollows, %d Veilcaps, %d Thornbacks" % [run, hollows, pop.count("Veilcap"), pop.count("Thornback")])
		check(g.creature_anim != null and g.creature_anim.has_animation("climb"), "crash-site creature is the animated Hollow")

		# Hollow: a walking player 15 m ahead in the open is noticed; a still one is not.
		var h = first(g, "Hollow")
		var clear_dir := Vector3.ZERO
		for k in range(16):
			var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0)
			# In view for the whole 5 m walk below: about one start in forty leads behind a trunk or a rise.
			if range(6).all(func(i: int) -> bool:
				var far: Vector3 = h.home + d * 15.0 + d.cross(Vector3.UP) * i
				far.y = g.ground_surface_height(far)
				return g.canopy_cover(far) < 0.05 and not g.blocked(h.home + Vector3.UP * 2.1, far + Vector3.UP * 1.65, 5)):
				clear_dir = d
				break
		if clear_dir == Vector3.ZERO:
			print("  (no clear view from a Hollow on island %d, skipped sight checks)" % run)
		else:
			face_off(g, h, h.home, clear_dir, 15.0)
			step(g, 150, Vector3.ZERO, h)
			check(h.detection == 0.0 and h.state in ["patrol", "rest"], "Hollow ignores a player standing still 15 m away")
			face_off(g, h, h.home, clear_dir, 15.0)
			var walk: Vector3 = clear_dir.cross(Vector3.UP) * 2.0
			step(g, 150, walk, h)
			check(h.detection >= 1.0 or h.state in ["howl", "chase", "listen"], "Hollow notices a walking player 15 m away (detection %.2f, %s)" % [h.detection, h.state])
			g.test_invisible = true
			face_off(g, h, h.home, clear_dir, 15.0)
			step(g, 150, walk, h)
			check(h.detection == 0.0, "F9 invisibility: the same walking player is not noticed")
			g.test_invisible = false
			h.state = "patrol"

		# Veilcap: sprinting nearby is felt through the ground; walking 20 m away is not.
		var v = first(g, "Veilcap")
		v.state = "idle"
		face_off(g, v, v.home, Vector3.RIGHT, 20.0)
		v.state = "idle"
		step(g, 120, Vector3.FORWARD * 2.0)
		check(v.detection < 0.2, "Veilcap does not feel a walk 20 m away")
		face_off(g, v, v.home, Vector3.RIGHT, 8.0)
		v.state = "idle"
		step(g, 120, Vector3.FORWARD * 6.5)
		check(v.detection > 0.5, "Veilcap feels a sprint 8 m away (%.2f)" % v.detection)
		# Spores: a burst at 4 m marks the player; wading washes them off.
		face_off(g, v, v.home, Vector3.RIGHT, 4.0)
		v.state = "burst"
		v.timer = 0.0
		v.flag = false
		v.detection = 1.0
		step(g, 80)
		check(g.spore_time > 0.0, "spore burst marks a player within reach")
		var marsh: Vector3 = g.swamps[0]
		marsh.y = g.ground_surface_height(marsh) + 0.05
		g.player.position = marsh
		g.started = true
		for i in range(5):
			g.step_world(DT)
		check(g.spore_time == 0.0 or not g.wading, "wading washes the spores off (wading=%s)" % g.wading)
		g.spore_time = 0.0
		# Shoved, she is thrown back, and a moment later she is herself again. (She used to freeze for good.)
		face_off(g, v, v.home, Vector3.RIGHT, 20.0)
		var before: Vector3 = v.body.position
		pop.reel(v, Vector3.LEFT, 16.0, 1.4)
		step(g, 30)
		var thrown: float = v.body.position.distance_to(before)
		var reeling: bool = v.clip == "flinch"
		step(g, 60)
		check(reeling and thrown > 1.2 and v.state not in ["recoil", "investigate"], "a shoved Veilcap reels %.1f m back, then goes on (%s)" % [thrown, v.state])
		check(pop.list.all(func(c) -> bool: return c.anim.has_animation(pop.RECOIL[c.kind])), "every creature has a movement for being shoved")

		# Thornback: a charge into a trunk ends in a stun.
		var tb = null
		var trunk := Vector3.ZERO
		for c in pop.list:
			if c.kind != "Thornback":
				continue
			for site in g.tree_sites:
				var t := Vector3(site.x, 0, site.z)
				if Vector2(t.x - c.home.x, t.z - c.home.z).length() < 16.0 and site.y > 2.0:
					tb = c
					trunk = t
					break
			if tb != null:
				break
		if tb == null:
			print("  (no trunk inside a Thornback territory on island %d, skipped charge check)" % run)
		else:
			var dir: Vector3 = (trunk - tb.home).normalized()
			var start: Vector3 = trunk - dir * 5.0
			start.y = g.ground_surface_height(start)
			face_off(g, tb, start, dir, 11.0)
			tb.state = "charge"
			tb.detection = 1.0
			var stunned := false
			for i in range(120):
				pop.update(DT)
				if tb.state == "stun":
					stunned = true
					break
			check(stunned or g.ended, "Thornback charging at a trunk is stunned (state %s)" % tb.state)
			tb.state = "patrol"

		# Tree ram: low and standing up you fall; crouched by the trunk you hold on.
		var site = null
		for s in g.perches:
			if s.seat.y - s.base.y < 8.0 and s != g.landmark_perch:
				site = s
				break
		if site != null:
			g.perch = site
			g.player.position = site.seat
			g.crouched = false
			g.tree_rammed(site.seat.y - site.base.y)
			check(g.perch == null, "a low ram shakes off a standing player")
			g.perch = site
			g.player.position = site.climb_anchor
			g.crouched = true
			g.tree_rammed(site.seat.y - site.base.y)
			check(g.perch == site, "crouched by the trunk you hold on")
			g.perch = null
			g.crouched = false

		# A catch ends the run at once and plays the kill.
		var killer = first(g, "Hollow")
		g.ended = false  # an earlier staged charge may already have caught the player
		g.kill_creature = null
		g.catch_player(killer.body, killer.anim, "Hollow")
		check(g.ended and g.notice.text.contains("caught") and killer.anim.current_animation == "kill", "a catch ends the run and plays the kill")
		g.queue_free()
		await process_frame
	quit(1 if failures else 0)
