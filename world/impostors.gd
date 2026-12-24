extends Node
# World v7 (owner): far trees as impostors instead of blob crowns. After the island is built, each tree
# species' distant model is rendered from 8 directions into one atlas strip (a SubViewport with its own
# world, lit by flat ambient light only, so the atlas holds the model's own colours). Beyond the far
# distance every tree is then a camera-facing quad (turning about its vertical axis only) that shows the
# frame nearest the direction it is seen from, lit and fogged like everything else. The blob crowns stay
# as the fallback until the impostors are ready (and in headless runs, where nothing renders).

const FRAMES := 8
const RES := 192

var g
var atlases := {}         # species -> [ImageTexture, span (m), centre height (m)]
var layers: Array[MultiMeshInstance3D] = []
var ready_to_show := false
var shader := preload("res://world/impostor.gdshader")

func setup(game) -> void:
	g = game

# entries_by_cell: the island's far_crowns (cell -> [[pose, species], ...]) before it clears them.
func build(entries_by_cell: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var species_list: Array = []
	for cell in entries_by_cell:
		for entry in entries_by_cell[cell]:
			if not species_list.has(entry[1]) and g.flora.has(entry[1]+" distant"):
				species_list.append(entry[1])
	var view := SubViewport.new()
	view.size = Vector2i(RES*FRAMES, RES)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	view.add_child(world_env)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	view.add_child(camera)
	add_child(view)
	camera.current = true
	for species in species_list:
		var mesh: Mesh = g.flora[species+" distant"]
		var box: AABB = mesh.get_aabb()
		var span := maxf(maxf(box.size.x, box.size.z), box.size.y)*1.04
		var holder := Node3D.new()
		view.add_child(holder)
		for i in range(FRAMES):
			var copy := MeshInstance3D.new()
			copy.mesh = mesh
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var centre := box.get_center()
			copy.transform = Transform3D(Basis(Vector3.UP, i*TAU/FRAMES), Vector3((i+0.5)*span, 0, 0))*Transform3D(Basis.IDENTITY, -Vector3(centre.x, 0, centre.z))
			holder.add_child(copy)
		camera.size = span
		camera.position = Vector3(span*FRAMES*0.5, box.get_center().y, span*4.0)
		camera.look_at(camera.position-Vector3(0, 0, 1), Vector3.UP)
		camera.near = 0.1
		camera.far = span*10.0
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		holder.queue_free()
		if image == null or image.is_empty():
			continue
		image.generate_mipmaps()
		atlases[species] = [ImageTexture.create_from_image(image), span, box.get_center().y]
	view.queue_free()
	make_layers(entries_by_cell)

# One MultiMesh per 64 m cell for every species in it (speed: one draw per cell, not per species and cell):
# the atlases are layers of one Texture2DArray, and each instance carries its species' layer.
func make_layers(entries_by_cell: Dictionary) -> void:
	var images: Array[Image] = []
	var layer_of := {}
	for species in atlases:
		var image: Image = (atlases[species][0] as ImageTexture).get_image()
		if image.get_format() != Image.FORMAT_RGBA8:
			image.convert(Image.FORMAT_RGBA8)
		if not image.has_mipmaps():
			image.generate_mipmaps()
		layer_of[species] = images.size()
		images.append(image)
	if images.is_empty():
		return
	var array := Texture2DArray.new()
	if array.create_from_images(images) != OK:
		return
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("atlas", array)
	mat.set_shader_parameter("frames", FRAMES)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	# Speed: 256 m regions (one draw each; the impostors are visible island-wide, so 64 m cells cost
	# about 700 draws on an open view).
	var regions := {}
	for cell in entries_by_cell:
		for entry in entries_by_cell[cell]:
			if layer_of.has(entry[1]):
				var o: Vector3 = entry[0].origin
				var key := Vector2i(floori(o.x/256.0), floori(o.z/256.0))
				if not regions.has(key):
					regions[key] = []
				regions[key].append(entry)
	for region in regions:
		var items: Array = regions[region]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = quad
		batch.instance_count = items.size()
		var anchor: Vector3 = items[0][0].origin
		for i in range(items.size()):
			var pose: Transform3D = items[i][0]
			var species: String = items[i][1]
			var s: float = pose.basis.y.length()
			var x_axis: Vector3 = pose.basis.x
			var yaw := atan2(-x_axis.z, x_axis.x)
			var size: float = float(atlases[species][1])*s
			batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, size, size)), pose.origin-anchor+Vector3.UP*float(atlases[species][2])*s))
			batch.set_instance_custom_data(i, Color(fposmod(yaw, TAU)/TAU, float(layer_of[species]), 0, 0))
		var layer := MultiMeshInstance3D.new()
		layer.multimesh = batch
		layer.material_override = mat
		layer.position = anchor
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Cohesion pass: each impostor fades in by its own distance as its tree's distant model fades out
		# (the shared dither, world/nature.gd), instead of the whole layer appearing at once.
		g.nature.fade(layer, 0.0, 0.0, g.far_distance-0.01, g.far_distance)
		layer.visibility_range_end = 2600.0
		layer.add_to_group("canopy_horizon")
		g.add_child(layer)
		layers.append(layer)
	ready_to_show = not layers.is_empty()
	if ready_to_show:
		for blob in g.far_tree_layer:
			blob.visible = false
		for blob in g.far_filler_layer:
			blob.visible = false

func set_far_distance(d: float) -> void:
	for layer in layers:
		g.nature.fade(layer, 0.0, 0.0, d-0.01, d)
		layer.visibility_range_end = 2600.0
