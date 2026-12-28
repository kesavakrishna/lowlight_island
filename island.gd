extends Node3D

const DAY := 145.0
const FIRST_DAWN := 32.0
const NIGHT := 245.0
const ISLAND_RADIUS := 1250.0
const COAST_TREES := ["Stilt-root Mangrove","Windswept Coastal Tree","Forked Rainforest Giant","Salt Palm"]
const HABITAT_TREES := ["Fluted Ironwood","Gatewood","Stormbreak Laurel","Copper Coppice","Whorl Cedar","Ravine Sailwood"]
# Bowcane, Terrace Myrtle, Flood Willow and Pendant Coffee were removed by the owner (4 Dec 2026, thin canes
# with sparse leaves); their spots take the shrubs below, or Bank Shrub by the water.
const SHRUBS := ["Needle Cushion","Stone Heather","Gap Candlewood","Nursewood Shoots","Windbreak Scrub","Laurel Bush","Croton Bush","Blossom Bush","Dome Shrub"]
# The Verdant set (world/make_stylized.gd, 4 Dec 2026): broad folded leaves with pale midribs, cushion crowns
# and smooth mossy stones, in the style of the owner's favourite hand-made models. Their leaves keep their own
# vein texture (not the habitat breeze material).
const VERDANT_SHRUBS := ["Laurel Bush","Croton Bush","Blossom Bush","Dome Shrub"]
const VERDANT_PLANTS := ["Broad Banana","Taro Heart","Spoon Rosette","Velvet Calathea","Paddle Ginger","Bird of Paradise",
	"Sunset Heliconia","Broadleaf Fern","Leaf Mound","Meadow Tuft","Tall Tuft","Lush Grass Patch"]
const VERDANT_ROCKS := ["Round Boulder A","Round Boulder B","Round Boulder C","Flat Slab","Pebble Scatter","Cobble Cluster"]
# The floor mix (owner: fewer ferns, more good grass): grass tufts first, then the broad-leaved plants and bushes.
const VERDANT_FLOOR := ["Meadow Tuft","Tall Tuft","Lush Grass Patch","Meadow Tuft","Lush Grass Patch","Velvet Calathea",
	"Paddle Ginger","Taro Heart","Spoon Rosette","Leaf Mound","Laurel Bush","Dome Shrub","Croton Bush","Blossom Bush","Broadleaf Fern"]
const HERBS := ["Folded Lance","Shield Runner","Rain Parasol","Pleated Ground Fan","Jointed Brookwort","Paired Duckleaf","Ribbon Climber","Shingle Creeper","Forked Tassel"]
var habitat_trees: Array = []
var coast_models: Array
var landforms := PackedVector4Array()
var gen := preload("res://world/generator/worldgen.gd").new()  # world v7: the island generator
var river_mouth := Vector2(200,200)
var river_paths: Array[PackedVector2Array] = []
var river_bend := Vector2.ZERO
var river_drift := Vector2.ZERO
var lake_outlet := Vector3.ZERO
var outlet_direction := Vector3.ZERO
var outlet_side := Vector3.ZERO
var outlet_length := 0.0
var outlet_bend := 0.0
var islet_side := 1.0
var world_seed := -1
var last_dry_ground := Vector3.ZERO
const SHORE_RADIUS := 203.0
const WALK := 4.7
const LOWEST_CLIMBABLE_TREE := 5.0

# A fork you can climb to. Seats sit on the tree's own branches (from the model skeleton); from there the
# player walks the branches freely on invisible footing. Bridge anchors keep a computed seat with a hidden pad.
class TreePerch:
	var trunk: Vector3
	var base: Vector3
	var seat: Vector3
	var heading: Vector3          # outward along the seat's branch
	var approach: Vector3         # side of the trunk the climb goes up, clear of the branch itself
	var step_off: Vector3         # trunk-side point above the branch where the player steps onto it
	var platform: StaticBody3D
	var leafy := true
	var higher: TreePerch
	var climb_anchor: Vector3
	var pose: Transform3D         # the tree model's transform
	var kind := ""
	var wood: Array[RID] = []     # this tree's own colliders, ignored when fitting a screen onto it
	var pad: StaticBody3D         # hidden footpad under a real-branch seat
	var width := 0.0
	var limb_t := -1.0            # skeleton branch the seat is on (-1: computed bridge seat)
	var reach := 0.0              # horizontal crown reach in metres; beyond it you have left this tree

var flora := {}
var skeletons := {}       # climbable species: trunk axis and main branches (flora/<kind>.skeleton.json)
var footing_shapes := {}  # invisible flat walking strips along thick branches, one shape per species
var leaf_grids := {}      # foliage vertex counts per LEAF_CELL, in model units, for hiding up a tree
const LEAF_CELL := 1.5
const LEAFY_COVER := 1100 # foliage vertices in the 3x3x3 cells around the head that count as hidden
                          # (about the 20th percentile at fork seats: bare outer wood stays exposed)
var trunk_shapes := {}
var root_contacts := {}
const GRID_STEP := 2
const CHUNK := 64
var height_tiles := {}
var habitat_tiles := {}
var terrain_colors := {}  # world update: terrain vertex colours per tile, until world/grass.gd bakes its maps
var grass_layer := preload("res://world/grass.gd").new()  # world update: grass and forest-floor herbs
var overlook_tree: TreePerch
var night_basin := Vector3.ZERO
var night_grove_enabled := false
var forest_cut := 0.0
var forest_share := 0.0
var forest_area := 0
var forest_walk := PackedVector3Array()
var trail_cells := {}
var shrub_neighbors := {}
var crown_anchors := {}
var glow_materials: Array[Material] = []  # cohesion pass: converted to the plant materials (world/nature.gd)
const SEGMENTS := 368
const RINGS := 364
var rng := RandomNumberGenerator.new()
var player := CharacterBody3D.new()
var camera := Camera3D.new()
var light := SpotLight3D.new()
var spill := OmniLight3D.new()  # the little of its light that falls round your feet
var lamps := preload("res://world/lamps.gd").new()  # every lamp that can flicker, your flashlight included
var mood := preload("res://world/mood.gd").new()  # how the island shows that something is hunting you
var hideouts := preload("res://world/hideouts.gd").new()  # the cave and the lookout near the crash
var hanging := preload("res://world/hanging.gd").new()  # lamps that sway from their hooks
var doors := preload("res://world/doors.gd").new()  # doors left ajar, which slam and jam during a hunt
var score := preload("res://world/score.gd").new()  # the music, and the sudden sounds
var smoke := preload("res://world/smoke.gd").new()  # what smoke pots give off; nothing sees through it
var props := preload("res://world/props.gd").new()  # the modelled things: wrecks, furniture, items
var sun := DirectionalLight3D.new()
var moon := DirectionalLight3D.new()
var atmosphere := Environment.new()
var river_phase := 0.0
var shafts := Node3D.new()
var shaft_material := StandardMaterial3D.new()
var motes := MultiMeshInstance3D.new()
var mote_material := ShaderMaterial.new()
var sky_material := ShaderMaterial.new()
var surfaces: Dictionary = {}
var leaf_clusters: Array[Transform3D] = []
var forest_meshes: Array[MeshInstance3D] = []
var collecting_forest := false
var creature := Node3D.new()
var creature_anim: AnimationPlayer        # the crash-site Hollow's animations (creatures/Hollow_anims.res)
var creature_busy := 0.0                  # seconds until it is done reeling, or with someone it caught (co-op)
var population := preload("res://creatures/population.gd").new()  # every other creature on the island
var test_invisible := false               # F9, testing only: no creature can see, feel or catch you
var spore_time := 0.0                     # Veilcap spores on you: glowing, seen from farther, no stamina regen
var snare_time := 0.0                     # Veilcap roots slowing you
var wading := false
var kill_creature: Node3D                 # the creature playing its kill on you; the camera turns to it
var kill_timer := 0.0
var shake := 0.0
var spore_veil := ColorRect.new()
var perches: Array[TreePerch] = []
var landmark_perch: TreePerch
var tree_sites: Array[Vector3] = []
var jungles: Array[Vector4] = []        # dense jungle patches: centre x, outline phase, centre z, radius
var jungle_trails: Array[Array] = []    # winding gaps: [centre, along, across, amplitude, frequency, phase]
var jungle_bridges: Array[Array] = []   # [start seat, end seat] of walkable crossings in the jungle
var crossing_logs := {}                 # a crossing's end seat -> its log's collider, which may touch that seat
var grove_bridge := false               # the crossing from the first tree to the lookout tree was laid (dress_grove)
var canopy_shade := 0.0                 # 0 in the open, 1 deep under a joined jungle canopy (eased)
var branch_platforms: Array[StaticBody3D] = []   # player-built plank platforms up in trees
var jump_requested := false             # Space pressed; applied on the next physics step if standing
const JUMP := 5.4                       # about 0.8 m high with the game's 18 m/s² gravity
const JUMP_CARRYING := 3.4              # a heavy load (the fuel can) keeps it to a hop (about 0.3 m)
var perch: TreePerch
var pursuing_perch: TreePerch
var creature_up := false
var climb_path := PackedVector3Array()
var preview: MeshInstance3D
var preview_material := StandardMaterial3D.new()
var placing_screen := false
var screen_angle := 0.0
var swamps: Array[Vector3] = []
const CANOPY := ["Umbrella Fig","Tiered Copperwood","Leaning River Myrtle","Crest Palm"]
const MEADOW := ["Meadow Hairgrass","Rose Plume Grass","Bronze Seed Sedge","Copper Bromeliad"]
const MARGIN := ["Marsh Rush","Silver Bank Grass","River Elephant Ear","Blue Ripple Lily","Bank Maidenhair"]
const UNDERGROWTH := ["Forest Carpet","Sword Fern","Violet Shieldleaf","Lime Strapleaf","Tower Fern"]
const OUTCROPS := ["Bedded Cliff Face","Moss Table Ledge","Fractured Twin Block","River Stair Outcrop","Shale Overhang"]
const STONES := ["Waterworn Boulder","Mossback Boulder","Ford Stepping Slab","River Gravel Fan","Broken Talus"]
enum Landscape { LAKE, WETLAND, GORGE, GRASSLAND }
var landscape: Landscape
var basin_sizes: Array[Vector2] = []
var fall_height := 0.0
var fall_distance := 0.0
var fall_edge := 0.0            # side coordinate of the waterfall cliff (negative side of the island)
var fall_river_u := 0.0         # where the stream crosses that cliff
var plateau_inner := 0.0        # crash-side edge of the waterfall's upland shelf
var plunge_pool := Vector3.ZERO # pool at the foot of the fall (y = its water level)
var plains: Array[Vector3] = []  # open plains: x = along axis, y = along side, z = radius
var ecology := preload("res://world/ecosystem.gd").new()
var karst := preload("res://world/karst.gd").new()  # limestone towers, boulders, cobbles and cliffs
var meadow_center := Vector2.ZERO
var meadow_size := Vector2.ZERO
var ridges: Array[Vector3] = []
var landmark_pads: Array[Vector3] = []
var terrain_noise := FastNoiseLite.new()
var karst_region_noise := FastNoiseLite.new()  # world update: where the karst core is
var mesa_noise := FastNoiseLite.new()          # the mesas and their upper tiers
var ramp_noise := FastNoiseLite.new()          # which mesa edges are cliffs and which are ramps
var mesa_height_noise := FastNoiseLite.new()   # 30-60 m mesas
var roll_noise := FastNoiseLite.new()          # gentle rolling hills and hollows
var roll_mask_noise := FastNoiseLite.new()     # where the ground rolls and where it stays flat
const MESA_LOW := 30.0
const MESA_HIGH := 60.0
var terrain_body: StaticBody3D
var terrain_material: ShaderMaterial
var bark_material := ShaderMaterial.new()  # v8: every tree's wood, and the fallen wood (world/bark.gdshader)
var trails := preload("res://world/trails.gd").new()  # v8: worn paths between the crash, story sites and fords
var ending := preload("res://world/ending.gd").new()   # the last thing you see
var falls := preload("res://world/falls.gd").new()     # the waterfalls
var clutter := preload("res://world/clutter.gd").new()  # v8: forest floor litter and marsh planting
var night_glow := preload("res://world/night_glow.gd").new()  # v9: Pandora-level glowing plants and moss at night
var floor_cover := preload("res://world/floor_cover.gd").new()  # v9: the forest-floor carpet that follows the camera
var overgrowth := preload("res://world/overgrowth.gd").new()  # v9: epiphytes, vines and glowing plants on the branches
var giants := preload("res://world/giants.gd").new()  # v9: giant trees with great limbs, banyan arches and leaning giants
var nature := preload("res://world/nature.gd").new()  # cohesion pass: one palette, wind, leaf light, moss field and distance fade for every model
var forest_features := preload("res://world/forest_features.gd").new()  # v9: forest rock formations, small streams and puddles
var waters: Array[ShaderMaterial] = []
var rock_noise := FastNoiseLite.new()
var supply_caches: Array[Node3D] = []
var unseen_places: Array = []        # [position, name] of every place you haven't walked up to yet
const HOWL := preload("res://audio/howl.ogg")
const LOWLIGHT_HOWL := preload("res://audio/lowlight_howl.ogg")   # the boss has a throat of his own
var howl := AudioStreamPlayer3D.new()
var howl_timer := 7.0
var warned_climb := false
const Hud := preload("res://ui/hud.gd")
var hud := Hud.new()                  # everything small on the screen (ui/hud.gd)
var notice := Hud.Notice.new()        # the big words in the middle: show_message()
var cover: Array[Vector3] = []
var bushes: Array[Vector3] = []
var tree: Vector3
var deck_center: Vector3
var cave: Vector3
var radio: Vector3
var dock: Vector3
var field: Vector3
var door: StaticBody3D
var door_built := false
var door_broken := false
var time := 0.0
var last_light_time := -1.0
var shown_glow := -1.0     # what the glowing plants were last given (update_light)
var started := false
var ended := false
var carrying := false
var crouched := false
var wood := 0
var decoys := 2
var fallen_trunks: Array = []   # [one end, the other end, reach] of every fallen trunk, on the ground (story/machete.gd)
var stamina := 100.0
var chase := false
var detection := 0.0
var investigate := 0.0
var target := Vector3.ZERO
var display_time := 0.0
var patrol := 0.0
var door_pressure := 0.0
var axis := Vector3.RIGHT
var side := Vector3.BACK
# The game is the Expedition, "The Last Signal" (story/expedition.gd). The six-minute rescue was removed
# in the water update (WATER-PLAN.md). Viewers such as the forest walk turn the story off.
var story_enabled := true
const EXPEDITION_PACE := 0.5         # the day-night cycle runs at half speed (about 7 minutes)
const TORCH_LIGHT := 22.0            # yours and your teammates' flashlights: how bright, and how fast it fades with
const TORCH_FALL := 0.3              # distance (slowly: it has to reach into the dark without burning what is close)
# How grim the island looks (Kesav, 23 December 2026: horror, not holiday). 0 is v9's sunny tropics with neon
# nights; 1 is a grey, dying jungle. It sets the daylight, the plants' colours and the night glow together.
const GLOOM := 0.85
# The sky's colours by day, at dusk and at night: first v9's, then the grim ones GLOOM moves them toward.
const HORIZON := [[Color("b4d4ee"),Color("f2a86a"),Color("243754")],[Color("9b9e8d"),Color("7a6158"),Color("1d282c")]]
const ZENITH := [[Color("2a6cc8"),Color("566098"),Color("0a1530")],[Color("5c6866"),Color("49454a"),Color("080d12")]]
const CLOUDS := [[Color("fbfcff"),Color("ffc592"),Color("2b3d5c")],[Color("aeb1a4"),Color("7f726b"),Color("2a3437")]]
var story: Node                      # story/expedition.gd, or null when story_enabled is off
var settings := preload("res://ui/settings.gd").new()  # pause menu, quality presets, sensitivity, volume
var water := preload("res://world/water.gd").new()        # every water body: surface, waves, depth, flow, swimming
var floaters := preload("res://world/floaters.gd").new()  # floating logs and crates, and the raft
var sound := preload("res://world/sound.gd").new()
var voices := preload("res://creatures/voices.gd").new()
var arms := preload("res://player/arms.gd").new()   # first-person arms and head motion (player/arms.gd)
var own_body := preload("res://player/own_body.gd").new()   # the rest of you, when you look down, and your shadow
var eye_height := 1.65        # sound pass: footsteps, ambience, water, weather, and how far your noise carries
var daylight := 1.0                  # 0 at night, 1 by day (update_light); the ambience follows it
var wardrobe := preload("res://creatures/wardrobe.gd").new()  # what the Hollows wear
var critters := preload("res://world/critters.gd").new()  # World v7: moths, fish and frogs (ambient)
var wildlife := preload("res://world/wildlife.gd").new()  # crows, bats and crabs: they startle you, and they warn you
var spawn_rules := preload("res://world/spawn_rules.gd").new()  # World v7: per-model spawn rules
var reef := preload("res://world/reef.gd").new()          # everything on the seabed: dead coral, kelp, wrecks
var indoor := 0.0                    # 0 outside, 1 deep in the mine (eased): dims the ambient light
static var resume := false           # C on the title screen: rebuild the saved expedition's island and restore it
# Expedition weather (story/weather.gd) feeds these into update_light; all are neutral in the rescue.
var weather_dim := 0.0               # storm darkness
var fog_extra := 0.0                 # extra haze on fog days and nights
var moon_tint := Color("9cbcf0")     # red on a blood moon
var flash := 0.0                     # lightning
var sea_offset := 0.0                # tide: the sea is this much above its usual level

const Survivor := preload("res://net/survivor.gd")
var me = Survivor.new()               # the local player, as creatures see them (refresh_local)
var survivors: Array = [me]           # everyone on the island; teammates join in co-op
var focus = me                        # the survivor a population creature is dealing with right now
var hunted                            # the survivor the crash-site Hollow is after
var coop: Node                        # net/coop.gd in a co-op run, otherwise null
var lobby: Control                    # net/lobby.gd while the co-op lobby is open on the title screen
var island_map: Control               # ui/island_map.gd (M during a run)
var pings: Array = []                 # [position, label, Label3D, seconds left]
var quiet := false                    # replaying a co-op run after a reconnect: no messages
const SHOVE_COST := 30.0
var prone := false                    # Ctrl: lie flat (implies crouched)
var lean := 0.0                       # -1 peek left .. 1 peek right (held)
var nerve := 1.0                      # 1 steady .. 0 shaken; private, local only
var nerve_veil := TextureRect.new()   # dark edges, stronger as nerve drops
var phantom: Node3D                   # a hallucinated shadow at the edge of view (this screen only)
var phantom_time := 0.0
var phantom_clock := 30.0
var glimpsed: Node3D                  # who stood there in the last flash of lightning (this screen only)
const Prefs := preload("res://ui/prefs.gd")
var menus: Control                    # ui/menus.gd: How to play (H) and Options (O)
var overlay := CanvasLayer.new()      # over the main menu (4) and pause menu (5): How to play, Options, the lobby
var playtest: Control                 # ui/playtest.gd: run reports, the post-run question, F8 notes
var chaos := false                    # --bot=chaos: presses random keys (soak test)
var chaos_clock := 0.0
var chaos_move := Vector3.ZERO
var hint_box := PanelContainer.new()
var hint_label := Label.new()
var hint_time := 0.0
var hint_clock := 0.0
var caption := Label.new()
var caption_time := 0.0
var bot := false                      # --bot: a scripted test player (co-op smoke test)
static var dev_args_read := false     # --host / --join / --autostart / --quit-after are read once per launch
static var autostart := 0
static var autostart_mode := "expedition"   # --mode=continue with --autostart resumes the crew save

func generate_layout() -> void:
	if world_seed < 0:
		rng.randomize()
		# Kept non-negative: a negative seed (saved, or sent to a joining friend) would read as "no seed" and
		# grow a different island.
		world_seed = rng.seed & 0x7FFFFFFFFFFFFFFF
		rng.seed = world_seed
	else:
		rng.seed = world_seed
	river_phase = rng.randf_range(0.0,TAU)
	var angle := rng.randf_range(0.0, TAU)
	axis = Vector3(cos(angle), 0, sin(angle))
	side = Vector3(-axis.z, 0, axis.x)
	# World v7: the whole island comes from the generator (world/generator/worldgen.gd, WORLD-V7.md).
	gen.build(world_seed)
	# The old layout's anchors, kept for the systems that still read them, now taken from the new land.
	field = axis * rng.randf_range(37,41)
	tree = field + side * 17.0
	deck_center = tree + side * 2.65 + axis * 1.35
	cave = field - side * 19.0
	hideouts.choose_cave()
	radio = axis * rng.randf_range(96,122) + side * rng.randf_range(-7.0, 7.0)
	dock = -axis*40.0
	while coast_depth(dock) > 6.0 and dock.length() < 1500.0: dock -= axis*2.0
	landscape = rng.randi_range(0,3) as Landscape
	# Lakes (the great lake last: the flooded lab is in it) stand in for the old basins.
	var great: Dictionary = {}
	for lake in gen.lakes:
		if lake.great:
			great = lake
		else:
			swamps.append(Vector3(lake.center.x, 0, lake.center.z))
			basin_sizes.append(lake.radius)
	while swamps.size() < 2:  # the story needs at least two marshes: wetland pools
		var p := random_spot_with(gen.T_MARSH)
		swamps.append(p)
		basin_sizes.append(Vector2(12, 10))
	swamps.append(Vector3(great.center.x, 0, great.center.z))
	basin_sizes.append(great.radius)
	lake_outlet = swamps.back()
	outlet_direction = Vector3.FORWARD
	outlet_side = Vector3.RIGHT
	outlet_length = 0.0
	river_mouth = Vector2(0.0, 0.0)
	fall_height = 0.0  # the old waterfall shelf is gone; the generator's rivers make their own falls
	# The gorge camp's pool: the biggest inland waterfall (or the foot of the highest cliff).
	plunge_pool = Vector3.INF
	var biggest := 0.0
	for f in gen.falls:
		if float(f.drop) > biggest:
			biggest = f.drop
			plunge_pool = f.foot
	if plunge_pool == Vector3.INF:
		plunge_pool = random_spot_with(gen.T_HIGHLAND)
		plunge_pool.y = gen.height_at(plunge_pool)
	meadow_center = Vector2(99999, 99999)
	meadow_size = Vector2(1, 1)
	landmark_pads.append(Vector3(0,10,0))
	# Islets in the old landform slots 7 and 8 (the shipwreck looks for them).
	for k in range(7):
		landforms.append(Vector4(0, 0, 1, 1))
	for k in range(2):
		var islet: Vector3 = gen.islets[k%gen.islets.size()]
		var at := Vector3(islet.x, 0, islet.z)
		landforms.append(Vector4(at.dot(axis), at.dot(side), islet.y, islet.y))
	terrain_noise.seed = rng.randi()
	terrain_noise.frequency = 0.012
	for field_noise in [karst_region_noise, mesa_noise, ramp_noise, mesa_height_noise, roll_noise, roll_mask_noise]:
		field_noise.seed = rng.randi()
	karst_region_noise.frequency = 0.0022
	# Open plains: the middles of the big grassland cells.
	for s in gen.seeds:
		if s[1] == gen.GRASS and plains.size() < 6:
			var c: Vector2 = s[0]
			var at := Vector3(c.x, 0, c.y)
			plains.append(Vector3(at.dot(axis), at.dot(side), 70.0))
	water.plan_lagoon()  # the showcase lagoon, on the new coast

func random_spot_with(flag: int) -> Vector3:
	for attempt in range(20000):
		var p := Vector3(rng.randf_range(-1100, 1100), 0, rng.randf_range(-1100, 1100))
		if gen.has(p, flag):
			return p
	return Vector3(200, 0, 200)

# World v7: always empty (the old mesa cascades are gone; the generator's falls replace them). Kept because
# world/water.gd and the capture scripts still read it.
var cascades: Array[Array] = []
const CASCADE_POOL := 6.5

func plan_cascades() -> void:
	var wanted := rng.randi_range(3, 6)
	for attempt in range(5000):
		if cascades.size() >= wanted:
			break
		var p := axis*rng.randf_range(-220.0, 520.0)+side*rng.randf_range(-520.0, 520.0)
		var depth := coast_depth(p)
		var lift := karst_lift(p, depth, p.dot(axis)) if depth > 30.0 else 0.0
		if lift < 22.0:
			continue
		var turn := rng.randf()*TAU
		for k in range(8):
			var dir := Vector3(cos(turn+k*TAU/8.0), 0, sin(turn+k*TAU/8.0))
			var top := p
			var found := false
			for s in range(1, 40):
				var q := p+dir*s*0.5
				if karst_lift(q, coast_depth(q), q.dot(axis)) < lift-1.5:
					top = p+dir*(s-1)*0.5
					found = true
					break
			if not found:
				continue
			var pool := top+dir*(CASCADE_POOL+3.0)
			if karst_lift(pool, coast_depth(pool), pool.dot(axis)) > 3.0 or swamp_weight(pool) > 0.0 or freshwater_distance(pool) < 12.0:
				continue
			if cascades.any(func(c: Array) -> bool: return (c[1] as Vector3).distance_to(pool) < 110.0):
				continue
			var level := INF
			for r in range(9):
				var ring := pool if r == 8 else pool+Vector3(cos(r*TAU/8.0), 0, sin(r*TAU/8.0))*CASCADE_POOL
				level = minf(level, elevation(ring))
			top.y = elevation(top-dir*1.0)
			if top.y-level < 15.0:
				continue
			cascades.append([top, pool, level+0.15, dir])
			break

# How deep the ground is cut for a cascade's plunge pool (used by elevation()).
func cascade_pool(pos: Vector3, h: float) -> float:
	for c in cascades:
		var d := Vector2(pos.x-c[1].x, pos.z-c[1].z).length()
		if d < CASCADE_POOL+1.5:
			h = lerpf(h, minf(h, float(c[2])-1.3), 1.0-smoothstep(CASCADE_POOL-1.5, CASCADE_POOL+1.5, d))
	return h

func cascade_at(p: Vector3) -> int:
	for i in range(cascades.size()):
		if Vector2(p.x-cascades[i][1].x, p.z-cascades[i][1].z).length() < CASCADE_POOL:
			return i
	return -1

# Main menu and loading progress (ui/main_menu.gd). The menu shows once per session; a new island after a
# run (R) or a resumed save (C on the start screen) goes straight to the loading view.
static var menu_shown := false
var menu: CanvasLayer = null
# How far through the build each stage ends (ms, measured on seed 1057 with this loading screen showing, the generator's
# loops on one thread: 80 s with a release build on a busy laptop, about 64 s on a quiet one, 24 December 2026), and
# what the loading screen says while the next one runs.
const LOAD_PLAN := {
	"start": [0, "Shaping the island"], "generate_layout": [15190, "Mapping the forests"],
	"map_forest": [15670, "Gathering plants and stones"], "nature": [17630, "Raising the land"],
	"build_terrain": [28540, "Setting cliffs and towers"], "karst.place_karst": [30430, "Wearing the trails"],
	"trails.build": [31700, "Growing the rainforest"], "ecology.reserve_nursewood": [31760, "Growing the rainforest"],
	"build_rainforest": [32140, "Growing the jungle"], "build_jungle": [32520, "Growing the understory"],
	"add_understory": [32860, "Growing the forests across the island"], "plant_outer_island": [48060, "Planting the forest floor"],
	"dress_forest_floor": [50780, "Planting the forest floor"], "batch_forest": [50910, "Building the lookout"],
	"build_treehouse": [50940, "Hanging the leaves"], "add_leaves": [51440, "Growing the grass"],
	"add_grass": [58120, "Dressing the riverbanks"], "karst.dress_water": [59380, "Weathering the cliffs"],
	"karst.skin_steep": [66140, "Carpeting the forest floor"], "floor_cover": [68670, "Scattering logs and stones"],
	"clutter.build": [72230, "Settling the stones"], "karst.flush_cobbles": [73130, "Fitting the branches"],
	"refit_blocked_forks": [73240, "Growing the reef"], "reef.build": [73580, "Waking the wildlife"],
	"critters.build": [73850, "Setting things afloat"], "floaters.build": [73860, "Something stirs in the dark"],
	"build_creature": [73870, "Painting the distant forest"], "build_far_forest": [77480, "Finishing touches"],
	"grass_layer.build": [79000, "Something is watching"], "done": [79550, "Ready"],
}

# One finished stage of the build: timing, and with the menu showing, the progress bar and a frame drawn.
# (Without the menu this never waits, so tests still get the whole island the moment it enters the tree.)
func stage(label: String) -> void:
	stamp(label)
	keep_alive()
	if menu != null and LOAD_PLAN.has(label):
		menu.progress(float(LOAD_PLAN[label][0])/float(LOAD_PLAN.done[0]), LOAD_PLAN[label][1] + "...")
		await get_tree().process_frame

func _ready() -> void:
	me.local = true
	overlay.layer = 6
	add_child(overlay)
	# The main menu (only when the game runs itself: test scripts run their own main loop and expect the
	# island to be built the moment it enters the tree). A co-op run (net/net.gd) shows only its loading screen.
	var playing := get_tree().get_script() == null
	var session := net()
	var in_coop: bool = session != null and session.in_match and not session.match_params.is_empty()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed=") and not in_coop:
			world_seed = int(a.get_slice("=", 1))   # replay an island on purpose
	if in_coop:
		world_seed = int(session.match_params["seed"])
		resume = false
	if session != null:
		session.match_begin.connect(_on_match_begin)   # the lobby can start a run from the main menu
		session.roster_changed.connect(_on_roster_changed)
	var connecting := false
	for x in OS.get_cmdline_user_args():
		connecting = connecting or x == "--host" or x.begins_with("--join=")
	if not in_coop and not dev_args_read and connecting:
		# A launch with --host / --join (tests, LAN): connect now and wait; Net.match_begin reloads the island
		# into the co-op run once the host starts it (--autostart=N starts it when N players are in).
		set_process(false)
		set_physics_process(false)
		if playing:
			menu = preload("res://ui/main_menu.gd").new()
			add_child(menu)
			menu.setup(self, false)
		menu_shown = true
		read_dev_args()
		return
	water.setup(self)   # before settings.setup() below: its apply() reaches water.apply_quality(), which reads g
	if playing:
		set_process(false)  # nothing per frame until the island exists
		set_physics_process(false)
		add_child(settings)  # early, so the menu's Settings button works
		settings.setup(self)
		menu = preload("res://ui/main_menu.gd").new()
		add_child(menu)
		var choosing: bool = not menu_shown and not in_coop
		menu.setup(self, choosing)
		if choosing:
			menu_shown = true
			var choice: String = await menu.chosen
			if choice == "load":
				resume = true
		for i in range(3):
			await get_tree().process_frame
	add_child(water)
	mood.g = self
	add_child(mood)
	doors.g = self  # before the buildings go up: they hang their doors here
	add_child(doors)
	hanging.setup(self)
	add_child(hanging)
	hideouts.g = self
	add_child(hideouts)
	if story_enabled:
		story = preload("res://story/expedition.gd").new()
		story.g = self
		if resume:
			resume = false
			var saved: Dictionary = story.read_save()
			if not saved.is_empty():
				world_seed = int(saved.seed)
				story.pending = saved
	if playing:
		water.set_process(false)
	var build_start := Time.get_ticks_msec()
	await stage("start")
	generate_layout()
	await stage("generate_layout")
	map_forest()
	await stage("map_forest")
	await build_world()
	if playing:
		set_process(true)
		set_physics_process(true)
		water.set_process(true)
	add_child(population)
	population.setup(self)
	if story != null:
		add_child(story)
		story.populate()
	print("island %d built in %.1f s" % [world_seed, (Time.get_ticks_msec()-build_start)/1000.0])
	add_child(player)
	player.collision_layer = 2
	player.collision_mask = 1 | clutter.STEP_OVER
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.1
	shape.shape = capsule
	shape.position.y = 0.55
	player.add_child(shape)
	player.floor_snap_length = 0.34
	player.floor_max_angle = clutter.WALKABLE  # mountainsides up to 48 degrees can be walked up
	player.add_child(camera)
	camera.position.y = 1.65
	camera.fov = 76
	player.look_at(axis*17.0+side*13.0 if story == null else story.lighthouse*Vector3(1, 0, 1))  # you wake up facing the light that flashes
	# Start standing on the real ground (the v7 terrain is not flattened to 0 m at the crash), and make that
	# the fall-through rescue point too (it defaulted to 0,0,0, inside the ground).
	player.position.y = ground_surface_height(player.position)+0.1
	last_dry_ground = player.position
	camera.add_child(light)
	light.spot_range = 30
	light.spot_angle = 25
	light.light_energy = TORCH_LIGHT
	light.spot_attenuation = TORCH_FALL
	light.shadow_enabled = true
	light.light_color = Color("ffeed6")
	light.add_child(spill)
	spill.light_color = light.light_color
	spill.omni_range = 6.0
	spill.light_volumetric_fog_energy = 0.0
	light.hide()
	add_child(lamps)
	lamps.setup(self)
	howl.stream = HOWL
	howl.volume_db = -8.0
	howl.unit_size = 8.0
	howl.max_distance = 90.0
	add_child(howl)
	add_child(sound)
	sound.setup(self)
	add_child(score)
	score.setup(self)
	add_child(smoke)
	smoke.setup(self)
	add_child(voices)
	voices.setup(self)
	camera.add_child(arms)
	arms.setup(self)
	own_body.setup(self)
	setup_build_preview()
	update_light()
	setup_hud()
	island_map = preload("res://ui/island_map.gd").new()
	island_map.game = self
	notice.get_parent().add_child(island_map)
	menus = preload("res://ui/menus.gd").new()
	menus.game = self
	overlay.add_child(menus)
	playtest = preload("res://ui/playtest.gd").new()
	playtest.game = self
	notice.get_parent().add_child(playtest)
	apply_prefs()
	if in_coop:
		coop = preload("res://net/coop.gd").new()
		add_child(coop)
		coop.setup(self)
		read_dev_args()   # test options (start time, test downs) before the crew is placed and the run starts
		coop.place_crew()
		if story != null and session.match_params.has("save"):
			story.restore_crew(session.match_params["save"])
		if menu != null:
			stamp("done")
			menu.finish()
		return
	read_dev_args()
	var saved: Dictionary = preload("res://story/expedition.gd").read_save()
	var resume_line := "\nC  continue the saved expedition (day %d)" % int(saved.day) if not saved.is_empty() else ""
	show_message("LOWLIGHT ISLAND\nThe island is dark. Click to start.\nM  play with friends     H  How to play     O  Options" + resume_line, 0.0)
	if story != null and not story.pending.is_empty():
		story.restore(story.pending)
		story.pending = {}
	if menu != null:
		stamp("done")
		menu.finish()

# Building an island takes many seconds; in a co-op session keep answering the network meanwhile
# so the connection isn't dropped (net.gd also allows a long timeout).
func keep_alive() -> void:
	var session := net()
	if session != null and session.in_session:
		multiplayer.poll()

# A key moment for the run report's timeline.
func moment(text: String) -> void:
	if playtest != null:
		playtest.moment(text)

func net() -> Node:
	return get_node_or_null("/root/Net")

# Command-line options for testing co-op without the lobby (each read once per launch):
#   --host / --join=ADDRESS / --name=NAME / --autostart=N (host starts once N are in) / --seed=N
#   --bot (play the Expedition by script) / --quit-after=SECONDS (print a SMOKE line and quit)
func read_dev_args() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--bot":
			bot = true
		elif a == "--bot=chaos":
			chaos = true
		elif a == "--bot=idle":
			bot = false   # stands where it spawned (screenshots)
		elif a == "--look-at-crew" and coop != null:
			get_tree().create_timer(0.5).timeout.connect(func() -> void:
				for s in survivors:
					if not s.local:
						player.look_at(Vector3(s.position.x, player.position.y, s.position.z))
						camera.rotation.x = -0.12
						break)
		elif a == "--invisible":
			test_invisible = true   # testing: creatures ignore this player
		elif a.begins_with("--test-down=") and coop != null and coop.is_host:
			coop.test_down_at = float(a.get_slice("=", 1))
		elif a == "--test-skip-night" and coop != null and coop.is_host:
			coop.test_skip_night = true
		elif a.begins_with("--drop-after=") and coop != null and not coop.is_host and not session_rejoined():
			var after := float(a.get_slice("=", 1))
			get_tree().create_timer(after).timeout.connect(func() -> void:
				print("[test] dropping the connection")
				net().debug_drop())
		elif a.begins_with("--start-time=") and coop != null and coop.is_host:
			coop.test_start_time = float(a.get_slice("=", 1))
		elif a.begins_with("--test-nerve="):
			nerve = float(a.get_slice("=", 1))
			phantom_clock = 1.0
		elif a.begins_with("--open="):
			var which := a.get_slice("=", 1)
			get_tree().create_timer(3.0).timeout.connect(func() -> void:
				if which == "map":
					island_map.toggle()
				else:
					menus.open(which))
		elif a.begins_with("--screenshot="):
			var shot_path := a.get_slice("=", 1)
			var delay := 8.0
			for b in args:
				if b.begins_with("--shot-delay="):
					delay = float(b.get_slice("=", 1))
			get_tree().create_timer(delay).timeout.connect(func() -> void:
				get_viewport().get_texture().get_image().save_png(shot_path)
				print("screenshot saved ", shot_path))
		elif a.begins_with("--quit-after="):
			get_tree().create_timer(float(a.get_slice("=", 1))).timeout.connect(smoke_report)
	if dev_args_read:
		return
	dev_args_read = true
	var session := net()
	if session == null:
		return
	var pname := "Bot" if bot else ""
	for a in args:
		if a.begins_with("--name="):
			pname = a.get_slice("=", 1)
		elif a.begins_with("--seed="):
			session.forced_seed = int(a.get_slice("=", 1))
		elif a == "--test-saves":
			# Tests save to their own files, never over a player's real expedition.
			var ex = preload("res://story/expedition.gd")
			ex.save_path = "user://test_expedition_save.json"
			ex.lore_path = "user://test_expedition_lore.json"
			ex.crew_save_path = "user://test_crew_save.json"
		elif a.begins_with("--mode="):
			autostart_mode = a.get_slice("=", 1)
		elif a.begins_with("--autostart="):
			autostart = int(a.get_slice("=", 1))
			session.min_players = maxi(autostart, 1)
	for a in args:
		if a == "--host":
			session.host_session(session.DEFAULT_PORT, pname if pname != "" else "Host")
		elif a.begins_with("--join="):
			session.join_session(a.get_slice("=", 1), session.DEFAULT_PORT, pname if pname != "" else "Guest")

