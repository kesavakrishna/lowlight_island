extends SceneTree
# World update: new trees and plants, built in code (owner's request: no more "same tree everywhere").
#   engine/Godot_console.exe --headless --path . --script world/make_flora.gd
# Writes flora/<Name>.res (near model), flora/<Name> distant.res (trees) and flora/<Name>.skeleton.json
# (trees: height and trunk for all; branches for the climbable ones), in the island's existing format:
#   surface 0 is the woody part (trunk collision), leaves are "Foliage" with leaf coordinates (UV across
#   the blade and stalk to tip, UV2 = random, width/length) so they show the photo leaves
#   (habitat_wind.gdshader), and "Moss", "Shelf", "Petals", "Culm" and "Cap" surfaces for the rest.
# Our own designs: believable tropical forms with a few alien accents (owner's choice).

const TREES := ["Moss Titan", "Cloud Crown A", "Cloud Crown B", "Terrace Tree", "Bonsai Cedar", "Shelf Giant",
	"Sky Palm", "Fan Palm", "Spinefrond", "Stilt Mangrove", "Strangler Fig", "Tall Tree Fern", "Rough Tree Fern",
	"Golden Bamboo", "Black Bamboo", "Arch Root", "Great Limb Giant", "Banyan Arch", "Leaning Giant"]
const PLANTS := ["Split Leaf", "Giant Elephant Ear", "Nest Fern", "Lace Fern", "Tall Sword Fern", "Tiger Leaf",
	"Pink Plume Grass", "Violet Spike", "Cup Bromeliad", "Lobster Claw", "Moss Mound", "Creeping Carpet",
	"Mossy Stump", "Bracket Mushrooms", "Pitcher Plant", "Reed Clump", "Water Fern", "Shallows Anemone",
	"Bank Shrub", "Star Lily"]

var rng := RandomNumberGenerator.new()
var surfaces := {}       # name -> Surf
var distant := false     # building the coarse far version
var skeleton := {}
var materials := {}
var leaf_row := 2  # v9: which row of flora/leaf_atlas.res the crown's sprays use (0 broad, 1 narrow, 2 small, 3 fern)
const LEAF_ROWS := {"Moss Titan": 0, "Cloud Crown A": 2, "Cloud Crown B": 0, "Terrace Tree": 2, "Bonsai Cedar": 1,
	"Shelf Giant": 0, "Stilt Mangrove": 1, "Strangler Fig": 0, "Bank Shrub": 2, "Great Limb Giant": 0, "Banyan Arch": 2,
	"Leaning Giant": 1}

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	func add(p: Vector3, normal: Vector3, color: Color, a := Vector2.ZERO, b := Vector2.ZERO) -> int:
		v.append(p)
		n.append(normal)
		c.append(color)
		uv.append(a)
		uv2.append(b)
		return v.size()-1
	func tri(a: int, b: int, d: int) -> void:
		idx.append_array(PackedInt32Array([a, b, d]))

func _initialize() -> void:
	make_materials()
	var only := OS.get_cmdline_user_args()  # v9: optional model names: rebuild just those
	for name in TREES:
		if not only.is_empty() and not name in only:
			continue
		for far in [false, true]:
			distant = far
			rng.seed = hash(name)
			leaf_row = LEAF_ROWS.get(name, 2)
			surfaces.clear()
			skeleton = {"height": 0.0, "trunk": [], "trunkRadii": [], "branches": []}
			call("tree_"+name.to_snake_case())
			save(name+(" distant" if far else ""), true)
			if not far:
				var file := FileAccess.open("res://flora/%s.skeleton.json" % name, FileAccess.WRITE)
				file.store_string(JSON.stringify(skeleton))
				file.close()
				print(name, ": ", skeleton.branches.size(), " branches, ", surfaces.size(), " surfaces")
	for name in PLANTS:
		if not only.is_empty() and not name in only:
			continue
		distant = false
		rng.seed = hash(name)
		leaf_row = LEAF_ROWS.get(name, 2)
		surfaces.clear()
		call("plant_"+name.to_snake_case())
		save(name, false)
	print("made %d trees and %d plants" % [TREES.size(), PLANTS.size()])
	quit()

# ---- materials ----------------------------------------------------------------------------------------
func make_materials() -> void:
	for name in ["Wood", "Foliage", "Moss", "Shelf", "Petals", "Culm", "Cap"]:
		var m := StandardMaterial3D.new()
		m.resource_name = name
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.95 if name in ["Wood", "Moss", "Culm"] else 0.7
		if name in ["Foliage", "Petals", "Shelf", "Cap"]:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if name == "Moss":
			m.albedo_texture = load("res://world/textures/rocky_terrain_02_diff.jpg")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.8, 0.8, 0.8)
			m.albedo_color = Color(1.25, 1.35, 1.0)
		materials[name] = m
	# v9 (owner: painted leaf cut-outs): crown sprays are crossed cards showing flora/leaf_atlas.res (our own
	# drawn sprays, world/make_leaf_atlas.gd), cut out, lit through from behind, tinted by vertex colour.
	var spray := StandardMaterial3D.new()
	spray.resource_name = "Spray"
	spray.vertex_color_use_as_albedo = true
	spray.albedo_texture = load("res://flora/leaf_atlas.res")
	spray.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	spray.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	spray.alpha_scissor_threshold = 0.5
	spray.cull_mode = BaseMaterial3D.CULL_DISABLED
	spray.roughness = 0.8
	spray.backlight_enabled = true
	spray.backlight = Color(0.42, 0.5, 0.2)
	materials["Spray"] = spray

func surf(name: String) -> Surf:
	if not surfaces.has(name):
		surfaces[name] = Surf.new()
	return surfaces[name]

func save(name: String, tree: bool) -> void:
	var mesh := ArrayMesh.new()
	var order: Array = ["Wood", "Culm", "Moss", "Foliage", "Spray", "Shelf", "Cap", "Petals"]
	var first := "Culm" if surfaces.has("Culm") and not surfaces.has("Wood") else "Wood"
	order.erase(first)
	order.push_front(first)
	for key in order:
		if not surfaces.has(key):
			continue
		var s: Surf = surfaces[key]
		if s.idx.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.v
		var normals := PackedVector3Array()
		for k in s.n:
			normals.append(k.normalized() if k.length_squared() > 1e-10 else Vector3.UP)
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = s.c
		arrays[Mesh.ARRAY_TEX_UV] = s.uv
		if key == "Foliage":  # the distant models too: their cards are photo leaves and sprays, not rectangles
			arrays[Mesh.ARRAY_TEX_UV2] = s.uv2
		arrays[Mesh.ARRAY_INDEX] = s.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1, materials[key])
		mesh.surface_set_name(mesh.get_surface_count()-1, key)
	mesh.resource_name = name
	if surfaces.has("Spray"):
		mesh.set_meta("leaf_card_weight", 5.5)  # v9: a card stands for ~11 modelled leaves (island.leaf_cover counts vertices)
	ResourceSaver.save(mesh, "res://flora/%s.res" % name)

# ---- building blocks ----------------------------------------------------------------------------------
func frame(axis: Vector3) -> Array:
	var side := axis.cross(Vector3(0.31, 0.12, 0.94)).normalized()
	if side.length_squared() < 0.01:
		side = axis.cross(Vector3.RIGHT).normalized()
	return [side, axis.cross(side).normalized()]

