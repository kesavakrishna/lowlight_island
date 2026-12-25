extends SceneTree
# Every plant and rock model in the library grows on at least one of three islands (a rare one can miss an island), and
# the big fan palms can be climbed.

# Still in the library, but no longer planted: world v7 and v8 build cliffs, towers and falls from world/karst.gd's own
# rocks, the headland looked like a mushroom on the beach, and the fans and brookwort went with the plainer ground cover.
const RETIRED := ["Undercut Headland","Pleated Ground Fan","Pleated Ground Fan - spreading","Jointed Brookwort - spreading","Bedded Cliff Inner Corner","Bedded Cliff Outer Corner",
	"Bedded Cliff Straight","Cave Mouth","Cliff Vine Curtain","Karst Tower A","Karst Tower B","Overhang Shelter","Plunge Pool Rim","Waterfall Lip"]
const MAY_MISS := 3  # rare models that one island may lack

func _initialize():
	call_deferred("run")

func run():
	var failures:=0
	var never:={}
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
			if !game.ecology.instances.has(name_key) and name_key not in RETIRED:missing.append(name_key)
		if never.is_empty() and seed_number==1057:
			for name_key in missing:never[name_key]=true
		for name_key in never.keys():
			if name_key not in missing:never.erase(name_key)
		var palms:int=game.perches.filter(func(p):return p.kind.begins_with("Giant Fan Palm")).size()
		var passed:bool=missing.size()<=MAY_MISS and palms>0 and game.ecology.instances.has("Hanging Glow Roots")
		if !passed:failures+=1
		print("PASS " if passed else "FAIL ","seed ",seed_number," environment models ",detail-missing.size(),"/",detail,", missing ",missing,", new palm landings ",palms)
		game.free()
		await process_frame
	print("PASS " if never.is_empty() else "FAIL ","every model grows on at least one of them, missing everywhere ",never.keys())
	quit(1 if failures or not never.is_empty() else 0)

