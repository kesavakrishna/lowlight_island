extends SceneTree
# World update: real leaves. Two steps, headless, run once after the flora is (re)baked:
#   engine/Godot_console.exe --headless --path . --script world/bake_leaves.gd -- <folder with the two ambientCG zips' contents>
# 1. Atlases: combines ambientCG LeafSet022 (broad leaves) and LeafSet013 (slim leaves), CC0, colour +
#    opacity into world/textures/leaves_broad.png and leaves_slim.png, and finds each leaf's rectangle
#    (world/textures/leaves.json), so the shader can lay one whole leaf over each modelled leaf.
# 2. Leaf coordinates: every "Foliage" surface in flora/*.res gets, per leaf (each leaf is a separate strip
#    of triangles), UV from stalk (v 0) to tip (v 1) and across the blade (u 0..1), plus UV2 = (a random
#    number for the leaf, the leaf's width over its length). The stalk end is the darker end (the model
#    generator shades leaves lighter toward the tip). Materials and surface order are kept.

# key: [ambientCG id, output file, turn the image a quarter left (blades lying with the base on the left)].
# The grass blades (Foliage001 long, Foliage006 curved, Foliage008 broad) feed world/grass.gd.
const ATLASES := {"broad": ["LeafSet022", "leaves_broad", false], "slim": ["LeafSet013", "leaves_slim", false],
	"grass_long": ["Foliage001", "grass_long", false], "grass_curved": ["Foliage006", "grass_curved", false],
	"grass_broad": ["Foliage008", "grass_broad", true]}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		var rects := {}
		for key in ATLASES:
			rects[key] = make_atlas(args[0], ATLASES[key][0], "res://world/textures/%s.png" % ATLASES[key][1], ATLASES[key][2])
		var file := FileAccess.open("res://world/textures/leaves.json", FileAccess.WRITE)
		file.store_string(JSON.stringify(rects, "\t"))
		file.close()
	if args.has("--sprays"):  # leafy twig sprays composed from the broad leaves (world/make_flora.gd crowns)
		make_sprays()
		quit()
		return
	if args.has("--atlases"):  # only the atlases (the flora already has its leaf coordinates)
		quit()
		return
	var count := 0
	for name in DirAccess.get_files_at("res://flora"):
		if name.ends_with(".res"):
			count += bake_mesh("res://flora/"+name)
	print("leaf coordinates baked into %d foliage surfaces" % count)
	quit()

# Four leafy twigs (2 x 2 cells of 512 px) in world/textures/leaves_spray.png: a thin stem with nine
# photo leaves (from leaves_broad.png) alternating up it, smaller toward the tip. One crown card then shows
# a whole spray instead of a single leaf, so crowns look full without millions of vertices.
func make_sprays() -> void:
	var src := Image.load_from_file(ProjectSettings.globalize_path("res://world/textures/leaves_broad.png"))
	src.convert(Image.FORMAT_RGBA8)
	var rects: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/textures/leaves.json")).broad
	var out := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.1, 0.16, 0.06, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var w := src.get_width()
	var h := src.get_height()
	for cell in range(4):
		var origin := Vector2((cell%2)*512, (cell/2)*512)
		var foot := origin+Vector2(256, 500)
		var tip := origin+Vector2(256+rng.randf_range(-40, 40), 40)
		# Stem.
		for k in range(200):
			var p := foot.lerp(tip, k/199.0)
			for dx in range(-2, 3):
				out.set_pixelv(Vector2i(p)+Vector2i(dx, 0), Color(0.18, 0.14, 0.08, 1.0))
		for l in range(10):
			var t := 0.12+0.86*l/9.0
			var at := foot.lerp(tip, t)
			var side := -1.0 if l%2 == 0 else 1.0
			var angle := deg_to_rad(rng.randf_range(35, 62))*side if l < 9 else rng.randf_range(-0.15, 0.15)
			var length := lerpf(210.0, 120.0, t)*rng.randf_range(0.85, 1.1)
			var r: Array = rects[rng.randi()%rects.size()]
			var aspect: float = (float(r[2])*w)/(float(r[3])*h)
			var width := length*aspect
			var along := Vector2(sin(angle), -cos(angle))
			var across := Vector2(-along.y, along.x)
			var lo := (at-Vector2(1, 1)*length).floor()
			var hi := (at+Vector2(1, 1)*length).ceil()
			for y in range(maxi(int(lo.y), int(origin.y)), mini(int(hi.y), int(origin.y)+512)):
				for x in range(maxi(int(lo.x), int(origin.x)), mini(int(hi.x), int(origin.x)+512)):
					var d := Vector2(x, y)-at
					var v := d.dot(along)/length
					var u := d.dot(across)/width+0.5
					if v < 0.0 or v > 1.0 or u < 0.0 or u > 1.0:
						continue
					var s := src.get_pixel(clampi(int((float(r[0])+u*float(r[2]))*w), 0, w-1), clampi(int((float(r[1])+(1.0-v)*float(r[3]))*h), 0, h-1))
					if s.a < 0.05:
						continue
					var under := out.get_pixel(x, y)
					out.set_pixel(x, y, Color(lerpf(under.r, s.r, s.a), lerpf(under.g, s.g, s.a), lerpf(under.b, s.b, s.a), maxf(under.a, s.a)))
	out.save_png(ProjectSettings.globalize_path("res://world/textures/leaves_spray.png"))
	print("sprays made")

