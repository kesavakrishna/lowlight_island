extends RefCounted
# Builds one skinned creature in code: a skeleton whose bones keep world-aligned rest poses, and a
# single mesh made of lofted tubes and shaped ellipsoids. Each vertex is weighted to the two nearest
# of a short list of candidate bones (envelope skinning), so joints bend smoothly.
#
# Usage: declare every bone with bone(), call finish_bones(), add parts with loft()/blob(),
# then build_scene(). Creatures face -Z, +X is their right, Y is up, units are metres.

const FLIP := true  # Godot front faces wind clockwise; parts are built counter-clockwise from outside.

var names := PackedStringArray()
var parents := PackedInt32Array()
var heads := PackedVector3Array()
var tails := PackedVector3Array()
var tail_set: Array[bool] = []

var verts := PackedVector3Array()
var colors := PackedColorArray()
var bone_ids := PackedInt32Array()
var bone_weights := PackedFloat32Array()
var tris := PackedInt32Array()

func bone(bone_name: String, parent_name: String, head: Vector3, tail = null) -> int:
	var parent := -1
	if parent_name != "":
		parent = names.find(parent_name)
		assert(parent >= 0, "unknown parent bone " + parent_name)
	assert(names.find(bone_name) < 0, "duplicate bone " + bone_name)
	names.append(bone_name)
	parents.append(parent)
	heads.append(head)
	tails.append(tail if tail != null else head)
	tail_set.append(tail != null)
	return names.size() - 1

func id(bone_name: String) -> int:
	var i := names.find(bone_name)
	assert(i >= 0, "unknown bone " + bone_name)
	return i

