extends SceneTree
# Turns creatures/lowlight/Lowlight.glb into the boss that the game loads.
#   creatures/Lowlight.scn        laid out like the other creatures (Skeleton > Body), with the ember's light in his ribs
#                                 and speakers for his breathing and footsteps, which story/threats.gd plays
#   creatures/Lowlight_anims.res  the Hollow's clips, plus the two halves of his face, which the Hollow doesn't have
# Run it again after changing his model or the Hollow's clips, once Godot has imported the change:
#   engine/Godot.exe --headless --path . --script creatures/build_lowlight.gd

const EMBER := Vector3(0, -0.02, -0.16)      # from the chest bone, just in front of the breastbone
const HINGE := Vector3(0, 0.819, -0.574)     # the halves of his face swing out round this, leaning back with his jaw
const SWING := 0.75                          # degrees that each half opens for every degree the Hollow drops its jaw

func _initialize() -> void:
	var model: Node = load("res://creatures/lowlight/Lowlight.glb").instantiate()
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var boss := Node3D.new()
	boss.name = "Lowlight"
	adopt(skeleton, boss, boss, "Skeleton")
	adopt(body, skeleton, boss, "Body")
	body.skeleton = NodePath("..")
	body.extra_cull_margin = 1.5
	for i in range(body.mesh.get_surface_count()):
		var mat: StandardMaterial3D = body.mesh.surface_get_material(i)
		if mat.resource_name == "Glow":
			mat.emission_energy_multiplier = 1.5
	var chest := BoneAttachment3D.new()
	adopt(chest, skeleton, boss, "Chest")
	chest.bone_name = "chest"
	var light := OmniLight3D.new()
	adopt(light, chest, boss, "Ember")
	light.position = EMBER
	light.light_color = Color("ff9a3c")
	light.light_energy = 7.0
	light.omni_range = 16.0
	light.omni_attenuation = 1.4
	adopt(speaker("breath", 6.0, 32.0), chest, boss, "Breath")
	adopt(speaker("step_left", 8.0, 70.0), boss, boss, "StepLeft")
	adopt(speaker("step_right", 8.0, 70.0), boss, boss, "StepRight")

	var scene := PackedScene.new()
	scene.pack(boss)
	var saved := ResourceSaver.save(scene, "res://creatures/Lowlight.scn", ResourceSaver.FLAG_COMPRESS)
	var clips := ResourceSaver.save(face_clips(), "res://creatures/Lowlight_anims.res", ResourceSaver.FLAG_COMPRESS)
	print("Lowlight.scn: %s, Lowlight_anims.res: %s" % [error_string(saved), error_string(clips)])
	model.free()
	boss.free()
	quit(0 if saved == OK and clips == OK else 1)

# Moves a node under a new parent, with a name the game knows, so that it is saved with the scene.
func adopt(node: Node3D, parent: Node, scene_root: Node, node_name: String) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.owner = null
	node.name = node_name
	node.transform = Transform3D.IDENTITY
	parent.add_child(node)
	node.owner = scene_root

# Plays the takes in audio/lowlight/<folder> in a random order, so that no two in a row sound the same.
# It is at full volume within `near` metres and silent beyond `far`, and gets duller with distance.
func speaker(folder: String, near: float, far: float) -> AudioStreamPlayer3D:
	var takes := AudioStreamRandomizer.new()
	takes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	takes.random_pitch = 1.08
	takes.random_volume_offset_db = 2.0
	var path := "res://audio/lowlight/" + folder
	for file in ResourceLoader.list_directory(path):
		takes.add_stream(-1, load(path + "/" + file))
	var player := AudioStreamPlayer3D.new()
	player.stream = takes
	player.pitch_scale = 0.85      # deeper than a man's, since he is over three times as tall
	player.unit_size = near
	player.max_distance = far
	player.attenuation_filter_cutoff_hz = 1500.0
	return player

# His face opens wherever the Hollow drops its jaw. The rest of the time the two halves slowly breathe.
func face_clips() -> AnimationLibrary:
	var library: AnimationLibrary = load("res://creatures/Hollow_anims.res").duplicate(true)
	for clip in library.get_animation_list():
		var anim := library.get_animation(clip)
		var jaw := anim.find_track("Skeleton:jaw", Animation.TYPE_ROTATION_3D)
		for half in [["jaw_left", 1.0], ["jaw_right", -1.0]]:
			var track := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(track, "Skeleton:" + half[0])
			for i in range(13):
				var t := anim.length*i/12.0
				var open := deg_to_rad(4.0+3.0*sin(TAU*i/12.0))
				if jaw >= 0:
					open += absf(anim.rotation_track_interpolate(jaw, t).get_angle())*SWING
				anim.rotation_track_insert_key(track, t, Quaternion(HINGE, open*half[1]))
	return library
