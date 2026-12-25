extends RefCounted
# Expedition stage 5 (STORY.md): optional sites. None is needed to escape; together they hold the three
# pages of the hidden ending and the gear that makes the expedition easier.
#   Shipwreck       On an offshore islet (wade the shoals near low tide): a case of distress flares, decoys, a page.
#   Sunken plane    Half under water in the marsh nearest the crash: bandages, a page.
#   Abandoned village  Roofless huts at the edge of a plain: planks, glow sticks, a bandage, a page.
#   Watchtower      On a plain: climb it, then look through the binoculars (Z) to mark creatures within 300 m.
#   Sinkhole        In the forest near the old mine: climb down a rope straight into the mine chamber
#                   (and back up the rope hanging there). A shortcut, but it lands you beside the nest.

const PIT := 3.6   # metres from the sinkhole's middle to its edge

var g   # island.gd
var s   # story/expedition.gd
var rng := RandomNumberGenerator.new()

var shipwreck := Vector3.ZERO
var plane := Vector3.ZERO
var plane_face := Vector3.FORWARD   # along its fuselage (story/skiff.gd puts the petrol on its roof)
var village := Vector3.ZERO
var tower := Vector3.ZERO
var sinkhole := Vector3.ZERO
var tower_top := Vector3.ZERO
var chamber_rope := Vector3.ZERO
var marks: Array = []          # [Label3D, seconds]
var spotted := 0

func setup(game, story) -> void:
	g = game
	s = story
	rng.seed = int(g.world_seed)*4421+9

# ---- planning -----------------------------------------------------------------------------------

func plan() -> void:
	plan_shipwreck()
	plan_plane()
	plan_village()
	plan_tower()
	plan_sinkhole()

func plan_shipwreck() -> void:
	var best := Vector3.INF
	for islet in [7, 8]:
		var lobe: Vector4 = g.landforms[islet]
		var centre: Vector3 = g.axis*lobe.x+g.side*lobe.y
		for attempt in range(400):
			var a := rng.randf()*TAU
			var p := centre+Vector3(cos(a), 0, sin(a))*rng.randf_range(0.0, 34.0)
			var h: float = g.ground_surface_height(p)
			if g.coast_depth(p) > 2.0 and h > 0.0 and h < 9.0 and g.ground_grade(p) < 0.5:
				best = p
				break
		if best != Vector3.INF:
			break
	if best == Vector3.INF:  # no islet beach: a mainland beach far out
		for attempt in range(4000):
			var p: Vector3 = s.random_land(500.0, 1050.0)
			var h: float = g.ground_surface_height(p)
			if g.coast_depth(p) > 3.0 and g.coast_depth(p) < 15.0 and h > 0.0 and h < 10.0 and g.ground_grade(p) < 0.5 and p.distance_to(s.lighthouse) > 60.0:
				best = p
				break
	if best == Vector3.INF:  # last resort: along the shore from the lighthouse
		best = s.lighthouse+s.sea_dir.cross(Vector3.UP)*40.0
	shipwreck = s.ground(best)
	s.reserve(shipwreck, 7.0)

func plan_plane() -> void:
	var marsh: Vector3 = g.swamps[0]
	var size: Vector2 = g.basin_sizes[0]
	plane = marsh
	for attempt in range(300):
		var p := marsh+Vector3(rng.randf_range(-size.x, size.x), 0, rng.randf_range(-size.y, size.y))*0.5
		if g.swamp_weight(p) > 0.8:
			plane = p
			break
	plane.y = g.ground_surface_height(plane)

