extends Node
# The modelled props. Each kit in props/<kit>/ is one GLB of named meshes that share one painted material, so a room full
# of them costs little to draw. Place one by its name: put("lantern", parent, position, turn).

const KITS := ["plane", "boat", "house", "items", "coast", "mine", "built", "life", "gear", "rooms", "lab", "sea", "wild", "ground", "skiff"]
const Cloth := preload("res://world/cloth.gd")
const FAR := 80.0  # how many times its own size away a prop is still drawn: a chair to 100 m, a wall to 300 m
const LAMP_BLOCKER := 32  # the render layer of whatever throws a shadow in lamplight: walls, props and creatures

var meshes := {}    # name -> mesh

func _init() -> void:
	for kit in KITS:
		var folder := "res://props/%s/%s" % [kit, kit]
		var paint := ORMMaterial3D.new()
		paint.albedo_texture = load(folder + "_color.jpg")
		paint.orm_texture = load(folder + "_orm.jpg")
		paint.normal_enabled = true
		paint.normal_texture = load(folder + "_normal.jpg")
		paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		paint.vertex_color_use_as_albedo = true  # the buildings are darker in their corners
		var model: Node = load(folder + ".glb").instantiate()
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = part.mesh
			mesh.surface_set_material(0, paint)
			if Cloth.LOOSE.has(String(part.name)):
				mesh = Cloth.loosen(part.name, mesh, paint)
			if meshes.has(String(part.name)):
				push_error("Two props are called %s: the one in %s hides the other." % [part.name, kit])
			meshes[String(part.name)] = mesh
		model.free()

# `turn` is in degrees round each axis. A solid prop can be walked on and hidden behind; its shape is the mesh itself.
func put(prop: String, parent: Node3D, at: Vector3, turn := Vector3.ZERO, solid := false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = prop
	item.mesh = meshes[prop]
	item.layers |= LAMP_BLOCKER
	parent.add_child(item)
	item.position = at
	item.rotation_degrees = turn
	item.visibility_range_end = maxf(item.mesh.get_aabb().size.length()*FAR, 45.0)
	item.visibility_range_end_margin = 5.0
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = item.mesh.create_trimesh_shape()
		(shape.shape as ConcavePolygonShape3D).backface_collision = true
		body.add_child(shape)
		item.add_child(body)
	return item
