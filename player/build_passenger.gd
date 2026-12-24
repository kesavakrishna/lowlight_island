extends SceneTree
# Builds the player's body, the passenger (PLAYER-BODY-PLAN.md, stages 1-2), from the CC0 MakeHuman assets:
#   engine/Godot_console.exe --headless --path . --script player/build_passenger.gd [-- <makehuman folder>]
# The source folder (default ../makehuman, beside this project) holds the downloaded files; fetch them with
# player/tools/fetch-makehuman.mjs. Writes player/passenger/Passenger.scn.
#
# * Body: MakeHuman's base mesh (hm08) shaped by its macro targets: an adult man of average height, a
#   little more muscle than average (a mixed-ancestry face; change MACRO for another look).
# * Skeleton: MakeHuman's default skeleton and weights, without the face, breast and toe bones (their
#   weights go to the nearest kept bone). 3-joint fingers and thumbs. Rest poses are world-aligned (like
#   creatures/creature_kit.gd), so code poses bones by plain rotations. At most 4 weights per vertex.
# * Outfit and details fitted to the shaped body the way MakeHuman fits them (.mhclo: each vertex rides
#   on three body vertices): striped shirt and jeans (male_casualsuit03), brown shoes (shoes01), short
#   hair (short02), eyebrows, eyelashes, brown eyes. Body skin under the clothes is removed.
# * Baked into vertex colours: R = cavity (soft shade in creases and between fingers),
#   G = grime (hands, forearms, lower legs), B = 0.
# * Materials: player/skin.gdshader, player/cloth.gdshader, player/hair.gdshader (matte, softened, in the
#   game's look). Textures are stored compressed (S3TC) inside the scene.
#
# The model faces -Z, +X is its right, Y up, metres, feet at y = 0.

const OUT := "res://player/passenger/Passenger.scn"
const SCALE := 0.1   # MakeHuman units are decimetres
# About 38 years old: MakeHuman's age runs young (25) to old (90), so 0.8 young and 0.2 old.
const MACRO := {
	"caucasian-male-young": 0.6*0.8, "african-male-young": 0.15*0.8, "asian-male-young": 0.25*0.8,
	"caucasian-male-old": 0.6*0.2, "african-male-old": 0.15*0.2, "asian-male-old": 0.25*0.2,
	"universal-male-young-maxmuscle-averageweight": 0.3*0.8, "universal-male-old-maxmuscle-averageweight": 0.3*0.2,
}
const OUTFIT := [
	# [kind, folder, texture files (diffuse, normal, ao)], in layer order (lower z_depth first)
	["cloth", "clothes/male_casualsuit03", "male_casualsuit03_diffuse.png", "male_casualsuit03_normal.png", "male_casualsuit03_ao.png"],
	["cloth", "clothes/shoes01", "shoes01_diffuse.png", "shoes01_normal.png", ""],
	["hair", "eyelashes/eyelashes01", "eyelashes01.png", "", ""],
	["eyes", "eyes/high-poly", "", "", ""],
]
const SKIN_TEXTURE := "skins/middleage_caucasian_male/middleage_lightskinned_male_diffuse.png"
const EYE_TEXTURE := "eyes/materials/brown_eye.png"

const FACE := ["eye", "jaw", "levator", "oculi", "orbicularis", "oris", "risorius", "special", "temporalis", "tongue"]

var src := ""
var base := PackedVector3Array()      # MakeHuman space (all 19158 vertices, helpers included)
var base_uv := PackedVector2Array()
var groups := {}                      # group name -> Array of faces [[v...], [vt...]]
var weights := []                     # vertex -> {bone: weight} (kept bones only)
var bones: Array[String] = []         # kept bones, parents first
var bone_parent := {}                 # kept bone -> kept parent ("" for root)
var heads := {}
var tails := {}
var lift := 0.0                       # MakeHuman y of the soles

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	src = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://").path_join("../makehuman").simplify_path()
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)  # else headless saves no pixels
	var t0 := Time.get_ticks_msec()
	read_base()
	shape()
	rig()
	var root := Node3D.new()
	root.name = "Passenger"
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton"
	root.add_child(skeleton)
	skeleton.owner = root
	var skin := Skin.new()
	for i in range(bones.size()):
		skeleton.add_bone(bones[i])
	for i in range(bones.size()):
		var b := bones[i]
		var parent: String = bone_parent[b]
		if parent != "":
			skeleton.set_bone_parent(i, bones.find(parent))
		var local: Vector3 = heads[b] - (heads[parent] if parent != "" else Vector3.ZERO)
		skeleton.set_bone_rest(i, Transform3D(Basis(), local))
		skin.add_bind(i, Transform3D(Basis(), heads[b]).affine_inverse())
	skeleton.reset_bone_poses()
	# Clothes first: they say which body skin they cover.
	var hidden := {}
	var parts := []
	for item in OUTFIT:
		var clo := read_mhclo(src.path_join("sys").path_join(item[1]))
		for v in clo.delete:
			hidden[v] = true
		parts.append([item, clo])
	head_frame()
	add_mesh(skeleton, skin, "Body", body_mesh(hidden), skin_material())
	var fur := load("res://player/fur.gdshader")
	var beard_mat := ShaderMaterial.new()
	beard_mat.shader = fur
	beard_mat.set_shader_parameter("density", strand_density(beard, 0.00062))
	add_mesh(skeleton, skin, "Beard", shell_mesh(beard, 0.0095, 16), beard_mat)
	var hair_mat := ShaderMaterial.new()
	hair_mat.shader = fur
	hair_mat.set_shader_parameter("density", strand_density(hair, 0.0008))
	hair_mat.set_shader_parameter("grey", 0.05)
	add_mesh(skeleton, skin, "Hair", shell_mesh(hair, 0.009, 12), hair_mat)
	var brow_mat := ShaderMaterial.new()
	brow_mat.shader = fur
	brow_mat.set_shader_parameter("density", strand_density(brows, 0.0006))
	brow_mat.set_shader_parameter("grey", 0.04)
	brow_mat.set_shader_parameter("thickness", 0.38)
	add_mesh(skeleton, skin, "Brows", shell_mesh(brows, 0.0055, 10, true), brow_mat)
	var knit := ShaderMaterial.new()
	knit.shader = load("res://player/knit.gdshader")
	add_mesh(skeleton, skin, "Beanie", beanie_mesh(), knit)
	for p in parts:
		var item: Array = p[0]
		var clo: Dictionary = p[1]
		var mesh := proxy_mesh(clo, src.path_join("sys").path_join(item[1]))
		add_mesh(skeleton, skin, item[1].get_file().capitalize().replace(" ", ""), mesh, part_material(item))
	root.set_meta("bone_tails", tails_local())
	root.set_meta("height", (eye_height() if heads.has("head") else 1.75))
	var scene := PackedScene.new()
	scene.pack(root)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var err := ResourceSaver.save(scene, OUT, ResourceSaver.FLAG_COMPRESS)
	print("passenger: %d bones, saved %s (%s) in %d ms" % [bones.size(), OUT, error_string(err), Time.get_ticks_msec() - t0])
	quit(0 if err == OK else 1)

