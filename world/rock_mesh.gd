extends RefCounted
# Code-built, sculpted rock meshes (v8): boulders and blocks chipped by cutting planes, pebble clusters,
# and limestone towers with beds, flutes and ledges. All use world/limestone.gdshader, which reads
# vertex COLOR.r as crevice shading (1 = open) and COLOR.g as height above the rock's foot (1 = clear).

# A subdivided icosahedron: unit directions and triangle indices.
static func icosphere(levels: int) -> Array:
	var t := (1.0+sqrt(5.0))*0.5
	var points: Array[Vector3] = []
	for v in [Vector3(-1,t,0),Vector3(1,t,0),Vector3(-1,-t,0),Vector3(1,-t,0),Vector3(0,-1,t),Vector3(0,1,t),Vector3(0,-1,-t),Vector3(0,1,-t),Vector3(t,0,-1),Vector3(t,0,1),Vector3(-t,0,-1),Vector3(-t,0,1)]:
		points.append(v.normalized())
	var faces := PackedInt32Array([0,11,5,0,5,1,0,1,7,0,7,10,0,10,11,1,5,9,5,11,4,11,10,2,10,7,6,7,1,8,3,9,4,3,4,2,3,2,6,3,6,8,3,8,9,4,9,5,2,4,11,6,2,10,8,6,7,9,8,1])
	for level in range(levels):
		var middle := {}
		var next := PackedInt32Array()
		for i in range(0, faces.size(), 3):
			var m := [0, 0, 0]
			for k in range(3):
				var a := faces[i+k]
				var b := faces[i+(k+1)%3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not middle.has(key):
					middle[key] = points.size()
					points.append((points[a]+points[b]).normalized())
				m[k] = middle[key]
			next.append_array(PackedInt32Array([faces[i],m[0],m[2], faces[i+1],m[1],m[0], faces[i+2],m[2],m[1], m[0],m[1],m[2]]))
		faces = next
	return [points, faces]

# Appends triangles with normals that stay crisp across edges sharper than `crease` degrees and smooth
# across flatter ones: chipped facets with soft faces, the hand-modelled look.
static func emit(st: SurfaceTool, points: PackedVector3Array, colors: PackedColorArray, faces: PackedInt32Array, centre: Vector3, crease := 32.0) -> void:
	var normals: Array[Vector3] = []
	var order: Array = []
	var around: Array = []
	around.resize(points.size())
	for i in range(points.size()):
		around[i] = []
	for i in range(0, faces.size(), 3):
		var ids := [faces[i], faces[i+1], faces[i+2]]
		var a := points[ids[0]]
		var n := (points[ids[1]]-a).cross(points[ids[2]]-a)
		# Godot's front faces are clockwise: wind so this cross product points inward.
		if n.dot((a+points[ids[1]]+points[ids[2]])/3.0-centre) > 0.0:
			ids = [ids[0], ids[2], ids[1]]
		else:
			n = -n
		order.append(ids)
		for id in ids:
			around[id].append(normals.size())
		normals.append(n)  # length = twice the area: bigger faces weigh more
	var limit := cos(deg_to_rad(crease))
	for f in range(order.size()):
		var own := normals[f].normalized()
		for id in order[f]:
			var sum := Vector3.ZERO
			for other in around[id]:
				if normals[other].normalized().dot(own) >= limit:
					sum += normals[other]
			st.set_normal(sum.normalized() if sum.length_squared() > 1e-12 else own)
			st.set_color(colors[id])
			st.add_vertex(points[id])

# One chipped stone: a lumpy ball cut by random planes (flat fractured faces), pinched along a few beds.
static func chip(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, size: Vector3, levels: int, cuts: int, beds: float, foot_y: float) -> void:
	var base := icosphere(levels)
	var directions: Array[Vector3] = base[0]
	var faces: PackedInt32Array = base[1]
	var planes: Array[Vector4] = []
	for i in range(cuts):
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.55, 1), rng.randf_range(-1, 1)).normalized()
		planes.append(Vector4(n.x, n.y, n.z, rng.randf_range(0.62, 0.9)))
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.0
	var turn := Basis(Vector3.RIGHT, rng.randf_range(-0.22, 0.22))*Basis(Vector3.BACK, rng.randf_range(-0.22, 0.22))
	var bed_phase := rng.randf()*10.0
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for d in directions:
		var r := 1.0+noise.get_noise_3dv(d*1.2)*0.34
		var cut := 0.0
		for plane in planes:
			var along := d.dot(Vector3(plane.x, plane.y, plane.z))
			if along > 0.05 and plane.w/along < r:
				r = plane.w/along
				cut = 1.0
		r *= 1.0+noise.get_noise_3dv(d*4.3)*(0.035 if cut > 0.0 else 0.09)
		var p := d*r
		var shade := 1.0
		if beds > 0.0:
			var layer := (turn*p).y*beds+bed_phase+noise.get_noise_3dv(d*1.7)*0.5
			var groove := 1.0-smoothstep(0.0, 0.2, absf(fposmod(layer, 1.0)-0.5))
			var step := 1.0+(fposmod(floorf(layer)*0.618, 1.0)-0.5)*0.12  # each bed stands out a little more or less
			p.x *= step-groove*0.09
			p.z *= step-groove*0.09
			shade -= groove*0.45
		p.y = maxf(p.y, -0.72)
		p = at+p*size
		points.append(p)
		colors.append(Color(clampf(shade-maxf(-d.y, 0.0)*0.3, 0.0, 1.0), clampf((p.y-foot_y)/0.55, 0.0, 1.0), 0.0, 1.0))
	emit(st, points, colors, faces, at)

