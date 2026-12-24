extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var t := Time.get_ticks_msec()
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	print("LOAD ms ", Time.get_ticks_msec()-t, " rivers ", g.gen.rivers.size(), " lakes ", g.gen.lakes.size(), " perches ", g.perches.size(), " lagoon ", g.water.lagoon_center.round(), " lab ", g.story.lab.round(), " station ", g.story.station.round(), " lighthouse ", g.story.lighthouse.round(), " cabin ", g.story.cabin.round(), " pool ", g.plunge_pool.round())
	quit()