# A tube along points (bark, roots, stems, culms). Colour darkens slightly toward the base.
# Cohesion pass (owner: smooth the outliers' shapes, to match the older trees): about half as many sides
# again, and the path drawn as a smooth curve through the points (Catmull-Rom), so stems, roots and strands
# bend instead of kinking at each point; a straight two-point stem gets a slight natural bow. The points
# themselves (and so the skeletons and climbing routes recorded from them) are unchanged.
func tube(name: String, pts: Array, radii: Array, sides: int, color: Color, flare := 0.0) -> void:
	var s := surf(name)
	if distant:
		sides = maxi(4, sides/2)
	else:
		sides = mini(maxi(sides+3, roundi(sides*1.5)), 18)
		var smooth := smooth_path(pts, radii)
		pts = smooth[0]
		radii = smooth[1]
	var last := PackedInt32Array()
	var basis := frame((pts[1]-pts[0]).normalized())
	var side: Vector3 = basis[0]
	for j in range(pts.size()):
		var a: Vector3 = pts[mini(j+1, pts.size()-1)]-pts[maxi(j-1, 0)]
		var axis := a.normalized()
		var v := axis.cross(side).normalized()
		side = v.cross(axis).normalized()
		var row := PackedInt32Array()
		for k in range(sides+1):
			var ang := TAU*k/sides
			var out := side*cos(ang)+v*sin(ang)
			var r: float = radii[j]*(1.0+flare*pow(1.0-float(j)/(pts.size()-1), 4.0)*(0.5+0.5*cos(ang*5.0)))
			var shade := 0.85+0.2*float(j)/pts.size()+0.08*sin(ang*3.0)
			row.append(s.add(pts[j]+out*r, out, Color(color.r*shade, color.g*shade, color.b*shade), Vector2(float(k)/sides*2.0, float(j)*0.4)))
		if j > 0:
			for k in range(sides):
				s.tri(last[k], last[k+1], row[k+1])
				s.tri(last[k], row[k+1], row[k])
		last = row

# The tube's path as a smooth curve through its points, about one ring every 0.35 m (up to four between two
# points), radii eased along it. A two-point stem bows a little to one side (chosen from its ends, not the
# shared rng, so nothing generated after it shifts).
func smooth_path(pts: Array, radii: Array) -> Array:
	var p: Array = pts.duplicate()
	var r: Array = radii.duplicate()
	if p.size() == 2:
		var span: Vector3 = p[1]-p[0]
		if span.length() > 0.25:
			var side: Vector3 = span.cross(Vector3(0.31, 0.12, 0.94))
			side = side.normalized() if side.length_squared() > 1e-6 else span.cross(Vector3.RIGHT).normalized()
			var turn: float = fposmod((p[0].x+p[1].z)*7.31+(p[1].x-p[0].z)*3.17, TAU)
			side = side.rotated(span.normalized(), turn)
			p.insert(1, (p[0]+p[1])*0.5+side*span.length()*0.05)
			r.insert(1, (float(r[0])+float(r[1]))*0.5)
	var out_p: Array = []
	var out_r: Array = []
	for j in range(p.size()-1):
		var a: Vector3 = p[maxi(j-1, 0)]
		var b: Vector3 = p[j]
		var c: Vector3 = p[j+1]
		var d: Vector3 = p[mini(j+2, p.size()-1)]
		var steps := clampi(ceili(b.distance_to(c)/0.35), 1, 4)
		for k in range(steps):
			var t := float(k)/steps
			out_p.append(0.5*((2.0*b)+(-a+c)*t+(2.0*a-5.0*b+4.0*c-d)*t*t+(-a+3.0*b-3.0*c+d)*t*t*t))
			out_r.append(lerpf(float(r[j]), float(r[j+1]), t))
	out_p.append(p.back())
	out_r.append(r.back())
	return [out_p, out_r]

# One leaf: stalk at `base`, along `dir`, a pointed blade with a fold down the middle and a droop toward
# the tip. With `spray`, a whole leafy twig: a dozen small pointed leaves along a short stem. v8: leaves are
# modelled (they used to be rectangles that a photo texture cut out, and showed as flat cards without it).
# `soft` bends the normals toward the crown's outward direction, so a crown shades as one soft mass.
func leaf(base: Vector3, dir: Vector3, length: float, width: float, droop: float, color: Color, name := "Foliage", spray := false, soft := Vector3.ZERO) -> void:
	if distant:
		length *= 1.9
		width *= 1.9
	var s := surf(name)
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	if spray:
		side = side.rotated(dir, rng.randf_range(-1.2, 1.2))  # sprays turn every way, so crowns look full from any side
	var normal := side.cross(dir).normalized()
	if normal.y < 0.0:
		normal = -normal
	var pick := rng.randf()
	if soft != Vector3.ZERO:
		normal = normal.lerp(soft.normalized(), 0.72).normalized()
	if spray:
		sprig(s, base, dir, side, normal, length, droop, color, pick)
		return
	var along: Array = [0.0, 0.45, 1.0] if distant else [0.0, 0.28, 0.64, 1.0]
	var broad: Array = [0.18, 1.0, 0.0] if distant else [0.16, 1.0, 0.8, 0.0]
	var rows: Array = []
	for k in range(along.size()):
		var t: float = along[k]
		var mid := base+dir*length*t-Vector3.UP*droop*length*t*t
		var row := PackedInt32Array()
		for u in range(3):
			var across: float = (u-1)*0.58*width*float(broad[k])
			var lift := normal*width*0.14*float(broad[k]) if u == 1 else Vector3.ZERO
			var shade := (0.82+0.32*t)*(1.08 if u == 1 else 0.97)
			row.append(s.add(mid+side*across+lift, normal, Color(color.r*shade, color.g*shade, color.b*shade), Vector2(u*0.5, t), Vector2(pick, width/length)))
		rows.append(row)
	for k in range(along.size()-1):
		for u in range(2):
			s.tri(rows[k][u], rows[k+1][u], rows[k+1][u+1])
			s.tri(rows[k][u], rows[k+1][u+1], rows[k][u+1])

# The leafy twig of a spray. v9 (owner: painted leaf cut-outs): two crossed cards carrying one of the drawn
# sprays in flora/leaf_atlas.res (its row is the species' leaf shape, the column picked from `pick`), in
# place of eleven modelled leaves. The twig enters at the card's base; it is darker there and brighter at
# the tip; the crown's soft normal keeps each clump shading as one rounded mass. Far models: one card.
func sprig(s: Surf, base: Vector3, dir: Vector3, side: Vector3, normal: Vector3, length: float, droop: float, color: Color, pick: float) -> void:
	var cards := surf("Spray")
	var col := int(pick*4.0)%4
	var u0 := col*0.25
	var v0 := leaf_row*0.25
	var reach := length*1.15
	var tip := base+dir*reach-Vector3.UP*droop*reach*0.35
	var half := reach*0.5
	var planes: Array = [side] if distant else [side, dir.cross(side).normalized()]
	for across: Vector3 in planes:
		var dark := Color(color.r*0.8, color.g*0.8, color.b*0.8)
		var light := Color(color.r*1.12, color.g*1.12, color.b*1.05)
		var a := cards.add(base-across*half, normal, dark, Vector2(u0, v0+0.25))
		var b := cards.add(base+across*half, normal, dark, Vector2(u0+0.25, v0+0.25))
		var c := cards.add(tip+across*half, normal, light, Vector2(u0+0.25, v0))
		var d := cards.add(tip-across*half, normal, light, Vector2(u0, v0))
		cards.tri(a, b, c)
		cards.tri(a, c, d)

