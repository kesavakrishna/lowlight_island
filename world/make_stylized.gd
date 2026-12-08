extends SceneTree
# The Verdant set (owner, 4 December 2026: "make beautiful trees, plants, rocks and pebbles in the art direction of
# the models I like": Pink Bract Plant, Heliconia Clump, Split-Leaf Monstera, the tree ferns). Their look: broad,
# solid, gently folded leaves with a pale midrib and chevron veins (one shared grey vein texture tinted by vertex
# colour), clean silhouettes, soft matte colour from a darker base to a lighter tip, crowns built of rounded pads of
# such leaves, smooth tapered trunks with the shared bark. No thin twigs, no needles, no sprays of tiny leaves.
#   engine/Godot_console.exe --headless --path . --script world/make_stylized.gd [-- Name ...]
# Writes flora/<Name>.res; trees also flora/<Name> distant.res and flora/<Name>.skeleton.json (island format: the
# first surface is the woody one, trunk and branches recorded for collision and climbing). Shrubs get a
# "<Name> - spreading" twin (the island's shrub spacing swaps between the two).

const TREES := ["Canopy Monarch", "Parasol Tree", "Cloud Puff Tree", "Tiered Glade Tree", "Twin Fig", "Blossom Tree",
	"Fan Crown Palm", "Broadleaf Tree Fern", "Young Monarch"]
const PLANTS := ["Broad Banana", "Taro Heart", "Spoon Rosette", "Velvet Calathea", "Paddle Ginger", "Bird of Paradise",
	"Sunset Heliconia", "Broadleaf Fern", "Leaf Mound", "Meadow Tuft", "Tall Tuft", "Lush Grass Patch",
	"Round Boulder A", "Round Boulder B", "Round Boulder C", "Flat Slab", "Pebble Scatter", "Cobble Cluster"]
const SHRUBS := ["Laurel Bush", "Croton Bush", "Blossom Bush", "Dome Shrub"]

var rng := RandomNumberGenerator.new()
var surfaces := {}
var distant := false
var spreading := false
var skeleton := {}
var materials := {}

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	func add(p: Vector3, normal: Vector3, color: Color, a: Vector2) -> int:
		v.append(p)
		n.append(normal)
		c.append(color)
		uv.append(a)
		return v.size()-1
	func tri(a: int, b: int, d: int) -> void:
		idx.append_array(PackedInt32Array([a, b, d]))

func _initialize() -> void:
	make_materials()
	var only := OS.get_cmdline_user_args()
	var made := 0
	for name in TREES:
		if not only.is_empty() and not name in only:
			continue
		for far in [false, true]:
			distant = far
			begin(name)
			call("tree_"+name.to_snake_case())
			save(name+(" distant" if far else ""))
			if not far:
				var file := FileAccess.open("res://flora/%s.skeleton.json" % name, FileAccess.WRITE)
				file.store_string(JSON.stringify(skeleton))
				file.close()
		made += 1
	for name in PLANTS:
		if not only.is_empty() and not name in only:
			continue
		distant = false
		begin(name)
		call("plant_"+name.to_snake_case())
		save(name)
		made += 1
	for name in SHRUBS:
		if not only.is_empty() and not name in only:
			continue
		for wide in [false, true]:
			distant = false
			spreading = wide
			begin(name+(" - spreading" if wide else ""))
			call("shrub_"+name.to_snake_case())
			save(name+(" - spreading" if wide else ""))
		spreading = false
		made += 1
	print("verdant: made %d models" % made)
	quit()

func begin(name: String) -> void:
	rng.seed = hash(name.trim_suffix(" - spreading"))+(7 if spreading else 0)
	surfaces.clear()
	skeleton = {"height": 0.0, "trunk": [], "trunkRadii": [], "branches": []}

# ---- materials ---------------------------------------------------------------------------------------------
# StandardMaterial3D like the hand-made set's (world/nature.gd turns them into the shared plant materials).
func make_materials() -> void:
	var tex := {"Foliage": "leaf", "Wood": "bark", "Rock": "rock", "Moss": "moss"}
	for name in ["Wood", "Rib", "Foliage", "Petals", "Rock", "Moss"]:
		var m := StandardMaterial3D.new()
		m.resource_name = name
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.9
		if tex.has(name):
			m.albedo_texture = load("res://flora/style/%s.res" % tex[name])
		if name in ["Foliage", "Petals", "Rib"]:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		materials[name] = m

func surf(name: String) -> Surf:
	if not surfaces.has(name):
		surfaces[name] = Surf.new()
	return surfaces[name]

func save(name: String) -> void:
	var mesh := ArrayMesh.new()
	for key in ["Wood", "Rock", "Rib", "Moss", "Foliage", "Petals"]:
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
		# Colours here are picked by eye as display colours; the hand-made set stores them about a 1.8 power
		# darker and richer (its leaves 0.07, 0.23, 0.08), which is what the plant shader expects.
		var tones := PackedColorArray()
		for c in s.c:
			tones.append(Color(pow(c.r, 1.8), pow(c.g, 1.8), pow(c.b, 1.8), 1.0))
		arrays[Mesh.ARRAY_COLOR] = tones
		arrays[Mesh.ARRAY_TEX_UV] = s.uv
		arrays[Mesh.ARRAY_INDEX] = s.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1, materials[key])
		mesh.surface_set_name(mesh.get_surface_count()-1, key)
	mesh.resource_name = name
	ResourceSaver.save(mesh, "res://flora/%s.res" % name)