func session_rejoined() -> bool:
	return net() != null and net().match_params.has("rejoin")

func _on_roster_changed() -> void:
	var session := net()
	if autostart > 0 and session.is_host and not session.in_match and session.roster.size() >= autostart:
		autostart = 0   # once per launch: a test host never loops into a second run
		if autostart_mode == "continue":
			session.start_match("expedition", preload("res://story/expedition.gd").read_crew_save())
		else:
			session.start_match(autostart_mode)
	if lobby != null:
		lobby.refresh()

func _on_match_begin(_params: Dictionary) -> void:
	get_tree().call_deferred("reload_current_scene")   # may arrive mid-_ready (a host starting alone)

func open_lobby() -> void:
	if lobby != null:
		return
	lobby = preload("res://net/lobby.gd").new()
	lobby.game = self
	overlay.add_child(lobby)
	notice.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_lobby() -> void:
	if lobby != null:
		lobby.queue_free()
		lobby = null
	notice.show()

# A fingerprint of the generated island and its creatures: equal on every game in a co-op run.
func world_fingerprint() -> int:
	var parts: Array = [perches.size(), tree_sites.size(), supply_caches.size()]
	for c in population.list:
		parts.append(snappedf(c.home.x, 0.1))
	for site in tree_sites:
		parts.append(snappedf(site.x, 0.1))
	return hash(str(parts))

func fingerprint_parts() -> String:
	var homes: Array = []
	for c in population.list:
		homes.append(snappedf(c.home.x, 0.1))
	var sites: Array = []
	for site in tree_sites:
		sites.append(snappedf(site.x, 0.1))
	return "perches=%d sites=%d/%d caches=%d pop=%d" % [perches.size(), tree_sites.size(), hash(str(sites)), supply_caches.size(), hash(str(homes))]

func smoke_report() -> void:
	var role := "solo"
	if coop != null:
		role = "host" if coop.is_host else "client"
	var moved := 0.0
	for s in survivors:
		if not s.local:
			moved = maxf(moved, s.position.length())
	print("SMOKE %s players=%d started=%s time=%.1f fingerprint=%d snapshots=%d inputs=%d remote_from_spawn=%.1f local_from_spawn=%.1f" % [
		role, survivors.size(), started, time, coop.built_fingerprint if coop != null else world_fingerprint(), coop.snapshots if coop != null else 0, coop.remote_inputs if coop != null else 0,
		moved, player.position.length()])
	print("FINGERPRINT " + fingerprint_parts())
	get_tree().quit()

# The island can be freed before it builds (from the main menu or the lobby into a co-op run). Free the nodes
# its members made but never put in the tree (player, camera, HUD labels...), so nothing leaks.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		free_orphans(self)

# Free the nodes an object's variables hold that were never added to the tree, and theirs in turn (ui/settings.gd
# makes its panel's controls up front and adds them only in setup()).
static func free_orphans(owner: Object) -> void:
	for p in owner.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v = owner.get(p.name)
			if typeof(v) == TYPE_OBJECT and is_instance_valid(v) and v is Node and v != owner and v.get_parent() == null:
				free_orphans(v)
				v.free()

func material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	mat.metallic_specular = 0.19
	return mat

func mesh(parent: Node3D, model: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = model
	obj.material_override = material(color)
	parent.add_child(obj)
	obj.position = pos
	if collecting_forest and parent == self:
		forest_meshes.append(obj)
	return obj

func box(pos: Vector3, size: Vector3, color: Color, solid := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	add_child(body)
	body.position = pos
	var model := BoxMesh.new()
	model.size = size
	mesh(body, model, Vector3.ZERO, color)
	if solid:
		var collision := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		collision.shape = bounds
		body.add_child(collision)
	return body

func surface(obj: MeshInstance3D, color: Color, grain: Vector3, variation: float, stone := false, bark := false) -> void:
	var key := [color, grain, variation, stone,bark]
	if not surfaces.has(key):
		var shader_material := ShaderMaterial.new()
		shader_material.shader = preload("res://surface.gdshader")
		shader_material.set_shader_parameter("base_color", color)
		shader_material.set_shader_parameter("grain", grain)
		shader_material.set_shader_parameter("variation", variation)
		shader_material.set_shader_parameter("stone", stone)
		shader_material.set_shader_parameter("bark",bark)
		surfaces[key] = shader_material
	obj.material_override = surfaces[key]

func branch(parent: Node3D, start: Vector3, end: Vector3, base_radius: float, tip_radius: float) -> MeshInstance3D:
	var wood_mesh := CylinderMesh.new()
	wood_mesh.height = start.distance_to(end)
	wood_mesh.bottom_radius = base_radius
	wood_mesh.top_radius = tip_radius
	wood_mesh.radial_segments = 9
	var obj := mesh(parent,wood_mesh,start.lerp(end,0.5),Color("5a4d37"))
	obj.quaternion = Quaternion(Vector3.UP,(end-start).normalized())
	surface(obj,Color("5a4d37"),Vector3(8,0.52,8),0.54)
	return obj

func build_world() -> void:
	stamp("(before build_world)")
	var world := WorldEnvironment.new()
	world.environment = atmosphere
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.sky = Sky.new()
	atmosphere.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	atmosphere.sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky_material.shader = preload("res://sky.gdshader")
	sky_material.set_shader_parameter("cloud_map",preload("res://weather_noise.res"))
	atmosphere.sky.sky_material = sky_material
	# v8: the look of the build the owner wants back (694412c, the Compatibility renderer): flat tinted ambient,
	# plain distance fog, linear tone mapping, no colour adjustment. SSAO stays available to the presets but is
	# switched off where the old look is matched (ui/settings.gd).
	# v9 lighting pass (owner: sunny days must read as sunny): the sky is the fill light (blue from above, the
	# ground's green bounce from below: sky.gdshader's cubemap pass), blended with a tint colour for the
	# canopy and the night (update_light), against a much stronger, warmer sun; a film tone curve (AgX)
	# keeps the brighter sun from clipping and gives richer colour.
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	atmosphere.fog_enabled = true
	atmosphere.fog_density = 0.006
	atmosphere.fog_sky_affect = 0.0
	atmosphere.fog_height = 0.5
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_AGX
	atmosphere.tonemap_exposure = 1.1
	atmosphere.adjustment_enabled = true
	# v9 (owner: real light shafts on every preset): volumetric fog lit by the sun through the canopy's
	# shadows; its density follows the canopy and the time of day (update_light).
	atmosphere.volumetric_fog_enabled = true
	atmosphere.volumetric_fog_density = 0.0
	atmosphere.volumetric_fog_anisotropy = 0.62
	atmosphere.volumetric_fog_length = 72.0
	atmosphere.volumetric_fog_ambient_inject = 0.0
	atmosphere.ssao_radius = 1.6
	atmosphere.ssao_intensity = 1.6
	atmosphere.ssao_light_affect = 0.15
	# No bloom by day: it turned specks of sky between swaying leaves into flickering points of light.
	# v9: night only (update_light), above an HDR threshold of 1, so only glowing plants, moss and the moon.
	atmosphere.glow_hdr_threshold = 1.0
	atmosphere.glow_bloom = 0.0
	atmosphere.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for level in range(7):
		atmosphere.set_glow_level(level, [0.0, 0.5, 0.8, 0.45, 0.12, 0.0, 0.0][level])  # v9: a tight halo (the wide levels made a cloud)
	add_child(world)
	add_child(sun)
	add_child(moon)
	sun.shadow_enabled = true
	moon.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS  # v9: crisper near, reaching further
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 105
	moon.directional_shadow_max_distance = 96
	coast_models = JSON.parse_string(FileAccess.get_file_as_string("res://flora/coast-collection.json"))
	for species in ["Shelfwood","Veil Banyan","Crown Fern","Tide Fern","Amethyst Rosette","Lantern Shelves","Canopy Crossing","Curtain Vine","Lantern Orchid","Young Shelfwood","Arch Palm","Elephant Ear","Creeper Mat"]+CANOPY+MEADOW+MARGIN+UNDERGROWTH+OUTCROPS+STONES+coast_models:
		flora[species] = load("res://flora/"+species+".res")
		if species in ["Shelfwood","Veil Banyan","Crown Fern","Tide Fern","Young Shelfwood","Arch Palm"]+COAST_TREES:
			flora[species+" distant"] = load("res://flora/"+species+" distant.res")
	for species in ["Shelfwood","Veil Banyan","Arch Palm"]+CANOPY+COAST_TREES:
		skeletons[species] = JSON.parse_string(FileAccess.get_file_as_string("res://flora/"+species+".skeleton.json"))
	for base in HABITAT_TREES+SHRUBS+HERBS:
		for suffix in [""," - spreading"]:
			var kind: String = base+suffix
			flora[kind] = load("res://flora/"+kind+".res")
			if base in HABITAT_TREES:
				habitat_trees.append(kind)
				flora[kind+" distant"] = load("res://flora/"+kind+" distant.res")
				skeletons[kind] = JSON.parse_string(FileAccess.get_file_as_string("res://flora/"+kind+".skeleton.json"))
	# World update: the new trees and plants (world/make_flora.gd).
	for kind in NEW_TREES+NEW_FILLERS+["Arch Root"]:
		flora[kind] = load("res://flora/"+kind+".res")
		flora[kind+" distant"] = load("res://flora/"+kind+" distant.res")
		skeletons[kind] = JSON.parse_string(FileAccess.get_file_as_string("res://flora/"+kind+".skeleton.json"))
	for kind in giants.KINDS:  # v9: giant forms (world/giants.gd plants them; not in tree_kinds, so the forest mix is unchanged)
		flora[kind] = load("res://flora/"+kind+".res")
		flora[kind+" distant"] = load("res://flora/"+kind+" distant.res")
		skeletons[kind] = JSON.parse_string(FileAccess.get_file_as_string("res://flora/"+kind+".skeleton.json"))
	for kind in NEW_PLANTS+VERDANT_PLANTS+VERDANT_ROCKS:
		flora[kind] = load("res://flora/"+kind+".res")
	ecology.setup(self)
	spawn_rules.setup(self)
	# World update: one leaf material for all foliage (photo leaves, see habitat_wind.gdshader); the near
	# models' foliage switches to it in dress_flora_materials(). Distant models have no leaf coordinates.
	var breeze := ShaderMaterial.new()
	breeze.resource_name="Foliage"
	breeze.shader=preload("res://habitat_wind.gdshader")
	breeze.set_shader_parameter("leaf_wear",nature.LEAF_WEAR)
	breeze.set_shader_parameter("leaf_atlas",preload("res://flora/leaf_atlas.res"))  # v9: painted leaf sprays
	breeze.set_shader_parameter("leaves_broad",preload("res://world/textures/leaves_broad.png"))
	breeze.set_shader_parameter("leaves_slim",preload("res://world/textures/leaves_slim.png"))
	breeze.set_shader_parameter("leaves_spray",preload("res://world/textures/leaves_spray.png"))
	var leaf_rects: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/textures/leaves.json"))
	for set_name in ["broad","slim"]:
		var rects: Array = []
		for r in leaf_rects[set_name]:
			rects.append(Vector4(r[0],r[1],r[2],r[3]))
		while rects.size() < 6:
			rects.append(rects[rects.size()%maxi(leaf_rects[set_name].size(),1)])
		breeze.set_shader_parameter(set_name+"_rects",rects.slice(0,6))
	leaf_material = breeze
	for base in HABITAT_TREES+SHRUBS+HERBS:
		if base in VERDANT_SHRUBS:
			continue
		for suffix in [""," - spreading"]:
			var mesh_data: ArrayMesh = flora[base+suffix]
			for surface_index in mesh_data.get_surface_count():
				if mesh_data.surface_get_material(surface_index).resource_name=="Foliage":
					mesh_data.surface_set_material(surface_index,breeze)
	for name_key in ["Blue Bud Colony","Amber Cup Cluster","Luminous Shelf Fan","Hanging Lantern Fungus","Lantern Orchid"]:
		var mesh_data: ArrayMesh=flora[name_key]
		var index:=mesh_data.get_surface_count()-1
		var material:=mesh_data.surface_get_material(index).duplicate() as StandardMaterial3D
		if material:
			material.emission_enabled=true
			material.emission={"Blue Bud Colony":Color("3f7dff"),"Amber Cup Cluster":Color("ffa23c"),"Luminous Shelf Fan":Color("9d4dff"),"Hanging Lantern Fungus":Color("ff58c8"),"Lantern Orchid":Color("ff7ad6")}[name_key]  # v9: saturated (were 8f66cf and d69e55)
			material.set_meta("night_energy",1.9)  # v9: a touch dimmer, colour kept (was 2.8)
			mesh_data.surface_set_material(index,material)
			glow_materials.append(material)
			ecology.colors[name_key]=material.emission
	for material: StandardMaterial3D in glow_materials:
		material.emission=foxfire(material.emission)
	for kind in ecology.colors:
		ecology.colors[kind]=foxfire(ecology.colors[kind])
	# v8: dress_flora_materials() (photo bark, stone and leaves) is no longer called: the owner wants the
	# matte modelled look of the earlier build back. That build ran on the Compatibility renderer, where the
	# models' vertex colours read as display colours; Forward+ takes them as linear and they came out pale
	# (the custom shaders convert their albedo the same way: "colours authored for the Compatibility renderer").
	bark_material.resource_name = "Wood"
	bark_material.shader = preload("res://world/bark.gdshader")
	paint_ground(bark_material)
	for key in flora:
		var model = flora[key]
		if not model is ArrayMesh:
			continue
		for i in model.get_surface_count():
			var mat = model.surface_get_material(i)
			if mat is StandardMaterial3D:
				mat.vertex_color_is_srgb = true
				if mat.resource_name == "Wood":
					model.surface_set_material(i, bark_material)  # v8: furrows, moss and a tint per tree (world/bark.gdshader)
	# v9 (owner: painted leaf cut-outs): broadleaf crowns read as masses of small leaves, not flat shards.
	# Leaves with their own coordinates show our drawn sprays (habitat_wind.gdshader); the baked canopy models,
	# whose leaves carry none, are cut into small leaves in world/leaf_cut.gdshader. Palms and tree ferns
	# keep their fronds; world/make_flora.gd's trees have leaf cards already.
	var cut := ShaderMaterial.new()
	cut.resource_name = "Foliage"
	cut.shader = preload("res://world/leaf_cut.gdshader")
	# The distant models (drawn beyond 14-42 m, so most of any wide view) have bigger, coarser leaves: they are
	# cut with bigger cells.
	var cut_far := cut.duplicate() as ShaderMaterial
	cut_far.set_shader_parameter("leaf_size", 0.42)
	for kind in tree_kinds():
		if not flora.has(kind) or "Palm" in kind or "Fern" in kind or kind in NEW_TREES+NEW_FILLERS:
			continue
		for far in [false, true]:
			var model: ArrayMesh = flora.get(kind+(" distant" if far else ""))
			if model == null:
				continue
			for i in model.get_surface_count():
				var mat := model.surface_get_material(i)
				if not (mat is StandardMaterial3D and mat.resource_name == "Foliage"):
					continue
				var format := model.surface_get_format(i)
				if format & Mesh.ARRAY_FORMAT_TEX_UV2 and not far:
					model.surface_set_material(i, leaf_material)
				elif far or not format & Mesh.ARRAY_FORMAT_TEX_UV:
					model.surface_set_material(i, cut_far if far else cut)
	# Cohesion pass (owner: one art direction): every remaining model surface onto the shared materials, and
	# the moss field the bark, the moss sheaths and the overgrowth follow (world/nature.gd).
	nature.setup(self)
	nature.unify_flora(NEW_TREES+NEW_FILLERS+["Arch Root"]+giants.KINDS)
	nature.build_moss_map()
	await stage("nature")
	night_basin = lake_outlet + axis*basin_sizes.back().x*1.14
	night_grove_enabled = rng.randf()<.82
	keep_alive()
	build_terrain()
	await stage("build_terrain")
	water.build()  # water map, the sea, the underwater view, ripples, glow
	rock_noise.seed = rng.randi()
	rock_noise.frequency = 2.1
	karst.setup(self)
	keep_alive()
	karst.place_karst()
	await stage("karst.place_karst")
	# (world v7: waterfalls come from the generator's rivers, see build_fresh_water)
	if story != null:
		story.plan()  # reserve the expedition sites before anything is planted
	trails.build(self)  # v8: before planting, so nothing grows on them
	terrain_material.set_shader_parameter("trail_map", trails.texture())
	await stage("trails.build")
	ecology.reserve_nursewood()
	await stage("ecology.reserve_nursewood")
	var grove: Array[Vector3] = [side*18.0 + axis*3.0, -side*25.0 + axis*18.0, swamps[0]+axis*(maxf(basin_sizes[0].x,basin_sizes[0].y)+6.0)]
	grove.append(axis*135.0-side*62.0)
	grove.append(-axis*148.0+side*57.0)
	collecting_forest = true
	for spot in grove:
		add_tree(spot,rng.randf_range(25.0,32.0))
	for offset in [Vector2(13,12),Vector2(16,14),Vector2(19,-13)]:
		if add_tree(axis*offset.x+side*offset.y,15.0,false,3):
			break
	keep_alive()
	build_rainforest(grove)
	await stage("build_rainforest")
	build_jungle(grove)
	await stage("build_jungle")
	for i in range(940):
		var spot := Vector3(rng.randf_range(-197,197),0,rng.randf_range(-197,197))
		if spot.length() > 197 or coast_depth(spot)<6 or spot.distance_to(field) < 15 or spot.distance_to(tree) < 12 or spot.distance_to(cave) < 10 or spot.distance_to(radio) < 7 or absf(spot.dot(side)) < 3 or swamp_weight(spot) > 0.5:
			continue
		var size := rng.randf()
		var height := rng.randf_range(5.7,9.0) if size < 0.44 else (rng.randf_range(11.0,17.0) if size < 0.94 else rng.randf_range(22.0,30.0))
		if reserved_lowland(spot) or on_cliff_approach(spot) or not tree_clearance(spot,9.4 if height > 20.0 else 4.8) or ground_grade(spot) > 0.68 or near_jungle_bridge(spot,9.5 if height > 14.0 else 4.5):
			continue
		if regional_cover(spot)<.35 and i%10!=0: continue
		if i%3 != 0:
			var variant := i%4
			add_tree(spot,[15.0,19.0,8.0,9.0][variant]*rng.randf_range(.82,1.14),false,3+variant)
		else:
			add_tree(spot,height,false,1 if size > 0.44 and height < 20.0 else 0)
	hideouts.choose_lookout()
	add_tree(tree,29.0,true)
	add_understory(grove)
	await stage("add_understory")
	plant_outer_island()
	await stage("plant_outer_island")
	place_arch_roots()  # world update: mossy roots arching over trails and streams
	if not ecology.instances.has("Arch Palm"):
		for station in forest_walk:
			var site:Vector3=station+side*8
			if vegetation_ground(site) and tree_clearance(site,6) and ecology.rescue_clear(site,5):
				add_jungle_tree("Arch Palm",site,8.4,4.0)
				if ecology.instances.has("Arch Palm"):break
	collecting_forest = false
	shrub_neighbors.clear()
	crown_anchors.clear()
	keep_alive()
	dress_forest_floor()
	await stage("dress_forest_floor")
	batch_forest()
	await stage("batch_forest")
	critters.setup(self)  # before the first lamp, which has moths round it
	wardrobe.setup(self)
	hideouts.build_lookout()
	await stage("build_treehouse")
	for i in range(43):
		var angle := rng.randf_range(0,TAU)
		var spot := Vector3(cos(angle),0,sin(angle))*rng.randf_range(14,81)
		if spot.distance_to(side*18.0+axis*3.0)<10.0 or reserved_lowland(spot) or on_cliff_approach(spot) or absf(spot.dot(side)) < 7 or spot.distance_to(field+side*3.0) < 18 or spot.distance_to(cave) < 9 or spot.distance_to(tree) < 10 or spot.distance_to(radio) < 7:
			continue
		if swamps.any(func(marsh: Vector3) -> bool: return marsh.distance_to(spot) < 6.0):
			continue
		if perches.any(func(p: TreePerch) -> bool: return p.trunk.distance_to(spot) < 4.6):
			continue
		var size := rng.randf_range(0.8,2.15)
		spot.y = elevation(spot)
		solid_rock(flora[OUTCROPS[i%5] if i%3==0 else STONES[i%5]],spot-Vector3.UP*.12,Vector3(size*1.4,size*.78,size))
	hideouts.build_cave()
	# The radio mast and dock pier belonged to the removed six-minute rescue; the positions stay as
	# generator anchors until the water update replaces the island layout.
	if story != null:
		story.dressing.crash_site()
	supply_spot = -axis * 3.1 + side * 1.4
	for location in [supply_spot, field-axis*8.0, hideouts.cave_pose*Vector3(1.9,0,-4.3), radio-axis*7.0]:
		var cache := Node3D.new()
		add_child(cache)
		cache.position = location
		cache.position.y=ground_surface_height(cache.position)-.03
		props.put("plank_stack",cache,Vector3.ZERO)
		props.put("plank_stack",cache,Vector3.UP*0.17,Vector3(0,7,0))
		glint(cache,0.5)
		supply_caches.append(cache)
	rng.randf_range(-6,6)  # the old battery's draw: keeps every island identical until the water update
	name_place(tree,"Lookout")
	name_place(cave,"Cave")
	for basin in range(swamps.size()):
		var marsh:=swamps[basin]
		name_place(marsh,"Marsh")
		for i in range(15):
			var angle := TAU*i/15.0
			var amount := rng.randf_range(0.85,1.06)
			cover.append(marsh + Vector3(cos(angle)*basin_sizes[basin].x*.9,0,sin(angle)*basin_sizes[basin].y*.9)*amount)
	for i in range(28):
		var spot := axis * rng.randf_range(-66,63) + side * rng.randf_range(-36,36)
		if Vector2(spot.x-cave.x,spot.z-cave.z).length() > 6 and spot.distance_to(tree) > 5 and spot.length() < 73:
			cover.append(spot)
	for i in range(cover.size()):
		cover[i].y = elevation(cover[i])
	keep_alive()
	add_leaves()
	await stage("add_leaves")
	add_grass()
	await stage("add_grass")
	dress_grove()
	karst.dress_water()
	await stage("karst.dress_water")
	# World v7 (owner, round 2): big mossy outcrops and boulder clusters out on the grasslands. Each
	# grassland cell gets a cluster (a core of 2-4 big rocks leaning together, a ring of smaller ones) and
	# a few lone boulders.
	for s in gen.seeds:
		if s[1] != gen.GRASS:
			continue
		var c: Vector2 = s[0]
		var at := Vector3(c.x, 0, c.y)+Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-30, 30))
		var clear := func(p: Vector3) -> bool:
			return coast_depth(p) > 8.0 and not karst.keep_open(p) and freshwater_distance(p) > 5.0 and Vector2(p.x, p.z).length() > 45.0 and gen.weight(p, gen.GRASS) > 0.5
		if rng.randf() < 0.8 and clear.call(at):
			for k in range(rng.randi_range(2, 4)):
				var p := at+Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(-3.5, 3.5))
				p.y = ground_surface_height(p)
				karst.add_boulder(p, rng.randf_range(2.8, 5.2), true)
			for k in range(rng.randi_range(4, 9)):
				var a := rng.randf()*TAU
				var p := at+Vector3(cos(a), 0, sin(a))*rng.randf_range(6.0, 14.0)
				p.y = ground_surface_height(p)
				if clear.call(p):
					karst.add_boulder(p, rng.randf_range(0.6, 1.9), true)
		for k in range(rng.randi_range(3, 6)):
			var a := rng.randf()*TAU
			var p := Vector3(c.x, 0, c.y)+Vector3(cos(a), 0, sin(a))*70.0*sqrt(rng.randf())
			p.y = ground_surface_height(p)
			if clear.call(p):
				karst.add_boulder(p, rng.randf_range(0.9, 2.4), true)
	karst.scatter_stones()
	karst.skin_steep()
	await stage("karst.skin_steep")
	karst.flush_cobbles()
	karst.flush_boulders()
	paint_ground_shade()
	paint_fresh_levels()
	terrain_material.set_shader_parameter("glow_map", night_glow.paint_ground())  # v9: glow pools under the glowing plants
	terrain_material.set_shader_parameter("brook_map", forest_features.texture())  # v9: wet beds of the small streams and puddles
	night_glow.build_spores()
	floor_cover.build(self)
	add_child(floor_cover)
	await stage("floor_cover")
	clutter.build(self)
	await stage("clutter.build")
	await stage("karst.flush_cobbles")
	refit_blocked_forks()
	await stage("refit_blocked_forks")
	build_motes()
	reef.setup(self,water)
	reef.build()
	await stage("reef.build")
	floaters.setup(self,water)
	add_child(floaters)
	floaters.build()
	critters.build()
	await stage("critters.build")
	await stage("floaters.build")
	build_creature()
	await stage("build_creature")
	if story != null:
		story.build()
		wildlife.setup(self)
		wildlife.build()
	flush_tree_casters()
	build_far_forest()
	await stage("build_far_forest")
	grass_layer.setup(self)
	add_child(grass_layer)
	# v8: v7's grass carpet and forest herbs (world/grass.gd) are not built: the owner wants the earlier build's
	# sparse tufts back (add_grass). grass_layer stays as an empty node, so the presets' set_reach is a no-op.
	out_of_reach.gather(self)
	await stage("grass_layer.build")

var leaf_material: ShaderMaterial  # world update: the shared photo-leaf foliage material (habitat_wind.gdshader)

# World update: the baked flora's standard materials get the CC0 photo bark (projected from all three
# sides, brightened to an average of about 1 so the model's own colours still lead) and leaves that glow
# yellow-green when the sun shines through them.
func dress_flora_materials() -> void:
	var bark: Image = (load("res://world/textures/bark_brown_02_diff.jpg") as Texture2D).get_image()
	bark.decompress()
	bark.resize(1024, 1024)
	bark.adjust_bcs(3.4, 1.15, 0.35)
	bark.generate_mipmaps()
	var bark_tex := ImageTexture.create_from_image(bark)
	var bark_normal: Texture2D = load("res://world/textures/bark_brown_02_nor_gl.jpg")
	var stone: Image = (load("res://world/textures/mossy_rock_diff.jpg") as Texture2D).get_image()
	stone.decompress()
	stone.resize(1024, 1024)
	stone.adjust_bcs(2.6, 1.1, 0.55)
	stone.generate_mipmaps()
	var stone_tex := ImageTexture.create_from_image(stone)
	var stone_normal: Texture2D = load("res://world/textures/mossy_rock_nor_gl.jpg")
	var done := {}
	for key in flora:
		var model = flora[key]
		if not model is ArrayMesh:
			continue
		for i in model.get_surface_count():
			var mat = model.surface_get_material(i)
			# Foliage with baked leaf coordinates (world/bake_leaves.gd) shows photo leaves.
			if mat is StandardMaterial3D and mat.resource_name == "Foliage" and model.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV2:
				model.surface_set_material(i, leaf_material)
				continue
			if not mat is StandardMaterial3D or done.has(mat):
				continue
			done[mat] = true
			if mat.resource_name in ["Stone", "Rock"]:
				mat.albedo_texture = stone_tex
				mat.normal_enabled = true
				mat.normal_texture = stone_normal
				mat.normal_scale = 1.0
				mat.uv1_triplanar = true
				mat.uv1_world_triplanar = true
				mat.uv1_scale = Vector3(0.4, 0.4, 0.4)
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			elif mat.resource_name in ["Wood", "Cutwood"]:
				mat.albedo_texture = bark_tex
				mat.normal_enabled = true
				mat.normal_texture = bark_normal
				mat.normal_scale = 0.9
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3(0.7, 0.35, 0.7)
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			elif mat.resource_name in ["Foliage", "Blades", "Petals"]:
				mat.backlight_enabled = true
				mat.backlight = Color(0.42, 0.5, 0.22)

# World v7: forest cover comes from the generator's regions: the forest & jungle region, the highlands'
# cloud forest (thinner), wet woodland round the wetlands; grassland and beaches stay open.
func forest_field(p: Vector3) -> float:
	return regional_cover(p)-0.5

# Open grassland: 1 deep in a grassland region, 0 outside it.
func plain_weight(p: Vector3) -> float:
	return smoothstep(0.45, 0.85, gen.weight(p, gen.GRASS))

func regional_cover(p: Vector3) -> float:
	var forest: float = gen.weight(p, gen.FOREST)
	# Round 4: jungle valleys close their canopy along the rivers; grassland keeps open woodland only at its edges.
	var valley: float = forest*(1.0-smoothstep(8.0, 70.0, gen.fresh_distance_at(p)))*0.35
	var cover: float = forest+valley+0.55*gen.weight(p, gen.HIGH)+0.35*gen.weight(p, gen.WET)
	return smoothstep(0.3, 0.7, cover)

func map_forest() -> void:
	var cells := {}
	var values := PackedFloat32Array()
	for x in range(-140,141):  # world v7: the whole 2 km island
		for z in range(-140,141):
			var p:=axis*(x*8.0)+side*(z*8.0)
			if coast_depth(p)<0: continue
			var score:=forest_field(p)
			values.append(score)
			cells[Vector2i(x,z)]=score
	forest_cut=0.0  # world v7: forest is where the generator's regions put it (regional_cover > 0.5)
	var dry := {}
	for key: Vector2i in cells:
		if cells[key]<forest_cut: continue
		forest_share+=1
		var p:=axis*(key.x*8.0)+side*(key.y*8.0)
		if coast_depth(p)>12 and freshwater_distance(p)>3.5 and ground_grade(p)<.66 and not reserved_lowland(p):
			dry[key]=true
	forest_share/=maxi(values.size(),1)
	var largest: Array[Vector2i]=[]
	while not dry.is_empty():
		var queue: Array[Vector2i]=[dry.keys()[0]]
		dry.erase(queue[0])
		var head:=0
		while head<queue.size():
			var k:=queue[head]
			head+=1
			for dir in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.UP]:
				var n: Vector2i=k+dir
				if dry.erase(n): queue.append(n)
		if queue.size()>largest.size(): largest=queue
	forest_area=largest.size()*64
	if largest.is_empty(): return
	var allowed := {}
	var start:=largest[0]
	for k in largest:
		allowed[k]=true
		if k.x<start.x: start=k
	var route: Array[Vector2i]=[start]
	var parent:={start:start}
	var head:=0
	while head<route.size():
		var k:=route[head]
		head+=1
		for dir in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
			var n: Vector2i=k+dir
			if allowed.has(n) and not parent.has(n):
				parent[n]=k
				route.append(n)
	var k:=route.back() as Vector2i
	var path: Array[Vector2i]=[]
	var occupied := {}
	while true:
		path.append(k)
		occupied[k]=true
		if k==start: break
		k=parent[k]
	# Follow broad bends through unused dry cells on shorter islands. Every
	# detour reconnects to the next cell without revisiting the same ground.
	for depth in [6,4,3,2,1]:
		var i:=0
		while i<path.size()-1 and path.size()<112:
			var step:=path[i+1]-path[i]
			var lateral:=Vector2i(-step.y,step.x)
			for sign_v in [-1,1]:
				var bend: Array[Vector2i]=[]
				var valid:=true
				for j in range(1,depth+1): bend.append(path[i]+lateral*int(sign_v)*j)
				for j in range(depth,0,-1): bend.append(path[i+1]+lateral*int(sign_v)*j)
				for p in bend:
					if not allowed.has(p) or occupied.has(p):
						valid=false
						break
				if valid:
					for j in bend.size():
						path.insert(i+1+j,bend[j])
						occupied[bend[j]]=true
					i+=bend.size()
					break
			i+=2
	for i in path.size():
		var pos:=axis*(path[i].x*8.0)+side*(path[i].y*8.0)
		forest_walk.append(pos)
		if i+1==path.size(): break
		var next:=path[i+1]
		for j in 5:
			var q:=pos.lerp(axis*(next.x*8.0)+side*(next.y*8.0),j*.25)
			var key:=Vector2i(roundi(q.x/3),roundi(q.z/3))
			for dx in range(-2,3):
				for dz in range(-2,3):
					if dx*dx+dz*dz<=5: trail_cells[key+Vector2i(dx,dz)]=true

func on_forest_walk(p: Vector3) -> bool:
	return trail_cells.has(Vector2i(roundi(p.x/3),roundi(p.z/3)))


func variant(base: String) -> String:
	return base if rng.randf()<.54 else base+" - spreading"

func glowing_hollow(p: Vector3) -> bool:
	return night_grove_enabled and Vector2(p.x-night_basin.x,p.z-night_basin.z).length()<36.0

# 0 shaded interior, 1 regrowth, 2 wet bank, 3 rocky slope.
# Distance to the nearest fresh water (m); below zero inside it. World v7: from the generator's water cells.
func freshwater_distance(p: Vector3) -> float:
	if gen.water_kind_at(p) != gen.NONE:
		return -1.0
	return gen.fresh_distance_at(p)

func habitat_at(p: Vector3) -> int:
	var key := Vector2i(floori(p.x/128),floori(p.z/128))
	if not habitat_tiles.has(key): return 1
	var tile: PackedByteArray = habitat_tiles[key]
	return tile[floori(fposmod(p.z,128)/4)*33+floori(fposmod(p.x,128)/4)]

# Verdant pass (owner, 4 Dec 2026): each community is led by the Verdant bushes, broad leaves and grass tufts;
# one older plant stays per community for continuity, and the ferns give way to grass.
const HABITAT_PALETTES := [
	["Laurel Bush","Velvet Calathea","Paddle Ginger","Meadow Tuft","Rain Parasol","Taro Heart"],
	["Dome Shrub","Meadow Tuft","Croton Bush","Tall Tuft","Spoon Rosette","Meadow Hairgrass"],
	["Bank Shrub","Taro Heart","Lush Grass Patch","Broad Banana","Velvet Calathea","Silver Bank Grass"],
	["Dome Shrub","Blossom Bush","Lush Grass Patch","Meadow Tuft","Leaf Mound","Stone Heather"]
]
# The 30% "anything goes" draw: the Verdant floor twice over, then the older ground plants with only a few
# of their ferns (one entry each, so they stay rare).
var FLOOR_POOL: Array = VERDANT_FLOOR+VERDANT_FLOOR+["Stone Heather","Gap Candlewood","Folded Lance","Shield Runner",
	"Rain Parasol","Elephant Ear","Amethyst Rosette","Understory Fan Palm","Copper Bromeliad","River Elephant Ear",
	"Split Leaf","Giant Elephant Ear","Moss Mound","Creeping Carpet","Mossy Stump","Tiger Leaf","Cup Bromeliad",
	"Bracket Mushrooms","Pitcher Plant","Nest Fern","Tall Sword Fern"]
func habitat_plant(p: Vector3, habitat: int, sample: int) -> String:
	var palette: Array = HABITAT_PALETTES[habitat]
	var patch := terrain_noise.get_noise_2d(p.x*1.25-41,p.z*1.25+52)
	var dominant := clampi(floori((patch+.55)*5.0),0,4)
	var index := dominant if rng.randf()<.48 else (sample+rng.randi_range(1,5))%6
	var base: String = palette[index]
	if rng.randf()<.3:
		base = FLOOR_POOL[rng.randi()%FLOOR_POOL.size()]  # every ground model turns up everywhere
	return variant(base) if base in SHRUBS or base in HERBS else base

# ---- Karst jungle planting (v3) ----
# Names from MODEL-LIST.md, each drawn by an existing model until its own GLB is baked into flora/.
const MODEL_SLOTS := {
	"Orange Fan Plant A": "Copper Bromeliad", "Orange Fan Plant B": "Copper Bromeliad",
	"Heliconia Clump": "Rose Plume Grass", "Purple Fern Fan": "Violet Shieldleaf",
	"Red-Heart Fan Palm": "Understory Fan Palm", "Split-Leaf Monstera": "River Elephant Ear",
	"Broad Paddle Plant": "Elephant Ear", "Pink Bract Plant": "Rose Plume Grass",
	"Lime Fern Carpet": "Sword Fern", "Broad-Leaf Carpet": "Elephant Ear", "Moss Mound": "Forest Carpet",
	"Jungle Tall Grass": "Silver Bank Grass", "Lily Pad Cluster": "Floating Leaf Raft",
	"Waterside Reeds": "Marsh Rush", "Tree Fern A": "Tower Fern",
	"Glow Tendril Plant": "Blue Bud Colony", "Glow Fan Bromeliad": "Amethyst Rosette",
	"Giant Glow Mushroom A": "Hanging Lantern Fungus", "Glow Moss Patch": "Amber Cup Cluster",
	"Magenta Glow Fern": "Lantern Orchid",
}
# Shelfwood, Veil Banyan, Umbrella Fig, Tiered Copperwood, Leaning River Myrtle and all 12 habitat trees.
const MIXED_TREES := [0,1,3,4,5,11,12,13,14,15,16,17,18,19,20,21,22]
# World update: new trees and plants (world/make_flora.gd), our own designs. They follow the habitat trees in
# the species list (tree_kinds()). The first six are climbable; the rest are scenery with solid trunks.
const NEW_TREES := ["Moss Titan","Cloud Crown A","Cloud Crown B","Terrace Tree","Bonsai Cedar","Shelf Giant",
	"Sky Palm","Fan Palm","Spinefrond","Stilt Mangrove","Strangler Fig",
	"Canopy Monarch","Parasol Tree","Cloud Puff Tree","Tiered Glade Tree","Twin Fig","Blossom Tree","Fan Crown Palm"]
const NEW_FILLERS := ["Tall Tree Fern","Rough Tree Fern","Golden Bamboo","Black Bamboo","Broadleaf Tree Fern","Young Monarch"]
const NEW_PLANTS := ["Split Leaf","Giant Elephant Ear","Nest Fern","Lace Fern","Tall Sword Fern","Tiger Leaf",
	"Pink Plume Grass","Violet Spike","Cup Bromeliad","Lobster Claw","Moss Mound","Creeping Carpet",
	"Mossy Stump","Bracket Mushrooms","Pitcher Plant","Reed Clump","Water Fern","Shallows Anemone",
	"Bank Shrub","Star Lily"]
const NEW_FLOOR := ["Split Leaf","Giant Elephant Ear","Nest Fern","Lace Fern","Tall Sword Fern","Moss Mound",
	"Creeping Carpet","Mossy Stump","Bracket Mushrooms","Pitcher Plant","Tiger Leaf","Cup Bromeliad"]
