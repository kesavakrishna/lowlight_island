extends RefCounted
# Expedition stage 5 (STORY.md): optional sites. None is needed to escape; together they hold the three
# pages of the hidden ending and the gear that makes the expedition easier.
#   Shipwreck       On an offshore islet (wade the shoals near low tide): flare gun with flares, decoys, a page.
#   Sunken plane    Half under water in the marsh nearest the crash: bandages, a page.
#   Abandoned village  Roofless huts at the edge of a plain: planks, glow sticks, a bandage, a page.
#   Watchtower      On a plain: climb it, then look through the binoculars (Z) to mark creatures within 300 m.
#   Sinkhole        In the forest near the old mine: climb down a rope straight into the mine chamber
#                   (and back up the rope hanging there). A shortcut, but it lands you beside the nest.

var g   # island.gd
var s   # story/expedition.gd
var rng := RandomNumberGenerator.new()

var shipwreck := Vector3.ZERO
var plane := Vector3.ZERO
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
	var hull: StaticBody3D = s.wall(shipwreck+Vector3.UP*0.9, Vector3(3.2, 2.4, 9.0), yaw, Color("4b3a2c"))
	hull.rotate_object_local(Vector3.BACK, 0.35)
	var mast: MeshInstance3D = s.wood(g, shipwreck+face*1.5+Vector3.UP*3.0, Vector3(0.25, 5.5, 0.25), Color("3d3025"))
	mast.rotation.z = 0.6
	var side_dir := face.cross(Vector3.UP)
	var crate_at: Vector3 = s.ground(shipwreck+side_dir*3.0)
	s.wood(g, crate_at+Vector3.UP*0.3, Vector3(0.8, 0.6, 0.6), Color("7c6141"))
	var gun: Node3D = s.item_node(crate_at+Vector3.UP*0.6, Vector3(0.32, 0.14, 0.12), Color("c4462e"))
	s.add_pickup("flaregun", gun.position, "Take the flare gun (3 flares)", "flaregun", -1, gun, "FLARE GUN")
	var box_at: Vector3 = s.ground(shipwreck+side_dir*3.0+face*1.6)
	var decoys: Node3D = s.item_node(box_at, Vector3(0.4, 0.25, 0.3), Color("8a7a52"))
	s.add_pickup("decoys", decoys.position, "Take the decoys (+2)", "decoys", -1, decoys, "DECOYS")
	var page_at: Vector3 = s.ground(shipwreck-side_dir*2.6)
	s.add_pickup("page_ship", page_at, "Read the logbook", "", 7, s.page_node(page_at), "LOG PAGE")
	g.marker_at(shipwreck, "SHIPWRECK", 4.0)

func build_plane() -> void:
	var face := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var water := -0.23
	var root := Node3D.new()
	g.add_child(root)
	root.position = Vector3(plane.x, water-0.5, plane.z)
	root.rotation.y = s.yaw_of(face)
	var body := CylinderMesh.new()
	body.top_radius = 0.95
	body.bottom_radius = 0.8
	body.height = 9.0
	var fuselage: MeshInstance3D = g.mesh(root, body, Vector3.ZERO, Color("8f9a96"))
	fuselage.rotation.x = PI*0.5
	fuselage.rotation.z = 0.15
	var wing := BoxMesh.new()
	wing.size = Vector3(11.0, 0.18, 1.6)
	var w: MeshInstance3D = g.mesh(root, wing, Vector3(0, -0.3, -0.6), Color("7d8984"))
	w.rotation.z = 0.12
	var tail := BoxMesh.new()
	tail.size = Vector3(0.15, 1.8, 1.4)
	g.mesh(root, tail, Vector3(0, 1.0, 4.2), Color("7d8984"))
	var nose: Vector3 = plane+face*-4.0
	var bag_at := Vector3(plane.x, water+0.55, plane.z)+face.cross(Vector3.UP)*0.0
	var top: StaticBody3D = g.box(Vector3(plane.x, water+0.4, plane.z), Vector3(1.4, 0.1, 4.0), Color("8f9a96"))  # walkable roof of the cabin
	top.rotation.y = s.yaw_of(face)
	var kit: Node3D = s.item_node(bag_at, Vector3(0.36, 0.22, 0.24), Color("d9d4c7"))
	s.add_pickup("bandages_plane", kit.position, "Take the medical kit (2 bandages)", "bandages2", -1, kit, "MEDICAL KIT")
	var page_at := Vector3(plane.x, water+0.46, plane.z)+face*1.8
	var manifest: Node3D = s.page_node(page_at)
	s.add_pickup("page_plane", page_at, "Read the flight manifest", "", 8, manifest, "")
	g.marker(manifest, "LOG PAGE", 0.35)
	g.marker_at(Vector3(plane.x, water, plane.z), "SUNKEN PLANE", 2.2)