# ---- the leaf --------------------------------------------------------------------------------------------
# One broad leaf blade. `dir` is where it points from its base, `up` the side its face turns to. Options:
#   shape: "ovate" (default), "lance", "strap", "heart", "paddle", "round", "spoon"
#   fold: how far the halves rise from the midrib (x width), cup: edges curling down, droop: radians the tip bends
#   down, twist: radians the blade turns along its length, tear: 0-1 chance of a split at each row (banana leaves)
#   base/tip: colours, soft: a direction the normals lean toward (crowns shade as one soft mass), rows: segments.
func blade(base: Vector3, dir: Vector3, up: Vector3, length: float, width: float, o := {}) -> void:
	var s := surf(String(o.get("surface", "Foliage")))
	var shape: String = o.get("shape", "ovate")
	var fold: float = o.get("fold", 0.16)
	var cup: float = o.get("cup", 0.08)
	var droop: float = o.get("droop", 0.5)
	var twist: float = o.get("twist", 0.0)
	var tear: float = o.get("tear", 0.0)
	var base_col: Color = o.get("base", Color(0.18, 0.36, 0.16))
	var tip_col: Color = o.get("tip", Color(0.36, 0.58, 0.26))
	var soft: Vector3 = o.get("soft", Vector3.ZERO)
	var soft_amount: float = o.get("soft_amount", 0.45)
	var rows: int = o.get("rows", 6)
	var cols: Array = [-1.0, -0.5, 0.0, 0.5, 1.0]
	if distant:
		rows = maxi(2, rows/2)
		cols = [-1.0, 0.0, 1.0]
	var d := dir.normalized()
	var side := d.cross(up)
	if side.length_squared() < 1e-4:
		side = d.cross(Vector3.RIGHT)
	side = side.normalized()
	var face := side.cross(d).normalized()
	if face.dot(up) < 0.0:
		face = -face
		side = -side
	var hue := rng.randf_range(-0.04, 0.04)
	var light := rng.randf_range(0.92, 1.08)
	var grid: Array = []
	var p := base
	var step := length/rows
	for r in range(rows+1):
		var t := float(r)/rows
		var w := width*leaf_width(shape, t)*0.5
		var bend := -droop*pow(t, 1.4)
		var rd := d.rotated(side, bend)
		var rs := side.rotated(rd, twist*t)
		var rf := rs.cross(rd).normalized()
		if rf.dot(face) < 0.0:
			rf = -rf
		if r > 0:
			p += d.rotated(side, -droop*pow(t-0.5/rows, 1.4))*step
		var row := PackedInt32Array()
		for u: float in cols:
			var lift := rf*(fold*absf(u)-cup*u*u)*w*2.0
			var col := base_col.lerp(tip_col, pow(t, 0.8))
			var shade := (1.0+0.06*absf(u)-(0.05 if absf(u) < 0.1 else 0.0))*light
			col = Color(clampf(col.r*shade+hue, 0, 1), clampf(col.g*shade, 0, 1), clampf(col.b*shade-hue*0.5, 0, 1))
			row.append(s.add(p+rs*u*w+lift, rf, col, Vector2(0.5+0.5*u, 1.0-t)))
		grid.append(row)
	for r in range(rows):
		var split_left := tear > 0.0 and r > 0 and r < rows-1 and rng.randf() < tear
		var split_right := tear > 0.0 and r > 0 and r < rows-1 and rng.randf() < tear
		for k in range(cols.size()-1):
			var a: int = grid[r][k]
			var b: int = grid[r][k+1]
			var c: int = grid[r+1][k+1]
			var e: int = grid[r+1][k]
			if split_left and k == 0 or split_right and k == cols.size()-2:
				# a tear: the outer strip of this row is a separate flap, slightly apart
				var gap := (s.v[c]-s.v[b]).normalized()*0.0
				s.v[a] += gap
			s.tri(a, b, c)
			s.tri(a, c, e)
			var fn := (s.v[b]-s.v[a]).cross(s.v[c]-s.v[a])
			if fn.dot(face) < 0.0:
				fn = -fn
			for i in [a, b, c, e]:
				s.n[i] += fn.normalized()
	if soft != Vector3.ZERO:
		for row in grid:
			for i: int in row:
				s.n[i] = s.n[i].normalized().lerp(soft.normalized(), soft_amount)
	if tear > 0.0:
		_tear_slits(s, grid, cols.size(), tear)

# Cuts slits into a blade from the edge toward the midrib (banana and monstera leaves): moves alternate edge
# vertices of the outer column inward a little, so the strips read as separate flaps.
func _tear_slits(s: Surf, grid: Array, ncols: int, tear: float) -> void:
	for r in range(1, grid.size()-1):
		if rng.randf() > tear:
			continue
		var outer: int = grid[r][0] if rng.randf() < 0.5 else grid[r][ncols-1]
		var inner: int = grid[r][1] if outer == grid[r][0] else grid[r][ncols-2]
		s.v[outer] = s.v[outer].lerp(s.v[inner], 0.55)

func leaf_width(shape: String, t: float) -> float:
	match shape:
		"lance":
			return pow(sin(PI*clampf(t, 0.0, 1.0)), 0.75)*(1.0-0.35*t)
		"strap":
			return smoothstep(0.0, 0.12, t)*(1.0-pow(t, 3.0))
		"heart":
			if t < 0.3:
				return 0.55+1.5*t
			return 1.0*pow(1.0-(t-0.3)/0.7, 0.8)
		"paddle":
			return smoothstep(0.0, 0.18, t)*sqrt(maxf(1.0-pow(maxf(t-0.5, 0.0)/0.5, 2.0), 0.0))
		"round":
			return sqrt(maxf(1.0-pow(2.0*t-1.0, 2.0), 0.0))
		"spoon":
			return lerpf(0.35, 1.0, smoothstep(0.0, 0.55, t))*sqrt(maxf(1.0-pow(maxf(t-0.6, 0.0)/0.4, 2.0), 0.0))
		"grass":
			return (1.0-pow(t, 1.6))*lerpf(0.8, 1.0, smoothstep(0.0, 0.2, t))
	# ovate
	return pow(sin(PI*pow(clampf(t, 0.0, 1.0), 0.8)), 0.85)

# ---- stems and trunks ------------------------------------------------------------------------------------
# A smooth tube through `pts` with `radii` (the bark's UV wraps once per ~0.7 m of girth and runs up the length).
func tube(name: String, pts: Array, radii: Array, sides: int, color: Color, top_color := Color(-1, 0, 0)) -> void:
	var s := surf(name)
	if distant:
		sides = maxi(4, sides/2)
	else:
		var smooth := smooth_path(pts, radii)
		pts = smooth[0]
		radii = smooth[1]
	if top_color.r < 0.0:
		top_color = color.lightened(0.12)
	var last := PackedInt32Array()
	var side := Vector3.ZERO
	var run := 0.0
	var wraps := maxf(1.0, roundf(TAU*float(radii[0])/0.9))
	for j in range(pts.size()):
		var a: Vector3 = pts[mini(j+1, pts.size()-1)]-pts[maxi(j-1, 0)]
		var axis := a.normalized()
		if j == 0:
			side = axis.cross(Vector3(0.31, 0.12, 0.94)).normalized()
			if side.length_squared() < 0.01:
				side = axis.cross(Vector3.RIGHT).normalized()
		var w := axis.cross(side).normalized()
		side = w.cross(axis).normalized()
		if j > 0:
			run += (pts[j]-pts[j-1]).length()
		var t := float(j)/maxf(pts.size()-1, 1)
		var row := PackedInt32Array()
		for k in range(sides+1):
			var ang := TAU*k/sides
			var out := side*cos(ang)+w*sin(ang)
			var shade := 0.9+0.1*sin(ang*2.0+float(j))
			var col := color.lerp(top_color, t)
			row.append(s.add(pts[j]+out*float(radii[j]), out, Color(col.r*shade, col.g*shade, col.b*shade), Vector2(float(k)/sides*wraps, run/1.4)))
		if j > 0:
			for k in range(sides):
				s.tri(last[k], last[k+1], row[k+1])
				s.tri(last[k], row[k+1], row[k])
		last = row

func smooth_path(pts: Array, radii: Array) -> Array:
	var out_p: Array = []
	var out_r: Array = []
	for j in range(pts.size()-1):
		var a: Vector3 = pts[maxi(j-1, 0)]
		var b: Vector3 = pts[j]
		var c: Vector3 = pts[j+1]
		var d: Vector3 = pts[mini(j+2, pts.size()-1)]
		var steps := clampi(ceili(b.distance_to(c)/0.4), 1, 5)
		for k in range(steps):
			var t := float(k)/steps
			out_p.append(0.5*((2.0*b)+(-a+c)*t+(2.0*a-5.0*b+4.0*c-d)*t*t+(-a+3.0*b-3.0*c+d)*t*t*t))
			out_r.append(lerpf(float(radii[j]), float(radii[j+1]), t))
	out_p.append(pts.back())
	out_r.append(radii.back())
	return [out_p, out_r]

# A curve from `start` along `dir`, bending by `bend` (added t^2), in `n` steps.
func curve(start: Vector3, dir: Vector3, length: float, bend: Vector3, n := 4) -> Array:
	var pts: Array = []
	for k in range(n+1):
		var t := float(k)/n
		pts.append(start+dir.normalized()*length*t+bend*t*t)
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