# ---------------------------------------------------------------- reading

func read_base() -> void:
	var f := FileAccess.open(src.path_join("base/base.obj"), FileAccess.READ)
	assert(f != null, "missing " + src.path_join("base/base.obj"))
	var group := ""
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("v "):
			var p := line.split(" ", false)
			base.append(Vector3(float(p[1]), float(p[2]), float(p[3])))
		elif line.begins_with("vt "):
			var p := line.split(" ", false)
			base_uv.append(Vector2(float(p[1]), float(p[2])))
		elif line.begins_with("g "):
			group = line.substr(2).strip_edges()
		elif line.begins_with("f "):
			var vs := PackedInt32Array()
			var ts := PackedInt32Array()
			for token in line.substr(2).split(" ", false):
				var parts := token.split("/")
				vs.append(int(parts[0]) - 1)
				ts.append(int(parts[1]) - 1 if parts.size() > 1 and parts[1] != "" else -1)
			if not groups.has(group):
				groups[group] = []
			groups[group].append([vs, ts])

func shape() -> void:
	for target in MACRO:
		var f := FileAccess.open(src.path_join("base/%s.target" % target), FileAccess.READ)
		assert(f != null, "missing target " + target)
		var w: float = MACRO[target]
		while not f.eof_reached():
			var line := f.get_line()
			if line == "" or line.begins_with("#"):
				continue
			var p := line.split(" ", false)
			var i := int(p[0])
			base[i] += Vector3(float(p[1]), float(p[2]), float(p[3]))*w
	lift = INF
	for face in groups["body"]:
		for v in face[0]:
			lift = minf(lift, base[v].y)

# MakeHuman space to the game's: metres, feet on y = 0, facing -Z (MakeHuman faces +Z).
func to_game(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y - lift, -p.z)*SCALE

func joint(name: String, joints: Dictionary) -> Vector3:
	var sum := Vector3.ZERO
	var list: Array = joints[name]
	for v in list:
		sum += base[int(v)]
	return to_game(sum/list.size())

func kept(bone: String) -> bool:
	if bone.begins_with("breast") or bone.begins_with("toe"):
		return false
	for prefix in FACE:
		if bone.begins_with(prefix):
			return false
	return true

func rig() -> void:
	var skel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(src.path_join("base/default.mhskel")))
	var all: Dictionary = skel.bones
	var keep_of := {}   # every bone -> the kept bone that takes its weights
	for b in all:
		var k: String = b
		while not kept(k):
			k = all[k].parent
		keep_of[b] = k
	# Kept bones, parents first.
	var depth := func(b: String) -> int:
		var d := 0
		var p = all[b].parent
		while p != null:
			d += 1
			p = all[p].parent
		return d
	var names: Array = all.keys().filter(func(b: String) -> bool: return kept(b))
	names.sort_custom(func(a: String, b: String) -> bool: return depth.call(a) < depth.call(b) or (depth.call(a) == depth.call(b) and a < b))
	for b in names:
		bones.append(b)
		var p = all[b].parent
		bone_parent[b] = keep_of[p] if p != null else ""
		heads[b] = joint(all[b].head, skel.joints)
		tails[b] = joint(all[b].tail, skel.joints)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(src.path_join("base/default_weights.mhw")))
	weights.resize(base.size())
	for i in range(base.size()):
		weights[i] = {}
	for b in data.weights:
		var target: String = keep_of.get(b, "")
		if target == "":
			continue
		for pair in data.weights[b]:
			var v := int(pair[0])
			var d: Dictionary = weights[v]
			d[target] = d.get(target, 0.0) + float(pair[1])

