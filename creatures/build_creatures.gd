extends SceneTree
# Builds each creature's scene, res://creatures/<Name>.scn, from its sculpted model and painted textures in
# creatures/<name>/. The Lowlight has his own builder (build_lowlight.gd). Run from the game folder:
#   engine/Godot_console.exe --headless --path . --script creatures/build_creatures.gd [-- --only Hollow]

const CREATURES := ["Hollow", "MireStalker", "CanopyGlider", "Veilcap", "Thornback"]
const SKIN := preload("res://creatures/creature_skin.gdshader")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var only := ""
	if "--only" in args:
		only = args[args.find("--only") + 1]
	for creature_name in CREATURES:
		if only != "" and creature_name != only:
			continue
		var root := sculpted(creature_name)
		var scene := PackedScene.new()
		if scene.pack(root) != OK:
			push_error("could not pack " + creature_name)
			quit(1)
			return
		var err := ResourceSaver.save(scene, "res://creatures/" + creature_name + ".scn", ResourceSaver.FLAG_COMPRESS)
		var mesh: Mesh = root.get_node("Skeleton/Body").mesh
		print("%s: %d bones, %d triangles, save %s" % [creature_name, root.get_node("Skeleton").get_bone_count(),
			mesh.surface_get_array_index_len(0) / 3, error_string(err)])
		root.free()
		if err != OK:
			quit(1)
			return
	quit()

# Set up the way the game expects: Skeleton > Body, and one material whose `glow` the game turns up at night.
func sculpted(creature_name: String) -> Node3D:
	var folder := "res://creatures/%s/" % creature_name.to_lower()
	var model: Node = load(folder + creature_name + ".glb").instantiate()
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var skin := ShaderMaterial.new()
	skin.shader = SKIN
	for map in ["color", "normal", "orm"]:
		skin.set_shader_parameter(map + "_map", load(folder + creature_name.to_lower() + "_" + map + ".jpg"))
	var root := Node3D.new()
	root.name = creature_name
	adopt(skeleton, root, root, "Skeleton")
	adopt(body, skeleton, root, "Body")
	body.skeleton = NodePath("..")
	body.material_override = skin
	body.extra_cull_margin = 1.5  # its limbs reach far outside the box of its resting pose
	body.layers |= preload("res://world/props.gd").LAMP_BLOCKER  # a lantern throws its shadow on the wall
	model.free()
	return root

# Moves a node under a new parent, with a name the game knows, so that it is saved with the scene.
static func adopt(node: Node3D, parent: Node, scene_root: Node, node_name: String) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.owner = null
	node.name = node_name
	node.transform = Transform3D.IDENTITY
	parent.add_child(node)
	node.owner = scene_root
