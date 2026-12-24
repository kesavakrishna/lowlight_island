extends SceneTree
# Gallery of the world update's new trees and plants (world/make_flora.gd), lit like the island, with the
# photo leaves and bark. Needs a window:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/preview_flora.gd
# Writes world/review/flora/trees.jpg, trees2.jpg and plants.jpg.

const MAKE := preload("res://world/make_flora.gd")

func _initialize() -> void:
	call_deferred("run")

func dress(mesh: ArrayMesh, leaf_mat: ShaderMaterial, bark_tex: Texture2D) -> void:
	for i in mesh.get_surface_count():
		var mat = mesh.surface_get_material(i)
		if mat is StandardMaterial3D and mat.resource_name == "Foliage" and mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV2:
			mesh.surface_set_material(i, leaf_mat)
		elif mat is StandardMaterial3D and mat.resource_name == "Wood":
			mat.albedo_texture = bark_tex
			mat.uv1_triplanar = true
			mat.uv1_scale = Vector3(0.7, 0.35, 0.7)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fc4e8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfdde6")
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, -35, 0)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.22, 0.28, 0.14)
	ground.material_override = gm
	world.add_child(ground)
	var leaf_mat := ShaderMaterial.new()
	leaf_mat.shader = preload("res://habitat_wind.gdshader")
	leaf_mat.set_shader_parameter("leaves_broad", preload("res://world/textures/leaves_broad.png"))
	leaf_mat.set_shader_parameter("leaves_slim", preload("res://world/textures/leaves_slim.png"))
	leaf_mat.set_shader_parameter("leaves_spray", preload("res://world/textures/leaves_spray.png"))
	var rects: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/textures/leaves.json"))
	for set_name in ["broad", "slim"]:
		var list: Array = []
		for r in rects[set_name]:
			list.append(Vector4(r[0], r[1], r[2], r[3]))
		leaf_mat.set_shader_parameter(set_name+"_rects", list.slice(0, 6))
	var bark_tex: Texture2D = load("res://world/textures/bark_brown_02_diff.jpg")
	var folder := ProjectSettings.globalize_path("res://world/review/flora")
	DirAccess.make_dir_recursive_absolute(folder)
	var camera := Camera3D.new()
	camera.fov = 60
	world.add_child(camera)
	camera.current = true
	var groups := [["trees", MAKE.TREES.slice(0, 8), 18.0, Vector3(63, 18, 62), Vector3(63, 13, 0)],
		["trees2", MAKE.TREES.slice(8, 16), 18.0, Vector3(70, 16, 80), Vector3(70, 9, 0)],
		["plants", MAKE.PLANTS, 3.2, Vector3(15, 4.5, 14), Vector3(15, 0.4, 3.5)]]
	for group in groups:
		for child in world.get_children():
			if child.has_meta("specimen"):
				child.queue_free()
		var names: Array = group[1]
		for i in range(names.size()):
			var mesh: ArrayMesh = load("res://flora/%s.res" % names[i])
			dress(mesh, leaf_mat, bark_tex)
			var view := MeshInstance3D.new()
			view.mesh = mesh
			view.set_meta("specimen", true)
			var row := 0 if group[0] != "plants" else i/10
			view.position = Vector3((i%10 if group[0] == "plants" else i)*group[2], 0, row*3.5)
			world.add_child(view)
		camera.position = group[3]
		camera.look_at(group[4], Vector3.UP)
		for f in range(30):
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(folder+"/"+group[0]+".jpg", 0.88)
		print("saved ", group[0])
	quit()
