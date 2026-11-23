extends SceneTree
# Exports each creature as a rigged GLB template plus a bone list, for anyone making replacement
# models: res://creatures/templates/<Name>.glb and <Name>.bones.json
# Run: ../../work/godot/Godot_v4.5.1-stable_win64_console.exe --headless --path . --script creatures/export_templates.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://creatures/templates"))
	for creature in ["Hollow", "Veilcap", "Thornback"]:
		var root: Node3D = (load("res://creatures/" + creature + ".scn") as PackedScene).instantiate()
		var skeleton: Skeleton3D = root.get_node("Skeleton")
		var bones := []
		for i in range(skeleton.get_bone_count()):
			var parent := skeleton.get_bone_parent(i)
			var head := skeleton.get_bone_global_rest(i).origin
			bones.append({"name": skeleton.get_bone_name(i), "parent": skeleton.get_bone_name(parent) if parent >= 0 else "",
				"head": [snappedf(head.x, 0.001), snappedf(head.y, 0.001), snappedf(head.z, 0.001)]})
		var json := FileAccess.open("res://creatures/templates/" + creature + ".bones.json", FileAccess.WRITE)
		json.store_string(JSON.stringify({"creature": creature, "units": "metres", "up": "+Y", "facing": "-Z", "bones": bones}, "  "))
		json.close()
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(root, state)
		if err == OK:
			err = doc.write_to_filesystem(state, ProjectSettings.globalize_path("res://creatures/templates/" + creature + ".glb"))
		print(creature, ": ", bones.size(), " bones, glb ", error_string(err))
		root.free()
		if err != OK:
			quit(1)
			return
	quit()