# A limb for climbing: five points from its base, radius tapering to a quarter (the island's footing format).
func record_branch(pts: Array, radius: float) -> void:
	if distant:
		return
	var p: Array = []
	var r: Array = []
	for k in [0, 1, 3, 4]:
		var q: Vector3 = pts[k]
		p.append([q.x, q.y, q.z])
		r.append(radius*(1.0-0.75*k/4.0))
	skeleton.branches.append({"points": p, "radii": r, "t": float(pts[0].y)/maxf(float(skeleton.height), 1.0)})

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

# A trunk from the ground: gentle sway, flared foot, recorded for collision. Returns [points, radii].
func trunk(height: float, base_r: float, top_r: float, lean: Vector3, color: Color, steps := 8) -> Array:
	var pts: Array = []
	var radii: Array = []
	var phase := rng.randf()*TAU
	var sway := height*rng.randf_range(0.01, 0.025)
	for k in range(steps+1):
		var t := float(k)/steps
		var wob := Vector3(sin(t*4.0+phase)-sin(phase), 0.0, cos(t*3.1+phase)-cos(phase))*sway
		pts.append(Vector3(lean.x*t*t*height, t*height, lean.z*t*t*height)+wob)
		radii.append(lerpf(base_r, top_r, pow(t, 0.6))*(1.0+0.5*pow(1.0-t, 6.0)))
	tube("Wood", pts, radii, 12, color, color.lightened(0.1))
	record_trunk(pts, radii, height)
	return [pts, radii]

# Root flares: short, broad, half-buried tubes leaning out from the foot (smooth, like the hand-made figs).
func root_flare(base_r: float, count: int, color: Color, at := Vector3.ZERO) -> void:
	for k in range(count):
		var a := TAU*k/count+rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var reach := base_r*rng.randf_range(2.0, 3.0)
		var pts := [at+d*base_r*0.2+Vector3.UP*base_r*rng.randf_range(1.2, 1.8), at+d*base_r*1.0+Vector3.UP*base_r*0.45,
			at+d*reach*0.75+Vector3.UP*0.05, at+d*reach+Vector3.DOWN*0.3]
		tube("Wood", pts, [base_r*0.42, base_r*0.34, base_r*0.18, 0.05], 7, color.darkened(0.12), color)

# ---- crowns ----------------------------------------------------------------------------------------------
# A pad: a soft dome of broad leaves laid over each other like shingles (the hand-made crowns' clumps). Leaves
# sit on a half-ellipsoid round `center` facing `up`, each pointing down its slope and overlapping the next ring
# out, so the clump reads as one rounded cushion; lighter and warmer on top, darker at the rim and underneath.
# `flat` squashes the dome (umbrella and tiered crowns); `leaves` is how many cover it.
func pad(center: Vector3, up: Vector3, radius: float, leaves: int, base_col: Color, tip_col: Color, flat := 0.0, shape := "ovate") -> void:
	leaves = int(leaves*1.1)
	if distant:
		leaves = maxi(6, int(leaves*0.35))
	var u := up.normalized()
	var ref := u.cross(Vector3(0.37, 0.11, 0.92)).normalized()
	var spin := rng.randf()*TAU
	var tall := radius*lerpf(0.62, 0.28, flat)
	var leaf_len := radius*(0.95 if not distant else 1.2)
	for i in range(leaves):
		var f := (float(i)+0.5)/leaves
		# from the crest (f = 0) down to just below the rim (f = 1)
		var phi := lerpf(PI*0.5, -0.32, sqrt(f))
		var around := spin+2.39996*i
		var out := ref.rotated(u, around)
		var spot := center+out*cos(phi)*radius*0.72+u*sin(phi)*tall
		# the dome's normal there, and the way down its slope (outward at the crest)
		var n := (out*cos(phi)/maxf(radius, 0.01)+u*sin(phi)/maxf(tall, 0.01)).normalized()
		var down := (out-n*out.dot(n)).normalized()
		if down.length_squared() < 0.01:
			down = out
		var d := (down+out*0.35).normalized()
		var top := clampf(sin(phi)*0.5+0.5, 0.0, 1.0)
		var shade := lerpf(0.72, 1.12, top)*rng.randf_range(0.93, 1.07)
		var len := leaf_len*rng.randf_range(0.82, 1.12)*lerpf(1.0, 0.8, top)
		blade(spot-d*len*0.25, d, n, len, len*0.78, {"shape": shape, "fold": 0.12, "cup": 0.12, "droop": 0.3+0.25*(1.0-top),
			"base": base_col*shade, "tip": tip_col*shade, "soft": (n+u*0.5).normalized(), "soft_amount": 0.78, "rows": 4})

# A limb from `start` along `dir` that ends in a pad (and records itself for climbing when `climb`).
func limb_to_pad(start: Vector3, dir: Vector3, length: float, radius: float, rise: float, wood: Color, pad_r: float,
		leaves: int, a: Color, b: Color, climb := true, flat := 0.0) -> Vector3:
	var pts := curve(start, dir, length, Vector3.UP*rise*length, 4)
	tube("Wood", pts, [radius, radius*0.82, radius*0.62, radius*0.45, radius*0.3], 8, wood, wood.lightened(0.08))
	if climb:
		record_branch(pts, radius)
	var end: Vector3 = pts.back()
	pad(end+Vector3.UP*pad_r*0.15, Vector3.UP+dir.normalized()*0.25, pad_r, leaves, a, b, flat)
	# a smaller pad part-way along, so the crown reads as overlapping clumps rather than balls on sticks
	if length > 2.5:
		var mid: Vector3 = pts[2]
		var side := dir.cross(Vector3.UP).normalized()*(1.0 if rng.randf() < 0.5 else -1.0)
		pad(mid+side*pad_r*0.45+Vector3.UP*pad_r*0.35, Vector3.UP+side*0.4, pad_r*0.7, int(leaves*0.6), a, b, flat)
	return end

# ---- palettes (the hand-made set's greens: soft, a little blue in the shade, warm at the tips) ------------
const DEEP := Color(0.13, 0.30, 0.17)
const MID := Color(0.20, 0.42, 0.22)
const FRESH := Color(0.36, 0.60, 0.30)
const SUNNY := Color(0.52, 0.70, 0.32)
const TEAL := Color(0.16, 0.40, 0.34)
const BARK := Color(0.46, 0.38, 0.30)
const PALE_BARK := Color(0.62, 0.56, 0.47)
const DARK_BARK := Color(0.33, 0.27, 0.22)

# ---- trees -----------------------------------------------------------------------------------------------
# A rainforest giant: buttressed straight bole, a spreading crown of big pads on six climbable limbs.
func tree_canopy_monarch() -> void:
	var h := 27.0
	var bole := trunk(h*0.68, 0.95, 0.42, Vector3(0.02, 0, 0.01), BARK)
	root_flare(0.95, 6, BARK)
	var top: Vector3 = bole[0].back()
	for i in range(6):
		var a := TAU*i/6.0+rng.randf_range(-0.25, 0.25)
		var at := top-Vector3.UP*rng.randf_range(0.0, 2.6)
		var dir := Vector3(cos(a), rng.randf_range(0.45, 0.8), sin(a))
		limb_to_pad(at, dir, rng.randf_range(5.5, 7.0), 0.36, 0.12, BARK, rng.randf_range(3.0, 3.6), 22, MID, FRESH)
	pad(top+Vector3.UP*3.2, Vector3.UP, 3.6, 22, MID, SUNNY)
	# two lower limbs, the crown's skirt
	for i in range(2):
		var a := rng.randf()*TAU
		limb_to_pad(top-Vector3.UP*rng.randf_range(4.0, 6.0), Vector3(cos(a), 0.35, sin(a)), 4.5, 0.26, 0.1, BARK, 2.6, 16, DEEP, MID)
	skeleton.height = h