func plan_village() -> void:
	var found := false
	for plain in g.plains:
		var centre: Vector3 = g.axis*plain.x+g.side*plain.y
		for attempt in range(120):
			var a := rng.randf()*TAU
			var p: Vector3 = centre+Vector3(cos(a), 0, sin(a))*plain.z*rng.randf_range(0.7, 0.95)
			if s.dry(p, 25.0) and s.flat_span(p, 10.0) < 2.5 and not g.karst.in_rock(p, 14.0):
				village = s.ground(p)
				found = true
				break
		if found:
			break
	if not found:
		for attempt in range(3000):
			var p: Vector3 = s.random_land(250.0, 900.0)
			if s.dry(p, 25.0) and s.flat_span(p, 10.0) < 2.5 and not g.karst.in_rock(p, 14.0):
				village = s.ground(p)
				break
	# The plains often have a lake in the middle. If the village landed in it, move it to dry ground close by, with its own
	# dice so that no other place moves.
	var dice := RandomNumberGenerator.new()
	dice.seed = int(g.world_seed)*31+7
	var middle := village
	for attempt in range(4000):
		if g.freshwater_distance(village) > 12.0:
			break
		var p: Vector3 = middle+Vector3.RIGHT.rotated(Vector3.UP, dice.randf()*TAU)*dice.randf_range(12.0, 40.0+attempt*0.06)
		if g.freshwater_distance(p) > 12.0 and s.dry(p, 25.0) and s.flat_span(p, 10.0) < 2.5+attempt*0.001 and not g.karst.in_rock(p, 14.0) and s.indoor_at(p) == 0.0 and [s.cabin, s.station, s.camp, s.lighthouse, s.hut].all(func(site: Vector3) -> bool: return site.distance_to(p) > 45.0):
			village = s.ground(p)
	s.reserve(village, 16.0)

func plan_tower() -> void:
	tower = Vector3.INF
	var plains: Array = g.plains.duplicate()
	plains.reverse()
	for plain in plains:
		var centre: Vector3 = g.axis*plain.x+g.side*plain.y
		for attempt in range(60):
			var p: Vector3 = centre+Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))*plain.z*0.4
			if s.dry(p, 25.0) and s.flat_span(p, 3.0) < 1.0 and p.distance_to(village) > 40.0 and not g.karst.in_rock(p, 5.0):
				tower = s.ground(p)
				break
		if tower != Vector3.INF:
			break
	if tower == Vector3.INF:
		tower = s.ground(village+g.axis*60.0)
	s.reserve(tower, 5.0)

func plan_sinkhole() -> void:
	var mouth: Vector3 = s.cell_center(s.mine_cells.back())
	sinkhole = s.ground(mouth+g.axis*90.0)
	for attempt in range(1500):
		var a := rng.randf()*TAU
		var p := mouth+Vector3(cos(a), 0, sin(a))*rng.randf_range(50.0, 140.0)
		if s.dry(p, 15.0) and s.flat_span(p, 5.5) < 1.2 and not g.karst.in_rock(p, 8.0) and g.freshwater_distance(p) > 6.0 and s.indoor_at(p) == 0.0:
			sinkhole = s.ground(p)
			break
	s.reserve(sinkhole, 7.0)

# ---- building -----------------------------------------------------------------------------------

func build() -> void:
	build_shipwreck()
	build_plane()
	build_village()
	build_tower()
	build_sinkhole()

func build_shipwreck() -> void:
	var face: Vector3 = Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var yaw: float = s.yaw_of(face)
	s.dressing.boat(shipwreck, face)
	var side_dir := face.cross(Vector3.UP)
	var crate_at: Vector3 = s.ground(shipwreck+side_dir*3.0)
	s.item_node("crate", crate_at, face)
	var flares: Node3D = s.item_node("signal_case", crate_at+Vector3.UP*0.49, face)
	s.add_pickup("flaregun", flares.position, "Take the distress signals (3 flares)", "flaregun", -1, flares)
	var box_at: Vector3 = s.ground(shipwreck+side_dir*3.0+face*1.6)
	var decoys: Node3D = s.item_node("clocks", box_at, face)
	s.add_pickup("decoys", decoys.position, "Take the decoys (+2)", "decoys", -1, decoys)
	var page_at: Vector3 = s.ground(shipwreck-side_dir*2.6)
	s.add_pickup("page_ship", page_at, "Read the logbook", "", 7, s.page_node(page_at))
	g.name_place(shipwreck, "Shipwreck")

func build_plane() -> void:
	var face := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	plane_face = face
	var water: float = g.water.surface_at(plane)
	s.dressing.sunken_plane(Vector3(plane.x, water+0.42, plane.z), face)
	var nose: Vector3 = plane+face*-4.0
	var bag_at := Vector3(plane.x, water+0.55, plane.z)+face.cross(Vector3.UP)*0.0
	var top: StaticBody3D = g.box(Vector3(plane.x, water+0.4, plane.z), Vector3(1.4, 0.1, 4.0), Color("8f9a96"))  # walkable roof of the cabin
	top.rotation.y = s.yaw_of(face)
	top.hide()  # the modelled roof is just above it
	var kit: Node3D = s.item_node("medkit", bag_at, face)
	s.add_pickup("bandages_plane", kit.position, "Take the medical kit (2 bandages)", "bandages2", -1, kit)
	var page_at := Vector3(plane.x, water+0.46, plane.z)+face*1.8
	var manifest: Node3D = s.page_node(page_at)
	s.add_pickup("page_plane", page_at, "Read the flight manifest", "", 8, manifest)
	g.name_place(Vector3(plane.x, water, plane.z), "Sunken Plane")