const NEW_COLOUR := ["Tiger Leaf","Pink Plume Grass","Violet Spike","Cup Bromeliad","Lobster Claw"]
const NEW_BANK := ["Reed Clump","Water Fern","Bank Shrub","Star Lily","Nest Fern"]

# World update: giant mossy roots arching over the forest walk and over forest streams, like natural
# doorways (up to 12 in all). Legs on each side, 6 m clear underneath.
func place_arch_roots() -> void:
	var spans: Array = []
	for i in range(6, forest_walk.size()-2, 9):
		var a := forest_walk[i]
		# Across the walk as it passes through: aimed by the way out alone, an arch where the walk bends stood a leg on
		# the way in (seed 1057, the first arch). On a straight walk this is the same line as before.
		var through := forest_walk[i+1]-forest_walk[i-1]
		spans.append([a, Vector3(through.x, 0, through.z)])
	for c: Vector3 in river_points([0.35, 0.7], 3):  # world v7: over the biggest rivers
		var flow: Vector3 = gen.flow_at(c)
		if flow.length() > 0.01:
			spans.append([Vector3(c.x, 0, c.z), flow.normalized()])
	var placed := 0
	for span in spans:
		if placed >= 12:
			break
		var at: Vector3 = span[0]
		var along: Vector3 = (span[1] as Vector3).normalized()
		if along.length_squared() < 0.5 or regional_cover(at) < 0.45 or karst.in_rock(at, 9.0) or coast_depth(at) < 20.0:
			continue
		var across := along.cross(Vector3.UP).normalized()
		var size := rng.randf_range(0.85, 1.15)
		var legs := [at+across*7.0*size, at-across*7.0*size]
		var feet: Array[float] = []
		var clear := true
		for leg: Vector3 in legs:
			if not tree_clearance(leg, 2.5) or karst.in_rock(leg, 2.0) or water.too_deep(leg):
				clear = false
			feet.append(ground_surface_height(leg))
		if not clear or absf(feet[0]-feet[1]) > 2.0:
			continue
		var pose := Transform3D(Basis(across, Vector3.UP, across.cross(Vector3.UP)).scaled(Vector3.ONE*size), Vector3(at.x, minf(feet[0], feet[1]), at.z))
		place_flora("Arch Root", pose, 200.0)
		if not trunk_shapes.has("Arch Root"):
			var woody := ArrayMesh.new()
			woody.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flora["Arch Root"].surface_get_arrays(0))
			trunk_shapes["Arch Root"] = woody.create_trimesh_shape()
		var body := StaticBody3D.new()
		var hit := CollisionShape3D.new()
		hit.shape = trunk_shapes["Arch Root"]
		body.add_child(hit)
		body.transform = pose
		add_child(body)
		for leg: Vector3 in legs:
			tree_sites.append(Vector3(leg.x, 2.5, leg.z))
		placed += 1

# The new trees collide as smooth closed tubes along their skeleton (trunk and main branches), not their
# exact wood: buttress fins, stilt roots and a strangler's netted strands made gaps a player could wedge
# into. Branches still carry you when you climb (the footing strips sit on top of them).
func skeleton_collision(kind: String) -> ConcavePolygonShape3D:
	var skel: Dictionary = skeletons[kind]
	var tubes: Array = [[skel.trunk, skel.trunkRadii]]
	for limb in skel.branches:
		tubes.append([limb.points, limb.radii])
	var faces := PackedVector3Array()
	for t in tubes:
		var pts: Array = t[0]
		var radii: Array = t[1]
		var rings: Array = []
		for j in range(pts.size()):
			var p := sk_point(pts[j])
			var ahead := sk_point(pts[mini(j+1, pts.size()-1)])-sk_point(pts[maxi(j-1, 0)])
			var dir := ahead.normalized() if ahead.length() > 0.001 else Vector3.UP
			var u := dir.cross(Vector3(0.3, 0.1, 0.95)).normalized()
			var w := dir.cross(u)
			var ring := PackedVector3Array()
			for k in range(8):
				var a := TAU*k/8.0
				ring.append(p+(u*cos(a)+w*sin(a))*float(radii[j]))
			rings.append(ring)
		for j in range(rings.size()-1):
			for k in range(8):
				var a: Vector3 = rings[j][k]
				var b: Vector3 = rings[j][(k+1)%8]
				var c: Vector3 = rings[j+1][(k+1)%8]
				var d: Vector3 = rings[j+1][k]
				faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	# v9: the tubes are open shells of one-sided faces; their winding depends on how each ring turns, so
	# some walls faced inwards and a player could walk through them into the trunk and be trapped inside
	# (test-stuck: every case stood at a Moss Titan's or Cloud Crown's own origin). Both sides collide now.
	shape.backface_collision = true
	return shape

func tree_kinds() -> Array:
	return ["Shelfwood","Veil Banyan","Crown Fern"]+CANOPY+COAST_TREES+habitat_trees+NEW_TREES+NEW_FILLERS

# By habitat, mixed (owner's choice): giants and fungus trees in the deep forest, mangroves and figs by the
# water, terrace and bonsai trees up on the mesas and highlands, palms and the lighter crowns at the edges.
func new_tree_for(p: Vector3, cover_weight: float) -> String:
	var water_near := freshwater_distance(p)
	var choices: Array
	# Verdant pass: the Verdant trees lead every community (about two picks in three).
	if water_near < 6.0 or gen.weight(p, gen.WET) > 0.5:
		choices = ["Stilt Mangrove","Strangler Fig","Twin Fig","Twin Fig","Fan Crown Palm","Parasol Tree","Sky Palm"]
	elif water_near < 14.0:
		choices = ["Strangler Fig","Moss Titan","Twin Fig","Fan Crown Palm","Cloud Puff Tree","Parasol Tree","Canopy Monarch"]
	elif elevation(p) > 20.0:
		choices = ["Terrace Tree","Bonsai Cedar","Tiered Glade Tree","Tiered Glade Tree","Parasol Tree","Blossom Tree"]
	elif cover_weight < 0.7:
		choices = ["Fan Palm","Cloud Crown A","Parasol Tree","Cloud Puff Tree","Blossom Tree","Fan Crown Palm","Tiered Glade Tree","Spinefrond"]
	else:
		choices = ["Moss Titan","Shelf Giant","Cloud Crown B","Canopy Monarch","Canopy Monarch","Cloud Puff Tree","Twin Fig","Tiered Glade Tree"]
	return choices[rng.randi()%choices.size()]
# Needle Cushion is left out: its hundreds of fine needles shimmer into specks of light at night.
const ALL_GROUND := ["Stone Heather","Gap Candlewood","Nursewood Shoots","Windbreak Scrub",
	"Folded Lance","Shield Runner","Rain Parasol","Pleated Ground Fan","Jointed Brookwort",
	"Forest Carpet","Sword Fern","Violet Shieldleaf","Lime Strapleaf","Tower Fern","Tide Fern","Elephant Ear","Amethyst Rosette","Understory Fan Palm","Copper Bromeliad","River Elephant Ear","Bank Maidenhair"]
const ACCENTS := ["Orange Fan Plant A","Orange Fan Plant B","Heliconia Clump","Purple Fern Fan","Red-Heart Fan Palm","Pink Bract Plant","Split-Leaf Monstera"]

func slot(name: String) -> String:
	return name if flora.has(name) else MODEL_SLOTS.get(name,name)


func bed_spot(center: Vector3, reach: float) -> Vector3:
	var q := center+Vector3(rng.randf_range(-reach,reach),0,rng.randf_range(-reach,reach))
	q.y = ground_surface_height(q)-.03
	return q

func open_ground(q: Vector3) -> bool:
	return not on_forest_walk(q) and coast_depth(q)>4 and not reserved_lowland(q) and swamp_weight(q)<.3 and freshwater_distance(q)>1.5 and not near_jungle_bridge(q,4) and q.y>-.2

# Planted banks, colour beds, night-glowing groups, and ferns crowding each rock's foot.
func plant_karst_jungle(plants: Dictionary) -> void:
	var bank_mix: Array = ["Split-Leaf Monstera","Jointed Brookwort","Jungle Tall Grass","Broad-Leaf Carpet","Waterside Reeds","Taro Heart","Broad Banana","Lush Grass Patch","Taro Heart","Bird of Paradise","Lush Grass Patch"]+NEW_BANK  # Verdant pass: fewer ferns
	# Stream and outlet banks, just above the water, left open at fords and crossings.
	var stations: Array = []
	# World v7: every river in the generator's network gets its banks (a station about every 6 m).
	for r in gen.rivers:
		var pts: PackedVector3Array = r.points
		for k in range(2, pts.size()-2, 5):
			var along := Vector3(pts[k+1].x-pts[k-1].x, 0, pts[k+1].z-pts[k-1].z).normalized()
			stations.append([Vector3(pts[k].x, 0, pts[k].z), along.cross(Vector3.UP), pts[k].y])
	for i in range(2):
		var sign_v := 1.0 if i==0 else -1.0
		var d := river_origin(sign_v)+5.0
		while d < river_mouth[i]-5.0:
			var v := sign_v*d
			stations.append([axis*river_center(v)+side*v,axis,river_level(v)])
			d += 4.0
	var down := 5.0
	while down < outlet_length-5.0:
		stations.append([outlet_point(down),outlet_side,lerpf(-.23,-1.22,down/outlet_length)])
		down += 4.0
	ecology.banks(plants,stations)
	for s in stations:
		var centre: Vector3 = s[0]
		var across: Vector3 = s[1]
		if karst.keep_open(centre): continue
		for bank in [-1.0,1.0]:
			var edge: Vector3 = centre+across*bank*6.0
			for k in range(10):
				if ground_surface_height(edge)>float(s[2])+.08: break
				edge += across*bank*.8
			for j in range(4):
				var q: Vector3 = edge+across*bank*rng.randf_range(0.0,3.5)+Vector3(rng.randf_range(-2,2),0,rng.randf_range(-2,2))
				q.y = ground_surface_height(q)-.03
				if q.y<float(s[2])-.1 or coast_depth(q)<4 or on_forest_walk(q): continue
				var kind := slot(bank_mix[rng.randi()%bank_mix.size()])
				if kind in SHRUBS: kind = variant(kind)
				add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.75,1.25)),q))
	# Lake and marsh shores.
	for i in range(swamps.size()):
		var n := int(clampf((basin_sizes[i].x+basin_sizes[i].y)*1.2,20,110))
		for k in range(n):
			var a := TAU*k/n+rng.randf_range(-.04,.04)
			var reach := shore_scale(i,a)*rng.randf_range(1.02,1.3)
			var q := swamps[i]+Vector3(cos(a)*basin_sizes[i].x,0,sin(a)*basin_sizes[i].y)*reach
			q.y = ground_surface_height(q)-.03
			if karst.keep_open(q) or coast_depth(q)<4: continue
			var kind := slot(bank_mix[rng.randi()%bank_mix.size()])
			if kind in SHRUBS: kind = variant(kind)
			add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.75,1.3)),q))
		for k in range(int(basin_sizes[i].x*basin_sizes[i].y/40.0)):
			var a := rng.randf()*TAU
			var q := swamps[i]+Vector3(cos(a)*basin_sizes[i].x,0,sin(a)*basin_sizes[i].y)*sqrt(rng.randf())*.85
			q.y = lake_surface(swamps[i])+0.01
			add_jungle_plant(plants,slot("Lily Pad Cluster"),Transform3D(Basis(Vector3.UP,rng.randf()*TAU),q))
		# World update: colour massed along the shore, as in the reference marshes. A few long bands of
		# rose-purple plume grass or purple ferns at the waterline, and orange fan plants standing in the
		# shallows in small groups.
		var water_y := lake_surface(swamps[i])+0.01
		for band in range(rng.randi_range(2,4)):
			var a0 := rng.randf()*TAU
			var span := rng.randf_range(0.35,0.9)
			var band_kind := "Rose Plume Grass" if rng.randf()<.65 else slot("Purple Fern Fan")
			for k in range(int(span*(basin_sizes[i].x+basin_sizes[i].y)*1.6)):
				var a := a0+span*k/(span*(basin_sizes[i].x+basin_sizes[i].y)*1.6)+rng.randf_range(-.02,.02)
				var q := swamps[i]+Vector3(cos(a)*basin_sizes[i].x,0,sin(a)*basin_sizes[i].y)*shore_scale(i,a)*rng.randf_range(.9,1.12)
				q.y = ground_surface_height(q)-.04
				if karst.keep_open(q) or coast_depth(q)<4 or q.y<water_y-.35: continue
				add_jungle_plant(plants,band_kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.85,1.35)),q))
		for group in range(rng.randi_range(1,3)):
			var a := rng.randf()*TAU
			var centre := swamps[i]+Vector3(cos(a)*basin_sizes[i].x,0,sin(a)*basin_sizes[i].y)*shore_scale(i,a)*.82
			var fan: String = ["Shallows Anemone","Shallows Anemone",slot("Orange Fan Plant A"),slot("Orange Fan Plant B")][rng.randi()%4]
			for k in range(rng.randi_range(3,5)):
				var q := centre+Vector3(rng.randf_range(-3,3),0,rng.randf_range(-3,3))
				q.y = ground_surface_height(q)-.05
				if karst.keep_open(q) or q.y<water_y-.9: continue
				add_jungle_plant(plants,fan,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(1.0,1.5)),q))
	# Colour beds and glowing groups, all inside the forest (the thin-cane bamboo groves were removed, owner 4 Dec 2026).
	var beds := 0
	for attempt in range(1400):
		var c := axis*rng.randf_range(-1100,1100)+side*rng.randf_range(-1100,1100)
		var forest := regional_cover(c)
		if forest<.45 and not jungles.any(func(j: Vector4) -> bool: return Vector2(j.x-c.x,j.z-c.z).length()<j.w): continue
		if not open_ground(Vector3(c.x,ground_surface_height(c),c.z)) or karst.in_rock(c,3.0) or c.length()<40: continue
		if beds<96 and attempt%3!=0:
			beds += 1
			var accents: Array = ACCENTS+NEW_COLOUR+["Sunset Heliconia","Bird of Paradise","Croton Bush","Blossom Bush","Sunset Heliconia"]
			var kind := slot(accents[rng.randi()%accents.size()])
			var reach := rng.randf_range(3.0,7.0)  # world update: drifts of one species, not sprinkles
			for j in range(rng.randi_range(6,16)):
				var q := bed_spot(c,reach)
				if open_ground(q):
					add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.8,1.3)),q))
	# World v7 (owner, round 4): strong Pandora glow across all forest and jungle at night, from broad
	# glowing surfaces only (giant mushroom caps, glow bromeliads, magenta fern fronds), never the old
	# stand-ins with tiny glowing buds. Groups of a few caps ringed by low glowing plants, about every 60 m.
	var glow_groups := 0
	if flora.has("Giant Glow Mushroom A") and flora.has("Glow Fan Bromeliad"):
		for attempt in range(9000):
			if glow_groups >= 340:
				break
			var c := Vector3(rng.randf_range(-1100, 1100), 0, rng.randf_range(-1100, 1100))
			var cover: float = gen.weight(c, gen.FOREST)+gen.weight(c, gen.WET)*0.6+gen.weight(c, gen.HIGH)*0.4
			if cover < 0.55 or gen.coast_at(c) < 15.0 or c.length() < 50.0:
				continue
			c.y = ground_surface_height(c)
			if not open_ground(c):
				continue
			glow_groups += 1
			for j in range(rng.randi_range(1, 3)):
				var q := bed_spot(c, 2.5)
				if open_ground(q):
					add_jungle_plant(plants, ["Giant Glow Mushroom A", "Giant Glow Mushroom B"][j%2], Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.7, 1.3)), q))
			for j in range(rng.randi_range(4, 9)):
				var q := bed_spot(c, 5.0)
				if open_ground(q):
					add_jungle_plant(plants, ["Glow Fan Bromeliad", "Magenta Glow Fern"][j%2], Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.8, 1.2)), q))
	print("glow groups ", glow_groups)
	# World v7 (owner, round 4): Isle plains. Each grassland cell gets one to three lone big trees, drifts
	# of flowers (one species per drift) and patches of knee-high hairgrass.
	var lone_kinds: Array = ["Moss Titan", "Strangler Fig", "Cloud Crown A", "Shelf Giant"].filter(func(k: String) -> bool: return tree_kinds().has(k))
	for s in gen.seeds:
		if s[1] != gen.GRASS:
			continue
		var c := Vector3(s[0].x, 0, s[0].y)
		for k in range(rng.randi_range(1, 3)):
			var p := c+Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-60, 60))
			# v9 (owner: more open grassland): one lone tree on about half the plains, at most two drifts.
			if k == 0 and fposmod(c.x*0.37+c.z*0.71, 1.0) < 0.55 and not lone_kinds.is_empty() and gen.weight(p, gen.GRASS) > 0.6 and freshwater_distance(p) > 8.0 and tree_clearance(p, 14.0) and p.length() > 50.0:
				add_tree(p, rng.randf_range(17.0, 25.0), false, tree_kinds().find(lone_kinds[rng.randi()%lone_kinds.size()]))
		for k in range(rng.randi_range(3, 6)):
			var at := c+Vector3(rng.randf_range(-70, 70), 0, rng.randf_range(-70, 70))
			if gen.weight(at, gen.GRASS) < 0.6:
				continue
			var kind: String = ["Star Lily", "Pink Bract Plant", "Star Lily", "Meadow Hairgrass"][k%4]
			if k >= 2:
				continue
			if not flora.has(kind):
				continue
			var reach := rng.randf_range(4.0, 9.0)
			for j in range(rng.randi_range(6, 14)):
				var q := bed_spot(at, reach)
				if open_ground(q) and gen.weight(q, gen.GRASS) > 0.5:
					add_jungle_plant(plants, kind, Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.8, 1.25)), q))
	# Ferns and broad leaves crowding the foot of every tower, dome and outcrop.
	for s in karst.rock_sites:
		var n := int(s.y*5.0)
		for k in range(n):
			var a := rng.randf()*TAU
			var q := Vector3(s.x,0,s.z)+Vector3(cos(a),0,sin(a))*(s.y+rng.randf_range(0.2,3.0))
			q.y = ground_surface_height(q)-.03
			if not open_ground(q) or karst.in_rock(q): continue
			var kind := slot(["Tide Fern","Lime Fern Carpet","Broad-Leaf Carpet","Split-Leaf Monstera","Moss Mound"][k%5])
			add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.8,1.3)),q))

# World v7 (owner, round 3): mangroves along the wetland coasts and round the marsh pools, in stands.
func plant_mangroves() -> void:
	var species: int = tree_kinds().find("Stilt Mangrove")
	if species < 0:
		return
	var planted := 0
	for attempt in range(5000):
		if planted >= 260:
			break
		var p := Vector3(rng.randf_range(-1100, 1100), 0, rng.randf_range(-1100, 1100))
		var c: float = gen.coast_at(p)
		var wet: float = gen.weight(p, gen.WET)
		var shore := c > 2.0 and c < 30.0 and wet+gen.weight(p, gen.BEACH)*0.3 > 0.4
		var marsh := wet > 0.5 and freshwater_distance(p) < 6.0
		if not (shore or marsh) or Vector2(p.x, p.z).length() < 60.0:
			continue
		for k in range(rng.randi_range(2, 5)):  # a stand
			var q := p+Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-9, 9))
			# v9 (owner: mangroves rooted in the water): in the swamp a stand wades in the shallow water or
			# stands right at its edge, never out on dry grass. (The test comes after the draws.)
			var tall := rng.randf_range(8.0, 13.0)
			if marsh and not shore and gen.water_kind_at(q) != gen.MARSH and freshwater_distance(q) > 2.0:
				continue
			if gen.coast_at(q) > 1.5 and tree_clearance(q, 3.5) and add_tree(q, tall, false, species):
				planted += 1
	print("mangroves ", planted)

func grow_continuous_forest(plants: Dictionary) -> void:
	var local_species := {}
	var stones := RandomNumberGenerator.new()
	stones.seed = int(world_seed) ^ 0x5645524420
	for u in range(-1100,1100,13):  # world update: the whole island (was from 104 m, past the old rescue area)
		for v in range(-1100,1100,13):
			var p := axis*(u+rng.randf_range(-6,6))+side*(v+rng.randf_range(-6,6))
			if u < 104 and (p.length() < 45.0 or water.in_lagoon(p)): continue
			var cover_weight := regional_cover(p)
			if rng.randf()>minf(1,cover_weight*1.8) or coast_depth(p)<13 or near_jungle_bridge(p,10): continue
			var down := (p-lake_outlet).dot(outlet_direction)
			if down>0 and down<outlet_length and absf((p-outlet_point(down)).dot(outlet_side))<9: continue
			if reserved_lowland(p) or swamp_weight(p)>.16 or ground_grade(p)>.67: continue
			var habitat := habitat_at(p)
			var trail := 0.0 if on_forest_walk(p) else 10.0
			var families: Array = [[0,1,4],[2,3,4],[1,3,5],[0,2,5]][habitat]
			var family: int = families[rng.randi()%3]
			var species := 11+family*2+rng.randi_range(0,1)
			if rng.randf()<.55:
				# Mix every climbable tree model through the forest, not just the habitat's few families.
				species = MIXED_TREES[rng.randi()%MIXED_TREES.size()]
			var cell:=Vector2i(floori(p.x/44),floori(p.z/44))
			var used:Array=local_species.get(cell,[])
			if species in used:
				var offset:=rng.randi_range(0,MIXED_TREES.size()-1)
				for n in MIXED_TREES.size():
					var alt:int=MIXED_TREES[(offset+n)%MIXED_TREES.size()]
					if alt not in used:
						species=alt
						break
			# World update: half the trees are the new species, chosen by habitat ("replace, don't add"); the Verdant pass makes it 70%.
			if rng.randf() < 0.7:
				species = tree_kinds().find(new_tree_for(p,cover_weight))
			var kind_name: String = tree_kinds()[species]
			var height: float = skeletons[kind_name].height*rng.randf_range(.8,1.25)
			var perch_count := perches.size()
			if trail>3.8 and tree_clearance(p,6) and add_tree(p,height,false,species):
				used.append(species)
				if used.size()>5:used.pop_front()
				local_species[cell]=used
			if perches.size() > perch_count:  # a climbable tree: vines, tassels and moss hang from its branches
				var site: TreePerch = perches.back()
				var twig: Dictionary = skeletons[site.kind].branches[2]
				var mount := site.pose*sk_point(twig.points[1])
				var crown_cell:=Vector2i(floori(mount.x/18),floori(mount.z/18))
				for dir in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.UP]:
					if not crown_anchors.has(crown_cell+dir): continue
					var other: Vector3=crown_anchors[crown_cell+dir]
					var span:=other-mount
					if span.length()<5 or span.length()>16 or absf(span.y)>4: continue
					add_jungle_plant(plants,"Curtain Vine",Transform3D(Basis(span/6.0,Vector3.UP,span.cross(Vector3.UP).normalized()),mount))
					break
				crown_anchors[crown_cell]=mount
				add_jungle_plant(plants,variant("Forked Tassel"),Transform3D(site.pose.basis,mount))
				# Speed-pass fix (night glow): glowing shelf fungi low on the trunks of forest trees (broad shelves, stable).
				if regional_cover(p) > 0.6 and rng.randf() < 0.3 and skeletons[site.kind].trunk.size() > 1:
					add_jungle_plant(plants,"Luminous Shelf Fan",Transform3D(Basis(Vector3.UP,rng.randf()*TAU),site.pose*sk_point(skeletons[site.kind].trunk[1])))
				# World update: moss curtains and root veils hang from about half the big branches.
				var limbs: Array = skeletons[site.kind].branches
				for b in [4,7,11]:
					if b < limbs.size() and rng.randf() < 0.45:
						var hang: Vector3 = site.pose*sk_point(limbs[b].points[mini(2,limbs[b].points.size()-1)])
						add_jungle_plant(plants,["Trailing Moss Curtain","Hanging Root Veil"][b%2],Transform3D(Basis(Vector3.UP,rng.randf()*TAU),hang))
				var station: Array = trunk_at(site,site.trunk.y+1.4)
				var normal := site.pose.basis.z.normalized()
				var bark_pos: Vector3 = station[0]+normal*float(station[1])
				add_jungle_plant(plants,variant("Ribbon Climber" if u%3 else "Shingle Creeper"),Transform3D(site.pose.basis.orthonormalized(),bark_pos))
			# World update: a closed canopy. Young trees, tree ferns, palms and bamboo fill the gaps between the
			# big trees (batched, without collision), so the crowns touch as in the reference jungle.
			if cover_weight > 0.45 and trail > 3.8:
				for f in range(3 if cover_weight > 0.8 else (2 if cover_weight > 0.6 else 1)):
					var q := p+axis*rng.randf_range(-6.5,6.5)+side*rng.randf_range(-6.5,6.5)
					if on_forest_walk(q) or swamp_weight(q)>.1 or coast_depth(q)<10 or ground_grade(q)>.8 or freshwater_distance(q)<3.0 or not tree_clearance(q,2.2): continue
					q.y = ground_surface_height(q)-.1
					var pick := rng.randf()
					var filler: String = "Young Monarch" if pick<.3 else ("Broadleaf Tree Fern" if pick<.46 else ("Young Shelfwood" if pick<.56 else ("Crown Fern" if pick<.62 else ("Arch Palm" if pick<.7 else ("Golden Bamboo" if pick<.74 else ("Black Bamboo" if pick<.77 else ("Tall Tree Fern" if pick<.81 else ("Rough Tree Fern" if pick<.84 else habitat_trees[rng.randi()%habitat_trees.size()]))))))))
					var grown := rng.randf_range(.45,.7) if filler in habitat_trees else rng.randf_range(.8,1.3)
					add_jungle_plant(plants,filler,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*grown),q))
			# Mossy fallen trunks lie across the forest floor (about one in fifteen forest cells).
			if cover_weight > 0.6 and trail > 9.0 and rng.randf() < 0.07 and ground_grade(p) < .35 and tree_clearance(p,3.0):
				var lying:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.45,.65)),Vector3(p.x,ground_surface_height(p)-.12,p.z))
				add_jungle_plant(plants,"Fallen Trunk Crossing",lying)
			if habitat==1 and u%64==44 and trail>14 and tree_clearance(p,2.0):
				var log_pose:=Transform3D(Basis(Vector3.UP,river_phase+v).scaled(Vector3.ONE*.54),Vector3(p.x,ground_surface_height(p)-.12,p.z))
				add_jungle_plant(plants,"Fallen Trunk Crossing",log_pose)
			# Verdant pass: smooth mossy boulders and pebble scatters on the forest floor (own random sequence,
			# so the rest of the island's layout doesn't shift). Big stones are solid and keep plants off.
			if stones.randf() < 0.09:
				var at := p+axis*stones.randf_range(-6,6)+side*stones.randf_range(-6,6)
				var kind: String = ["Round Boulder A","Round Boulder B","Round Boulder C","Flat Slab","Round Boulder B"][stones.randi()%5]
				var size := stones.randf_range(0.7,1.25)
				var radius: float = flora[kind].get_aabb().size.x*0.5*size
				if not on_forest_walk(at) and not trails.on(at, radius+1.0) and freshwater_distance(at) > radius+1.0 and ground_grade(at) < .5 and tree_clearance(at, radius+0.6) and not karst.in_rock(at, radius):
					var pose := Transform3D(Basis(Vector3.UP,stones.randf()*TAU).scaled(Vector3.ONE*size),Vector3(at.x,ground_surface_height(at)-0.12*size,at.z))
					add_jungle_plant(plants,kind,pose)
					if radius > 0.7:
						karst.add_rock_collision(flora[kind],pose)
					karst.reserve(at,radius)
			if stones.randf() < 0.14:
				var at := p+axis*stones.randf_range(-6,6)+side*stones.randf_range(-6,6)
				if not on_forest_walk(at) and ground_grade(at) < .6:
					var kind: String = "Pebble Scatter" if stones.randf() < 0.6 else "Cobble Cluster"
					var pose := Transform3D(Basis(Vector3.UP,stones.randf()*TAU).scaled(Vector3.ONE*stones.randf_range(.8,1.4)),Vector3(at.x,ground_surface_height(at)-.03,at.z))
					if not trails.bare(at):  # (after the draws, so the other stones stay where they were)
						add_jungle_plant(plants,kind,pose)
			var colony := p+axis*rng.randf_range(-5,5)+side*rng.randf_range(-5,5)
			for j in range(13 if habitat==0 and cover_weight>.80 else 30):
				var q := colony+Vector3(rng.randf_range(-4,4),0,rng.randf_range(-4,4))
				if on_forest_walk(q) or coast_depth(q)<3 or reserved_lowland(q) or swamp_weight(q)>.3: continue
				q.y = ground_surface_height(q)-.025
				if q.y<-.22: continue
				var plant := habitat_plant(q,habitat,j)
				if cover_weight<.65 and j%3==0: plant=variant(["Dome Shrub","Laurel Bush","Croton Bush","Stone Heather"][j%5%4])
				if j==0 and plant.trim_suffix(" - spreading") in SHRUBS: bushes.append(q)
				if glowing_hollow(q) and habitat==0 and j==2: plant="Blue Bud Colony"
				add_jungle_plant(plants,plant,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.7,1.2)),q))

# Associate the close ground layer with trail shoulders and bank shelves.
# Its independent random sequence leaves rescue layout and crossings deterministic.
func dress_forest_floor() -> void:
	var saved_state:=rng.state
	rng.seed=world_seed^63475
	var plants:={}
	for i in range(1,forest_walk.size()-1):
		var center:=forest_walk[i]
		var tangent:=(forest_walk[i+1]-forest_walk[i-1]).normalized()
		var across:=tangent.cross(Vector3.UP)
		for sign_v in [-1,1]:
			if rng.randf()<.16: continue
			var shelf:=center+across*float(sign_v)*rng.randf_range(2.6,5.3)
			var habitat:=habitat_at(shelf)
			for j in range(15):
				var q:=shelf+tangent*rng.randf_range(-4.2,4.2)+across*rng.randf_range(-.85,1.65)
				if freshwater_distance(q)<.55 or ground_grade(q)>.75: continue
				q.y=ground_surface_height(q)-.02
				var species:=habitat_plant(q,habitat,j)
				if j%5==0:
					species=["Tide Fern","Elephant Ear","Sword Fern","Lime Strapleaf"][habitat]
				add_jungle_plant(plants,species,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.56,1.13)),q))
	# Water traverses the basin footprint before emerging into a narrow channel.
	# Dress both sides from its actual waterline, following the irregular topography.
	for idx in range(0,ceili(outlet_length),4):
		var mid:=outlet_point(idx)
		var water_y:=lerpf(-.23,-1.22,idx/outlet_length)
		for sign_v in [-1,1]:
			var lateral:=outlet_side*float(sign_v)
			var shore:=mid+lateral*6
			for j in range(1,36):
				if ground_surface_height(shore)>water_y+.035: break
				shore+=lateral*.8
			if coast_depth(shore)<6: continue
			for j in 16:
				var q:=shore+outlet_direction*rng.randf_range(-2.5,2.5)+lateral*rng.randf_range(-.7,4.5)
				q.y=ground_surface_height(q)-.025
				if q.y<water_y-.16: continue
				var kind: String=["Bank Maidenhair","River Elephant Ear","Silver Bank Grass","Jointed Brookwort","Bank Shrub","Shield Runner"][j%6]
				if kind in HERBS or kind in SHRUBS: kind=variant(kind)
				add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.65,1.15)),q))
	batch_jungle_plants(plants)
	shrub_neighbors.clear()
	rng.state=saved_state

func dress_watercourses(plants: Dictionary) -> void:
	# Alternate populated bends and exposed gravel. Leave the playable crossings open.
	for i in range(3,int(outlet_length)-4,5):
		var mid := outlet_point(i)
		for bank_side in [-1.0,1.0]:
			var dir := outlet_side*float(bank_side)
			var edge: Vector3 = mid+dir*rng.randf_range(8.8,15)
			edge.y = ground_surface_height(edge)
			if edge.y<-.45 or coast_depth(edge)<7: continue
			var yaw := rng.randf()*TAU
			var basis_y := Basis(Vector3.UP,yaw)
			var kind := "Bank Shrub" if i%3 else "Understory Fan Palm"
			add_jungle_plant(plants,kind,Transform3D(basis_y,edge))
			if i%4==0:
				var site: Vector3=mid+dir*16
				if tree_clearance(site,7) and ground_grade(site)<.64:
					add_tree(site,rng.randf_range(19,27),false,21+i%2)
			for j in 7:
				var p: Vector3=edge+outlet_direction*rng.randf_range(-3.5,3.5)+dir*rng.randf_range(-2,3)
				p.y=ground_surface_height(p)-.035
				if p.y<-.5: continue
				var plant := variant("Jointed Brookwort") if j%3 else "Bank Maidenhair"
				if j==0: plant="River Gravel Fan"
				add_jungle_plant(plants,plant,Transform3D(Basis(Vector3.UP,yaw+j),p))
	# A quiet colony at one lake, with bracket fungi attached to the nearest mature tree.
	var nearest: TreePerch
	var best := INF
	for site in perches:
		var dist := site.trunk.distance_to(night_basin)
		if dist<best and skeletons.has(site.kind) and not skeletons[site.kind].branches.is_empty():
			best=dist
			nearest=site
	if nearest:
		night_basin=nearest.trunk
		for j in 18:
			var p:=night_basin+Vector3(cos(j*2.4),0,sin(j*2.4))*(2+sqrt(float(j))*1.8)
			p.y=ground_surface_height(p)
			var species: String=["Amber Cup Cluster","Blue Bud Colony","Understory Fan Palm"][j%3]
			add_jungle_plant(plants,species,Transform3D(Basis(Vector3.UP,j),p))
		for j in 4:
			var limb: Dictionary=skeletons[nearest.kind].branches[j%skeletons[nearest.kind].branches.size()]
			var pose:=nearest.pose
			pose.origin=nearest.pose*sk_point(limb.points[1])
			add_jungle_plant(plants,"Luminous Shelf Fan" if j%2 else "Hanging Lantern Fungus",pose)

# World update: the far forest. Each tree with a distant model becomes two or three low crown blobs sized
# from that model, merged into one mesh per 64 m cell, drawn from FAR_BEGIN out to the horizon, so the
# forest reaches the skyline instead of ending 200 m away. Colours vary by species, from deep green to the
# occasional teal or olive stand.
const FAR_CELL := 64.0
const FAR_BEGIN := 190.0
const FILLER_BEGIN := 100.0  # the batched young trees, palms and ferns hand over sooner
var tree_casters := {}  # speed pass: [species, 64 m cell] -> tree poses, drawn as shadow-only MultiMeshes
var caster_views: Array[MultiMeshInstance3D] = []  # the batches made from them (set_shadow_reach)
var shadow_reach := 0.0