func make_atlas(folder: String, id: String, out: String, turn := false) -> Array:
	var color := Image.load_from_file("%s/%s/%s_2K-PNG_Color.png" % [folder, id, id])
	var alpha := Image.load_from_file("%s/%s/%s_2K-PNG_Opacity.png" % [folder, id, id])
	color.convert(Image.FORMAT_RGBA8)
	alpha.convert(Image.FORMAT_L8)
	if turn:
		color.rotate_90(COUNTERCLOCKWISE)
		alpha.rotate_90(COUNTERCLOCKWISE)
	var size := 1024
	color.resize(size, size, Image.INTERPOLATE_LANCZOS)
	alpha.resize(size, size, Image.INTERPOLATE_LANCZOS)
	for y in range(size):
		for x in range(size):
			var c := color.get_pixel(x, y)
			c.a = alpha.get_pixel(x, y).r
			color.set_pixel(x, y, c)
	color.save_png(out)
	# Leaf rectangles: connected opaque blobs on a coarse grid, padded slightly, larger than a few cells.
	var grid := 128
	var small := alpha.duplicate()
	small.resize(grid, grid, Image.INTERPOLATE_BILINEAR)
	var seen := {}
	var rects: Array = []
	for y in range(grid):
		for x in range(grid):
			if seen.has(Vector2i(x, y)) or small.get_pixel(x, y).r < 0.3:
				continue
			var lo := Vector2i(x, y)
			var hi := Vector2i(x, y)
			var stack: Array[Vector2i] = [Vector2i(x, y)]
			seen[Vector2i(x, y)] = true
			var cells := 0
			while not stack.is_empty():
				var p: Vector2i = stack.pop_back()
				cells += 1
				lo = lo.min(p)
				hi = hi.max(p)
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var q: Vector2i = p+d
					if q.x >= 0 and q.y >= 0 and q.x < grid and q.y < grid and not seen.has(q) and small.get_pixel(q.x, q.y).r >= 0.3:
						seen[q] = true
						stack.append(q)
			if cells > 40:
				rects.append([float(lo.x-1)/grid, float(lo.y-1)/grid, float(hi.x-lo.x+3)/grid, float(hi.y-lo.y+3)/grid])
	print(id, " leaves found: ", rects.size())
	return rects

func bake_mesh(path: String) -> int:
	var mesh = load(path)
	if not mesh is ArrayMesh:
		return 0
	var foliage := false
	for s in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(s)
		if mat != null and mat.resource_name == "Foliage":
			foliage = true
	if not foliage:
		return 0
	var out := ArrayMesh.new()
	var baked := 0
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var mat: Material = mesh.surface_get_material(s)
		if mat != null and mat.resource_name == "Foliage":
			leaf_coordinates(arrays)
			baked += 1
		var flags: int = mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)  # (the stored levels of detail read back unusable; the distant models cover far views)
		out.surface_set_material(s, mat)
		out.surface_set_name(s, mesh.surface_get_name(s))
	out.resource_name = mesh.resource_name
	ResourceSaver.save(out, path)
	return baked

