extends Node
# Expedition mode, "The Last Signal" (STORY.md stages 1 and 2). Enabled from Expedition.cmd
# (-- --expedition) or X on the title screen; the six-minute rescue never creates this node.
#
# The island calls, in order:
#   plan()      right after place_karst(), before any tree is planted: picks and reserves every site
#   build()     at the end of build_world(): builds the sites, items, rope climbs and the mine's Hollows
#   populate()  after the population is set up: Thornbacks at the summit, Veilcaps by the drowned lab
#   step(delta) every unpaused game step
# Story: a page at the wreck leads to the keeper's cabin; the keeper's journal names three lighthouse
# parts (Power Core in the mine under a karst tower, Lens in the flooded lake lab, Fuel at the summit
# station) and two tools (diving mask at the fisherman's hut, rope and grapple at the gorge camp).
# Fit all three, light the lamp, survive the night it draws, and board the ship at the jetty at dawn.

const CELL := 3.0              # mine grid cell (m)
const BREATH_HELD := 5.0       # seconds under water without the mask
const BREATH_MASK := 45.0
const PRY_TIME := 6.0          # seconds crouched at the locker to free the lens
const PARTS := ["core", "lens", "fuel"]
const PART_NAMES := {"core": "Power Core", "lens": "Lens", "fuel": "Fuel"}

# Each page: its name, where it was, and what is written on it: [whose hand (ui/journal.gd), the words].
const PAGES := [
	["A page by the wreck", "Pinned under a stone beside your wreck, as if left for whoever came next",
		[["keeper", "The light on the far headland still works, but not without its parts. Don't follow it in the dark. Find my cabin first: inland, in the trees, where the canopy closes. Everything you need is in my journal there. Stay low after sunset. They follow light.\n\n- K."]]],
	["The keeper's journal", "On the table in his cabin",
		[["keeper", "The lamp has been dark since the last storm. Three parts are missing, and I hid each where I thought nothing would follow:\n\nTHE POWER CORE - down the old mine beneath the stone tower. The Hollows sleep in there now. No light, no running.\n\nTHE LENS - the research team's, lost when their lab flooded in the lake. You will have to go under. The fisherman's hut on the shore has a mask.\n\nTHE FUEL - the last can is at the weather station on the summit. Thornbacks walk those slopes. The gorge camp below the waterfall has rope and a grapple for the cliffs.\n\nBring all three to the lighthouse and light it. A ship still watches for that light. But it is not the only thing that will see it."]]],
	["Mine foreman's note, 1951", "Down the old mine",
		[["printer", "We broke into a hollow behind the seam and something was asleep in it. We sealed it and walked away."],
		["keeper", "I opened it again to hide the core where nothing would dare go. Turn your light off. They wake to light and to running feet."]]],
	["Research log, 1984", "In the flooded lab",
		[["careful", "The Veilcaps feel footsteps through the ground. Wood and water carry nothing; walk the boards.\n\nThe lab is lost. The lens is in the locker at the back. The locker sticks, you have to stay down with it, and the water is colder than you think."]]],
	["Weather station, final entry", "On the summit",
		[["careful", "Storm on the ridge. The mast lights drew them up the slope. Thornbacks don't climb, but they wait.\n\nWe are going down the rope by the cliff tonight. If anyone finds this, the fuel is on the bench. Leave the lights off."]]],
	["Climber's tag", "Tied to the crate at the gorge camp",
		[["printer", "Rope and grapple. Iron stakes are set at the top of the waterfall cliff and on a cliff below the summit. Hook on, climb, and save yourself the long way round."]]],
	["Fisherman's slate", "In the hut on the shore",
		[["shaky", "Mask is on the hook. Don't stay under longer than you can count."]]],
	["The keeper's last entry", "Wrapped in oilcloth in the wreck's cabin",
		[["keeper", "I lit the lamp once, alone, the night the supply boat came. It saw the light. So did they. I closed the door and listened to them at it until dawn, and when the boat came in I could not make myself open it.\n\nI am taking this boat out past the islets instead. If the light ever shines again, it was not me who lit it. Close the door. Keep planks by you. Do not open it until the sky is grey."]]],
	["Flight manifest, 1962", "Soaked, in the plane in the marsh: eleven names, a cargo of medical supplies, and this in pencil on the back",
		[["careful", "Four of us made the village. The others went for the light. We heard them all night. Don't go for the light unless you can hold it."]]],
	["Village notice", "Nailed to a post by the well, the paint nearly gone. Someone has scratched underneath",
		[["printer", "BY ORDER OF THE KEEPER: NO FIRES AFTER DARK. NO RUNNING. NO LIGHTS ON THE RIDGE IN A STORM. THE TOWER IS FOR WATCHING, NOT FOR SIGNALLING."],
		["shaky", "the tower lets you see where they sleep"]]],
	["The keeper's note in the skiff", "Tucked under the seat of a skiff pulled up on a far beach",
		[["keeper", "I've taken the motor apart. If I can't trust myself with a boat at night, nobody else gets one.\n\nTHE MOTOR HEAD - in the old wreck.\nTHE PETROL - a can in the plane in the marsh.\nTHE OARS - with the nets in the fisherman's hut.\n\nIt only floats on the night tide. The motor is slow to warm and as loud as a gun, and they will all come to it. Have everyone at the water before you pull the cord."]]],
]
const SAVE_PATH := "user://expedition_save.json"
const LORE_PATH := "user://expedition_lore.json"
const DOOR_START := 100.0
const DOOR_MAX := 340.0
const HURT_FALL := -13.5        # landing speed (m/s) of about a 5 m fall: injured
const DEADLY_FALL := -21.0      # about 12 m: fatal (as is any hard landing while injured)

var g                                  # the island (island.gd)
var rng := RandomNumberGenerator.new()

# Sites (all positions on the ground)
var cabin := Vector3.ZERO
var cabin_dir := Vector3.FORWARD       # the door faces this way
var cabin_floor := Vector3.ZERO        # the middle of the room
var lighthouse := Vector3.ZERO
var lighthouse_door := Vector3.ZERO
var jetty_end := Vector3.ZERO
var sea_dir := Vector3.FORWARD
var tower := Vector3.ZERO              # karst tower above the mine (x, radius, z)
var mine_start := Vector3.ZERO         # centre of mine cell (0,0)
var mine_dir := Vector3.FORWARD        # from the tower out towards the entrance
var mine_cells: Array[Vector2i] = []
var mine_floor := {}                   # Vector2i -> ground height
var lab := Vector3.ZERO                # lake lab centre; y = floor height
var lab_dir := Vector3.FORWARD         # from the lab towards its walkway and the shore
var lab_floor := -1.2
var shore := Vector3.ZERO              # walkway's shore end
var hut := Vector3.ZERO
var station := Vector3.ZERO
var camp := Vector3.ZERO
var ropes: Array = []                  # [foot, top, path up (PackedVector3Array)]

# State
var pickups: Array = []                # {id, pos, node, label, item, page, taken}
var items := {}                        # item id -> true
var installed := {}
var pages: Array[int] = []
var lit := false
var saw_night_lit := false
var ship_ready := false
var day := 1
var intro := 0.0
var flashes_done := false
var breath := 1.0
var submerged := false
var prying := false
var pry_progress := 0.0
var sleepers: Array = []               # {body, anim, home, state, stir, heading, timer}
var stir := 0.0                        # loudest sleeper disturbance (for the HUD)
var last_player := Vector3.ZERO
var alert_timer := 0.0
var player_speed := 0.0
var flares := 0
var bandages := 1                      # a first-aid kit from the wreck
var glowsticks := 0
var injured := false
var last_vy := 0.0
var door_closed := false
var door_broken := false
var door_hp := DOOR_START
var door_body: StaticBody3D
var collapsed: Array[int] = []         # rope climbs buried by landslides
static var save_path := SAVE_PATH     # tests point these elsewhere so a real save is never touched
static var lore_path := LORE_PATH
var pending := {}                      # save data to restore once the island is built
var held_by := {}                      # co-op: item id -> peer carrying it (parts show as found for the whole crew)
const CREW_SAVE_PATH := "user://expedition_crew_save.json"
static var crew_save_path := CREW_SAVE_PATH
var threats = preload("res://story/threats.gd").new()
var weather = preload("res://story/weather.gd").new()
var sites = preload("res://story/sites.gd").new()
var dressing = preload("res://story/dressing.gd").new()  # the furniture and traces in every place
var gear = preload("res://story/gear.gd").new()          # the lantern, smoke pots and bitter herbs
var zipline = preload("res://story/zipline.gd").new()    # the old cable down from the summit
var skiff = preload("res://story/skiff.gd").new()        # the keeper's skiff: the second way off
var machete = preload("res://story/machete.gd").new()    # the keeper's machete: planks from fallen trunks

# Built pieces
var lamp_light: OmniLight3D
var beam: SpotLight3D
var flare: MeshInstance3D
var loom: MeshInstance3D               # its light on the haze above the forest: all you see of it from the crash
var lamp_head: Node3D
var ship: Node3D
var locker_door: MeshInstance3D
var water_veil := ColorRect.new()
var journal := preload("res://ui/journal.gd").new()

# ---- planning (before the forest grows) ---------------------------------------------------------

# Co-op: the host runs the shared story (threats, the nest, days, weather rolls); every game runs its own
# player's breath, falls, injuries and gear. Solo play is host-only by definition.
func host() -> bool:
	return g.coop == null or g.coop.is_host

func coop() -> bool:
	return g.coop != null

func has_part(part: String) -> bool:
	return items.has(part) or held_by.has(part)

func plan() -> void:
	rng.seed = int(g.world_seed)*92821+5
	threats.setup(g, self)
	weather.setup(g, self)
	sites.setup(g, self)
	dressing.setup(g, self)
	gear.setup(g, self)
	zipline.setup(g, self)
	skiff.setup(self)
	machete.setup(self)
	plan_cabin()
	plan_lighthouse()
	plan_mine()
	plan_lab()
	plan_station()
	plan_camp()
	plan_ropes()
	sites.plan()
	zipline.plan()
	skiff.plan()
	dressing.clear_ground()

func reserve(p: Vector3, radius: float) -> void:
	g.karst.reserve(p, radius)
	g.tree_sites.append(Vector3(p.x, radius, p.z))

# Would a tree standing like this have a root across the start of the walkway to the lab?
func blocks_walkway(roots: PackedVector3Array, tree: Transform3D) -> bool:
	if Vector2(tree.origin.x-shore.x, tree.origin.z-shore.z).length() > 25.0:
		return false
	for root in roots:
		var p := tree*root
		var on_path := Geometry3D.get_closest_point_to_segment(p, shore, shore+lab_dir*4.0)
		if Vector2(p.x-on_path.x, p.z-on_path.z).length() < 1.4:
			return true
	return false