# A spreading umbrella: a leaning trunk forking into near-level limbs under a wide, flat crown.
func tree_parasol_tree() -> void:
	var h := 16.0
	var bole := trunk(h*0.62, 0.6, 0.32, Vector3(0.12, 0, -0.06), PALE_BARK)
	root_flare(0.6, 5, PALE_BARK)
	var top: Vector3 = bole[0].back()
	for i in range(5):
		var a := TAU*i/5.0+rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), rng.randf_range(0.15, 0.35), sin(a))
		limb_to_pad(top, dir, rng.randf_range(4.0, 5.5), 0.26, 0.18, PALE_BARK, rng.randf_range(2.6, 3.2), 20, TEAL, FRESH, true, 0.75)
	pad(top+Vector3.UP*1.6, Vector3.UP, 3.0, 20, TEAL, FRESH, 0.8)
	skeleton.height = h

# A round cloud: a short trunk and many short limbs, pads all over a sphere.
func tree_cloud_puff_tree() -> void:
	var h := 12.0
	var bole := trunk(h*0.45, 0.5, 0.3, Vector3(-0.05, 0, 0.04), BARK)
	root_flare(0.5, 5, BARK)
	var top: Vector3 = bole[0].back()
	var crown := top+Vector3.UP*3.2
	for i in range(7):
		var a := TAU*i/7.0+rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), rng.randf_range(0.5, 1.0), sin(a))
		limb_to_pad(top+Vector3.UP*rng.randf_range(0.0, 1.0), dir, rng.randf_range(3.0, 4.0), 0.2, 0.1, BARK, 2.3, 18, MID, SUNNY)
	pad(crown+Vector3.UP*1.6, Vector3.UP, 2.6, 22, MID, SUNNY)
	skeleton.height = h

# Tiers: a straight trunk with whorls of level branches ending in flat pads, smaller toward the top.
func tree_tiered_glade_tree() -> void:
	var h := 15.0
	var bole := trunk(h*0.92, 0.5, 0.14, Vector3(0.0, 0, 0.03), DARK_BARK)
	root_flare(0.5, 5, DARK_BARK)
	var pts: Array = bole[0]
	for tier in range(4):
		var y := h*(0.36+0.17*tier)
		var reach := lerpf(4.6, 1.8, tier/3.0)
		var at := along(pts, y)
		var n := 5 if tier < 2 else 4
		for i in range(n):
			var a := TAU*i/n+tier*0.6+rng.randf_range(-0.2, 0.2)
			limb_to_pad(at, Vector3(cos(a), 0.12, sin(a)), reach, lerpf(0.22, 0.1, tier/3.0), 0.05, DARK_BARK,
				lerpf(2.2, 1.3, tier/3.0), 16, DEEP, FRESH, tier < 3, 0.85)
	pad(pts.back()+Vector3.UP*0.6, Vector3.UP, 1.4, 14, MID, SUNNY, 0.3)
	skeleton.height = h

# Two or three stems from one root flare, leaning apart, each crowned with pads.
func tree_twin_fig() -> void:
	var h := 14.0
	var bole := trunk(h*0.55, 0.7, 0.34, Vector3(0.1, 0, 0.0), PALE_BARK)
	root_flare(0.75, 7, PALE_BARK)
	var top: Vector3 = bole[0].back()
	for i in range(4):
		var a := TAU*i/4.0+0.4+rng.randf_range(-0.3, 0.3)
		limb_to_pad(top, Vector3(cos(a), 0.6, sin(a)), rng.randf_range(4.0, 5.0), 0.28, 0.1, PALE_BARK, 2.8, 20, TEAL, FRESH)
	# the second stem
	var lean := Vector3(-0.3, 1.0, 0.25).normalized()
	var pts := curve(Vector3(0.2, 0.4, -0.1), lean, h*0.6, Vector3(-0.6, 0.4, 0.3), 5)
	var radii := [0.5, 0.42, 0.36, 0.3, 0.26, 0.22]
	tube("Wood", pts, radii, 10, PALE_BARK)
	var t2: Vector3 = pts.back()
	for i in range(3):
		var a := TAU*i/3.0+rng.randf_range(-0.3, 0.3)
		limb_to_pad(t2, Vector3(cos(a)-0.4, 0.6, sin(a)+0.3), 3.5, 0.2, 0.1, PALE_BARK, 2.5, 18, MID, SUNNY)
	pad(t2+Vector3.UP*1.4, Vector3.UP, 2.4, 18, MID, SUNNY)
	skeleton.height = h

# A small flowering tree: a cloud crown with clusters of coral-pink blossoms among the leaves.
func tree_blossom_tree() -> void:
	var h := 9.0
	var bole := trunk(h*0.48, 0.32, 0.18, Vector3(0.08, 0, 0.05), DARK_BARK)
	root_flare(0.34, 4, DARK_BARK)
	var top: Vector3 = bole[0].back()
	var ends: Array = []
	for i in range(6):
		var a := TAU*i/6.0+rng.randf_range(-0.25, 0.25)
		ends.append(limb_to_pad(top, Vector3(cos(a), rng.randf_range(0.5, 0.9), sin(a)), rng.randf_range(2.2, 2.9), 0.14, 0.1, DARK_BARK, 1.8, 14, MID, FRESH))
	pad(top+Vector3.UP*2.4, Vector3.UP, 2.0, 16, MID, FRESH)
	for e: Vector3 in ends:
		for k in range(3):
			blossom(e+Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.2, 1.0), rng.randf_range(-1.2, 1.2)), 0.32, Color(0.95, 0.52, 0.58), Color(1.0, 0.85, 0.82))
	skeleton.height = h

# A flower: petals round a point (five broad round petals, cupped).
func blossom(at: Vector3, size: float, inner: Color, outer: Color) -> void:
	var up := Vector3(rng.randf_range(-0.4, 0.4), 1.0, rng.randf_range(-0.4, 0.4)).normalized()
	var ref := up.cross(Vector3.RIGHT).normalized()
	for k in range(5):
		var out := ref.rotated(up, TAU*k/5.0+rng.randf()*0.3)
		var d := (out+up*0.35).normalized()
		blade(at, d, up, size, size*0.85, {"surface": "Petals", "shape": "round", "fold": 0.05, "cup": -0.15, "droop": 0.1,
			"base": inner, "tip": outer, "rows": 3})

# A palm with broad fan-folded fronds: a curved ringed trunk, a crown of arching pinnate fronds.
func tree_fan_crown_palm() -> void:
	var h := 10.0
	var lean := Vector3(0.18, 0, 0.08)
	var pts: Array = []
	var radii: Array = []
	for k in range(9):
		var t := k/8.0
		pts.append(Vector3(lean.x*t*t*h, t*h, lean.z*t*t*h))
		radii.append(lerpf(0.32, 0.2, t)*(1.0+0.6*pow(1.0-t, 8.0)))
	tube("Wood", pts, radii, 10, PALE_BARK, BARK)
	record_trunk(pts, radii, h)
	var top: Vector3 = pts.back()
	var n := 12
	for i in range(n):
		var a := TAU*i/n+rng.randf_range(-0.15, 0.15)
		var elev := rng.randf_range(-0.1, 0.7)
		frond(top, Vector3(cos(a)*cos(elev), sin(elev), sin(a)*cos(elev)), rng.randf_range(3.6, 4.4), 22, 0.75, MID, FRESH, 0.13)
	skeleton.height = h + 1.0

