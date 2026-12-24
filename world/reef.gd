extends RefCounted
# The showcase lagoon's living reef (water update): coral built in code, scattered where the water
# system's reef mask says there are coral heads and a reef crest; sea grass meadows on the sand flats;
# palms on the sand cay. Some fans and sponges glow at night. Phase 5 adds more kinds and sea life.

var g     # island.gd
var w     # world/water.gd
var rng := RandomNumberGenerator.new()
const PALETTE := [Color(0.95, 0.42, 0.6), Color(0.98, 0.56, 0.24), Color(0.6, 0.36, 0.86), Color(0.24, 0.78, 0.72),
	Color(0.96, 0.86, 0.34), Color(0.86, 0.26, 0.24), Color(0.34, 0.54, 0.96), Color(0.92, 0.9, 0.82)]

func setup(game, water) -> void:
	g = game
	w = water
	rng.seed = int(g.world_seed)*2731+3

# ---- shapes -------------------------------------------------------------------------------------

func tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, ca: Color, cb: Color, sides := 6) -> void:
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.y) > 0.9 else Vector3.UP).normalized()
	var other := axis.cross(side)
	for i in range(sides):
		var t0 := TAU*i/sides
		var t1 := TAU*(i+1)/sides
		var d0 := side*cos(t0)+other*sin(t0)
		var d1 := side*cos(t1)+other*sin(t1)
		var quad := [[a+d0*ra, ca, d0], [b+d0*rb, cb, d0], [b+d1*rb, cb, d1], [a+d0*ra, ca, d0], [b+d1*rb, cb, d1], [a+d1*ra, ca, d1]]
		for v in quad:
			st.set_color(v[1])
			st.set_normal(v[2])
			st.add_vertex(v[0])

func branch(st: SurfaceTool, from: Vector3, dir: Vector3, length: float, radius: float, depth: int) -> void:
	var to := from+dir*length
	var shade := Color(0.55+0.1*depth, 0.55+0.1*depth, 0.55+0.1*depth)
	tube(st, from, to, radius, radius*0.72, shade, shade.lightened(0.18))
	if depth >= 3:
		return
	for k in range(2 if depth > 0 else 3):
		var turn := Basis(Vector3.UP, rng.randf()*TAU)*Basis(Vector3.RIGHT, rng.randf_range(0.35, 0.75))
		branch(st, to, (turn*dir).normalized().lerp(Vector3.UP, 0.35).normalized(), length*0.72, radius*0.7, depth+1)

func branching_coral() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	branch(st, Vector3.ZERO, Vector3.UP, 0.32, 0.07, 0)
	return st.commit()

func brain_coral() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 10
	var segs := 18
	var pts := []
	for r in range(rings+1):
		var row := []
		var phi := PI*0.5*r/rings
		for s in range(segs+1):
			var theta := TAU*s/segs
			var groove := 1.0+0.07*sin(theta*9.0+sin(phi*7.0)*3.0)
			row.append(Vector3(cos(theta)*cos(phi)*groove, sin(phi)*0.7*groove, sin(theta)*cos(phi)*groove)*0.5)
		pts.append(row)
	for r in range(rings):
		for s in range(segs):
			var quad := [pts[r][s], pts[r+1][s], pts[r+1][s+1], pts[r][s], pts[r+1][s+1], pts[r][s+1]]
			for v in quad:
				var shade := 0.7+0.3*clampf(v.y*2.0, 0.0, 1.0)
				st.set_color(Color(shade, shade, shade))
				st.set_normal(Vector3(v.x, v.y*1.4, v.z).normalized())
				st.add_vertex(v)
	return st.commit()

func table_coral() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	tube(st, Vector3.ZERO, Vector3.UP*0.35, 0.07, 0.05, Color(0.6, 0.6, 0.6), Color(0.75, 0.75, 0.75))
	var segs := 20
	for s in range(segs):
		var a := TAU*s/segs
		var b := TAU*(s+1)/segs
		var ra := 0.75+0.08*sin(a*5.0)
		var rb := 0.75+0.08*sin(b*5.0)
		var c := Vector3(0, 0.38, 0)
		var pa := Vector3(cos(a)*ra, 0.42+0.05*sin(a*3.0), sin(a)*ra)
		var pb := Vector3(cos(b)*rb, 0.42+0.05*sin(b*3.0), sin(b)*rb)
		for v in [c, pa, pb]:
			st.set_color(Color(0.95, 0.95, 0.95) if v == c else Color(0.8, 0.8, 0.8))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()

func fan_coral() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	for s in range(segs):
		var a := PI*s/segs
		var b := PI*(s+1)/segs
		var c := Vector3(0, 0.05, 0)
		var pa := Vector3(cos(a)*0.55, 0.05+sin(a)*0.9, 0.04*sin(a*4.0))
		var pb := Vector3(cos(b)*0.55, 0.05+sin(b)*0.9, 0.04*sin(b*4.0))
		for v in [c, pa, pb]:
			st.set_color(Color(0.65, 0.65, 0.65) if v == c else Color(1, 1, 1))
			st.set_normal(Vector3.BACK)
			st.add_vertex(v)
	tube(st, Vector3.ZERO, Vector3.UP*0.1, 0.04, 0.03, Color(0.5, 0.5, 0.5), Color(0.6, 0.6, 0.6))
	return st.commit()

