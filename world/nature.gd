extends RefCounted
# Cohesion pass (owner, 4 December 2026: "looks good but doesn't feel good: models from different art
# directions"). Every model surface goes through one family of materials (world/plant.gdshaderinc and the
# leaf, bark, grass and rock shaders), sharing world/nature.gdshaderinc: one palette set by the older trees,
# one wind, one leaf light, and one way of fading with distance (a dither, per plant, instead of the engine's
# fade, which drew fading trees in the transparent pass and made trunks flicker and look see-through).
# This module converts the materials, builds the island's moss field, and sets each batch's fade distances.

const PLANT := preload("res://world/plant.gdshader")
const PLANT_TWO_SIDED := preload("res://world/plant_two_sided.gdshader")
const PLANT_CUTOUT := preload("res://world/plant_cutout.gdshader")
const MOSS := preload("res://world/moss.gdshader")
const LEAF_WEAR := preload("res://world/ground/leaf_wear.webp")
# Surfaces that hold still in the wind and take no light through.
const STILL := ["Wood", "Cutwood", "Rock", "Stone", "Node", "Culm", "Culms", "Stipe", "Cap", "Shelf", "Spots", "Moss", "Litter"]
const WIND_DIR := Vector2(0.92, 0.38)       # the prevailing wind (the old habitat sway's direction)
const WEATHER_SIDE := Vector2(0.8, -0.6)    # the side of a trunk that stays wet away from water (the old bark's moss side)
const SLACK := 1.0                           # culling distance beyond a fade's exact bound (the eye is set once a frame)

var g
var converted := {}  # [StandardMaterial3D, lever, lever_max, sheath] -> ShaderMaterial
var moss_image: Image
var moss_amounts := PackedFloat32Array()
const MOSS_RES := 320  # 8 m per pixel over the generator's 2560 m square

func setup(game) -> void:
	g = game
	RenderingServer.global_shader_parameter_set("palette_pull", 1.0)
	RenderingServer.global_shader_parameter_set("gloom", g.GLOOM)
	RenderingServer.global_shader_parameter_set("wind_dir", WIND_DIR.normalized())
	RenderingServer.global_shader_parameter_set("wind_strength", 1.0)

# ---- Materials ---------------------------------------------------------------------------------------------

# Every StandardMaterial3D surface of every loaded model becomes one of the plant materials. `trees`: the kinds
# whose Moss surface is a sheath round the trunk (shown only on mossy trees).
func unify_flora(trees: Array) -> void:
	var count := 0
	for key in g.flora:
		var model = g.flora[key]
		if not model is ArrayMesh:
			continue
		var base: String = String(key).trim_suffix(" distant")
		count += unify_mesh(model, base in trees)
	var glow: Array[Material] = []
	for mat in g.glow_materials:
		glow.append(converted_of(mat))
	g.glow_materials = glow
	g.shown_glow = -1.0  # they have not been given it yet
	print("nature: %d surfaces on the shared materials" % count)

func unify_mesh(model: ArrayMesh, tree := false) -> int:
	var count := 0
	var height: float = model.get_aabb().end.y
	for i in model.get_surface_count():
		var mat := model.surface_get_material(i)
		if mat is StandardMaterial3D:
			model.surface_set_material(i, material_for(mat, height, tree))
			count += 1
	return count

func material_for(mat: StandardMaterial3D, height: float, tree := false) -> ShaderMaterial:
	var name := mat.resource_name
	var still := name in STILL
	var small := height <= 4.0
	var lever := 0.0
	var lever_max := 3.0
	if not still:
		lever = 1.0 if small else 0.2  # a crown only stirs (its branches hold still); a herb or shrub sways
		lever_max = maxf(height, 0.5) if small else 6.0
	var sheath := tree and name == "Moss"
	var key := [mat, lever, lever_max, sheath]
	if converted.has(key):
		return converted[key]
	var cutout := mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and mat.albedo_texture != null
	var two_sided := mat.cull_mode == BaseMaterial3D.CULL_DISABLED
	var out := ShaderMaterial.new()
	out.shader = PLANT_CUTOUT if cutout else (PLANT_TWO_SIDED if two_sided else PLANT)
	out.resource_name = name
	out.set_shader_parameter("sheath", sheath)
	if name == "Moss":
		out.shader = MOSS
		g.paint_ground(out)
	# Other photo textures (triplanar) are left out: the model keeps its own colour, like everything else.
	var textured: bool = mat.albedo_texture != null and not mat.uv1_triplanar
	out.set_shader_parameter("albedo", Color.WHITE if mat.uv1_triplanar else mat.albedo_color)
	out.set_shader_parameter("use_texture", textured)
	if textured:
		out.set_shader_parameter("albedo_texture", mat.albedo_texture)
	if mat.emission_enabled:
		out.set_shader_parameter("emission", mat.emission)
		out.set_shader_parameter("emission_energy", mat.emission_energy_multiplier)
	out.set_shader_parameter("leafy", not still)
	out.set_shader_parameter("leaf_wear", LEAF_WEAR)
	out.set_shader_parameter("lever", lever)
	out.set_shader_parameter("lever_max", lever_max)
	for meta in mat.get_meta_list():
		out.set_meta(meta, mat.get_meta(meta))
	out.set_meta("source", mat)
	converted[key] = out
	return out

# The converted material for a source material (any of its variants: they share the glow settings).
func converted_of(mat: Material) -> Material:
	for key in converted:
		if key[0] == mat:
			return converted[key]
	return mat

# The night glow (island.update_light) on a glowing surface, old or converted.
func set_glow(mat: Material, energy: float) -> void:
	if mat is ShaderMaterial:
		mat.set_shader_parameter("emission_energy", energy)
	elif mat is StandardMaterial3D:
		mat.emission_energy_multiplier = energy

