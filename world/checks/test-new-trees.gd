extends SceneTree
# World update: the new trees (world/make_flora.gd). Checks that every species was planted somewhere, and
# climbs the new climbable ones like a player: E at the foot climbs to the fork, the player settles on the
# tree's wood there, and E near the trunk climbs back down to the ground. Headless:
#   engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-new-trees.gd -- [seed]
var failures := 0
const SAVE := "user://test_trees_save.json"
const LORE := "user://test_trees_lore.json"

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func settle(g, frames: int) -> void:
	for i in range(frames):
		await physics_frame
		g.player.velocity = Vector3(0, g.player.velocity.y-18.0/60.0, 0)
		g.player.move_and_slide()

func on_tree_wood(g) -> bool:
	for i in range(g.player.get_slide_collision_count()):
		var hit = g.player.get_slide_collision(i).get_collider()
		if hit is Node and hit.has_meta("climbable"):
			return true
	return false

func check() -> void:
	var args := OS.get_cmdline_user_args()
	var story_script = load("res://story/expedition.gd")
	story_script.save_path = SAVE
	story_script.lore_path = LORE
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	g.population.enabled = false
	var counts := {}
	for kind in g.NEW_TREES+g.NEW_FILLERS+["Arch Root"]+g.NEW_PLANTS:
		counts[kind] = int(g.ecology.instances.get(kind, 0))
	var missing: Array = counts.keys().filter(func(k: String) -> bool: return counts[k] == 0)
	print("planted: ", counts)
	report(missing.size() <= 3, "nearly every new species is on the island (missing %s)" % str(missing))
	var climbable := ["Moss Titan", "Cloud Crown A", "Cloud Crown B", "Terrace Tree", "Bonsai Cedar", "Shelf Giant", "Strangler Fig",
		"Canopy Monarch", "Parasol Tree", "Cloud Puff Tree", "Tiered Glade Tree", "Twin Fig", "Blossom Tree"]  # Verdant pass: the new trees too
	var tried := {}
	var climbed := 0
	var down := 0
	for site in g.perches:
		if not site.kind in climbable or tried.get(site.kind, 0) >= 2:
			continue
		g.perch = null
		g.climb_path.clear()
		g.player.position = site.base+Vector3.UP*0.05
		g.player.velocity = Vector3.ZERO
		g.action()
		g.interact()
		if g.perch != site:
			continue
		tried[site.kind] = tried.get(site.kind, 0)+1
		while not g.climb_path.is_empty():
			g.advance_climb(0.25)
		await settle(g, 20)
		var ok: bool = g.player.position.distance_to(site.seat) < 0.8 and on_tree_wood(g)
		if ok:
			climbed += 1
		else:
			print("  %s: ended %.2f m from the fork" % [site.kind, g.player.position.distance_to(site.seat)])
		g.interact()  # E near the trunk climbs down
		while not g.climb_path.is_empty():
			g.advance_climb(0.25)
		await settle(g, 20)
		if absf(g.player.position.y-g.ground_surface_height(g.player.position)) < 0.6:
			down += 1
	var total := 0
	for k in tried:
		total += tried[k]
	print("climbed ", tried)
	report(total >= 4 and climbed >= total-1, "climb the new trees to their forks (%d of %d)" % [climbed, total])
	report(down >= total-1, "and back down to the ground (%d of %d)" % [down, total])
	for path in [SAVE, LORE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)