func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p), p.z)

func flat_span(p: Vector3, radius: float) -> float:
	var low := INF
	var high := -INF
	for k in range(9):
		var q: Vector3 = p if k == 8 else p+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*radius
		var h: float = g.ground_surface_height(q)
		low = minf(low, h)
		high = maxf(high, h)
	return high-low

func dry(p: Vector3, margin := 4.0) -> bool:
	return g.coast_depth(p) > margin and g.swamp_weight(p) < 0.2 and g.ground_surface_height(p) > -0.1

func random_land(near_u: float, far_u: float) -> Vector3:
	# World v7: the island surrounds the crash site, so "near" and "far" are distances in any direction.
	var a := rng.randf()*TAU
	return Vector3(cos(a), 0, sin(a))*rng.randf_range(maxf(near_u, 30.0), far_u)

# The keeper's cabin: in the forest, a few minutes inland, on level dry ground off the rescue route.
func plan_cabin() -> void:
	var best := Vector3.INF
	for attempt in range(3000):
		var relax := attempt/3000.0
		var a := rng.randf()*TAU
		var p := Vector3(cos(a), 0, sin(a))*rng.randf_range(140.0, 320.0+300.0*relax)
		if g.regional_cover(p) < 0.45*(1.0-relax) or not dry(p, 30.0) or flat_span(p, 5.0) > 1.2+relax:
			continue
		if not g.karst.site_ok(p, 7.0):
			continue
		best = p
		break
	if best == Vector3.INF:
		best = g.axis*200.0+g.side*120.0
	cabin = ground(best)
	cabin_dir = Vector3(-cabin.x, 0, -cabin.z).normalized()  # door towards the crash
	reserve(cabin, 8.0)

# The lighthouse: a low coastal headland far from the crash and the dock, with a jetty out to sea.
func plan_lighthouse() -> void:
	var best := Vector3.INF
	var score := -INF
	for attempt in range(5000):
		var p := random_land(-200.0, 1050.0)
		var depth: float = g.coast_depth(p)
		var far := Vector2(p.x, p.z).length()
		if depth < 7.0 or depth > 15.0 or far < 420.0 or p.distance_to(g.dock) < 220.0:
			continue
		var h: float = g.ground_surface_height(p)
		if h < 0.4 or h > 9.0 or flat_span(p, 3.5) > 1.4 or g.karst.in_rock(p, 6.0) or g.swamp_weight(p) > 0.05:
			continue
		var s := far*0.02+h*0.6-flat_span(p, 3.5)*3.0
		if s > score:
			score = s
			best = p
	if best == Vector3.INF:
		best = -g.dock.normalized()*600.0
	lighthouse = ground(best)
	# Seaward = down the coast_depth slope.
	var grad := Vector3(g.coast_depth(lighthouse+Vector3.RIGHT)-g.coast_depth(lighthouse+Vector3.LEFT), 0,
		g.coast_depth(lighthouse+Vector3.BACK)-g.coast_depth(lighthouse+Vector3.FORWARD))
	sea_dir = -grad.normalized() if grad.length() > 0.001 else -lighthouse.normalized()
	lighthouse_door = ground(lighthouse-sea_dir*3.6)
	jetty_end = lighthouse
	for i in range(140):
		jetty_end += sea_dir*0.5
		if g.coast_depth(jetty_end) < -7.0:
			break
	jetty_end.y = 0.3
	reserve(lighthouse, 9.0)

# The mine: a rock-roofed tunnel at the foot of a karst tower, winding in to a chamber against the tower.
func plan_mine() -> void:
	var shape: Array[Vector2i] = [Vector2i(0,-1), Vector2i(0,0), Vector2i(0,1), Vector2i(1,-1), Vector2i(1,0), Vector2i(1,1),
		Vector2i(2,0), Vector2i(3,0), Vector2i(4,0), Vector2i(4,1), Vector2i(4,2), Vector2i(5,2), Vector2i(6,2), Vector2i(7,2)]
	var towers: Array = []
	for s in g.karst.rock_sites:
		if s.y > 6.0:
			towers.append(s)
	towers.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return absf(Vector2(a.x, a.z).length()-450.0) < absf(Vector2(b.x, b.z).length()-450.0))
	var best_span := INF
	for t in towers:
		var centre := Vector3(t.x, 0, t.z)
		for k in range(16):
			var d := Vector3(cos(k*TAU/16.0), 0, sin(k*TAU/16.0))
			for flip in [1.0, -1.0]:
				var across: Vector3 = d.cross(Vector3.UP)*flip
				var start: Vector3 = centre+d*(t.y+3.5)
				var low := INF
				var high := -INF
				var ok := true
				for c in shape:
					var p: Vector3 = start+d*c.x*CELL+across*c.y*CELL
					if not dry(p, 10.0) or g.freshwater_distance(p) < 4.0 or g.ground_grade(p) > 0.5:
						ok = false
						break
					for s in g.karst.rock_sites:
						if s != t and Vector2(p.x-s.x, p.z-s.z).length() < s.y+4.0:
							ok = false
					var h: float = g.ground_surface_height(p)
					low = minf(low, h)
					high = maxf(high, h)
				# World v7: the approach outside the entrance must be walkable too (no cliff step at the mouth).
				for out in [0.8, 1.6, 2.4]:
					var q: Vector3 = start+d*(shape.back().x+out)*CELL+across*shape.back().y*CELL
					if not ok or not dry(q, 6.0) or g.ground_grade(q) > 0.5:
						ok = false
						break
					var hq: float = g.ground_surface_height(q)
					low = minf(low, hq)
					high = maxf(high, hq)
				if ok and high-low < best_span:
					best_span = high-low
					tower = t
					mine_dir = d
					mine_start = start
					mine_cells = shape.duplicate()
					if flip < 0.0:
						for i in range(mine_cells.size()):
							mine_cells[i] = Vector2i(mine_cells[i].x, -mine_cells[i].y)
		if best_span < 2.5:
			break
	if mine_cells.is_empty():
		# No tower suits: dig into a hillside instead, still on dry land.
		for attempt in range(2000):
			var p := random_land(200.0, 800.0)
			if dry(p, 20.0) and flat_span(p, 12.0) < 4.0 and not g.karst.in_rock(p, 20.0):
				mine_start = p
				break
		mine_dir = g.axis
		mine_cells = shape.duplicate()
	for c in mine_cells:
		var p := cell_center(c)
		mine_floor[c] = g.ground_surface_height(p)
		reserve(p, 3.4)
	reserve(cell_center(Vector2i(9,mine_cells.back().y)), 3.0)  # room in front of the entrance

func mine_across() -> Vector3:
	return mine_dir.cross(Vector3.UP)

func cell_center(c: Vector2i) -> Vector3:
	var p: Vector3 = mine_start+mine_dir*c.x*CELL+mine_across()*c.y*CELL
	return Vector3(p.x, mine_floor.get(c, 0.0), p.z)

func mine_cell_at(p: Vector3) -> Vector2i:
	var rel := p-mine_start
	return Vector2i(roundi(rel.dot(mine_dir)/CELL), roundi(rel.dot(mine_across())/CELL))

# The drowned lab: in the lake where the bed is deep enough that a crouching head is under water,
# joined to the nearest shore by a plank walkway; the fisherman's hut stands at the shore end.
func plan_lab() -> void:
	var lake: Vector3 = g.lake_outlet
	var size: Vector2 = g.basin_sizes.back()
	var best := lake
	var best_high := INF
	for attempt in range(1500):
		var p := lake+Vector3(rng.randf_range(-size.x, size.x), 0, rng.randf_range(-size.y, size.y))*0.8
		if g.swamp_weight(p) < 0.9:
			continue
		var high := -INF
		for k in range(9):
			var q: Vector3 = p if k == 8 else p+Vector3(cos(k*TAU/8.0)*3.6, 0, sin(k*TAU/8.0)*3.6)
			high = maxf(high, g.ground_surface_height(q))
		if high < best_high:
			best_high = high
			best = p
	lab_floor = clampf(best_high+0.03, -1.3, -1.12)
	# Nearest shore: the direction with the shortest walk to dry ground.
	var shortest := INF
	for k in range(24):
		var d := Vector3(cos(k*TAU/24.0), 0, sin(k*TAU/24.0))
		for step in range(8, 240):
			var q: Vector3 = best+d*step*0.5
			if g.ground_surface_height(q) > 0.15 and g.swamp_weight(q) < 0.6:
				if step*0.5 < shortest:
					shortest = step*0.5
					lab_dir = d
					shore = ground(q)
				break
	lab = Vector3(best.x, lab_floor, best.z)
	hut = ground(shore+lab_dir*5.0+lab_dir.cross(Vector3.UP)*4.5)
	for i in range(30):
		if dry(hut, 3.0) and flat_span(hut, 2.0) < 1.0:
			break
		hut = ground(hut+lab_dir*1.0)
	# v8: on the smaller island the straight walk inland can end in marsh; then the nearest dry, level
	# spot in widening rings round the shore end.
	if not (dry(hut, 3.0) and flat_span(hut, 2.0) < 1.0):
		var found := false
		for ring in range(2, 31):
			for k in range(ring*6):
				var q: Vector3 = ground(shore+Vector3(cos(k*TAU/(ring*6)), 0, sin(k*TAU/(ring*6)))*ring*2.0)
				if dry(q, 3.0) and flat_span(q, 2.0) < 1.0:
					hut = q
					found = true
					break
			if found:
				break
	reserve(hut, 4.5)
	reserve(shore, 3.0)

# The weather station: the highest level ground on the island.
func plan_station() -> void:
	var best := Vector3.INF
	var top := -INF
	for attempt in range(9000):
		var p := random_land(-150.0, 1050.0)
		if g.coast_depth(p) < 20.0 or g.karst.in_rock(p, 10.0) or g.ground_grade(p) > 0.3:
			continue
		var h: float = g.ground_surface_height(p)
		if h > top and flat_span(p, 4.5) < 2.0:
			top = h
			best = p
	station = ground(best)
	reserve(station, 9.0)

# The gorge camp: dry ground beside the plunge pool at the foot of the waterfall.
func plan_camp() -> void:
	var pool: Vector3 = g.plunge_pool
	camp = ground(pool+g.axis*18.0)
	for attempt in range(800):
		var a := rng.randf()*TAU
		var p := pool+Vector3(cos(a), 0, sin(a))*rng.randf_range(15.0, 30.0)
		if dry(p, 6.0) and g.freshwater_distance(p) > 3.0 and g.ground_grade(p) < 0.3 and not g.karst.in_rock(p, 3.0) and flat_span(p, 2.5) < 1.0:
			camp = ground(p)
			break
	reserve(camp, 5.0)