func build_village() -> void:
	for k in range(4):
		var a := k*TAU/4.0+rng.randf_range(-0.3, 0.3)
		var c: Vector3 = s.ground(village+Vector3(cos(a), 0, sin(a))*rng.randf_range(7.0, 10.0))
		g.props.put("ruin_a" if k%2 == 0 else "ruin_b", g, c, Vector3(0, rng.randf()*360.0, 0), true)
		for i in 3:
			rng.randf()  # once the heights of its walls: still drawn, so that everything after this stays where it was
	g.props.put("well", g, village, Vector3(0, 25, 0), true)
	s.dressing.village(village)
	var planks: Node3D = s.item_node("plank_stack", s.ground(village+g.axis*2.5), g.axis)
	s.add_pickup("planks_village", planks.position, "Take the planks (+6)", "planks", -1, planks)
	var sticks: Node3D = s.item_node("glow_box", s.ground(village-g.axis*2.5), g.axis)
	s.add_pickup("glowsticks", sticks.position, "Take the glow sticks (6)", "glowsticks", -1, sticks)
	var kit: Node3D = s.item_node("bandage", s.ground(village+g.side*2.5), g.axis)
	s.add_pickup("bandage_village", kit.position, "Take the bandage", "bandage", -1, kit)
	var blade: Node3D = s.machete.blade_node(s.ground(village+(g.axis+g.side).normalized()*2.8), g.side)
	s.add_pickup("machete", blade.position, "Take the machete", "machete", -1, blade)
	var page_at: Vector3 = s.ground(village-g.side*2.0)
	s.add_pickup("page_village", page_at, "Read the notice", "", 9, s.page_node(page_at))
	g.name_place(village, "Abandoned Village")

func build_tower() -> void:
	var height := 8.0
	var wood := Color("6f5235")
	g.props.put("watch_tower", g, tower)
	g.box(tower+Vector3.UP*(height-0.15), Vector3(3.2, 0.3, 3.2), wood).get_child(0).hide()  # what you stand on and lean against
	for side_dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		g.box(tower+side_dir*1.55+Vector3.UP*(height+0.5), Vector3(0.12, 1.0, 3.2) if side_dir.x != 0 else Vector3(3.2, 1.0, 0.12), wood).get_child(0).hide()
	tower_top = tower+Vector3.UP*height
	s.dressing.tower(tower_top)
	g.props.put("ladder", g, s.ground(tower+Vector3.RIGHT*1.75))  # on the +x side, up to a gap in the rail
	g.name_place(tower, "Watchtower")

func build_sinkhole() -> void:
	# The ground can't be cut open, so the hole is painted on: a skin that lies on the ground and shows the walls of the
	# shaft that would be under it.
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 5:
		for k in 24:
			var p := sinkhole+Vector3(cos(k*TAU/24.0), 0, sin(k*TAU/24.0))*PIT*ring/4.0
			skin.set_normal(Vector3.UP)
			skin.add_vertex(s.ground(p)+Vector3.UP*0.08)
	for ring in 4:
		for k in 24:
			var a := ring*24+k
			var b := ring*24+(k+1)%24
			for v in [a, a+24, b, b, a+24, b+24]:
				skin.add_index(v)
	var pit := MeshInstance3D.new()
	pit.mesh = skin.commit()
	pit.material_override = ShaderMaterial.new()
	pit.material_override.shader = preload("res://world/pit.gdshader")
	pit.material_override.set_shader_parameter("middle", sinkhole)
	pit.material_override.set_shader_parameter("radius", PIT)
	pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(pit)
	var rock: ArrayMesh = g.rock_mesh()
	for k in range(14):  # boulder rim the player cannot step through (karst.add_boulder skips reserved ground)
		var a := k*TAU/14.0
		var size := rng.randf_range(1.6, 2.0)
		g.solid_rock(rock, s.ground(sinkhole+Vector3(cos(a), 0, sin(a))*4.6)+Vector3.UP*size*0.25, Vector3(size*1.3, size, size*1.3))
	for k in range(6):  # the island's own night-glowing colonies round the rim
		var a := k*TAU/6.0+0.3
		var bud := MeshInstance3D.new()
		bud.mesh = g.flora["Blue Bud Colony"]
		g.add_child(bud)
		bud.position = s.ground(sinkhole+Vector3(cos(a), 0, sin(a))*6.4)
		bud.rotation.y = rng.randf()*TAU
		bud.scale = Vector3.ONE*rng.randf_range(0.8, 1.3)
	s.dressing.rope(sinkhole+Vector3.UP*2.0, 3.0)
	# The rope's other end hangs in the mine chamber.
	chamber_rope = s.cell_center(Vector2i(1, -1 if s.mine_cells.has(Vector2i(1, -1)) else 1))
	s.dressing.rope(chamber_rope+Vector3.UP*3.0, 3.0)
	g.name_place(sinkhole, "Sinkhole")