func flush_tree_casters() -> void:
	for key in tree_casters:
		var poses: Array = tree_casters[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = flora[key[0]+" distant"]
		batch.instance_count = poses.size()
		var centre: Vector3 = poses[0].origin
		for i in range(poses.size()):
			var t: Transform3D = poses[i]
			t.origin -= centre
			batch.set_instance_transform(i, t)
		var caster := MultiMeshInstance3D.new()
		caster.multimesh = batch
		caster.position = centre
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		caster.visibility_range_end = 230.0
		add_child(caster)
		caster_views.append(caster)
	tree_casters.clear()

var far_crowns := {}  # (64 m cell x, z, layer 0 trees / 1 batched fillers) -> Array of [pose, species]

func build_far_forest() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/far_canopy.gdshader")
	var crown := SphereMesh.new()
	crown.radial_segments = 7
	crown.rings = 3
	var source := crown.get_mesh_arrays()
	var verts: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var greens := [Color("2f5a2a"), Color("3d6a2c"), Color("4a7330"), Color("2c5a44"), Color("5a7a34"), Color("2a6a5a")]
	for cell in far_crowns:
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for entry in far_crowns[cell]:
			var pose: Transform3D = entry[0]
			var box: AABB = flora[entry[1]+" distant"].get_aabb()
			var tone: Color = greens[absi(hash(entry[1]))%greens.size()]
			var crown_centre := box.position+box.size*Vector3(0.5, 0.62, 0.5)
			var radii := box.size*Vector3(0.42, 0.36, 0.42)
			var seed_value := absi(hash(pose.origin.round()))
			for b in range(2+seed_value%2):
				var a := b*2.4+float(seed_value%97)
				var offset := Vector3(cos(a), 0.15*sin(a*1.7), sin(a))*radii*(0.0 if b == 0 else 0.55)
				var colour := tone.lightened(0.06*float((seed_value>>b)%3))
				for i in index:
					builder.set_color(colour)
					builder.set_normal((pose.basis*norms[i]).normalized())
					var lump := 0.82+0.36*fposmod(sin(float(i*7+b*13+seed_value))*437.58, 1.0)  # lumpy, not a smooth ball
					builder.add_vertex(pose*(crown_centre+offset+verts[i]*radii*lump*(1.0 if b == 0 else 0.75)))
		builder.index()
		var instance := MeshInstance3D.new()
		instance.mesh = builder.commit()
		instance.material_override = mat
		instance.add_to_group("canopy_horizon")
		instance.visibility_range_begin = FAR_BEGIN if cell.z == 0 else FILLER_BEGIN
		instance.visibility_range_begin_margin = 10.0
		instance.visibility_range_end = 2600.0
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		if cell.z == 0: far_tree_layer.append(instance)
		else: far_filler_layer.append(instance)
	# World v7: real impostors replace the blobs once they are rendered (world/impostors.gd, not headless).
	impostors.setup(self)
	add_child(impostors)
	impostors.build(far_crowns.duplicate())
	far_crowns.clear()
	set_far_distance(far_distance)

# The distance where trees hand over to the far forest (quality preset: ui/settings.gd "far").
var far_distance := FAR_BEGIN
var tree_far_meshes: Array[MeshInstance3D] = []
var far_tree_layer: Array[MeshInstance3D] = []
var far_filler_layer: Array[MeshInstance3D] = []
var impostors := preload("res://world/impostors.gd").new()  # world v7: far tree impostors
var out_of_reach := preload("res://world/out_of_reach.gd").new()  # speed pass: far-off squares switched off

# Speed pass: how far the ground-plant batches reach, as a share of their full reach (ui/settings.gd
# "plants": 1 on High and Ultra, less on Medium and Low).
var plant_chunks: Array[MultiMeshInstance3D] = []
var plant_share := 1.0

func set_plant_detail(share: float) -> void:
	plant_share = share
	for chunk in plant_chunks:
		if is_instance_valid(chunk) and not chunk.has_meta("swap"):  # (a near/far swap keeps its own distance)
			# Cohesion pass: each plant fades by its own distance (reach x share, plus a little for the cell's
			# spread, as the whole-cell distances gave before); the batch is culled once its nearest could be gone.
			var end: float = float(chunk.get_meta("reach"))*share+float(chunk.get_meta("cell"))
			nature.fade(chunk, end-float(chunk.get_meta("margin", 10.0)), end)

# Speed pass: the shadow-only trees reach 60 m past the preset's shadow distance (a tree further out only
# reaches the shadow's faded edge, with a low sun), never beyond the 230 m they always had: Low and Medium draw
# far fewer of them into the shadow map; High and Ultra are as before.
func set_shadow_reach(reach: float) -> void:
	shadow_reach = reach
	for caster in caster_views:
		caster.visibility_range_end = minf(reach+60.0, 230.0)

func set_far_distance(d: float) -> void:
	far_distance = d
	for m in tree_far_meshes:
		var f: Vector4 = nature.fade_of(m)
		nature.fade(m, d, d+10.0, f.z, f.w)  # cohesion pass: dissolves into its impostor (shown whole from d)
	for m in far_tree_layer:
		m.visibility_range_begin = d
	impostors.set_far_distance(d)

func plant_outer_island() -> void:
	var plants := {}
	var grove_bias := rng.randf_range(-.13,.13)
	forest_features.plan(self)  # v9: rocks, streams and puddles first, so the giants and the forest keep off them
	giants.plant(self)  # v9: before the forest, which grows round them
	grow_continuous_forest(plants)
	stamp("  grow_continuous_forest")
	plant_mangroves()
	stamp("  plant_mangroves")
	dress_watercourses(plants)
	stamp("  dress_watercourses")
	plant_karst_jungle(plants)
	stamp("  plant_karst_jungle")
	ecology.dress(plants)
	night_glow.plant(self, plants)  # v9: it puts the shared rng back, so later planting is unchanged
	overgrowth.plant(self, plants)  # v9: likewise
	giants.decorate(plants)
	forest_features.decorate(plants)
	stamp("  ecology.dress")
	var highest := -INF
	for site in perches:
		if site.kind in habitat_trees and site.higher.seat.y>highest:
			highest=site.higher.seat.y
			overlook_tree=site
	var rocks_placed := 0
	var attachments := ["Hanging Fern Basket","Trailing Moss Curtain","Branch Rosette","Hanging Root Veil"]
	for lobe_index in [1,2,3,4]:
		var lobe := landforms[lobe_index]
		for attempt in range(25):
			var center := axis*(lobe.x+rng.randf_range(-66,66))+side*(lobe.y+rng.randf_range(-90,90))
			if coast_depth(center)<35 or swamp_weight(center)>.05 or ground_grade(center)>.26 or not jungle_ground(center): continue
			var patch := Vector4(center.x,rng.randf()*TAU,center.z,rng.randf_range(18,24))
			jungles.append(patch)
			grow_jungle(patch,plants)
			break
	for i in range(4200):
		var u := rng.randf_range(-1100,1100)
		var v := rng.randf_range(-1100,1100)
		var p := axis*u+side*v
		var depth := coast_depth(p)
		if depth < -3 or absf(v)<8 and u<150 or p.length()<60: continue
		p.y = ground_surface_height(p)
		var slope := ground_grade(p)
		var basis_y := Basis(Vector3.UP,rng.randf()*TAU)
		if depth<8 and slope<.57 and rocks_placed<100:
			var kind: String = coast_models[rocks_placed%6]
			if kind == "Undercut Headland": kind = "Tidal Rock Shelf"  # v8: it stood on the beaches like a mushroom
			var stone := place_flora(kind,Transform3D(basis_y,p-Vector3.UP*.22),230)
			stone.create_convex_collision(true,false)  # world update: solid, so you can never end up inside a rock
			rocks_placed += 1
			continue
		var stream_distance := (p-lake_outlet).dot(outlet_direction)
		if stream_distance>0 and stream_distance<outlet_length and absf((p-outlet_point(stream_distance)).dot(outlet_side))<14: continue
		if p.y < -.29 or slope>.52 or near_jungle_bridge(p,12): continue
		if p.length()<183 and depth>27: continue
		var forest := terrain_noise.get_noise_2d(u*.41,v*.41)+grove_bias
		var species := 9
		if depth<25: species = [7,8,10][i%3]
		elif forest<-.14 or reserved_lowland(p) or (u>145 and regional_cover(p)>.25): species = -1
		elif i%4!=0: species = 3+i%4
		if species>=0 and plain_weight(p)>.4 and i%7!=0: species = -1  # plains keep only a few lone trees
		if species>=0 and tree_clearance(p,8):
			var height: float = [0,0,0,15,19,8,9,11,14,24,10][species]*rng.randf_range(.8,1.16)
			var before := perches.size()
			if add_tree(p,height,false,species) and perches.size()>before:
				var site: TreePerch = perches.back()
				if site.kind in COAST_TREES and site.kind!="Salt Palm":
					var limb: Dictionary = skeletons[site.kind].branches[i%8]
					var anchor := site.pose*sk_point(limb.points[1])
					add_jungle_plant(plants,attachments[i%4],Transform3D(basis_y,anchor))
					if glowing_hollow(p) and i%9==0: add_jungle_plant(plants,"Hanging Lantern Fungus",Transform3D(basis_y,anchor))
					if (glowing_hollow(p) or regional_cover(p) > 0.6) and i%5==0: add_jungle_plant(plants,"Luminous Shelf Fan",Transform3D(basis_y,site.pose*sk_point(skeletons[site.kind].trunk[2])))
		for j in range(22):
			var leaf_pos := p+axis*rng.randf_range(-8,8)+side*rng.randf_range(-8,8)
			leaf_pos.y = ground_surface_height(leaf_pos)
			if leaf_pos.y<-.38: continue
			var plant: String = MEADOW[(i+j)%MEADOW.size()] if forest<-.14 else ["Understory Fan Palm","Tide Fern","Elephant Ear","Creeper Mat"][j%4]
			if depth<26: plant = "Tidal Sedge"
			elif forest>=-.14: plant = habitat_plant(leaf_pos,habitat_at(leaf_pos),j)
			add_jungle_plant(plants,plant,Transform3D(basis_y,leaf_pos))
	for i in range(swamps.size()):
		var water_y := lake_surface(swamps[i])
		for j in range(12):
			var ang := rng.randf()*TAU
			var pos := swamps[i]+Vector3(cos(ang)*basin_sizes[i].x*.68,water_y,sin(ang)*basin_sizes[i].y*.68)
			if gen.water_kind_at(pos) == gen.NONE: continue  # world v7: lakes are irregular
			add_jungle_plant(plants,variant("Paired Duckleaf") if j%3!=0 else "Floating Leaf Raft",Transform3D(Basis(Vector3.UP,ang),pos))
	for center: Vector3 in river_points([0.52], 2):  # world v7: a log across each of the two biggest rivers
		var across: Vector3 = gen.flow_at(center).normalized().cross(Vector3.UP)
		if across.length() < 0.5:
			continue
		center.y = 0.0
		var a := center-across*12
		var b := center+across*12
		a.y = ground_surface_height(a)
		b.y = ground_surface_height(b)
		var span := b-a
		var lateral := span.normalized().cross(Vector3.UP)
		var width := 14.0 if center.x < 0.0 else 15.0
		var pose := Transform3D(Basis(span/width,Vector3.UP,lateral),(a+b)*.5)
		var crossing := place_flora("Fallen Trunk Crossing" if center.x < 0.0 else "Braided Canopy Limb",pose,160)
		crossing.create_trimesh_collision()
	batch_jungle_plants(plants)

func build_motes() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2(.2,.2)
	batch.mesh = quad
	var swarm := RandomNumberGenerator.new()
	swarm.seed = world_seed ^ 71411
	var points := PackedVector3Array()
	for row in range(-35,35):  # World v7: the whole 2 km island
		for col in range(-35,35):
			var center := axis*(row*32+swarm.randf_range(-10,10))+side*(col*32+swarm.randf_range(-10,10))
			if coast_depth(center)<2: continue
			for j in (5 if swamp_weight(center)>.2 or regional_cover(center)>.6 else 3):  # round 5: more over marsh and in the forests
				var point := center+Vector3(swarm.randf_range(-5,5),0,swarm.randf_range(-5,5))
				if karst.in_rock(point) or not tree_clearance(point,1.2): continue
				point.y = maxf(ground_surface_height(point),0.0)+swarm.randf_range(.9,2.8)
				points.append(point)
	batch.instance_count=points.size()
	for i in points.size():batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]))
	motes.multimesh = batch
	mote_material.shader = preload("res://motes.gdshader")
	motes.material_override = mote_material
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.extra_cull_margin = 2.0
	add_child(motes)

# Open air for a firefly: water, a trail, or ground with no trunk or bush close by.
func open_air(pos: Vector3) -> bool:
	if swamp_weight(pos) > 0.3 or on_forest_walk(pos):
		return true
	if not tree_clearance(pos,3.0) or karst.in_rock(pos,1.0):
		return false
	return canopy_cover(pos) < 0.5 and regional_cover(pos) < 0.6

func dress_grove() -> void:
	# As in the jungle, a branch across the way leaves the bridge out (on most islands). But these ends are fixed, so wood
	# low enough to step over (the test body starts 0.95 m up, not 0.72) doesn't count against it.
	grove_bridge = crossing_clear(perches[0].higher.seat,landmark_perch.higher.seat,0.95)
	if grove_bridge:
		add_crossing(perches[0].higher.seat,landmark_perch.higher.seat)
	for i in range(13):
		var basin:=i%swamps.size()
		var pos:=swamps[basin]+Vector3(cos(i*2.4)*basin_sizes[basin].x,0,sin(i*2.4)*basin_sizes[basin].y)
		pos.y = elevation(pos)
		place_flora("Lantern Orchid",Transform3D(Basis(Vector3.UP,i*2.4).scaled(Vector3.ONE*0.68),pos),64)

# A walkable Canopy Crossing trunk from one high perch seat to another, with draped vines.
func add_crossing(start: Vector3, end: Vector3) -> void:
	var length_axis := (end-start)/28.0
	var bridge_basis := Basis(length_axis,Vector3.UP,length_axis.cross(Vector3.UP).normalized())
	var bridge_pos := (start+end)*0.5-Vector3.UP*7.36
	var bridge := place_flora("Canopy Crossing",Transform3D(bridge_basis,bridge_pos))
	# Bake the sloping transform into the collider so physics uses the same surface.
	var data := bridge.mesh.get_faces()
	for i in range(data.size()):
		data[i] = bridge.transform*data[i]
	var solid := ConcavePolygonShape3D.new()
	solid.set_faces(data)
	var crossing := StaticBody3D.new()
	crossing.set_meta("climbable",true)
	var collision := CollisionShape3D.new()
	collision.shape = solid
	crossing.add_child(collision)
	add_child(crossing)
	crossing_logs[start] = crossing.get_rid()
	crossing_logs[end] = crossing.get_rid()
	for i in range(7):
		var t := i/7.0
		var next := (i+1)/7.0
		var a := bridge.transform*Vector3(-14+28*t,6.2+0.85*sin(t*TAU),0.55*sin(t*TAU)+0.92)
		var b := bridge.transform*Vector3(-14+28*next,6.2+0.85*sin(next*TAU),0.55*sin(next*TAU)+0.92)
		place_flora("Curtain Vine",Transform3D(Basis((b-a)/6.0,Vector3.UP,bridge_basis.z),a),90.0)

# v8: soft shade on the ground round every trunk and under the towers (terrain.gdshader), the ambient
# occlusion Medium has no screen-space pass for. One pixel per metre.
func paint_ground_shade() -> void:
	var image := Image.create(1024,1024,false,Image.FORMAT_R8)  # 2 m per pixel over the middle 2048 m
	image.fill(Color.BLACK)
	# v9 (owner: objects should feel solid): rocks too (karst.rock_sites: x, radius, z), not only trees.
	var casters: Array = tree_sites.duplicate()
	for rock: Vector3 in karst.rock_sites:
		casters.append(Vector3(rock.x, maxf(rock.y*1.2, 1.4), rock.z))
	for site: Vector3 in casters:
		var reach := clampf(site.y*0.95,1.6,9.0)  # tree_sites: x, clearance radius, z
		var cx := int((site.x+1024.0)*0.5)
		var cz := int((site.z+1024.0)*0.5)
		var span := ceili(reach*0.5)
		for dz in range(-span,span+1):
			for dx in range(-span,span+1):
				var x := cx+dx
				var z := cz+dz
				if x<0 or z<0 or x>=1024 or z>=1024: continue
				var d := Vector2(x*2.0-1023.0-site.x,z*2.0-1023.0-site.z).length()
				var v := 1.0-smoothstep(reach*0.15,reach,d)
				if v>0.004:
					var had := image.get_pixel(x,z).r
					image.set_pixel(x,z,Color(had+(1.0-had)*v*0.8,0,0))  # trees together shade more
	terrain_material.set_shader_parameter("shade_map",ImageTexture.create_from_image(image))

# v9: the fresh-water level on the generator's 4 m grid, spread three cells onto the land (the highest water
# nearby), so terrain.gdshader knows how far each point stands above the water: a damp, darker margin above
# the waterline, and the pale plunge-pool bed only under the pool.
func paint_fresh_levels() -> void:
	var size: int = gen.N
	var image := Image.create(size,size,false,Image.FORMAT_RGF)  # (level, 1) near fresh water and (0, 0) elsewhere, so the shader can blend them
	var levels := PackedFloat32Array()
	levels.resize(size*size)
	levels.fill(-100.0)
	for z in range(3,size-3):
		for x in range(3,size-3):
			var i: int = z*size+x
			if gen.water_kind[i] == 0: continue
			var l: float = gen.water_level[i]
			for dz in range(-3,4):
				for dx in range(-3,4):
					var j: int = i+dz*size+dx
					if gen.water_kind[j] == 0:
						levels[j] = maxf(levels[j],l)
	for z in range(size):
		for x in range(size):
			var l: float = levels[z*size+x]
			if gen.water_kind[z*size+x] != 0:
				l = gen.water_level[z*size+x]
			if l > -99.0:
				image.set_pixel(x,z,Color(l,1,0))
	terrain_material.set_shader_parameter("fresh_map",ImageTexture.create_from_image(image))
	terrain_material.set_shader_parameter("fresh_rect",Vector4(gen.ORIGIN,gen.ORIGIN,gen.CELL*size,gen.CELL*size))

func batch_forest() -> void:
	# Combine static tree parts by location and material, retaining their collision bodies.
	var batches := {}
	var batch_materials := {}
	for source in forest_meshes:
		var source_material := source.material_override as ShaderMaterial
		if source_material == null or source_material.shader != preload("res://surface.gdshader"):
			continue
		var section := Vector2i(floori(source.position.x/20.0),floori(source.position.z/20.0))
		var key := [section,source_material]
		if not batches.has(key):
			var builder := SurfaceTool.new()
			builder.begin(Mesh.PRIMITIVE_TRIANGLES)
			builder.set_custom_format(0,SurfaceTool.CUSTOM_RGB_FLOAT)
			batches[key] = [builder,0]
		var data: Array = batches[key]
		var builder: SurfaceTool = data[0]
		var arrays := source.mesh.surface_get_arrays(0)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var normal_basis := source.basis.inverse().transposed()
		for i in range(positions.size()):
			var local := positions[i]
			builder.set_custom(0,Color(local.x,local.y,local.z))
			builder.set_normal((normal_basis*normals[i]).normalized())
			builder.add_vertex(source.transform*local)
		if arrays[Mesh.ARRAY_INDEX] != null:
			for index in arrays[Mesh.ARRAY_INDEX]:
				builder.add_index(index+data[1])
		else:
			for index in range(positions.size()):
				builder.add_index(index+data[1])
		data[1] += positions.size()
		if source.get_child_count() > 0:
			source.mesh = null
		else:
			source.queue_free()
	for key in batches:
		var builder: SurfaceTool = batches[key][0]
		var source_material: ShaderMaterial = key[1]
		if not batch_materials.has(source_material):
			var combined_material := source_material.duplicate() as ShaderMaterial
			combined_material.set_shader_parameter("merged_geometry",true)
			batch_materials[source_material] = combined_material
		var batch := MeshInstance3D.new()
		batch.mesh = builder.commit()
		batch.material_override = batch_materials[source_material]
		add_child(batch)
	forest_meshes.clear()

# ---- World v7: terrain queries, all answered by the generator (world/generator/worldgen.gd) ----
# 1 inside lakes and wetland pools, fading out over 6 m beyond their shores; 0 elsewhere (rivers too).
func swamp_weight(pos: Vector3) -> float:
	var kind: int = gen.water_kind_at(pos)
	if kind == gen.LAKE or kind == gen.MARSH:
		return 1.0
	if gen.fresh_distance_at(pos) > 6.0:
		return 0.0
	for k in range(8):  # near a lake or pool shore (not a river bank)?
		var q := pos+Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))*6.0
		var near: int = gen.water_kind_at(q)
		if near == gen.LAKE or near == gen.MARSH:
			return 1.0-smoothstep(0.0, 6.0, gen.fresh_distance_at(pos))
	return 0.0

# Kept for the water shader's old lake trim (lakes are now drawn from the generator's water cells).
func shore_phase(i: int) -> Vector3:
	return Vector3.ZERO

func shore_scale(i: int, angle: float) -> float:
	return 1.0

func plateau_weight(pos: Vector3) -> float:
	return 0.0

# Signed distance to the coast (m): + inland, - offshore.
func coast_depth(pos: Vector3) -> float:
	return gen.coast_at(pos)

func outlet_point(distance_down: float) -> Vector3:
	return lake_outlet+outlet_direction*distance_down

# The karst mesas are now the generator's highland plateaus.
func karst_lift(pos: Vector3, depth: float, u: float) -> float:
	return 0.0

func elevation(pos: Vector3) -> float:
	var h: float = gen.smooth_height(pos)  # (height_at only calls it)
	var c: float = gen.coast_at(pos)
	if c < 6.0 and water.lagoon_on:
		return maxf(water.shape_seabed(pos, h, c), -32.0)  # the showcase lagoon and the deep shelf (world/water.gd)
	# A little fine relief on open dry ground, so the 2 m terrain isn't faceted between the 4 m grid points.
	var dry: float = smoothstep(3.0, 9.0, gen.fresh_distance_at(pos))*smoothstep(4.0, 20.0, c)
	if dry > 0.0:
		h += terrain_noise.get_noise_2d(pos.x*3.0, pos.z*3.0)*0.22*dry
	return h

# The old two-river layout is gone (river_origin is infinitely far, so its code paths never run);
# rivers are the generator's network (gen.rivers), queried through world/water.gd.
func river_origin(v: float) -> float:
	return INF

func trace_channels() -> void:
	pass

func river_center(v: float) -> float:
	return 0.0

func natural_river_center(v: float) -> float:
	return 0.0

func river_level(v: float) -> float:
	return -1.22

func reserved_lowland(pos: Vector3) -> bool:
	return false

func on_ridge_path(pos:Vector3, margin:float=3.0)->bool:
	for ridge in ridges:
		var delta:=pos-Vector3(ridge.x,0,ridge.z)
		var v:=delta.dot(side)
		if v>=-1 and v<=74 and absf(delta.dot(axis)-6.0*sin(v*.068))<margin:return true
	return false

func ground_grade(pos: Vector3) -> float:
	var dx := elevation(pos+Vector3.RIGHT)-elevation(pos+Vector3.LEFT)
	var dz := elevation(pos+Vector3.BACK)-elevation(pos+Vector3.FORWARD)
	return Vector2(dx,dz).length()*0.5

# The painted materials the ground and the rocks are laid from (world/ground/ground.gdshaderinc).
func paint_ground(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("ground_colour", preload("res://world/ground/ground_colour.webp"))
	mat.set_shader_parameter("ground_relief", preload("res://world/ground/ground_relief.webp"))
	mat.set_shader_parameter("ground_noise", preload("res://world/ground/noise.png"))

# Indexed 128 m tiles, with exactly the same diagonals in rendering, physics and rooting.
func build_terrain() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://terrain.gdshader")
	terrain_material = mat
	paint_ground(mat)
	mat.set_shader_parameter("island_axis",Vector2(axis.x,axis.z))
	var basins := PackedVector4Array()
	for i in 8:
		basins.append(Vector4(swamps[i].x,swamps[i].z,basin_sizes[i].x,basin_sizes[i].y) if i<swamps.size() else Vector4(9999,9999,1,1))
	mat.set_shader_parameter("basins",basins)
	terrain_body = StaticBody3D.new()
	terrain_body.collision_layer = 9
	add_child(terrain_body)
	var g_height: PackedFloat32Array = gen.height
	var g_coast: PackedFloat32Array = gen.coast
	var g_fresh: PackedFloat32Array = gen.fresh_dist
	var g_forest: PackedFloat32Array = gen.weights[gen.FOREST]
	var g_high: PackedFloat32Array = gen.weights[gen.HIGH]
	var g_wet: PackedFloat32Array = gen.weights[gen.WET]
	var indices := PackedInt32Array()
	for z in CHUNK:
		for x in CHUNK:
			var i := z*(CHUNK+1)+x
			indices.append_array(PackedInt32Array([i,i+1,i+CHUNK+1,i+1,i+CHUNK+2,i+CHUNK+1]))
	# Load time: the tiles to build (as before), each tile's ground worked out first (gen.each_row, ready for worker
	# threads: each reads the generator and writes only its own arrays), then the meshes and collision in the same order.
	var corners: Array[Vector3] = []
	var keys: Array[Vector2i] = []
	for cz in range(-10,10):
		for cx in range(-10,10):
			var corner := Vector3(cx*128,0,cz*128)
			# Open-sea tiles far out are skipped (world/water.gd lays a deep floor under them), but the
			# seabed shelf and the showcase lagoon need real terrain: the water is clear enough to see it.
			if coast_depth(corner+Vector3(64,0,64)) < -60 and water.deep_tile(corner): continue
			corners.append(corner)
			keys.append(Vector2i(cx,cz))
	var tiles := []
	tiles.resize(corners.size())
	gen.each_row(corners.size(), func(k: int) -> void:
		var corner := corners[k]
		var heights := PackedFloat32Array()
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var marshes := PackedVector2Array()  # v8: UV.x = how much this is wetland (mud and moss between pools)
		var habitats := PackedByteArray()
		for z in range(CHUNK+1):
			for x in range(CHUNK+1):
				var p := corner+Vector3(x*GRID_STEP,0,z*GRID_STEP)
				# World v7 (speed): read the generator's grids directly, bilinear by hand; the full
				# elevation() only near the coast, where the lagoon shapes the bed.
				var fx: float = (p.x-gen.ORIGIN)/gen.CELL
				var fz: float = (p.z-gen.ORIGIN)/gen.CELL
				var gx: int = clampi(int(fx), 0, gen.N-2)
				var gz: int = clampi(int(fz), 0, gen.N-2)
				var tx: float = clampf(fx-gx, 0.0, 1.0)
				var tz: float = clampf(fz-gz, 0.0, 1.0)
				var gi: int = gz*gen.N+gx
				var w00 := (1.0-tx)*(1.0-tz)
				var w10 := tx*(1.0-tz)
				var w01 := (1.0-tx)*tz
				var w11 := tx*tz
				var gn: int = gen.N
				var coast: float = g_coast[gi]*w00+g_coast[gi+1]*w10+g_coast[gi+gn]*w01+g_coast[gi+gn+1]*w11
				var wet: float = g_fresh[gi]*w00+g_fresh[gi+1]*w10+g_fresh[gi+gn]*w01+g_fresh[gi+gn+1]*w11
				var y: float
				if coast < 8.0:
					y = elevation(p)
				else:
					y = gen.smooth_height(p)  # v8: a smooth curve between grid points (was bilinear: a crease on every grid line)
					var dry: float = smoothstep(3.0, 9.0, wet)*smoothstep(4.0, 20.0, coast)
					if dry > 0.0:
						y += terrain_noise.get_noise_2d(p.x*3.0, p.z*3.0)*0.22*dry
				heights.append(y)
				vertices.append(Vector3(x*GRID_STEP,y,z*GRID_STEP))
				var cover: float = (g_forest[gi]*w00+g_forest[gi+1]*w10+g_forest[gi+gn]*w01+g_forest[gi+gn+1]*w11)+0.55*(g_high[gi]*w00+g_high[gi+1]*w10+g_high[gi+gn]*w01+g_high[gi+gn+1]*w11)+0.35*(g_wet[gi]*w00+g_wet[gi+1]*w10+g_wet[gi+gn]*w01+g_wet[gi+gn+1]*w11)
				var closure := smoothstep(0.1, 0.9, cover)*smoothstep(4,22,coast)  # v8: a broad ramp; terrain.gdshader cuts it with noise (a sharp one showed the 2 m triangles)
				var pool := 0.0  # the plunge pools under the falls have a pale limestone bed (turquoise water)
				if wet < 14.0:
					for f in gen.falls:
						var foot: Vector3 = f.foot
						pool = maxf(pool, 1.0-smoothstep(float(f.width)*0.5+4.0, float(f.width)*0.5+11.0, Vector2(p.x-foot.x, p.z-foot.z).length()))
				marshes.append(Vector2(g_wet[gi]*w00+g_wet[gi+1]*w10+g_wet[gi+gn]*w01+g_wet[gi+gn+1]*w11, 0.0))
				colors.append(Color(closure,1.0-smoothstep(2,16,wet),1.0-smoothstep(4,11,coast),1.0-pool))
				if x%2==0 and z%2==0:
					var rock := 0 if x==0 else int(absf(y-heights[heights.size()-2])>.5)
					var zone := 2 if wet<20 else (3 if rock else (1 if terrain_noise.get_noise_2d(p.x*.91+95,p.z*.91-77)>.09 else 0))
					habitats.append(zone)
		for z in range(CHUNK+1):
			for x in range(CHUNK+1):
				var l := z*65+maxi(0,x-1)
				var r := z*65+mini(64,x+1)
				var north := maxi(0,z-1)*65+x
				var south := mini(64,z+1)*65+x
				normals.append(Vector3((heights[l]-heights[r])/maxf(2,(r-l)*2),1,(heights[north]-heights[south])/maxf(2,(south-north)*2/65)).normalized())
		tiles[k] = [heights, vertices, normals, colors, marshes, habitats], true)
	for k in corners.size():
		var corner := corners[k]
		var cx := keys[k].x
		var cz := keys[k].y
		var heights: PackedFloat32Array = tiles[k][0]
		var vertices: PackedVector3Array = tiles[k][1]
		var normals: PackedVector3Array = tiles[k][2]
		var colors: PackedColorArray = tiles[k][3]
		var marshes: PackedVector2Array = tiles[k][4]
		var habitats: PackedByteArray = tiles[k][5]
		height_tiles[Vector2i(cx,cz)] = heights
		habitat_tiles[Vector2i(cx,cz)] = habitats
		terrain_colors[Vector2i(cx,cz)] = colors  # world update: for the grass maps (world/grass.gd)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_TEX_UV]=marshes
		arrays[Mesh.ARRAY_INDEX]=indices
		var tile := ArrayMesh.new()
		tile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var ground := MeshInstance3D.new()
		ground.mesh=tile
		ground.position=corner
		ground.material_override=mat
		add_child(ground)
		var hit := CollisionShape3D.new()
		hit.position=corner
		hit.shape=tile.create_trimesh_shape()
		terrain_body.add_child(hit)
	# The sea is built by world/water.gd (a moving wave grid); all fresh water here, from the generator.
	build_fresh_water()
	build_swamp_mist()

# v9 (owner: a beautiful swamp): a low green-grey mist lying over the flooded wetland, one soft-edged fog
# volume per 64 m of swamp (the volumetric fog draws it; it thins upward and fades at its edges).
func build_swamp_mist() -> void:
	var size: int = gen.N
	var cells := {}
	for i in range(size*size):
		if gen.water_kind[i] != gen.MARSH:
			continue
		var c: Vector2 = gen.cell_pos(i%size, i/size)
		var key := Vector2i(floori(c.x/64.0), floori(c.y/64.0))
		if not cells.has(key):
			cells[key] = [0, 0.0]
		cells[key][0] += 1
		cells[key][1] += gen.water_level[i]
	var mist := FogMaterial.new()
	mist.density = 0.05
	mist.albedo = Color(0.62, 0.68, 0.56)
	mist.height_falloff = 0.6
	mist.edge_fade = 0.6
	var made := 0
	for key: Vector2i in cells:
		if cells[key][0] < 10:
			continue
		var volume := FogVolume.new()
		volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		volume.size = Vector3(84.0, 6.0, 84.0)
		volume.material = mist
		volume.position = Vector3((key.x+0.5)*64.0, float(cells[key][1])/cells[key][0]+1.2, (key.y+0.5)*64.0)
		add_child(volume)
		made += 1
	print("swamp mist ", made)

# World v7: rivers, lakes and wetland pools, drawn straight from the generator's water cells: one surface
# per 128 m tile and kind. Each grid node takes its own height (see below), so the shore is where the
# sheet meets the ground. Rivers carry their flow direction (vertex colour
# b, a), their speed (r) and white water where they run steeply (g): rapids and falls.
var river_colours := {}  # v9: cell -> its river vertex colour (build_fresh_water)

# A river cell's vertex colour: r speed, g white water, b and a the flow direction. White water only where
# wet nodes really drop (the dip into a bank is not rapids) and in a tight ring at the foot of each fall.
func river_cell_colour(x: int, z: int, src: int) -> Color:
	var at := Vector2i(x, z)
	if river_colours.has(at):
		return river_colours[at]
	var size: int = gen.N
	var cell: float = gen.CELL
	var corners := [Vector2i(x, z), Vector2i(x+1, z), Vector2i(x+1, z+1), Vector2i(x, z+1)]
	var dir := Vector2(gen.flow_x[src], gen.flow_z[src])
	var speed := dir.length()
	dir = dir.normalized() if speed > 0.01 else Vector2.ZERO
	var wet_steep := 0.0
	for a in range(4):
		for b in range(a+1, 4):
			var ja: int = corners[a].y*size+corners[a].x
			var jb: int = corners[b].y*size+corners[b].x
			if gen.water_kind[ja] != 0 and gen.water_kind[jb] != 0:
				wet_steep = maxf(wet_steep, absf(gen.water_level[ja]-gen.water_level[jb])/(cell*Vector2(corners[a]-corners[b]).length()))
	var foam := 0.0
	var here := Vector3(gen.ORIGIN+x*cell, 0, gen.ORIGIN+z*cell)
	for f in gen.falls:
		var foot: Vector3 = f.foot
		# v9 (owner: too much churn): a ring just round where the fall lands (was the width + 9 m).
		foam = maxf(foam, 1.0-smoothstep(float(f.width)*0.3, float(f.width)*0.5+4.0, Vector2(here.x-foot.x-f.dir.x*1.5, here.z-foot.z-f.dir.z*1.5).length()))
	var colour := Color(clampf((speed-0.6)/3.0+wet_steep*0.5+foam*0.4, 0.0, 1.0), maxf(smoothstep(0.3, 0.8, wet_steep), foam*0.8), dir.x*0.5+0.5, clampf(dir.y*0.5+0.5, 0.0, 0.998))
	river_colours[at] = colour
	return colour

# A grid node's river colour: the average of the river cells that share it.
func river_node_colour(node: Vector2i, fallback: Color) -> Color:
	var size: int = gen.N
	var total := Color(0, 0, 0, 0)
	var count := 0
	for dz in range(-1, 1):
		for dx in range(-1, 1):
			var x := node.x+dx
			var z := node.y+dz
			if x < 1 or z < 1 or x > size-3 or z > size-3:
				continue
			var src := -1
			for c in [Vector2i(x, z), Vector2i(x+1, z), Vector2i(x+1, z+1), Vector2i(x, z+1)]:
				if gen.water_kind[c.y*size+c.x] == gen.RIVER:
					src = c.y*size+c.x
			if src < 0:
				continue
			total += river_cell_colour(x, z, src)
			count += 1
	if count == 0:
		return fallback
	var mean := total/float(count)
	mean.a = minf(mean.a, 0.998)  # a = 1 means "no flow of its own"
	return mean

func build_fresh_water() -> void:
	river_colours.clear()
	var size: int = gen.N
	var cell: float = gen.CELL
	var kinds: PackedByteArray = gen.water_kind
	var levels_grid: PackedFloat32Array = gen.water_level
	# v8: each grid node carries its own height. A wet node sits at its own water level; a dry node beside
	# water is pulled just under the real ground, so the surface dips into the bank. The waterline is then
	# where the sheet meets the terrain (smooth, following the ground), and the water can never hang over
	# dry land or overhang a drop (it used to average levels across a half-cell offset, and ran a whole
	# cell past the shore at the water's height).
	var node_level := PackedFloat32Array()
	node_level.resize(size*size)
	node_level.fill(-100.0)
	for z in range(1, size-1):
		for x in range(1, size-1):
			var i: int = z*size+x
			if kinds[i] != 0:
				node_level[i] = levels_grid[i]
				continue
			var near := -100.0
			for o in [-size-1, -size, -size+1, -1, 1, size-1, size, size+1]:
				if kinds[i+o] != 0:
					near = maxf(near, levels_grid[i+o])
			if near > -99.0:
				var ground: float = elevation(Vector3(gen.ORIGIN+x*cell, 0, gen.ORIGIN+z*cell))
				node_level[i] = minf(near, ground-0.15)
	var chunks := {}
	for z in range(1, size-2):
		for x in range(1, size-2):
			var corners := [Vector2i(x, z), Vector2i(x+1, z), Vector2i(x+1, z+1), Vector2i(x, z+1)]
			var kind := 0
			var src := -1
			for c in corners:
				var j: int = c.y*size+c.x
				if kinds[j] != 0 and (kind == 0 or kinds[j] == gen.RIVER):
					kind = kinds[j]
					src = j
			if kind == 0:
				continue
			# Where a river meets the sea, the sea is drawn.
			if kind == gen.RIVER and water.is_mouth(levels_grid[src], gen.coast[src]):
				continue
			var levels: Array[float] = []
			var skip := false
			for c in corners:
				var l: float = node_level[c.y*size+c.x]
				if l < -99.0:
					skip = true
				levels.append(l)
			if skip:
				continue
			var key := Vector3i(floori(x*cell/128.0), floori(z*cell/128.0), kind)
			if not chunks.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				chunks[key] = st
			var builder: SurfaceTool = chunks[key]
			var steep := maxf(absf(levels[0]-levels[2]), absf(levels[1]-levels[3]))/cell
			var colour := Color(0.0, 0.0, 0.5, 1.0)
			if kind == gen.RIVER:
				colour = river_cell_colour(x, z, src)
			for tri in [[0, 1, 2], [0, 2, 3]]:
				# v9: a triangle pulled down to dry ground well below the water (beside a fall or a cascade)
				# stood as a slanted "fin" of water over the bank; the bank shows there instead.
				var wet_top := -100.0
				var dry_low := 100.0
				for k in tri:
					var c: Vector2i = corners[k]
					if kinds[c.y*size+c.x] != 0:
						wet_top = maxf(wet_top, levels[k])
					else:
						dry_low = minf(dry_low, levels[k])
				if dry_low < wet_top-0.6:
					continue
				for k in tri:
					var c: Vector2i = corners[k]
					# v9: each corner blends the river cells round it (flow, speed and drop), so white water
					# and flow change smoothly instead of in 4 m squares.
					builder.set_color(river_node_colour(c, colour) if kind == gen.RIVER else colour)
					builder.set_normal(Vector3.UP)
					var coast: float = gen.coast[c.y*size+c.x]
					var runs_out := kind == gen.RIVER and water.is_mouth(levels[k], coast-6.0)  # its last metres, over the sea
					builder.set_uv(Vector2(water.near_mouth(levels[k], coast) if kind == gen.RIVER else 0.0, 1.0-smoothstep(water.MOUTH, water.MOUTH+6.0, coast) if runs_out else 0.0))
					builder.add_vertex(Vector3(gen.ORIGIN+c.x*cell, levels[k], gen.ORIGIN+c.y*cell))
	for key: Vector3i in chunks:
		var body_kind: int = {gen.LAKE: water.LAKE, gen.MARSH: water.MARSH, gen.RIVER: water.RIVER}[key.z]
		var committed := (chunks[key] as SurfaceTool).commit()
		if committed.get_surface_count() == 0:
			continue  # v9: every triangle in it was a fin over a lower bank
		var surface := MeshInstance3D.new()
		surface.mesh = committed
		var mat: ShaderMaterial = water.make_material(body_kind)
		surface.material_override = mat
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(surface)
		waters.append(mat)
	falls.build(self)

# A single chipped lump about 1 m across (cave walls, the mine, boulder rims), scaled by solid_rock.
func rock_mesh() -> ArrayMesh:
	var chips := RandomNumberGenerator.new()
	chips.seed = int(rock_noise.seed)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	karst.RockMesh.chip(st, chips, Vector3.ZERO, Vector3.ONE*0.58, 3, 12, 3.4, -10.0)
	return st.commit()

func solid_rock(shape: Mesh, pos: Vector3, size: Vector3) -> void:
	if shape.resource_path.begins_with("res://flora/"):
		var kind:=shape.resource_path.get_file().get_basename()
		ecology.instances[kind]=int(ecology.instances.get(kind,0))+1
	var obj := mesh(self,shape,pos,Color("77746c"))
	obj.add_to_group("rocks")
	obj.scale = size
	obj.material_override = karst.model_material if shape.resource_path.begins_with("res://flora/") else karst.material
	obj.create_convex_collision(true,false)

# Speed pass: tree_sites is append-only, so a 16 m grid indexes each site (into every cell its radius plus
# the largest clearance asked for reaches) as it is first needed; a query reads only its own cell.
const SITE_CELL := 16.0
const MAX_CLEARANCE := 16.0
var site_grid := {}
var sites_indexed := 0

func tree_clearance(pos: Vector3, clearance: float) -> bool:
	while sites_indexed < tree_sites.size():
		var site: Vector3 = tree_sites[sites_indexed]
		var reach := ceili((site.y+MAX_CLEARANCE)/SITE_CELL)
		var cx := floori(site.x/SITE_CELL)
		var cz := floori(site.z/SITE_CELL)
		for dz in range(-reach, reach+1):
			for dx in range(-reach, reach+1):
				var key := Vector2i(cx+dx, cz+dz)
				if not site_grid.has(key):
					site_grid[key] = PackedVector3Array()
				site_grid[key].append(site)
		sites_indexed += 1
	var horizontal := Vector2(pos.x,pos.z)
	var near: PackedVector3Array = site_grid.get(Vector2i(floori(pos.x/SITE_CELL), floori(pos.z/SITE_CELL)), PackedVector3Array())
	for site in near:
		if horizontal.distance_squared_to(Vector2(site.x,site.z)) < pow(maxf(clearance,site.y),2.0):
			return false
	return true

func add_understory(grove: Array[Vector3]) -> void:
	var thickets := grove + [axis*43.0+side*34.0, -axis*36.0+side*26.0, -axis*14.0-side*39.0, axis*61.0-side*23.0]
	for center in thickets:
		for i in range(30):
			var spot: Vector3 = center + Vector3(rng.randf_range(-10.0,10.0),0,rng.randf_range(-10.0,10.0))
			if not vegetation_ground(spot) or not tree_clearance(spot,1.9):
				continue
			if i % 4 == 0 and tree_clearance(spot,3.7):
				add_tree(spot,rng.randf_range(6.5,10.0),false,1)
			else:
				add_tree(spot,rng.randf_range(2.4,4.7),false,2 if swamp_weight(spot) > 0.04 else 0)
	for i in range(185):
		var spot := Vector3(rng.randf_range(-195,195),0,rng.randf_range(-195,195))
		if i < 45:
			spot = thickets[i%thickets.size()] + Vector3(rng.randf_range(-15,15),0,rng.randf_range(-15,15))
		elif i < 88 and not ridges.is_empty():
			var ridge := ridges[i%ridges.size()]
			spot = Vector3(ridge.x,0,ridge.z)+axis*rng.randf_range(-23,23)+side*rng.randf_range(-2,15)
		if not vegetation_ground(spot) or not tree_clearance(spot,1.05):
			continue
		spot.y = elevation(spot)
		bushes.append(spot)
		place_flora(variant(["Windbreak Scrub","Gap Candlewood","Nursewood Shoots","Stone Heather"][habitat_at(spot)]),Transform3D(Basis(Vector3.UP,rng.randf()*TAU),spot),72.0)

func place_flora(species: String, pose: Transform3D, reach := 200.0) -> MeshInstance3D:
	if ecology.colors.has(species): ecology.record_glow(species,pose.origin)
	ecology.instances[species]=int(ecology.instances.get(species,0))+1
	var model := MeshInstance3D.new()
	model.mesh = flora[species]
	model.transform = pose
	nature.fade(model, reach-8.0, reach)  # cohesion pass: dithered out, never a pop
	add_child(model)
	if flora.has(species+" distant"):
		# World update: every tree is also drawn far away as merged crown blobs (build_far_forest).
		var far_cell := Vector3i(floori(pose.origin.x/FAR_CELL), floori(pose.origin.z/FAR_CELL), 0)
		if not far_crowns.has(far_cell): far_crowns[far_cell] = []
		far_crowns[far_cell].append([pose, species])
		reach = maxf(reach, FAR_BEGIN+12.0)
		var distant := MeshInstance3D.new()
		distant.mesh = flora[species+" distant"]
		distant.transform = pose
		# Swap to the coarse leaves only well beyond leaf-reading distance (the swap is measured to the
		# whole tree, so it used to happen right beside you up in a neighbouring crown). Both versions cast
		# shadows so shadows don't blink at the swap, and a 2 m margin stops flicker at the threshold.
		# v9 (owner: trees flicker walking past): a later swap (never nearer than 26 m), so a crown never changes
		# shape in one frame. Cohesion pass: the coarse model is there whole from the start of the swap and the
		# detailed one dissolves away over it in 6 m (our own dither: the engine's fade went through the
		# transparent pass and made trunks flicker and look see-through), so the crown never opens holes; the
		# distant model dissolves into its impostor the same way.
		var detail_distance := 44.0 if species in habitat_trees else clampf(36.0*pose.basis.y.length(),26.0,46.0)
		nature.fade(model, detail_distance-6.0, detail_distance)
		nature.fade(distant, far_distance, far_distance+10.0, detail_distance-6.01, detail_distance-6.0)
		add_child(distant)
		tree_far_meshes.append(distant)
		# World update (speed): the tree's shadow always comes from the coarse model, drawn into the shadow
		# map only, so the detailed leaves never go through the shadow pass and the shadow never changes at
		# the swap.
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Speed pass: shadow casters are batched per species and 64 m cell (flush_tree_casters).
		var caster_key := [species, Vector2i(floori(pose.origin.x/64.0), floori(pose.origin.z/64.0))]
		if not tree_casters.has(caster_key): tree_casters[caster_key] = []
		tree_casters[caster_key].append(pose)
	return model

func build_rainforest(groves: Array[Vector3]) -> void:
	# Offset the belts from the crash-to-radio path so there is always a clear way through.
	for center in groves:
		for i in range(46):
			var pos := center+axis*rng.randf_range(-22,25)+side*rng.randf_range(-14,15)
			if not vegetation_ground(pos) or absf(pos.dot(side))<6.5 or not tree_clearance(pos,5.8):
				continue
			if i%3==0:
				add_tree(pos,rng.randf_range(20,31),false,11+rng.randi()%12 if i%4!=0 else i%2)
			else:
				var variant:=i%4
				add_tree(pos,[15,19,8,9][variant]*rng.randf_range(.88,1.18),false,3+variant)
		for i in range(84):
			var pos := center+axis*rng.randf_range(-23,26)+side*rng.randf_range(-16,17)
			if not vegetation_ground(pos):
				continue
			pos.y = ground_surface_height(pos)-.055
			var kind := habitat_plant(pos,habitat_at(pos),i)
			if glowing_hollow(pos) and i%11 == 0:
				kind = "Lantern Shelves"
			elif glowing_hollow(pos) and i%5 == 0:
				kind = "Amethyst Rosette"
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(0.64,1.18))
			place_flora(kind,Transform3D(basis,pos),68)
			if kind == "Tide Fern":
				bushes.append(pos)