func read_mhclo(folder: String) -> Dictionary:
	var name := folder.get_file()
	var f := FileAccess.open(folder.path_join(name + ".mhclo"), FileAccess.READ)
	assert(f != null, "missing " + folder)
	var clo := {"refs": [], "delete": [], "scale": {}, "obj": name + ".obj", "weights_file": ""}
	var mode := ""
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var p := line.split(" ", false)
		if p[0] == "obj_file":
			clo.obj = p[1]
			mode = ""
		elif p[0] in ["x_scale", "y_scale", "z_scale"]:
			clo.scale[p[0]] = [int(p[1]), int(p[2]), float(p[3])]
		elif p[0] == "vertexboneweights_file":
			clo.weights_file = p[1]
		elif p[0] == "verts":
			mode = "verts"
		elif p[0] == "delete_verts":
			mode = "delete"
		elif mode == "verts" and p[0].is_valid_int():
			if p.size() == 1:
				clo.refs.append([int(p[0])])
			elif p.size() >= 9:
				clo.refs.append([int(p[0]), int(p[1]), int(p[2]), float(p[3]), float(p[4]), float(p[5]), float(p[6]), float(p[7]), float(p[8])])
			else:
				mode = ""
		elif mode == "delete":
			var k := 0
			while k < p.size():
				if k + 2 < p.size() and p[k + 1] == "-":
					for v in range(int(p[k]), int(p[k + 2]) + 1):
						clo.delete.append(v)
					k += 3
				elif p[k].is_valid_int():
					clo.delete.append(int(p[k]))
					k += 1
				else:
					k += 1
		elif p[0].is_valid_int() == false:
			mode = ""
	return clo

# ---------------------------------------------------------------- meshes

func top4(d: Dictionary) -> Array:
	var pairs := []
	for b in d:
		if d[b] > 0.0:
			pairs.append([bones.find(b), float(d[b])])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	pairs = pairs.slice(0, 4)
	var total := 0.0
	for p in pairs:
		total += p[1]
	var ids := PackedInt32Array([0, 0, 0, 0])
	var ws := PackedFloat32Array([0, 0, 0, 0])
	if pairs.is_empty():
		ids[0] = bones.find("head")
		ws[0] = 1.0
		return [ids, ws]
	for i in range(pairs.size()):
		ids[i] = pairs[i][0]
		ws[i] = pairs[i][1]/total
	return [ids, ws]

func grime_of(d: Dictionary, y: float) -> float:
	var hands := 0.0
	for b in d:
		var name: String = b
		if name.begins_with("finger") or name.begins_with("metacarpal") or name.begins_with("wrist"):
			hands += d[b]
		elif name.begins_with("lowerarm"):
			hands += d[b]*0.45
	return clampf(hands + smoothstep(0.55, 0.1, y)*0.7, 0.0, 1.0)

# Faces (index lists into `pos`) to a skinned, smooth-shaded surface with UV seams split.
func build_surface(faces: Array, pos: PackedVector3Array, uvs: PackedVector2Array, skin_of: Callable, color_of: Callable, custom_of := Callable()) -> ArrayMesh:
	# Smooth normals per position (across UV seams).
	var normals := PackedVector3Array()
	normals.resize(pos.size())
	var tris := []
	for face in faces:
		var vs: PackedInt32Array = face[0]
		var ts: PackedInt32Array = face[1]
		for k in range(1, vs.size() - 1):
			var a := vs[0]
			var b := vs[k]
			var c := vs[k + 1]
			var n := (pos[b] - pos[a]).cross(pos[c] - pos[a])
			normals[a] += n
			normals[b] += n
			normals[c] += n
			tris.append([a, b, c, ts[0], ts[k], ts[k + 1]])
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if custom_of.is_valid():
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var index := {}
	var count := 0
	for t in tris:
		# Godot's front faces wind the other way from OBJ's (and to_game() is a rotation, not a mirror).
		for corner in [0, 2, 1]:
			var v: int = t[corner]
			var vt: int = t[corner + 3]
			var key := Vector2i(v, vt)
			if index.has(key):
				st.add_index(index[key])
				continue
			var sw: Array = skin_of.call(v)
			st.set_normal(normals[v].normalized() if normals[v].length_squared() > 0.0 else Vector3.UP)
			st.set_uv(Vector2(uvs[vt].x, 1.0 - uvs[vt].y) if vt >= 0 else Vector2.ZERO)
			st.set_bones(sw[0])
			st.set_weights(sw[1])
			st.set_color(color_of.call(v, normals[v].normalized()))
			if custom_of.is_valid():
				st.set_custom(0, custom_of.call(v))
			st.add_vertex(pos[v])
			index[key] = count
			st.add_index(count)
			count += 1
	st.generate_tangents()
	return st.commit()

func body_mesh(hidden: Dictionary) -> ArrayMesh:
	var faces := []
	for face in groups["body"]:
		var drop := false
		for v in face[0]:
			if hidden.has(v):
				drop = true
				break
		if not drop:
			faces.append(face)
	var pos := PackedVector3Array()
	pos.resize(base.size())
	for i in range(base.size()):
		pos[i] = to_game(base[i])
	var cavity := cavity_of(groups["body"], pos)
	var skin_of := func(v: int) -> Array: return top4(weights[v])
	var color_of := func(v: int, _n: Vector3) -> Color: return Color(cavity[v], grime_of(weights[v], pos[v].y), maxf(maxf(beard[v], hair[v]*0.8), brows[v]*0.6))
	print("body: %d faces kept of %d" % [faces.size(), groups["body"].size()])
	# CUSTOM0: the rest position and how much of the hand this is, for the hand detail in skin.gdshader.
	var custom_of := func(v: int) -> Color: return Color(pos[v].x, pos[v].y, pos[v].z, hand_of(weights[v]))
	return build_surface(faces, pos, base_uv, skin_of, color_of, custom_of)