# Rope climbs: the waterfall cliff above the camp, and a cliff on the way up to the summit.
func plan_ropes() -> void:
	for spot in [[g.plunge_pool, 34.0, 5.0], [station, 240.0, 4.5]]:
		var cliff := find_cliff(spot[0], spot[1], spot[2])
		if not cliff.is_empty():
			ropes.append(cliff)
			reserve(cliff[0], 2.5)
			reserve(cliff[1], 2.5)

func find_cliff(centre: Vector3, radius: float, rise: float) -> Array:
	var best: Array = []
	var best_score := 0.0
	for attempt in range(1800):
		var a := rng.randf()*TAU
		var foot := ground(centre+Vector3(cos(a), 0, sin(a))*radius*sqrt(rng.randf()))
		if not dry(foot, 5.0) or g.ground_grade(foot) > 0.5 or g.karst.in_rock(foot, 1.5) or g.freshwater_distance(foot) < 2.5:
			continue
		for k in range(8):
			var d := Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))
			for reach in [4.0, 6.0, 8.0]:
				var top := ground(foot+d*reach)
				var up := top.y-foot.y
				if up < rise or g.ground_grade(top) > 0.5 or not dry(top, 5.0) or g.karst.in_rock(top, 1.5):
					continue
				var score: float = up/reach
				if score > best_score:
					best_score = score
					best = [foot, top]
	if best.is_empty():
		return []
	# Path: walk in to the foot of the face, straight up past the highest ground between, then over the top.
	var foot: Vector3 = best[0]
	var top: Vector3 = best[1]
	var d := Vector3(top.x-foot.x, 0, top.z-foot.z).normalized()
	var base := foot
	for i in range(20):
		if Vector2(top.x-base.x, top.z-base.z).length() <= 0.6 or g.ground_surface_height(base+d*0.5) >= foot.y+0.9:
			break
		base += d*0.5
	var crest := top.y
	var q := base
	for i in range(40):
		if Vector2(top.x-q.x, top.z-q.z).length() <= 0.3:
			break
		q += d*0.3
		crest = maxf(crest, g.ground_surface_height(q))
	base.y = g.ground_surface_height(base)+0.05
	var path := PackedVector3Array([base, Vector3(base.x, crest+0.4, base.z), top+Vector3.UP*0.08])
	return [foot, top, path]

# ---- building ------------------------------------------------------------------------------------

func build() -> void:
	build_wreck_page()
	build_cabin()
	build_lighthouse()
	build_mine()
	build_lab()
	build_station()
	build_camp()
	build_ropes()
	sites.build()
	gear.build()
	zipline.build()
	skiff.build()
	threats.build()
	weather.build()
	setup_ui()

func wood(parent: Node3D, pos: Vector3, size: Vector3, tint := Color("6f5235")) -> MeshInstance3D:
	return g.timber(parent, pos, size, tint)

# A solid board whose top surface runs from a to b (ramps, walkways, jetty).
func slab(a: Vector3, b: Vector3, width: float, thick: float, color: Color) -> StaticBody3D:
	var f := b-a
	var length := f.length()
	f /= length
	var r := Vector3.UP.cross(f).normalized()
	var u := f.cross(r)
	var body: StaticBody3D = g.box(Vector3.ZERO, Vector3(width, thick, length), color)
	body.global_transform = Transform3D(Basis(r, u, f), (a+b)*0.5-u*thick*0.5)
	body.get_child(0).hide()  # only to walk on: you see dressing.gd's planks
	dressing.deck(a, b, width)
	return body

func wall(pos: Vector3, size: Vector3, yaw: float, color: Color, stone := false) -> StaticBody3D:
	var body: StaticBody3D = g.box(pos, size, color)
	body.rotation.y = yaw
	body.get_child(0).layers |= g.props.LAMP_BLOCKER
	if stone:
		g.surface(body.get_child(0), color, Vector3(13, 17, 13), 0.62, true)
	else:
		g.surface(body.get_child(0), color, Vector3(13, 0.75, 13), 0.38)
	return body

func yaw_of(d: Vector3) -> float:
	return atan2(d.x, d.z)