func sponge_cluster() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(5):
		var a := TAU*k/5.0+rng.randf()*0.6
		var foot := Vector3(cos(a), 0, sin(a))*rng.randf_range(0.05, 0.22)
		var top := foot+Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(0.3, 0.7), rng.randf_range(-0.06, 0.06))
		tube(st, foot, top, rng.randf_range(0.06, 0.09), rng.randf_range(0.07, 0.1), Color(0.6, 0.6, 0.6), Color(1, 1, 1), 7)
	return st.commit()

func grass_blade() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 0.55
	var pts := [Vector3(-0.025, 0, 0), Vector3(0.025, 0, 0), Vector3(0.015, h*0.6, 0), Vector3(-0.015, h*0.6, 0), Vector3(0, h, 0)]
	var cols := [Color(0.35, 0.5, 0.22), Color(0.35, 0.5, 0.22), Color(0.5, 0.68, 0.3), Color(0.5, 0.68, 0.3), Color(0.62, 0.78, 0.36)]
	for tri in [[0, 1, 2], [0, 2, 3], [3, 2, 4]]:
		for i in tri:
			st.set_color(cols[i])
			st.set_normal(Vector3.BACK)
			st.add_vertex(pts[i])
	return st.commit()

# ---- placement ----------------------------------------------------------------------------------

func scatter(model: ArrayMesh, poses: Array, tints: Array, sway := 0.0, reach := 140.0) -> void:
	if poses.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = model
	mm.instance_count = poses.size()
	for i in range(poses.size()):
		mm.set_instance_transform(i, poses[i])
		mm.set_instance_custom_data(i, tints[i])
	var view := MultiMeshInstance3D.new()
	view.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://coral.gdshader")
	mat.set_shader_parameter("sway", sway)
	view.material_override = mat
	view.visibility_range_end = reach
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(view)

func build() -> void:
	if not w.lagoon_on:
		return
	var models := {"branch": branching_coral(), "brain": brain_coral(), "table": table_coral(), "fan": fan_coral(), "sponge": sponge_cluster()}
	var poses := {}
	var tints := {}
	for kind in models:
		poses[kind] = []
		tints[kind] = []
	var grass_poses: Array = []
	var grass_tints: Array = []
	for attempt in range(26000):
		var a := rng.randf_range(4.0, w.REEF_AT+22.0)
		var b := rng.randf_range(-w.LAGOON_HALF+25.0, w.LAGOON_HALF-25.0)
		var p: Vector3 = w.lagoon_center+w.lagoon_out*a+w.lagoon_along*b
		var ground: float = g.ground_surface_height(p)
		var depth: float = w.SEA_BASE-ground
		if depth < 0.45:
			continue
		var mask: float = w.reef_mask(p)
		var up := Vector3.UP
		if mask > 0.05 and rng.randf() < mask*0.55:
			var kind: String = ["branch", "branch", "brain", "table", "fan", "sponge", "brain"][rng.randi()%7]
			var size := rng.randf_range(0.7, 1.6)*(1.0 if kind != "table" else 1.3)
			var basis := Basis(up, rng.randf()*TAU).scaled(Vector3.ONE*size)
			poses[kind].append(Transform3D(basis, Vector3(p.x, ground-0.05, p.z)))
			var colour: Color = PALETTE[rng.randi()%PALETTE.size()]
			var glows := 1.0 if (kind in ["fan", "sponge"] and rng.randf() < 0.55) or rng.randf() < 0.12 else 0.0
			# v9: coral stays under the wave troughs at low tide (its tops broke the surface as coloured
			# specks); checked after the draws, so everything placed later is unchanged.
			if depth < 0.75+size*0.55:
				poses[kind].pop_back()
				continue
			tints[kind].append(Color(colour.r, colour.g, colour.b, glows))
		elif mask < 0.02 and a < w.REEF_AT-8.0 and g.terrain_noise.get_noise_2d(p.x*1.6+9.0, p.z*1.6) > 0.08 and grass_poses.size() < 9000:
			for k in range(4):
				var q := p+Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
				var basis := Basis(up, rng.randf()*TAU).scaled(Vector3(1, rng.randf_range(0.7, 1.5), 1))
				grass_poses.append(Transform3D(basis, Vector3(q.x, g.ground_surface_height(q)-0.02, q.z)))
				grass_tints.append(Color(1, 1, 1, 0))
	for kind in models:
		scatter(models[kind], poses[kind], tints[kind])
	scatter(grass_blade(), grass_poses, grass_tints, 0.35, 90.0)
	# Palms on the sand cay.
	var cay_center: Vector3 = w.lagoon_center+w.lagoon_out*w.cay.x+w.lagoon_along*w.cay.y
	for k in range(4):
		var a := TAU*k/4.0+rng.randf()*0.8
		var p := cay_center+Vector3(cos(a), 0, sin(a))*rng.randf_range(1.5, 6.0)
		p.y = g.ground_surface_height(p)
		if p.y < w.SEA_BASE+0.25:
			continue
		var kind := "Salt Palm"
		if g.flora.has(kind):
			var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.8, 1.1))
			g.place_flora(kind, Transform3D(basis, p), 320.0)
	var counts := []
	for kind in models:
		counts.append("%s %d" % [kind, poses[kind].size()])
	print("reef: ", ", ".join(PackedStringArray(counts)), ", sea grass ", grass_poses.size())