# A spray of leaves round a point: count leaves pointing outward and a little up, for crowns.
func cluster(center: Vector3, radius: float, count: int, size: float, color: Color, flat := 0.0) -> void:
	# Crowns read as solid masses of leaves: each card is a leafy spray, 2.2x the cards a crown asked for.
	count = int(count*2.2)
	size *= 1.0
	radius *= 1.1
	if distant:
		count = maxi(2, count/6)

	for i in range(count):
		var d: Vector3 = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1.0)*(1.0-flat), rng.randf_range(-1, 1)).normalized()
		var p := center+d*radius*sqrt(rng.randf())*Vector3(1.0, 1.0-flat*0.8, 1.0)
		var out := (d+Vector3.UP*0.35).normalized()
		var tone := color.lightened(rng.randf_range(-0.12, 0.12))
		# Darker under and inside the clump, brighter on top: each clump reads as a soft rounded mass.
		var depth_shade := lerpf(0.7, 1.32, clampf((d.y+0.45)/1.45, 0.0, 1.0))
		tone = Color(tone.r*depth_shade, tone.g*depth_shade, tone.b*depth_shade*0.96)
		var card := size*rng.randf_range(3.2, 4.2)  # a whole leafy spray per card
		leaf(p, out, card, card*0.78, rng.randf_range(0.05, 0.2), tone, "Foliage", true, (p-center)/maxf(radius, 0.1)+Vector3.UP*0.55)

# A branch from `start` toward `dir`: a tube, side twigs and leaf clusters near its end.
func limb(start: Vector3, dir: Vector3, length: float, radius: float, color: Color, leaves: Color, clusters := 4, cluster_size := 1.6, leaf_size := 0.5, rise := 0.25) -> Array:
	var pts: Array = []
	var radii: Array = []
	var bend := Vector3(rng.randf_range(-0.2, 0.2), rise, rng.randf_range(-0.2, 0.2))
	for k in range(5):
		var t := k/4.0
		pts.append(start+dir*length*t+bend*length*t*t)
		radii.append(radius*(1.0-0.75*t))
	tube("Wood", pts, radii, 7, color)
	for k in range(clusters):
		var t := rng.randf_range(0.45, 1.0)
		var at: Vector3 = start+dir*length*t+bend*length*t*t
		cluster(at+Vector3.UP*0.3, cluster_size, 26, leaf_size, leaves)
	return pts

func record_trunk(pts: Array, radii: Array, height: float) -> void:
	skeleton.height = height
	var trunk: Array = []
	var trunk_r: Array = []
	var y := 0.0
	while y <= height+0.01:
		var p := along(pts, y)
		trunk.append([p.x, y, p.z])
		trunk_r.append(radius_at(pts, radii, y))
		y += 0.5
	skeleton.trunk = trunk
	skeleton.trunkRadii = trunk_r

func record_branch(pts: Array, radius: float, height: float) -> void:
	if distant:
		return
	var p: Array = []
	var r: Array = []
	for k in [0, 1, 3, 4]:
		var q: Vector3 = pts[k]
		p.append([q.x, q.y, q.z])
		r.append(radius*(1.0-0.75*k/4.0))
	skeleton.branches.append({"points": p, "radii": r, "t": float(pts[0].y)/height})

func along(pts: Array, y: float) -> Vector3:
	for k in range(pts.size()-1):
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k+1]
		if y <= b.y or k == pts.size()-2:
			var t := clampf((y-a.y)/maxf(b.y-a.y, 0.001), 0.0, 1.0)
			return a.lerp(b, t)
	return pts.back()

func radius_at(pts: Array, radii: Array, y: float) -> float:
	for k in range(pts.size()-1):
		if y <= pts[k+1].y or k == pts.size()-2:
			var t := clampf((y-pts[k].y)/maxf(pts[k+1].y-pts[k].y, 0.001), 0.0, 1.0)
			return lerpf(radii[k], radii[k+1], t)
	return radii.back()

func trunk(height: float, base_r: float, top_r: float, lean: Vector3, color: Color, flare := 0.0, steps := 10) -> Array:
	var pts: Array = []
	var radii: Array = []
	var own := RandomNumberGenerator.new()
	own.seed = int(rng.seed)^int(height*97.0)
	var phase := own.randf()*TAU
	var sway := height*own.randf_range(0.012, 0.028)
	for k in range(steps+1):
		var t := float(k)/steps
		var bend := Vector3(sin(t*5.2+phase)-sin(phase), 0.0, sin(t*3.4+phase*1.7)-sin(phase*1.7))*sway*sin(minf(t*2.0, 1.0)*PI*0.5)
		pts.append(Vector3(lean.x*t*t*height, t*height, lean.z*t*t*height)+bend)
		radii.append(lerpf(base_r, top_r, pow(t, 0.7))*(1.0+(own.randf_range(-0.09, 0.11) if k > 0 and k < steps else 0.0)))
	tube("Wood", pts, radii, 12, color, flare)
	record_trunk(pts, radii, height)
	if base_r > 0.4:
		roots(base_r, own.randi_range(4, 7), color, own)
	return [pts, radii]

# Roots snaking out from the foot of a trunk, half buried.
func roots(base_r: float, count: int, color: Color, own: RandomNumberGenerator) -> void:
	for k in range(count):
		var a := TAU*k/count+own.randf_range(-0.35, 0.35)
		var d := Vector3(cos(a), 0, sin(a))
		var across := Vector3(-d.z, 0, d.x)
		var reach := base_r*own.randf_range(2.0, 3.4)
		var wander := own.randf_range(-0.5, 0.5)*base_r
		var pts := [d*base_r*0.35+Vector3.UP*base_r*own.randf_range(0.7, 1.2), d*base_r*1.15+across*wander*0.3+Vector3.UP*base_r*0.22,
			d*reach*0.65+across*wander+Vector3.UP*0.06, d*reach+across*wander*0.4+Vector3.DOWN*0.35]
		tube("Wood", pts, [base_r*0.34, base_r*0.26, base_r*0.14, 0.04], 6, color.darkened(own.randf_range(0.0, 0.18)))

# Buttress fins: thin tall wedges radiating from the trunk foot, sunk into the ground.
func buttresses(count: int, reach: float, tall: float, base_r: float, color: Color) -> void:
	for k in range(count):
		var a := TAU*k/count+rng.randf_range(-0.2, 0.2)
		var d: Vector3 = Vector3(cos(a), 0, sin(a))
		var pts := [d*(reach)+Vector3.DOWN*0.4, d*(reach*0.55)+Vector3.UP*tall*0.25, d*(base_r*0.8)+Vector3.UP*tall]
		tube("Wood", pts, [0.18, 0.32, 0.22], 6, color.darkened(0.1))