func ids(list: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for n in list:
		out.append(id(n))
	return out

# A bone without an explicit tail points at its first child, or continues its parent's direction.
func finish_bones() -> void:
	for i in range(names.size()):
		if tail_set[i]:
			continue
		var child := parents.find(i)
		if child >= 0:
			tails[i] = heads[child]
		elif parents[i] >= 0:
			tails[i] = heads[i] + (heads[i] - heads[parents[i]]).normalized() * 0.08
		else:
			tails[i] = heads[i] + Vector3.UP * 0.1

func _segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _vertex(p: Vector3, color: Color, cand: PackedInt32Array) -> int:
	var best := [-1, 0.0]
	var second := [-1, 0.0]
	for b in cand:
		var w := 1.0 / pow(_segment_distance(p, heads[b], tails[b]) + 0.012, 6.0)
		if w > best[1]:
			second = best
			best = [b, w]
		elif w > second[1]:
			second = [b, w]
	var total: float = best[1] + second[1]
	verts.append(p)
	colors.append(color)
	bone_ids.append_array([best[0], maxi(second[0], best[0]), 0, 0])
	if second[0] < 0:
		bone_weights.append_array([1.0, 0.0, 0.0, 0.0])
	else:
		bone_weights.append_array([best[1] / total, second[1] / total, 0.0, 0.0])
	return verts.size() - 1

# Triangle stored so its geometric normal points away from `inside`.
func _tri(a: int, b: int, c: int, inside: Vector3) -> void:
	var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	var centroid := (verts[a] + verts[b] + verts[c]) / 3.0
	if n.dot(centroid - inside) < 0.0:
		tris.append_array([a, c, b])
	else:
		tris.append_array([a, b, c])

static func _catmull(p0, p1, p2, p3, t: float):
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

static func _size(v) -> Vector2:
	return v if v is Vector2 else Vector2(float(v), float(v))

# A tube along `path` with elliptical cross sections. `sizes` are half widths: x across the side axis,
# y along the depth axis (forward for vertical parts, up for horizontal ones). `color` is a Color or
# Callable(s) -> Color. `fx` is Callable(s, angle, centre) -> [radius scale, Color or null]; in it,
# sin(angle) > 0 faces the depth axis (the front of a vertical part).
func loft(path: Array, sizes: Array, color, cand_names: Array, seg := 12, cap_a := true, cap_b := true, fx := Callable(), steps := 4, cap_len := 1.0) -> void:
	var cand := ids(cand_names)
	var pts: Array[Vector3] = []
	var szs: Array[Vector2] = []
	var last := path.size() - 1
	for i in range(last):
		var p0: Vector3 = path[maxi(i - 1, 0)]
		var p1: Vector3 = path[i]
		var p2: Vector3 = path[i + 1]
		var p3: Vector3 = path[mini(i + 2, last)]
		var s0 := _size(sizes[maxi(i - 1, 0)])
		var s1 := _size(sizes[i])
		var s2 := _size(sizes[i + 1])
		var s3 := _size(sizes[mini(i + 2, last)])
		for k in range(steps):
			var t := float(k) / steps
			pts.append(_catmull(p0, p1, p2, p3, t))
			var sz: Vector2 = _catmull(s0, s1, s2, s3, t)
			szs.append(Vector2(maxf(sz.x, 0.0006), maxf(sz.y, 0.0006)))
	pts.append(path[last])
	szs.append(_size(sizes[last]))
	var n := pts.size()
	var tangents: Array[Vector3] = []
	for i in range(n):
		tangents.append((pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized())
	var t0 := tangents[0]
	var ref := Vector3.FORWARD if absf(t0.dot(Vector3.FORWARD)) < 0.9 else Vector3.UP
	var side := t0.cross(ref).normalized()
	# Rings: [centre, side axis, depth axis, size, s along the tube]
	var rings := []
	for i in range(n):
		var t := tangents[i]
		if i > 0:
			var prev := tangents[i - 1]
			var axis := prev.cross(t)
			if axis.length() > 1e-6:
				side = side.rotated(axis.normalized(), prev.angle_to(t))
			side = (side - t * side.dot(t)).normalized()
		rings.append([pts[i], side, side.cross(t), szs[i], float(i) / float(n - 1)])
	var levels := [0.45, 0.75, 0.92, 1.0]
	if cap_a:
		var r0: Array = rings[0]
		var r0_size: Vector2 = r0[3]
		var radius := (r0_size.x + r0_size.y) * 0.5
		for f in levels:
			var shrink := sqrt(maxf(1.0 - f * f, 0.0))
			rings.push_front([r0[0] - tangents[0] * radius * f * cap_len, r0[1], r0[2], r0[3] * maxf(shrink, 0.0005), 0.0])
	if cap_b:
		var r1: Array = rings.back()
		var r1_size: Vector2 = r1[3]
		var radius := (r1_size.x + r1_size.y) * 0.5
		for f in levels:
			var shrink := sqrt(maxf(1.0 - f * f, 0.0))
			rings.append([r1[0] + tangents[n - 1] * radius * f * cap_len, r1[1], r1[2], r1[3] * maxf(shrink, 0.0005), 1.0])
	var grid := []
	for ring in rings:
		var row := PackedInt32Array()
		var s: float = ring[4]
		var base: Color = color.call(s) if color is Callable else color
		for k in range(seg):
			var a := TAU * k / seg
			var scale := 1.0
			var col := base
			if fx.is_valid():
				var res: Array = fx.call(s, a, ring[0])
				scale = res[0]
				if res[1] != null:
					col = res[1]
			var sz: Vector2 = ring[3]
			var p: Vector3 = ring[0] + (ring[1] * cos(a) * sz.x + ring[2] * sin(a) * sz.y) * scale
			row.append(_vertex(p, col, cand))
		grid.append(row)
	for i in range(grid.size() - 1):
		var centre: Vector3 = (rings[i][0] + rings[i + 1][0]) * 0.5
		for k in range(seg):
			var k2 := (k + 1) % seg
			_tri(grid[i][k], grid[i + 1][k], grid[i + 1][k2], centre)
			_tri(grid[i][k], grid[i + 1][k2], grid[i][k2], centre)

# An ellipsoid in `basis` around `centre`. `fx` is Callable(u: unit direction) ->
# [radius scale, Color or null, optional Vector3 per-axis scale].
func blob(centre: Vector3, radii: Vector3, color: Color, cand_names: Array, basis := Basis(), seg := 16, rings := 12, fx := Callable()) -> void:
	var cand := ids(cand_names)
	var grid := []
	for r in range(rings + 1):
		var th := PI * r / rings
		var row := PackedInt32Array()
		for k in range(seg):
			var ph := TAU * k / seg
			var u := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var scale := 1.0
			var axis_scale := Vector3.ONE
			var col := color
			if fx.is_valid():
				var res: Array = fx.call(u)
				scale = res[0]
				if res[1] != null:
					col = res[1]
				if res.size() > 2:
					axis_scale = res[2]
			row.append(_vertex(centre + basis * (u * scale * radii * axis_scale), col, cand))
		grid.append(row)
	for r in range(rings):
		for k in range(seg):
			var k2 := (k + 1) % seg
			_tri(grid[r][k], grid[r + 1][k], grid[r + 1][k2], centre)
			_tri(grid[r][k], grid[r + 1][k2], grid[r][k2], centre)

# A tapering spike from `base` along a path; base buried in the body, sharp tip.
func spike(path: Array, base_radius: float, color, cand_names: Array, seg := 7, steps := 3) -> void:
	var sizes := []
	for i in range(path.size()):
		var f := float(i) / (path.size() - 1)
		sizes.append(maxf(base_radius * pow(1.0 - f, 0.85), 0.0008))
	loft(path, sizes, color, cand_names, seg, false, false, Callable(), steps)

func build_mesh() -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in range(normals.size()):
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 1e-14 else Vector3.UP
	var index := PackedInt32Array()
	index.resize(tris.size())
	for i in range(0, tris.size(), 3):
		index[i] = tris[i]
		index[i + 1] = tris[i + 2] if FLIP else tris[i + 1]
		index[i + 2] = tris[i + 1] if FLIP else tris[i + 2]
	var rest := PackedFloat32Array()
	rest.resize(verts.size() * 3)
	for i in range(verts.size()):
		rest[i * 3] = verts[i].x
		rest[i * 3 + 1] = verts[i].y
		rest[i * 3 + 2] = verts[i].z
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	arrays[Mesh.ARRAY_BONES] = bone_ids
	arrays[Mesh.ARRAY_WEIGHTS] = bone_weights
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh

# Root Node3D > Skeleton3D "Skeleton" > MeshInstance3D "Body", ready to pack into a scene.
func build_scene(scene_name: String, material: ShaderMaterial) -> Node3D:
	var root := Node3D.new()
	root.name = scene_name
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton"
	root.add_child(skeleton)
	skeleton.owner = root
	for i in range(names.size()):
		skeleton.add_bone(names[i])
	var skin := Skin.new()
	for i in range(names.size()):
		var local := heads[i] - (heads[parents[i]] if parents[i] >= 0 else Vector3.ZERO)
		if parents[i] >= 0:
			skeleton.set_bone_parent(i, parents[i])
		skeleton.set_bone_rest(i, Transform3D(Basis(), local))
		skin.add_bind(i, Transform3D(Basis(), heads[i]).affine_inverse())
	skeleton.reset_bone_poses()
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = build_mesh()
	body.skin = skin
	body.material_override = material
	body.extra_cull_margin = 1.5
	skeleton.add_child(body)
	body.owner = root
	body.skeleton = NodePath("..")
	root.set_meta("vertex_count", verts.size())
	root.set_meta("triangle_count", tris.size() / 3)
	return root