# A frond: an arching rachis with broad leaflets on both sides (the liked tree fern's look).
func frond(base: Vector3, dir: Vector3, length: float, leaflets: int, leaflet_len: float, a: Color, b: Color, width := 0.16) -> void:
	if distant:
		leaflets = maxi(6, leaflets/2)
	var d := dir.normalized()
	var side := d.cross(Vector3.UP)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	var arch := rng.randf_range(0.9, 1.3)
	var pts: Array = []
	for k in range(6):
		var t := k/5.0
		var rd := d.rotated(side, -arch*t*t)
		pts.append(base+d*length*t*0.55+rd*length*t*0.45-Vector3.UP*length*0.25*t*t*arch)
	tube("Rib", pts, [0.05, 0.04, 0.035, 0.028, 0.02, 0.012], 5, a.darkened(0.35), a.darkened(0.15))
	for i in range(leaflets):
		var t := 0.12+0.86*float(i)/leaflets
		var p := along_path(pts, t)
		var ahead := (along_path(pts, minf(t+0.05, 1.0))-along_path(pts, maxf(t-0.05, 0.0))).normalized()
		var s := ahead.cross(Vector3.UP).normalized()
		if s.length_squared() < 0.01:
			s = side
		var up := s.cross(ahead).normalized()
		if up.y < 0.0:
			up = -up
		var size := leaflet_len*(1.0-0.55*pow(t, 1.5))*(0.55+0.45*smoothstep(0.0, 0.25, t))
		for sgn in [-1.0, 1.0]:
			var out: Vector3 = (s*sgn*0.85+ahead*0.55-up*0.15).normalized()
			blade(p, out, up, size, size*width*2.2, {"shape": "lance", "fold": 0.22, "cup": 0.05, "droop": 0.35,
				"base": a, "tip": b, "rows": 4, "soft": up, "soft_amount": 0.35})

func along_path(pts: Array, t: float) -> Vector3:
	var f := clampf(t, 0.0, 1.0)*(pts.size()-1)
	var k := mini(int(f), pts.size()-2)
	return (pts[k] as Vector3).lerp(pts[k+1], f-k)

# A tree fern: a short shaggy trunk and a crown of long arching fronds with broad leaflets.
func tree_broadleaf_tree_fern() -> void:
	var h := 4.6
	var pts := curve(Vector3.ZERO, Vector3(0.08, 1, 0.04), h, Vector3(0.2, 0, -0.1), 6)
	var radii := [0.26, 0.22, 0.2, 0.19, 0.18, 0.17, 0.16]
	tube("Wood", pts, radii, 9, DARK_BARK, BARK)
	record_trunk(pts, radii, h)
	var top: Vector3 = pts.back()
	for i in range(11):
		var a := TAU*i/11.0+rng.randf_range(-0.15, 0.15)
		var elev := rng.randf_range(0.15, 0.85)
		frond(top, Vector3(cos(a)*cos(elev), sin(elev), sin(a)*cos(elev)), rng.randf_range(2.6, 3.2), 18, 0.42, TEAL, FRESH, 0.2)
	skeleton.height = h + 1.2

# A sapling of the monarch: a slim stem and a few pads (fills gaps; below the climbing height).
func tree_young_monarch() -> void:
	var h := 4.4
	var bole := trunk(h*0.7, 0.12, 0.06, Vector3(0.05, 0, 0.03), BARK, 5)
	var top: Vector3 = bole[0].back()
	for i in range(4):
		var a := TAU*i/4.0+rng.randf_range(-0.3, 0.3)
		var at := along(bole[0], h*rng.randf_range(0.4, 0.68))
		pad(at+Vector3(cos(a), 0.3, sin(a))*1.0, Vector3(cos(a)*0.3, 1, sin(a)*0.3), 1.1, 12, MID, FRESH)
	pad(top+Vector3.UP*0.6, Vector3.UP, 1.2, 14, MID, SUNNY)
	skeleton.height = h

# ---- plants ----------------------------------------------------------------------------------------------
# A banana: a fleshy stem and huge torn paddle leaves arching out (the liked Split-Leaf Monstera's cousin).
func plant_broad_banana() -> void:
	var stem := curve(Vector3.ZERO, Vector3(0.05, 1, 0.02), 1.9, Vector3.ZERO, 3)
	tube("Rib", stem, [0.17, 0.15, 0.13, 0.11], 9, Color(0.3, 0.42, 0.22), Color(0.38, 0.5, 0.26))
	var top: Vector3 = stem.back()
	for i in range(9):
		var a := i*2.39996+rng.randf_range(-0.15, 0.15)
		var elev := rng.randf_range(0.55, 1.3)
		var d := Vector3(cos(a)*cos(elev), sin(elev), sin(a)*cos(elev))
		var petiole := curve(top-Vector3.UP*rng.randf_range(0.0, 0.5), d, 0.5, Vector3.ZERO, 1)
		tube("Rib", petiole, [0.055, 0.04], 5, Color(0.3, 0.45, 0.22))
		var face := Vector3.UP.lerp(-d, 0.25).normalized()
		blade(petiole.back(), d, face, rng.randf_range(2.0, 2.5), 0.78, {"shape": "paddle", "fold": 0.14, "cup": 0.14,
			"droop": rng.randf_range(0.7, 1.15), "tear": 0.55, "base": Color(0.2, 0.44, 0.2), "tip": Color(0.42, 0.66, 0.3), "rows": 10})

# Heart leaves on long stalks (taro / elephant ear), faces turned up and out.
func plant_taro_heart() -> void:
	for i in range(7):
		var a := i*2.39996+rng.randf_range(-0.2, 0.2)
		var tall := rng.randf_range(0.8, 1.35)
		var stalk := curve(Vector3(cos(a), 0, sin(a))*0.08, Vector3(cos(a)*0.4, 1, sin(a)*0.4), tall, Vector3(cos(a), 0, sin(a))*0.3, 3)
		tube("Rib", stalk, [0.04, 0.035, 0.03, 0.022], 5, Color(0.3, 0.42, 0.24))
		var d := Vector3(cos(a), rng.randf_range(-0.5, -0.15), sin(a)).normalized()
		blade(stalk.back(), d, (Vector3.UP+d*0.4).normalized(), rng.randf_range(0.9, 1.15), 0.85, {"shape": "heart", "fold": 0.12, "cup": 0.12,
			"droop": 0.45, "base": Color(0.14, 0.34, 0.2), "tip": Color(0.3, 0.56, 0.32), "rows": 7})

# A rosette of thick strap-to-spoon leaves (the first picture's plant).
func plant_spoon_rosette() -> void:
	for i in range(20):
		var f := float(i)/20.0
		var a := i*2.39996
		var elev := lerpf(0.2, 1.1, f)+rng.randf_range(-0.1, 0.1)
		var d := Vector3(cos(a)*cos(elev), sin(elev), sin(a)*cos(elev))
		blade(Vector3(cos(a), 0, sin(a))*0.04, d, Vector3.UP, lerpf(0.62, 0.42, f)*rng.randf_range(0.9, 1.1), 0.16,
			{"shape": "strap", "fold": 0.3, "cup": 0.05, "droop": lerpf(1.0, 0.3, f), "base": Color(0.2, 0.42, 0.18), "tip": Color(0.42, 0.66, 0.3), "rows": 6})