func moss_on(pts: Array, radii: Array, from_t: float, to_t: float, thickness: float) -> void:
	var moss_pts: Array = []
	var moss_r: Array = []
	for k in range(pts.size()):
		var t := float(k)/(pts.size()-1)
		if t >= from_t and t <= to_t:
			moss_pts.append(pts[k]+Vector3(0.02, 0, 0.02))
			moss_r.append(float(radii[k])+thickness)
	if moss_pts.size() >= 2:
		tube("Moss", moss_pts, moss_r, 9, Color(0.16, 0.24, 0.09))

# Hanging curtains: strands of slim leaves hanging straight down from a point.
func curtain(at: Vector3, length: float, strands: int, color: Color) -> void:
	if distant:
		return
	for k in range(strands):
		var top := at+Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))
		var l := length*rng.randf_range(0.5, 1.1)
		var segs := 3
		for j in range(segs):
			var p := top+Vector3.DOWN*l*j/segs
			leaf(p, Vector3(rng.randf_range(-0.05, 0.05), -1, rng.randf_range(-0.05, 0.05)).normalized(), l/segs*1.15, 0.09, 0.0, color.lightened(rng.randf_range(-0.1, 0.1)))

func frond(base: Vector3, dir: Vector3, length: float, leaflets: int, leaflet: float, color: Color, droop := 0.5, tip_color := Color(-1, 0, 0)) -> void:
	var pts: Array = []
	for k in range(5):
		var t := k/4.0
		pts.append(base+dir*length*t+Vector3.DOWN*droop*length*t*t)
	tube("Wood", pts, [length*0.02, length*0.016, length*0.012, length*0.008, length*0.004], 4, Color(0.25, 0.3, 0.12))
	if distant:
		leaflets = maxi(3, leaflets/4)
	for i in range(1, leaflets):
		var t := float(i)/leaflets
		var at := along_path(pts, t)
		var tangent := (along_path(pts, minf(t+0.05, 1.0))-at).normalized()
		var side := tangent.cross(Vector3.UP).normalized()
		var tone := color if tip_color.r < 0.0 else color.lerp(tip_color, smoothstep(0.6, 1.0, t))
		for sgn in [-1.0, 1.0]:
			var d: Vector3 = (side*sgn+tangent*0.4+Vector3.DOWN*0.15).normalized()
			leaf(at, d, leaflet*(0.5+0.6*sin(PI*t)), leaflet*0.22, 0.25, tone)

func along_path(pts: Array, t: float) -> Vector3:
	var f := t*(pts.size()-1)
	var k := mini(int(f), pts.size()-2)
	return pts[k].lerp(pts[k+1], f-k)

func shelf(at: Vector3, out: Vector3, size: float, color: Color) -> void:
	var s := surf("Shelf")
	var side := out.cross(Vector3.UP).normalized()
	var centre := s.add(at, Vector3.UP, color.darkened(0.2))
	var ring := PackedInt32Array()
	var steps := 4 if distant else 8
	for k in range(steps+1):
		var a := PI*k/steps
		var p := at+(side*cos(a)+out*sin(a))*size+Vector3.UP*size*0.12*sin(a)
		ring.append(s.add(p, Vector3.UP, color.lightened(0.1*sin(a))))
	for k in range(steps):
		s.tri(centre, ring[k], ring[k+1])

# ---- trees --------------------------------------------------------------------------------------------
const BARK := Color(0.16, 0.12, 0.08)
const GREEN := Color(0.05, 0.19, 0.07)
const DEEP := Color(0.03, 0.13, 0.06)
const MOSS := Color(0.2, 0.33, 0.1)

func tree_moss_titan() -> void:
	var h := 42.0
	var t: Array = trunk(h, 2.2, 0.7, Vector3(0.06, 0, -0.04), BARK, 0.5, 14)
	buttresses(7, 5.5, 6.0, 2.2, BARK)
	moss_on(t[0], t[1], 0.0, 0.55, 0.06)
	for k in range(12):
		var a := TAU*k/12.0+rng.randf_range(-0.2, 0.2)
		var y := h*rng.randf_range(0.6, 0.86)
		var start := along(t[0], y)
		var dir := Vector3(cos(a), rng.randf_range(0.05, 0.25), sin(a)).normalized()
		var pts := limb(start, dir, rng.randf_range(10, 14), 0.55, BARK, GREEN, 6, 2.6, 0.62, 0.12)
		record_branch(pts, 0.55, h)
		curtain(pts[3], rng.randf_range(3, 7), 5, MOSS)
	cluster(Vector3(0, h, 0), 6.0, 90, 0.62, GREEN)

func cloud_crown(flat: float, branches: int) -> void:
	var h := 22.0
	var t: Array = trunk(h, 0.9, 0.35, Vector3(rng.randf_range(-0.05, 0.05), 0, 0.04), BARK.lightened(0.08), 0.3, 10)
	for k in range(branches):
		var a := TAU*k/branches+rng.randf_range(-0.25, 0.25)
		var y := h*rng.randf_range(0.42, 0.75)
		var dir := Vector3(cos(a), rng.randf_range(0.1, 0.3)*(1.0-flat), sin(a)).normalized()
		var pts := limb(along(t[0], y), dir, rng.randf_range(5.5, 8.0)*(1.0+flat*0.4), 0.32, BARK.lightened(0.08), GREEN.lightened(0.05), 5, 2.4, 0.42, 0.2)
		record_branch(pts, 0.32, h)
	for k in range(14):
		var p := Vector3(rng.randf_range(-6, 6)*(1.0+flat*0.5), h*rng.randf_range(0.72, 1.02)-flat*3.0, rng.randf_range(-6, 6)*(1.0+flat*0.5))
		cluster(p, 2.8, 34, 0.42, GREEN.lightened(rng.randf_range(0.0, 0.1)), flat)

func tree_cloud_crown_a() -> void:
	cloud_crown(0.0, 10)

func tree_cloud_crown_b() -> void:
	cloud_crown(0.6, 12)

func tree_terrace_tree() -> void:
	var h := 18.0
	var t: Array = trunk(h, 0.7, 0.25, Vector3(0.1, 0, 0), Color(0.22, 0.17, 0.12), 0.2, 9)
	for tier in range(3):
		var y := h*(0.45+tier*0.2)
		var reach := 7.0-tier*1.8
		for k in range(4):
			var a := TAU*k/4.0+tier*0.7+rng.randf_range(-0.2, 0.2)
			var dir := Vector3(cos(a), 0.06, sin(a)).normalized()
			var pts := limb(along(t[0], y), dir, reach, 0.3-tier*0.05, Color(0.22, 0.17, 0.12), GREEN.lightened(0.1), 0, 1.0, 0.4, 0.02)
			if tier < 2:
				record_branch(pts, 0.3-tier*0.05, h)
			for j in range(3):
				cluster(pts[2+j/2]+Vector3.UP*0.4, 2.2, 30, 0.36, GREEN.lightened(0.12), 0.85)
	cluster(Vector3(0, h, 0), 2.5, 30, 0.36, GREEN.lightened(0.12), 0.85)