# How open each vertex is: 1 on flat or convex skin, toward 0 in creases (between fingers, the armpit,
# under the jaw). Neighbours sitting outward of a vertex's tangent plane mean a crease.
func cavity_of(faces: Array, pos: PackedVector3Array) -> PackedFloat32Array:
	var sum := PackedVector3Array()
	var normal := PackedVector3Array()
	var count := PackedInt32Array()
	sum.resize(pos.size())
	normal.resize(pos.size())
	count.resize(pos.size())
	for face in faces:
		var vs: PackedInt32Array = face[0]
		var n := (pos[vs[1]] - pos[vs[0]]).cross(pos[vs[2]] - pos[vs[0]])
		for k in range(vs.size()):
			var a := vs[k]
			normal[a] += n
			sum[a] += pos[vs[(k + 1) % vs.size()]] + pos[vs[(k + vs.size() - 1) % vs.size()]]
			count[a] += 2
	var out := PackedFloat32Array()
	out.resize(pos.size())
	for i in range(pos.size()):
		out[i] = 1.0
		if count[i] == 0:
			continue
		var centre := sum[i]/count[i]
		var spread := maxf((centre - pos[i]).length(), 0.002)
		var bulge := (centre - pos[i]).dot(normal[i].normalized())/spread
		out[i] = clampf(1.0 - bulge*0.9, 0.35, 1.0)
	# Two smoothing passes so creases fade softly.
	for pass_i in range(2):
		var next := out.duplicate()
		var acc := PackedFloat32Array()
		var cnt := PackedInt32Array()
		acc.resize(pos.size())
		cnt.resize(pos.size())
		for face in faces:
			var vs: PackedInt32Array = face[0]
			for k in range(vs.size()):
				acc[vs[k]] += out[vs[(k + 1) % vs.size()]]
				cnt[vs[k]] += 1
		for i in range(pos.size()):
			if cnt[i] > 0:
				next[i] = lerpf(out[i], acc[i]/cnt[i], 0.5)
		out = next
	return out

func proxy_mesh(clo: Dictionary, folder: String) -> ArrayMesh:
	# The proxy's own OBJ: faces and UVs.
	var f := FileAccess.open(folder.path_join(clo.obj), FileAccess.READ)
	var uvs := PackedVector2Array()
	var faces := []
	var vcount := 0
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("v "):
			vcount += 1
		elif line.begins_with("vt "):
			var p := line.split(" ", false)
			uvs.append(Vector2(float(p[1]), float(p[2])))
		elif line.begins_with("f "):
			var vs := PackedInt32Array()
			var ts := PackedInt32Array()
			for token in line.substr(2).split(" ", false):
				var parts := token.split("/")
				vs.append(int(parts[0]) - 1)
				ts.append(int(parts[1]) - 1 if parts.size() > 1 and parts[1] != "" else -1)
			faces.append([vs, ts])
	assert(vcount == clo.refs.size(), "%s: %d vertices, %d fitting lines" % [clo.obj, vcount, clo.refs.size()])
	# Fit every vertex to the shaped body (MakeHuman's proxy fitting).
	var scale := Vector3.ONE
	for axis in ["x", "y", "z"]:
		if clo.scale.has(axis + "_scale"):
			var s: Array = clo.scale[axis + "_scale"]
			var i := "xyz".find(axis)
			scale[i] = absf(base[s[0]][i] - base[s[1]][i])/s[2]
	var pos := PackedVector3Array()
	var skin_w := []
	for r in clo.refs:
		var p := Vector3.ZERO
		var d := {}
		if r.size() == 1:
			p = base[r[0]]
			d = weights[r[0]]
		else:
			for k in range(3):
				var w := maxf(float(r[3 + k]), 0.0)
				p += base[r[k]]*float(r[3 + k])
				for b in weights[r[k]]:
					d[b] = d.get(b, 0.0) + weights[r[k]][b]*w
			p += Vector3(r[6]*scale.x, r[7]*scale.y, r[8]*scale.z)
		pos.append(to_game(p))
		skin_w.append(d)
	# A proxy's own weights file, where it has one (shoes), wins over weights from its body vertices.
	if clo.weights_file != "" and FileAccess.file_exists(folder.path_join(clo.weights_file)):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(clo.weights_file)))
		var own := []
		own.resize(pos.size())
		for i in range(pos.size()):
			own[i] = {}
		var skel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(src.path_join("base/default.mhskel")))
		for b in data.weights:
			var k: String = b
			while not kept(k):
				k = skel.bones[k].parent
			for pair in data.weights[b]:
				own[int(pair[0])][k] = own[int(pair[0])].get(k, 0.0) + float(pair[1])
		skin_w = own
	var skin_of := func(v: int) -> Array: return top4(skin_w[v])
	var color_of := func(v: int, _n: Vector3) -> Color: return Color(1.0, smoothstep(0.6, 0.05, pos[v].y), 0.0)
	return build_surface(faces, pos, uvs, skin_of, color_of)