# Oval leaves on stalks with a pale band down the middle (prayer plant).
func plant_velvet_calathea() -> void:
	for i in range(10):
		var a := i*2.39996
		var elev := rng.randf_range(0.5, 1.2)
		var d := Vector3(cos(a)*cos(elev), sin(elev), sin(a)*cos(elev))
		var stalk := curve(Vector3.ZERO, d, rng.randf_range(0.22, 0.38), Vector3.ZERO, 1)
		tube("Rib", stalk, [0.015, 0.012], 4, Color(0.35, 0.25, 0.3))
		blade(stalk.back(), (d+Vector3(cos(a), 0, sin(a))*0.5).normalized(), Vector3.UP, rng.randf_range(0.36, 0.46), 0.2,
			{"shape": "ovate", "fold": 0.12, "cup": 0.06, "droop": 0.5, "base": Color(0.1, 0.26, 0.16), "tip": Color(0.3, 0.5, 0.3), "rows": 5})

# Upright stems with alternate lance leaves and a red cone of bracts (ginger).
func plant_paddle_ginger() -> void:
	for st in range(4):
		var a := TAU*st/4.0+rng.randf_range(-0.4, 0.4)
		var tall := rng.randf_range(1.1, 1.6)
		var base := Vector3(cos(a), 0, sin(a))*0.15
		var stem := curve(base, Vector3(cos(a)*0.18, 1, sin(a)*0.18), tall, Vector3.ZERO, 3)
		tube("Rib", stem, [0.03, 0.028, 0.022, 0.016], 5, Color(0.3, 0.44, 0.22))
		for k in range(5):
			var t := 0.3+0.14*k
			var p := along_path(stem, t)
			var side_a := a+(PI*0.5 if k%2 == 0 else -PI*0.5)+rng.randf_range(-0.2, 0.2)
			var d := Vector3(cos(side_a), 0.45, sin(side_a))
			blade(p, d, Vector3.UP, rng.randf_range(0.45, 0.6), 0.16, {"shape": "lance", "fold": 0.18, "droop": 0.5,
				"base": Color(0.16, 0.38, 0.18), "tip": Color(0.34, 0.58, 0.28), "rows": 5})
		if st == 0:
			var tip: Vector3 = stem.back()
			for k in range(9):
				var up := Vector3(rng.randf_range(-0.3, 0.3), 1, rng.randf_range(-0.3, 0.3)).normalized()
				var out := Vector3(cos(k*2.4), 0.6, sin(k*2.4)).normalized()
				blade(tip+Vector3.UP*k*0.035, out, up, 0.13-0.008*k, 0.1, {"surface": "Petals", "shape": "ovate", "fold": 0.3, "droop": 0.1,
					"base": Color(0.7, 0.1, 0.12), "tip": Color(0.92, 0.25, 0.2), "rows": 3})

# Paddle leaves in a fan and two crested flowers (bird of paradise).
func plant_bird_of_paradise() -> void:
	for i in range(7):
		var a := lerpf(-1.2, 1.2, i/6.0)+rng.randf_range(-0.1, 0.1)
		var lean := Vector3(sin(a)*0.5, 1, cos(a)*0.12+rng.randf_range(-0.15, 0.15))
		var stalk := curve(Vector3.ZERO, lean, rng.randf_range(0.7, 1.0), Vector3.ZERO, 2)
		tube("Rib", stalk, [0.03, 0.025, 0.02], 5, Color(0.3, 0.44, 0.26))
		blade(stalk.back(), (lean+Vector3.UP*0.6).normalized(), Vector3(0, 0, 1), rng.randf_range(0.55, 0.75), 0.24,
			{"shape": "paddle", "fold": 0.14, "droop": 0.35, "tear": 0.15, "base": Color(0.17, 0.38, 0.27), "tip": Color(0.33, 0.56, 0.38), "rows": 6})
	for f in range(2):
		var at := Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.8, 1.0), rng.randf_range(0.1, 0.25))
		tube("Rib", [Vector3(at.x*0.3, 0, at.z*0.3), at], [0.02, 0.016], 4, Color(0.3, 0.44, 0.26))
		var beak := Vector3(1, 0.2, 0.2).normalized().rotated(Vector3.UP, f*2.5)
		blade(at, beak, Vector3.UP, 0.24, 0.07, {"surface": "Petals", "shape": "lance", "fold": 0.5, "droop": -0.1, "base": Color(0.35, 0.45, 0.32), "tip": Color(0.55, 0.3, 0.4), "rows": 3})
		for k in range(4):
			var crest := (beak*0.3+Vector3.UP+Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))).normalized()
			blade(at+beak*0.05, crest, beak, 0.2, 0.05, {"surface": "Petals", "shape": "lance", "fold": 0.3, "droop": -0.2, "base": Color(0.95, 0.5, 0.1), "tip": Color(1.0, 0.72, 0.2), "rows": 3})
		blade(at+beak*0.07, (crest_dir(beak)), beak, 0.16, 0.05, {"surface": "Petals", "shape": "lance", "fold": 0.3, "base": Color(0.2, 0.3, 0.8), "tip": Color(0.35, 0.45, 0.95), "rows": 3})

func crest_dir(beak: Vector3) -> Vector3:
	return (beak*0.6+Vector3.UP).normalized()

# Hanging zig-zag bracts in sunset colours under a few paddle leaves (heliconia, a sister of the liked clump).
func plant_sunset_heliconia() -> void:
	for st in range(8):
		var a := TAU*st/8.0+rng.randf_range(-0.3, 0.3)
		var tall := rng.randf_range(1.1, 2.0)
		var stem := curve(Vector3(cos(a), 0, sin(a))*0.12, Vector3(cos(a)*0.15, 1, sin(a)*0.15), tall, Vector3.ZERO, 3)
		tube("Rib", stem, [0.035, 0.03, 0.025, 0.02], 5, Color(0.28, 0.42, 0.22))
		var d := Vector3(cos(a), 0.9, sin(a)).normalized()
		blade(stem.back(), d, Vector3.UP, rng.randf_range(0.85, 1.1), 0.38, {"shape": "paddle", "fold": 0.14, "droop": 0.8,
			"tear": 0.15, "base": Color(0.17, 0.4, 0.2), "tip": Color(0.36, 0.6, 0.3), "rows": 7})
		var b := a+rng.randf_range(1.2, 2.0)
		blade(along_path(stem, 0.45), Vector3(cos(b), 0.7, sin(b)).normalized(), Vector3.UP, rng.randf_range(0.6, 0.85), 0.32,
			{"shape": "paddle", "fold": 0.14, "droop": 0.7, "tear": 0.1, "base": Color(0.16, 0.38, 0.2), "tip": Color(0.32, 0.56, 0.28), "rows": 6})
		if st%3 == 0:
			var hang := along_path(stem, 0.7)
			for k in range(7):
				var p := hang+Vector3(cos(a), 0, sin(a))*0.12-Vector3.UP*k*0.07
				var out := Vector3(cos(a+(0.6 if k%2 else -0.6)), 0.35, sin(a+(0.6 if k%2 else -0.6))).normalized()
				blade(p, out, Vector3.UP, 0.17, 0.08, {"surface": "Petals", "shape": "lance", "fold": 0.45, "droop": -0.25,
					"base": Color(0.92, 0.38, 0.12), "tip": Color(1.0, 0.82, 0.25), "rows": 3})