func glow_material(color: Color, energy := 1.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

func add_pickup(id: String, pos: Vector3, label: String, item: String, page: int, node: Node3D) -> void:
	pickups.append({"id": id, "pos": pos, "node": node, "label": label, "item": item, "page": page, "taken": false})
	g.glint(node, 0.3)

func page_node(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	g.add_child(n)
	n.position = pos
	g.props.put(["page_a", "page_b", "page_c"][pickups.size()%3], n, Vector3.ZERO, Vector3(0, rng.randf()*360.0, 0))
	return n

# One of the modelled props (world/props.gd), turned so that its front looks toward `facing`.
func item_node(prop: String, pos: Vector3, facing := Vector3.BACK) -> MeshInstance3D:
	return g.props.put(prop, g, pos, Vector3(0, rad_to_deg(yaw_of(-facing)), 0))

func build_wreck_page() -> void:
	var p := ground(-g.axis*5.6-g.side*1.2)  # by the wreck, clear of the plank cache at the crash
	add_pickup("page_wreck", p, "Read the page", "", 0, page_node(p))

func build_cabin() -> void:
	var yaw := yaw_of(cabin_dir)
	var right := cabin_dir.cross(Vector3.UP)
	var high := cabin.y
	for k in range(9):
		var q: Vector3 = cabin if k == 8 else cabin+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*3.2
		high = maxf(high, g.ground_surface_height(q))
	var floor_y := high+0.3
	var base := Vector3(cabin.x, floor_y, cabin.z)
	var plank := Color("4e4133")
	wall(base-Vector3.UP*0.2, Vector3(5.4, 0.4, 4.6), yaw, plank)                                # floor
	for side_sign in [-1.0, 1.0]:
		wall(base+right*side_sign*2.6+Vector3.UP*1.2, Vector3(0.2, 2.4, 4.6), yaw, plank)          # side walls
	wall(base-cabin_dir*2.2+Vector3.UP*1.2, Vector3(5.4, 2.4, 0.2), yaw, plank)                   # back wall
	for side_sign in [-1.0, 1.0]:                                                                 # front, door gap 1.3 m
		wall(base+cabin_dir*2.2+right*side_sign*1.68+Vector3.UP*1.2, Vector3(2.05, 2.4, 0.2), yaw, plank)
	wall(base+cabin_dir*2.2+Vector3.UP*2.25, Vector3(1.3, 0.3, 0.2), yaw, plank)
	for side_sign in [-1.0, 1.0]:                                                                 # pitched roof
		var roof := wall(base+right*side_sign*1.4+Vector3.UP*2.85, Vector3(3.2, 0.16, 5.4), yaw, Color("4f3d2b"))
		roof.rotate_object_local(Vector3.BACK, side_sign*0.42)
	for end in [-1.0, 1.0]:                                                                        # gable ends under the roof
		var gable := PrismMesh.new()
		gable.size = Vector3(5.3, 1.15, 0.2)
		var tri: MeshInstance3D = g.mesh(g, gable, base+cabin_dir*end*2.2+Vector3.UP*2.97, plank)
		tri.rotation.y = yaw
		g.surface(tri, plank, Vector3(13, 0.75, 13), 0.38)
	slab(ground(cabin+cabin_dir*4.0)+Vector3.UP*0.02, base+cabin_dir*2.3, 1.3, 0.2, plank)        # ramp to the door
	cabin_floor = base
	dressing.cabin(base, cabin_dir)
	var table := base-cabin_dir*1.3+right*1.4
	var book := item_node("journal", table+Vector3.UP*0.755, cabin_dir.rotated(Vector3.UP, 0.4))
	add_pickup("journal", book.position, "Read the keeper's journal", "", 1, book)
	g.name_place(base, "Keeper's Cabin")

func build_lighthouse() -> void:
	var body := StaticBody3D.new()
	g.add_child(body)
	body.position = lighthouse-Vector3.UP*0.4
	var hit := CollisionShape3D.new()  # solid above the room; the room itself is walls (build_lighthouse_room)
	var column := CylinderShape3D.new()
	column.radius = 2.6
	column.height = 13.0
	hit.shape = column
	hit.position.y = 10.9
	body.add_child(hit)
	build_lighthouse_room()
	var plinth := CylinderMesh.new()  # stone footing down into the slope, so the tower never floats
	plinth.height = 3.0
	plinth.top_radius = 2.9
	plinth.bottom_radius = 3.1
	g.surface(g.mesh(body, plinth, Vector3.UP*-1.1, Color("8a857a")), Color("8a857a"), Vector3(13, 17, 13), 0.5, true)
	for part in ["tower_base", "tower_shaft", "tower_gallery", "lamp_room"]:
		g.props.put(part, g, lighthouse, Vector3(0, rad_to_deg(yaw_of(sea_dir)), 0))
	lamp_head = Node3D.new()
	body.add_child(lamp_head)
	lamp_head.position = Vector3.UP*17.2
	var glass := CylinderMesh.new()
	glass.height = 1.9
	glass.top_radius = 1.2
	glass.bottom_radius = 1.2
	var pane: MeshInstance3D = g.mesh(lamp_head, glass, Vector3.ZERO, Color("324048"))
	pane.material_override.albedo_color = Color(0.3, 0.42, 0.48, 0.55)
	pane.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.props.put("lamp_lens", lamp_head, Vector3.ZERO)
	lamp_light = OmniLight3D.new()
	lamp_head.add_child(lamp_light)
	lamp_light.light_color = Color("ffe2a6")
	lamp_light.omni_range = 34.0
	lamp_light.light_energy = 12.0
	lamp_light.hide()
	beam = SpotLight3D.new()
	lamp_head.add_child(beam)
	beam.light_color = Color("fff0c8")
	beam.spot_range = 320.0
	beam.spot_angle = 7.0
	beam.light_energy = 24.0
	beam.hide()
	g.lamps.add(lamp_light, null, false, false)  # it falters, but the dark never puts it out: the ship steers by it
	g.lamps.add(beam, null, false, false)
	# A big unfogged glow, so the lamp reads from across the island.
	flare = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(9, 9)
	flare.mesh = quad
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.set("disable_fog", true)
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var r := Vector2(x-31.5, y-31.5).length()/32.0
			image.set_pixel(x, y, Color(1, 0.9, 0.7, clampf(exp(-r*r*7.0), 0, 1)))
	glow.albedo_texture = ImageTexture.create_from_image(image)
	flare.material_override = glow
	flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A kilometre of forest hides the lighthouse from the crash. But a light that strong also lights the haze above it, and
	# there the whole sky behind the trees comes up, three times.
	var toward := Vector3(lighthouse.x, 0, lighthouse.z).normalized()
	loom = MeshInstance3D.new()
	loom.mesh = QuadMesh.new()
	loom.mesh.size = Vector2(620, 420)
	var haze: StandardMaterial3D = glow.duplicate()
	haze.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	haze.albedo_color = Color(0.5, 0.5, 0.5)
	loom.material_override = haze
	loom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(loom)
	loom.position = toward*420.0+Vector3.UP*70.0
	loom.rotation.y = atan2(-toward.x, -toward.z)
	loom.hide()
	lamp_head.add_child(flare)
	flare.hide()
	g.name_place(lighthouse_door, "Lighthouse")
	# Jetty from the shore out to deep water.
	var start := lighthouse+sea_dir*4.0
	for i in range(160):
		if start.distance_to(jetty_end) < 3.0 or g.ground_surface_height(start) <= 0.25:
			break
		start += sea_dir*0.5
	start.y = maxf(g.ground_surface_height(start), 0.3)
	slab(ground(start-sea_dir*2.0)+Vector3.UP*0.03, start, 2.2, 0.2, Color("6e5a45"))
	slab(start, jetty_end, 2.2, 0.25, Color("6e5a45"))
	var posts := floori(start.distance_to(jetty_end)/2.5)
	for i in range(posts+1):
		var along := start.lerp(jetty_end, float(i)/maxf(posts, 1))
		var post_ground: float = g.ground_surface_height(along)
		if post_ground < 0.1:
			for s in [-1.0, 1.0]:
				var p: Vector3 = along+sea_dir.cross(Vector3.UP)*s*1.0
				var height := 0.3-post_ground+0.4
				dressing.post(Vector3(p.x, post_ground-0.4, p.z), height)
	g.name_place(jetty_end, "Jetty")

# The lighthouse's ground-floor room: a ring of wall segments with a doorway on the landward side, a ceiling,
# and a plank door that can be closed, reinforced with planks, and battered down.
func build_lighthouse_room() -> void:
	var door_dir := -sea_dir
	var door_angle := atan2(door_dir.z, door_dir.x)
	var white := Color("bdb7a9")
	for k in range(20):
		var a := door_angle+(k+0.5)*TAU/20.0
		var dir := Vector3(cos(a), 0, sin(a))
		var gap := absf(angle_difference(a, door_angle)) < deg_to_rad(20.0)
		var bottom := 2.3 if gap else -0.6
		var height := 4.4-bottom
		wall(lighthouse+dir*2.45+Vector3.UP*(bottom+height*0.5), Vector3(0.82, height, 0.35), yaw_of(dir), white, true).get_child(0).hide()  # only to bump into
	var ceiling := StaticBody3D.new()
	g.add_child(ceiling)
	ceiling.position = lighthouse+Vector3.UP*3.25
	var lid := CylinderMesh.new()
	lid.top_radius = 2.35
	lid.bottom_radius = 2.35
	lid.height = 0.3
	g.mesh(ceiling, lid, Vector3.ZERO, Color("4a4640"))
	var lid_hit := CollisionShape3D.new()
	var lid_shape := CylinderShape3D.new()
	lid_shape.radius = 2.35
	lid_shape.height = 0.3
	lid_hit.shape = lid_shape
	ceiling.add_child(lid_hit)
	dressing.lighthouse(lighthouse, door_dir)
	door_body = g.box(lighthouse+door_dir*2.45+Vector3.UP*1.15, Vector3(1.6, 2.3, 0.15), Color("5d4229"))
	door_body.rotation.y = yaw_of(door_dir)
	door_body.get_child(0).hide()  # you see dressing.gd's door, which swings
	dressing.hang_great_door(lighthouse+door_dir*2.45, door_dir)
	set_door(false)

func door_point() -> Vector3:
	return lighthouse-sea_dir*2.45

func inside_lighthouse(p: Vector3) -> bool:
	return Vector2(p.x-lighthouse.x, p.z-lighthouse.z).length() < 2.25 and absf(p.y-lighthouse.y) < 3.0

func set_door(closed: bool) -> void:
	if closed != door_closed and g.started:
		g.sound.spot("actions/door_shut" if closed else "actions/door_open", lighthouse_door+Vector3.UP, 2.0)
	door_closed = closed
	door_body.collision_layer = 1 if closed else 0
	dressing.swing_great_door(closed)

func break_door() -> void:
	door_broken = true
	door_hp = 0.0
	set_door(false)
	g.show_message("The door splinters inward!", 3.0)
	if coop() and host():
		g.coop.world_event("lh_door", [false, true, 0.0])

# A storm landslide buries one rope climb for good.
func collapse_rope(index := -1, quiet := false) -> void:
	var intact: Array = []
	for i in range(ropes.size()):
		if not collapsed.has(i):
			intact.append(i)
	if intact.is_empty():
		return
	if index < 0 or collapsed.has(index):
		index = intact[rng.randi()%intact.size()]
	collapsed.append(index)
	if coop() and host() and not quiet:
		g.coop.world_event("rope", [index])
	var r: Array = ropes[index]
	if r.size() > 3:
		for node in r[3]:
			node.hide()
	var rock: ArrayMesh = g.rock_mesh()
	var fall := RandomNumberGenerator.new()   # seeded per rope, so every co-op game piles the same rocks
	fall.seed = int(g.world_seed)*613+index
	for k in range(5):
		var p: Vector3 = ground(r[0]+Vector3(fall.randf_range(-2.2, 2.2), 0, fall.randf_range(-2.2, 2.2)))
		g.solid_rock(rock, p+Vector3.UP*0.4, Vector3.ONE*fall.randf_range(1.2, 2.0))
	if not quiet:
		g.show_message("Somewhere a cliff gives way. One of the rope climbs is buried.", 4.0)

func injure(message: String) -> void:
	if injured:
		g.lose(message+" Already hurt, you can't go on.")
		return
	injured = true
	g.moment("Injured: " + message)
	g.show_message(message+"\nYou're injured. %s to bandage." % g.Prefs.key_name("bandage"), 4.0)

func use_bandage() -> void:
	if not injured:
		g.show_message("You're not hurt.", 1.5)
	elif bandages <= 0:
		g.show_message("No bandages. Look for medical supplies.", 2.5)
	else:
		bandages -= 1
		injured = false
		g.sound.act("bandage", -4.0, 2.0)
		g.show_message("You bind the wound. You can run again.", 2.5)

func drop_glowstick() -> void:
	if glowsticks <= 0:
		g.show_message("No glow sticks.", 1.5)
		return
	glowsticks -= 1
	g.sound.act("glow_stick", -5.0, 1.0)
	if coop():
		g.coop.request("glowstick", [g.player.position])
		g.coop.send_inventory()
		return
	place_glowstick(g.player.position)

func place_glowstick(at: Vector3) -> void:
	var stick := item_node("glow_stick", at)
	stick.material_override = glow_material(Color("7cff9a"))
	var light := OmniLight3D.new()
	stick.add_child(light)
	light.position.y = 0.3
	light.light_color = Color("7cff9a")
	light.light_energy = 3.0
	light.omni_range = 3.5

func build_mine() -> void:
	var rock := Color("77746c")
	var cells := {}
	for c in mine_cells:
		cells[c] = true
	var entrance: Vector2i = mine_cells.back()
	var across := mine_across()
	var rock_shape: ArrayMesh = g.rock_mesh()
	for c in mine_cells:
		var centre := cell_center(c)
		wall(centre+Vector3.UP*3.25, Vector3(CELL+0.5, 0.5, CELL+0.5), yaw_of(mine_dir), rock, true).get_child(0).hide()  # only to bump into: you see dressing.gd's rock
		g.solid_rock(rock_shape, centre+Vector3.UP*4.3, Vector3(4.2, 2.4, 4.2))
		for n in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			if cells.has(c+n) or (c == entrance and n == Vector2i(1,0)):
				continue
			var normal: Vector3 = mine_dir*n.x+across*n.y
			wall(centre+normal*CELL*0.5+Vector3.UP*0.9, Vector3(CELL+0.5, 4.2, 0.5), yaw_of(normal), rock, true).get_child(0).hide()
			dressing.rock_wall(centre+normal*CELL*0.5, normal)
			var t := Vector2i(n.y, n.x)
			if not cells.has(c+n+t) and not cells.has(c+n-t):  # keep the lump out of a neighbouring run
				g.solid_rock(rock_shape, centre+normal*(CELL*0.5+2.6)+Vector3.UP*1.4, Vector3(3.4, 4.8, 3.4))
	var mouth := cell_center(entrance)+mine_dir*CELL*0.5
	g.name_place(mouth, "Old Mine")
	var note_at := cell_center(entrance)+across*0.9
	add_pickup("page_mine", note_at, "Read the note", "", 2, page_node(note_at))
	# The core on a crate deep in the chamber, glowing faintly.
	var core_at := cell_center(Vector2i(0,0))
	g.props.put("crate", g, core_at, Vector3(0, 20, 0)).scale = Vector3.ONE*1.25
	var core := item_node("power_core", core_at+Vector3.UP*0.6, mine_dir)
	g.props.put("core_glow", core, Vector3.ZERO).material_override = glow_material(Color("8fd6b8"), 2.2)
	var glow := OmniLight3D.new()
	core.add_child(glow)
	glow.position.y = 0.4
	glow.light_color = Color("8fd6b8")
	glow.light_energy = 4.0
	glow.omni_range = 6.0
	g.lamps.add(glow, null, false, false)
	dressing.mine()
	add_pickup("core", core.position, "Take the Power Core", "core", -1, core)
	# The Hollow nest: three sleepers around the core.
	for c in [Vector2i(0,-1), Vector2i(1,1), Vector2i(0,1)]:
		var at := cell_center(c)+Vector3(rng.randf_range(-0.6,0.6), 0, rng.randf_range(-0.6,0.6))
		var body: Node3D = preload("res://creatures/Hollow.scn").instantiate()
		g.add_child(body)
		body.position = at
		var heading := rng.randf()*TAU
		body.rotation.y = heading
		g.props.put("nest_a" if c.x == 0 else "nest_b", g, at, Vector3(0, 140.0*c.y, 0))
		var anim := AnimationPlayer.new()
		body.add_child(anim)
		anim.add_animation_library("", preload("res://creatures/Hollow_anims.res"))
		anim.play("sleep")
		anim.seek(sleepers.size()*2.1)  # so that they do not rock together
		g.voices.give("Hollow", body, anim)
		sleepers.append({"body": body, "anim": anim, "home": at, "state": "sleep", "stir": 0.0, "heading": heading, "timer": 0.0})

func build_lab() -> void:
	var across := lab_dir.cross(Vector3.UP)
	var yaw := yaw_of(lab_dir)
	var concrete := Color("6c7470")
	var top := 0.9
	var low := lab_floor-0.6
	var mid := (top+low)*0.5
	var h := top-low
	var floor_centre := Vector3(lab.x, lab_floor, lab.z)
	wall(floor_centre-Vector3.UP*0.1, Vector3(5.2, 0.2, 7.2), yaw, concrete, true)                  # floor
	for s in [-1.0, 1.0]:
		wall(Vector3(lab.x, mid, lab.z)+across*s*2.6, Vector3(0.25, h, 7.2), yaw, concrete, true)
	wall(Vector3(lab.x, mid, lab.z)-lab_dir*3.6, Vector3(5.2, h, 0.25), yaw, concrete, true)
	for s in [-1.0, 1.0]:  # front wall with a 1.4 m doorway
		wall(Vector3(lab.x, mid, lab.z)+lab_dir*3.6+across*s*1.65, Vector3(1.9, h, 0.25), yaw, concrete, true)
	for i in range(3):  # what is left of the roof
		var beam_piece := wood(g, Vector3(lab.x, top+0.1, lab.z)+lab_dir*(-2.4+i*2.0), Vector3(5.4, 0.18, 0.22), Color("3c3a35"))
		beam_piece.rotation.y = yaw
		beam_piece.rotation.z = 0.08*(i-1)
	# Ramp down from the walkway inside the door to the floor.
	var door := Vector3(lab.x, 0.3, lab.z)+lab_dir*3.6
	slab(door, Vector3(lab.x, lab_floor, lab.z)+lab_dir*0.2, 1.3, 0.2, Color("5b544a"))
	# Walkway to the shore on posts.
	slab(Vector3(shore.x, 0.3, shore.z), door+lab_dir*0.1, 1.5, 0.2, Color("6e5a45"))
	if shore.y < 0.3:
		slab(shore+lab_dir*1.6+Vector3.UP*0.02, Vector3(shore.x, 0.3, shore.z), 1.5, 0.2, Color("6e5a45"))
	var walk_end := Vector3(shore.x, 0.3, shore.z)
	var posts := floori(door.distance_to(walk_end)/2.2)
	for i in range(1, posts+1):
		var along := door.lerp(walk_end, float(i)/(posts+1))
		var bed: float = g.ground_surface_height(along)
		for s in [-1.0, 1.0]:
			var p: Vector3 = along+across*s*0.7
			dressing.post(Vector3(p.x, bed-0.3, p.z), 0.6-bed)
	# Locker at the back, under the water; its door swings open when the lens comes free.
	var locker := Vector3(lab.x, lab_floor, lab.z)-lab_dir*3.1
	wall(locker+Vector3.UP*0.5, Vector3(1.0, 1.0, 0.5), yaw, Color("4c5a5c")).get_child(0).hide()
	item_node("safe", locker, lab_dir)
	locker_door = item_node("safe_door", locker+lab_dir*0.27+across*0.48+Vector3.UP*0.03, lab_dir)
	var lens_glint := item_node("lens", locker+lab_dir*0.36+Vector3.UP*0.5, lab_dir)
	lens_glint.rotate_object_local(Vector3.RIGHT, PI*0.5)
	dressing.glow_light(lens_glint, 0.0, Color("bfe6ff"), 1.2, 3.0)  # its glint shows you the way down to it
	dressing.lab(floor_centre, lab_dir, top)
	add_pickup("lens", locker+lab_dir*0.6, "Pry the locker open", "lens", -1, lens_glint)
	var shelf := Vector3(lab.x, 0.55, lab.z)+lab_dir*3.0+across*2.2
	wood(g, shelf, Vector3(0.6, 0.06, 0.5), Color("5a4a3a"))
	add_pickup("page_lab", shelf+Vector3.UP*0.03, "Read the research log", "", 3, page_node(shelf+Vector3.UP*0.03))
	g.name_place(Vector3(lab.x, 0.9, lab.z), "Flooded Lab")
	build_hut()

func build_hut() -> void:
	var face := Vector3(shore.x-hut.x, 0, shore.z-hut.z).normalized()
	var right := face.cross(Vector3.UP)
	var yaw := yaw_of(face)
	var plank := Color("4f4436")
	for s in [-1.0, 1.0]:
		wall(hut+right*s*1.5+Vector3.UP*1.1, Vector3(0.15, 2.2, 3.0), yaw, plank)
	wall(hut-face*1.5+Vector3.UP*1.1, Vector3(3.0, 2.2, 0.15), yaw, plank)
	wall(hut-Vector3.UP*0.15, Vector3(2.9, 0.3, 3.1), yaw, plank)  # floor
	var roof := wall(hut+Vector3.UP*2.35, Vector3(3.4, 0.14, 3.6), yaw, Color("4d4030"))
	roof.rotate_object_local(Vector3.RIGHT, 0.12)
	var hook := hut-face*1.3+Vector3.UP*1.3
	var mask := item_node("diving_mask", hook, face)
	dressing.hut(hut, face)
	add_pickup("mask", hut-face*0.7, "Take the diving mask", "mask", -1, mask)
	var slate_at := hut+right*0.9-face*0.6
	add_pickup("page_hut", slate_at, "Read the slate", "", 6, page_node(slate_at))
	g.name_place(hut, "Fisherman's Hut")

func build_station() -> void:
	var face := Vector3(-station.x, 0, -station.z).normalized()
	var right := face.cross(Vector3.UP)
	var yaw := yaw_of(face)
	var high := station.y
	for k in range(8):
		high = maxf(high, g.ground_surface_height(station+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*2.4))
	var base := Vector3(station.x, high+0.15, station.z)
	var board := Color("5a5b52")
	wall(base-Vector3.UP*0.25, Vector3(4.4, 0.5, 4.4), yaw, board)
	for s in [-1.0, 1.0]:
		wall(base+right*s*2.1+Vector3.UP*1.15, Vector3(0.18, 2.3, 4.4), yaw, board)
		wall(base+face*2.1+right*s*1.45+Vector3.UP*1.15, Vector3(1.5, 2.3, 0.18), yaw, board)
	wall(base-face*2.1+Vector3.UP*1.15, Vector3(4.4, 2.3, 0.18), yaw, board)
	wall(base+Vector3.UP*2.4, Vector3(4.8, 0.2, 4.8), yaw, Color("54564f"))
	slab(ground(station+face*3.8)+Vector3.UP*0.02, base+face*2.2, 1.2, 0.2, board)
	# The old mast beside the hut.
	var mast := station+right*4.0
	mast.y = g.ground_surface_height(mast)
	dressing.station(base, face, mast+Vector3.UP*12.1)
	var bench := base-face*1.4
	var fuel := item_node("fuel_can", bench+Vector3.UP*0.84-right*0.5, face)
	add_pickup("fuel", fuel.position, "Take the fuel can", "fuel", -1, fuel)
	var glasses := item_node("binoculars", bench+Vector3.UP*0.84+right*0.4, face)
	add_pickup("binoculars", glasses.position, "Take the binoculars", "binoculars", -1, glasses)
	var log_at := bench+Vector3.UP*0.85+right*0.95
	add_pickup("page_station", log_at, "Read the station log", "", 4, page_node(log_at))
	g.box(mast+Vector3.UP*6.0, Vector3(0.6, 12.0, 0.6), Color("4c463d"), true).get_child(0).hide()
	g.props.put("radio_mast", g, mast, Vector3(0, rad_to_deg(yaw), 0))
	g.name_place(base, "Weather Station")

func build_camp() -> void:
	var face := Vector3(g.plunge_pool.x-camp.x, 0, g.plunge_pool.z-camp.z).normalized()
	var right := face.cross(Vector3.UP)
	dressing.camp(camp, face)
	var crate_at := ground(camp+right*1.6)
	item_node("crate", crate_at, face)
	var rope := item_node("rope_coil", crate_at+Vector3.UP*0.49, face)
	add_pickup("rope", rope.position, "Take the rope and grapple", "grapple", -1, rope)
	add_pickup("page_camp", ground(camp+right*0.4+face*0.3), "Read the climber's tag", "", 5, page_node(ground(camp+right*0.4+face*0.3)))
	g.name_place(camp, "Gorge Camp")

func build_ropes() -> void:
	for r in ropes:
		var path: PackedVector3Array = r[2]
		var top: Vector3 = path[1]
		var foot: Vector3 = path[0]
		var stake_node: MeshInstance3D = g.props.put("stake", g, path[2])
		var line_node: Node3D = dressing.rope(top, top.y-foot.y)
		var tag := Node3D.new()
		g.add_child(tag)
		tag.position = r[0]
		g.glint(tag, 1.4)
		r.append([stake_node, line_node, tag])

func setup_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	g.add_child(layer)
	water_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	water_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	water_veil.color = Color(0.08, 0.3, 0.32, 0.0)
	layer.add_child(water_veil)
	layer.add_child(journal)

# ---- population ---------------------------------------------------------------------------------

func populate() -> void:
	var pop = g.population
	if not pop.enabled:
		return
	for k in range(2):  # Thornbacks guarding the summit approaches
		for attempt in range(60):
			var a := rng.randf()*TAU
			var p := ground(station+Vector3(cos(a), 0, sin(a))*rng.randf_range(24.0, 40.0))
			if dry(p, 10.0) and g.ground_grade(p) < 0.45:
				pop.add("Thornback", p, 1)
				break
	var across := lab_dir.cross(Vector3.UP)
	for s in [-1.0, 1.0, 0.0]:  # Veilcaps on the shore round the walkway (the boards carry no footsteps)
		var p := ground(shore+lab_dir*7.0+across*s*7.0)
		if dry(p, 3.0):
			pop.add("Veilcap", p, 1)

# ---- interaction --------------------------------------------------------------------------------

func near_pickup(reach := 2.3) -> Dictionary:
	var best := {}
	var best_d := reach
	for p in pickups:
		if p.taken:
			continue
		var d: float = g.player.position.distance_to(p.pos)
		if d < best_d:
			best_d = d
			best = p
	return best

func near_rope() -> Array:
	for i in range(ropes.size()):
		if collapsed.has(i):
			continue
		var r: Array = ropes[i]
		var path: PackedVector3Array = r[2]
		if g.player.position.distance_to(r[0]) < 2.0 or g.player.position.distance_to(path[0]) < 1.6:
			return [r, true]
		if g.player.position.distance_to(r[1]) < 2.0:
			return [r, false]
	return []

func held_parts() -> Array:
	return PARTS.filter(func(p: String) -> bool: return items.has(p) and not installed.has(p))

func bunk() -> Vector3:
	return cabin-cabin_dir*1.2-cabin_dir.cross(Vector3.UP)*1.8

func action() -> String:
	var p: Vector3 = g.player.position
	if ship_ready and p.distance_to(jetty_end) < 3.5:
		return "board"
	if p.distance_to(lighthouse_door) < 3.5 or inside_lighthouse(p):
		if not held_parts().is_empty():
			return "install"
		if installed.size() == 3 and not lit:
			return "light"
	if not door_broken and Vector2(p.x-door_point().x, p.z-door_point().z).length() < 1.9:
		var inside := inside_lighthouse(p)
		if door_closed:
			if inside and g.wood > 0 and door_hp < DOOR_MAX:
				return "lh_reinforce"
			return "lh_open"
		if inside and Vector2(p.x-door_point().x, p.z-door_point().z).length() > 0.7:
			return "lh_close"
	if g.doors.jammed_near(p) != null:
		return "jammed"
	var item := near_pickup()
	if not item.is_empty():
		return "pry" if item.id == "lens" else "story_pickup"
	if not near_rope().is_empty():
		return "rope"
	var chop: String = machete.action()
	if chop != "":
		return chop
	var boat: String = skiff.action()
	if boat != "":
		return boat
	var site: String = sites.action()
	if site == "":
		site = zipline.action()
	if site != "":
		return site
	if Vector2(p.x-bunk().x, p.z-bunk().z).length() < 1.6 and sheltered(p):
		return "rest"
	return ""

func label(key: String) -> String:
	match key:
		"story_pickup": return near_pickup().get("label", "Take")
		"pry": return "Hold your breath and pry the locker open" if not prying else "Prying..."
		"rope":
			var r := near_rope()
			if not items.has("grapple"):
				return "Climb the rope (needs rope and grapple)"
			return "Climb the rope" if r[1] else "Climb down the rope"
		"install": return "Fit " + ", ".join(PackedStringArray(held_parts().map(func(x: String) -> String: return PART_NAMES[x])))
		"light": return "Light the lamp"
		"board": return "Board the ship"
		"lh_open": return "Open the door"
		"lh_close": return "Close the door"
		"lh_reinforce": return "Reinforce the door with a plank (door %d / %d)" % [roundi(door_hp), roundi(DOOR_MAX)]
		"rest": return "Rest and save (day %d)" % day
		"jammed": return "Force the door"
		"chop": return "Chop planks from the fallen trunk" if machete.chopping < 0 else "Chopping..."
		"skiff_fit", "skiff_start", "skiff_board": return skiff.label(key)
	var site: String = sites.label(key)+zipline.label(key)
	return site if site != "" else key

func interact(key: String) -> void:
	match key:
		"story_pickup": take(near_pickup())
		"chop":
			if machete.chopping < 0:
				machete.start_chop()
		"skiff_fit", "skiff_start", "skiff_board":
			skiff.interact(key)
		"jammed":
			g.sound.spot("creatures/house/bang", g.doors.jammed_near(g.player.position).middle+Vector3.UP, -10.0)
			g.show_message("It won't open!", 1.5)
		"pry":
			if not g.crouched:
				g.show_message("Crouch (C) to reach the locker under the water.")
				return
			prying = true
			pry_progress = 0.0
		"rope":
			var r := near_rope()
			if not items.has("grapple"):
				g.show_message("The cliff is too sheer. A rope and grapple would get you up.")
				return
			var path: PackedVector3Array = r[0][2]
			if r[1]:
				g.climb_path = path.duplicate()
			else:
				var down := path.duplicate()
				down.reverse()
				down[down.size()-1] = Vector3(r[0][0].x, r[0][0].y+0.05, r[0][0].z)
				g.climb_path = down
			g.perch = null
		"install":
			if coop():
				g.coop.request("install", [held_parts()])
				return
			apply_install(held_parts(), g.me.peer)
		"light":
			if coop():
				g.coop.request("light")
				return
			apply_light()
		"lh_open":
			g.arms.play("push")
			if coop():
				g.coop.request("lh_door", [false, door_broken, door_hp])
				return
			set_door(false)
		"lh_close":
			g.arms.play("push")
			if coop():
				g.coop.request("lh_door", [true, door_broken, door_hp])
				return
			set_door(true)
		"lh_reinforce":
			g.wood -= 1
			g.sound.act("hammer", -3.0)
			if coop():
				g.coop.request("lh_reinforce")
				return
			door_hp = minf(door_hp+40.0, DOOR_MAX)
			g.show_message("You nail a plank across the door (%d / %d)." % [roundi(door_hp), roundi(DOOR_MAX)], 2.0)
		"rest":
			if coop():
				g.coop.request("rest")
				return
			save_game()
			g.show_message("You rest a moment. Expedition saved (day %d)." % day, 3.0)
		"board":
			if coop():
				g.coop.request("board")
				return
			g.finish(true, ending_text())
		_:
			if not sites.interact(key):
				zipline.interact(key)

func ending_text() -> String:
	if pages.size() >= PAGES.size():
		return "The ship saw the light. You escaped on day %d.\nYou carry every page: the keeper took a boat past the islets and never came back. Now someone knows." % day
	return "The ship saw the light. You escaped Lowlight Island on day %d.\n(%d of %d pages found. The keeper's story is not finished.)" % [day, pages.size(), PAGES.size()]

func apply_install(parts: Array, by: int) -> void:
	for part in parts:
		installed[part] = true
		items[part] = true
		held_by.erase(part)
	update_load()
	g.sound.spot("actions/metal", lighthouse_door+Vector3.UP, 0.0)
	var who: String = "" if by == g.me.peer or not coop() else g.coop.survivor_name(by) + " fitted a part. "
	g.show_message(who + "Fitted. " + ("The lamp is ready to light." if installed.size() == 3 else "%d of 3 parts in place." % installed.size()), 4.0)

func apply_light() -> void:
	if not coop():
		g.moment("Lit the lighthouse lamp")
	lit = true
	saw_night_lit = g.night_active()
	lamp_light.show()
	beam.show()
	flare.show()
	g.sound.spot("actions/great_lamp", lighthouse+Vector3.UP*8.0, 8.0)
	if host():
		g.creature_howl(lighthouse+sea_dir*-40.0)
	g.show_message("The lamp blazes out over the sea.\nEverything on the island saw that. Get inside, close the door, hold on until dawn.", 6.0)

func take(p: Dictionary) -> void:
	if p.is_empty():
		return
	if coop():
		g.coop.request("take", [pickups.find(p)])
		return
	apply_take(p, true)

# A pickup is taken: everyone hides it and shares any page; only the taker gets the item.
func apply_take(p: Dictionary, mine: bool, by := 0) -> void:
	p.taken = true
	p.node.hide()
	if p.item != "" and not mine:
		held_by[p.item] = by
		if p.item in PARTS:
			g.show_message("%s has %s." % [g.coop.survivor_name(by), PART_NAMES[p.item]], 3.0)
		if p.item == "core":
			for s in sleepers:
				s.stir = maxf(s.stir, 0.45)
	if mine and not coop():
		g.moment("Took " + p.id)
	if p.item != "" and mine:
		var named := {"core": "the Power Core", "lens": "the Lens", "fuel": "the fuel can", "mask": "the diving mask",
			"grapple": "the rope and grapple", "binoculars": "the binoculars (hold Z)", "flaregun": "3 distress flares (1 to fire)",
			"decoys": "two decoys", "bandages2": "two bandages (H)", "bandage": "a bandage (H)", "planks": "six planks",
			"glowsticks": "six glow sticks (2 to drop one)", "lantern": "the keeper's lantern (%s to light it)" % g.Prefs.key_name("lantern"),
			"smokepots": "three smoke pots (%s to set one down)" % g.Prefs.key_name("smoke"), "herbs": "two bunches of bitter herbs (%s to rub one on)" % g.Prefs.key_name("herbs"),
			"pulley": "the pulley. There is an old cable below the weather station",
			"motor_head": "the skiff's motor head", "petrol": "the can of petrol for the skiff", "oars": "the skiff's oars",
			"machete": "a machete (E at a fallen trunk for planks)"}
		match p.item:
			"flaregun": flares += 3
			"decoys": g.decoys += 2
			"bandages2": bandages += 2
			"bandage": bandages += 1
			"planks": g.wood += 6
			"glowsticks": glowsticks += 6
			"smokepots": gear.smokepots += 3
			"herbs": gear.herbs += 2
		items[p.item] = true
		update_load()
		g.sound.act({"planks": "planks", "core": "metal", "fuel": "metal", "motor_head": "metal", "petrol": "metal"}.get(p.item, "take"), -6.0,
			4.0 if p.item in ["planks", "core", "fuel", "motor_head", "petrol"] else 0.0)
		g.show_message("You take %s." % named[p.item], 3.5)
		if p.item == "core":
			for s in sleepers:   # lifting it off the crate makes a noise
				s.stir = maxf(s.stir, 0.45)
	if p.page >= 0 and not pages.has(p.page):
		pages.append(p.page)
		remember(p.page)
		if mine:
			show_journal(p.page)
		else:
			g.show_message("%s found a page: \"%s\". J to read it." % [g.coop.survivor_name(by), PAGES[p.page][0]], 3.5)

func show_journal(page := -1) -> void:
	var remembered := remembered_pages().filter(func(i: int) -> bool: return not pages.has(i))
	var note := ""
	if not remembered.is_empty():
		note = "Remembered from earlier expeditions: " + ", ".join(PackedStringArray(remembered.map(func(i: int) -> String: return PAGES[i][0])))
	g.sound.play("actions/paper", -5.0)
	journal.open(pages.map(func(i: int) -> Array: return PAGES[i]), pages.find(page) if page >= 0 else pages.size()-1, note)

func toggle_journal() -> void:
	if journal.visible:
		journal.hide()
	else:
		show_journal()

# ---- lore that outlives a run, and saving -------------------------------------------------------

func remembered_pages() -> Array:
	if not FileAccess.file_exists(lore_path):
		return []
	var data = JSON.parse_string(FileAccess.get_file_as_string(lore_path))
	return (data as Array).map(func(i) -> int: return int(i)) if data is Array else []

func remember(page: int) -> void:
	var known := remembered_pages()
	if known.has(page):
		return
	known.append(page)
	var file := FileAccess.open(lore_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(known))

static func read_save(path := "") -> Dictionary:
	if path == "":
		path = save_path
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}

func v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func inventory() -> Dictionary:
	var p: Vector3 = g.player.position
	return {"items": items.keys().filter(func(i: String) -> bool: return not installed.has(i)), "wood": g.wood, "decoys": g.decoys,
		"flares": flares, "bandages": bandages, "glowsticks": glowsticks, "smokepots": gear.smokepots, "herbs": gear.herbs, "injured": injured,
		"player": [p.x, p.y, p.z]}

func set_inventory(inv: Dictionary) -> void:
	for item in inv.get("items", []):
		items[item] = true
	g.wood = int(inv.get("wood", g.wood))
	g.decoys = int(inv.get("decoys", g.decoys))
	flares = int(inv.get("flares", flares))
	bandages = int(inv.get("bandages", bandages))
	glowsticks = int(inv.get("glowsticks", glowsticks))
	gear.smokepots = int(inv.get("smokepots", gear.smokepots))
	gear.herbs = int(inv.get("herbs", gear.herbs))
	injured = bool(inv.get("injured", false))
	if inv.has("player"):
		g.player.position = v3(inv.player)+Vector3.UP*0.1
		g.player.velocity = Vector3.ZERO
	update_load()

# Co-op (host): the shared story plus every player's gear, keyed by name, so a crew can continue later.
func save_crew() -> void:
	var data := {"seed": g.world_seed, "day": day, "time": g.time, "installed": installed.keys(), "pages": pages, "lit": lit,
		"saw_night_lit": saw_night_lit, "ship_ready": ship_ready, "held_by": {},
		"taken": pickups.filter(func(x: Dictionary) -> bool: return x.taken).map(func(x: Dictionary) -> String: return x.id),
		"alert": threats.alert, "door_closed": door_closed, "door_broken": door_broken, "door_hp": door_hp, "collapsed": collapsed,
		"today": weather.today, "tonight": weather.tonight, "storm_start": weather.storm_start, "storm_end": weather.storm_end,
		"landslide": weather.landslide, "cable": zipline.fitted, "crew": g.coop.crew_inventories(), "skiff": skiff.world(), "machete": machete.world()}
	var file := FileAccess.open(crew_save_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))