# ---------------------------------------------------------------- head: beard, short hair, beanie
# The look is player/reference/survivor.png: a short full beard, a dark ribbed beanie with a folded cuff,
# short dark hair showing below it. Beard and hair are shells (layers grown out of the skin, each cutting
# out round strand sections that thin toward the tip), so their edges are soft and they follow the skin.
# Positions below are relative to the nose tip: q.y up, q.z toward the back of the head, metres.

var gpos := PackedVector3Array()         # every base vertex in game space
var body_normal := PackedVector3Array()
var nose := Vector3.ZERO
var mouth_y := 0.0                       # relative to the nose tip
var beard := PackedFloat32Array()        # per vertex, 0 to 1
var hair := PackedFloat32Array()

func head_frame() -> void:
	gpos.resize(base.size())
	body_normal.resize(base.size())
	for i in range(base.size()):
		gpos[i] = to_game(base[i])
	nose = Vector3(0, 0, INF)
	for face in groups["body"]:
		var vs: PackedInt32Array = face[0]
		var n := (gpos[vs[1]] - gpos[vs[0]]).cross(gpos[vs[2]] - gpos[vs[0]])
		for v in vs:
			body_normal[v] += n
			if gpos[v].y > 1.45 and gpos[v].z < nose.z:
				nose = gpos[v]
	var sum := 0.0
	var count := 0
	for face in groups["joint-mouth"]:
		for v in face[0]:
			sum += gpos[v].y
			count += 1
	mouth_y = sum/count - nose.y
	sum = 0.0
	count = 0
	for g in ["joint-l-eye", "joint-r-eye"]:
		for face in groups[g]:
			for v in face[0]:
				sum += gpos[v].y
				count += 1
	eye_y = sum/count - nose.y
	beard.resize(base.size())
	hair.resize(base.size())
	brows.resize(base.size())
	for i in range(base.size()):
		body_normal[i] = body_normal[i].normalized()
		var q := gpos[i] - nose
		beard[i] = beard_mask(q)
		hair[i] = hair_mask(q)
		brows[i] = brow_mask(q)

var eye_y := 0.0                         # relative to the nose tip
var brows := PackedFloat32Array()

# Thick, slightly arched brows: full at the inner end, thinning toward the temple.
func brow_mask(q: Vector3) -> float:
	var s := absf(q.x)
	if q.z > 0.075 or s > 0.06 or s < 0.004:
		return 0.0
	var t := clampf((s - 0.01)/0.045, 0.0, 1.0)
	var centre := eye_y + 0.0165 + 0.005*sin(t*PI*0.8) - 0.003*t
	var half := 0.0042*(1.0 - 0.5*t)
	var m := smoothstep(half + 0.0025, half - 0.001, absf(q.y - centre))
	return m*smoothstep(0.007, 0.013, s)*smoothstep(0.058, 0.05, s)

func ear(q: Vector3) -> float:
	return smoothstep(0.068, 0.076, absf(q.x))*smoothstep(0.078, 0.062, q.y)*smoothstep(-0.04, -0.025, q.y) \
		*smoothstep(0.075, 0.09, q.z)*smoothstep(0.175, 0.16, q.z)

# The beanie's lower edge, relative to the nose tip: above the brows in front, over the ear tops at the
# sides, low over the back of the head.
func brim_y(q: Vector3) -> float:
	var c := -(q.z - 0.10)/maxf(Vector2(q.x, q.z - 0.10).length(), 0.001)   # 1 in front, -1 behind
	return 0.056 + 0.047*c - 0.029*c*c

func beard_mask(q: Vector3) -> float:
	if q.y > 0.07 or q.y < -0.17 or q.z > 0.15 or q.z < -0.01:
		return 0.0
	# Cheek line: just under the nose in front, rising to the sideburn in front of the ear.
	var top := -0.016 + smoothstep(0.03, 0.11, q.z)*0.06
	var m := smoothstep(top + 0.006, top - 0.006, q.y)
	# Neck line: under the chin in front, rising toward the angle of the jaw.
	var bottom := lerpf(-0.13, -0.035, smoothstep(0.07, 0.13, q.z))
	m *= smoothstep(bottom - 0.012, bottom + 0.012, q.y)
	m *= smoothstep(0.128, 0.108, q.z)   # stops in front of the ear
	var lip := (1.0 - smoothstep(0.02, 0.028, absf(q.x)))*(1.0 - smoothstep(0.005, 0.009, absf(q.y - mouth_y))) \
		*(1.0 - smoothstep(0.03, 0.045, q.z))
	return m*(1.0 - lip)*(1.0 - ear(q))

func hair_mask(q: Vector3) -> float:
	if q.z < 0.08 or q.y < -0.08:
		return 0.0
	var low := lerpf(0.0, -0.05, smoothstep(0.12, 0.19, q.z))   # sideburns, then the nape lower at the back
	var m := smoothstep(low - 0.008, low + 0.008, q.y)*smoothstep(0.085, 0.10, q.z)
	m *= smoothstep(brim_y(q) + 0.02, brim_y(q) + 0.005, q.y)       # only what shows below the beanie
	return m*(1.0 - ear(q))