# A fern with broad overlapping pinnae (in place of the fine lacy ferns).
func plant_broadleaf_fern() -> void:
	for i in range(9):
		var a := i*2.39996
		var elev := rng.randf_range(0.5, 1.15)
		frond(Vector3.ZERO, Vector3(cos(a)*cos(elev), sin(elev), sin(a)*cos(elev)), rng.randf_range(0.8, 1.05), 11, 0.17, Color(0.16, 0.4, 0.22), Color(0.36, 0.62, 0.32), 0.3)

# Low ground cover: overlapping round leaves close to the ground.
func plant_leaf_mound() -> void:
	for i in range(26):
		var a := i*2.39996
		var f := float(i)/26.0
		var r := sqrt(f)*0.26
		var d := Vector3(cos(a), lerpf(1.6, 0.45, f)+rng.randf_range(-0.15, 0.15), sin(a)).normalized()
		blade(Vector3(cos(a), 0, sin(a))*r, d, (Vector3.UP+d).normalized(), rng.randf_range(0.24, 0.32), 0.21, {"shape": "round", "fold": 0.1,
			"cup": 0.14, "droop": 0.55, "base": Color(0.14, 0.35, 0.18), "tip": Color(0.32, 0.56, 0.28), "rows": 4})

# ---- grass -------------------------------------------------------------------------------------------------
# A tuft of soft, broad-bladed grass: blades fan out from a tight base, arching over, deep green at the foot
# and warm yellow-green at the tips (matching the broad-leaf set; no hair-thin blades).
func tuft(count: int, height: float, spread: float, blade_w: float, base_col: Color, tip_col: Color, seed_heads := 0) -> void:
	for i in range(count):
		var f := float(i)/maxf(count-1, 1)
		var a := i*2.39996+rng.randf_range(-0.2, 0.2)
		var r := sqrt(rng.randf())*spread
		# the middle blades stand up, the outer ones arch out (a fountain), like the hand-made Jungle Tall Grass
		var elev := lerpf(1.42, 0.95, f)+rng.randf_range(-0.08, 0.08)
		var d := Vector3(cos(a)*cos(elev), sin(elev), sin(a)*cos(elev))
		var len := height*rng.randf_range(0.75, 1.15)*lerpf(1.0, 1.15, f)
		blade(Vector3(cos(a), 0, sin(a))*r, d, Vector3(cos(a), 0.3, sin(a)), len, blade_w*rng.randf_range(0.85, 1.15),
			{"shape": "grass", "fold": 0.3, "cup": 0.0, "droop": lerpf(0.25, 0.9, f)*rng.randf_range(0.8, 1.2), "twist": rng.randf_range(-0.25, 0.25),
			"base": base_col, "tip": tip_col.lerp(base_col, rng.randf_range(0.0, 0.3)), "rows": 4})
	for k in range(seed_heads):
		var a := rng.randf()*TAU
		var top := Vector3(cos(a)*0.08, height*rng.randf_range(1.15, 1.4), sin(a)*0.08)
		tube("Rib", [Vector3(cos(a)*0.03, 0, sin(a)*0.03), top*0.6+Vector3(cos(a), 0, sin(a))*0.04, top], [0.008, 0.007, 0.005], 3, base_col.lerp(tip_col, 0.6))
		blade(top-Vector3.UP*0.02, Vector3(cos(a)*0.3, 1, sin(a)*0.3), Vector3(cos(a), 0, sin(a)), 0.14, 0.035,
			{"surface": "Petals", "shape": "lance", "fold": 0.4, "droop": 0.5, "base": Color(0.62, 0.55, 0.32), "tip": Color(0.82, 0.74, 0.46), "rows": 3})

func plant_meadow_tuft() -> void:
	tuft(22, 0.45, 0.07, 0.06, Color(0.2, 0.38, 0.16), Color(0.56, 0.7, 0.32))

func plant_tall_tuft() -> void:
	tuft(20, 0.85, 0.08, 0.065, Color(0.2, 0.36, 0.15), Color(0.6, 0.68, 0.32), 4)

# A wider patch: several small tufts together (for open ground and forest edges).
func plant_lush_grass_patch() -> void:
	for k in range(5):
		var a := k*2.39996
		var at := Vector3(cos(a), 0, sin(a))*(0.0 if k == 0 else rng.randf_range(0.28, 0.45))
		var before := surf("Foliage").v.size()
		tuft(12, rng.randf_range(0.26, 0.36), 0.06, 0.05, Color(0.18, 0.38, 0.16), Color(0.46, 0.66, 0.28))
		var s := surf("Foliage")
		for i in range(before, s.v.size()):
			s.v[i] += at

# ---- shrubs (cover: the stealth bushes) ---------------------------------------------------------------------
# A dense dome of glossy pads on short woody stems; `spreading` makes the lower, wider twin.
func shrub_body(height: float, width: float, pads: int, a: Color, b: Color, shape := "ovate", leaves := 14) -> Array:
	var w := width*(1.35 if spreading else 1.0)
	var h := height*(0.8 if spreading else 1.0)
	var centres: Array = []
	for i in range(pads):
		var f := float(i)/maxf(pads-1, 1)
		var a_ang := i*2.39996+rng.randf()*0.3
		var r := w*0.5*sqrt(rng.randf_range(0.15, 1.0))
		var y := h*lerpf(0.35, 0.85, rng.randf())*(1.0-0.45*r/(w*0.5))+0.15
		var c := Vector3(cos(a_ang)*r, y, sin(a_ang)*r)
		tube("Wood", [Vector3(c.x*0.2, 0, c.z*0.2), Vector3(c.x*0.6, y*0.5, c.z*0.6), c], [0.04, 0.03, 0.02], 4, DARK_BARK)
		var up := (Vector3(c.x, 0, c.z)*0.8/maxf(w, 0.1)+Vector3.UP).normalized()
		pad(c, up, h*0.36+w*0.1, leaves, a, b, 0.2, shape)
		centres.append(c)
	pad(Vector3(0, h*0.92, 0), Vector3.UP, h*0.34, leaves, a, b, 0.0, shape)
	return centres

func shrub_laurel_bush() -> void:
	shrub_body(1.5, 1.8, 7, Color(0.12, 0.3, 0.17), Color(0.3, 0.52, 0.28))

func shrub_croton_bush() -> void:
	var cols := [[Color(0.2, 0.36, 0.14), Color(0.72, 0.66, 0.2)], [Color(0.5, 0.2, 0.12), Color(0.86, 0.5, 0.16)], [Color(0.16, 0.34, 0.18), Color(0.4, 0.6, 0.26)]]
	var w := 1.4*(1.35 if spreading else 1.0)
	for i in range(6):
		var pair: Array = cols[i%3]
		var a := i*2.39996
		var r := w*0.35*sqrt(rng.randf_range(0.2, 1.0))
		var c := Vector3(cos(a)*r, rng.randf_range(0.45, 0.95)*(0.8 if spreading else 1.0), sin(a)*r)
		tube("Wood", [Vector3(c.x*0.2, 0, c.z*0.2), c], [0.035, 0.02], 4, DARK_BARK)
		pad(c, Vector3.UP+Vector3(c.x, 0, c.z)*0.5, 0.5, 13, pair[0], pair[1], 0.1, "lance")