func tree_bonsai_cedar() -> void:
	var h := 12.0
	var pts: Array = []
	var radii: Array = []
	for k in range(9):
		var t := k/8.0
		pts.append(Vector3(sin(t*4.0)*1.4, t*h, cos(t*3.0)*0.9-0.9))
		radii.append(lerpf(0.65, 0.18, t))
	tube("Wood", pts, radii, 10, Color(0.24, 0.2, 0.16), 0.3)
	record_trunk(pts, radii, h)
	for k in range(9):
		var a := TAU*k/9.0+rng.randf_range(-0.3, 0.3)
		var y := h*rng.randf_range(0.38, 0.92)
		var dir := Vector3(cos(a), rng.randf_range(-0.05, 0.12), sin(a)).normalized()
		var p := limb(along(pts, y), dir, rng.randf_range(3.0, 4.5), 0.26, Color(0.24, 0.2, 0.16), DEEP, 0, 1.0, 0.3, 0.05)
		record_branch(p, 0.26, h)
		cluster(p[4]+Vector3.UP*0.3, 1.6, 40, 0.28, DEEP.lightened(0.05), 0.75)
		cluster(p[3]+Vector3.UP*0.2, 1.2, 24, 0.26, DEEP, 0.75)

func tree_shelf_giant() -> void:
	var h := 30.0
	var t: Array = trunk(h, 1.8, 0.6, Vector3(-0.04, 0, 0.05), BARK.lightened(0.05), 0.45, 12)
	buttresses(6, 4.0, 4.5, 1.8, BARK)
	moss_on(t[0], t[1], 0.0, 0.8, 0.05)
	for ring in range(7):
		var y := 3.0+ring*3.3
		var r := radius_at(t[0], t[1], y)
		for k in range(rng.randi_range(2, 4)):
			var a := rng.randf()*TAU
			var out := Vector3(cos(a), 0, sin(a))
			shelf(along(t[0], y)+out*(r-0.1), out, rng.randf_range(0.9, 1.8), Color(0.62, 0.34, 0.13))
	for k in range(9):
		var a := TAU*k/9.0+rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), rng.randf_range(0.1, 0.3), sin(a)).normalized()
		var pts := limb(along(t[0], h*rng.randf_range(0.66, 0.9)), dir, rng.randf_range(6, 9), 0.42, BARK, GREEN, 5, 2.4, 0.5, 0.18)
		record_branch(pts, 0.42, h)
		curtain(pts[2], 4.0, 3, MOSS)

func palm(h: float, fronds: int, length: float, color: Color, droop: float, lean: float, tip := Color(-1, 0, 0), leaflet := 1.2) -> void:
	var pts: Array = []
	var radii: Array = []
	var a := rng.randf()*TAU
	for k in range(9):
		var t := k/8.0
		pts.append(Vector3(cos(a)*lean*h*t*t, t*h, sin(a)*lean*h*t*t))
		radii.append(lerpf(h*0.018+0.12, h*0.011+0.08, t))
	tube("Wood", pts, radii, 8, Color(0.3, 0.26, 0.2), 0.35)
	record_trunk(pts, radii, h)
	var top: Vector3 = pts.back()
	for k in range(fronds):
		var b := TAU*k/fronds+rng.randf_range(-0.15, 0.15)
		var dir := Vector3(cos(b), rng.randf_range(0.1, 0.55), sin(b)).normalized()
		frond(top, dir, length*rng.randf_range(0.8, 1.1), 18, leaflet, color, droop, tip)

func tree_sky_palm() -> void:
	palm(26.0, 16, 7.0, Color(0.07, 0.2, 0.08), 0.55, 0.12, Color(-1, 0, 0), 1.9)

func tree_spinefrond() -> void:
	palm(7.0, 13, 3.6, Color(0.05, 0.22, 0.2), 0.2, 0.08, Color(0.55, 0.1, 0.28), 1.3)

func tree_fan_palm() -> void:
	var h := 9.0
	var pts: Array = []
	var radii: Array = []
	for k in range(7):
		pts.append(Vector3(0.1*sin(k*0.8), h*k/6.0, 0))
		radii.append(0.32-0.08*k/6.0)
	tube("Wood", pts, radii, 9, Color(0.27, 0.22, 0.17), 0.3)
	record_trunk(pts, radii, h)
	var top: Vector3 = pts.back()
	for k in range(14):
		var b := TAU*k/14.0
		var dir := Vector3(cos(b), rng.randf_range(0.2, 0.7), sin(b)).normalized()
		var stem_end := top+dir*2.2
		tube("Wood", [top, top.lerp(stem_end, 0.5)+Vector3.UP*0.2, stem_end], [0.05, 0.04, 0.03], 4, Color(0.3, 0.32, 0.14))
		var side := dir.cross(Vector3.UP).normalized()
		var n := 5 if distant else 18
		for j in range(n):
			var f := (float(j)/(n-1)-0.5)*2.4
			var d: Vector3 = (dir*cos(f*0.8)+side*sin(f)+Vector3.UP*0.25).normalized()
			leaf(stem_end, d, 1.7, 0.18, 0.2, Color(0.06, 0.22, 0.09).lightened(0.05*sin(j)))

func tree_stilt_mangrove() -> void:
	var h := 10.0
	var base := Vector3(0, 2.6, 0)
	var pts: Array = []
	var radii: Array = []
	for k in range(7):
		pts.append(base+Vector3(0.15*sin(k), (h-2.6)*k/6.0, 0))
		radii.append(0.38-0.2*k/6.0)
	tube("Wood", pts, radii, 9, Color(0.24, 0.2, 0.15))
	for k in range(11):
		var a := TAU*k/11.0+rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(a), 0, sin(a))
		var foot := out*rng.randf_range(2.2, 3.6)+Vector3.DOWN*0.5
		var top := base+out*0.25+Vector3.UP*rng.randf_range(0.0, 1.0)
		# v9 (owner: mangroves looked like they float): each prop root arches out from the trunk and curves
		# down into the mud (its tip sunk 0.9 m), a smooth bow instead of a bent stick, thicker where it leaves
		# the trunk. The same random draws as before.
		var bend := top+out*1.5+Vector3.UP*0.5
		var sunk := foot+Vector3.DOWN*0.4
		var bow: Array = []
		var bow_r: Array = []
		for j in range(7):
			var t := j/6.0
			bow.append(top.lerp(bend, t).lerp(bend.lerp(sunk, t), t))
			bow_r.append(lerpf(0.16, 0.08, t))
		tube("Wood", bow, bow_r, 6, Color(0.27, 0.22, 0.17))
	var trunk_pts: Array = [Vector3.ZERO]
	var trunk_r: Array = [0.4]
	trunk_pts.append_array(pts)
	trunk_r.append_array(radii)
	record_trunk(trunk_pts, trunk_r, h)
	for k in range(8):
		var p := Vector3(rng.randf_range(-3, 3), h*rng.randf_range(0.75, 1.0), rng.randf_range(-3, 3))
		cluster(p, 2.0, 30, 0.3, GREEN.lightened(0.08), 0.3)