# Strand cells per UV unit for strands `size` metres apart, from how many metres one UV unit covers there.
func strand_density(mask: PackedFloat32Array, size: float) -> float:
	var metres := 0.0
	var uv := 0.0
	for face in groups["body"]:
		var vs: PackedInt32Array = face[0]
		var ts: PackedInt32Array = face[1]
		if mask[vs[0]] < 0.5 or ts[0] < 0:
			continue
		metres += gpos[vs[0]].distance_to(gpos[vs[1]])
		uv += base_uv[ts[0]].distance_to(base_uv[ts[1]])
	return metres/maxf(uv, 1e-6)/size

# Strands lean toward `comb` as they grow: down for the beard and hair, out toward the temples for brows.
func shell_mesh(mask: PackedFloat32Array, length: float, layers: int, brow := false) -> ArrayMesh:
	var used := {}
	var faces := []
	for face in groups["body"]:
		var vs: PackedInt32Array = face[0]
		var any := false
		for v in vs:
			any = any or mask[v] > 0.02
		if any:
			faces.append(face)
			for v in vs:
				used[v] = true
	var ids: Array = used.keys()
	var n := ids.size()
	var remap := {}
	for k in range(n):
		remap[ids[k]] = k
	var pos := PackedVector3Array()
	pos.resize(n*layers)
	var all_faces := []
	for layer in range(layers):
		var h := (layer + 1.0)/layers
		for k in range(n):
			var v: int = ids[k]
			var nm := body_normal[v]
			var comb := Vector3(signf(gpos[v].x), 0.15, 0.0) if brow else Vector3.DOWN
			var down := comb - nm*nm.dot(comb)
			down = down.normalized() if down.length_squared() > 1e-6 else Vector3.ZERO
			var grow := length*(0.4 + 0.6*mask[v])*h
			pos[layer*n + k] = gpos[v] + nm*grow*0.42 + down*grow*(0.6 + 0.6*h)   # strands lie down toward their tips
		for face in faces:
			var vs := PackedInt32Array()
			for v in face[0]:
				vs.append(remap[v] + layer*n)
			all_faces.append([vs, face[1]])
	var skin_of := func(v: int) -> Array: return top4(weights[ids[v % n]])
	var color_of := func(v: int, _n: Vector3) -> Color: return Color(float(v/n + 1)/layers, mask[ids[v % n]], 0.0)
	return build_surface(all_faces, pos, base_uv, skin_of, color_of)