# ---- interaction --------------------------------------------------------------------------------

func on_tower() -> bool:
	var p: Vector3 = g.player.position
	return Vector2(p.x-tower.x, p.z-tower.z).length() < 1.8 and p.y > tower.y+6.5

func action() -> String:
	var p: Vector3 = g.player.position
	if Vector2(p.x-tower.x, p.z-tower.z).length() < 3.0 and p.y < tower.y+2.0:
		return "tower_up"
	if on_tower() and Vector2(p.x-tower.x-1.3, p.z-tower.z).length() < 1.0:
		return "tower_down"
	if Vector2(p.x-sinkhole.x, p.z-sinkhole.z).length() < 6.5 and absf(p.y-sinkhole.y) < 3.0:
		return "sink_down"
	if p.distance_to(chamber_rope) < 1.6:
		return "sink_up"
	return ""

func label(key: String) -> String:
	return {"tower_up": "Climb the watchtower", "tower_down": "Climb down", "sink_down": "Climb down the rope into the dark",
		"sink_up": "Climb the rope up to the sinkhole"}.get(key, "")

func interact(key: String) -> bool:
	var foot: Vector3 = s.ground(tower+Vector3.RIGHT*2.2)
	match key:
		"tower_up":
			g.climb_path = PackedVector3Array([foot, foot+Vector3.UP*(tower_top.y-foot.y+0.3), tower_top+Vector3.RIGHT*0.6+Vector3.UP*0.05])
		"tower_down":
			g.climb_path = PackedVector3Array([foot+Vector3.UP*(tower_top.y-foot.y+0.3), foot])
		"sink_down":
			g.player.position = chamber_rope+Vector3.UP*0.1
			g.player.velocity = Vector3.ZERO
			g.show_message("You slide down the rope into the dark. Something breathes nearby.", 3.5)
		"sink_up":
			var a := rng.randf()*TAU
			g.player.position = s.ground(sinkhole+Vector3(cos(a), 0, sin(a))*6.8)+Vector3.UP*0.1
			g.player.velocity = Vector3.ZERO
		_:
			return false
	g.perch = null
	return true

# Binoculars from the watchtower: mark every creature within 300 m for 12 s.
func update(delta: float) -> void:
	for i in range(marks.size()-1, -1, -1):
		marks[i][1] -= delta
		if marks[i][1] <= 0.0:
			marks[i][0].queue_free()
			marks.remove_at(i)
	if on_tower() and s.items.has("binoculars") and g.Prefs.pressed("binoculars") and marks.is_empty():
		spot()

func spot() -> void:
	spotted = 0
	var bodies: Array = []
	for c in g.population.list:
		if g.population.night_out(c) or c.kind != "Hollow":
			bodies.append(c.body)
	for sl in s.sleepers:
		bodies.append(sl.body)
	if not s.threats.lowlight.is_empty():
		bodies.append(s.threats.lowlight.body)
	for body in bodies:
		if body.position.distance_to(g.player.position) > 300.0:
			continue
		var tag := Label3D.new()
		tag.text = "!"
		tag.font_size = 64
		tag.fixed_size = true
		tag.pixel_size = 0.0016
		tag.no_depth_test = true
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = Color("ff6a4a")
		body.add_child(tag)
		tag.position.y = 2.6/maxf(body.scale.y, 0.01)
		marks.append([tag, 12.0])
		spotted += 1
	g.show_message("From up here you spot %d creature%s." % [spotted, "" if spotted == 1 else "s"], 3.0)
