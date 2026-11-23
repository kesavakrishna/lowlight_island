extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var failures:=0
	for seed_number in [1057,92745,80313]:
		var game=load("res://island.tscn").instantiate()
		game.world_seed=seed_number
		root.add_child(game)
		await physics_frame
		var missing:Array=[]
		var detail:=0
		for name_key in game.flora:
			if name_key.ends_with(" distant"):continue
			detail+=1
			if !game.ecology.instances.has(name_key):missing.append(name_key)
		var palms:int=game.perches.filter(func(p):return p.kind.begins_with("Giant Fan Palm")).size()
		var passed:bool=detail==178 and missing.is_empty() and palms>0 and game.ecology.instances.has("Hanging Glow Roots")
		if !passed:failures+=1
		print("PASS " if passed else "FAIL ","seed ",seed_number," environment models ",detail-missing.size(),"/",detail,", missing ",missing,", new palm landings ",palms)
		game.free()
		await process_frame
	quit(1 if failures else 0)