# ---- Distance fades ----------------------------------------------------------------------------------------

# Fade `node`'s models out over [out_start, out_end] and/or in over [in_start, in_end] (0 = no fade that way),
# each model by its own distance: from the camera to the centre of its box, the way the engine measures a node.
# The engine culls the node, without its own fade, where the furthest model in it has gone: exactly at the fade
# for a single model; for a batch, half its box's diagonal beyond (no model's centre is further from the
# batch's centre). Call it once the node's mesh or batch is filled.
func fade(node: GeometryInstance3D, out_start: float, out_end: float, in_start := 0.0, in_end := 0.0) -> void:
	var mesh: Mesh = null
	var reach := 0.0
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D and node.multimesh != null:
		mesh = node.multimesh.mesh
		reach = node.multimesh.get_aabb().size.length()*0.5
	node.set_instance_shader_parameter("lod_fade", Vector4(out_start, out_end, in_start, in_end))
	node.set_instance_shader_parameter("lod_centre", mesh.get_aabb().get_center() if mesh != null else Vector3.ZERO)
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	node.visibility_range_end_margin = 0.0
	node.visibility_range_begin_margin = 0.0
	node.visibility_range_end = out_end+reach+SLACK if out_end > 0.0 else 0.0
	node.visibility_range_begin = maxf(in_start-reach-SLACK, 0.0) if in_end > 0.0 else 0.0

func fade_of(node: GeometryInstance3D) -> Vector4:
	var f = node.get_instance_shader_parameter("lod_fade")
	return f if f is Vector4 else Vector4.ZERO

# ---- Moss --------------------------------------------------------------------------------------------------

# The island's moss field, from the generator's maps: damp ground near fresh water and in wetlands, shade in
# the forest, a broad patchiness of its own (so mossy trees gather in groves), none toward the salty coast and
# less up high. R = amount, G/B = the side of a trunk that stays wet: toward the nearest water where there is
# some, else the weather side. Drawn by world/bark.gdshader, the plant sheaths, and read by world/overgrowth.gd.
func build_moss_map() -> void:
	var gen = g.gen
	var noise := FastNoiseLite.new()
	noise.seed = int(g.world_seed)+911
	noise.frequency = 0.006
	noise.fractal_octaves = 2
	moss_image = Image.create(MOSS_RES, MOSS_RES, false, Image.FORMAT_RGB8)
	moss_amounts.resize(MOSS_RES*MOSS_RES)
	var step: float = 2560.0/MOSS_RES
	var stride: int = roundi(step/gen.CELL)
	for z in range(MOSS_RES):
		for x in range(MOSS_RES):
			var nx := mini(x*stride+stride/2, gen.N-2)
			var nz := mini(z*stride+stride/2, gen.N-2)
			var i: int = nz*gen.N+nx
			var fd: float = 0.0 if gen.water_kind[i] != gen.NONE else gen.fresh_dist[i]
			var wet := 1.0-smoothstep(4.0, 50.0, fd)
			var wetland: float = gen.weights[gen.WET][i]
			var forest: float = gen.weights[gen.FOREST][i]
			var salt := 1.0-smoothstep(6.0, 40.0, gen.coast[i])
			var high := smoothstep(45.0, 120.0, gen.height[i])
			var px: float = gen.ORIGIN+(x+0.5)*step
			var pz: float = gen.ORIGIN+(z+0.5)*step
			var patch := noise.get_noise_2d(px, pz)*0.5+0.5
			var m := 0.6*wet+0.45*wetland+0.35*forest*(0.5+0.5*patch)+0.3*(patch-0.5)-0.7*salt-0.2*high
			# From 0.18: about two trees in five carry moss on seed 1057 (dry forest only in its damp patches).
			var amount := smoothstep(0.18, 0.6, m) if gen.coast[i] > 0.0 else 0.0
			# The wet side: down the distance-to-water slope (toward the water), blended with the weather side.
			var gx: float = gen.fresh_dist[i+1]-gen.fresh_dist[i-1]
			var gz: float = gen.fresh_dist[i+gen.N]-gen.fresh_dist[i-gen.N]
			var to_water := -Vector2(gx, gz)
			to_water = to_water.normalized() if to_water.length() > 0.01 else WEATHER_SIDE
			var side := WEATHER_SIDE.lerp(to_water, wet*0.8).normalized()
			moss_amounts[z*MOSS_RES+x] = amount
			moss_image.set_pixel(x, z, Color(amount, side.x*0.5+0.5, side.y*0.5+0.5))
	RenderingServer.global_shader_parameter_set("moss_map", ImageTexture.create_from_image(moss_image))
	RenderingServer.global_shader_parameter_set("moss_rect", Vector4(gen.ORIGIN, gen.ORIGIN, 2560.0, 2560.0))

# How mossy the bark of a tree standing at p is (0-1), the same field the shaders draw.
func moss_at(p: Vector3) -> float:
	if moss_amounts.is_empty():
		return 0.0
	var step: float = 2560.0/MOSS_RES
	var t := Vector2((p.x-g.gen.ORIGIN)/step-0.5, (p.z-g.gen.ORIGIN)/step-0.5)
	var i := Vector2i(clampi(floori(t.x), 0, MOSS_RES-2), clampi(floori(t.y), 0, MOSS_RES-2))
	var f := (t-Vector2(i)).clamp(Vector2.ZERO, Vector2.ONE)
	var a := moss_amounts[i.y*MOSS_RES+i.x]
	var b := moss_amounts[i.y*MOSS_RES+i.x+1]
	var c := moss_amounts[(i.y+1)*MOSS_RES+i.x]
	var d := moss_amounts[(i.y+1)*MOSS_RES+i.x+1]
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)