static func read_crew_save() -> Dictionary:
	if not FileAccess.file_exists(crew_save_path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(crew_save_path))
	return data if data is Dictionary else {}

# Co-op: every game restores the shared story, then its own player's gear (by name).
func restore_crew(data: Dictionary) -> void:
	day = int(data.day)
	skiff.set_world(data.get("skiff", {}))
	machete.set_world(data.get("machete", {}))
	g.time = float(data.time)
	for part in data.installed:
		installed[part] = true
		items[part] = true
	pages.clear()
	for page in data.pages:
		pages.append(int(page))
	for x in pickups:
		if data.taken.has(x.id):
			x.taken = true
			x.node.hide()
	threats.alert = float(data.alert)
	door_hp = float(data.door_hp)
	door_broken = bool(data.door_broken)
	set_door(bool(data.door_closed) and not door_broken)
	for i in data.collapsed:
		collapse_rope(int(i), true)
	weather.today = data.today
	weather.tonight = data.tonight
	weather.storm_start = float(data.storm_start)
	weather.storm_end = float(data.storm_end)
	weather.landslide = bool(data.landslide)
	if data.get("cable", false):
		zipline.fit()
	flashes_done = true
	intro = 99.0
	if bool(data.lit):
		lit = true
		lamp_light.show()
		beam.show()
		flare.show()
	saw_night_lit = bool(data.saw_night_lit)
	if bool(data.ship_ready):
		ship_ready = true
		build_ship()
	var crew: Dictionary = data.get("crew", {})
	for name in crew:
		for item in crew[name].get("items", []):
			if item in PARTS and name != g.me.name:
				for sv in g.survivors:
					if sv.name == name:
						held_by[item] = sv.peer
	if crew.has(g.me.name):
		set_inventory(crew[g.me.name])
	last_player = g.player.position
	g.show_message("The crew's expedition resumes: day %d." % day, 4.0)
	print("[coop] resumed day %d: %d pages, %d parts fitted, lamp lit %s" % [day, pages.size(), installed.size(), lit])

