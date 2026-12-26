extends RefCounted
# What lies and grows on the seabed, all round the island (Kesav, 25 December 2026: a dark, dead sea). The models are the
# kit props/sea/; world/life/seabed.gdshader sways the weed and lays the light of the waves over everything.
#   coral     bleached, broken and black, thickest on the lagoon's reef
#   kelp      stands of it along the coast, tall enough to reach the surface
#   graves    a wooden wreck off the beach where the boat lies, a whale by the lagoon, an anchor off the lighthouse's
#             jetty, lost nets still standing in the water; and round the wreck and the jetty the drowned, tied down
#   wrack     what the tide leaves along the beach
# It has its own random numbers, so nothing on land moves when this changes.

const CORAL := ["coral_horn", "coral_horn", "coral_horn_b", "coral_brain", "coral_table", "coral_fan", "coral_tubes", "rubble", "rubble", "urchins"]
const SWAY := {"kelp_a": 1.1, "kelp_b": 1.1, "weed": 9.0, "coral_fan": 1.5, "ghost_net": 0.5}  # metres, 4 m above the foot
const CELL := 48.0     # what grows is drawn in batches this wide
const ANKLE := Vector3(0.17, 0.0, 0.4)   # where the tied foot of the drowned is, from the middle of the body (animate_creatures.gd)
const ROPE := Vector3(0.12, 0.0, 0.19)   # and where the end of its rope is, from the middle of the stone

var g     # island.gd
var w     # world/water.gd
var rng := RandomNumberGenerator.new()
var batches := {}      # [model, cell] -> [[pose, shade]...]
var coats := {}        # how much it sways -> its material
var graves: Array[Vector3] = []   # where something big lies

func setup(game, water) -> void:
	g = game
	w = water
	rng.seed = int(g.world_seed)*2731+3

func build() -> void:
	if g.story != null:
		bury()
	for patch in 60:
		coral_patch(sea_spot(1.6, 7.0, 14.0), 13)
	for patch in 46:
		kelp_stand(sea_spot(3.0, 8.0, 20.0))
	if w.lagoon_on:
		grow_reef()
	leave_wrack()
	draw()

# ---- finding places ------------------------------------------------------------------------------

func depth(p: Vector3) -> float:
	return w.SEA_BASE-g.ground_surface_height(p)

# Somewhere on the seabed with this much water over it, and this far from anything big. INF if there is nowhere.
func sea_spot(least: float, most: float, room: float, near := Vector3.INF, from := 0.0, to := 0.0) -> Vector3:
	for attempt in 3000:
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		if near != Vector3.INF:
			p = near+Vector3.RIGHT.rotated(Vector3.UP, rng.randf()*TAU)*rng.randf_range(from, to)
		var coast: float = g.coast_depth(p)
		if coast > -4.0 or coast < -48.0 or depth(p) < least or depth(p) > most:
			continue
		if g.story != null:
			var plane: Vector3 = g.story.sites.plane
			if Vector2(p.x-plane.x, p.z-plane.z).length() < room:
				continue
		if graves.any(func(q: Vector3) -> bool: return Vector2(p.x-q.x, p.z-q.z).length() < room):
			continue
		return Vector3(p.x, g.ground_surface_height(p), p.z)
	return Vector3.INF

# ---- what grows ----------------------------------------------------------------------------------

func plant(model: String, p: Vector3, size: float, tilt := 0.0) -> void:
	var turn := Basis(Vector3.UP, rng.randf()*TAU)*Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt))
	var key := [model, Vector2i(floori(p.x/CELL), floori(p.z/CELL))]
	if not batches.has(key):
		batches[key] = []
	batches[key].append([Transform3D(turn.scaled(Vector3.ONE*size), Vector3(p.x, g.ground_surface_height(p)-0.03, p.z)), rng.randf_range(0.55, 1.0)])

func around(p: Vector3, wide: float) -> Vector3:
	return p+Vector3.RIGHT.rotated(Vector3.UP, rng.randf()*TAU)*wide*sqrt(rng.randf())

func coral_patch(middle: Vector3, count: int) -> void:
	if middle == Vector3.INF:
		return
	for i in count:
		var p := around(middle, 6.0)
		var model: String = CORAL[rng.randi()%CORAL.size()]
		var size := rng.randf_range(0.8, 1.9)
		if depth(p) > 0.7+size*0.6:  # nothing breaks the surface at low tide
			plant(model, p, size, 0.2)
	for i in count:
		var p := around(middle, 8.0)
		if depth(p) > 1.0:
			plant("weed", p, rng.randf_range(0.7, 1.4))

func kelp_stand(middle: Vector3) -> void:
	if middle == Vector3.INF:
		return
	for i in rng.randi_range(9, 17):
		var p := around(middle, 6.5)
		var deep := depth(p)
		if deep > 2.4 and deep < 9.5:  # it stops under the surface or lies along it
			var tall := deep*rng.randf_range(0.7, 0.96)
			plant("kelp_a" if tall > 3.4 else "kelp_b", p, tall/(4.06 if tall > 3.4 else 3.03))
	for i in 10:
		plant("weed", around(middle, 7.0), rng.randf_range(0.8, 1.6))