func build_village() -> void:
	var stone := Color("7b7468")
	for k in range(4):
		var a := k*TAU/4.0+rng.randf_range(-0.3, 0.3)
		var c: Vector3 = s.ground(village+Vector3(cos(a), 0, sin(a))*rng.randf_range(7.0, 10.0))
		var yaw := rng.randf()*TAU
		var basis := Basis(Vector3.UP, yaw)
		var right := basis.x
		var fwd := basis.z
		for side_sign in [-1.0, 1.0]:  # ruined walls of uneven height, one wall missing
			var h := rng.randf_range(0.8, 2.2)
			s.wall(c+right*side_sign*1.8+Vector3.UP*h*0.5, Vector3(0.3, h, 3.6), yaw, stone, true)
		var back_h := rng.randf_range(1.0, 2.4)
		s.wall(c-fwd*1.8+Vector3.UP*back_h*0.5, Vector3(3.6, back_h, 0.3), yaw, stone, true)
	var well := CylinderMesh.new()
	well.top_radius = 0.9
	well.bottom_radius = 1.0
	well.height = 0.9
	var w: MeshInstance3D = g.mesh(g, well, village+Vector3.UP*0.45, stone)
	g.surface(w, stone, Vector3(13, 17, 13), 0.5, true)
	var planks: Node3D = s.item_node(s.ground(village+g.axis*2.5), Vector3(1.1, 0.4, 0.6), Color("93714c"))
	s.add_pickup("planks_village", planks.position, "Take the planks (+6)", "planks", -1, planks, "PLANKS")
	var sticks: Node3D = s.item_node(s.ground(village-g.axis*2.5), Vector3(0.3, 0.12, 0.2), Color("7cff9a"), true)
	s.add_pickup("glowsticks", sticks.position, "Take the glow sticks (6)", "glowsticks", -1, sticks, "GLOW STICKS")
	var kit: Node3D = s.item_node(s.ground(village+g.side*2.5), Vector3(0.3, 0.18, 0.2), Color("d9d4c7"))
	s.add_pickup("bandage_village", kit.position, "Take the bandage", "bandage", -1, kit, "BANDAGE")
	var page_at: Vector3 = s.ground(village-g.side*2.0)
	s.add_pickup("page_village", page_at, "Read the notice", "", 9, s.page_node(page_at), "LOG PAGE")
	g.marker_at(village, "ABANDONED VILLAGE", 3.0)

func build_tower() -> void:
	var height := 8.0
	var wood := Color("6f5235")
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var foot: Vector3 = s.ground(tower+Vector3(c.x, 0, c.y)*1.3)
		s.wood(g, Vector3(foot.x, (foot.y+tower.y+height)*0.5, foot.z), Vector3(0.25, tower.y+height-foot.y+0.4, 0.25), wood)
	var deck: StaticBody3D = g.box(tower+Vector3.UP*(height-0.15), Vector3(3.2, 0.3, 3.2), wood)
	g.surface(deck.get_child(0), wood, Vector3(6, 6, 0.75), 0.38)
	for side_dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var rail: StaticBody3D = g.box(tower+side_dir*1.55+Vector3.UP*(height+0.5), Vector3(0.12, 1.0, 3.2) if side_dir.x != 0 else Vector3(3.2, 1.0, 0.12), wood)
		g.surface(rail.get_child(0), wood, Vector3(6, 6, 0.75), 0.38)
	var roof: StaticBody3D = g.box(tower+Vector3.UP*(height+2.4), Vector3(3.6, 0.15, 3.6), Color("4f3d2b"), false)
	roof.rotation.y = 0.0
	tower_top = tower+Vector3.UP*height
	var ladder := Node3D.new()  # ladder on the +x side, through a gap in the rail
	g.add_child(ladder)
	ladder.position = s.ground(tower+Vector3.RIGHT*1.9)
	for z in [-0.4, 0.4]:
		s.wood(ladder, Vector3(0, (height+0.6)*0.5, z), Vector3(0.1, height+0.6, 0.1), Color("806346"))
	for i in range(int(height/0.4)):
		s.wood(ladder, Vector3(0, 0.3+i*0.4, 0), Vector3(0.08, 0.07, 0.8), Color("a07b54"))
	g.marker_at(tower, "WATCHTOWER", height+3.2)

func build_sinkhole() -> void:
	var pit := MeshInstance3D.new()
	var hole := CylinderMesh.new()
	hole.top_radius = 3.6
	hole.bottom_radius = 3.6
	hole.height = 0.06
	pit.mesh = hole
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.01, 0.01, 0.012)
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pit.material_override = black
	g.add_child(pit)
	pit.position = sinkhole+Vector3.UP*0.05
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
	var line := CylinderMesh.new()
	line.top_radius = 0.03
	line.bottom_radius = 0.03
	line.height = 3.0
	g.mesh(g, line, sinkhole+Vector3.UP*0.5, Color("b39a64"))
	# The rope's other end hangs in the mine chamber.
	chamber_rope = s.cell_center(Vector2i(1, -1 if s.mine_cells.has(Vector2i(1, -1)) else 1))
	var rope2 := CylinderMesh.new()
	rope2.top_radius = 0.03
	rope2.bottom_radius = 0.03
	rope2.height = 3.0
	g.mesh(g, rope2, chamber_rope+Vector3.UP*1.5, Color("b39a64"))
	g.marker_at(sinkhole, "SINKHOLE", 2.0)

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
	if on_tower() and s.items.has("binoculars") and Input.is_physical_key_pressed(KEY_Z) and marks.is_empty():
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