func tree_strangler_fig() -> void:
	var h := 24.0
	var strands := 20  # v9: more, thicker strands, so no deep dark crevices show between them
	for k in range(strands):
		var a := TAU*k/strands
		var pts: Array = []
		var radii: Array = []
		for j in range(11):
			var t := j/10.0
			var twist := a+t*2.2*(1.0 if k%2 == 0 else -1.0)
			var r := lerpf(2.0, 0.9, t)
			pts.append(Vector3(cos(twist)*r, t*h*0.8, sin(twist)*r))
			radii.append(lerpf(0.36, 0.19, t))
		tube("Wood", pts, radii, 6, Color(0.3, 0.26, 0.2))
	var core := [Vector3.ZERO, Vector3(0, h*0.8, 0), Vector3(0, h, 0)]
	record_trunk(core, [2.0, 0.9, 0.6], h)
	buttresses(6, 4.0, 3.0, 2.0, Color(0.3, 0.26, 0.2))
	for k in range(10):
		var a := TAU*k/10.0
		var dir := Vector3(cos(a), rng.randf_range(0.15, 0.35), sin(a)).normalized()
		var pts := limb(Vector3(0, h*rng.randf_range(0.72, 0.85), 0)+dir*0.8, dir, rng.randf_range(7, 10), 0.4, Color(0.3, 0.26, 0.2), GREEN.lightened(0.04), 5, 2.6, 0.5, 0.15)
		record_branch(pts, 0.4, h)
	# v9 (owner: no hollow trees): a solid trunk inside the strangling roots, just under the ring of strands,
	# so the roots read as wrapped tightly round one solid tree (no dark gaps or empty middle). Built last so
	# the random draws above (the crown and branches) stay as they were.
	var core_pts: Array = []
	var core_r: Array = []
	for j in range(9):
		var t := j/8.0
		core_pts.append(Vector3(0, -0.4+t*(h*0.86+0.4), 0))
		core_r.append(lerpf(2.0, 0.9, t) if t < 0.93 else 0.62)
	tube("Wood", core_pts, core_r, 14, Color(0.3, 0.26, 0.2))
	moss_on(core_pts, core_r, 0.0, 0.35, 0.03)

func tree_fern(h: float, fronds: int, rough: bool) -> void:
	var pts: Array = []
	var radii: Array = []
	for k in range(7):
		pts.append(Vector3(0.25*sin(k*0.7), h*k/6.0, 0.1*k))
		radii.append(0.22 if rough else 0.15)
	tube("Wood", pts, radii, 8, Color(0.2, 0.15, 0.1) if rough else Color(0.18, 0.2, 0.1), 0.6 if rough else 0.2)
	record_trunk(pts, radii, h)
	var top: Vector3 = pts.back()
	for k in range(fronds):
		var b := TAU*k/fronds
		frond(top, Vector3(cos(b), rng.randf_range(0.2, 0.6), sin(b)).normalized(), h*0.55, 20, 0.6, Color(0.05, 0.21, 0.1), 0.6)

func tree_tall_tree_fern() -> void:
	tree_fern(6.5, 14, false)

func tree_rough_tree_fern() -> void:
	tree_fern(4.5, 12, true)

func bamboo(h: float, culms: int, color: Color) -> void:
	for k in range(culms):
		var a := rng.randf()*TAU
		var base := Vector3(cos(a), 0, sin(a))*rng.randf_range(0.0, 1.2)
		var lean := Vector3(cos(a), 0, sin(a))*rng.randf_range(0.03, 0.12)
		var tall := h*rng.randf_range(0.7, 1.05)
		var pts: Array = []
		var radii: Array = []
		for j in range(7):
			var t := j/6.0
			pts.append(base+lean*tall*t*t+Vector3.UP*tall*t)
			radii.append(0.07-0.03*t)
		tube("Culm", pts, radii, 6, color.lightened(rng.randf_range(-0.08, 0.08)))
		for j in range(3, 7):
			cluster(pts[j], 0.5, 3, 0.22, Color(0.08, 0.24, 0.07))  # leafy sprays along the upper culm
	record_trunk([Vector3.ZERO, Vector3(0, h, 0)], [1.0, 0.6], h)

func tree_golden_bamboo() -> void:
	bamboo(12.0, 14, Color(0.45, 0.42, 0.12))

func tree_black_bamboo() -> void:
	bamboo(9.0, 12, Color(0.08, 0.08, 0.06))

# A giant mossy root arching over a trail or stream: 14 m span, 6 m high, walk under it.
func tree_arch_root() -> void:
	var pts: Array = []
	var radii: Array = []
	for k in range(13):
		var t := k/12.0
		pts.append(Vector3((t-0.5)*14.0, sin(PI*t)*6.0-0.6, 0.6*sin(t*5.0)))
		radii.append(0.9-0.25*sin(PI*t))
	tube("Wood", pts, radii, 10, BARK)
	moss_on(pts, radii, 0.05, 0.95, 0.08)
	for end in [0, 12]:
		for k in range(4):
			var a := rng.randf()*TAU
			var root_foot: Vector3 = pts[end]+Vector3(cos(a), 0, sin(a))*rng.randf_range(1.2, 2.4)+Vector3.DOWN*0.5
			tube("Wood", [pts[end]+Vector3.UP*0.8, root_foot], [0.35, 0.18], 6, BARK)
	for k in range(4, 9):
		frond(pts[k]+Vector3.UP*radii[k], Vector3(rng.randf_range(-1, 1), 0.6, rng.randf_range(-1, 1)).normalized(), 1.2, 10, 0.4, Color(0.06, 0.23, 0.08), 0.4)
		curtain(pts[k]+Vector3.DOWN*radii[k], 2.0, 3, MOSS)
	record_trunk([Vector3.ZERO, Vector3(0, 6.0, 0)], [0.9, 0.7], 6.0)

# ---- plants -------------------------------------------------------------------------------------------
func rosette(count: int, length: float, width: float, rise: float, color: Color, droop := 0.4, name := "Foliage", stalk := 0.0) -> void:
	for k in range(count):
		var a := k*2.399+rng.randf_range(-0.2, 0.2)
		var d: Vector3 = Vector3(cos(a), rise+rng.randf_range(-0.15, 0.15), sin(a)).normalized()
		var base := Vector3(0, stalk*rng.randf_range(0.5, 1.0), 0)
		if stalk > 0.0:
			tube("Wood", [Vector3.ZERO, base], [0.02, 0.015], 4, Color(0.15, 0.25, 0.08))
		leaf(base, d, length*rng.randf_range(0.8, 1.2), width, droop, color.lightened(rng.randf_range(-0.1, 0.1)), name)

func plant_split_leaf() -> void:
	rosette(9, 0.9, 0.7, 0.6, Color(0.04, 0.2, 0.08), 0.5, "Foliage", 0.9)

func plant_giant_elephant_ear() -> void:
	rosette(7, 1.4, 1.0, 0.8, Color(0.06, 0.22, 0.09), 0.6, "Foliage", 1.3)

func plant_nest_fern() -> void:
	rosette(18, 1.1, 0.22, 0.75, Color(0.1, 0.28, 0.06), 0.5)

func plant_lace_fern() -> void:
	for k in range(9):
		var a := k*2.399
		frond(Vector3.ZERO, Vector3(cos(a), 0.7, sin(a)).normalized(), 0.9, 14, 0.25, Color(0.06, 0.24, 0.09), 0.5)

