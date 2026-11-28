extends SceneTree
# World v7 speed pass: what the scene is made of (which meshes as single MeshInstance3D nodes, which
# as MultiMesh batches, how many instances each).
func _initialize() -> void:
	call_deferred("run")
func label(m: Mesh) -> String:
	if m == null: return "<none>"
	if m.resource_path != "": return m.resource_path.get_file()
	if m.resource_name != "": return m.resource_name
	return m.get_class()+"#"+str(m.get_surface_count())
func run() -> void:
	var g = load("res://island.tscn").instantiate()
	g.world_seed = 1057
	root.add_child(g)
	await physics_frame
	var singles := {}
	var single_owner := {}
	for n in g.find_children("*", "MeshInstance3D", true, false):
		var key := label(n.mesh)
		singles[key] = singles.get(key, 0)+1
		var p: Node = n.get_parent()
		var pk := p.get_class() if p != g else "island"
		single_owner[pk] = single_owner.get(pk, 0)+1
	var batches := {}
	var inst := {}
	for n in g.find_children("*", "MultiMeshInstance3D", true, false):
		var key := label(n.multimesh.mesh) if n.multimesh else "<none>"
		batches[key] = batches.get(key, 0)+1
		inst[key] = inst.get(key, 0)+(n.multimesh.instance_count if n.multimesh else 0)
	var sk := singles.keys()
	sk.sort_custom(func(a, b): return singles[a] > singles[b])
	print("SINGLE meshes by mesh (top 25):")
	for k in sk.slice(0, 25): print("  ", singles[k], "  ", k)
	print("SINGLE parents ", single_owner)
	var bk := batches.keys()
	bk.sort_custom(func(a, b): return batches[a] > batches[b])
	print("BATCH nodes by mesh (top 25): nodes / instances")
	for k in bk.slice(0, 25): print("  ", batches[k], " / ", inst[k], "  ", k)
	quit()