func save_game() -> void:
	if coop():
		if host():
			save_crew()
		return
	var p: Vector3 = g.player.position
	var data := {
		"seed": g.world_seed, "day": day, "time": g.time, "player": [p.x, p.y, p.z], "facing": g.player.rotation.y,
		"items": items.keys(), "installed": installed.keys(), "pages": pages, "lit": lit, "saw_night_lit": saw_night_lit,
		"ship_ready": ship_ready, "taken": pickups.filter(func(x: Dictionary) -> bool: return x.taken).map(func(x: Dictionary) -> String: return x.id),
		"wood": g.wood, "decoys": g.decoys, "flares": flares, "bandages": bandages, "glowsticks": glowsticks, "injured": injured,
		"smokepots": gear.smokepots, "herbs": gear.herbs, "cable": zipline.fitted, "alert": threats.alert, "door_closed": door_closed, "door_broken": door_broken, "door_hp": door_hp, "collapsed": collapsed,
		"today": weather.today, "tonight": weather.tonight, "storm_start": weather.storm_start, "storm_end": weather.storm_end,
		"landslide": weather.landslide, "skiff": skiff.world(), "machete": machete.world(),
	}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))

func restore(data: Dictionary) -> void:
	day = int(data.day)
	g.time = float(data.time)
	g.player.position = v3(data.player)+Vector3.UP*0.1
	# Never restore into the ground (an older save, or terrain that changed since).
	g.player.position.y = maxf(g.player.position.y, g.ground_surface_height(g.player.position)+0.1)
	g.last_dry_ground = g.player.position
	g.player.rotation.y = float(data.facing)
	g.player.velocity = Vector3.ZERO
	for item in data.items:
		items[item] = true
	for part in data.installed:
		installed[part] = true
	pages.clear()
	for page in data.pages:
		pages.append(int(page))
	for x in pickups:
		if data.taken.has(x.id):
			x.taken = true
			x.node.hide()
	g.wood = int(data.wood)
	g.decoys = int(data.decoys)
	flares = int(data.flares)
	bandages = int(data.bandages)
	glowsticks = int(data.glowsticks)
	gear.smokepots = int(data.get("smokepots", 0))   # (not in saves from before 24 December 2026)
	gear.herbs = int(data.get("herbs", 0))
	skiff.set_world(data.get("skiff", {}))
	machete.set_world(data.get("machete", {}))
	injured = bool(data.injured)
	threats.alert = float(data.alert)
	door_hp = float(data.door_hp)
	door_broken = bool(data.door_broken)
	set_door(bool(data.door_closed) and not door_broken)
	for i in data.collapsed:
		collapse_rope(int(i), true)
	weather.today = data.today
	weather.tonight = data.tonight
	weather.storm_start = float(data.storm_start)
	weather.storm_end = float(data.storm_end)
	weather.landslide = bool(data.landslide)
	if data.get("cable", false):
		zipline.fit()
	flashes_done = true
	intro = 99.0
	if bool(data.lit):
		lit = true
		lamp_light.show()
		beam.show()
		flare.show()
	saw_night_lit = bool(data.saw_night_lit)
	if bool(data.ship_ready):
		ship_ready = true
		build_ship()
	update_load()
	last_player = g.player.position
	g.show_message("Expedition resumed: day %d. Click to continue." % day, 0.0)