func plant_tall_sword_fern() -> void:
	for k in range(11):
		var a := k*2.399
		frond(Vector3.ZERO, Vector3(cos(a), 1.6, sin(a)).normalized(), 1.5, 16, 0.3, Color(0.05, 0.2, 0.07), 0.25)

func plant_tiger_leaf() -> void:
	for k in range(10):
		var a := k*2.399
		var d: Vector3 = Vector3(cos(a), 0.9, sin(a)).normalized()
		var tone := Color(0.55, 0.1, 0.05).lerp(Color(0.6, 0.45, 0.05), float(k%3)/2.0)
		tube("Wood", [Vector3.ZERO, Vector3(0, 0.4+0.06*k, 0)], [0.02, 0.012], 4, Color(0.3, 0.1, 0.05))
		leaf(Vector3(0, 0.4+0.06*k, 0), d, 0.55, 0.2, 0.3, tone)

func plant_pink_plume_grass() -> void:
	for k in range(22):
		var a := rng.randf()*TAU
		var d: Vector3 = Vector3(cos(a)*0.3, 1.0, sin(a)*0.3).normalized()
		leaf(Vector3(cos(a), 0, sin(a))*0.15, d, rng.randf_range(0.9, 1.4), 0.07, 0.2, Color(0.12, 0.28, 0.06))
		leaf(d*1.0+Vector3(cos(a), 0, sin(a))*0.15, (d+Vector3(cos(a), 0, sin(a))*0.4).normalized(), 0.45, 0.12, 0.3, Color(0.6, 0.18, 0.4), "Petals")

func plant_violet_spike() -> void:
	rosette(26, 0.75, 0.08, 0.55, Color(0.22, 0.12, 0.45), 0.1)
	rosette(8, 0.35, 0.06, 0.9, Color(0.45, 0.3, 0.85), 0.0, "Petals")

func plant_cup_bromeliad() -> void:
	rosette(16, 0.6, 0.16, 0.45, Color(0.1, 0.25, 0.08), 0.35)
	rosette(7, 0.28, 0.12, 0.75, Color(0.75, 0.08, 0.1), 0.1, "Petals")

func plant_lobster_claw() -> void:
	var top := Vector3(0, 1.5, 0)
	tube("Wood", [Vector3.ZERO, Vector3(0.05, 0.8, 0), top], [0.03, 0.025, 0.015], 5, Color(0.12, 0.25, 0.07))
	rosette(6, 1.1, 0.35, 0.8, Color(0.05, 0.22, 0.08), 0.5)
	for k in range(7):
		var p := top+Vector3(0.1*sin(k*2.0), -0.14*k, 0.1*cos(k*2.0))
		leaf(p, Vector3(sin(k*1.7), 0.35, cos(k*1.7)).normalized(), 0.22, 0.08, 0.2, Color(0.85, 0.15, 0.05).lerp(Color(0.9, 0.7, 0.1), float(k%2)), "Petals")

func plant_moss_mound() -> void:
	var s := surf("Moss")
	var rings := 6
	var segs := 12
	var prev := PackedInt32Array()
	for j in range(rings+1):
		var t := float(j)/rings
		var row := PackedInt32Array()
		for k in range(segs+1):
			var a := TAU*k/segs
			var r := cos(t*PI*0.5)*1.0*(0.85+0.15*sin(a*3.0))
			var p := Vector3(cos(a)*r, sin(t*PI*0.5)*0.45-0.05, sin(a)*r)
			row.append(s.add(p, p.normalized(), Color(0.3, 0.45, 0.15)))
		if j > 0:
			for k in range(segs):
				s.tri(prev[k], prev[k+1], row[k+1])
				s.tri(prev[k], row[k+1], row[k])
		prev = row
	rosette(12, 0.25, 0.08, 0.7, Color(0.12, 0.3, 0.07), 0.3)

func plant_creeping_carpet() -> void:
	for k in range(40):
		var p := Vector3(rng.randf_range(-1.2, 1.2), 0.02, rng.randf_range(-1.2, 1.2))
		var a := rng.randf()*TAU
		leaf(p, Vector3(cos(a), 0.25, sin(a)).normalized(), 0.18, 0.12, 0.2, Color(0.08, 0.26, 0.08))

func plant_mossy_stump() -> void:
	var pts := [Vector3.ZERO, Vector3(0, 0.6, 0), Vector3(0.05, 1.1, 0.02)]
	tube("Wood", pts, [0.55, 0.48, 0.44], 10, BARK, 0.5)
	moss_on(pts, [0.55, 0.48, 0.44], 0.0, 1.0, 0.03)
	for k in range(5):
		shelf(Vector3(0, 0.3+k*0.15, 0)+Vector3(cos(k*2.0), 0, sin(k*2.0))*0.5, Vector3(cos(k*2.0), 0, sin(k*2.0)), 0.18, Color(0.7, 0.45, 0.2))

func plant_bracket_mushrooms() -> void:
	var s := surf("Cap")
	for k in range(9):
		var p := Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))
		var tall := rng.randf_range(0.08, 0.28)
		tube("Wood", [p, p+Vector3.UP*tall], [0.025, 0.02], 5, Color(0.8, 0.75, 0.65))
		var cap_r := rng.randf_range(0.06, 0.16)
		var centre := s.add(p+Vector3.UP*(tall+cap_r*0.4), Vector3.UP, Color(0.75, 0.35, 0.12))
		var ring := PackedInt32Array()
		for j in range(9):
			var a := TAU*j/8.0
			ring.append(s.add(p+Vector3.UP*tall+Vector3(cos(a), 0, sin(a))*cap_r, Vector3(cos(a), 0.5, sin(a)), Color(0.6, 0.28, 0.1)))
		for j in range(8):
			s.tri(centre, ring[j], ring[j+1])

func plant_pitcher_plant() -> void:
	rosette(8, 0.4, 0.14, 0.3, Color(0.12, 0.28, 0.08), 0.4)
	for k in range(5):
		var a := k*1.26
		var base := Vector3(cos(a), 0, sin(a))*0.3
		var pts := [base, base+Vector3(0, 0.15, 0), base+Vector3(0.02, 0.32, 0)]
		tube("Petals", pts, [0.04, 0.06, 0.055], 7, Color(0.45, 0.12, 0.16))

func plant_reed_clump() -> void:
	for k in range(30):
		var a := rng.randf()*TAU
		var d: Vector3 = Vector3(cos(a)*0.15, 1.0, sin(a)*0.15).normalized()
		leaf(Vector3(cos(a), 0, sin(a))*rng.randf_range(0.0, 0.35), d, rng.randf_range(1.2, 2.0), 0.05, 0.15, Color(0.14, 0.3, 0.08))

func plant_water_fern() -> void:
	for k in range(8):
		var a := k*2.399
		frond(Vector3.ZERO, Vector3(cos(a), 0.35, sin(a)).normalized(), 0.7, 12, 0.2, Color(0.08, 0.26, 0.12), 0.3)