# ---- Dense jungle patches (ForestStudy grove as the reference) ----
# How many patches, how big, and how lush all vary per seed. Trees are layered (giants, a joined
# mid canopy, palms at the edges, saplings in the gaps) over a thick floor with natural trails.
func build_jungle(groves: Array[Vector3]) -> void:
	var lushness := rng.randf()
	var wanted := int(round(lerpf(1.0,7.0,lushness*lushness)))+(1 if rng.randf()<0.3 else 0)
	var keep_clear: Array[Vector3] = [Vector3.ZERO,field,tree,cave,radio,dock,side*18.0+axis*3.0]
	keep_clear.append_array(groves)
	var tries := 0
	while jungles.size() < wanted and tries < 80:
		tries += 1
		var angle := rng.randf()*TAU
		var center := Vector3(cos(angle),0,sin(angle))*rng.randf_range(30.0,165.0)
		var radius := rng.randf_range(15.0,lerpf(26.0,46.0,lushness))
		if coast_depth(center)<radius*.7+6 or swamp_weight(center) > 0.1 or reserved_lowland(center):
			continue
		if keep_clear.any(func(p: Vector3) -> bool: return Vector2(p.x-center.x,p.z-center.z).length() < radius*1.2+12.0):
			continue
		if jungles.any(func(j: Vector4) -> bool: return Vector2(j.x-center.x,j.z-center.z).length() < (j.w+radius)*0.6):
			continue
		jungles.append(Vector4(center.x,rng.randf()*TAU,center.z,radius))
	var plants := {}
	for patch in jungles:
		grow_jungle(patch,plants)
	for i in range(400):
		var pos:=axis*rng.randf_range(-160,160)+side*rng.randf_range(-142,142)
		var group:=MEADOW
		if i%3==0:
			var n:=i/3%swamps.size()
			var a:=rng.randf()*TAU
			pos=swamps[n]+Vector3(cos(a)*basin_sizes[n].x,0,sin(a)*basin_sizes[n].y)*rng.randf_range(.95,1.18)
			group=MARGIN
		elif i%3==1:
			group=UNDERGROWTH
			var center: Vector3=groves[i%groves.size()]
			pos=center+axis*rng.randf_range(-15,15)+side*rng.randf_range(-15,15)
		if coast_depth(pos)<5: continue
		for k in range(5):
			var p:=pos+Vector3(rng.randf_range(-2,2),0,rng.randf_range(-2,2))
			if absf(p.dot(side))<6 or near_jungle_bridge(p,4) or ground_grade(p)>.65: continue
			p.y=ground_surface_height(p)-.035
			add_jungle_plant(plants,group[(i/3)%group.size()],Transform3D(Basis(Vector3.UP,rng.randf()*TAU),p))
	# Compose the view along the crash trail and the edges of the open battery route.
	for i in range(144):
		var along:=rng.randf_range(-14,24) if i<64 else rng.randf_range(-SHORE_RADIUS+12,113)
		var across:=rng.randf_range(5.5,13.0)*(1 if i%2==0 else -1)
		var pos:=axis*along+side*across
		if pos.distance_to(cave)<9 or pos.distance_to(tree)<11 or near_jungle_bridge(pos,6): continue
		pos.y=ground_surface_height(pos)-.04
		var kind: String=UNDERGROWTH[i%5] if i<64 else MEADOW[i%4]
		add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU),pos))
	batch_jungle_plants(plants)

func jungle_point(patch: Vector4) -> Vector3:
	var a := rng.randf()*TAU
	var reach := sqrt(rng.randf())*jungle_reach(patch,a)
	return Vector3(patch.x+cos(a)*reach,0,patch.z+sin(a)*reach)

# Irregular outline so patches read as natural growth, not circles.
func jungle_reach(patch: Vector4, a: float) -> float:
	return patch.w*(0.86+0.2*sin(3.0*a+patch.y)+0.1*sin(5.0*a+patch.y*1.7))

# 0 at the centre, 1 at the outline.
func jungle_depth(pos: Vector3, patch: Vector4) -> float:
	var offset := Vector2(pos.x-patch.x,pos.z-patch.z)
	return offset.length()/jungle_reach(patch,offset.angle())

func trail_distance(pos: Vector3, trails: Array) -> float:
	var best := INF
	for trail in trails:
		var rel: Vector3 = pos-trail[0]
		var u := rel.dot(trail[1])
		var expected: float = trail[3]*sin(u*trail[4]+trail[5])
		best = minf(best,absf(rel.dot(trail[2])-expected))
	return best

func near_jungle_bridge(pos: Vector3, reach: float) -> bool:
	for span in jungle_bridges:
		var a := Vector2(span[0].x,span[0].z)
		var b := Vector2(span[1].x,span[1].z)
		var p := Vector2(pos.x,pos.z)
		var t := clampf((p-a).dot(b-a)/(b-a).length_squared(),0.0,1.0)
		if p.distance_to(a.lerp(b,t)) < reach:
			return true
	return false

# How deep under the joined jungle roof a point is. Only counts below the canopy, not on top of it.
func canopy_cover(pos: Vector3) -> float:
	if pos.y-elevation(pos) > 12.0:
		return 0.0
	var amount := regional_cover(pos)*smoothstep(6,28,coast_depth(pos)) if pos.dot(axis)>150 else 0.0
	for patch in jungles:
		if Vector2(pos.x-patch.x,pos.z-patch.z).length() < patch.w*1.3:
			amount = maxf(amount,1.0-smoothstep(0.55,0.95,jungle_depth(pos,patch)))
	return amount

func jungle_ground(pos: Vector3) -> bool:
	return vegetation_ground(pos) and absf(pos.dot(side)) > 6.5 and pos.distance_to(Vector3.ZERO) > 14.0

func grow_jungle(patch: Vector4, plants: Dictionary) -> void:
	var center := Vector3(patch.x,0,patch.z)
	var radius := patch.w
	var trails: Array = []
	for i in range(1 if rng.randf() < 0.55 else 2):
		var along := Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)
		trails.append([center+along.cross(Vector3.UP)*rng.randf_range(-radius,radius)*0.3,along,along.cross(Vector3.UP),rng.randf_range(2.0,6.0),rng.randf_range(0.05,0.13),rng.randf()*TAU])
	jungle_trails.append_array(trails)
	# Walkable crossings first, so the rest of the patch grows around them.
	var bridges := rng.randi_range(1,2) if radius > 24.0 else (1 if rng.randf() < 0.6 else 0)
	for b in range(bridges):
		for attempt in range(40):
			var a := jungle_point(patch)
			var dir := Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)
			var far := a+dir*rng.randf_range(15.0,19.0)
			if jungle_depth(a,patch) > 0.85 or jungle_depth(far,patch) > 0.85 or not jungle_ground(a) or not jungle_ground(far):
				continue
			# Level ground at both ends keeps the trunk walkable rather than a ramp.
			if absf(elevation(a)-elevation(far)) > 1.6 or ground_grade(a) > 0.55 or ground_grade(far) > 0.55:
				continue
			if trail_distance(a,trails) < 4.0 or trail_distance(far,trails) < 4.0:
				continue
			if range(6).any(func(k: int) -> bool: return near_jungle_bridge(a.lerp(far,k/5.0),7.0)):
				continue
			if not tree_clearance(a,7.0) or not tree_clearance(far,7.0):
				continue
			# Nothing already standing (e.g. an older grove) may reach into the span.
			if not range(1,6).all(func(k: int) -> bool: return tree_clearance(a.lerp(far,k/6.0),7.5)):
				continue
			var before := perches.size()
			if not add_tree(a,rng.randf_range(24.0,28.0),false,0,dir) or perches.size() == before:
				continue
			var first: TreePerch = perches.back()
			if add_tree(far,rng.randf_range(24.0,28.0),false,0,-dir) and perches.size() == before+2:
				var second: TreePerch = perches.back()
				if not crossing_clear(first.higher.seat,second.higher.seat):
					continue  # the giants stay; only the bridge is skipped
				add_crossing(first.higher.seat,second.higher.seat)
				jungle_bridges.append([first.higher.seat,second.higher.seat])
				break
	# Layered trees, packed so the mid canopy closes overhead.
	var crowns: Array[Vector4] = []
	for i in range(int(PI*radius*radius/7.0)):
		var pos := jungle_point(patch)
		var depth := jungle_depth(pos,patch)
		if rng.randf() < smoothstep(0.72,1.0,depth) or not jungle_ground(pos) or trail_distance(pos,trails) < 2.6 or near_jungle_bridge(pos,4.5):
			continue
		var roll := rng.randf()
		var height := 0.0
		if roll < 0.08 and depth < 0.75 and tree_clearance(pos,6.5) and not near_jungle_bridge(pos,9.5):
			height = rng.randf_range(21.0,29.0)
			if not add_tree(pos,height):
				continue
		elif roll < 0.6 and tree_clearance(pos,3.6) and not near_jungle_bridge(pos,6.5):
			height = rng.randf_range(10.0,17.0)
			if not add_tree(pos,height,false,3+i%2 if i%3!=0 else rng.randi()%2):
				continue
		elif roll < 0.7 and depth > 0.5 and tree_clearance(pos,6.8):
			add_jungle_tree("Arch Palm",pos,rng.randf_range(6.8,10.0),6.8)
			continue
		elif tree_clearance(pos,1.6):
			if i%3==0:
				add_jungle_tree("Young Shelfwood",pos,rng.randf_range(3.4,4.8),1.4)
			else:
				pos.y=ground_surface_height(pos)
				add_jungle_plant(plants,variant("Gap Candlewood" if i%2 else "Nursewood Shoots"),Transform3D(Basis(Vector3.UP,rng.randf()*TAU),pos))
			continue
		else:
			continue
		crowns.append(Vector4(pos.x,elevation(pos),pos.z,height))
	# Vines draped between neighbouring crowns.
	for c in crowns:
		if rng.randf() > 0.45:
			continue
		for other in crowns:
			var gap := Vector2(other.x-c.x,other.z-c.z).length()
			if gap < 4.0 or gap > 11.0:
				continue
			var a := Vector3(c.x,c.y+c.w*rng.randf_range(0.5,0.62),c.z)
			var b := Vector3(other.x,other.y+other.w*rng.randf_range(0.5,0.62),other.z)
			a += (b-a).normalized()*1.2
			b -= (b-a).normalized()*1.2
			var span := b-a
			add_jungle_plant(plants,"Curtain Vine",Transform3D(Basis(span/6.0,Vector3.UP,span.cross(Vector3.UP).normalized()),a))
			break
	# Floor: dense, with only creepers on the trails.
	var trunks: Array[Vector3] = []
	for site in tree_sites:
		if Vector2(site.x-center.x,site.z-center.z).length() < radius*1.35+4.0:
			trunks.append(site)
	for i in range(int(PI*radius*radius/2.6)):
		var pos := jungle_point(patch)
		if rng.randf() < smoothstep(0.75,1.05,jungle_depth(pos,patch)) or not jungle_ground(pos):
			continue
		var kind := "Creeper Mat"
		if trail_distance(pos,trails) < 2.3:
			if rng.randf() > 0.28:
				continue
			kind = ["Creeper Mat","Forest Carpet","Shield Runner"][i%3]
		else:
			kind = habitat_plant(pos,habitat_at(pos),i)
			if glowing_hollow(pos) and i%7==0:
				kind = ["Amethyst Rosette","Lantern Shelves","Lantern Orchid"][i%3]
		if kind != "Creeper Mat" and trunks.any(func(t: Vector3) -> bool: return Vector2(t.x-pos.x,t.z-pos.z).length() < 1.15):
			continue
		pos.y = elevation(pos)
		var size := rng.randf_range(0.7,1.2)
		add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),pos))
		if kind in ["Elephant Ear","Tide Fern"]:
			bushes.append(pos)

# Sweep a player-sized capsule along the planned crossing; any branch in the way rejects it.
# Follows the trunk's own sway (see bridge_point in the crossing model) between the two seats.
func crossing_clear(start: Vector3, end: Vector3, lift := 0.72) -> bool:
	var space := get_world_3d().direct_space_state
	var body_shape := CapsuleShape3D.new()
	body_shape.radius = 0.36
	body_shape.height = 1.15
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body_shape
	query.collision_mask = 1
	var across := (end-start).cross(Vector3.UP).normalized()
	# Every 0.3 m, so a thin branch can't slip between samples.
	var samples := maxi(13,ceili(start.distance_to(end)*0.76/0.3))
	for k in range(samples+1):
		var t := lerpf(0.12,0.88,float(k)/samples)
		var path := start.lerp(end,t)+across*0.55*sin(t*TAU)+Vector3.UP*(0.85*sin(t*TAU)+lift)
		query.transform = Transform3D(Basis.IDENTITY,path)
		if not space.intersect_shape(query,1).is_empty():
			return false
	return true

# Saplings and palms: rooted like the big trees, solid trunks, but too small or smooth to climb.
func add_jungle_tree(kind: String, pos: Vector3, height: float, site_radius: float) -> void:
	if on_ridge_path(pos) or on_forest_walk(pos) or karst.in_rock(pos,1.0): return
	if freshwater_distance(pos) < 4.5: return  # World v7: no trunks in the water
	pos.y = elevation(pos)
	var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*height/(4.6 if kind == "Young Shelfwood" else 8.4))
	var planted := rooted_height(kind,basis,pos)
	if pos.y-planted > 0.8:
		return
	pos.y = planted
	tree_sites.append(Vector3(pos.x,site_radius,pos.z))
	var pose := Transform3D(basis,pos)
	place_flora(kind,pose,95.0 if kind == "Arch Palm" else 70.0)
	if not trunk_shapes.has(kind):
		var woody := ArrayMesh.new()
		woody.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,flora[kind].surface_get_arrays(0))
		trunk_shapes[kind] = woody.create_trimesh_shape()
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	hit.shape = trunk_shapes[kind]
	body.add_child(hit)
	body.transform = pose
	add_child(body)
	if kind == "Arch Palm" and height >= LOWEST_CLIMBABLE_TREE:
		body.set_meta("climbable",true)
		palm_perch(pose,pos,body)

# Palms have no walkable limbs: one fork up in the crown, reached by climbing the leaning trunk on its side.
func palm_perch(pose: Transform3D, pos: Vector3, trunk_body: StaticBody3D, kind := "Arch Palm") -> void:
	var skel: Dictionary = skeletons[kind]
	var site := TreePerch.new()
	site.trunk = pos
	site.pose = pose
	site.kind = kind
	var s := pose.basis.x.length()
	site.reach = float(skel.crownReach)*s+1.0
	var top_local := sk_point(skel.trunk[skel.trunk.size()-1])
	var lean := pose.basis*Vector3(top_local.x,0,top_local.z)
	site.heading = lean.normalized() if lean.length() > 0.05 else Vector3.FORWARD
	site.approach = site.heading.rotated(Vector3.UP,PI*0.5)
	site.seat = pose*top_local+Vector3.UP*0.12
	site.climb_anchor = trunk_point(site,site.seat.y-0.35,site.approach)
	site.step_off = site.climb_anchor
	site.width = float(skel.trunkRadii[0])*s
	site.base = pos+site.approach*(site.width+0.55)
	site.base.y = ground_surface_height(site.base)
	site.pad = box(site.seat-Vector3.UP*0.06,Vector3(1.5,0.1,1.5),Color.BLACK)
	site.pad.get_child(0).hide()
	site.pad.set_meta("climbable",true)
	site.wood.append_array([site.pad.get_rid(),trunk_body.get_rid()])
	perches.append(site)

# Points up the trunk on one side, about every 1.5 m, so climbs follow a bending or leaning trunk.
func trunk_line(site: TreePerch, from_y: float, to_y: float, side_dir: Vector3) -> PackedVector3Array:
	var line := PackedVector3Array()
	var steps := maxi(1,ceili(absf(to_y-from_y)/1.5))
	for k in range(1,steps):
		line.append(trunk_point(site,lerpf(from_y,to_y,float(k)/steps),side_dir))
	return line

func shrub_space(kind: String, cell: Vector2i, p: Vector3) -> bool:
	for x in range(-1,2):
		for z in range(-1,2):
			var key := [cell+Vector2i(x,z),kind]
			for existing: Vector3 in shrub_neighbors.get(key,[]):
				if existing.distance_squared_to(p)<10.24: return false
	return true

func add_jungle_plant(plants: Dictionary, kind: String, pose: Transform3D) -> void:
	if karst.in_rock(pose.origin):
		return
	# World v7 (owner, round 5): ground plants obey the spawn rules (soft edges between communities).
	if spawn_rules.rule_for(kind).size() > 0 and rng.randf() > spawn_rules.fitness(kind, pose.origin):
		return
	var base := kind.trim_suffix(" - spreading")
	if base in SHRUBS:
		var cell := Vector2i(floori(pose.origin.x/4.0),floori(pose.origin.z/4.0))
		if not shrub_space(kind,cell,pose.origin):
			kind=base+" - spreading" if kind==base else base
			if not shrub_space(kind,cell,pose.origin): return
		var neighbors := [cell,kind]
		if not shrub_neighbors.has(neighbors): shrub_neighbors[neighbors]=[]
		shrub_neighbors[neighbors].append(pose.origin)
	if ecology.colors.has(kind): ecology.record_glow(kind,pose.origin)
	if flora.has(kind): ecology.instances[kind]=int(ecology.instances.get(kind,0))+1
	if flora.has(kind+" distant") and flora[kind].get_aabb().size.y*pose.basis.y.length() > 4.0:
		var far_cell := Vector3i(floori(pose.origin.x/FAR_CELL), floori(pose.origin.z/FAR_CELL), 1)
		if not far_crowns.has(far_cell): far_crowns[far_cell] = []
		far_crowns[far_cell].append([pose, kind])
	if trails.on(pose.origin) and pose.origin.y-ground_surface_height(pose.origin) < 1.2:
		return  # worn bare (after the draws above, so planting elsewhere is unchanged)
	var cell := plant_cell(kind)
	var key := [kind,Vector2i(floori(pose.origin.x/cell),floori(pose.origin.z/cell))]  # speed pass: 56 m batches (were 28 m: about 70,000 tiny MultiMeshes)
	if not plants.has(key):
		plants[key] = []
	plants[key].append(pose)
	if kind == "Fallen Trunk Crossing":
		fallen_trunks.append([pose*Vector3(-7.6, 0.0, 0.0), pose*Vector3(6.0, 0.0, 0.0), 1.2*pose.basis.z.length()+1.2])

# v9 pop-in fix: batch cell size. A species with a distant version swaps near/far per batch, so it batches
# in 24 m cells (a whole 56 m cell used to swap at once, trees beside the player included).
func plant_cell(kind: String) -> float:
	return 24.0 if flora.has(kind+" distant") else 56.0

# One MultiMesh per species per cell keeps thousands of floor plants to a few draw calls.
# v9 pop-in fix: each batch sits at its cell's centre and reaches the species' distance plus the cell's half
# diagonal, so no plant vanishes nearer than its reach; batches fade out (dithered) instead of popping.
func batch_jungle_plants(plants: Dictionary) -> void:
	const REACH := {"Elephant Ear":78.0,"Creeper Mat":48.0,"Tide Fern":72.0,"Amethyst Rosette":60.0,"Lantern Shelves":64.0,"Lantern Orchid":64.0,"Curtain Vine":60.0,
		"Ledge Bromeliad":42.0,"Branch Rosette":42.0,"Cup Bromeliad":42.0,"Hanging Moss Strands":48.0,"Liana Loop":48.0,  # v9: branch overgrowth (thousands) drawn nearer
		"Round Boulder A":150.0,"Round Boulder B":110.0,"Round Boulder C":170.0,"Flat Slab":110.0,"Pebble Scatter":34.0,"Cobble Cluster":45.0,
		"Meadow Tuft":44.0,"Tall Tuft":48.0,"Lush Grass Patch":42.0,"Leaf Mound":44.0}  # Verdant: stones carry far, grass tufts (many) drawn nearer
	var far_groups := {}  # [species, 3 x 3 cells] -> [poses, tints, height of the first cell, tall?, the cell's half diagonal]
	for key in plants:
		var poses: Array = plants[key]
		var cell := plant_cell(key[0])
		var center := Vector3((key[1].x+0.5)*cell, poses[0].origin.y, (key[1].y+0.5)*cell)
		var half_diagonal := cell*0.7071
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true  # v9: each plant a little lighter or darker, warmer or cooler (no two the same)
		batch.mesh = flora[key[0]]
		batch.instance_count = poses.size()
		for i in range(poses.size()):
			var local: Transform3D=poses[i]
			local.origin-=center
			batch.set_instance_transform(i,local)
			var h1 := fposmod(sin(poses[i].origin.x*12.9898+poses[i].origin.z*78.233)*43758.5453, 1.0)
			var h2 := fposmod(sin(poses[i].origin.x*39.346+poses[i].origin.z*11.135)*24634.6345, 1.0)
			var v := 0.86+0.24*h1
			batch.set_instance_color(i,Color(v*(1.0+0.05*(h2-0.5)),v,v*(1.0-0.06*(h2-0.5))))
		var chunk := MultiMeshInstance3D.new()
		chunk.multimesh = batch
		chunk.position = center
		# Cohesion pass: each plant fades by its own distance with the shared dither (world/nature.gd); the
		# reach gets half the cell's half diagonal, about what the whole-cell distances gave on average.
		chunk.set_meta("reach", REACH.get(key[0],62.0))  # speed pass: scaled per preset (set_plant_detail)
		chunk.set_meta("cell", half_diagonal*0.5)
		chunk.set_meta("spread", half_diagonal)
		plant_chunks.append(chunk)
		var end: float = REACH.get(key[0],62.0)*plant_share+half_diagonal*0.5
		nature.fade(chunk, end-10.0, end)
		if key[0] in ["Creeper Mat","Lantern Orchid","Curtain Vine","Pebble Scatter","Cobble Cluster","Meadow Tuft","Lush Grass Patch","Leaf Mound"]:
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if flora.has(key[0]+" distant"):
			# Speed: the distant models (they cast no shadow) are batched over 3 x 3 cells, a third of the draw calls.
			# Each plant still fades in and out at its own distance (world/nature.gd), so what is drawn is the same.
			var group_key := [key[0], Vector2i(floori(key[1].x/3.0), floori(key[1].y/3.0))]
			if not far_groups.has(group_key):
				far_groups[group_key] = [[], [], center.y, batch.mesh.get_aabb().size.y > 4, half_diagonal]
			for i in poses.size():
				far_groups[group_key][0].append(poses[i])
				far_groups[group_key][1].append(batch.get_instance_color(i))  # the near model's tint: no colour shift at the swap
			# v9 pop-in fix: the near models hand over 26 m out, cross-faded; cohesion pass: per plant, dithered.
			chunk.set_meta("swap", true)
			nature.fade(chunk, 20.0, 26.0)
		add_child(chunk)
	for group_key in far_groups:
		var group: Array = far_groups[group_key]
		var cell := plant_cell(group_key[0])*3.0
		var center := Vector3((group_key[1].x+0.5)*cell, group[2], (group_key[1].y+0.5)*cell)
		var reduced := MultiMesh.new()
		reduced.transform_format = MultiMesh.TRANSFORM_3D
		reduced.use_colors = true
		reduced.mesh = flora[group_key[0]+" distant"]
		reduced.instance_count = group[0].size()
		for i in group[0].size():
			var t: Transform3D = group[0][i]
			t.origin -= center
			reduced.set_instance_transform(i, t)
			reduced.set_instance_color(i, group[1][i])
		var far := MultiMeshInstance3D.new()
		far.multimesh = reduced
		far.position = center
		var far_end: float = (FILLER_BEGIN+12.0 if group[3] else 72.0)+group[4]*0.5  # (the plant's cell, as before)
		nature.fade(far, far_end-10.0, far_end, 19.99, 20.0)
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(far)

func on_cliff_approach(pos: Vector3) -> bool:
	for ridge in ridges:
		var offset := pos - Vector3(ridge.x,0,ridge.z)
		if absf(offset.dot(axis)) < 3.6 and offset.dot(side) > -4.0 and offset.dot(side) < 60.0:
			return true
	return false

func vegetation_ground(pos: Vector3) -> bool:
	return (not reserved_lowland(pos) and not on_cliff_approach(pos) and coast_depth(pos)>2 and absf(pos.dot(side)) > 3.7
		and pos.distance_to(tree) > 7.5 and pos.distance_to(field) > 8.0
		and pos.distance_to(cave) > 7.6 and pos.distance_to(radio) > 5.0
		and swamp_weight(pos) < 0.52 and ground_grade(pos) < 0.69 and not karst.in_rock(pos))

func ground_surface_height(p: Vector3) -> float:
	var tile = height_tiles.get(Vector2i(floori(p.x/128),floori(p.z/128)))  # one lookup (2 million calls a build)
	if tile == null: return elevation(p)
	var heights: PackedFloat32Array = tile
	var x := fposmod(p.x,128.0)*.5
	var z := fposmod(p.z,128.0)*.5
	var i := mini(63,floori(z))*65+mini(63,floori(x))
	var u := x-floorf(x)
	var v := z-floorf(z)
	if u+v<1: return heights[i]*(1-u-v)+heights[i+1]*u+heights[i+65]*v
	return heights[i+66]*(u+v-1)+heights[i+1]*(1-v)+heights[i+65]*(1-u)

func rooted_height(kind: String, basis: Basis, pos: Vector3) -> float:
	if not root_contacts.has(kind):
		var contacts := PackedVector3Array()
		var wood: PackedVector3Array = flora[kind].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in wood:
			if vertex.y <= 0.10:
				contacts.append(vertex)
		root_contacts[kind] = contacts
	var y := ground_surface_height(pos)
	for contact in root_contacts[kind]:
		var offset: Vector3 = basis*contact
		y = minf(y,ground_surface_height(pos+offset)-offset.y)
	return y-0.08

# facing: for a Shelfwood that anchors a jungle crossing, turn its crown opening and high perch that way.
func add_tree(pos: Vector3, height: float, landmark := false, species := 0, facing := Vector3.ZERO) -> bool:
	pos.y = 0.0
	var kind: String = tree_kinds()[species]
	if kind=="Crest Palm" and not tree_clearance(pos,6.8): return false
	var native_height: float = [29.0,18.0,13.0,15.0,19.0,8.0,9.0,11.0,14.0,24.0,10.0][species] if species<11 else float(skeletons[kind].height)
	if not landmark and facing==Vector3.ZERO and pos.distance_to(side*18+axis*3)>1 and on_forest_walk(pos): return false
	if not landmark and facing==Vector3.ZERO and on_ridge_path(pos,5):return false
	if not landmark and karst.in_rock(pos,1.5): return false
	if not landmark and facing==Vector3.ZERO and trails.on(pos,1.6): return false
	if not landmark and kind != "Stilt Mangrove" and freshwater_distance(pos) < 4.5: return false  # World v7: no trunks standing in rivers or lakes
	if kind == "Stilt Mangrove" and (gen.water_kind_at(pos) == gen.RIVER or gen.water_level_at(pos)-gen.height_at(pos) > 1.0): return false  # stilt roots wade in shallow marsh and lake edges, not rivers
	var scale_factor := height/native_height
	var roots := (3.0 if species==2 else 8.5)*scale_factor
	var first_tree := side*18.0+axis*3.0
	if pos != first_tree and pos.distance_to(first_tree) < 9.0: return false
	var on_span := pos != first_tree and pos.distance_to(Geometry3D.get_closest_point_to_segment(pos,first_tree,tree)) < maxf(3.8,scale_factor*(13.0 if height>17.0 else 4.0))
	if not landmark and (pos.distance_to(field+side*3.0)<17.0 or on_span or pos.distance_to(cave)<roots+6.0 or pos.distance_to(tree)<roots+6.0 or (pos.dot(axis)<150 and absf(pos.dot(side))<roots+2.0) or pos.distance_to(radio)<roots+4.0):
		return false
	pos.y = elevation(pos)
	var rotation_basis := Basis(Vector3.UP,rng.randf()*TAU)
	if kind.begins_with("Ravine Sailwood") and freshwater_distance(pos)<25:
		var flow := clampf((pos-lake_outlet).dot(outlet_direction),0,outlet_length)
		var bank_dir := outlet_point(flow)-pos
		rotation_basis=Basis(Vector3.UP,atan2(-bank_dir.z,bank_dir.x))
	if landmark or Vector2(pos.x-first_tree.x,pos.z-first_tree.z).length()<0.1:
		var exit_dir := (first_tree-tree).normalized() if landmark else (tree-first_tree).normalized()
		rotation_basis = align_crossing_tree(exit_dir)
	elif facing != Vector3.ZERO:
		rotation_basis = align_crossing_tree(facing)
	var model_basis := rotation_basis.scaled(Vector3.ONE*scale_factor)
	var planting_height := rooted_height(kind,model_basis,pos)
	if not landmark and pos.distance_to(first_tree)>4.0 and pos.y-planting_height>minf(2.4,height*0.16):
		return false
	if story != null and story.blocks_walkway(root_contacts[kind],Transform3D(model_basis,pos)):
		return false
	pos.y = planting_height
	tree_sites.append(Vector3(pos.x,6.8 if kind=="Crest Palm" else 6.2 if height > 20.0 else (3.1 if height >= LOWEST_CLIMBABLE_TREE else 1.70),pos.z))
	var pose := Transform3D(model_basis,pos)
	place_flora(kind,pose,215.0 if species>=11 else clampf(height*8.0,47.0,260.0))
	# Share the actual woody surface for trunk, buttress, and aerial-root collisions.
	if not trunk_shapes.has(kind) and kind in NEW_TREES+NEW_FILLERS:
		trunk_shapes[kind] = skeleton_collision(kind)
	if not trunk_shapes.has(kind):
		var woody := ArrayMesh.new()
		woody.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,flora[kind].surface_get_arrays(0))
		trunk_shapes[kind] = woody.create_trimesh_shape()
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	hit.shape = trunk_shapes[kind]
	body.add_child(hit)
	body.transform = pose
	add_child(body)
	if kind in ["Crest Palm","Salt Palm"] and height >= LOWEST_CLIMBABLE_TREE:
		body.set_meta("climbable",true)
		palm_perch(pose,pos,body,kind)
	elif height >= LOWEST_CLIMBABLE_TREE and skeletons.has(kind) and not skeletons[kind].branches.is_empty():
		var heading := axis if landmark else rotation_basis.x
		var anchored := landmark or facing != Vector3.ZERO or pos.distance_to(first_tree)<3.0
		if pos.distance_to(first_tree)<3.0:
			heading = (tree-first_tree).normalized()
		elif facing != Vector3.ZERO:
			heading = facing
		var width := (float(skeletons[kind].trunkRadii[0]) if species>=3 else (1.85 if species==0 else 1.45))*scale_factor
		add_tree_perches(pos,height,width,heading,rotation_basis.x*(0.9*scale_factor),landmark,pose,kind,anchored)
		var footing := StaticBody3D.new()
		var footing_hit := CollisionShape3D.new()
		footing_hit.shape = footing_shape(kind)
		footing.add_child(footing_hit)
		footing.transform = pose
		footing.set_meta("climbable",true)
		add_child(footing)
		body.set_meta("climbable",true)
		var root: TreePerch = landmark_perch if landmark else perches.back()
		for fork: TreePerch in [root,root.higher]:
			fork.wood.append_array([footing.get_rid(),body.get_rid()])
	return true

# Invisible flat strips along the tops of the main branches (from the trunk to the outer fork).
# Their tips and all side twigs keep only round bark collision, so thin wood stays awkward to walk.
func footing_shape(kind: String) -> ConcavePolygonShape3D:
	if footing_shapes.has(kind):
		return footing_shapes[kind]
	var faces := PackedVector3Array()
	for limb in skeletons[kind].branches:
		for k in range(2):
			var a := sk_point(limb.points[k])
			var b := sk_point(limb.points[k+1])
			var ra: float = limb.radii[k]
			var rb: float = limb.radii[k+1]
			var across := Vector3(b.z-a.z,0,a.x-b.x).normalized()
			var ta := a+Vector3.UP*ra
			var tb := b+Vector3.UP*rb
			faces.append_array([ta-across*ra*1.15,tb-across*rb*1.15,tb+across*rb*1.15,ta-across*ra*1.15,tb+across*rb*1.15,ta+across*ra*1.15])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	footing_shapes[kind] = shape
	return shape

