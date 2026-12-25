extends SceneTree

const RETIRED := ["Pleated Ground Fan","Pleated Ground Fan - spreading","Jointed Brookwort - spreading"]  # no longer planted (see test-ecosystem.gd)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var g=load("res://island.tscn").instantiate()
	g.world_seed=1057
	root.add_child(g)
	await physics_frame
	var all_meshes := {}
	for kind in g.flora: all_meshes[g.flora[kind]]=kind
	var habitats: Array=[{},{},{},{}]
	var seen := {}
	for child in g.get_children():
		if child is MultiMeshInstance3D and child.multimesh and all_meshes.has(child.multimesh.mesh):
			var kind: String=all_meshes[child.multimesh.mesh]
			seen[kind]=true
			if kind.trim_suffix(" - spreading") not in g.SHRUBS+g.HERBS+g.UNDERGROWTH+g.MARGIN+g.MEADOW: continue
			for i in child.multimesh.instance_count:
				var p: Vector3=child.transform*child.multimesh.get_instance_transform(i).origin
				var counts: Dictionary=habitats[g.habitat_at(p)]
				var base:=kind.trim_suffix(" - spreading")
				counts[base]=counts.get(base,0)+1
		elif child is MeshInstance3D and all_meshes.has(child.mesh):
			seen[all_meshes[child.mesh]]=true
	var missing: Array=[]
	for base in g.HABITAT_TREES+g.SHRUBS+g.HERBS:
		for suffix in [""," - spreading"]:
			if not seen.has(base+suffix) and base+suffix not in RETIRED: missing.append(base+suffix)
	var forks := {}
	for site in g.perches:
		if site.kind in g.habitat_trees and site.higher!=null: forks[site.kind]=true
	for counts: Dictionary in habitats:
		var population: Array=counts.values()
		population.sort()
		var total: int=population.reduce(func(x,y): return x+y,0)
		var top: int=population.slice(-3).reduce(func(x,y): return x+y,0)
		print("habitat species ",counts.size()," top-three share ",snappedf(top*100.0/maxi(1,total),.1))
	print("Missing ",missing," climbable new tree types ",forks.size(),"/12")
	quit(0 if missing.is_empty() and forks.size()==12 else 1)

