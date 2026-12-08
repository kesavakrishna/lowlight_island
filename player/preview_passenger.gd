extends SceneTree
# Review pictures of the passenger (player/passenger/Passenger.scn) in daylight, without the island:
#   engine/Godot.exe --path . --windowed --resolution 1600x900 --script player/preview_passenger.gd
# Writes world/review/passenger/: full body front, three-quarter, side and back; the face; the hands
# (back and palm); and a first-person look down at the body with the hands raised.

func _initialize() -> void:
	call_deferred("run")

var skeleton: Skeleton3D

func rot(bone: String, axis: Vector3, degrees: float) -> void:
	var i := skeleton.find_bone(bone)
	if i < 0:
		push_warning("no bone " + bone)
		return
	skeleton.set_bone_pose_rotation(i, Quaternion(axis.normalized(), deg_to_rad(degrees))*skeleton.get_bone_pose_rotation(i))

# Rests are world-aligned (identity rotations), so a bone's world rotation is the product of its own and
# its ancestors' pose rotations. aim() turns `bone` so the line from it to `child` points along `dir`.
func world_rot(i: int) -> Quaternion:
	var q := Quaternion.IDENTITY
	while i >= 0:
		q = skeleton.get_bone_pose_rotation(i)*q
		i = skeleton.get_bone_parent(i)
	return q

func aim(bone: String, child: String, dir: Vector3) -> void:
	var i := skeleton.find_bone(bone)
	var c := skeleton.find_bone(child)
	var rest := (skeleton.get_bone_global_rest(c).origin - skeleton.get_bone_global_rest(i).origin).normalized()
	var p := skeleton.get_bone_parent(i)
	var parent := world_rot(p) if p >= 0 else Quaternion.IDENTITY
	var now := world_rot(i)*rest
	var want := Quaternion(now, dir.normalized())*world_rot(i)
	skeleton.set_bone_pose_rotation(i, parent.inverse()*want)

func shot(camera: Camera3D, at: Vector3, look: Vector3, fov: float, file: String, folder: String) -> void:
	camera.position = at
	camera.look_at(look, Vector3.UP)
	camera.fov = fov
	for i in range(4):
		await RenderingServer.frame_post_draw
	print(file, " ", error_string(root.get_texture().get_image().save_jpg(folder + "/" + file + ".jpg", 0.9)))

func run() -> void:
	var folder := ProjectSettings.globalize_path("res://world/review/passenger")
	DirAccess.make_dir_recursive_absolute(folder)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.36, 0.52, 0.72)
	mat.sky_horizon_color = Color(0.68, 0.74, 0.78)
	mat.ground_horizon_color = Color(0.5, 0.52, 0.45)
	mat.ground_bottom_color = Color(0.22, 0.26, 0.18)
	sky.sky_material = mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(35), 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.42, 0.28)
	gm.roughness = 1.0
	ground.material_override = gm
	root.add_child(ground)
	var passenger: Node3D = load("res://player/passenger/Passenger.scn").instantiate()
	root.add_child(passenger)
	skeleton = passenger.get_node("Skeleton")
	var height: float = passenger.get_meta("height", 1.75)
	print("bones ", skeleton.get_bone_count(), " eye height ", snappedf(height, 0.01))
	# Relaxed standing: MakeHuman's rest is an A-pose; arms down by the sides, elbows a little bent.
	for side in [["L", -1.0], ["R", 1.0]]:
		aim("upperarm01." + side[0], "lowerarm01." + side[0], Vector3(side[1]*0.16, -1, 0.04))
		aim("lowerarm01." + side[0], "wrist." + side[0], Vector3(side[1]*0.1, -0.9, -0.35))
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var mid := Vector3(0, 0.92, 0)
	await shot(camera, Vector3(0, 1.0, -3.6), mid, 40, "1-Front", folder)
	await shot(camera, Vector3(2.4, 1.1, -2.6), mid, 40, "2-Three-quarter", folder)
	await shot(camera, Vector3(3.6, 1.0, 0), mid, 40, "3-Side", folder)
	await shot(camera, Vector3(0, 1.0, 3.6), mid, 40, "4-Back", folder)
	var face := Vector3(0, height - 0.04, 0)
	await shot(camera, face + Vector3(0.25, 0.02, -0.55), face, 35, "5-Face", folder)
	await shot(camera, face + Vector3(0, 0.01, -0.62), face, 32, "5b-Face-front", folder)
	await shot(camera, face + Vector3(-0.42, 0.06, 0.45), face, 34, "5c-Head-back", folder)
	# Hands: the right hand (at +X) from the back and from the palm side.
	var hand_i := skeleton.find_bone("wrist.R")
	var hand := (skeleton.global_transform*skeleton.get_bone_global_pose(hand_i)).origin + Vector3(0, -0.06, 0)
	await shot(camera, hand + Vector3(0.38, 0.05, -0.12), hand, 30, "6-Hand-back", folder)
	await shot(camera, hand + Vector3(-0.1, 0.02, -0.4), hand, 30, "7-Hand-front", folder)
	# First person: arms raised in front, looking down at the body.
	skeleton.reset_bone_poses()
	for side in [["L", -1.0], ["R", 1.0]]:
		aim("upperarm01." + side[0], "lowerarm01." + side[0], Vector3(side[1]*0.3, -0.6, -0.75))
		aim("lowerarm01." + side[0], "wrist." + side[0], Vector3(side[1]*-0.3, 0.05, -1))
		for f in range(1, 6):
			for j in range(1, 4):
				rot("finger%d-%d.%s" % [f, j, side[0]], Vector3(1, 0, 0), 12 + j*6)
	var head := skeleton.find_bone("head")
	if head >= 0:
		skeleton.set_bone_pose_scale(head, Vector3.ONE*0.001)  # in first person your own head is hidden
	var eye := Vector3(0, height, -0.12)
	await shot(camera, eye, eye + Vector3(0, -1.1, -0.8), 76, "8-First-person-down", folder)
	await shot(camera, eye, eye + Vector3(0, -0.45, -1.0), 76, "9-First-person-hands", folder)
	# Looking straight down while standing, arms relaxed: chest, belt, legs and shoes.
	for side in [["L", -1.0], ["R", 1.0]]:
		aim("upperarm01." + side[0], "lowerarm01." + side[0], Vector3(side[1]*0.16, -1, 0.04))
		aim("lowerarm01." + side[0], "wrist." + side[0], Vector3(side[1]*0.1, -0.9, -0.35))
	var low := Vector3(0, height, -0.17)
	await shot(camera, low, low + Vector3(0, -1.0, -0.38), 76, "10-First-person-feet", folder)
	quit()