func shrub_blossom_bush() -> void:
	var centres := shrub_body(1.4, 1.7, 6, Color(0.13, 0.32, 0.18), Color(0.32, 0.54, 0.3))
	for c: Vector3 in centres:
		for k in range(2):
			blossom(c+Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.15, 0.4), rng.randf_range(-0.35, 0.35)), 0.11,
				Color(0.96, 0.72, 0.8), Color(1.0, 0.94, 0.96))

func shrub_dome_shrub() -> void:
	shrub_body(1.0, 1.4, 5, Color(0.2, 0.36, 0.15), Color(0.48, 0.62, 0.28), "round", 12)

# ---- rocks -------------------------------------------------------------------------------------------------
# A smooth rounded stone: a subdivided sphere pushed by low-frequency noise, flattened underneath and sunk a
# little; the upward-facing part carries a soft moss cap (its own surface) on bigger stones.
func stone(size: Vector3, lumpy: float, moss_cap: float, tint: Color, at := Vector3.ZERO, spin := 0.0, sink := 0.25, detail := 3) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.9
	var verts := icosphere(detail)
	var rock := surf("Rock")
	var moss := surf("Moss")
	var basis := Basis(Vector3.UP, spin)
	var moved := PackedVector3Array()
	for p: Vector3 in verts:
		var q := p*(1.0+lumpy*noise.get_noise_3dv(p*1.3))
		q.y = q.y if q.y > -0.3 else lerpf(q.y, -0.3, 0.7)
		moved.append(basis*(q*size*0.5)+at+Vector3.UP*(size.y*0.5*(1.0-sink)-size.y*0.5*0.3*sink))
	var tris := icosphere_tris(detail)
	var mid := at+Vector3.UP*size.y*0.3
	# smooth shading: each corner's normal averages the faces round it (outward, whatever the winding)
	var vn := PackedVector3Array()
	vn.resize(moved.size())
	for k in range(0, tris.size(), 3):
		var fn := (moved[tris[k+1]]-moved[tris[k]]).cross(moved[tris[k+2]]-moved[tris[k]])
		if fn.dot((moved[tris[k]]+moved[tris[k+1]]+moved[tris[k+2]])/3.0-mid) < 0.0:
			fn = -fn
		for j in range(3):
			vn[tris[k+j]] += fn
	for k in range(0, tris.size(), 3):
		var a: Vector3 = moved[tris[k]]
		var b: Vector3 = moved[tris[k+1]]
		var c: Vector3 = moved[tris[k+2]]
		var fn := (b-a).cross(c-a).normalized()
		var centre := (a+b+c)/3.0
		if fn.dot(centre-mid) < 0.0:
			fn = -fn
		# a soft moss cap on the upward faces of the upper part (ragged edge from the noise)
		var ragged := noise.get_noise_3dv(centre*3.0)*0.25
		var top := moss_cap > 0.0 and fn.y+ragged > lerpf(1.05, 0.12, moss_cap) and centre.y > at.y+size.y*0.2
		var s: Surf = moss if top else rock
		var base := s.v.size()
		# box projection of the rock grain: the face's main axis picks the plane, so the grain never stretches
		var ax := fn.abs()
		for j in range(3):
			var p: Vector3 = [a, b, c][j]
			var n := vn[tris[k+j]].normalized()
			var uv := Vector2(p.x, p.z) if ax.y >= ax.x and ax.y >= ax.z else (Vector2(p.z, p.y) if ax.x >= ax.z else Vector2(p.x, p.y))
			var shade := 0.82+0.24*clampf(n.y, -1.0, 1.0)
			var col := (Color(0.58, 0.76, 0.32) if top else tint)*shade
			s.add(p, n, Color(col.r, col.g, col.b), uv*0.45)
		s.tri(base, base+1, base+2)

var _ico_cache := {}
func icosphere(detail: int) -> PackedVector3Array:
	if not _ico_cache.has(detail):
		_build_ico(detail)
	return _ico_cache[detail][0]

func icosphere_tris(detail: int) -> PackedInt32Array:
	if not _ico_cache.has(detail):
		_build_ico(detail)
	return _ico_cache[detail][1]

func _build_ico(detail: int) -> void:
	var t := (1.0+sqrt(5.0))/2.0
	var v := PackedVector3Array([Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	for i in range(v.size()):
		v[i] = v[i].normalized()
	var f := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for level in range(detail):
		var mids := {}
		var nf := PackedInt32Array()
		for k in range(0, f.size(), 3):
			var m: Array = []
			for e in [[f[k], f[k+1]], [f[k+1], f[k+2]], [f[k+2], f[k]]]:
				var key := Vector2i(mini(e[0], e[1]), maxi(e[0], e[1]))
				if not mids.has(key):
					v.append(((v[e[0]]+v[e[1]])*0.5).normalized())
					mids[key] = v.size()-1
				m.append(mids[key])
			nf.append_array(PackedInt32Array([f[k], m[0], m[2], f[k+1], m[1], m[0], f[k+2], m[2], m[1], m[0], m[1], m[2]]))
		f = nf
	_ico_cache[detail] = [v, f]

const STONE := Color(0.84, 0.82, 0.76)
const WARM_STONE := Color(0.88, 0.81, 0.68)

func plant_round_boulder_a() -> void:
	stone(Vector3(2.2, 1.4, 1.8), 0.22, 0.75, STONE)

func plant_round_boulder_b() -> void:
	stone(Vector3(1.3, 0.8, 1.1), 0.18, 0.6, WARM_STONE)
	stone(Vector3(0.6, 0.4, 0.5), 0.2, 0.3, STONE, Vector3(0.75, 0, 0.35), 0.7, 0.3, 2)

func plant_round_boulder_c() -> void:
	stone(Vector3(3.2, 1.9, 2.6), 0.25, 0.85, STONE)
	stone(Vector3(1.2, 0.8, 1.0), 0.2, 0.5, WARM_STONE, Vector3(-1.6, 0, 0.9), 1.3, 0.3, 2)

func plant_flat_slab() -> void:
	stone(Vector3(2.4, 0.45, 1.6), 0.12, 0.55, WARM_STONE, Vector3.ZERO, 0.0, 0.35)

func plant_pebble_scatter() -> void:
	for i in range(14):
		var a := rng.randf()*TAU
		var r := sqrt(rng.randf())*0.9
		var s := rng.randf_range(0.06, 0.16)
		var tint := STONE.lerp(WARM_STONE, rng.randf()).lightened(rng.randf_range(-0.12, 0.12))
		stone(Vector3(s*1.3, s*0.6, s), 0.1, 0.0, tint, Vector3(cos(a)*r, 0, sin(a)*r), rng.randf()*TAU, 0.35, 1)

func plant_cobble_cluster() -> void:
	for i in range(8):
		var a := rng.randf()*TAU
		var r := sqrt(rng.randf())*0.7
		var s := rng.randf_range(0.18, 0.34)
		var tint := STONE.lerp(WARM_STONE, rng.randf()).lightened(rng.randf_range(-0.1, 0.1))
		stone(Vector3(s*1.25, s*0.7, s), 0.14, 0.2, tint, Vector3(cos(a)*r, 0, sin(a)*r), rng.randf()*TAU, 0.35, 2)