# A ribbed knit beanie fitted over the scalp: the scalp's distance from a point inside the head is sampled
# by direction, then rings are laid from the brim to the crown at that distance plus the knit's
# thickness, with a folded cuff along the bottom and a rolled lower edge.
func beanie_mesh() -> ArrayMesh:
	var c := nose + Vector3(0, 0.04, 0.10)
	const A := 90
	const E := 45
	var bins := PackedFloat32Array()
	bins.resize(A*E)
	for face in groups["body"]:
		for v in face[0]:
			var q := gpos[v] - nose
			if q.y < -0.05 or q.y < brim_y(q) - 0.03 or ear(q) > 0.05 or (absf(q.x) > 0.064 and q.y < 0.09 and q.z > 0.07):
				continue
			var d := gpos[v] - c
			var az := fposmod(atan2(d.x, -d.z), TAU)
			var el := asin(clampf(d.y/d.length(), -1.0, 1.0))
			var i := int(az/TAU*A) % A + clampi(int((el + PI/2)/PI*E), 0, E - 1)*A
			bins[i] = maxf(bins[i], d.length())
	# Fill bins with no vertex from their neighbours, then smooth: knit stretches over the skull in one
	# smooth curve, it does not follow every bump of the mesh.
	for pass_i in range(40):
		var empty := 0
		var next := bins.duplicate()
		for e in range(E):
			for a in range(A):
				if bins[a + e*A] > 0.0:
					continue
				var sum := 0.0
				var n := 0
				for o in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					var r := bins[(a + o[0] + A) % A + clampi(e + o[1], 0, E - 1)*A]
					if r > 0.0:
						sum += r
						n += 1
				if n > 0:
					next[a + e*A] = sum/n
				else:
					empty += 1
		bins = next
		if empty == 0:
			break
	for pass_i in range(5):
		var next := bins.duplicate()
		for e in range(E):
			for a in range(A):
				var sum := 0.0
				var peak := 0.0
				for de in range(-1, 2):
					for da in range(-1, 2):
						var r := bins[(a + da + A) % A + clampi(e + de, 0, E - 1)*A]
						sum += r
						peak = maxf(peak, r)
				next[a + e*A] = lerpf(sum/9.0, peak, 0.15)   # leaning to the larger keeps the skin covered
		bins = next
	var scalp := func(az: float, el: float) -> float:
		var fa := fposmod(az, TAU)/TAU*A - 0.5
		var fe := clampf((el + PI/2)/PI*E - 0.5, 0.0, E - 1.001)
		var a0 := int(floor(fa))
		var e0 := int(fe)
		var ta := fa - a0
		var te := fe - e0
		var at := func(a: int, e: int) -> float: return bins[(a + A*2) % A + clampi(e, 0, E - 1)*A]
		return lerpf(lerpf(at.call(a0, e0), at.call(a0 + 1, e0), ta), lerpf(at.call(a0, e0 + 1), at.call(a0 + 1, e0 + 1), ta), te)
	# Over the crown the knit spans the skull as one dome: blend toward a single radius near the top.
	var top_r := 0.0
	for a in range(A):
		top_r += bins[a + int((deg_to_rad(68.0) + PI/2)/PI*E)*A]
	top_r /= A
	var dome := func(az: float, el: float) -> float:
		return lerpf(scalp.call(az, el), top_r, smoothstep(deg_to_rad(55.0), deg_to_rad(88.0), el))
	const SEG := 96
	const STEPS := 160
	var off_at := func(s: float, total: float, az: float) -> float:
		var o := lerpf(0.003, 0.013, smoothstep(0.0, 0.0045, s))           # rolled lower edge
		o = lerpf(o, 0.0095, smoothstep(0.042, 0.048, s))                   # cuff fold
		return o + 0.006*smoothstep(0.55, 1.0, s/total)*(0.7 - 0.3*cos(az))  # a little slouch at the crown
	var ring_s := [0.0, 0.0015, 0.003, 0.0045, 0.008, 0.014, 0.022, 0.03, 0.038, 0.042, 0.045, 0.048, 0.052]
	var rows := 34
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var head_bone := PackedInt32Array([bones.find("head"), 0, 0, 0])
	var one := PackedFloat32Array([1, 0, 0, 0])
	var grid := []
	for j in range(SEG + 1):
		var az := TAU*j/SEG
		var dir_at := func(el: float) -> Vector3: return Vector3(sin(az)*cos(el), sin(el), -cos(az)*cos(el))
		# Brim elevation at this azimuth: where the scalp reaches brim_y.
		var el0 := 0.0
		for it in range(3):
			var p: Vector3 = c + dir_at.call(el0)*dome.call(az, el0)
			el0 += (brim_y(p - nose) + nose.y - p.y)/dome.call(az, el0)
		# The scalp line from the brim to the crown, with its length so far.
		var line := []
		var lens := [0.0]
		for k in range(STEPS + 1):
			var el := lerpf(el0, PI/2*0.985, float(k)/STEPS)
			line.append([c + dir_at.call(el)*dome.call(az, el), dir_at.call(el)])
			if k > 0:
				lens.append(lens[k - 1] + line[k][0].distance_to(line[k - 1][0]))
		var total: float = lens[STEPS]
		var column := []
		var targets := ring_s.duplicate()
		for r in range(1, rows + 1):
			targets.append(0.052 + (total - 0.052)*float(r)/rows)
		var k := 0
		for s in targets:
			while k < STEPS - 1 and lens[k + 1] < s:
				k += 1
			var f := clampf((s - lens[k])/maxf(lens[k + 1] - lens[k], 1e-6), 0.0, 1.0)
			var p: Vector3 = line[k][0].lerp(line[k + 1][0], f)
			var d: Vector3 = line[k][1].lerp(line[k + 1][1], f).normalized()
			column.append([p + d*off_at.call(s, total, az), s, exp(-pow((s - 0.046)/0.003, 2.0))])
		grid.append(column)
	var rings: int = grid[0].size()
	var crown := Vector3.ZERO
	for j in range(SEG):
		crown += grid[j][rings - 1][0]
	crown /= SEG
	# Normals from the grid's neighbours.
	var normal_at := func(j: int, r: int) -> Vector3:
		var jl := (j - 1 + SEG) % SEG
		var jr := (j + 1) % SEG
		var up: Vector3 = (grid[j][mini(r + 1, rings - 1)][0] - grid[j][maxi(r - 1, 0)][0])
		var across: Vector3 = (grid[jr][r][0] - grid[jl][r][0])
		return up.cross(across).normalized()   # outward
	var count := 0
	for j in range(SEG + 1):
		for r in range(rings):
			var cell: Array = grid[j][r]
			st.set_normal(normal_at.call(j % SEG, r))
			st.set_uv(Vector2(float(j)/SEG, cell[1]))
			st.set_color(Color(cell[2], cell[1], 0.0))
			st.set_bones(head_bone)
			st.set_weights(one)
			st.add_vertex(cell[0])
			count += 1
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(0.5, grid[0][rings - 1][1] + 0.01))
	st.set_color(Color(0, 1, 0))
	st.set_bones(head_bone)
	st.set_weights(one)
	st.add_vertex(crown)
	for j in range(SEG):
		for r in range(rings - 1):
			var a := j*rings + r
			var b := (j + 1)*rings + r
			for i in [a, b, a + 1, b, b + 1, a + 1]:   # clockwise seen from outside, Godot's front face
				st.add_index(i)
		for i in [j*rings + rings - 1, (j + 1)*rings + rings - 1, count]:
			st.add_index(i)
	st.generate_tangents()
	return st.commit()

func add_mesh(skeleton: Skeleton3D, skin: Skin, mesh_name: String, mesh: ArrayMesh, material: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = mesh
	mi.skin = skin
	mi.material_override = material
	skeleton.add_child(mi)
	mi.owner = skeleton.owner
	mi.skeleton = NodePath("..")

# ---------------------------------------------------------------- materials

func texture(path: String, normal_map := false, max_size := 2048) -> Texture2D:
	var img := Image.load_from_file(path)
	assert(img != null, "missing texture " + path)
	return texture_of(img, normal_map, max_size)

func texture_of(img: Image, normal_map := false, max_size := 2048) -> Texture2D:
	if img.get_width() > max_size:
		img.resize(max_size, max_size, Image.INTERPOLATE_LANCZOS)
	if img.detect_alpha() == Image.ALPHA_NONE:
		img.convert(Image.FORMAT_RGB8)
	else:
		img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	var t := PortableCompressedTexture2D.new()
	t.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_S3TC, normal_map)
	return t