# The lagoon's own reef, where the seabed is shaped for it.
func grow_reef() -> void:
	for attempt in 9000:
		var a := rng.randf_range(4.0, w.REEF_AT+22.0)
		var b := rng.randf_range(-w.LAGOON_HALF+25.0, w.LAGOON_HALF-25.0)
		var p: Vector3 = w.lagoon_center+w.lagoon_out*a+w.lagoon_along*b
		var size := rng.randf_range(0.8, 1.7)
		if rng.randf() < w.reef_mask(p)*0.5 and depth(p) > 0.7+size*0.6:
			plant(CORAL[rng.randi()%CORAL.size()], p, size, 0.2)
		elif attempt%8 == 0 and depth(p) > 1.0:
			plant("weed", p, rng.randf_range(0.7, 1.5))
	# Palms on the sand cay.
	var cay: Vector3 = w.lagoon_center+w.lagoon_out*w.cay.x+w.lagoon_along*w.cay.y
	for k in 4:
		var p := cay+Vector3.RIGHT.rotated(Vector3.UP, TAU*k/4.0+rng.randf()*0.8)*rng.randf_range(1.5, 6.0)
		p.y = g.ground_surface_height(p)
		if p.y > w.SEA_BASE+0.25 and g.flora.has("Salt Palm"):
			g.place_flora("Salt Palm", Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.8, 1.1)), p), 320.0)

func leave_wrack() -> void:
	for attempt in 60000:
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		if absf(g.coast_depth(p)) > 12.0:
			continue
		var above := -depth(p)
		if above > 0.3 and above < 0.75 and g.freshwater_distance(p) > 6.0 and not g.karst.in_rock(p, 1.0):
			plant("wrack", p, rng.randf_range(0.6, 1.5))

func draw() -> void:
	var counts := {}
	for key in batches:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = g.props.meshes[key[0]]
		many.instance_count = batches[key].size()
		for i in batches[key].size():
			many.set_instance_transform(i, batches[key][i][0])
			many.set_instance_custom_data(i, Color(batches[key][i][1], 0, 0))
		var view := MultiMeshInstance3D.new()
		view.multimesh = many
		view.material_override = coat(SWAY.get(key[0], 0.0))
		view.visibility_range_end = 75.0
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(view)
		counts[key[0]] = counts.get(key[0], 0)+many.instance_count
	print("seabed: ", counts, " in ", batches.size(), " batches, ", graves.size(), " graves")

# The kit's paint, with the light of the waves on it.
func coat(sway: float) -> ShaderMaterial:
	if not coats.has(sway):
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://world/life/seabed.gdshader")
		paint.set_shader_parameter("paint", preload("res://props/sea/sea_color.jpg"))
		paint.set_shader_parameter("orm", preload("res://props/sea/sea_orm.jpg"))
		paint.set_shader_parameter("relief", preload("res://props/sea/sea_normal.jpg"))
		paint.set_shader_parameter("sway", sway)
		coats[sway] = paint
	return coats[sway]

# ---- the graves ----------------------------------------------------------------------------------

func bury() -> void:
	var wreck := grave("wreck_ribs", g.story.sites.shipwreck, 15.0, 120.0, 4.5, 9.0, true)
	if wreck != Vector3.INF:
		sink("dive_helmet", around(wreck, 6.0)+Vector3.RIGHT*3.0)
		for k in 5:
			drown(wreck+Vector3.RIGHT.rotated(Vector3.UP, (k+rng.randf()*0.6)*TAU/5.0)*rng.randf_range(6.5, 11.0))
		net(wreck, 9.0, 16.0)
	grave("whale", w.lagoon_center if w.lagoon_on else Vector3.ZERO, 30.0, 260.0, 4.5, 10.0, true)
	grave("anchor", g.story.jetty_end, 5.0, 40.0, 2.0, 7.0)
	for k in 3:
		drown(sea_spot(2.9, 5.5, 1.5, g.story.jetty_end, 3.0, 20.0))
	for k in 5:
		net(sea_spot(3.4, 5.5, 12.0), 0.0, 2.0)
	g.wardrobe.worn.clear()  # they are out of sight: the Hollows on land start with a full wardrobe

func grave(prop: String, near: Vector3, from: float, to: float, least: float, most: float, solid := false) -> Vector3:
	var p := sea_spot(least, most, 12.0, near, from, to)
	if p != Vector3.INF:
		sink(prop, p, solid)
		graves.append(p)
	return p

func sink(prop: String, p: Vector3, solid := false) -> MeshInstance3D:
	var item: MeshInstance3D = g.props.put(prop, g, Vector3(p.x, g.ground_surface_height(p)-0.05, p.z), Vector3(0, rng.randf()*360.0, 0), solid)
	item.material_override = coat(SWAY.get(prop, 0.0))
	item.visibility_range_end = 90.0
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return item

func net(by: Vector3, from: float, to: float) -> void:
	if by == Vector3.INF:
		return
	var p := by+Vector3.RIGHT.rotated(Vector3.UP, rng.randf()*TAU)*rng.randf_range(from, to)
	if depth(p) > 3.0:
		sink("ghost_net", p)

# Someone who went into the water before you: tied to a stone by one ankle, arms afloat. Whenever you look away they
# turn to you (story/dressing.gd). They do nothing else, ever.
func drown(p: Vector3) -> void:
	if p == Vector3.INF or depth(p) < 2.8:
		return
	var body: Node3D = preload("res://creatures/Hollow.scn").instantiate()
	g.add_child(body)
	body.position = Vector3(p.x, g.ground_surface_height(p)+0.1, p.z)
	body.rotation.y = rng.randf()*TAU
	(body.get_node("Skeleton") as Node3D).position = -ANKLE   # they turn about the rope
	g.wardrobe.dress(body, ["passenger", "fisherman"][rng.randi()%2])
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = 90.0
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var moves := AnimationPlayer.new()
	body.add_child(moves)
	moves.add_animation_library("", preload("res://creatures/Hollow_anims.res"))
	moves.play("drowned")
	moves.seek(rng.randf()*8.0)
	var stone := sink("weight", p)
	stone.position -= ROPE.rotated(Vector3.UP, stone.rotation.y)
	g.story.dressing.watches(body, 180.0, moves)
