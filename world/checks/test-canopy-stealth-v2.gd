extends SceneTree
# Stage 3 check for LowlightIsland-v2: the same creature/player setup is spotted in the open
# but not at the same distance deep under a jungle canopy; and the shade darkens the light.
var failures := 0

func _initialize(): call_deferred("test")

func check(ok: bool, name: String) -> void:
	print(("PASS " if ok else "FAIL ")+name)
	if not ok:
		failures += 1

# Stand the creature 15 m away, facing the player with clear sight, and run detection for 2 s.
func spotted(g, spot: Vector3, away: Vector3) -> bool:
	g.player.position = spot
	g.player.position.y = g.elevation(spot)+0.05
	g.creature.position = spot+away*15.0
	g.creature.position.y = g.elevation(g.creature.position)
	g.creature.look_at(Vector3(spot.x,g.creature.position.y,spot.z))
	g.detection = 0.0
	g.chase = false
	g.light.visible = false
	g.crouched = false
	for i in range(120):
		# Re-aim each step; stays put because the goal is the player and we reset position.
		g.creature.position = spot+away*15.0
		g.creature.position.y = g.elevation(g.creature.position)
		g.creature.look_at(Vector3(spot.x,g.creature.position.y,spot.z))
		g.update_creature(1.0/60.0,false)
	return g.chase

func test():
	var tested := 0
	for run in range(6):
		var g = load("res://island.tscn").instantiate()
		root.add_child(g)
		await physics_frame
		g.time = 80.0
		for patch in g.jungles:
			var center := Vector3(patch.x,0,patch.z)
			# Deep spot: centre of the patch. Direction with clear line of sight, else skip.
			var deep := center
			deep.y = g.elevation(deep)+0.05
			if g.canopy_cover(deep) < 0.9:
				continue
			for k in range(12):
				var away := Vector3.RIGHT.rotated(Vector3.UP,TAU*k/12.0)
				var eye := deep+away*15.0
				eye.y = g.elevation(eye)+1.91
				if g.blocked(eye,deep+Vector3.UP*1.6,5) or eye.distance_to(deep) > 18.0:   # up a steep slope, 15 m across is out of its 20 m sight
					continue
				var hidden_ok: bool = not spotted(g,deep,away)
				# Same geometry in open grassland near the battery field: the first spot round it with no canopy (a jungle
				# patch can reach over the field: island 5106846295154600934), from a side with a clear view (the deep
				# spot's side can stand the creature inside a rock or wall there: island 5619943365150870048).
				var open_spot: Vector3
				for i in range(25):   # that spot, then 8 round it at 8, 16 and 24 m
					open_spot = g.field+g.side*3.0+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/8.0)*8.0*ceilf(i/8.0)
					open_spot.y = g.elevation(open_spot)+0.05
					if g.canopy_cover(open_spot) < 0.05 and g.swamp_weight(open_spot) < 0.05:
						break
				var open_away := away
				for j in range(12):
					open_away = away.rotated(Vector3.UP,TAU*j/12.0)
					var from := open_spot+open_away*15.0
					from.y = g.elevation(from)+1.91
					if not g.unseen(from,open_spot+Vector3.UP*1.6) and from.distance_to(open_spot) < 18.0:   # as the creature sees
						break
				var open_ok: bool = spotted(g,open_spot,open_away)
				check(hidden_ok and open_ok,"15 m away: spotted in the open, not deep under canopy (island %d)" % run)
				tested += 1
				break
			break
		# Shade lowers the light.
		g.player.position = g.field
		g.canopy_shade = 0.0
		g.update_light(80.0)
		var open_sun: float = g.sun.light_energy
		var open_mist: float = g.atmosphere.volumetric_fog_density
		g.canopy_shade = 1.0
		g.update_light(80.0)
		check(g.sun.light_energy < open_sun*0.8 and g.atmosphere.volumetric_fog_density > open_mist*1.8,"under the canopy the sun is weaker and the air thicker (island %d)" % run)
		g.queue_free()
		await process_frame
	check(tested >= 2,"tested stealth on at least two islands (%d)" % tested)
	quit(1 if failures else 0)