func skin_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://player/skin.gdshader")
	var path := src.path_join("sys").path_join(SKIN_TEXTURE)
	m.set_shader_parameter("albedo_tex", texture(path))
	# Fine relief (pores, wrinkles, knuckle creases) from the photo's own light and dark: MakeHuman's skins
	# have no normal map. Low-frequency colour (lips, cheeks) barely tilts it; fine detail does.
	var bump := Image.load_from_file(path)
	bump.resize(2048, 2048, Image.INTERPOLATE_LANCZOS)
	bump.convert(Image.FORMAT_RGB8)
	bump.bump_map_to_normal_map(6.0)
	m.set_shader_parameter("normal_tex", texture_of(bump, true))
	hand_uniforms(m)
	return m


# How much of a vertex belongs to the hand (fingers, palm, wrist), for the hand detail.
func hand_of(d: Dictionary) -> float:
	var hand := 0.0
	for b in d:
		var name: String = b
		if name.begins_with("finger") or name.begins_with("metacarpal") or name.begins_with("wrist"):
			hand += d[b]
	return clampf(hand*1.4, 0.0, 1.0)

# Where the hand detail in skin.gdshader goes, in rest positions (the mesh's CUSTOM0 is the same space,
# so the detail rides along with the skinned hand):
#   joints/axes: every finger joint and the finger's direction there; joints.w = side*2 + 1 for the big
#     knuckles (where the fingers meet the hand), side*2 for the others (side 0 left, 1 right)
#   tendon_a/b: the tendons on the back of the hand, from near the wrist to each big knuckle; .w = side
#   dorsal: the direction the back of each hand faces
func hand_uniforms(m: ShaderMaterial) -> void:
	var joints := PackedVector4Array()
	var axes := PackedVector4Array()
	var tendon_a := PackedVector4Array()
	var tendon_b := PackedVector4Array()
	var dorsal := PackedVector4Array()
	for side in ["L", "R"]:
		var s := 0.0 if side == "L" else 1.0
		var index: Vector3 = heads["finger2-1." + side]
		var pinky: Vector3 = heads["finger5-1." + side]
		var along: Vector3 = heads["finger3-2." + side] - heads["finger3-1." + side]
		var back := along.cross(pinky - index).normalized()
		if back.dot(tails["finger1-3." + side] - (index + pinky)*0.5) > 0.0:   # the thumb sits on the palm side
			back = -back
		dorsal.append(Vector4(back.x, back.y, back.z, s))
		var wrist: Vector3 = heads["wrist." + side]
		for f in range(1, 6):
			for j in range(1, 4):
				if f == 1 and j == 1:
					continue   # the thumb's root is inside the palm
				var b := "finger%d-%d.%s" % [f, j, side]
				var p: Vector3 = heads[b]
				var ax: Vector3 = (tails[b] - p).normalized()
				if j > 1:
					ax = (ax + (p - heads["finger%d-%d.%s" % [f, j - 1, side]]).normalized()).normalized()
				var big := (f > 1 and j == 1) or (f == 1 and j == 2)
				joints.append(Vector4(p.x, p.y, p.z, s*2.0 + (1.0 if big else 0.0)))
				axes.append(Vector4(ax.x, ax.y, ax.z, 0.0))
				if big:
					var a := wrist.lerp(p, 0.12)
					tendon_a.append(Vector4(a.x, a.y, a.z, s))
					tendon_b.append(Vector4(p.x, p.y, p.z, s))
	m.set_shader_parameter("joints", joints)
	m.set_shader_parameter("axes", axes)
	m.set_shader_parameter("tendon_a", tendon_a)
	m.set_shader_parameter("tendon_b", tendon_b)
	m.set_shader_parameter("dorsal", dorsal)
	print("hand detail: %d joints, %d tendons" % [joints.size(), tendon_a.size()])
func part_material(item: Array) -> Material:
	var folder := src.path_join("sys").path_join(item[1])
	match item[0]:
		"cloth":
			var m := ShaderMaterial.new()
			m.shader = load("res://player/cloth.gdshader")
			m.set_shader_parameter("albedo_tex", texture(folder.path_join(item[2])))
			if item[3] != "" and FileAccess.file_exists(folder.path_join(item[3])):
				m.set_shader_parameter("normal_tex", texture(folder.path_join(item[3]), true))
				m.set_shader_parameter("normal_strength", 0.8)
			if item[4] != "" and FileAccess.file_exists(folder.path_join(item[4])):
				m.set_shader_parameter("ao_tex", texture(folder.path_join(item[4])))
				m.set_shader_parameter("ao_strength", 0.8)
			return m
		"hair":
			var m := ShaderMaterial.new()
			m.shader = load("res://player/hair.gdshader")
			m.set_shader_parameter("albedo_tex", texture(folder.path_join(item[2]), false, 1024))
			return m
		"eyes":
			var m := StandardMaterial3D.new()
			m.albedo_texture = texture(src.path_join("sys").path_join(EYE_TEXTURE), false, 512)
			m.roughness = 0.2
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR  # the cornea shell is the clear part of the texture
			return m
	return StandardMaterial3D.new()

# ---------------------------------------------------------------- facts for the animation code

func tails_local() -> Dictionary:
	var out := {}
	for b in bones:
		out[b] = tails[b]
	return out

func eye_height() -> float:
	return heads["head"].y + 0.1