# ---- per step -----------------------------------------------------------------------------------

# The fuel can is a heavy load (island.carrying: slower, a hop instead of a jump, no sprinting or tree
# climbing). An injury also stops sprinting.
func update_load() -> void:
	g.carrying = (items.has("fuel") and not installed.has("fuel")) or items.has("petrol")   # a full can is heavy

func heavy() -> bool:  # no sprinting: injured (the heavy load is island.carrying)
	return injured

func speed_factor() -> float:
	return 0.7 if injured else 1.0

func sheltered(p: Vector3) -> bool:
	var rel := p-cabin
	return absf(rel.dot(cabin_dir)) < 2.1 and absf(rel.dot(cabin_dir.cross(Vector3.UP))) < 2.5 and absf(rel.y) < 2.5

func in_station(p: Vector3) -> bool:
	return Vector2(p.x-station.x, p.z-station.z).length() < 2.0 and absf(p.y-station.y) < 2.5

func indoor_at(p: Vector3) -> float:
	var c := mine_cell_at(p)
	if mine_floor.has(c) and p.y < mine_floor[c]+3.0:
		return 0.8 if c == mine_cells.back() else 1.0
	if inside_lighthouse(p):
		return 0.7
	return maxf(0.5 if sheltered(p) or in_station(p) else 0.0, g.hideouts.indoor_at(p))

func new_day() -> void:
	day += 1
	if not coop():
		g.moment("Day %d began" % day)
	weather.roll(day)
	g.show_message("DAY %d" % day, 3.0)
	if coop():
		g.coop.world_event("day", [day, weather.today, weather.tonight, weather.storm_start, weather.storm_end, weather.landslide])
	if not g.ended:
		save_game()

func apply_day(args: Array) -> void:
	if host():
		return
	day = int(args[0])
	weather.today = args[1]
	weather.tonight = args[2]
	weather.storm_start = float(args[3])
	weather.storm_end = float(args[4])
	weather.landslide = bool(args[5])
	g.show_message("DAY %d" % day, 3.0)
	weather.forecast()

func step(delta: float) -> void:
	var player: CharacterBody3D = g.player
	player_speed = Vector2(player.position.x-last_player.x, player.position.z-last_player.z).length()/maxf(delta, 1e-4)
	intro += delta
	if not flashes_done:
		# Far off, the lighthouse flashes three times and goes dark (the hook for the whole story).
		var t := intro-2.0
		flare.visible = t > 0.0 and t < 3.6 and fmod(t, 1.2) < 0.5
		lamp_light.visible = flare.visible
		loom.visible = flare.visible
		if intro > 2.2 and intro < 2.3:
			g.show_message("Far off, a lighthouse flashes three times...", 3.0)
		if t >= 3.6:
			flashes_done = true
			flare.visible = lit
			lamp_light.visible = lit
			loom.hide()
			g.show_message("...and goes dark. Search the wreck.", 3.5)
	if lit:
		lamp_head.rotation.y += delta*0.9
		beam.rotation.x = -0.05
		if g.night_active():
			saw_night_lit = true
			alert_timer -= delta
			if alert_timer <= 0.0 and host():
				alert_timer = 15.0
				g.population.alert(lighthouse, 260.0)
		elif saw_night_lit and not ship_ready and host():
			if coop():
				g.coop.world_event("ship", [])
			else:
				arrive_ship()
	# Falls: about 5 m injures, about 12 m (or any hard landing while injured) kills.
	var on_floor := player.is_on_floor()
	var hurtable: bool = not (g.me.down or g.me.escaped)
	if on_floor and last_vy < HURT_FALL and g.climb_path.is_empty() and not g.test_invisible and hurtable:
		if last_vy < DEADLY_FALL:
			g.lose("The fall was too far.")
			return
		injure("You land hard.")
		if g.ended:
			return
	last_vy = 0.0 if on_floor or not g.climb_path.is_empty() else player.velocity.y
	if hurtable:
		update_breath(delta)
	update_pry(delta)
	skiff.step(delta)
	machete.step(delta)
	if host():
		update_sleepers(delta)
	if g.ended:
		return
	if host():
		threats.step(delta, player_speed)
	else:
		threats.local_step(delta)
	if g.ended:
		return
	weather.step(delta)
	sites.update(delta)
	gear.step(delta)
	zipline.step(delta)
	if items.has("binoculars") and g.Prefs.pressed("binoculars") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		g.camera.fov = move_toward(g.camera.fov, 20.0, delta*220.0)
	else:
		g.camera.fov = move_toward(g.camera.fov, g.Prefs.fov, delta*220.0)
	last_player = player.position