func plant_shallows_anemone() -> void:
	var pts := [Vector3.ZERO, Vector3(0, 0.5, 0), Vector3(0, 0.9, 0)]
	tube("Wood", pts, [0.3, 0.26, 0.34], 9, Color(0.45, 0.28, 0.15), 0.3)
	for k in range(26):
		var a := k*2.399
		var d: Vector3 = Vector3(cos(a), rng.randf_range(0.4, 1.3), sin(a)).normalized()
		leaf(Vector3(0, 0.88, 0)+Vector3(cos(a), 0, sin(a))*0.2, d, rng.randf_range(0.5, 0.9), 0.07, 0.35, Color(0.95, 0.35, 0.12).lerp(Color(1.0, 0.6, 0.3), rng.randf()), "Petals")

func plant_bank_shrub() -> void:
	for k in range(6):
		var a := k*1.05+rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0.7, sin(a)).normalized()
		var pts: Array = []
		for j in range(4):
			var t := j/3.0
			pts.append(dir*2.0*t+Vector3.DOWN*0.8*t*t)
		tube("Wood", pts, [0.05, 0.04, 0.03, 0.015], 5, Color(0.2, 0.16, 0.1))
		for j in range(1, 4):
			cluster(pts[j], 0.5, 12, 0.22, GREEN.lightened(0.1))

func plant_star_lily() -> void:
	for k in range(5):
		var a := k*1.3
		leaf(Vector3(cos(a), 0, sin(a))*0.3, Vector3(cos(a), 0.05, sin(a)), 0.45, 0.4, 0.0, Color(0.06, 0.22, 0.09))
	var top := Vector3(0, 0.35, 0)
	tube("Wood", [Vector3.ZERO, top], [0.015, 0.012], 4, Color(0.1, 0.25, 0.08))
	for k in range(8):
		var a := TAU*k/8.0
		leaf(top, Vector3(cos(a), 0.5, sin(a)).normalized(), 0.18, 0.07, 0.1, Color(0.95, 0.85, 0.95).lerp(Color(0.8, 0.4, 0.8), float(k%2)), "Petals")

# ---- v9 giants (owner: new giant forms that frame the view) ------------------------------------------
# A great limb: thick and nearly level, rising a little and drooping at the end, with moss along its top,
# leafy clusters on its outer half and curtains of aerial roots hanging from it. Five points (the skeleton
# format), recorded for collision.
func great_limb(start: Vector3, dir: Vector3, length: float, radius: float, h: float, leaves: Color, curtains: int) -> Array:
	var pts: Array = []
	var radii: Array = []
	for k in range(5):
		var t := k/4.0
		pts.append(start+dir*length*t+Vector3.UP*length*(0.12*t-0.16*t*t))
		radii.append(radius*(1.0-0.7*t))
	tube("Wood", pts, radii, 9, BARK)
	moss_on(pts, radii, 0.0, 0.85, 0.05)
	record_branch(pts, radius, h)
	for k in range(4):
		var t := rng.randf_range(0.45, 1.0)
		cluster(along_path(pts, t)+Vector3.UP*0.6, 3.2, 30, 0.62, leaves)
	for k in range(curtains):
		curtain(along_path(pts, rng.randf_range(0.3, 0.9)), rng.randf_range(4.0, 8.0), 6, MOSS)
	return pts

# Great Limb Giant: a broad trunk with five or six massive limbs spreading almost level from 9-14 m, so its
# crown roofs a wide clearing; buttresses and moss at the foot.
func tree_great_limb_giant() -> void:
	var h := 34.0
	var t: Array = trunk(h, 2.4, 0.8, Vector3(0.03, 0, 0.02), BARK, 0.55, 14)
	buttresses(8, 6.0, 6.5, 2.4, BARK)
	moss_on(t[0], t[1], 0.0, 0.6, 0.07)
	var count := rng.randi_range(5, 6)
	for k in range(count):
		var a := TAU*k/count+rng.randf_range(-0.25, 0.25)
		var y := rng.randf_range(9.0, 14.0)
		great_limb(along(t[0], y), Vector3(cos(a), 0.08, sin(a)).normalized(), rng.randf_range(15.0, 21.0), 0.95, h, GREEN, 2)
	for k in range(5):
		var a := rng.randf()*TAU
		var pts := limb(along(t[0], h*rng.randf_range(0.7, 0.9)), Vector3(cos(a), 0.4, sin(a)).normalized(), rng.randf_range(7, 10), 0.5, BARK, GREEN, 5, 2.8, 0.62, 0.2)
		record_branch(pts, 0.5, h)
	cluster(Vector3(0, h, 0), 6.5, 80, 0.62, GREEN)

# Banyan Arch: a trunk with long limbs whose prop roots drop to the ground, standing as arches round it.
func tree_banyan_arch() -> void:
	var h := 26.0
	var t: Array = trunk(h, 1.9, 0.7, Vector3(-0.02, 0, 0.04), BARK.lightened(0.04), 0.4, 12)
	moss_on(t[0], t[1], 0.0, 0.5, 0.05)
	var count := rng.randi_range(6, 8)
	for k in range(count):
		var a := TAU*k/count+rng.randf_range(-0.2, 0.2)
		var y := rng.randf_range(8.0, 13.0)
		var pts := great_limb(along(t[0], y), Vector3(cos(a), 0.05, sin(a)).normalized(), rng.randf_range(10.0, 15.0), 0.7, h, GREEN, 1)
		# Two prop roots from each limb down to the ground: thick at the foot, a slight bow.
		for j in range(2):
			var top: Vector3 = along_path(pts, rng.randf_range(0.45, 0.9))
			var foot := Vector3(top.x+rng.randf_range(-0.6, 0.6), -0.3, top.z+rng.randf_range(-0.6, 0.6))
			var bow := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
			var root: Array = []
			for i in range(5):
				var s := i/4.0
				root.append(top.lerp(foot, s)+bow*sin(PI*s))
			tube("Wood", root, [0.16, 0.2, 0.24, 0.3, 0.42], 7, BARK.darkened(0.05))
			moss_on(root, [0.16, 0.2, 0.24, 0.3, 0.42], 0.55, 1.0, 0.04)
			record_branch([root[4], root[3], root[2], root[1], root[0]], 0.42, h)
	cluster(Vector3(0, h, 0), 7.0, 90, 0.5, GREEN.lightened(0.05))

# Leaning Giant: a big trunk leaning well over, with one long low limb reaching out across the ground.
func tree_leaning_giant() -> void:
	var h := 30.0
	var t: Array = trunk(h, 2.0, 0.7, Vector3(0.32, 0, 0.08), BARK, 0.5, 14)
	buttresses(6, 5.0, 5.0, 2.0, BARK)
	moss_on(t[0], t[1], 0.0, 0.85, 0.07)
	great_limb(along(t[0], 7.0), Vector3(-0.95, 0.02, 0.3).normalized(), 18.0, 0.85, h, GREEN, 3)
	for k in range(7):
		var a := rng.randf()*TAU
		var pts := limb(along(t[0], h*rng.randf_range(0.55, 0.9)), Vector3(cos(a), 0.25, sin(a)).normalized(), rng.randf_range(8, 12), 0.5, BARK, GREEN, 5, 2.8, 0.55, 0.15)
		record_branch(pts, 0.5, h)
		curtain(pts[3], rng.randf_range(3.0, 6.0), 4, MOSS)
	cluster(along(t[0], h)+Vector3.UP*1.0, 6.0, 70, 0.55, GREEN)
