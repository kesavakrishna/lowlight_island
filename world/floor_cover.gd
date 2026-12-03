extends Node3D
# v9 forest pass (owner: full floor cover near the player, about 40 m, thinning to painted moss beyond):
# a carpet of ferns, broad-leaved herbs and low seedlings that travels with the camera. Each species is one
# MultiMesh on a fixed grid round this node; the node snaps to the grid as the camera moves, and the shader
# (world/floor_cover.gdshader) keys every plant to its world cell, so plants never slide. Ground height,
# forest cover and trails come from maps built once from the generator. No collision, no shadows cast.

const REACH := 40.0

var g
var materials: Array[ShaderMaterial] = []
var spacing_max := 1.0

func build(game) -> void:
	g = game
	var gen = g.gen
	var n: int = gen.N
	var heights := Image.create(n, n, false, Image.FORMAT_RF)
	var cover := Image.create(n, n, false, Image.FORMAT_R8)
	for z in range(n):
		for x in range(n):
			var i: int = z*n+x
			heights.set_pixel(x, z, Color(gen.height[i], 0, 0))
			var c: Vector2 = gen.cell_pos(x, z)
			var p := Vector3(c.x, 0, c.y)
			var forest: float = pow(clampf(gen.weight(p, gen.FOREST)+gen.weight(p, gen.WET)*0.5, 0.0, 1.0), 1.5)  # forest and marsh only: plains keep their clumped grass
			var ok: bool = gen.water_kind[i] == 0 and gen.coast[i] > 6.0 and gen.fresh_dist[i] > 1.5 and gen.slope_at(p) < 0.75
			cover.set_pixel(x, z, Color(clampf(forest, 0.0, 1.0) if ok else 0.0, 0, 0))
	var height_tex := ImageTexture.create_from_image(heights)
	var cover_tex := ImageTexture.create_from_image(cover)
	var atlas: Texture2D = load("res://flora/leaf_atlas.res")
	var rect := Vector4(gen.ORIGIN, gen.ORIGIN, gen.CELL*n, n)
	# [mesh, spacing, density, atlas row, tint a, tint b, accent, accent patches]
	var species := [
		[fern_mesh(), 1.1, 1.1, 3.0, Color(0.11, 0.25, 0.08), Color(0.2, 0.34, 0.1), Color(0.66, 0.34, 0.58), 0.06],
		[herb_mesh(), 1.15, 0.9, 0.0, Color(0.1, 0.23, 0.1), Color(0.18, 0.31, 0.12), Color(0.42, 0.32, 0.62), 0.05],
		[seedling_mesh(), 0.7, 1.2, 2.0, Color(0.12, 0.25, 0.08), Color(0.2, 0.32, 0.1), Color(0.2, 0.32, 0.1), 0.0],
	]
	for k in range(species.size()):
		var s: Array = species[k]
		var spacing: float = s[1]
		spacing_max = maxf(spacing_max, spacing)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://world/floor_cover.gdshader")
		mat.set_shader_parameter("height_map", height_tex)
		mat.set_shader_parameter("cover_map", cover_tex)
		mat.set_shader_parameter("trail_map", g.trails.texture())
		mat.set_shader_parameter("leaf_atlas", atlas)
		mat.set_shader_parameter("grid_rect", rect)
		mat.set_shader_parameter("spacing", spacing)
		mat.set_shader_parameter("reach", REACH)
		mat.set_shader_parameter("density", s[2])
		mat.set_shader_parameter("seed", float(k)*31.7+float(g.world_seed % 1000))
		mat.set_shader_parameter("tile_row", s[3])
		mat.set_shader_parameter("tint_a", Vector3(s[4].r, s[4].g, s[4].b))
		mat.set_shader_parameter("tint_b", Vector3(s[5].r, s[5].g, s[5].b))
		mat.set_shader_parameter("accent", Vector3(s[6].r, s[6].g, s[6].b))
		mat.set_shader_parameter("accent_patches", s[7])
		materials.append(mat)
		var side := int(ceil(REACH*2.0/spacing))
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = s[0]
		batch.instance_count = side*side
		for z in range(side):
			for x in range(side):
				batch.set_instance_transform(z*side+x, Transform3D(Basis(), Vector3((x-side*0.5)*spacing, 0, (z-side*0.5)*spacing)))
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		view.material_override = mat
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.custom_aabb = AABB(Vector3(-REACH-4.0, -400.0, -REACH-4.0), Vector3(REACH*2.0+8.0, 800.0, REACH*2.0+8.0))
		view.set_meta("spacing", spacing)
		add_child(view)

func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	for view in get_children():
		var spacing: float = view.get_meta("spacing")
		view.global_position = Vector3(snappedf(p.x, spacing), 0.0, snappedf(p.z, spacing))

# ---- the plants: cards whose UV spans the whole atlas tile (x across, y from base to tip) ----

func card(st: SurfaceTool, base: Vector3, out: Vector3, up: float, width: float, length: float) -> void:
	var dir := (out+Vector3.UP*up).normalized()
	var across := dir.cross(Vector3.UP).normalized()
	if across.length_squared() < 0.01:
		across = Vector3.RIGHT
	var tip := base+dir*length
	var quad := [[base-across*width*0.5, Vector2(0, 0)], [base+across*width*0.5, Vector2(1, 0)], [tip+across*width*0.5, Vector2(1, 1)], [tip-across*width*0.5, Vector2(0, 1)]]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_uv(quad[k][1])
		st.set_normal((Vector3.UP+out*0.4).normalized())
		st.add_vertex(quad[k][0])

# A fern: fronds arching out all round.
func fern_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(5):
		var out := Vector3.FORWARD.rotated(Vector3.UP, k*TAU/5.0+0.3)
		card(st, out*0.05, out, 0.9, 0.8, 1.25)
	return st.commit()

# A broad-leaved herb: three crossed leafy sprays, more upright.
func herb_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(3):
		var out := Vector3.FORWARD.rotated(Vector3.UP, k*TAU/3.0)
		card(st, Vector3.ZERO, out, 2.6, 0.85, 0.95)
	return st.commit()

# Low seedlings and moss tufts.
func seedling_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(2):
		var out := Vector3.FORWARD.rotated(Vector3.UP, k*PI*0.5)
		card(st, Vector3.ZERO, out, 3.5, 0.45, 0.42)
	return st.commit()