func water_level_at(p: Vector3) -> float:
	# World v7: lakes and wetland pools are the generator's water cells (rivers are not "standing" water).
	var kind: int = g.gen.water_kind_at(p)
	if kind == g.gen.LAKE or kind == g.gen.MARSH:
		return g.gen.water_level_at(p)
	return -INF

func update_breath(delta: float) -> void:
	var eye: Vector3 = g.camera.global_position
	submerged = eye.y < g.water.surface_at(eye)-0.05  # any water: sea, lake, river, pool
	var hold := BREATH_MASK if items.has("mask") else BREATH_HELD
	if submerged:
		breath -= delta/hold
		if breath <= 0.0 and not g.test_invisible:
			breath = 0.0
			g.lose("You ran out of air under the water.")
	else:
		breath = minf(breath+delta*0.5, 1.0)
	water_veil.color.a = 0.42 if submerged and not g.ended else 0.0

func update_pry(delta: float) -> void:
	if not prying:
		return
	var lens := near_pickup(2.6)
	if lens.is_empty() or lens.id != "lens" or not g.crouched:
		prying = false
		pry_progress = 0.0
		g.show_message("You let go of the locker.", 2.0)
		return
	if fmod(pry_progress, 0.9) < delta:
		g.sound.act("pry", -3.0, 4.0)
	pry_progress += delta
	if pry_progress >= PRY_TIME:
		prying = false
		g.create_tween().tween_property(locker_door, "rotation:y", locker_door.rotation.y-1.9, 1.6).set_trans(Tween.TRANS_BACK)
		take(lens)

func arrive_ship() -> void:
	if ship_ready:
		return
	ship_ready = true
	build_ship()
	# She comes straight in from the sea, then swings round to lie across the end of the jetty.
	var berth := ship.position
	var heading := ship.rotation.y
	ship.position += sea_dir*140.0
	ship.rotation.y = heading-PI*0.5
	var way: Tween = g.create_tween().set_parallel()
	way.tween_property(ship, "position", berth, 18.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	way.tween_property(ship, "rotation:y", heading, 9.0).set_delay(9.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	g.show_message("Dawn. A ship is coming in to the lighthouse jetty!", 6.0)

# Broadside on to the end of the jetty, where the water is deep enough for her.
func build_ship() -> void:
	ship = Node3D.new()
	g.add_child(ship)
	ship.position = Vector3(jetty_end.x, -1.0, jetty_end.z)+sea_dir*3.1
	ship.rotation.y = yaw_of(sea_dir)+PI*0.5
	dressing.fit_out(ship)

# ---- the Hollow nest ----------------------------------------------------------------------------

func update_sleepers(delta: float) -> void:
	if sleepers.is_empty():
		return
	var player: CharacterBody3D = g.player
	var speed := Vector2(player.position.x-last_player.x, player.position.z-last_player.z).length()/maxf(delta, 1e-4)
	g.me.speed = speed if not coop() else g.me.speed
	g.refresh_local()
	stir = 0.0
	var wake := false
	for s in sleepers:
		var body: Node3D = s.body
		var f = g.nearest_survivor(body.position, s.get("focus") if s.state == "chase" else null)
		if f == null:
			continue
		s.focus = f
		var d: float = body.position.distance_to(f.position)
		match s.state:
			"sleep":
				if d > 30.0:
					s.stir = maxf(s.stir-delta*0.2, 0.0)
					continue
				var add := 0.0
				var sees: bool = not g.unseen(body.position+Vector3.UP*1.2, f.eye)
				if f.light and d < 13.0 and sees:
					add += 0.35+0.9*(1.0-d/13.0)
				if f.speed > 5.5 and d < 16.0:
					add += 0.8
				elif f.speed > 1.0 and not f.crouched and d < 6.0:
					add += 0.35
				elif f.speed > 0.6 and d < 2.5:
					add += 0.12
				if f.invisible:
					add = 0.0
				s.stir = clampf(s.stir+(add if add > 0.0 else -0.15)*delta, 0.0, 1.0)
				stir = maxf(stir, s.stir)
				if s.stir >= 1.0:
					wake = true
			"wake":
				s.timer += delta
				if s.timer > 1.4:
					s.state = "chase"
					s.anim.play("run", 0.2)
			"chase":
				if f.invisible or d > 42.0 or g.ended:
					s.state = "return"
					s.anim.play("walk", 0.3)
					continue
				hunt(s, f.position, 5.3, delta)
				if d < 1.3 and not g.blocked(body.position+Vector3.UP*1.0, f.eye):
					g.catch_survivor(f, body, s.anim, "Hollow")
					if coop():
						s.state = "kill"
						s.timer = 0.0
			"kill":
				s.timer += delta
				if s.timer > s.anim.get_animation("kill").length:
					s.state = "return"
					s.anim.play("walk", 0.3)
			"return":
				if hunt(s, s.home, 2.2, delta) < 0.6:
					s.state = "sleep"
					s.stir = 0.3
					s.anim.play("sleep", 0.8)
	if wake:
		for s in sleepers:
			if s.state == "sleep":
				s.state = "wake"
				s.timer = 0.0
				s.anim.play("wake", 0.05)
		g.creature_howl(sleepers[0].body.position)
		g.say_all("The Hollows are awake. RUN.", 3.0)

# Move toward goal at speed, steering around walls; returns the remaining distance.
func hunt(s: Dictionary, goal: Vector3, speed: float, delta: float) -> float:
	var body: Node3D = s.body
	var dir := Vector3(goal.x-body.position.x, 0, goal.z-body.position.z)
	var dist := dir.length()
	if dist < 0.1:
		return dist
	dir /= dist
	var chest := body.position+Vector3.UP*1.0
	for degrees in [0.0, 35.0, -35.0, 70.0, -70.0, 110.0, -110.0]:
		var steer := dir.rotated(Vector3.UP, deg_to_rad(degrees))
		if not g.blocked(chest, chest+steer*0.9):
			var next: Vector3 = body.position+steer*minf(speed*delta, dist)
			if g.water.too_deep(next):
				continue  # deep water is a refuge
			next.y = g.ground_surface_height(next)
			var c := mine_cell_at(next)
			if mine_floor.has(c):
				next.y = maxf(next.y, mine_floor[c])
			body.position = next
			s.heading = rotate_toward(s.heading, atan2(-steer.x, -steer.z), 8.0*delta)
			body.rotation.y = s.heading
			break
	return Vector3(goal.x-body.position.x, 0, goal.z-body.position.z).length()

# ---- HUD ----------------------------------------------------------------------------------------

# What to do next, in a sentence.
func goal() -> String:
	if skiff.goal() != "":
		return skiff.goal()
	if not pages.has(1):
		return "Find the keeper's cabin in the forest" if pages.has(0) else "Search the wreck"
	if ship_ready:
		return "The ship is here. Board it at the lighthouse jetty"
	if lit:
		return "Hold the lighthouse until dawn" if g.night_active() else "Stay alive until dawn. The ship will come to the lighthouse"
	return "Light the lighthouse lamp" if installed.size() == PARTS.size() else "Find the three parts of the lighthouse lamp"

# Where to go for it: [what, where, the spot], or a spot of INF when there is nowhere left to go for that one.
func leads() -> Array:
	if not pages.has(1):
		return [["The cabin", "", cabin]] if pages.has(0) else []
	if ship_ready:
		return [["The jetty", "", jetty_end]]+skiff.leads()
	if lit or installed.size() == PARTS.size():
		return [["The lighthouse", "", lighthouse_door]]+skiff.leads()
	var out: Array = []
	var where := {"core": ["the old mine", cell_center(mine_cells.back())], "lens": ["the flooded lab in the lake", lab], "fuel": ["the weather station on the summit", station]}
	for part in PARTS:
		if installed.has(part):
			out.append([PART_NAMES[part], "fitted", Vector3.INF])
		elif has_part(part):
			out.append([PART_NAMES[part], "you have it" if items.has(part) else g.coop.survivor_name(held_by[part])+" has it", Vector3.INF])
		else:
			out.append([PART_NAMES[part], where[part][0], where[part][1]])
	if not held_parts().is_empty():
		out.append(["The lighthouse", "fit what you have", lighthouse_door])
	if not items.has("mask") and not has_part("lens"):
		out.append(["A diving mask", "the fisherman's hut", hut])
	if not items.has("grapple"):
		out.append(["Rope and grapple", "the gorge camp", camp])
	return out+skiff.leads()

func gear_names() -> Array:
	var names := {"mask": "a diving mask", "grapple": "rope and grapple", "binoculars": "binoculars", "lantern": "a lantern", "pulley": "a cable pulley", "machete": "a machete"}
	for part in PARTS:
		names[part] = "the "+PART_NAMES[part].to_lower()
	var out: Array = []
	for item in names:
		if items.has(item) and not installed.has(item):
			out.append(names[item])
	return out+skiff.gear_names()

# What is about to go wrong. No numbers: how much the island has noticed you, and how near anything is, is for you to
# feel (world/mood.gd).
func warnings() -> Array:
	var out: Array = threats.warnings()+weather.warnings()+skiff.warnings()
	if stir > 0.05:
		out.append("Something stirs in the dark" if stir < 0.6 else "It's waking up")
	if lit and g.night_active() and not door_closed and g.player.position.distance_to(lighthouse) < 20.0:
		out.append("The lighthouse door is broken" if door_broken else "The lighthouse door is open")
	return out