# kind 0 = rounded boulder, 1 = fractured block, 2 = bedded slab. About 1 m radius, sitting on y = -0.6,
# with a couple of broken-off chunks leaning against its foot.
static func boulder(seed_value: int, kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size: Vector3 = [Vector3(1.0, 0.82, 0.95), Vector3(0.95, 0.9, 0.82), Vector3(1.12, 0.58, 0.9)][kind]
	chip(st, rng, Vector3.ZERO, size, 3, [11, 17, 13][kind], [0.0, 1.8, 3.2][kind], -0.6)
	var turn := rng.randf()*TAU
	for i in range(2+kind%2):
		var a := turn+i*2.3+rng.randf_range(-0.4, 0.4)
		var small := rng.randf_range(0.24, 0.42)
		var at := Vector3(cos(a)*size.x*0.92, -0.6+small*0.4, sin(a)*size.z*0.92)
		chip(st, rng, at, Vector3(small*1.2, small*0.85, small), 2, 9, 0.0, -0.6)
	return st.commit()

# A handful of small worn stones, drawn where the game wants cobbles and pebbles.
static func pebbles(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(7):
		var a := rng.randf()*TAU
		var reach := 0.0 if i == 0 else rng.randf_range(0.6, 1.7)
		var s := 0.62 if i == 0 else rng.randf_range(0.18, 0.42)
		chip(st, rng, Vector3(cos(a)*reach, s*0.1, sin(a)*reach), Vector3(s*rng.randf_range(0.9, 1.35), s*0.85, s), 1, 5, 0.0, -2.0)
	return st.commit()

# A limestone tower or sea stack, built at full size (metres) from y = 0 to `height`: uneven plan,
# vertical flutes, stepped beds with ledges and small overhangs, and a rounded broken crown.
# Returns {mesh, hulls: [PackedVector3Array] for stacked convex collision, ledges: [Vector3] for plants}.
static func tower(seed_value: int, height: float, radius: float, lean: Vector2) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.0
	var sides := 56
	var levels: Array[float] = [-2.0]
	var steps: Array[float] = []
	var y := -2.0
	while y < height:
		var thick := rng.randf_range(1.2, 4.2)
		var step := rng.randf_range(0.9, 1.08)
		var next := minf(y+thick, height)
		# Two rings per bed: its foot and its top, so every bed has a near-vertical face and a ledge.
		levels.append_array([y+0.12, next] if levels.size() > 1 else [next])
		steps.append_array([step, step*rng.randf_range(0.97, 1.0)] if steps.size() > 0 else [step, step])
		y = next
	while steps.size() < levels.size():
		steps.append(steps.back())
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var faces := PackedInt32Array()
	var ledges: Array[Vector3] = []
	var rings := levels.size()
	var crown := 5
	for k in range(rings+crown):
		var cap := maxf(k-rings+1, 0)/float(crown)
		var h: float = height if k >= rings else levels[k]
		var t := clampf(h/height, 0.0, 1.0)
		var taper := lerpf(1.12, 0.72, pow(t, 0.8))+0.14*smoothstep(0.55, 0.78, t)*(1.0-smoothstep(0.86, 1.0, t))  # a swelling shoulder
		taper += 0.3*(1.0-smoothstep(0.0, 0.14, t))  # spreading foot
		var step: float = steps[mini(k, steps.size()-1)]
		var centre := Vector3(lean.x*t*t, 0.0, lean.y*t*t)
		for j in range(sides):
			var a := TAU*j/sides
			var dir := Vector3(cos(a), 0.0, sin(a))
			var plan := noise.get_noise_3d(dir.x*1.1, h*0.012, dir.z*1.1)*0.5+noise.get_noise_3d(dir.x*2.6, h*0.05+7.0, dir.z*2.6)*0.2
			var flute := absf(noise.get_noise_3d(dir.x*5.5, h*0.018, dir.z*5.5))  # sharp vertical gullies
			var gully := 1.0-smoothstep(0.0, 0.16, flute)
			var block := noise.get_noise_3d(dir.x*8.0, h*0.35, dir.z*8.0)*0.09
			var r := radius*taper*step*(1.0+plan-gully*0.13+block)*(1.0-pow(cap, 1.6)*0.96)
			var rise := cap*radius*0.42*(1.0+noise.get_noise_2d(dir.x*3.0, dir.z*3.0+cap*4.0)*0.9)
			var p: Vector3 = centre+dir*r+Vector3.UP*(h+rise)
			if k < rings:
				p.y += noise.get_noise_3d(dir.x*2.0, h*0.09, dir.z*2.0)*0.7
			points.append(p)
			var shade := 1.0-gully*0.4-(0.3 if k < rings-1 and k%2 == 0 else 0.0)
			colors.append(Color(clampf(shade, 0.0, 1.0), clampf(p.y/3.0, 0.0, 1.0), 0.0, 1.0))
			if k > 4 and k < rings-2 and k%2 == 0 and j%7 == 3 and step > 1.02 and rng.randf() < 0.35:
				ledges.append(p-dir*radius*0.06)
			elif k == rings+1 and j%5 == 0:
				ledges.append(p-Vector3.UP*0.4)
	var total := rings+crown
	for k in range(total-1):
		for j in range(sides):
			var a := k*sides+j
			var b := k*sides+(j+1)%sides
			faces.append_array(PackedInt32Array([a, b, b+sides, a, b+sides, a+sides]))
	# The peak closes the top ring.
	var peak := Vector3(lean.x, 0.0, lean.y)
	var top := 0.0
	for j in range(sides):
		top = maxf(top, points[(total-1)*sides+j].y)
	points.append(peak+Vector3.UP*(top+radius*0.03))
	colors.append(Color(1, 1, 0, 1))
	ledges.append(points[points.size()-1]-Vector3.UP*0.5)
	for j in range(sides):
		faces.append_array(PackedInt32Array([(total-1)*sides+j, (total-1)*sides+(j+1)%sides, points.size()-1]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	emit_walls(st, points, colors, faces)
	var hulls: Array[PackedVector3Array] = []
	var hull := PackedVector3Array()
	var from := 0.0
	for k in range(total):
		for j in range(0, sides, 2):
			hull.append(points[k*sides+j])
		if points[k*sides].y-from > 9.0 or k == total-1:
			if k == total-1:
				hull.append(points[points.size()-1])
			hulls.append(hull)
			from = points[k*sides].y
			hull = PackedVector3Array()
			for j in range(0, sides, 2):
				hull.append(points[k*sides+j])
	return {"mesh": st.commit(), "hulls": hulls, "ledges": ledges}

# emit() for a tall column: every face is already wound the same way round (outward is the reverse of
# the index order's cross product), which holds for ledges and overhangs where "away from the centre" fails.
static func emit_walls(st: SurfaceTool, points: PackedVector3Array, colors: PackedColorArray, faces: PackedInt32Array) -> void:
	var normals: Array[Vector3] = []
	var order: Array = []
	var around: Array = []
	around.resize(points.size())
	for i in range(points.size()):
		around[i] = []
	for i in range(0, faces.size(), 3):
		var ids := [faces[i], faces[i+1], faces[i+2]]
		var a := points[ids[0]]
		var n := -(points[ids[1]]-a).cross(points[ids[2]]-a)
		if n.length_squared() < 1e-10:
			continue
		for id in ids:
			around[id].append(normals.size())
		order.append(ids)
		normals.append(n)
	var limit := cos(deg_to_rad(34.0))
	for f in range(order.size()):
		var own := normals[f].normalized()
		for id in order[f]:
			var sum := Vector3.ZERO
			for other in around[id]:
				if normals[other].normalized().dot(own) >= limit:
					sum += normals[other]
			st.set_normal(sum.normalized() if sum.length_squared() > 1e-12 else own)
			st.set_color(colors[id])
			st.add_vertex(points[id])