func sk_point(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

# Trunk axis and radius at a world height, read from the skeleton. Returns [centre, radius].
func trunk_at(site: TreePerch, y: float) -> Array:
	var skel: Dictionary = skeletons[site.kind]
	var s := site.pose.basis.x.length()
	var segments: int = skel.trunk.size()-1
	var f: float
	if site.kind in COAST_TREES:
		var local_y := (y-site.pose.origin.y)/s
		var seg := 0
		while seg<segments-1 and local_y>float(skel.trunk[seg+1][1]):
			seg += 1
		f = seg + clampf(inverse_lerp(skel.trunk[seg][1],skel.trunk[seg+1][1],local_y),0,.999)
	else:
		f = clampf((y-site.pose.origin.y)/s/float(skel.height)*segments,0.0,segments-0.001)
	var j := int(f)
	var center := sk_point(skel.trunk[j]).lerp(sk_point(skel.trunk[j+1]),f-j)
	var world := site.pose*center
	world.y = y
	return [world,lerpf(skel.trunkRadii[j],skel.trunkRadii[j+1],f-j)*s]

# A point just off the bark at height y, on the given side of the trunk.
func trunk_point(site: TreePerch, y: float, dir: Vector3) -> Vector3:
	var at := trunk_at(site,y)
	return at[0]+dir*(at[1]+0.49)

# Points around the trunk at one height, so a climb never cuts through the wood.
func trunk_arc(site: TreePerch, y: float, from: Vector3, to: Vector3) -> PackedVector3Array:
	var turn := Vector2(from.x,from.z).angle_to(Vector2(to.x,to.z))
	var steps := maxi(1,ceili(absf(turn)/0.7))
	var route := PackedVector3Array()
	for k in range(steps+1):
		route.append(trunk_point(site,y,from.rotated(Vector3.UP,-turn*k/steps)))
	return route

# Put a fork on one of the model's main branches: the seat is on top of the branch a little way out.
func branch_perch(site: TreePerch, limb: Dictionary, width: float) -> void:
	var s := site.pose.basis.x.length()
	var pts: Array[Vector3] = []
	for p in limb.points:
		pts.append(sk_point(p))
	var trunk_r: float = trunk_at(site,(site.pose*pts[0]).y)[1]/s
	var want := trunk_r+0.9/s
	var seat_local := pts[2]
	var r_local: float = limb.radii[2]
	for k in range(2):
		var da := Vector2(pts[k].x-pts[0].x,pts[k].z-pts[0].z).length()
		var db := Vector2(pts[k+1].x-pts[0].x,pts[k+1].z-pts[0].z).length()
		if db >= want:
			var u := clampf((want-da)/maxf(db-da,0.001),0.0,1.0)
			seat_local = pts[k].lerp(pts[k+1],u)
			r_local = lerpf(limb.radii[k],limb.radii[k+1],u)
			break
	site.seat = site.pose*seat_local+Vector3.UP*(r_local*s+0.03)
	var out := site.pose.basis*(pts[1]-pts[0])
	site.heading = Vector3(out.x,0,out.z).normalized()
	site.width = width
	site.limb_t = limb.t
	# Hidden footpad so arriving at the fork never slips off on a twig.
	if site.pad != null:
		site.wood.erase(site.pad.get_rid())
		site.pad.free()
	site.pad = box(site.seat-Vector3.UP*0.06,Vector3(0.95,0.1,1.1),Color.BLACK)
	site.pad.rotation.y = atan2(site.heading.x,site.heading.z)
	site.pad.get_child(0).hide()
	site.pad.set_meta("climbable",true)
	site.wood.append(site.pad.get_rid())
	site.approach = site.heading.rotated(Vector3.UP,0.8)
	site.climb_anchor = trunk_point(site,site.seat.y+0.05,site.approach)
	site.step_off = trunk_point(site,site.seat.y+0.05,site.heading)
	site.base = site.trunk+site.approach*(width+0.53)
	site.base.y = ground_surface_height(site.base)

func align_crossing_tree(exit_dir: Vector3) -> Basis:
	# Fit the exit through an existing opening in the Shelfwood crown.
	var wood: PackedVector3Array = flora["Shelfwood"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var best := Basis.IDENTITY
	var best_score := -INF
	for i in range(36):
		var basis := Basis(Vector3.UP,TAU*i/36.0)
		var local_dir := basis.inverse()*exit_dir
		var lateral := local_dir.cross(Vector3.UP)
		var seat_center := Vector3(0.9*sin(0.74*3.0),29*0.74,0.47*sin(0.74*5.0))
		var clearance := 8.0
		for vertex in wood:
			var rel := vertex-seat_center
			# The crossing log now reaches the bark, so the opening must be clear from close to the trunk.
			if rel.dot(local_dir)<1.0 or rel.y < -0.7 or rel.y > 3.4:
				continue
			clearance = minf(clearance,absf(rel.dot(lateral)))
		if clearance>best_score:
			best_score = clearance
			best = basis
	return best

# Two forks per tree: the lowest real branch, and a high one. Bridge anchors (anchored) keep their high seat
# where the crossing lands, on a hidden pad; everything else sits on the model's own branches.
func add_tree_perches(pos: Vector3, height: float, width: float, heading: Vector3, bend: Vector3, landmark: bool, pose: Transform3D, kind: String, anchored: bool) -> void:
	var limbs: Array = skeletons[kind].branches
	var reach := 0.0
	for limb in limbs:
		var tip := sk_point(limb.points[3])
		reach = maxf(reach,Vector2(tip.x,tip.z).length())
	var spot := TreePerch.new()
	spot.trunk = pos
	spot.pose = pose
	spot.kind = kind
	spot.reach = reach*pose.basis.x.length()+1.0
	spot.heading = heading
	if landmark:
		spot.base = hideouts.ladder_foot()
		spot.seat = deck_center + Vector3.UP*hideouts.DECK_UP
		spot.climb_anchor = Vector3(spot.base.x,spot.seat.y+0.10,spot.base.z)
		spot.approach = heading
		spot.step_off = spot.climb_anchor
		spot.leafy = false
	else:
		branch_perch(spot,limbs[0],width)
	var high := TreePerch.new()
	high.trunk = pos
	high.pose = pose
	high.kind = kind
	high.reach = spot.reach
	high.base = spot.base
	var high_t := 0.74 if height > 20.0 else 0.69
	if anchored:
		high.heading = (side*18.0+axis*3.0-tree).normalized() if landmark else heading
		high.approach = high.heading
		build_limb_perch(high,bend,height,width,height*high_t)
		high.step_off = high.climb_anchor
	else:
		var best: Dictionary = limbs[limbs.size()-1]
		for limb in limbs:
			if limb.t > limbs[0].t+0.1 and absf(limb.t-high_t) < absf(best.t-high_t):
				best = limb
		branch_perch(high,best,width)
		high.base = spot.base
	spot.higher = high
	perches.append(spot)
	if landmark:
		landmark_perch = spot

func trunk_center(pos: Vector3, bend: Vector3, height: float, y: float) -> Vector3:
	return pos + Vector3.UP*y + bend*sin(3.0*y/height) + bend.cross(Vector3.UP)*(0.47/0.9)*sin(5.0*y/height)

func trunk_radius(width: float, t: float) -> float:
	return width*(0.72*pow(1.0-t,0.70)+0.19*exp(-t*18.0)+0.07)

func build_limb_perch(site: TreePerch, bend: Vector3, height: float, width: float, y: float) -> void:
	var center := trunk_center(site.trunk,bend,height,y)
	var radius := trunk_radius(width,y/height)
	# Only bridge anchors use this. The crossing log runs right up to the bark in the crown opening that
	# align_crossing_tree turned toward the partner tree, so the seat is the log's end beside the trunk.
	site.climb_anchor = center+site.heading*(radius+0.49)+Vector3.UP*0.10
	site.seat = center+site.heading*(radius+0.8)

# Each spray begins at a woody fork. Its stems and leaves share the same transform.
func spray_stem(shape: SurfaceTool, a: Vector3, b: Vector3, radius: float) -> void:
	var side := (b-a).cross(Vector3.UP).normalized()*radius
	for width in [side,Vector3.UP*radius]:
		for point in [a-width,a+width,b-width*0.4,a+width,b+width*0.4,b-width*0.4]:
			shape.set_normal(Vector3.UP)
			shape.set_uv(Vector2(-1,0))
			shape.add_vertex(point)

func add_leaves() -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var end := Vector3(0,0.23,1.0)
	spray_stem(shape,Vector3.ZERO,end,0.021)
	for shoot in range(7):
		var start := end*(0.14+float(shoot)*0.12)
		var sign_x := -1.0 if shoot%2 == 0 else 1.0
		var tip := start+Vector3(sign_x*(0.45-0.028*shoot),0.05,0.24)
		spray_stem(shape,start,tip,0.009)
		for i in range(9):
			var root := start.lerp(tip,0.13+0.10*i)
			var direction := Vector3(sign_x*0.13,0.032*sin(i*2.1),0.17 if i%2 == 0 else -0.16)
			var across := direction.cross(Vector3.UP).normalized()*0.05
			var middle := root+direction*0.51+Vector3.UP*0.015
			var points := [root,middle-across,root+direction,middle+across]
			var coords := [Vector2(0.5,0),Vector2(0,0.5),Vector2(0.5,1),Vector2(1,0.5)]
			for k in [0,1,2,0,2,3]:
				shape.set_normal(Vector3.UP)
				shape.set_uv(coords[k])
				shape.add_vertex(points[k])
	var chunks := {}
	var near_chunks := {}
	for cluster in leaf_clusters:
		var phase := rng.randf_range(0,TAU)
		for j in range(7):
			var yaw := phase+j*2.4
			var tilt := rng.randf_range(-0.46,0.22)
			var basis := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,tilt)
			var reach := rng.randf_range(0.78,1.15)
			var spray := cluster*Transform3D(basis.scaled(Vector3.ONE*reach),Vector3.ZERO)
			var tint := Color("314d38").lerp(Color("738653"),rng.randf())
			add_vegetation(chunks if j%2 == 0 else near_chunks,spray,tint)
	var leaf_material := ShaderMaterial.new()
	leaf_material.shader = preload("res://leaves.gdshader")
	leaf_material.set_shader_parameter("leaf_wear", nature.LEAF_WEAR)
	var spray_mesh := shape.commit()
	build_vegetation(chunks,spray_mesh,leaf_material,195.0)
	build_vegetation(near_chunks,spray_mesh,leaf_material,68.0)
	leaf_clusters.clear()

func add_vegetation(chunks: Dictionary, transform_in_world: Transform3D, tint: Color) -> void:
	var pos := transform_in_world.origin
	var key := Vector3(floorf(pos.x/16.0)*16.0,0,floorf(pos.z/16.0)*16.0)
	if not chunks.has(key):
		chunks[key] = [[],[]]
	transform_in_world.origin -= key
	chunks[key][0].append(transform_in_world)
	chunks[key][1].append(tint)

func build_vegetation(chunks: Dictionary, model: Mesh, mat: Material, max_distance: float) -> void:
	for key in chunks:
		var data: Array = chunks[key]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		instances.mesh = model
		instances.instance_count = data[0].size()
		for i in range(instances.instance_count):
			instances.set_instance_transform(i,data[0][i])
			instances.set_instance_color(i,data[1][i])
		var chunk := MultiMeshInstance3D.new()
		chunk.multimesh = instances
		chunk.material_override = mat
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nature.fade(chunk, max_distance-9.0, max_distance)  # cohesion pass: each tuft fades by its own distance, dithered
		add_child(chunk)
		chunk.position = key

# Shear each tuft's footprint onto the ground plane while blades grow upright.
func rooted_grass_basis(b:Basis,p:Vector3)->Basis:
	var dx:=ground_surface_height(p+Vector3.RIGHT*.5)-ground_surface_height(p+Vector3.LEFT*.5)
	var dz:=ground_surface_height(p+Vector3.BACK*.5)-ground_surface_height(p+Vector3.FORWARD*.5)
	b.x.y=b.x.x*dx+b.x.z*dz
	b.z.y=b.z.x*dx+b.z.z*dz
	return b

func add_grass() -> void:
	var grng := RandomNumberGenerator.new()  # v8: its own draws, so the tufts never shift what is generated after them
	grng.seed = world_seed+7031
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = preload("res://grass.gdshader")
	var ordinary := 110000  # v8: the earlier build's sparse tufts round the start (the owner wants that look back; v7's carpet is off)
	var chunks := {}
	var reed_chunks := {}
	var cattail_chunks := {}
	var seeding := {}  # v9: clumps carrying a few seed stalks (open, sunny ground and banks)
	var grades := {}
	for i in range(ordinary + cover.size() * 150):
		var spot: Vector3
		var bank := false
		var scale_y := grng.randf_range(0.55,0.98)
		if i < ordinary:
			var angle := grng.randf_range(0,TAU)
			spot = Vector3(cos(angle),0,sin(angle)) * sqrt(grng.randf()) * (SHORE_RADIUS-2.0)
		else:
			var patch := cover[floori(float(i-ordinary)/150.0)]
			spot = patch + Vector3(grng.randf_range(-1.9,1.9),0,grng.randf_range(-1.9,1.9))
			bank = swamp_weight(patch) > 0.01
			scale_y = grng.randf_range(1.1,1.75)
		var sector := Vector2i(floori(spot.x/3.0),floori(spot.z/3.0))
		if i<ordinary and regional_cover(spot)>.65 and i%3!=0: continue
		if not grades.has(sector):
			grades[sector] = ground_grade(Vector3(sector.x*3.0+1.5,0,sector.y*3.0+1.5))
		if (absf(spot.dot(side)) > river_origin(spot.dot(side))+9 and absf(spot.dot(axis)-river_center(spot.dot(side))) < 4.2) or grades[sector] > 0.95 or spot.distance_to(cave) < 4.0 or swamp_weight(spot) > (0.9 if bank else 0.61) or (not bank and freshwater_distance(spot) < 0.5):  # v8: not in v7's rivers
			continue
		spot.y = ground_surface_height(spot)-0.035
		var width := grng.randf_range(0.65,1.25)
		var basis := Basis(Vector3.UP,grng.randf_range(0,TAU)).scaled(Vector3(width,scale_y,width))
		basis=rooted_grass_basis(basis,spot)
		# Water update: no land grass under the sea or on the lagoon's white sand (after the draws, so the
		# rest of the island is generated exactly as before).
		if spot.y < water.SEA_BASE+0.75 or (spot.y < 2.2 and Vector2(spot.x-water.lagoon_center.x,spot.z-water.lagoon_center.z).length() < 260.0 and water.lagoon_beach(spot) > 0.3):
			continue
		if trails.bare(spot): continue
		if bank:
			var reeds := cattail_chunks if i % 9 == 0 else reed_chunks
			add_vegetation(reeds,Transform3D(basis,spot),Color("44523c").lerp(Color("807c52"),grng.randf()))  # v8: the earlier straw-green reeds
		else:
			add_vegetation(seeding if i%6==0 and regional_cover(spot)<.4 else chunks,Transform3D(basis,spot),Color("496441").lerp(Color("77844f"),grng.randf()))
	# v8: the earlier build scattered the same tufts through its outer valleys in patches with irregular edges;
	# here over all of v7's land (fewer under the forest, none on steep ground, rock, water or the beach).
	for i in range(30000):
		var a := grng.randf_range(0,TAU)
		var center := Vector3(cos(a),0,sin(a))*sqrt(grng.randf())*(ISLAND_RADIUS-60.0)
		if center.length() < SHORE_RADIUS: continue
		if regional_cover(center)>.55 and i%4!=0: continue
		if coast_depth(center)<6 or freshwater_distance(center)<3.0 or karst.in_rock(center,2.0): continue
		if ground_grade(center)>.88 or ground_surface_height(center)<.2: continue
		var grass_color := Color("496441").lerp(Color("77844f"),grng.randf())
		for j in range(23):
			var spot := center+Vector3(grng.randf_range(-8,8),0,grng.randf_range(-8,8))
			if freshwater_distance(spot)<0.5: continue
			spot.y = ground_surface_height(spot)-.035
			if spot.y<-.2: continue
			var blade_basis := Basis(Vector3.UP,grng.randf()*TAU).scaled(Vector3(1.45,grng.randf_range(.58,1.02),1.45))
			if trails.bare(spot): continue
			add_vegetation(seeding if j%5==0 and regional_cover(center)<.4 else chunks,Transform3D(rooted_grass_basis(blade_basis,spot),spot),grass_color)
	# v9 (owner: grass thicker by water and in sun): taller, lusher clumps along river and lake banks, drawn
	# after every other draw so nothing placed before shifts.
	var N: int = gen.N
	for i in range(N+1,N*N-N-1,2):
		var kind: int = gen.water_kind[i]
		if kind != gen.RIVER and kind != gen.LAKE: continue
		if grng.randf() > 0.3: continue
		var c: Vector2 = gen.cell_pos(i%N,i/N)
		var a := grng.randf_range(0,TAU)
		var center := Vector3(c.x,0,c.y)+Vector3(cos(a),0,sin(a))*grng.randf_range(4.0,8.0)
		var lush := Color("4c6a3f").lerp(Color("6f8a4a"),grng.randf())
		for j in range(7):
			var spot := center+Vector3(grng.randf_range(-2.5,2.5),0,grng.randf_range(-2.5,2.5))
			var basis := Basis(Vector3.UP,grng.randf()*TAU).scaled(Vector3(1.2,grng.randf_range(0.95,1.45),1.2))
			var from_water: float = freshwater_distance(spot)
			if from_water < 0.6 or from_water > 8.0 or coast_depth(spot) < 4.0 or swamp_weight(spot) > 0.5: continue
			if karst.in_rock(spot,1.0) or ground_grade(spot) > 0.85 or trails.bare(spot): continue
			spot.y = ground_surface_height(spot)-.035
			if spot.y < water.SEA_BASE+0.4: continue
			add_vegetation(seeding if j%3==0 else chunks,Transform3D(rooted_grass_basis(basis,spot),spot),lush)
	# v9 (owner: a beautiful swamp): thick tufts of tall swamp grass on the mounds and reeds and cattails in
	# the shallow edges, all round the flooded wetland. Drawn last, so nothing placed before shifts.
	for i in range(N+1,N*N-N-1):
		if gen.water_kind[i] != gen.MARSH or grng.randf() > 0.55: continue
		var c: Vector2 = gen.cell_pos(i%N,i/N)
		var center := Vector3(c.x,0,c.y)+Vector3(grng.randf_range(-3,3),0,grng.randf_range(-3,3))
		var straw := Color("55663f").lerp(Color("8a8a55"),grng.randf())
		for j in range(9):
			var spot := center+Vector3(grng.randf_range(-2.2,2.2),0,grng.randf_range(-2.2,2.2))
			var tall := grng.randf_range(1.15,1.9)
			var basis := Basis(Vector3.UP,grng.randf()*TAU).scaled(Vector3(1.1,tall,1.1))
			var ground := ground_surface_height(spot)
			var depth: float = gen.water_level_at(spot)-ground if gen.water_kind_at(spot) != 0 else 0.0
			if depth > 0.45 or karst.in_rock(spot,1.0) or trails.bare(spot) or coast_depth(spot) < 3.0: continue
			spot.y = ground-.035
			if depth > 0.02:
				add_vegetation(cattail_chunks if j%4==0 else reed_chunks,Transform3D(basis,spot),straw)
			else:
				add_vegetation(seeding if j%4==0 else chunks,Transform3D(rooted_grass_basis(basis,spot),spot),straw)
	build_vegetation(chunks,grass_tuft_mesh(false),grass_mat,55.0)
	build_vegetation(seeding,grass_tuft_mesh(true),grass_mat,55.0)
	build_vegetation(reed_chunks,marsh_reed_mesh(false),grass_mat,55.0)
	build_vegetation(cattail_chunks,marsh_reed_mesh(true),grass_mat,50.0)

# v9 (owner: fuller clumps, still no carpet): three clumps of arched, tapering blades of mixed heights in the
# old tuft's footprint (it was 24 straight spikes spread evenly over it, which read as stubble). The seeding
# variant adds two straw stalks with seed heads (UV.x tints them in grass.gdshader).
func grass_tuft_mesh(seeds: bool) -> ArrayMesh:
	var shape := RandomNumberGenerator.new()
	shape.seed = 913 if seeds else 911
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clumps := [[Vector3(0.0,0,0.0),1.0],[Vector3(0.42,0,0.18),0.72],[Vector3(-0.2,0,-0.44),0.58]]
	for clump in clumps:
		var centre: Vector3 = clump[0]
		var tall: float = clump[1]
		for b in range(6):
			var out := Vector3.FORWARD.rotated(Vector3.UP,b*2.39996+shape.randf_range(-0.3,0.3))
			var across := out.cross(Vector3.UP)
			var lean := shape.randf_range(0.25,1.0)
			var h := shape.randf_range(0.34,0.66)*tall
			var root := centre+out*0.04
			var mid := root+out*(0.04+0.14*lean)*h/0.5+Vector3.UP*h*0.55
			var tip := root+out*(0.12+0.3*lean)*h/0.5+Vector3.UP*h*(0.95-0.28*lean)
			var w := shape.randf_range(0.022,0.032)
			var points := [root-across*w,root+across*w,mid-across*w*0.65,mid+across*w*0.65,tip]
			var normal := (Vector3.UP+out*0.45).normalized()
			for index in [0,2,1,1,2,3,2,4,3]:
				st.set_uv(Vector2(0.0,[0.0,1.0,0.0,1.0,0.5][index]))
				st.set_normal(normal)
				st.add_vertex(points[index])
	if seeds:
		for s in range(2):
			var out := Vector3.FORWARD.rotated(Vector3.UP,0.8+s*2.9)
			var across := out.cross(Vector3.UP)
			var root := out*0.06
			var top := root+out*0.12+Vector3.UP*(0.78-0.12*s)
			var head := top+out*0.05+Vector3.UP*0.16
			var stem := [root-across*0.007,root+across*0.007,top-across*0.006,top+across*0.006]
			for index in [0,2,1,1,2,3]:
				st.set_uv(Vector2(0.45,float(index%2)))
				st.set_normal(Vector3.UP)
				st.add_vertex(stem[index])
			# The head: a narrow spindle, two crossed diamonds.
			for turn in [across,out]:
				var side: Vector3 = turn*0.022
				var mid := top.lerp(head,0.45)
				for v in [top,mid-side,head,top,head,mid+side]:
					st.set_uv(Vector2(1.0,0.5))
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
	return st.commit()

func marsh_reed_mesh(seed_head: bool) -> ArrayMesh:
	var blades := SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(5):
		var out := Vector3.FORWARD.rotated(Vector3.UP,i*2.4)
		var width := out.cross(Vector3.UP)*0.028
		var base := out*0.04
		var bend := out*(0.10+0.024*i) + Vector3.UP*(0.55+0.06*i)
		var tip := bend + out*(0.15+0.06*i) + Vector3.UP*(0.18+0.06*i)
		var points := [base-width,base+width,bend-width*0.55,bend+width*0.55,tip]
		for index in [0,2,1,1,2,3,2,4,3]:
			blades.set_uv(Vector2(0.0,[0.0,1.0,0.0,1.0,0.5][index]))
			blades.set_normal(Vector3.UP)
			blades.add_vertex(points[index])
	if seed_head:
		var profile := [Vector2(0.008,0),Vector2(0.008,1.02),Vector2(0.022,1.05),
			Vector2(0.021,1.17),Vector2(0.005,1.20),Vector2(0.001,1.23)]
		for level in range(profile.size()-1):
			for face in range(5):
				for corner in [0,2,1,1,2,3]:
					var ring: Vector2 = profile[level + (corner >> 1)]
					var radial := Vector3.RIGHT.rotated(Vector3.UP,TAU*(face + (corner % 2))/5.0)
					blades.set_uv(Vector2(1.0 if level > 0 else 0.0,0.5))
					blades.set_normal(radial)
					blades.add_vertex(radial*ring.x + Vector3(0.028,1.0,0.036)*ring.y)
	return blades.commit()

# Nothing floats over the island: a place's name shows once, the first time you walk up to it (check_hints).
func name_place(pos: Vector3, label: String) -> void:
	unseen_places.append([pos,label])

# A speck of light over something you can take, so that you find it in the dark. It is gone again once you are close
# enough to be told what it is (hud.gd).
var speck: GradientTexture2D
func glint(parent: Node3D, height: float) -> void:
	if speck == null:
		speck = GradientTexture2D.new()
		speck.width = 32
		speck.height = 32
		speck.fill = GradientTexture2D.FILL_RADIAL
		speck.fill_from = Vector2(0.5, 0.5)
		speck.fill_to = Vector2(0.5, 0.0)
		speck.gradient = Gradient.new()
		speck.gradient.set_color(0, Color.WHITE)
		speck.gradient.set_color(1, Color(1, 1, 1, 0))
		speck.gradient.add_point(0.3, Color(1, 1, 1, 0.5))
	var dot := Sprite3D.new()
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # (what glints may swing: world/hanging.gd)
	dot.texture = speck
	dot.pixel_size = 0.0022
	dot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	dot.modulate = Color(Hud.BONE, 0.8)
	dot.visibility_range_begin = 2.4
	dot.visibility_range_begin_margin = 0.6
	dot.visibility_range_end = 8.0
	dot.visibility_range_end_margin = 3.0
	dot.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(dot)
	dot.position.y = height

func build_creature() -> void:
	add_child(creature)
	creature.position = field + side * 8
	creature.position.y = elevation(creature.position)
	creature.hide()
	var body: Node3D = preload("res://creatures/Hollow.scn").instantiate()
	creature.add_child(body)
	wardrobe.dress_from(body, creature.position)
	creature_anim = AnimationPlayer.new()
	body.add_child(creature_anim)
	creature_anim.add_animation_library("",preload("res://creatures/Hollow_anims.res"))
	voices.give("Hollow", body, creature_anim)
	creature_anim.play("idle")

func night_active() -> bool:
	return time < FIRST_DAWN or (time >= DAY and time < NIGHT)

func second_night() -> bool:
	return time >= DAY

# A creature reached you: the run ends now (tests read it at once) and the kill plays out on screen.
func catch_player(body: Node3D, anim: AnimationPlayer, kind: String) -> void:
	if ended:
		return
	kill_creature = body
	kill_timer = 0.0
	body.look_at(Vector3(player.position.x,body.global_position.y,player.position.z))
	anim.speed_scale = 1.0
	anim.play("kill",0.1)
	moment("Caught by a %s" % kind)
	shake_nerve(0.25)
	finish(false,"A %s caught you." % kind)

# A creature reached survivor s. Solo: the run ends (catch_player). Co-op: they go down and a teammate can help.
func catch_survivor(s, body: Node3D, anim: AnimationPlayer, kind: String) -> void:
	if coop == null:
		if s.local:
			catch_player(body, anim, kind)
		return
	coop.down(s, body, anim, kind)

# A creature's effect on survivor s (spores, snare, tree ram), applied by the game that survivor plays in.
func affect(s, what: String, value: float) -> void:
	if s == null:
		return
	if not s.local:
		if coop != null:
			coop.affect(s, what, value)
		return
	match what:
		"spores": mark_spores(value)
		"snare": snare(value)
		"ram": tree_rammed(value)
		"glider":
			if story != null:
				story.threats.glider_hit()

# Something fatal happened to the local player (a fall, drowning, lightning). Solo: the run ends.
# Co-op: they go down where they are, like a catch, and a teammate can help them up.
func lose(reason: String) -> void:
	moment(reason)
	if coop == null:
		finish(false, reason)
	elif not me.down:
		coop.request("lose", [reason])

# A message for the whole crew (the host's shared story events). Solo: just this screen.
func say_all(message: String, seconds := 3.0) -> void:
	if coop != null:
		coop.world_event("msg", [message, seconds])
	else:
		show_message(message, seconds)

# Hold the peek keys to lean the head out past cover (not while moving fast, climbing or lying flat).
func update_lean(delta: float) -> void:
	var want := 0.0
	if started and not ended and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and climb_path.is_empty() and not prone and not me.down:
		want = float(Prefs.pressed("lean_right")) - float(Prefs.pressed("lean_left"))
	if want != 0.0:
		var side_dir: Vector3 = player.global_transform.basis.x * signf(want)
		var head: Vector3 = player.global_position + Vector3.UP * camera.position.y
		if blocked(head, head + side_dir * 0.6, 1):
			want = 0.0   # no leaning through a wall or trunk
	lean = move_toward(lean, want, delta * 5.0)  # step_world adds it to the camera's offset and roll

# Space at a ledge between knee and chest height climbs onto it (not while carrying something heavy).
func try_mantle() -> bool:
	if carrying or prone or (story != null and story.heavy()) or not climb_path.is_empty():
		return false
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var feet: Vector3 = player.global_position
	if not blocked(feet + Vector3.UP * 0.9, feet + Vector3.UP * 0.9 + fwd * 0.75, 1):
		return false
	var probe := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(feet + fwd * 0.7 + Vector3.UP * 1.95, feet + fwd * 0.7 + Vector3.UP * 0.4, 1))
	if probe.is_empty() or probe.normal.y < 0.7:
		return false
	var rise: float = probe.position.y - feet.y
	if rise < 0.55 or rise > 1.6:
		return false
	var top: Vector3 = probe.position + Vector3.UP * 0.05
	if player.test_move(Transform3D(player.global_basis, top), Vector3.UP * 0.05):
		return false   # no room to stand up there
	climb_path = PackedVector3Array([feet + Vector3.UP * (rise + 0.15), top])
	return true

# Nerve: private to each player. It drains alone in the dark and near creatures, and recovers by day, with the
# crew close, or lying still in cover. Low nerve darkens the edges of the screen and, when very low, shows
# shadows at the edge of view that vanish when looked at. Hallucinations never make sounds, captions or warnings.
func update_nerve(delta: float, moving: bool) -> void:
	if me.down or me.escaped:
		nerve = maxf(nerve - delta * 0.01, 0.0)
	else:
		var change := 0.0
		var by_lantern: bool = story != null and story.gear.by_lantern(player.position)
		var dark: bool = night_active() and not light.visible and not by_lantern
		var alone := true
		for s in survivors:
			if not s.local and s.active() and s.position.distance_to(player.position) < 12.0:
				alone = false
		if dark:
			change -= 0.003 if alone else 0.001
		if creature.visible and creature.position.distance_to(player.position) < 22.0:
			change -= 0.02
		for c in population.list:
			if c.body.visible and c.body.position.distance_to(player.position) < 15.0:
				change -= 0.012
				break
		if not night_active():
			change += 0.012
		elif by_lantern:
			change += 0.008
		if not alone:
			change += 0.006
		if crouched and not moving and (foliage_hidden() or (story != null and story.sheltered(player.position))):
			change += 0.01   # resting in cover
		nerve = clampf(nerve + change * delta, 0.0, 1.0)
	nerve_veil.modulate.a = clampf((0.55 - nerve) * 1.8, 0.0, 0.9) * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.003))
	update_phantom(delta)

func shake_nerve(amount: float) -> void:
	nerve = clampf(nerve - amount, 0.0, 1.0)

func update_phantom(delta: float) -> void:
	if glimpsed != null and story.weather.storm.since > 0.4:
		glimpsed.queue_free()
		glimpsed = null
	if phantom != null:
		phantom_time -= delta
		var to: Vector3 = phantom.global_position + Vector3.UP * 1.2 - camera.global_position
		var looked: bool = (-camera.global_basis.z).dot(to.normalized()) > 0.93
		if phantom_time <= 0.0 or looked or nerve > 0.4:
			phantom.queue_free()
			phantom = null
		return
	phantom_clock -= delta
	if phantom_clock > 0.0 or nerve > 0.32 or not night_active() or ended:
		return
	phantom_clock = randf_range(22.0, 40.0)
	# Somewhere you aren't looking, never close.
	var facing: Vector3 = -player.global_transform.basis.z
	var dir: Vector3 = facing.rotated(Vector3.UP, deg_to_rad(randf_range(40.0, 52.0) * (1.0 if randf() < 0.5 else -1.0)))
	var at: Vector3 = player.position + dir * randf_range(24.0, 34.0)
	at.y = ground_surface_height(at)
	phantom = conjure(at)
	for mi in phantom.find_children("*", "MeshInstance3D", true, false):
		var shade := StandardMaterial3D.new()
		shade.albedo_color = Color(0.02, 0.02, 0.03, 0.55)
		shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(mi as MeshInstance3D).material_override = shade
	phantom_time = 4.0
	sound.spot("creatures/house/whisper", camera.global_position+camera.global_basis.z*1.5, -10.0)

# A Hollow that isn't there, watching you.
func conjure(at: Vector3) -> Node3D:
	var body: Node3D = preload("res://creatures/Hollow.scn").instantiate()
	add_child(body)
	body.position = at
	body.look_at(Vector3(player.position.x, at.y, player.position.z))
	wardrobe.dress_from(body, at)
	var still := AnimationPlayer.new()
	body.add_child(still)
	still.add_animation_library("", preload("res://creatures/Hollow_anims.res"))
	still.play("listen")
	return body

# Lightning at night, when your nerve is going: for as long as the flash lasts, somebody stands out there in front of you.
func glimpse() -> void:
	if glimpsed != null or nerve > 0.5 or not night_active() or story.indoor_at(player.position) > 0.3:
		return
	for i in 12:
		var at: Vector3 = camera.global_position-camera.global_basis.z.rotated(Vector3.UP, randf_range(-0.4, 0.4))*randf_range(12.0, 22.0)
		at.y = ground_surface_height(at)
		if water.depth_at(at) < 0.4 and tree_clearance(at, 0.7) and not karst.in_rock(at, 0.5) and not blocked(camera.global_position, at+Vector3.UP*1.5):
			glimpsed = conjure(at)
			return

func break_door() -> void:
	door_broken = true
	sound.spot("creatures/house/bang", door.position, 3.0)
	set_door_closed(false)
	if coop != null:
		coop.world_event("door", [door_built, door_broken, false])

func mark_spores(seconds: float) -> void:
	if spore_time <= 0.0:
		show_message("Spores! You're glowing. Wash them off in water.",4.0)
	spore_time = seconds

func snare(seconds: float) -> void:
	snare_time = seconds
	show_message("Roots grab your legs!",2.0)

func creature_howl(at: Vector3, lowlight := false) -> void:
	if coop != null:
		coop.howl(at, lowlight)
	show_caption(at)
	howl.stream = LOWLIGHT_HOWL if lowlight else HOWL
	howl.position = at
	howl.pitch_scale = rng.randf_range(0.9,1.1)
	howl.play()
	howl_timer = maxf(howl_timer,8.0)

# A Thornback rams the tree you are in. Low down, only holding on (crouched, near the trunk) keeps you up.
func tree_rammed(height: float) -> void:
	shake = 0.55
	if perch == null or test_invisible:
		return
	if height >= 10.0:
		show_message("The trunk shudders. You're too high to shake off.",2.0)
		return
	if crouched and near_trunk():
		show_message("You hold on.",1.5)
		return
	var out := away_from_trunk()
	perch = null
	climb_path.clear()
	placing_screen = false
	player.position += out*1.5+Vector3.UP*0.2
	player.velocity = Vector3.ZERO
	show_message("It shook you out of the tree!",2.5)

func update_howl(delta: float) -> void:
	howl_timer -= delta
	if howl_timer <= 0.0:
		howl_timer = rng.randf_range(18.0,31.0)
		var direction := Vector3.FORWARD.rotated(Vector3.UP,rng.randf_range(0,TAU))
		howl.position = player.position + direction*rng.randf_range(26.0,49.0)
		howl.stream = HOWL
		howl.pitch_scale = rng.randf_range(0.82,1.05)
		howl.play()
		show_caption(howl.position)

func setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	if settings.get_parent() == null:
		add_child(settings)
		settings.setup(self)
	else:
		settings.apply()  # set up early for the main menu: now apply the preset to the built world
	hud.g = self
	layer.add_child(hud)
	layer.add_child(notice)
	spore_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spore_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spore_veil.color = Color(0.3,0.86,0.78,0.0)
	layer.add_child(spore_veil)
	layer.move_child(spore_veil,0)
	nerve_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nerve_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nerve_veil.stretch_mode = TextureRect.STRETCH_SCALE
	var edges := GradientTexture2D.new()
	edges.fill = GradientTexture2D.FILL_RADIAL
	edges.fill_from = Vector2(0.5, 0.5)
	edges.fill_to = Vector2(1.05, 0.5)
	edges.width = 256
	edges.height = 256
	var fade := Gradient.new()
	fade.set_color(0, Color(0, 0, 0.02, 0.0))
	fade.set_color(1, Color(0, 0, 0.02, 1.0))
	fade.add_point(0.55, Color(0, 0, 0.02, 0.0))
	edges.gradient = fade
	nerve_veil.texture = edges
	nerve_veil.modulate.a = 0.0
	layer.add_child(nerve_veil)
	layer.move_child(nerve_veil, 0)
	# First-time hints, top right.
	var hint_style := StyleBoxFlat.new()
	hint_style.bg_color = Color(0.02, 0.028, 0.032, 0.66)
	hint_style.border_color = Color(Hud.BONE, 0.45)
	hint_style.border_width_left = 2
	hint_style.set_content_margin_all(12)
	hint_style.content_margin_left = 16
	hint_box.add_theme_stylebox_override("panel", hint_style)
	hint_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	hint_box.offset_left = -430
	hint_box.offset_right = -20
	hint_box.offset_top = 20
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size.x = 380
	hint_label.add_theme_color_override("font_color", Hud.BONE)
	hint_box.add_child(hint_label)
	layer.add_child(hint_box)
	hint_box.hide()
	# Captions for the howls (the only sound), with where they came from.
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	caption.offset_left = -300
	caption.offset_right = 300
	caption.offset_top = -190
	caption.offset_bottom = -160
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_color", Hud.DIM)
	caption.add_theme_color_override("font_outline_color", Color(0.01, 0.015, 0.02, 0.6))
	caption.add_theme_constant_override("outline_size", 6)
	layer.add_child(caption)

# Settings changed (or the game started): view and brightness.
func apply_prefs() -> void:
	Prefs.ensure()
	camera.fov = Prefs.fov
	atmosphere.tonemap_exposure = 1.1 * Prefs.brightness  # 1.1: the exposure build_world sets for this look

# A first-time hint: shown once per player (Options can show them all again).
# With `now` it takes the place of a hint that is still showing.
func hint(id: String, text: String, now := false) -> void:
	if not Prefs.hint_due(id) or (hint_time > 0.0 and not now):
		return
	Prefs.mark_hint(id)
	hint_label.text = text
	hint_box.show()
	hint_time = 9.0