func find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i

func leaf_coordinates(arrays: Array) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var old_uv = arrays[Mesh.ARRAY_TEX_UV]
	var n := verts.size()
	var parent := PackedInt32Array()
	parent.resize(n)
	for i in range(n):
		parent[i] = i
	if index.is_empty():
		for t in range(0, n, 3):
			for k in [1, 2]:
				parent[find(parent, t+k)] = find(parent, t)
	else:
		for t in range(0, index.size(), 3):
			var a := find(parent, index[t])
			parent[find(parent, index[t+1])] = a
			parent[find(parent, index[t+2])] = find(parent, index[t])
	var groups := {}
	for i in range(n):
		var root := find(parent, i)
		if not groups.has(root):
			groups[root] = PackedInt32Array()
		groups[root].append(i)
	var uv := PackedVector2Array()
	uv.resize(n)
	var uv2 := PackedVector2Array()
	uv2.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = n
	for root in groups:
		var members: PackedInt32Array = groups[root]
		var centre := Vector3.ZERO
		for i in members:
			centre += verts[i]
		centre /= members.size()
		var along := principal(verts, members, centre, Vector3.ZERO)
		# Across the blade: in the leaf's own plane (its average normal x the length), so a narrow leaf's arch
		# is not mistaken for its width.
		var facing := Vector3.ZERO
		for i in members:
			facing += normals[i] if normals.size() == n else Vector3.ZERO
		var across := facing.cross(along).normalized() if facing.length_squared() > 1e-8 else principal(verts, members, centre, along)
		if across.length_squared() < 0.5:
			across = principal(verts, members, centre, along)
		var s_lo := INF
		var s_hi := -INF
		var w_max := 0.0001
		for i in members:
			var d := verts[i]-centre
			s_lo = minf(s_lo, d.dot(along))
			s_hi = maxf(s_hi, d.dot(along))
			w_max = maxf(w_max, absf(d.dot(across)))
		var length := maxf(s_hi-s_lo, 0.0001)
		# Which end is the stalk: the darker one (or the existing UV's v = 0 end).
		var flip := false
		var low_end := 0.0
		var high_end := 0.0
		for i in members:
			var t := ((verts[i]-centre).dot(along)-s_lo)/length
			var shade: float = (old_uv[i].y if old_uv != null and (old_uv as PackedVector2Array).size() == n else (colors[i].get_luminance() if colors.size() == n else t))
			if t < 0.3:
				low_end += shade
			elif t > 0.7:
				high_end += shade
		flip = low_end > high_end
		var random := rng.randf()
		for i in members:
			var d := verts[i]-centre
			var v := (d.dot(along)-s_lo)/length
			uv[i] = Vector2(d.dot(across)/(2.0*w_max)+0.5, 1.0-v if flip else v)
			uv2[i] = Vector2(random, 2.0*w_max/length)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2

# The main direction of a set of points (power iteration on their spread), at right angles to `not_this`.
func principal(verts: PackedVector3Array, members: PackedInt32Array, centre: Vector3, not_this: Vector3) -> Vector3:
	var xx := 0.0; var xy := 0.0; var xz := 0.0; var yy := 0.0; var yz := 0.0; var zz := 0.0
	for i in members:
		var d := verts[i]-centre
		d -= not_this*d.dot(not_this)
		xx += d.x*d.x; xy += d.x*d.y; xz += d.x*d.z; yy += d.y*d.y; yz += d.y*d.z; zz += d.z*d.z
	var v := Vector3(0.6, 0.5, 0.62) if not_this == Vector3.ZERO else not_this.cross(Vector3(0.3, 0.9, 0.2)).normalized()
	for k in range(10):
		v = Vector3(xx*v.x+xy*v.y+xz*v.z, xy*v.x+yy*v.y+yz*v.z, xz*v.x+yz*v.y+zz*v.z)
		v -= not_this*v.dot(not_this)
		if v.length_squared() < 1e-12:
			return not_this.cross(Vector3.UP).normalized() if not_this != Vector3.ZERO else Vector3.UP
		v = v.normalized()
	return v