# Watch for the moments a hint helps with (twice a second).
func check_hints(delta: float) -> void:
	hint_time = maxf(hint_time - delta, 0.0)
	if hint_time <= 0.0:
		hint_box.hide()
	hint_clock -= delta
	if hint_clock > 0.0 or quiet:
		return
	hint_clock = 0.5
	for place in unseen_places:
		var way: Vector3 = place[0]-player.position
		if notice.text == "" and Vector2(way.x,way.z).length() < 16.0:
			show_message(place[1].to_upper())
			unseen_places.erase(place)
			break
	var k := func(id: String) -> String: return Prefs.key_name(id)
	hint("start", "%s%s%s%s to move, %s to run, %s to crouch, %s for your flashlight. Hold %s to see where to go, what you carry and every key." % [
		k.call("forward"), k.call("left"), k.call("back"), k.call("right"), k.call("sprint"), k.call("crouch"), k.call("light"), k.call("status")])
	if night_active() and time > 2.0:
		hint("hide", "It's dark, and things hunt at night. Crouch (%s) in bushes or tall grass to hide. Your flashlight (%s) helps you see, and helps them see you." % [k.call("crouch"), k.call("light")])
	if creature.visible and creature.position.distance_to(player.position) < 30.0:
		hint("creature", "That's a Hollow. It notices movement, light and running. Stay crouched and still until it looks away, or put something solid between you.")
	if perch == null and nearby_tree() != null and climb_path.is_empty():
		hint("tree", "%s climbs a big tree. Crouch in thick leaves up there to hide. Some creatures climb after you if they see you go up." % k.call("use"))
	if nearby_wood() != null:
		hint("wood", "Planks: %s at the cave builds a door, %s up a tree builds a platform, %s places a screen to crouch behind." % [k.call("use"), k.call("platform"), k.call("screen")])
	if carrying:
		hint("heavy", "The fuel can is heavy: no sprinting or climbing while you carry it.")
	if not night_active() and time > FIRST_DAWN + 3.0 and time < DAY - 30.0:
		hint("day", "Daylight: most creatures rest. A good time to travel to the mine, the lab or the summit.")
	if time > DAY - 28.0 and time < DAY:
		hint("dusk", "Dusk. Night is coming: find shelter, or somewhere to hide, before dark.")
	if time > 25.0:
		hint("map", "%s shows the island map. %s pings a spot (or the creature you're looking at) for your crew." % [k.call("map"), k.call("ping")])
	if coop != null and me.down:
		hint("down", "You're down. Stay still: a teammate can help you up by holding %s beside you." % k.call("use"))
	if coop != null and coop.downed_near() != null:
		hint("revive", "A teammate is down. Hold %s beside them to help them up. Right-click shoves a creature off them (costs stamina)." % k.call("use"))
	if story != null:
		if not story.pages.is_empty():
			hint("journal", "%s opens the journal: every page you find is in it. Hold %s to see which way to go." % [k.call("journal"), k.call("status")])
		if story.submerged:
			hint("water", "Under water you can hold your breath for about 5 seconds. The diving mask from the fisherman's hut gives you 45.")
		if story.injured:
			hint("injured", "You're hurt: slow and no sprinting. %s uses a bandage. Another bad fall while hurt is fatal." % k.call("bandage"))
		if story.lit:
			hint("siege", "The lamp draws everything. Get inside the lighthouse, close the door, nail planks on it, and stay quiet: noise makes them batter the door.")

# Which way something is, in words, from where you're facing.
func bearing_words(at: Vector3) -> String:
	var forward := -player.global_transform.basis.z
	var to := at-player.position
	if Vector2(to.x, to.z).length() < 1.0:
		return "right here"
	var angle := rad_to_deg(Vector3(forward.x, 0, forward.z).signed_angle_to(Vector3(to.x, 0, to.z), Vector3.UP))
	return ["ahead", "ahead to the left", "to the left", "behind you to the left", "behind you", "behind you to the right",
		"to the right", "ahead to the right"][posmod(roundi(angle/45.0), 8)]

func direction_words(at: Vector3) -> String:
	var distance := Vector2(at.x-player.position.x, at.z-player.position.z).length()
	return "%s, %s" % ["close" if distance < 25.0 else ("near" if distance < 55.0 else "far"), bearing_words(at)]

func show_caption(at: Vector3, what := "A howl") -> void:
	if not Prefs.captions or not started:
		return
	caption.text = "[%s, %s]" % [what, direction_words(at)]
	caption_time = 3.5

# F7 (owner's playtest helper, 4 Dec 2026): names the models under the crosshair, nearest first. Plants are
# batched without collision, so it tests the aim line against each placed model's bounding sphere.
var model_names := {}
func identify_aim() -> Array[String]:
	if model_names.is_empty():
		for key in flora:
			if flora[key] is Mesh: model_names[flora[key]] = key
		for pair in [[clutter.logs, "fallen log"], [clutter.sticks, "fallen branch"], [clutter.litter, "leaf litter"],
				[clutter.roots, "surface root"], [clutter.spikes, "marsh spike plant"], [clutter.pads, "lily pad"]]:
			for mesh in pair[0]: model_names[mesh] = pair[1]+" (clutter)"
	var view := get_viewport().get_camera_3d()
	var from := view.global_position
	var aim := -view.global_basis.z
	var hits := {}
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		var mesh: Mesh = null
		var poses: Array[Transform3D] = []
		if node is MultiMeshInstance3D and node.visible and node.multimesh != null and model_names.has(node.multimesh.mesh):
			mesh = node.multimesh.mesh
			for i in node.multimesh.visible_instance_count if node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count:
				poses.append(node.global_transform*node.multimesh.get_instance_transform(i))
		elif node is MeshInstance3D and node.visible and model_names.has(node.mesh):
			mesh = node.mesh
			poses.append(node.global_transform)
		if mesh == null: continue
		var box := mesh.get_aabb()
		var name_key: String = model_names[mesh].trim_suffix(" distant")
		for pose in poses:
			if pose.origin.distance_to(from) > 15.0+box.size.length(): continue
			# The aim line against the model's own box (slab test in model space).
			var inverse := pose.affine_inverse()
			var o: Vector3 = inverse*from
			var d: Vector3 = inverse.basis*aim
			var near := -INF
			var far := INF
			for axis in 3:
				if absf(d[axis]) < 0.000001:
					if o[axis] < box.position[axis] or o[axis] > box.end[axis]: far = -INF
					continue
				var t1: float = (box.position[axis]-o[axis])/d[axis]
				var t2: float = (box.end[axis]-o[axis])/d[axis]
				near = maxf(near, minf(t1, t2))
				far = minf(far, maxf(t1, t2))
			if far < maxf(near, 0.0) or near > 15.0: continue
			if near < 0.0 and box.size.y*pose.basis.get_scale().y > 4.0: continue  # standing under a big crown
			near = maxf(near, 0.0)
			if not hits.has(name_key) or near < hits[name_key]: hits[name_key] = near
	var order: Array = hits.keys()
	order.sort_custom(func(a, b) -> bool: return hits[a] < hits[b])
	var result: Array[String] = []
	for name_key in order.slice(0, 4): result.append("%s (%.0f m)" % [name_key, hits[name_key]])
	return result

func show_message(message: String, seconds := 3.0) -> void:
	if quiet:
		return
	notice.text = message
	display_time = seconds

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(menu) and menu.blocks_input:
		return
	if lobby != null or (menus != null and menus.visible) or (playtest != null and playtest.note_box.visible):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and started and not ended and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		shove()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not ended:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if not started and coop == null:
			started = true
			show_message("Stay low until first light. C to crouch.", 4.0)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: float = settings.turn_rate()
		player.rotate_y(-event.relative.x * turn)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * turn * (-1.0 if Prefs.invert_y else 1.0),-1.45,1.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			playtest.open_note()
			return
		if event.keycode == KEY_F11:
			settings.toggle_fullscreen()
			return
		if event.keycode == KEY_F3:
			settings.toggle_fps()
			return
		if event.keycode == KEY_F7:
			var names := identify_aim()
			print("F7 identify: ", names)
			show_message("Looking at: "+(", ".join(names) if not names.is_empty() else "no plant or rock model"), 6.0)
			return
		if event.keycode == KEY_F9 and OS.is_debug_build():   # testing only: not in exported release builds
			test_invisible = not test_invisible
			if test_invisible:
				chase = false
				detection = 0.0
				pursuing_perch = null
			show_message("TEST: invisible to creatures" if test_invisible else "TEST: visible again",2.0)
			return
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event.keycode == KEY_R and ended:
			var session := net()
			if coop != null and session != null and session.in_session:
				if coop.is_host:
					session.start_match(session.last_mode)
				return
			get_tree().reload_current_scene()
		if event.keycode == KEY_L and coop != null and ended:
			net().leave_session()
			get_tree().reload_current_scene()
			return
		if coop != null and not started:
			return
		if event.keycode == KEY_M and not started:
			open_lobby()
			return
		var free_mouse := not started or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		if event.keycode == KEY_H and free_mouse:
			menus.open("help")
			return
		if event.keycode == KEY_O and free_mouse:
			menus.open("options")
			return
		if event.keycode == KEY_C and not started:
			if not preload("res://story/expedition.gd").read_save().is_empty():
				resume = true
				get_tree().reload_current_scene()
			return
		if not started or ended or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		if story != null and story.journal.visible and event.keycode in [KEY_LEFT, KEY_RIGHT]:
			story.journal.turn(1 if event.keycode == KEY_RIGHT else -1)
			return
		match Prefs.action_for(event):
			"light": light.visible = not light.visible
			"crouch":
				crouched = not crouched
				prone = false
			"prone":
				prone = not prone and climb_path.is_empty() and perch == null and not carrying
				crouched = prone or crouched
			"use":
				if action() == "revive":
					coop.start_revive(coop.downed_near())
				else:
					interact()
			"jump":
				if prone:
					prone = false   # get up first
				else:
					jump_requested = true
			"climb": climb_higher()
			"decoy": throw_decoy()
			"ping": ping()
			"map":
				island_map.toggle()
				sound.play("actions/paper", -6.0)
			"platform": build_branch_platform()
			"screen":
				placing_screen = not placing_screen and wood > 0 and not carrying and climb_path.is_empty()
				screen_angle = player.rotation.y
			"rotate": screen_angle += PI/12.0
			"journal":
				if story != null:
					story.toggle_journal()
			"flare":
				if story != null:
					story.threats.use_flare()
			"glowstick":
				if story != null:
					story.drop_glowstick()
			"bandage":
				if story != null:
					story.use_bandage()
			"lantern":
				if story != null:
					story.gear.use_lantern()
			"smoke":
				if story != null:
					story.gear.set_smoke_pot()
			"herbs":
				if story != null:
					story.gear.use_herbs()

# X: mark where you're looking (or the creature you're looking at) for the crew for 12 seconds. Silent.
func ping() -> void:
	playtest.stats.pings += 1
	var eye := camera.global_position
	var look := -camera.global_basis.z
	var label := "Here"
	var at := eye + look * 40.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + look * 150.0, 1))
	if not hit.is_empty():
		at = hit.position
	var bodies: Array = [creature] if creature.visible else []
	for c in population.list:
		if c.body.visible:
			bodies.append(c.body)
	var best := 4.0
	for body in bodies:
		var to: Vector3 = body.global_position + Vector3.UP * 1.2 - eye
		var along := to.dot(look)
		if along > 0.0 and along < 120.0 and (to - look * along).length() < best:
			best = (to - look * along).length()
			at = body.global_position + Vector3.UP * 1.0
			label = "Creature!"
	if coop != null:
		coop.request("ping", [at, label])
	else:
		add_ping(at, label, "")

func add_ping(at: Vector3, label: String, by: String) -> void:
	var tag := Label3D.new()
	tag.text = label + ("\n" + by if by != "" else "")
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true
	tag.pixel_size = 0.0014
	tag.font_size = 44
	tag.outline_size = 10
	tag.modulate = Color("ff8a5c") if label == "Creature!" else Color("ffe6a8")
	tag.position = at + Vector3.UP * 0.6
	add_child(tag)
	pings.append([at, label, tag, 12.0])

func update_pings(delta: float) -> void:
	for i in range(pings.size() - 1, -1, -1):
		pings[i][3] -= delta
		var tag: Label3D = pings[i][2]
		tag.text = "%s\n%d m" % [pings[i][1], roundi(player.position.distance_to(pings[i][0]))]
		if pings[i][3] <= 0.0:
			tag.queue_free()
			pings.remove_at(i)

# Right mouse: shove whatever is right in front of you (costs stamina). The host decides what it hits.
func shove() -> void:
	if me.down or me.escaped or not climb_path.is_empty():
		return
	if stamina < SHOVE_COST:
		show_message("Too winded to shove.", 1.5)
		return
	stamina -= SHOVE_COST
	shake = maxf(shake, 0.15)
	sound.act("shove", -3.0, 6.0)
	playtest.stats.shoves += 1
	var forward := -player.global_transform.basis.z
	if coop != null:
		coop.request("shove", [player.position, forward])
	else:
		show_message("You shove it back!" if shove_at(player.position, forward) else "Nothing close enough to shove.", 2.0)

# The crash-site Hollow reels: from a flare where it is, from a shove thrown back by `push`.
func creature_reels(push := Vector3.ZERO) -> void:
	creature_anim.play("recoil", 0.08)
	creature_busy = 0.9
	if push != Vector3.ZERO:
		var to := creature.position + push
		to.y = ground_surface_height(to)
		create_tween().tween_property(creature, "position", to, 0.2)

# Host: a creature within reach in front of `from` staggers back and loses track for a moment.
func shove_at(from: Vector3, forward: Vector3) -> bool:
	var reach := 2.8
	var hit := false
	var push := Vector3(forward.x, 0, forward.z).normalized()
	if creature.visible and creature.position.distance_to(from) < reach and (creature.position - from).dot(push) > -0.3:
		chase = false
		detection = 0.0
		pursuing_perch = null
		creature_up = false
		investigate = 4.0
		target = creature.position + push * 14.0
		creature_reels(push * 1.4)
		hunted = null
		hit = true
	for c in population.list:
		if c.body.visible and c.body.position.distance_to(from) < reach and (c.body.position - from).dot(push) > -0.3:
			population.reel(c, push, 16.0, 1.4)
			c.cooldown = 30.0
			population.scar(c, "shove")
			hit = true
	if story != null:
		for sl in story.sleepers:
			if sl.state in ["wake", "chase"] and sl.body.position.distance_to(from) < reach:
				sl.state = "return"
				sl.anim.play("walk", 0.3)
				hit = true
		if hit:
			story.threats.raise(0.05)   # a scuffle is noisy
	print("[shove] hit=%s" % hit)
	return hit

# G: throw an alarm clock ahead of you. It rings where it lands, and whatever hears it goes to look.
func throw_decoy() -> void:
	if decoys == 0 or me.down or me.escaped or not climb_path.is_empty():
		return
	decoys -= 1
	sound.act("throw", -6.0, 2.0)
	var eye := camera.global_position
	var ahead := -player.global_transform.basis.z
	var reach := 11.0
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye+ahead*reach, 1))
	if not wall.is_empty():
		reach = maxf(eye.distance_to(wall.position)-0.5, 0.6)
	var landing := eye+ahead*reach
	var floor_below := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(landing, landing+Vector3.DOWN*60.0, 1))
	landing.y = ground_surface_height(landing) if floor_below.is_empty() else floor_below.position.y
	var hand := eye+camera.global_basis*Vector3(0.3, -0.25, -0.4)
	if coop != null:
		coop.request("decoy", [hand, landing])
		return
	fly_decoy(hand, landing)
	if lure(landing) > 0:
		show_message("Something out there didn't fall for it this time.", 3.0)

func fly_decoy(hand: Vector3, landing: Vector3) -> void:
	preload("res://world/decoy.gd").new().fly(self, hand, landing)

# Creatures within earshot go to look. Returns how many have learned better.
func lure(landing: Vector3) -> int:
	if not chase:
		target = Vector3(landing.x, 0, landing.z)
		investigate = 7.0
	return population.decoy(landing)

func action() -> String:
	if not climb_path.is_empty() or me.down or me.escaped:
		return ""
	if coop != null and coop.downed_near() != null:
		return "revive"
	if placing_screen:
		return "place_screen"
	if perch != null:
		return "descend" if near_trunk() else ""
	var raft_key: String = floaters.action()
	if raft_key != "" and (floaters.rafting or story == null or story.action() == ""):
		return raft_key
	if story != null:
		var story_key: String = story.action()
		if story_key != "":
			return story_key
	if player.position.distance_to(door.position) < 3.1:
		if door_built and not door_broken:
			return "open_door" if door.visible else "close_door"
		if wood > 0:
			return "build_door"
	if nearby_wood() != null:
		return "wood"
	if not carrying and nearby_tree() != null:
		return "climb"
	return ""

var supply_spot := Vector3.ZERO

func nearby_wood() -> Node3D:
	for cache in supply_caches:
		if cache.visible and player.position.distance_to(cache.position) < 2.7:
			return cache
	return null

# Speed pass: the trees by 8 m cell, so the lookups asked every tick (the climb prompt in the HUD and the hints,
# which tree you stand in) look at a few trees instead of all 2,500 (about 1.7 and 1.1 ms a tick). Filled on
# first use, and again if the list changes; refit_blocked_forks, the last step that moves seats, clears it.
var perch_cells := {}        # cell -> the trees whose foot or trunk point is in it (nearby_tree)
var perch_reach := {}        # cell -> the trees whose crown reach overlaps it (tree_perch_at)
var perch_of_wood := {}      # collider -> the first tree it belongs to, or whose upper fork it belongs to
var perch_cells_count := -1

func index_perches() -> void:
	if perch_cells_count == perches.size():
		return
	perch_cells.clear()
	perch_reach.clear()
	perch_of_wood.clear()
	for i in perches.size():
		var site: TreePerch = perches[i]
		for p in [site.base, site.trunk]:
			var cell := Vector2i(floori(p.x/8.0), floori(p.z/8.0))
			if not perch_cells.has(cell):
				perch_cells[cell] = []
			perch_cells[cell].append(i)
		for x in range(floori((site.trunk.x-site.reach)/8.0), floori((site.trunk.x+site.reach)/8.0)+1):
			for z in range(floori((site.trunk.z-site.reach)/8.0), floori((site.trunk.z+site.reach)/8.0)+1):
				if not perch_reach.has(Vector2i(x, z)):
					perch_reach[Vector2i(x, z)] = []
				perch_reach[Vector2i(x, z)].append(i)
		for fork: TreePerch in [site, site.higher]:
			if fork != null:
				for rid in fork.wood:
					if not perch_of_wood.has(rid):
						perch_of_wood[rid] = i
	perch_cells_count = perches.size()

func nearby_tree() -> TreePerch:
	index_perches()
	var closest := -1
	var best := 3.6
	var here := Vector2i(floori(player.position.x/8.0), floori(player.position.z/8.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in perch_cells.get(here+Vector2i(dx, dz), []):
				var site: TreePerch = perches[i]
				var distance := minf(player.position.distance_to(site.base),player.position.distance_to(site.trunk))
				if distance < best or (distance == best and i < closest):  # a tie goes to the first tree, as before
					closest = i
					best = distance
	return perches[closest] if closest >= 0 else null

func set_door_closed(closed: bool) -> void:
	if closed != door.visible and started:
		sound.spot("actions/door_shut" if closed else "actions/door_open", door.position, 0.0)
	door.visible = closed
	door.collision_layer = 1 if closed else 0
	hideouts.show_door()

func interact() -> void:
	var key := action()
	match key:
		"wood":
			if coop != null:
				coop.request("wood",[supply_caches.find(nearby_wood())])
				return
			nearby_wood().hide()
			wood += 4
			sound.act("planks", -4.0, 5.0)
		"climb":
			var site := nearby_tree()
			if blocked(player.position+Vector3.UP*0.48,site.base+Vector3.UP*0.48):
				show_message("Circle the trunk to the low branch or ladder.")
				return
			prone = false
			perch = site
			if coop != null and not coop.is_host:
				coop.request("climbed",[perches.find(perch)])
			elif chase and (hunted == null or hunted == me) and creature.position.distance_to(player.position) < 25.0 and not unseen(creature.position+Vector3.UP*1.91,camera.global_position):
				pursue_tree(perch)
			climb_path = PackedVector3Array([perch.base])
			if perch != landmark_perch:
				climb_path.append_array(trunk_line(perch,perch.base.y+0.3,perch.climb_anchor.y,perch.approach))
			climb_path.append(climb_top(perch))
			if perch != landmark_perch:
				climb_path.append_array(trunk_arc(perch,perch.climb_anchor.y,perch.approach,perch.heading))
			climb_path.append(perch.seat)
		"descend":
			var foot := landmark_perch.base + Vector3.UP*0.05
			var ladder_top := Vector3(foot.x,landmark_perch.seat.y,foot.z)
			if perch == landmark_perch and player.position.distance_to(ladder_top) < 2.3:
				climb_path = PackedVector3Array([ladder_top,foot])
			elif perch != landmark_perch and perch != landmark_perch.higher:
				# Round the trunk at the current height to the climbing side, then down to the ground.
				var root := lower_of(perch)
				climb_path = trunk_arc(perch,player.position.y+0.05,away_from_trunk(),root.approach)
				climb_path.append_array(trunk_line(perch,player.position.y+0.05,root.base.y+0.3,root.approach))
				climb_path.append(root.base)
			else:
				climb_path = PackedVector3Array([climb_top(perch)])
				for lower in perches:
					if lower.higher == perch:
						climb_path.append(climb_top(lower))
						break
				climb_path.append(perch.base)
			perch = null
		"place_screen":
			place_screen()
		"build_door":
			wood -= 1
			door_built = true
			door_broken = false
			set_door_closed(false)
			sound.act("hammer", -4.0, 14.0)
			hint("door", "Step inside and shut the door behind you with %s. It holds for a while." % Prefs.key_name("use"), true)
			share_door()
		"open_door":
			arms.play("push")
			set_door_closed(false)
			share_door()
		"close_door":
			if hideouts.door_clear(player.position):
				arms.play("push")
				set_door_closed(true)
				share_door()
		_:
			if key != "" and not floaters.interact(key) and story != null:
				story.interact(key)

func share_door() -> void:
	if coop != null:
		coop.request("door",[door_built, door_broken, door.visible])

func climb_top(site: TreePerch) -> Vector3:
	return site.climb_anchor

# Trees planted later can grow into an earlier tree's fork. Once the island is built, move any fork whose
# seat is inside foreign wood to another real branch on its own tree (nearest in height first).
func refit_blocked_forks() -> void:
	var space := get_world_3d().direct_space_state
	var body_shape := CapsuleShape3D.new()
	body_shape.radius = 0.36
	body_shape.height = 1.15
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body_shape
	query.collision_mask = 1
	var seat_free := func(site: TreePerch) -> bool:
		query.transform = Transform3D(Basis.IDENTITY,site.seat+Vector3.UP*0.6)
		query.exclude = site.wood
		if crossing_logs.has(site.seat):
			query.exclude = site.wood+[crossing_logs[site.seat]]  # a crossing lands on its seat: that log isn't in the way
		return space.intersect_shape(query,1).is_empty()
	for root in perches:
		if root.higher == null:
			# Keep the crown landing usable when a neighbouring limb overlaps it.
			if not seat_free.call(root):
				var original:=root.seat
				for k in range(8):
					root.seat=original+root.heading.rotated(Vector3.UP,k*TAU/8.0)*.64
					if seat_free.call(root):
						root.pad.position=root.seat-Vector3.UP*.06
						break
					root.seat=original
			continue
		for site: TreePerch in [root,root.higher]:
			if site.limb_t < 0.0 or seat_free.call(site):
				continue
			var limbs: Array = skeletons[site.kind].branches.duplicate()
			var target := site.limb_t
			limbs.sort_custom(func(a,b): return absf(a.t-target) < absf(b.t-target))
			var low_limit: float = 0.0 if site == root else root.limb_t+0.1
			for limb in limbs:
				if limb.t == target or limb.t < low_limit or (site == root and root.higher.limb_t >= 0.0 and limb.t > root.higher.limb_t-0.1):
					continue
				branch_perch(site,limb,site.width)
				if seat_free.call(site):
					break
		root.higher.base = root.base
	perch_cells_count = -1  # seats moved: index the trees again

# The tree's lowest fork (forks only link upward, so RefCounted perches never form a cycle).
func lower_of(site: TreePerch) -> TreePerch:
	for root in perches:
		if root == site or root.higher == site:
			return root
	return site

func away_from_trunk() -> Vector3:
	var at: Vector3 = trunk_at(perch,player.position.y)[0]
	var out := Vector3(player.position.x-at.x,0,player.position.z-at.z)
	return out.normalized() if out.length() > 0.05 else perch.heading

# Climbing up or down happens at the trunk; out on a branch you walk back first (or drop).
func near_trunk() -> bool:
	if perch == landmark_perch:
		return true
	var at := trunk_at(perch,player.position.y)
	return Vector2(player.position.x-at[0].x,player.position.z-at[0].z).length() < at[1]+2.4

# The tree (and fork, by height) the player is standing in, or null. Called while on climbable wood.
func tree_perch_at(pos: Vector3) -> TreePerch:
	var best: TreePerch
	var best_distance := INF
	# Interlocking crowns can put a second trunk closer than the branch underfoot.
	var support := RID()
	if player.is_on_floor() and player.position.is_equal_approx(pos):
		for i in range(player.get_slide_collision_count()):
			var hit:=player.get_slide_collision(i)
			if hit.get_normal().y>.55 and hit.get_collider() is StaticBody3D and hit.get_collider().has_meta("climbable"):
				support=hit.get_collider_rid()
				break
	index_perches()
	if support.is_valid() and perch_of_wood.has(support):
		best = perches[perch_of_wood[support]]
	else:
		for i in perch_reach.get(Vector2i(floori(pos.x/8.0), floori(pos.z/8.0)), []):
			var root: TreePerch = perches[i]
			var d := Vector2(pos.x-root.trunk.x,pos.z-root.trunk.z).length()
			if d < root.reach and d < best_distance:
				best = root
				best_distance = d
	if best != null and best.higher != null and absf(pos.y-best.higher.seat.y) < absf(pos.y-best.seat.y):
		return best.higher
	return best

# Hidden up a tree only where the crown's own leaves are thick around your head.
func leaf_cover(site: TreePerch, at: Vector3) -> int:
	if not leaf_grids.has(site.kind):
		var grid := {}
		var model: Mesh = flora[site.kind]
		for i in range(model.get_surface_count()):
			var mat := model.surface_get_material(i)
			if mat == null or not mat.resource_name in ["Foliage","Spray"]:
				continue
			# v9: crown sprays are leaf cards now, each standing for many modelled leaves (make_flora.gd).
			var weight: int = roundi(float(model.get_meta("leaf_card_weight",1.0))) if mat.resource_name == "Spray" else 1
			for v in model.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var cell := Vector3i((v/LEAF_CELL).floor())
				grid[cell] = grid.get(cell,0)+weight
		leaf_grids[site.kind] = grid
	var counts: Dictionary = leaf_grids[site.kind]
	var centre := Vector3i((site.pose.affine_inverse()*at/LEAF_CELL).floor())
	var total := 0
	for dx in range(-1,2):
		for dy in range(-1,2):
			for dz in range(-1,2):
				total += counts.get(centre+Vector3i(dx,dy,dz),0)
	return total

func perch_leafy() -> bool:
	if perch == null or perch == landmark_perch:
		return false
	return leaf_cover(perch,camera.global_position) >= LEAFY_COVER

func climb_higher() -> void:
	if perch == null or perch.higher == null or not climb_path.is_empty() or placing_screen:
		return
	if not near_trunk():
		show_message("Walk back to the trunk to climb higher.")
		return
	if perch == landmark_perch:
		climb_path = PackedVector3Array([climb_top(perch),climb_top(perch.higher),perch.higher.seat])
	else:
		var up := perch.higher
		var from := away_from_trunk()
		climb_path = PackedVector3Array([trunk_point(perch,player.position.y+0.05,from)])
		climb_path.append_array(trunk_arc(perch,up.climb_anchor.y,from,up.approach))
		climb_path.append(up.step_off)
		climb_path.append(up.seat)
	if pursuing_perch == perch:
		pursue_tree(perch.higher)
	perch = perch.higher

# Where a platform would go if built from the player's current spot, or null if it can't go here.
func platform_spot() -> Variant:
	if perch == null or not climb_path.is_empty():
		return null
	var out := perch.heading
	var clear := INF
	if perch != landmark_perch:
		var at := trunk_at(perch,player.position.y)
		var offset := Vector3(player.position.x-at[0].x,0,player.position.z-at[0].z)
		clear = offset.length()-at[1]
		if offset.length() > 0.05:
			out = offset.normalized()
	elif perch.platform != null:
		return null  # the treehouse deck is already a floor
	if clear < 0.6:
		return null
	var center := player.position+out*0.6-Vector3.UP*0.14
	for other in branch_platforms:
		if is_instance_valid(other) and other.position.distance_to(center) < 1.8:
			return null
	return Transform3D(Basis(Vector3.UP,atan2(out.x,out.z)),center)

# V: a small plank platform wherever you stand on a thick branch (two planks).
func build_branch_platform() -> void:
	var spot: Variant = platform_spot()
	if spot == null:
		if perch != null and climb_path.is_empty():
			show_message("No room for a platform here. Step further out along the branch.")
		return
	if wood < 2:
		show_message("A platform needs two planks.")
		return
	wood -= 2
	make_platform(spot, perches.find(perch))
	if coop != null:
		coop.request("platform",[spot, perches.find(perch)])
	sound.act("hammer", -4.0, 14.0)
	hint("platform", "Look at the edge of the platform and press %s to stand a screen on it." % Prefs.key_name("screen"), true)

func make_platform(spot: Transform3D, perch_index: int) -> void:
	var platform := box(spot.origin,Vector3(2.56,0.22,2.3),Color.BLACK)
	platform.set_meta("climbable",true)
	platform.basis = spot.basis
	branch_platforms.append(platform)
	platform.get_child(0).hide()
	props.put("platform",platform,Vector3.ZERO)
	if perch_index >= 0 and perch_index < perches.size():
		perches[perch_index].platform = platform

func make_screen(pos: Vector3, angle: float) -> void:
	var panel := box(pos,Vector3(1.46,1.13,0.14),Color.BLACK)
	panel.rotation.y = angle
	panel.collision_layer = 4
	panel.get_child(0).hide()
	# Which of the two it looks like depends on where it stands, so that a whole crew sees the same one.
	props.put("screen_a" if posmod(roundi(pos.x+pos.z),2) == 0 else "screen_b",panel,Vector3.ZERO)

func setup_build_preview() -> void:
	preview = mesh(self,props.meshes.screen_a,Vector3.ZERO,Color.WHITE)
	preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview.material_override = preview_material
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.hide()

func update_screen_preview() -> bool:
	var direction := -camera.global_basis.z
	var eye := camera.global_position
	if direction.y > -0.02:
		preview.hide()
		return false
	var base: Vector3
	if perch != null:
		var distance := (player.position.y-eye.y)/direction.y
		if distance < 0.25 or distance > 6.0:
			preview.hide()
			return false
		base = eye+direction*distance
	else:
		var ray := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye,eye+direction*6.0,1))
		if ray.is_empty() or ray.collider != terrain_body or ray.normal.y < 0.91:
			preview.hide()
			return false
		base = ray.position
	var across := Vector3.RIGHT.rotated(Vector3.UP,screen_angle)*0.73
	var valid := base.distance_to(player.position) > 0.85 and wood > 0
	if perch != null:
		# Up a tree a screen needs a floor: any built platform (or the treehouse deck) under both feet.
		var floor_found := false
		var floors: Array = branch_platforms.duplicate()
		floors.append(landmark_perch.platform)
		for candidate in floors:
			if not is_instance_valid(candidate):
				continue
			var bounds := (candidate.get_child(1) as CollisionShape3D).shape as BoxShape3D
			var inside := true
			for foot in [base-across,base+across]:
				var local: Vector3 = candidate.to_local(foot)
				inside = inside and absf(local.x) <= bounds.size.x*0.5 and absf(local.z) <= bounds.size.z*0.5 and absf(local.y) < 0.45
			if inside:
				floor_found = true
				break
		valid = valid and floor_found
		if perch != landmark_perch:
			var at := trunk_at(perch,base.y)
			valid = valid and Vector2(base.x-at[0].x,base.z-at[0].z).length() > at[1]+0.3
	else:
		for foot in [base-across,base+across]:
			valid = valid and coast_depth(foot)>1 and swamp_weight(foot) < 0.46
			valid = valid and absf(elevation(foot)-base.y) < 0.16
	preview.position = base+Vector3.UP*0.57
	preview.rotation.y = screen_angle
	var query := PhysicsShapeQueryParameters3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(1.45,0.98,0.13)
	query.shape = bounds
	query.transform = preview.transform
	query.collision_mask = 7
	if perch != null:
		query.exclude = perch.wood
	valid = valid and get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()
	preview_material.albedo_color = Color(0.49,0.86,0.64,0.42) if valid else Color(0.93,0.32,0.23,0.42)
	preview.show()
	return valid

func place_screen() -> void:
	if not update_screen_preview():
		return
	wood -= 1
	make_screen(preview.position, screen_angle)
	if coop != null:
		coop.request("screen",[preview.position, screen_angle])
	placing_screen = false
	preview.hide()
	sound.act("hammer", -4.0, 14.0)
	hint("screen", "Crouch behind the screen and nothing on the other side can see you. Building is loud, though.", true)

func _process(delta: float) -> void:
	# Cohesion pass: the distance fades (world/nature.gdshaderinc) measure from the viewing camera in every
	# pass, the shadow maps included.
	var view_camera := get_viewport().get_camera_3d()
	if view_camera != null:
		RenderingServer.global_shader_parameter_set("lod_eye", view_camera.global_position)
		out_of_reach.look(view_camera.global_position)
	var clock := time
	if started and not ended and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		clock += Engine.get_physics_interpolation_fraction()/Engine.physics_ticks_per_second
	# Ease into and out of the shade over about a second, like eyes adjusting.
	var shade := move_toward(canopy_shade,canopy_cover(player.position),delta*0.9)
	if shade != canopy_shade:
		canopy_shade = shade
		last_light_time = -1.0
	if story != null:
		var inside := move_toward(indoor,story.indoor_at(player.position),delta*1.2)
		if inside != indoor:
			indoor = inside
			last_light_time = -1.0
	if clock != last_light_time:
		update_light(clock)
	spore_veil.color.a = (0.1+0.05*sin(Time.get_ticks_msec()*0.004)) if spore_time > 0.0 and not ended else 0.0
	update_lean(delta)
	if shake > 0.0:
		shake = maxf(shake-delta,0.0)
		camera.h_offset = randf_range(-1.0,1.0)*shake*0.09
		camera.v_offset = randf_range(-1.0,1.0)*shake*0.09
	if kill_creature != null and not ended:
		# The run was restarted in place (tests do this): hand the camera back, level and unturned.
		kill_creature = null
		camera.rotation = Vector3(clampf(camera.rotation.x,-1.45,1.45),0.0,0.0)
		notice.show()
	if kill_creature != null:
		kill_timer += delta
		var face := kill_creature.global_position+Vector3.UP*1.75
		if camera.global_position.distance_to(face) > 0.3:
			camera.global_transform = camera.global_transform.interpolate_with(camera.global_transform.looking_at(face),minf(delta*6.0,1.0))
		if kill_timer > 2.0 and not notice.visible and not ending.running:
			notice.show()

# Days repeat: just before the second dawn the clock wraps to the first dawn (same sun, moon and glow).
func advance_clock(delta: float) -> void:
	time += delta*EXPEDITION_PACE
	if time >= NIGHT-2.0:
		if coop != null and not coop.is_host:
			time = NIGHT-2.01  # a co-op client waits for the host's snapshot to start the new day
			return
		time = FIRST_DAWN+time-(NIGHT-2.0)
		if story != null:
			story.new_day()

# True when step_world ran this physics frame (started, not over, not paused, or a test driving it).
# A co-op island never pauses, so there it runs whenever the run is on.
var stepped_frame := -1
func world_running() -> bool:
	return stepped_frame == Engine.get_physics_frames()

func _physics_process(delta: float) -> void:
	if not started or ended:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and coop == null and not bot and not chaos:
		notice.text = ""  # the settings panel (ui/settings.gd) is the pause screen; a co-op island never pauses
		return
	step_world(delta)

# One unpaused game step (split from _physics_process so headless tests can drive the real movement).
func step_world(delta: float) -> void:
	display_time -= delta
	if display_time <= 0:
		notice.text = ""
	stepped_frame = Engine.get_physics_frames()
	advance_clock(delta)
	var move := scripted_move  # tests walk the player with this (movement keys need a captured mouse)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not (me.down or me.escaped):
		move.x = float(Prefs.pressed("right")) - float(Prefs.pressed("left"))
		move.z = float(Prefs.pressed("back")) - float(Prefs.pressed("forward"))
	if bot:
		bot_step()
		move.z = -1.0 if time < 8.0 else 0.0
	if chaos and not (me.down or me.escaped):
		chaos_step(delta)
		move = chaos_move
	var sprinting: bool = not carrying and not (story != null and story.heavy()) and not crouched and move.length() > 0 and stamina > 4 and Prefs.pressed("sprint")
	# Swimming has its own stamina costs (world/water.gd); you only get your breath back out of deep water.
	stamina = clampf(stamina + (-29.0 if sprinting else (0.0 if spore_time > 0.0 or water.swimming else 17.0))*delta,0,100)
	wading = water.wading()
	if wading or water.swimming:
		spore_time = 0.0  # water washes the spores off
	spore_time = maxf(spore_time-delta,0.0)
	snare_time = maxf(snare_time-delta,0.0)
	var speed: float = (6.9 if sprinting else (1.1 if prone else (2.25 if crouched else (3.05 if carrying else WALK))))*(0.5 if snare_time > 0.0 else 1.0)*(story.speed_factor() if story != null else 1.0)
	if not climb_path.is_empty():
		player.velocity = Vector3.ZERO
		jump_requested = false  # no stored jump firing the moment a climb ends
		advance_climb(delta)
	elif story != null and story.zipline.riding:
		story.zipline.ride(delta)
	elif floaters.raft_step(delta,move):
		pass  # riding the raft
	elif water.swim_step(delta,move):
		pass  # swimming
	else:
		var horizontal := player.transform.basis * move.normalized() * speed * (0.58 if wading else 1.0)
		horizontal += water.wade_effects(delta,horizontal)  # the current pulls at your legs
		player.velocity.x = horizontal.x
		player.velocity.z = horizontal.z
		player.velocity.y -= 18.0 * delta
		if jump_requested and player.is_on_floor() and not placing_screen and not try_mantle():
			if perch != null and player.test_move(player.global_transform, Vector3.UP*0.05):
				wriggle_free()
			player.velocity.y = JUMP_CARRYING if carrying else JUMP
		jump_requested = false
		clutter.walk(player)
		if perch != null:
			step_over_twig(horizontal*delta)
		unstick(delta, move)
		# Free walking: whichever tree's wood you stand on is the one you are in. Mid-air keeps it.
		if player.is_on_floor():
			var on_wood := false
			for i in range(player.get_slide_collision_count()):
				var hit := player.get_slide_collision(i).get_collider()
				if hit is Node and (hit as Node).has_meta("climbable"):
					on_wood = true
			var now: TreePerch = tree_perch_at(player.position) if on_wood else null
			if now == null and perch != null:
				placing_screen = false
			perch = now
	if player.is_on_floor() and not water.swimming and water.feet_in_water().is_empty():
		last_dry_ground = player.position
	# Deep water is swimmable now; only falling through the ground (or out of the world) sends you back.
	if player.position.y < ground_surface_height(player.position)-3.0 or player.position.y < -60.0:
		player.position = last_dry_ground + Vector3.UP*.18
		player.position.y = maxf(player.position.y, ground_surface_height(player.position)+0.15)  # never back into the ground
		player.velocity = Vector3.ZERO
	if placing_screen:
		update_screen_preview()
	else:
		preview.hide()
	eye_height = move_toward(eye_height,0.35 if me.down else (0.42 if prone else (1.42 if water.swimming else (0.82 if crouched else 1.65))),delta*5)
	sound.step(delta, sprinting)
	mood.step(delta)
	smoke.step(delta)
	doors.step(delta)
	if story != null:
		wildlife.step(delta)
	arms.step(delta, move)
	camera.position = Vector3(arms.head_offset.x + lean*0.42, eye_height+arms.head_offset.y, 0.0)  # peeking leans the head out
	camera.rotation.z = arms.roll - lean*0.12
	refresh_local()
	own_body.step(delta)
	update_nerve(delta, move.length_squared() > 0.0)
	me.noisy = sprinting or (wading and move.length_squared() > 0.0)
	if coop != null and not coop.is_host:
		pass  # the host runs every creature; coop.gd draws them from its snapshots
	elif time < FIRST_DAWN or (time >= DAY and time < NIGHT):
		creature.show()
		update_creature(delta,sprinting or (wading and move.length_squared() > 0.0))
		update_howl(delta)
	elif creature.visible:
		creature.hide()
		creature.position = field + side*8.0
		creature.position.y = elevation(creature.position)
		chase = false
		detection = 0.0
		investigate = 0.0
		door_pressure = 0.0
		creature_up = false
		warned_climb = false
		pursuing_perch = null
		howl.stop()
	if coop != null and not coop.is_host and night_active():
		update_howl(delta)   # a client hears the island's distant howls too
	if coop == null or coop.is_host:
		population.update(delta)
	update_pings(delta)
	check_hints(delta)
	playtest.track(delta)
	caption_time = maxf(caption_time - delta, 0.0)
	if caption_time <= 0.0:
		caption.text = ""
	if story != null and not ended:
		story.step(delta)
	update_hud(delta)

# --bot: a scripted player for the co-op smoke test: pings and shoves once, shuts the cave door (the client's), plays the Expedition by script
# (bot_expedition) and helps up a downed teammate on the way. It teleports (it tests the network, not walking).
var bot_stage := 0
var bot_wait := 0.0
var bot_tried := false
func bot_step() -> void:
	bot_wait -= get_physics_process_delta_time()
	if bot_wait > 0.0 or me.down or me.escaped or not started:
		return
	if coop != null and coop.revive_target == null:
		for s in survivors:
			if s.down and not s.local:
				player.position = s.position + Vector3(0.8, 0.4, 0)
				player.velocity = Vector3.ZERO
				coop.start_revive(s)
				bot_wait = 3.5
				return
	if not bot_tried and time > 2.0:
		bot_tried = true
		ping()
		shove()
		if coop != null and not coop.is_host:   # shuts itself in the cave: the door has to be shut in every game
			door_built = true
			set_door_closed(true)
			share_door()
	if story != null:
		bot_expedition()

# --bot=chaos: press random keys, walk in random directions, now and then jump somewhere else on the island.
# The soak test runs several of these together to shake out errors.
func chaos_step(delta: float) -> void:
	chaos_clock -= delta
	if chaos_clock > 0.0:
		return
	chaos_clock = randf_range(0.2, 0.6)
	if randf() < 0.3:
		chaos_move = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	player.rotate_y(randf_range(-0.8, 0.8))
	camera.rotation.x = clampf(camera.rotation.x + randf_range(-0.3, 0.3), -1.2, 1.2)
	match randi() % 19:
		0: crouched = not crouched
		1: light.visible = not light.visible
		2: jump_requested = true
		3: interact()
		4: climb_higher()
		5: throw_decoy()
		6: ping()
		7: shove()
		8: island_map.toggle()
		9: build_branch_platform()
		10:
			placing_screen = not placing_screen and wood > 0 and not carrying and climb_path.is_empty()
		11:
			if story != null:
				story.toggle_journal()
		12:
			if story != null:
				story.threats.use_flare()
		13:
			if story != null:
				story.drop_glowstick()
		14:
			if story != null:
				story.use_bandage()
		15:
			if randf() < 0.15 and climb_path.is_empty():   # somewhere else on the island
				var p: Vector3 = population.land_point(randf_range(-50.0, 900.0), randf_range(-350.0, 350.0))
				player.position = p + Vector3.UP * 0.5
				player.velocity = Vector3.ZERO
				perch = null
		16:
			if coop != null and coop.downed_near() != null:
				coop.start_revive(coop.downed_near())
		17:
			if story != null and story.skiff.exists() and not story.skiff.gone and climb_path.is_empty() and not story.zipline.riding:   # the keeper's skiff: its parts, fitting, starting, boarding
				if story.skiff.afloat() and coop != null and coop.is_host:
					return   # the host's bot stays ashore: the run goes on after the others leave
				for pick in story.pickups:
					if not pick.taken and pick.item in story.skiff.PARTS:
						story.take(pick)
				player.position = story.skiff.boat.global_position + Vector3.UP * 1.2
				player.velocity = Vector3.ZERO
				perch = null
				interact()
		_:
			pass

# --bot in the Expedition: the host's bot takes the three lighthouse parts, fits them and lights the lamp
# (--test-skip-night then runs the clock through the night to the ship); the client's bot takes the wreck page;
# both board the ship. Pickups are taken by request, wherever the bot stands.
func bot_expedition() -> void:
	bot_wait = 1.0
	if coop.is_host and story.lit and bot_stage == 0:
		bot_stage = 1
		story.interact("rest")   # saves the crew's expedition
		return
	if story.ship_ready:
		player.position = story.jetty_end + Vector3.UP * 0.5
		player.velocity = Vector3.ZERO
		story.interact("board")
		return
	if time < 3.0:
		return
	for pick in story.pickups:
		if pick.taken:
			continue
		if (coop.is_host and pick.item in story.PARTS) or (not coop.is_host and pick.page == 0):
			story.take(pick)
			return
	if coop.is_host and not story.held_parts().is_empty():
		story.interact("install")
	elif coop.is_host and story.installed.size() == 3 and not story.lit:
		story.interact("light")


# World update: a safety net against getting wedged (between rocks, in a log's roots, in a crease of
# steep ground). Pushing to move for 1.2 s without getting 0.4 m anywhere, while boxed in on at least six
# of eight sides, moves you to the nearest free standing spot. Walking into a single wall or cliff does
# nothing. Returns true when it moved you (tests count these).
var scripted_move := Vector3.ZERO
var stuck_time := 0.0
var stuck_from := Vector3.ZERO
var unstuck_count := 0

func unstick(delta: float, move: Vector3) -> bool:
	if move == Vector3.ZERO:
		stuck_time = 0.0
		stuck_from = player.position
		return false
	if player.position.distance_to(stuck_from) > 0.4:
		stuck_time = 0.0
		stuck_from = player.position
		return false
	stuck_time += delta
	if stuck_time < 1.2:
		return false
	stuck_time = 0.0
	var blocked_sides := 0
	for k in range(8):
		var dir := Vector3(cos(k*TAU/8.0), 0, sin(k*TAU/8.0))
		# A wall stops you both lifted (so a slope alone never counts) and level (so a low ceiling, such as the slanting
		# leg of an arch root you have walked under, doesn't either: you can still walk back out).
		if player.test_move(player.global_transform, dir*0.3+Vector3.UP*0.32) and player.test_move(player.global_transform, dir*0.3):
			blocked_sides += 1
	if blocked_sides < 6:
		return false
	if perch != null:
		return wriggle_free()
	for ring in range(1, 9):
		for k in range(12):
			var a := k*TAU/12.0+ring*0.4
			var spot := player.position+Vector3(cos(a), 0, sin(a))*ring*0.7
			spot.y = ground_surface_height(spot)+0.05
			if water.too_deep(spot):
				continue
			var at := Transform3D(player.global_basis, spot)
			if not player.test_move(at, Vector3.UP*0.3) and not player.test_move(at, Vector3(0.2, 0.1, 0)) and not player.test_move(at, Vector3(-0.2, 0.1, 0)):
				player.position = spot
				player.velocity = Vector3.ZERO
				stuck_from = spot
				unstuck_count += 1
				return true
	return false

# On about one branch seat in 200 the twigs, or the hidden footpad and the tree together, hold the capsule so fast that it can
# neither jump nor walk. Shift it to the nearest place on the wood with room to do both, or else to jump.
func wriggle_free() -> bool:
	for walks: bool in [true, false]:
		for out: float in [0.0, 0.05, 0.1, 0.2, 0.3, 0.4, 0.5]:
			for k in range(12 if out > 0.0 else 1):
				var way := Vector3(cos(k*TAU/12.0), 0, sin(k*TAU/12.0))
				var at := Transform3D(player.global_basis, player.global_position+way*out+Vector3.UP*0.01)
				# No headroom, or nothing to stand on (a ray: test_move overlooks the footpad where the tree grazes the capsule).
				if player.test_move(at, Vector3.UP*0.3) or not blocked(at.origin+Vector3.UP*0.3, at.origin+Vector3.DOWN*0.4, 1):
					continue
				if not walks or range(8).any(func(i: int) -> bool: return not player.test_move(at, Vector3(cos(i*TAU/8.0), 0, sin(i*TAU/8.0))*0.2)):
					player.global_position = at.origin
					return true
	return false

# Up a tree, side twigs crossing a branch would stop the capsule dead. Lift over anything up to 0.32 m
# when the space above is clear; walking *along* thin wood (no footing) stays awkward.
func step_over_twig(motion: Vector3) -> void:
	if not player.is_on_wall() or motion.length_squared() < 0.000001:
		return
	var lifted := player.global_transform.translated(Vector3.UP*0.32)
	if player.test_move(player.global_transform,Vector3.UP*0.32) or player.test_move(lifted,motion*1.5):
		return
	player.global_position += Vector3.UP*0.32+motion

func advance_climb(delta: float) -> void:
	player.position = player.position.move_toward(climb_path[0],delta*3.8)
	if player.position.is_equal_approx(climb_path[0]):
		climb_path.remove_at(0)

# GLOOM turns the neon night plants toward foxfire: the cold, sickly light of fungus on rotting wood.
func foxfire(neon: Color) -> Color:
	return neon.lerp(Color("7fb488").darkened(1.0-neon.v),GLOOM)

# One of the sky's colours at this moment (`warm` is 1 at sunrise and sunset, `darkness` is 1 at night).
func sky_color(tones: Array, warm: float, darkness: float) -> Color:
	var day: Color = tones[0][0].lerp(tones[1][0],GLOOM)
	var dusk: Color = tones[0][1].lerp(tones[1][1],GLOOM)
	var night: Color = tones[0][2].lerp(tones[1][2],GLOOM)
	return day.lerp(dusk,warm).lerp(night,darkness)

func update_light(clock := -1.0) -> void:
	if clock < 0.0:
		clock = time
	last_light_time = clock
	var fury: float = mood.fury  # something is hunting you: darker still, and the mist closes in
	var first_day := clampf((clock-FIRST_DAWN)/(DAY-FIRST_DAWN),-0.26,1.06)
	var next_day := clampf((clock-NIGHT+2.0)/(DAY+12.0),-0.07,0.76)
	var solar_phase := first_day if clock < (DAY+NIGHT)*0.5 else next_day
	var solar_height := sin(solar_phase*PI)
	var sunlight := smoothstep(-0.03,0.25,solar_height)
	daylight = sunlight
	var darkness := 1.0-smoothstep(-0.14,0.15,solar_height)
	var warm := (1.0-smoothstep(0.08,0.56,absf(solar_height)))*(1.0-darkness*0.78)
	var glow := 1.0-smoothstep(FIRST_DAWN-12.0,FIRST_DAWN,clock) if clock < FIRST_DAWN else smoothstep(DAY,DAY+18.0,clock)*(1.0-smoothstep(NIGHT-14.0,NIGHT,clock))
	# v9: bloom at night only, above the HDR threshold, so just flames, lamps, glowing plants and the moon halo (by day it
	# caught sky specks between leaves and flickered).
	atmosphere.glow_enabled = glow > 0.01
	atmosphere.glow_intensity = 0.7*glow
	# In the dark even a faint glow is a lot: any brighter and the big fungi look like paper cut-outs. In a hunt they die too.
	glow *= pow(1.0-GLOOM,1.6)*(1.0-0.8*fury)
	# Night-glowing plants: bright enough at full dark to bloom (the glow threshold is 1.0, so ordinary
	# leaves never bloom; that was the old flicker).
	# Only when it changes: the engine rebuilds every material written to (all 242, each frame, took 1.5 ms).
	var shown := snappedf(glow,0.0001)
	if shown != shown_glow:
		shown_glow = shown
		for material in glow_materials: nature.set_glow(material,shown*float(material.get_meta("night_energy",2.2)))
	ecology.light_nearby(player.position,glow)
	RenderingServer.global_shader_parameter_set("night_glow",glow)
	motes.visible = glow > 0.0
	mote_material.set_shader_parameter("intensity",glow)
	var lunar_phase := clampf((clock-DAY)/(NIGHT-DAY),-0.04,1.04)
	if clock < FIRST_DAWN + 5.0:
		lunar_phase = minf(1.04,0.61 + clock/FIRST_DAWN*0.39)
	var sun_dir := orbital_direction(solar_phase,1.14,0.0)
	var moon_dir := orbital_direction(lunar_phase,0.73,0.58)
	var gloom := GLOOM*(1.0-darkness)  # by day: thicker cloud and haze, a weaker sun
	var horizon := sky_color(HORIZON,warm,darkness).lerp(Color("4a5258").lerp(Color("141a22"),darkness),weather_dim*0.85)
	var upper := sky_color(ZENITH,warm,darkness).lerp(Color("39424a").lerp(Color("080c12"),darkness),weather_dim*0.85)
	sky_material.set_shader_parameter("upper", upper)
	sky_material.set_shader_parameter("horizon", horizon)
	sky_material.set_shader_parameter("cloud_color",sky_color(CLOUDS,warm,darkness).lerp(Color("2c3238"),weather_dim*0.8))
	sky_material.set_shader_parameter("night",darkness)
	sky_material.set_shader_parameter("twilight",warm)
	sky_material.set_shader_parameter("overcast",maxf(weather_dim,0.85*gloom))
	sky_material.set_shader_parameter("sun_direction",sun_dir)
	sky_material.set_shader_parameter("moon_direction",moon_dir)
	# Under the jungle roof: dimmer, greener ambient, filtered sun and a thicker green-grey haze.
	var shade := canopy_shade
	# Night (Kesav, 24 December 2026): what shows a creature is the light behind it, not light everywhere. GLOOM takes the
	# even moonlit fill away (at 0 it is tanoojyt's dark but readable night) and puts mist there instead: it catches
	# moonlight, lamplight and your beam, and whatever stands in it turns into a shape.
	var moonlit := Color("82a2e0").lerp(Color("80969c"),GLOOM)
	var forest_night := Color("7381d4").lerp(Color("6a7f82"),GLOOM)  # v9: violet-blue under the canopy at night
	atmosphere.adjustment_saturation = lerpf(1.3,1.0,GLOOM)*(1.0-0.3*GLOOM*darkness)  # colour drains out of the night
	atmosphere.ambient_light_color = Color("cfdde6").lerp(moonlit,darkness).lerp(Color("b4d4a8").lerp(forest_night,darkness),shade*0.5)
	atmosphere.ambient_light_energy = lerpf(0.5-0.06*warm,1.0-GLOOM,darkness)*(1.0-lerpf(-0.22,-0.65*(1.0-GLOOM),darkness)*shade)*(1.0-0.88*indoor)*(1.0+weather_dim*lerpf(2.4,-0.12,darkness))*(1.0-0.65*fury*darkness)*water.light_left+flash*0.5*(1.0-indoor)
	# v9: most of the fill comes from the sky (blue above, green bounce below); the tint colour above takes
	# over under the canopy and at night.
	atmosphere.ambient_light_sky_contribution = lerpf(0.85,0.3,darkness)*(1.0-0.45*shade)
	sky_material.set_shader_parameter("ground_bounce",Vector3(0.07,0.09,0.035)*sunlight*(1.0-0.6*weather_dim)+Vector3(0.008,0.01,0.018)*darkness)
	# v8: the old build's haze (694412c): the horizon colour, a little thicker under the canopy and in marshes.
	# Aerial perspective: distant land fades toward a deeper blue than the horizon, so far ridges keep their shape.
	var night_haze := Color("332f6e").lerp(Color("1c2829"),GLOOM)  # v9: indigo night haze in the forest
	atmosphere.fog_light_color = horizon.lerp(upper,0.4*(1.0-warm)).lerp(Color("55745c").lerp(night_haze,darkness),shade*0.6)
	atmosphere.fog_sun_scatter = 0.28*(1.0-darkness)*(1.0-weather_dim)*(1.0-0.7*gloom)
	var marsh := swamp_weight(player.position)
	atmosphere.fog_density = lerpf(0.0011,0.0062,darkness)+marsh*lerpf(0.0022,0.008,darkness)+shade*lerpf(0.0036,0.0075,darkness)+maxf(weather_dim*0.008,gloom*0.007)+fog_extra
	atmosphere.fog_height_density = darkness*0.12 + marsh*lerpf(0.24,0.4,darkness)
	# v9: light shafts: a thin volumetric haze by day, thicker under the canopy and at low sun. The night's mist is
	# thickest among trees; in the open it would hide the sky.
	var trees := smoothstep(0.1,0.6,maxf(regional_cover(player.position),shade))
	var day_mist := 0.006+0.022*shade+0.01*warm+0.01*gloom
	var night_mist := lerpf(0.25*day_mist,lerpf(0.013,0.03,trees)+0.03*fury,GLOOM)
	atmosphere.volumetric_fog_density = lerpf(day_mist+0.012*fury,night_mist,darkness)*(1.0-0.5*indoor)
	atmosphere.volumetric_fog_albedo = Color("e8eef0").lerp(Color("ffd9a8"),warm).lerp(Color("c9ccbf"),gloom)
	# Every water, terrain, rock and coral shader reads the sky and light from these globals.
	RenderingServer.global_shader_parameter_set("sky_tint",horizon)
	RenderingServer.global_shader_parameter_set("sky_zenith",upper)
	RenderingServer.global_shader_parameter_set("sun_dir",sun_dir)
	RenderingServer.global_shader_parameter_set("moon_dir",moon_dir)
	RenderingServer.global_shader_parameter_set("night_amount",darkness)
	light.light_volumetric_fog_energy = lerpf(2.0,1.0,fury)  # the beam shows in the mist, but must not hide what is coming
	RenderingServer.global_shader_parameter_set("wind_strength",1.0+maxf(3.2*weather_dim,1.9*fury))  # cohesion pass: the one wind, stronger in a storm or a hunt
	RenderingServer.global_shader_parameter_set("cloud_light",0.0)  # v8: off, as in the build the owner wants back (v7 had moving cloud shadows)
	# A soft, tapered strip of scattered sunlight at each canopy opening.
	if not shafts.is_inside_tree():
		add_child(shafts)
		var image:=Image.create(48,96,false,Image.FORMAT_RGBA8)
		for y in range(96):
			var v:=float(y)/95
			for x in range(48):
				var u:=(float(x)/47-.5)/(1.0-.45*v)
				var opacity:=exp(-22*u*u)*pow(sin(PI*v),1.35)*(.74+.26*cos(23*u))
				image.set_pixel(x,y,Color(1,.87,.65,clampf(opacity,0,1)))
		shaft_material.albedo_texture=ImageTexture.create_from_image(image)
		shaft_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		shaft_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		shaft_material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
		shaft_material.cull_mode=BaseMaterial3D.CULL_DISABLED
		var ribbon:=QuadMesh.new()
		ribbon.size=Vector2(3.6,19)
		ribbon.material=shaft_material
		var openings: Array[Vector3]=[axis*13+side*10,axis*18+side*14,axis*8+side*17,tree+side*7,cave-axis*5]
		for patch in jungles: openings.append(Vector3(patch.x,0,patch.z))
		for opening in openings:
			var beam:=MeshInstance3D.new()
			beam.mesh=ribbon
			beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.position=Vector3(opening.x,ground_surface_height(opening)+3.4,opening.z)
			shafts.add_child(beam)
	var shaft_strength:=warm*sunlight*(1.0-darkness)
	shafts.visible=shaft_strength>.025
	if shafts.visible:
		shaft_material.albedo_color=Color(1,.88,.68,shaft_strength*.38)
		for beam: MeshInstance3D in shafts.get_children():
			var lateral:=sun_dir.cross(camera.global_position-beam.position)
			if lateral.length_squared()>.001:
				var right:=lateral.normalized()
				beam.basis=Basis(right,sun_dir,right.cross(sun_dir))
	sun.look_at(-sun_dir)
	var pale_sun := Color("e6e3d2").lerp(Color("b98d76"),warm)
	sun.light_color = Color("ffeccc").lerp(Color("ff9e58"),warm).lerp(pale_sun,gloom)  # v9: warmer sun against the cool sky fill
	sun.light_energy = sunlight*(2.4-warm*0.5)*(1.0-0.24*shade)*(1.0-0.6*weather_dim)*(1.0-0.5*gloom)*water.light_left  # v9: was 1.2: shade was 60% of sunlight
	sun.visible = sunlight > 0.012
	moon.look_at(-moon_dir)
	moon.light_color = moon_tint
	moon.light_energy = darkness*(1.0-0.3*GLOOM)*(0.42+0.62*maxf(moon_dir.y,0.0))*(1.0-0.4*shade)*(1.0-0.6*weather_dim)*(1.0-0.6*fury)*water.light_left
	moon.light_volumetric_fog_energy = lerpf(1.0,lerpf(0.5,1.3,trees),GLOOM)
	moon.visible = darkness > 0.02
	var reach: float = sun.directional_shadow_max_distance if sun.visible else moon.directional_shadow_max_distance
	if reach != shadow_reach:
		set_shadow_reach(reach)
	population.set_glow(darkness)
	RenderingServer.global_shader_parameter_set("sun_light",sun.light_color*sun.light_energy if sun.visible else Color.BLACK)

func orbital_direction(progress: float, lift: float, alignment: float) -> Vector3:
	var heading := -2.28 + progress*2.62 + alignment
	var angle := sin(progress*PI)*lift
	return Vector3(cos(heading)*cos(angle),sin(angle),sin(heading)*cos(angle))

func blocked(from: Vector3, to: Vector3, mask := 1) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from,to,mask)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

# Can something at `from` not see `to`? Walls, trunks, screens and smoke are in the way.
func unseen(from: Vector3, to: Vector3) -> bool:
	return smoke.hides(from, to) or blocked(from, to, 5)

func pursue_tree(site: TreePerch) -> void:
	if site == pursuing_perch:
		return
	# Free climbing: moving between forks of the same tree keeps the creature's progress.
	if pursuing_perch != null and site.trunk == pursuing_perch.trunk and lower_of(site) != landmark_perch:
		pursuing_perch = site
		return
	if pursuing_perch != null and site.trunk != pursuing_perch.trunk and creature.position.y > 0.5:
		return
	if pursuing_perch == null:
		warned_climb = false
	pursuing_perch = site
	creature_up = false

# The local player's state as the creatures read it. Cheap enough to run before every creature update.
func refresh_local() -> void:
	me.local = true
	me.position = player.position
	me.eye = camera.global_position
	me.look = -camera.global_transform.basis.z
	me.yaw = player.rotation.y
	me.pitch = camera.rotation.x
	me.crouched = crouched
	me.prone = prone
	me.lantern = story != null and story.gear.lantern_up()
	me.light = light.visible and mood.torch_out <= 0.0 or me.lantern  # a dead flashlight gives nobody away
	me.masked = story != null and story.gear.masked > 0.0
	me.riding = story != null and story.zipline.riding
	me.spores = spore_time > 0.0
	me.wading = wading
	me.swimming = water.swimming
	me.rafting = floaters.rafting and floaters.raft != null
	me.raft_yaw = floaters.raft.rotation.y if me.rafting else 0.0
	me.climbing = not climb_path.is_empty()
	me.climb_end_y = climb_path[climb_path.size()-1].y if me.climbing else player.position.y
	me.perch = perch
	me.leafy = crouched and perch_leafy()
	me.foliage = crouched and perch == null and foliage_hidden(1.5 if prone else 1.0)
	me.canopy = canopy_cover(player.position)
	me.carrying = carrying
	me.invisible = test_invisible
	me.noise = sound.noise
	me.doing = arms.gesture

# Who a creature at `from` deals with: the one it is already after if they are still in play, else the nearest.
func nearest_survivor(from: Vector3, keep = null):
	if keep != null and keep.active() and survivors.has(keep):
		return keep
	var best = null
	var best_distance := INF
	for s in survivors:
		if not s.active():
			continue
		var d: float = from.distance_squared_to(s.position)
		if d < best_distance:
			best = s
			best_distance = d
	return best

# The TreePerch a survivor is in.
func perch_of(s) -> TreePerch:
	return s.perch if s != null else null

# Show a message to one survivor: on this screen if it's the local player, else on theirs.
func tell(s, message: String, seconds := 3.0) -> void:
	if s == null or s.local:
		show_message(message, seconds)
	elif coop != null:
		coop.tell(s, message, seconds)

func update_creature(delta: float, sprinting: bool) -> void:
	refresh_local()
	me.noisy = sprinting
	var f = nearest_survivor(creature.position, hunted if chase or pursuing_perch != null else null)
	if f == null:
		return
	if creature_busy > 0.0:
		creature_busy -= delta
		return
	if f != hunted:
		if hunted != null:
			chase = false
			detection = 0.0
			pursuing_perch = null
			creature_up = false
		hunted = f
	var f_perch := perch_of(f)
	var offset: Vector3 = f.position - creature.position
	var distance := offset.length()
	var inside_cave: bool = hideouts.inside(f.position)
	var hidden: bool = door.visible and inside_cave
	if f.leafy and distance > 5.5 and not f.climbing:
		hidden = true
	if f.foliage:
		hidden = true
	var facing := -creature.basis.z.dot(offset.normalized()) > 0.25
	# Jungle shade hides you; a lit flashlight mostly gives that back.
	var under_canopy: float = f.canopy*(0.15 if f.light else 0.42)
	var sight_range: float = (33.0*(story.gear.SEEN_FURTHER if f.lantern else 1.0) if f.light else (7.0 if f.prone else (10.5 if f.crouched else 20.0))) * (1.0-0.37*swamp_weight(f.position)) * (1.0-under_canopy)
	var seen: bool = not f.invisible and distance < sight_range*(1.8 if f.spores else 1.0) and (facing or distance < 3.0) and (not hidden or f.light or f.spores) and not unseen(creature.position + Vector3.UP * 1.91, f.eye)
	if seen:
		detection = minf(detection + delta * (2.8 if f.light else 1.7) * (0.5 if f.masked else 1.0),1.0)
		if detection >= 1.0:
			if not chase:
				tell(f, "It saw you!")
			chase = true
			target = f.position
			investigate = 5.0
			if f_perch != null:
				pursue_tree(f_perch)
	else:
		detection = maxf(detection - delta * 0.9,0.0)
		investigate = maxf(investigate - delta,0.0)
		if investigate == 0.0 and pursuing_perch == null:
			chase = false
		# It hears you: sprinting within 14 m as before, or any sound of yours that carries this far
		# (sound pass: world/sound.gd noise, from footsteps, bushes, splashes and landings).
		if not f.invisible and distance < maxf(14.0 if f.noisy else 0.0, f.noise) and not chase and investigate < 1.0:
			target = f.position
			investigate = 3.0
	var goal := target
	if investigate <= 0.0 and pursuing_perch == null:
		patrol += delta * 0.15
		goal = field + (axis*cos(patrol) + side*sin(patrol))*8
	var climbing := false
	if pursuing_perch != null and lower_of(pursuing_perch) != landmark_perch:
		var branch_goal := creature_branch_goal()
		goal = branch_goal[0]
		climbing = branch_goal[1]
	elif pursuing_perch != null:
		var top := climb_top(pursuing_perch)
		var feet := pursuing_perch.base
		feet.y = ground_surface_height(feet)
		if not creature_up:
			goal = feet
			if Vector2(creature.position.x-feet.x,creature.position.z-feet.z).length() < 0.45 or creature.position.y > feet.y+0.30:
				goal = top
				climbing = true
				if not warned_climb:
					warned_climb = true
					tell(f, "It's climbing the tree!")
				if creature.position.distance_to(top) < 0.09:
					creature_up = true
		elif f_perch == pursuing_perch:
			goal = f.position if not f.climbing else pursuing_perch.seat
			climbing = true
		elif creature.position.y > feet.y+0.08:
			goal = top if Vector2(creature.position.x-top.x,creature.position.z-top.z).length() > 0.09 else feet
			climbing = true
		else:
			pursuing_perch = null
			creature_up = false
	if door.visible and inside_cave and chase and distance < 5.0:
		goal = hideouts.doorstep()
		door_pressure += delta
		if door_pressure >= 2.5:
			break_door()
			door_pressure = 0.0
	var next := creature.position.move_toward(goal,delta*2.6) if climbing else creature_ground_step(goal, delta*(4.05 if chase else 2.25))
	var step := next - creature.position
	if Vector2(step.x,step.z).length() > 0.001:
		creature.look_at(Vector3(goal.x,creature.position.y,goal.z))
	var moving := step.length_squared() > 0.000001
	if moving:
		creature.position = next
	var clip := "idle"
	if climbing and moving:
		clip = "climb"
	elif moving:
		clip = "run" if chase else "walk"
	elif chase or detection > 0.15:
		clip = "listen"
	elif fmod(patrol*6.0,2.0) > 1.4:
		clip = "scan"
	if creature_anim.current_animation != clip:
		creature_anim.play(clip,0.25)
	if chase and not f.invisible and distance < 1.1 and not blocked(creature.position+Vector3.UP,f.eye,5):
		catch_survivor(f,creature,creature_anim,"Hollow")

# Free-climbing pursuit on an ordinary tree. Returns [goal, climbing].
# Up the trunk on the climbing side to the player's height, round the bark to the player's branch, then out
# along it. A player on another branch draws it back to the trunk first; a player who left the tree draws
# it back down to the ground, where the pursuit ends.
func creature_branch_goal() -> Array:
	var site := pursuing_perch
	var f = hunted if hunted != null else me
	var f_perch := perch_of(f)
	var feet := site.base
	feet.y = ground_surface_height(feet)
	var player_here: bool = f_perch != null and f_perch.trunk == site.trunk
	var target_y: float = f.position.y if player_here else site.seat.y
	if f.climbing and player_here:
		target_y = f.climb_end_y
	var c_trunk := trunk_at(site,creature.position.y)
	var c_out := Vector3(creature.position.x-c_trunk[0].x,0,creature.position.z-c_trunk[0].z)
	var on_trunk: bool = c_out.length() < c_trunk[1]+0.9
	if not creature_up:
		# Walk to the foot, then climb.
		if not warned_climb and not on_trunk and Vector2(creature.position.x-feet.x,creature.position.z-feet.z).length() > 1.05:
			return [feet,false]
		if not warned_climb:
			warned_climb = true
			tell(f, "It's climbing the tree!")
		var top := trunk_point(site,target_y,site.approach)
		if creature.position.distance_to(top) < 0.12:
			creature_up = true
		return [top,true]
	if not player_here:
		# Back to the trunk, then down the climbing side to the ground.
		if not on_trunk:
			return [trunk_point(site,creature.position.y,c_out.normalized()),true]
		if creature.position.y > feet.y+0.08:
			var down := trunk_point(site,creature.position.y,site.approach)
			if Vector2(creature.position.x-down.x,creature.position.z-down.z).length() > 0.12:
				return [down,true]
			return [feet,true]
		pursuing_perch = null
		creature_up = false
		return [creature.position,false]
	var p_trunk := trunk_at(site,f.position.y)
	var p_out := Vector3(f.position.x-p_trunk[0].x,0,f.position.z-p_trunk[0].z)
	var p_dir := p_out.normalized() if p_out.length() > 0.05 else site.heading
	if not on_trunk:
		var same_branch := c_out.normalized().dot(p_dir) > 0.82 and absf(creature.position.y-f.position.y) < 1.6
		if same_branch:
			return [f.position,true]
		return [trunk_point(site,creature.position.y,c_out.normalized()),true]
	# Lined up with the player's branch at their height: commit to walking out (no flip-flopping at the bark).
	var c_dir_now := c_out.normalized() if c_out.length() > 0.05 else site.approach
	if c_dir_now.dot(p_dir) > 0.9 and absf(creature.position.y-(target_y+0.05)) < 0.5:
		return [f.position,true]
	var beside := trunk_point(site,target_y+0.05,p_dir)
	if creature.position.distance_to(beside) > 0.15:
		# Round the bark in short steps so it never cuts through the trunk.
		var c_dir := c_out.normalized() if c_out.length() > 0.05 else site.approach
		var turn := Vector2(c_dir.x,c_dir.z).angle_to(Vector2(p_dir.x,p_dir.z))
		var next_dir := c_dir.rotated(Vector3.UP,-clampf(turn,-0.6,0.6))
		var y := move_toward(creature.position.y,target_y+0.05,1.0)
		return [trunk_point(site,y,next_dir),true]
	return [f.position,true]

func creature_ground_step(goal: Vector3, step_size: float) -> Vector3:
	var direction := Vector3(goal.x-creature.position.x,0,goal.z-creature.position.z)
	if direction.length_squared() < 0.0025:
		return creature.position
	var direction_unit := direction.normalized()
	var chest := creature.position+Vector3.UP*0.96
	for degrees in [0.0,32.0,-32.0,65.0,-65.0,100.0,-100.0]:
		var steer := direction_unit.rotated(Vector3.UP,deg_to_rad(degrees))
		if blocked(chest,chest + steer * minf(0.74,direction.length())):
			continue
		var next := creature.position + steer*minf(step_size,direction.length())
		if Vector2(next.x,next.z).length() >= ISLAND_RADIUS-1.0 or water.too_deep(next):
			continue
		next.y = ground_surface_height(next)
		if absf(next.y-ground_surface_height(creature.position)) > step_size*1.35:
			continue
		return next
	return creature.position

func update_hud(delta: float) -> void:
	hud.step(delta)

# What E does to the thing in front of you.
func action_label(key: String) -> String:
	var own := {"wood": "Take the planks", "climb": "Climb the tree", "descend": "Climb down", "build_door": "Build a door (1 plank)",
		"open_door": "Open the door", "close_door": "Close the door", "revive": "Help them up (hold)"}
	if own.has(key):
		return own[key]
	if floaters.label(key) != "":
		return floaters.label(key)
	return story.label(key) if story != null else key

# Crouched in leaves or bushes with your light off: nothing sees you.
func hidden() -> bool:
	if not crouched or light.visible:
		return false
	return foliage_hidden() if perch == null else perch_leafy() and climb_path.is_empty()

# Expedition island alert: creatures notice you up to 80% faster as it climbs (0 in the rescue).
func alert_boost() -> float:
	return story.threats.alert*0.8 if story != null else 0.0

func foliage_hidden(reach := 1.0) -> bool:
	if story != null and story.sheltered(player.position):
		return true  # inside the keeper's cabin
	if door.visible and hideouts.inside(player.position):
		return true  # in the cave, with the door shut
	for bush in bushes:
		if player.position.distance_squared_to(bush) < 1.05*1.05*reach*reach:
			return true
	for grass in cover:
		if player.position.distance_squared_to(grass) < 1.9*1.9*reach*reach:
			return true
	return false  # (world update: grass is looks only, owner's choice; hiding is as before)

func finish(won: bool, reason: String) -> void:
	if ended:
		return
	ended = true
	if playtest != null:
		playtest.finished(won, reason)
	if won:
		score.once("dawn")
	if kill_creature != null:
		notice.hide()  # shown once the kill has played (see _process)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if coop != null:
		show_message(("ESCAPED" if won else "RUN ENDED") + "\n" + reason + "\n" + coop.end_text(),0.0)
	else:
		show_message(("ESCAPED" if won else "RUN ENDED") + "\n" + reason + "\nPress R for a new island",0.0)
	if story != null and get_tree().get_script() == null:
		play_ending(won if coop == null else me.escaped)

# The last scene (world/ending.gd), and then the words and the question. The checks end at once.
func play_ending(away: bool) -> void:
	ending.setup(self)
	notice.hide()
	playtest.question.hide()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	await ending.play("" if not away else ("skiff" if story.skiff.aboard or me.boat == "skiff" else "ship"))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	notice.show()
	playtest.question.show()

# World v7: points along the generator's rivers (the biggest first), at fractions t of each river's
# length; y is the water level. Story and floaters use these where they used the old two rivers.
func river_points(fractions: Array, rivers_wanted := 2) -> Array:
	var order: Array = gen.rivers.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.widths[a.widths.size()-1] > b.widths[b.widths.size()-1])
	var out: Array = []
	for r in order.slice(0, rivers_wanted):
		var pts: PackedVector3Array = r.points
		for t in fractions:
			out.append(pts[clampi(int(float(t)*(pts.size()-1)), 0, pts.size()-1)])
	return out

# World v7: build timing (set LOWLIGHT_TIMING=1 to print how long each step of build_world took).
var stamp_last := 0
func stamp(label: String) -> void:
	if OS.has_environment("LOWLIGHT_TIMING"):
		var now := Time.get_ticks_msec()
		print("TIMING %-22s %6d ms" % [label, now-stamp_last])
		stamp_last = now

# World v7: the water level of the lake or pool at a basin centre (lakes now sit at many heights).
func lake_surface(at: Vector3) -> float:
	var level: float = gen.water_level_at(at)
	return level if level > -99.0 else -0.23
