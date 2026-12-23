extends Node3D

const DAY := 145.0
const FIRST_DAWN := 32.0
const NIGHT := 245.0
const DEADLINE := 365.0
const ISLAND_RADIUS := 1250.0
const COAST_TREES := ["Stilt-root Mangrove","Windswept Coastal Tree","Forked Rainforest Giant","Salt Palm"]
const HABITAT_TREES := ["Fluted Ironwood","Gatewood","Stormbreak Laurel","Copper Coppice","Whorl Cedar","Ravine Sailwood"]
const SHRUBS := ["Bowcane","Terrace Myrtle","Flood Willow","Pendant Coffee","Needle Cushion","Stone Heather","Gap Candlewood","Nursewood Shoots","Windbreak Scrub"]
const HERBS := ["Folded Lance","Shield Runner","Rain Parasol","Pleated Ground Fan","Jointed Brookwort","Paired Duckleaf","Ribbon Climber","Shingle Creeper","Forked Tassel"]
var habitat_trees: Array = []
var coast_models: Array
var landforms := PackedVector4Array()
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
var proxy_cells := {}
var glow_materials: Array[StandardMaterial3D] = []
const SEGMENTS := 368
const RINGS := 364
var rng := RandomNumberGenerator.new()
var player := CharacterBody3D.new()
var camera := Camera3D.new()
var light := SpotLight3D.new()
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
var canopy_shade := 0.0                 # 0 in the open, 1 deep under a joined jungle canopy (eased)
var branch_platforms: Array[StaticBody3D] = []   # player-built plank platforms up in trees
var jump_requested := false             # Space pressed; applied on the next physics step if standing
const JUMP := 5.4                       # about 0.8 m high with the game's 18 m/s² gravity
const JUMP_CARRYING := 3.4              # the battery's weight keeps it to a hop (about 0.3 m)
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
const BAMBOO := ["Giant Reed Bamboo","Brush Bamboo"]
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
var terrain_body: StaticBody3D
var waters: Array[ShaderMaterial] = []
var rock_noise := FastNoiseLite.new()
var supply_caches: Array[Node3D] = []
const HOWL := preload("res://audio/howl.wav")
const LOWLIGHT_HOWL := preload("res://audio/lowlight_howl.wav")   # the boss has a throat of his own
var howl := AudioStreamPlayer3D.new()
var howl_timer := 7.0
var warned_climb := false
var battery := Node3D.new()
var hud := Label.new()
var prompt := Label.new()
var notice := Label.new()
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
var started := false
var ended := false
var carrying := false
var powered := false
var crouched := false
var wood := 0
var decoys := 2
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
# Expedition mode ("The Last Signal", story/expedition.gd) replaces the six-minute rescue objective.
static var expedition_mode := false  # survives reload_current_scene, so R and X keep or switch the mode
static var mode_read := false        # the "-- --expedition" launch flag is read once
const EXPEDITION_PACE := 0.5         # the expedition's day-night cycle runs at half speed (about 7 minutes)
var story: Node                      # story/expedition.gd in Expedition mode, otherwise null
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
const Prefs := preload("res://ui/prefs.gd")
var menus: Control                    # ui/menus.gd: How to play (H) and Options (O)
var playtest: Control                 # ui/playtest.gd: run reports, the post-run question, F8 notes
var chaos := false                    # --bot=chaos: presses random keys (soak test)
var chaos_clock := 0.0
var chaos_move := Vector3.ZERO
var controls := Label.new()
var hint_box := PanelContainer.new()
var hint_label := Label.new()
var hint_time := 0.0
var hint_clock := 0.0
var caption := Label.new()
var caption_time := 0.0
var bot := false                      # --bot: a scripted test player (co-op smoke test)
static var dev_args_read := false     # --host / --join / --autostart / --quit-after are read once per launch
static var autostart := 0
static var autostart_mode := "rescue"   # --mode=expedition with --autostart

func generate_layout() -> void:
	if world_seed < 0:
		rng.randomize()
		world_seed = rng.seed
	else:
		rng.seed = world_seed
	river_phase = rng.randf_range(0.0,TAU)
	var angle := rng.randf_range(0.0, TAU)
	axis = Vector3(cos(angle), 0, sin(angle))
	side = Vector3(-axis.z, 0, axis.x)
	var fork := rng.randf_range(-190,190)
	var end := rng.randf_range(820,880)
	var west := rng.randf_range(150,196)
	landforms.append(Vector4(35,0,35+west,rng.randf_range(170,237)))
	landforms.append(Vector4(240,fork*.38,240,rng.randf_range(92,174)))
	landforms.append(Vector4(472,fork,216,rng.randf_range(108,205)))
	landforms.append(Vector4(678,fork*.52,200,rng.randf_range(74,175)))
	landforms.append(Vector4(end,rng.randf_range(-100,100),rng.randf_range(130,164),rng.randf_range(100,176)))
	var spur := 1.0 if rng.randf()<.5 else -1.0
	landforms.append(Vector4(460,fork+spur*130,102,150))
	landforms.append(Vector4(488,fork+spur*260,89,88))
	# A low connecting shoal leads to two outlying wooded islets.
	# Shift entire stretches of coast so islands can hook, fork, or widen into two lobes.
	match rng.randi_range(0,3):
		0:
			landforms[3].y = fork+spur*105
			landforms[4].y = fork+spur*196
		1:
			landforms[1].w *= .74
			landforms[3].w *= .65
			landforms[4].w *= 1.47
		2:
			landforms[5].x += 145
			landforms[6].x += 209
			landforms[3].y -= spur*80
	var tip := landforms[4]
	islet_side = -1.0 if fork>0 else 1.0
	landforms.append(Vector4(end+52,tip.y+islet_side*(tip.w+85),32,31))
	landforms.append(Vector4(end+73,tip.y+islet_side*(tip.w+175),38,31))
	river_bend = Vector2(rng.randf_range(1,17),rng.randf_range(1,17))
	river_drift = Vector2(rng.randf_range(-.6,.75),rng.randf_range(-.6,.75))
	field = axis * rng.randf_range(37,41)
	tree = field + side * 17.0
	deck_center = tree + side * 2.65 + axis * 1.35
	cave = field - side * 19.0
	radio = axis * rng.randf_range(96,122) + side * rng.randf_range(-7.0, 7.0)
	dock = -axis*west
	while coast_depth(dock)<5.0: dock += axis
	while coast_depth(dock)>6.0: dock -= axis
	landscape = rng.randi_range(0,3) as Landscape
	var wetland := landscape == Landscape.WETLAND
	swamps = [axis*rng.randf_range(-14,17)+side*rng.randf_range(65,88), -axis*rng.randf_range(24,56)-side*rng.randf_range(64,86)]
	basin_sizes = [Vector2(rng.randf_range(29,43),rng.randf_range(23,36)) if landscape == Landscape.LAKE else Vector2(rng.randf_range(9,18),rng.randf_range(9,16)), Vector2(rng.randf_range(12,22),rng.randf_range(10,18))]
	if wetland:
		for i in range(rng.randi_range(2,4)):
			swamps.append(axis*(75.0 if i%2==0 else -95.0)+side*((105.0+i*8) if i<2 else -95.0)+axis*rng.randf_range(-9,9))
			basin_sizes.append(Vector2(rng.randf_range(9,18),rng.randf_range(8,15)))
	var lake_lobe := landforms[2]
	swamps.append(axis*lake_lobe.x+side*(lake_lobe.y-52))
	basin_sizes.append(Vector2(rng.randf_range(30,78),rng.randf_range(18,46)))
	lake_outlet = swamps.back()
	outlet_direction = (side*rng.randf_range(-1.0,-.6)+axis*rng.randf_range(-1.2,1.2)).normalized()
	outlet_side = Vector3(-outlet_direction.z,0,outlet_direction.x)
	outlet_bend = rng.randf_range(1.5,17)
	outlet_length = 12
	while outlet_length<950 and coast_depth(outlet_point(outlet_length))> -7:
		outlet_length += 2
	for i in range(2):
		var direction := 1.0 if i==0 else -1.0
		var distance_out := river_origin(direction)+10.0
		while distance_out<ISLAND_RADIUS and coast_depth(axis*river_center(direction*distance_out)+side*direction*distance_out)>-4:
			distance_out += 2.0
		river_mouth[i] = distance_out
	# Every island has a waterfall: the second marsh sits on an upland shelf and its stream drops off it.
	fall_height = rng.randf_range(7.5,10.5)
	fall_distance = rng.randf_range(30,42)
	meadow_center = Vector2(rng.randf_range(-110,-66),rng.randf_range(-30,28))
	meadow_size = Vector2(70,53) if landscape == Landscape.GRASSLAND else Vector2(35,21)
	for point in [Vector3(80,23,63), Vector3(-73,21,58), Vector3(29,17,-94)]:
		var center: Vector3 = axis*(point.x+rng.randf_range(-10,10)) + side*(point.z+rng.randf_range(-8,8))
		center.y = point.y + (rng.randf_range(4,9) if landscape == Landscape.GORGE else rng.randf_range(-2,2))
		ridges.append(center)
	for pad in [Vector3(0,10,0), Vector3(tree.x,9,tree.z), Vector3(cave.x,8,cave.z),
			Vector3(field.x,10,field.z), Vector3(radio.x,8,radio.z), Vector3(dock.x,6,dock.z)]:
		landmark_pads.append(pad)
	terrain_noise.seed = rng.randi()
	terrain_noise.frequency = 0.012
	trace_channels()
	fall_edge = -(river_origin(-1.0)+fall_distance+1.0)
	fall_river_u = river_center(fall_edge)
	var marsh_reach := maxf(basin_sizes[1].x,basin_sizes[1].y)
	plateau_inner = minf(swamps[1].dot(side)+marsh_reach+18.0,-40.0)
	var pool_v := fall_edge-9.0
	plunge_pool = axis*river_center(pool_v)+side*pool_v
	plunge_pool.y = river_level(pool_v)
	# Two or three wide open plains (75-150 m radius) on fairly level mainland beyond the rescue area,
	# clear of the lakes, the waterfall shelf and each other.
	var wanted_plains := rng.randi_range(2,3)
	for attempt in range(800):
		if plains.size() >= wanted_plains: break
		# Later attempts try smaller plains, so every island gets its open ground.
		var r := rng.randf_range(75.0,150.0)*lerpf(1.0,0.6,attempt/800.0)
		var c := Vector3(rng.randf_range(150.0,980.0),rng.randf_range(-500.0,500.0),r)
		var centre := axis*c.x+side*c.y
		if coast_depth(centre) < r*0.5+15.0 or plateau_weight(centre) > 0.0: continue
		if plains.any(func(o: Vector3) -> bool: return Vector2(o.x-c.x,o.y-c.y).length() < o.z+r+40.0): continue
		var flat := true
		for k in range(9):
			var q := centre if k == 8 else centre+(axis*cos(k*TAU/8.0)+side*sin(k*TAU/8.0))*r*0.7
			if elevation(q) > 24.0 or swamp_weight(q) > 0.0: flat = false
		if flat: plains.append(c)

func _ready() -> void:
	me.local = true
	var session := net()
	var in_coop: bool = session != null and session.in_match and not session.match_params.is_empty()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed=") and not in_coop:
			world_seed = int(a.get_slice("=", 1))   # replay an island on purpose
	if in_coop:
		world_seed = int(session.match_params["seed"])
		expedition_mode = session.match_params.get("mode", "rescue") == "expedition"
		resume = false
	if not mode_read:
		mode_read = true
		expedition_mode = OS.get_cmdline_user_args().has("--expedition")
	if expedition_mode:
		story = preload("res://story/expedition.gd").new()
		story.g = self
		if resume and not in_coop:
			resume = false
			var saved: Dictionary = story.read_save()
			if not saved.is_empty():
				world_seed = int(saved.seed)
				story.pending = saved
	var build_start := Time.get_ticks_msec()
	generate_layout()
	map_forest()
	build_world()
	add_child(population)
	population.setup(self)
	print("island %d built in %.1f s" % [world_seed, (Time.get_ticks_msec()-build_start)/1000.0])
	if story != null:
		add_child(story)
		story.populate()
	add_child(player)
	player.collision_layer = 2
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.1
	shape.shape = capsule
	shape.position.y = 0.55
	player.add_child(shape)
	player.floor_snap_length = 0.34
	player.floor_max_angle = deg_to_rad(48.0)  # mountainsides up to 48 degrees can be walked up
	player.add_child(camera)
	camera.position.y = 1.65
	camera.fov = 76
	player.look_at(axis*17.0+side*13.0)
	player.position.y = 0.1
	camera.add_child(light)
	light.spot_range = 24
	light.spot_angle = 30
	light.light_energy = 2.4
	light.shadow_enabled = true
	light.light_color = Color("ffddae")
	light.hide()
	howl.stream = HOWL
	howl.volume_db = -8.0
	howl.unit_size = 8.0
	howl.max_distance = 90.0
	add_child(howl)
	setup_build_preview()
	update_light()
	setup_hud()
	island_map = preload("res://ui/island_map.gd").new()
	island_map.game = self
	notice.get_parent().add_child(island_map)
	menus = preload("res://ui/menus.gd").new()
	menus.game = self
	notice.get_parent().add_child(menus)
	playtest = preload("res://ui/playtest.gd").new()
	playtest.game = self
	notice.get_parent().add_child(playtest)
	apply_prefs()
	if session != null:
		session.match_begin.connect(_on_match_begin)
		session.roster_changed.connect(_on_roster_changed)
	if in_coop:
		coop = preload("res://net/coop.gd").new()
		add_child(coop)
		coop.setup(self)
		read_dev_args()   # test options (start time, test downs) before the crew is placed and the run starts
		coop.place_crew()
		if story != null and session.match_params.has("save"):
			story.restore_crew(session.match_params["save"])
		return
	read_dev_args()
	var saved: Dictionary = preload("res://story/expedition.gd").read_save()
	var resume_line := "\nC  continue the saved expedition (day %d)" % int(saved.day) if not saved.is_empty() else ""
	if story != null:
		show_message("LOWLIGHT ISLAND: EXPEDITION\nThe island is dark. Click to start.\nX  switch to the six-minute Rescue     M  play with friends\nH  How to play     O  Options" + resume_line, 0.0)
		if not story.pending.is_empty():
			story.restore(story.pending)
			story.pending = {}
	else:
		show_message("LOWLIGHT ISLAND\nThe island is dark. Click to start.\nX  switch to the Expedition     M  play with friends\nH  How to play     O  Options" + resume_line, 0.0)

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
#   --bot (walk and pick up the battery by script) / --quit-after=SECONDS (print a SMOKE line and quit)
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
	notice.get_parent().add_child(lobby)
	notice.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_lobby() -> void:
	if lobby != null:
		lobby.queue_free()
		lobby = null
	notice.show()

# A fingerprint of the generated island and its creatures: equal on every game in a co-op run.
func world_fingerprint() -> int:
	var parts: Array = [perches.size(), tree_sites.size(), supply_caches.size(), snappedf(battery.position.x, 0.01), snappedf(battery.position.z, 0.01)]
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
	return "perches=%d sites=%d/%d caches=%d battery=%s pop=%d" % [perches.size(), tree_sites.size(), hash(str(sites)), supply_caches.size(), battery.position.snapped(Vector3.ONE*0.01), hash(str(homes))]

func smoke_report() -> void:
	var role := "solo"
	if coop != null:
		role = "host" if coop.is_host else "client"
	var moved := 0.0
	for s in survivors:
		if not s.local:
			moved = maxf(moved, s.position.length())
	print("SMOKE %s players=%d started=%s time=%.1f fingerprint=%d snapshots=%d inputs=%d remote_from_spawn=%.1f local_from_spawn=%.1f carrier=%d carrying=%s" % [
		role, survivors.size(), started, time, coop.built_fingerprint if coop != null else world_fingerprint(), coop.snapshots if coop != null else 0, coop.remote_inputs if coop != null else 0,
		moved, player.position.length(), coop.battery_carrier if coop != null else 0, carrying])
	print("FINGERPRINT " + fingerprint_parts())
	get_tree().quit()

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

func timber(parent: Node3D, pos: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var plank := BoxMesh.new()
	plank.size = size
	var obj := mesh(parent, plank, pos, tint)
	var grain := Vector3(6,6,11)
	if size.y > size.x and size.y > size.z:
		grain = Vector3(13,0.75,13)
	elif size.x > size.z:
		grain.x = 0.75
	else:
		grain.z = 0.75
	surface(obj,tint,grain,0.38)
	return obj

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
	var world := WorldEnvironment.new()
	world.environment = atmosphere
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.sky = Sky.new()
	atmosphere.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	atmosphere.sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky_material.shader = preload("res://sky.gdshader")
	sky_material.set_shader_parameter("cloud_map",preload("res://weather_noise.res"))
	atmosphere.sky.sky_material = sky_material
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	atmosphere.fog_enabled = true
	atmosphere.fog_density = 0.006
	atmosphere.fog_sky_affect = 0.0
	atmosphere.fog_height = 0.5
	# No bloom: it turned specks of sky between swaying leaves into flickering points of light.
	add_child(world)
	add_child(sun)
	add_child(moon)
	sun.shadow_enabled = true
	moon.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 105
	moon.directional_shadow_max_distance = 96
	coast_models = JSON.parse_string(FileAccess.get_file_as_string("res://flora/coast-collection.json"))
	for species in ["Shelfwood","Veil Banyan","Crown Fern","Tide Fern","Amethyst Rosette","Lantern Shelves","Canopy Crossing","Curtain Vine","Lantern Orchid","Young Shelfwood","Arch Palm","Elephant Ear","Creeper Mat"]+CANOPY+BAMBOO+MEADOW+MARGIN+UNDERGROWTH+OUTCROPS+STONES+coast_models:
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
	ecology.setup(self)
	var breeze := ShaderMaterial.new()
	breeze.resource_name="Foliage"
	breeze.shader=preload("res://habitat_wind.gdshader")
	for base in HABITAT_TREES+SHRUBS+HERBS:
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
			material.emission=Color("8f66cf") if name_key!="Amber Cup Cluster" else Color("d69e55")
			mesh_data.surface_set_material(index,material)
			glow_materials.append(material)
			ecology.colors[name_key]=material.emission
	night_basin = lake_outlet + axis*basin_sizes.back().x*1.14
	night_grove_enabled = rng.randf()<.82
	keep_alive()
	build_terrain()
	rock_noise.seed = rng.randi()
	rock_noise.frequency = 2.1
	var rock := rock_mesh()
	karst.setup(self)
	keep_alive()
	karst.place_karst()
	if story != null:
		story.plan()  # reserve the expedition sites before anything is planted
	ecology.reserve_nursewood()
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
	keep_alive()
	build_jungle(grove)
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
	add_tree(tree,29.0,true)
	add_understory(grove)
	keep_alive()
	plant_outer_island()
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
	keep_alive()
	batch_forest()
	build_treehouse()
	for x in [-3.55,3.55]:
		solid_rock(rock,cave+Vector3(x,1.4,-1.15),Vector3(3.2,5.2,4.6))
		solid_rock(rock,cave+Vector3(x,1.5,1.55),Vector3(3.15,4.9,4.8))
		var frame := box(cave+Vector3(signf(x)*2.1,1.1,-2.65),Vector3(0.31,2.25,0.42),Color("5c4b38"))
		surface(frame.get_child(0),Color("5c4b38"),Vector3(13,0.75,13),0.38)
	solid_rock(rock,cave+Vector3(0,3.65,0),Vector3(9.5,3.4,8))
	solid_rock(rock,cave+Vector3(0,1.2,3.45),Vector3(8,4.1,3.4))
	timber(self,cave+Vector3(0,2.1,-2.65),Vector3(4.3,0.24,0.28),Color("69503a"))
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
	door = box(cave + Vector3(0,1.0,-2.65), Vector3(4,2,0.23), Color("755437"))
	door.get_child(0).hide()
	for i in range(10):
		timber(door,Vector3(-1.8+i*0.4,0,0),Vector3(0.395,1.98,0.19),Color("755638").lightened((i%3)*0.035))
	for level in [-0.52,0.55]:
		timber(door,Vector3(0,level,-0.13),Vector3(4.05,0.15,0.1),Color("513822"))
	set_door_closed(false)
	box(radio + Vector3(0,0.8,0), Vector3(1.9,1.6,1.3), Color("474b43"))
	box(radio + Vector3(0,3.5,0), Vector3(0.14,6,0.14), Color("b3a688"), false)
	box(radio + Vector3(0,5.5,0), Vector3(2.7,0.1,0.1), Color("b3a688"), false)
	box(dock - axis * 1.8, Vector3(5,0.22,5), Color("7d634c"))
	box(dock - axis * 3.0 + Vector3.UP * 0.3, Vector3(2.6,0.5,1.4), Color("8eaaa3"), false)
	var wreck_pos := -axis*5.5+side*2.5
	wreck_pos.y=ground_surface_height(wreck_pos)-.06
	box(wreck_pos + Vector3.UP * 0.5, Vector3(4,1,1.8), Color("a3aba0"))
	var wing := box(wreck_pos + Vector3.UP * 0.9, Vector3(1,0.2,6.5), Color("86968d"), false)
	wing.rotation.z = 0.17
	supply_spot = -axis * 3.1 + side * 1.4
	for location in [supply_spot, field-axis*8.0, cave+Vector3.FORWARD*4.2, radio-axis*7.0]:
		var cache := Node3D.new()
		add_child(cache)
		cache.position = location
		cache.position.y=ground_surface_height(cache.position)-.03
		for i in range(4):
			timber(cache,Vector3(0,0.08+i*0.11,0),Vector3(1.1,0.1,0.58),Color("93714c"))
		marker(cache,"PLANKS",0.85)
		supply_caches.append(cache)
	add_child(battery)
	battery.position = field + side * rng.randf_range(-6,6)
	battery.position.y=ground_surface_height(battery.position)
	var casing := BoxMesh.new()
	casing.size = Vector3(0.7,0.46,0.43)
	mesh(battery,casing,Vector3.UP * 0.24,Color("d79543"))
	marker(battery,"BATTERY",0.95)
	marker_at(radio,"RADIO",2.2)
	marker_at(dock,"DOCK",1.6)
	marker_at(tree,"TREEHOUSE",2.2)
	marker_at(cave,"CAVE",3.75)
	for basin in range(swamps.size()):
		var marsh:=swamps[basin]
		marker_at(marsh,"MARSH",1.9)
		for i in range(15):
			var angle := TAU*i/15.0
			var amount := rng.randf_range(0.85,1.06)
			cover.append(marsh + Vector3(cos(angle)*basin_sizes[basin].x*.9,0,sin(angle)*basin_sizes[basin].y*.9)*amount)
	for i in range(28):
		var spot := axis * rng.randf_range(-66,63) + side * rng.randf_range(-36,36)
		if spot.distance_to(cave) > 6 and spot.distance_to(tree) > 5 and spot.length() < 73:
			cover.append(spot)
	for i in range(cover.size()):
		cover[i].y = elevation(cover[i])
	keep_alive()
	add_leaves()
	keep_alive()
	add_grass()
	keep_alive()
	build_cliff_faces()
	add_talus(rock)
	dress_grove()
	build_fall_cliff()
	keep_alive()
	karst.dress_water()
	for plain in plains:
		# A scatter of lone mossy boulders out on each plain.
		for k in range(rng.randi_range(6,12)):
			var a := rng.randf()*TAU
			var p := axis*plain.x+side*plain.y+Vector3(cos(a),0,sin(a))*plain.z*sqrt(rng.randf())*.8
			p.y = ground_surface_height(p)
			if coast_depth(p) > 6.0 and not karst.keep_open(p) and freshwater_distance(p) > 4.0:
				karst.add_boulder(p,rng.randf_range(0.9,2.4),true)
	keep_alive()
	karst.skin_steep()
	karst.flush_cobbles()
	keep_alive()
	refit_blocked_forks()
	build_motes()
	build_creature()
	if story != null:
		story.build()

# Continuous forest follows the long axis of each overlapping island lobe.
func forest_field(p: Vector3) -> float:
	var u := p.dot(axis)
	var v := p.dot(side)
	var inside := -1.0
	for i in range(7):
		var lobe := landforms[i]
		var offset := Vector2((u-lobe.x)/lobe.z,(v-lobe.y)/lobe.w)
		inside = maxf(inside,1.0-offset.length())
	var edge := 0.16+0.095*sin(u*.017+river_phase)+0.055*sin(v*.039-u*.013)
	return inside-edge-1.4*plain_weight(p)

# The open plains: 1 well inside one, 0 outside, with a wavy forest edge.
func plain_weight(p: Vector3) -> float:
	var amount := 0.0
	for plain in plains:
		var offset := Vector2(p.dot(axis)-plain.x,p.dot(side)-plain.y)
		var a := atan2(offset.y,offset.x)
		var reach := plain.z*(1.0+0.16*sin(3.0*a+plain.x*.01)+0.08*sin(7.0*a+plain.y*.02))
		amount = maxf(amount,1.0-smoothstep(0.55,1.0,offset.length()/reach))
	return amount

func regional_cover(p: Vector3) -> float:
	return smoothstep(forest_cut-.08,forest_cut+.08,forest_field(p))

func map_forest() -> void:
	var cells := {}
	var values := PackedFloat32Array()
	for x in range(-27,132):
		for z in range(-66,67):
			var p:=axis*(x*8.0)+side*(z*8.0)
			if coast_depth(p)<0: continue
			var score:=forest_field(p)
			if reserved_lowland(p) and freshwater_distance(p)>14: score=-2
			values.append(score)
			cells[Vector2i(x,z)]=score
	values.sort()
	forest_cut=values[floori(values.size()*.45)]  # about 55% of the land is forest (owner's mix: 55 forest / 30 open / 15 rock)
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
func freshwater_distance(p: Vector3) -> float:
	var distance := INF
	for i in swamps.size():
		var delta := Vector2(p.x-swamps[i].x,p.z-swamps[i].z)/basin_sizes[i]
		distance=minf(distance,(delta.length()-1.0)*minf(basin_sizes[i].x,basin_sizes[i].y))
	var down := (p-lake_outlet).dot(outlet_direction)
	if down>0 and down<outlet_length: distance=minf(distance,absf((p-outlet_point(down)).dot(outlet_side))-6)
	var v := p.dot(side)
	if absf(v)>river_origin(v) and absf(v)<river_mouth[0 if v>=0 else 1]:
		distance=minf(distance,absf(p.dot(axis)-river_center(v))-3)
	return distance

func habitat_at(p: Vector3) -> int:
	var key := Vector2i(floori(p.x/128),floori(p.z/128))
	if not habitat_tiles.has(key): return 1
	var tile: PackedByteArray = habitat_tiles[key]
	return tile[floori(fposmod(p.z,128)/4)*33+floori(fposmod(p.x,128)/4)]

const HABITAT_PALETTES := [
	["Pendant Coffee","Terrace Myrtle","Rain Parasol","Pleated Ground Fan","Shield Runner","Sword Fern"],
	["Gap Candlewood","Bowcane","Folded Lance","Nursewood Shoots","Terrace Myrtle","Meadow Hairgrass"],
	["Flood Willow","Jointed Brookwort","Bowcane","Bank Maidenhair","Shield Runner","Silver Bank Grass"],
	["Stone Heather","Windbreak Scrub","Pendant Coffee","Folded Lance","Nursewood Shoots","Creeper Mat"]
]
func habitat_plant(p: Vector3, habitat: int, sample: int) -> String:
	var palette: Array = HABITAT_PALETTES[habitat]
	var patch := terrain_noise.get_noise_2d(p.x*1.25-41,p.z*1.25+52)
	var dominant := clampi(floori((patch+.55)*5.0),0,4)
	var index := dominant if rng.randf()<.48 else (sample+rng.randi_range(1,5))%6
	var base: String = palette[index]
	if rng.randf()<.12:
		base = ALL_GROUND[rng.randi()%ALL_GROUND.size()]  # every ground model turns up everywhere
	return variant(base) if base in SHRUBS or base in HERBS else base

# ---- Karst jungle planting (v3) ----
# Names from MODEL-LIST.md, each drawn by an existing model until its own GLB is baked into flora/.
const MODEL_SLOTS := {
	"Purple Bamboo Stand A": "Giant Reed Bamboo", "Purple Bamboo Stand B": "Brush Bamboo",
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
# Needle Cushion is left out: its hundreds of fine needles shimmer into specks of light at night.
const ALL_GROUND := ["Bowcane","Terrace Myrtle","Flood Willow","Pendant Coffee","Stone Heather","Gap Candlewood","Nursewood Shoots","Windbreak Scrub",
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

# Planted banks, bamboo groves, colour beds, night-glowing groups, and ferns crowding each rock's foot.
func plant_karst_jungle(plants: Dictionary) -> void:
	var bank_mix := ["Split-Leaf Monstera","Bank Maidenhair","Jointed Brookwort","Jungle Tall Grass","Tide Fern","Flood Willow","Broad-Leaf Carpet","Waterside Reeds"]
	# Stream and outlet banks, just above the water, left open at fords and crossings.
	var stations: Array = []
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
			q.y = (fall_height if i==1 else 0.0)-.22
			add_jungle_plant(plants,slot("Lily Pad Cluster"),Transform3D(Basis(Vector3.UP,rng.randf()*TAU),q))
	# Bamboo groves, colour beds and glowing groups, all inside the forest.
	var groves := 0
	var beds := 0
	for attempt in range(1400):
		var c := axis*rng.randf_range(-150,1040)+side*rng.randf_range(-540,540)
		var forest := regional_cover(c)
		if forest<.45 and not jungles.any(func(j: Vector4) -> bool: return Vector2(j.x-c.x,j.z-c.z).length()<j.w): continue
		if not open_ground(Vector3(c.x,ground_surface_height(c),c.z)) or karst.in_rock(c,3.0) or c.length()<40: continue
		if groves<16 and attempt%5==0:
			groves += 1
			var stand := slot("Purple Bamboo Stand A" if rng.randf()<.6 else "Purple Bamboo Stand B")
			for j in range(rng.randi_range(2,5)):
				var q := bed_spot(c,rng.randf_range(4.0,9.0))
				if open_ground(q) and tree_clearance(q,1.2) and not karst.in_rock(q):
					add_jungle_plant(plants,stand,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.85,1.3)),q))
		elif beds<44 and attempt%3!=0:
			beds += 1
			var kind := slot(ACCENTS[rng.randi()%ACCENTS.size()])
			var reach := rng.randf_range(2.0,5.0)
			for j in range(rng.randi_range(3,8)):
				var q := bed_spot(c,reach)
				if open_ground(q):
					add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.8,1.3)),q))
	# No glowing plant groups: with the stand-in models their tiny glowing buds read as lights stuck
	# on bushes (owner's playtest). Night light comes from the fireflies until the glow models arrive.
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

func grow_continuous_forest(plants: Dictionary) -> void:
	var local_species := {}
	for u in range(104,1030,13):
		for v in range(-510,530,13):
			var p := axis*(u+rng.randf_range(-6,6))+side*(v+rng.randf_range(-6,6))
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
			var kind_name: String = (["Shelfwood","Veil Banyan","Crown Fern"]+CANOPY+COAST_TREES+habitat_trees)[species]
			var height: float = skeletons[kind_name].height*rng.randf_range(.8,1.25)
			if trail>3.8 and tree_clearance(p,6) and add_tree(p,height,false,species):
				used.append(species)
				if used.size()>5:used.pop_front()
				local_species[cell]=used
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
				var station: Array = trunk_at(site,site.trunk.y+1.4)
				var normal := site.pose.basis.z.normalized()
				var bark_pos: Vector3 = station[0]+normal*float(station[1])
				add_jungle_plant(plants,variant("Ribbon Climber" if u%3 else "Shingle Creeper"),Transform3D(site.pose.basis.orthonormalized(),bark_pos))
			if habitat==1 and u%64==44 and trail>14 and tree_clearance(p,2.0):
				var log_pose:=Transform3D(Basis(Vector3.UP,river_phase+v).scaled(Vector3.ONE*.54),Vector3(p.x,ground_surface_height(p)-.12,p.z))
				add_jungle_plant(plants,"Fallen Trunk Crossing",log_pose)
			var colony := p+axis*rng.randf_range(-5,5)+side*rng.randf_range(-5,5)
			for j in range(13 if habitat==0 and cover_weight>.80 else 30):
				var q := colony+Vector3(rng.randf_range(-4,4),0,rng.randf_range(-4,4))
				if on_forest_walk(q) or coast_depth(q)<3 or reserved_lowland(q) or swamp_weight(q)>.3: continue
				q.y = ground_surface_height(q)-.025
				if q.y<-.22: continue
				var plant := habitat_plant(q,habitat,j)
				if cover_weight<.65 and j%3==0: plant=variant(["Bowcane","Gap Candlewood","Windbreak Scrub"][j%5%3])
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
				var kind: String=["Bank Maidenhair","River Elephant Ear","Silver Bank Grass","Jointed Brookwort","Flood Willow","Shield Runner"][j%6]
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
			var kind := variant("Flood Willow") if i%3 else "Understory Fan Palm"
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

func build_canopy_proxies() -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	var crown := SphereMesh.new()
	crown.radial_segments=7
	crown.rings=3
	var source := crown.get_mesh_arrays()
	for cell in proxy_cells:
		var builder:=SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for entry in proxy_cells[cell]:
			var pose: Transform3D=entry[0]
			var limbs: Array=skeletons[entry[1]].branches
			for j in range(1,limbs.size(),2):
				var limb: Dictionary=limbs[j]
				var center:=pose*sk_point(limb.points[3])
				var width:=pose.basis.x.length()*(5.2+1.8*sin(j*2.4))
				var color:=Color("36552e").lerp(Color("657a41"),.5+.5*sin(j+center.x))
				for idx in source[Mesh.ARRAY_INDEX]:
					var vertex: Vector3=source[Mesh.ARRAY_VERTEX][idx]
					builder.set_color(color)
					builder.set_normal(source[Mesh.ARRAY_NORMAL][idx])
					builder.add_vertex(center+vertex*Vector3(width,2.7,width))
		builder.index()
		var instance:=MeshInstance3D.new()
		instance.mesh=builder.commit()
		instance.material_override=mat
		instance.add_to_group("canopy_horizon")
		instance.visibility_range_begin=195
		instance.visibility_range_begin_margin=8
		instance.visibility_range_end=950
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	proxy_cells.clear()

func plant_outer_island() -> void:
	var plants := {}
	var grove_bias := rng.randf_range(-.13,.13)
	grow_continuous_forest(plants)
	dress_watercourses(plants)
	plant_karst_jungle(plants)
	ecology.dress(plants)
	var highest := -INF
	for site in perches:
		if site.kind in habitat_trees and site.higher.seat.y>highest:
			highest=site.higher.seat.y
			overlook_tree=site
	build_canopy_proxies()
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
		var u := rng.randf_range(-215,1050)
		var v := rng.randf_range(-570,570)
		var p := axis*u+side*v
		var depth := coast_depth(p)
		if depth < -3 or absf(v)<8 and u<150 or p.length()<60: continue
		p.y = ground_surface_height(p)
		var slope := ground_grade(p)
		var basis_y := Basis(Vector3.UP,rng.randf()*TAU)
		if depth<8 and slope<.57 and rocks_placed<100:
			var kind: String = coast_models[rocks_placed%6]
			var stone := place_flora(kind,Transform3D(basis_y,p-Vector3.UP*.22),230)
			stone.create_trimesh_collision()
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
					if glowing_hollow(p) and i%7==0: add_jungle_plant(plants,"Luminous Shelf Fan",Transform3D(basis_y,site.pose*sk_point(skeletons[site.kind].trunk[2])))
		for j in range(22):
			var leaf_pos := p+axis*rng.randf_range(-8,8)+side*rng.randf_range(-8,8)
			leaf_pos.y = ground_surface_height(leaf_pos)
			if leaf_pos.y<-.38: continue
			var plant: String = MEADOW[(i+j)%MEADOW.size()] if forest<-.14 else ["Understory Fan Palm","Tide Fern","Elephant Ear","Creeper Mat"][j%4]
			if depth<26: plant = "Tidal Sedge"
			elif forest>=-.14: plant = habitat_plant(leaf_pos,habitat_at(leaf_pos),j)
			add_jungle_plant(plants,plant,Transform3D(basis_y,leaf_pos))
	for i in range(swamps.size()):
		var water_y := (fall_height if i==1 else 0.0)-.23
		for j in range(12):
			var ang := rng.randf()*TAU
			var pos := swamps[i]+Vector3(cos(ang)*basin_sizes[i].x*.68,water_y,sin(ang)*basin_sizes[i].y*.68)
			add_jungle_plant(plants,variant("Paired Duckleaf") if j%3!=0 else "Floating Leaf Raft",Transform3D(Basis(Vector3.UP,ang),pos))
	for i in range(2):
		var sign_v := 1.0 if i==0 else -1.0
		var v := sign_v*lerpf(river_origin(sign_v),river_mouth[i],.52)
		var center := axis*river_center(v)+side*v
		var a := center-axis*12
		var b := center+axis*12
		a.y = ground_surface_height(a)
		b.y = ground_surface_height(b)
		var span := b-a
		var lateral := span.normalized().cross(Vector3.UP)
		var width := 14.0 if i==0 else 15.0
		var pose := Transform3D(Basis(span/width,Vector3.UP,lateral),(a+b)*.5)
		var crossing := place_flora("Fallen Trunk Crossing" if i==0 else "Braided Canopy Limb",pose,160)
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
	for row in range(-17,34):
		for col in range(-22,23):
			var center := axis*(row*32+swarm.randf_range(-10,10))+side*(col*32+swarm.randf_range(-10,10))
			if coast_depth(center)<2: continue
			for j in (5 if swamp_weight(center)>.2 else 3):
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
	for i in range(7):
		var t := i/7.0
		var next := (i+1)/7.0
		var a := bridge.transform*Vector3(-14+28*t,6.2+0.85*sin(t*TAU),0.55*sin(t*TAU)+0.92)
		var b := bridge.transform*Vector3(-14+28*next,6.2+0.85*sin(next*TAU),0.55*sin(next*TAU)+0.92)
		place_flora("Curtain Vine",Transform3D(Basis((b-a)/6.0,Vector3.UP,bridge_basis.z),a),90.0)

func add_talus(rock: Mesh) -> void:
	for ridge in ridges:
		for i in range(19):
			var u := rng.randf_range(-28.0,28.0)
			var front := -10.0 + 1.5*sin(u*0.17) + 0.72*sin(u*0.41)
			var toe := Vector3(ridge.x,0,ridge.z)+axis*u+side*(front-rng.randf_range(1.8,9.5))
			var size := rng.randf_range(0.45,2.5)
			toe.y = elevation(toe)+size*0.13
			var stone: String = OUTCROPS[i%5] if i%2==0 else STONES[i%5]
			solid_rock(flora[stone],toe,Vector3(size*1.8,size*0.78,size))

func build_cliff_faces() -> void:
	# A bedded limestone wall along the steep front of each escarpment (the rear stays a walkable ramp).
	for ridge in ridges:
		var center := Vector3(ridge.x,0,ridge.z)
		var feet := PackedVector3Array()
		var tops := PackedFloat32Array()
		var u := -27.0
		while u <= 27.0:
			var front := -10.0 + 1.5*sin(u*0.17) + 0.72*sin(u*0.41)
			var foot := center+axis*u+side*(front-0.4)
			foot.y = elevation(foot)
			feet.append(foot)
			tops.append(elevation(center+axis*u+side*(front+3.6)))
			u += 2.7
		karst.add_rock_body(karst.cliff_wall(feet,tops,-side,4.0),Transform3D.IDENTITY)

# The cliff the waterfall drops over, with a notch where the stream runs, and boulders round the pool.
func build_fall_cliff() -> void:
	var lake_u := swamps[1].dot(axis)
	var feet := PackedVector3Array()
	var tops := PackedFloat32Array()
	var u := lake_u-46.0
	while u <= lake_u+46.0:
		var edge := fall_edge+3.0*sin((u-fall_river_u)*0.07)
		var foot := axis*u+side*(edge-1.7)
		foot.y = elevation(foot)
		feet.append(foot)
		var top := elevation(axis*u+side*(edge+2.2))
		tops.append(foot.y if absf(u-fall_river_u) < 5.5 else top)
		u += 2.6
	karst.add_rock_body(karst.cliff_wall(feet,tops,-side,4.5),Transform3D.IDENTITY)
	ecology.fall_landforms()
	for k in range(14):
		var a := TAU*k/14.0
		var dir := Vector3(cos(a),0,sin(a))
		if dir.dot(-side) > 0.55:
			continue  # the pool's outlet
		var p := plunge_pool+dir*rng.randf_range(10.5,13.5)
		p.y = ground_surface_height(p)
		karst.add_boulder(p,rng.randf_range(1.0,2.6),true)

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

func swamp_weight(pos: Vector3) -> float:
	var amount := 0.0
	for i in range(swamps.size()):
		var marsh:=swamps[i]
		var delta := Vector2(pos.x-marsh.x,pos.z-marsh.z)/basin_sizes[i]
		var radius := delta.length()/shore_scale(i,atan2(delta.y,delta.x))
		amount = maxf(amount,1.0-smoothstep(0.5,1.0,radius))
	return amount

# Lake and marsh shores wander in and out with angle, so no basin is a clean oval.
# water.gdshader repeats the same formula (shore_phase) to trim the water surface.
func shore_phase(i: int) -> Vector3:
	var c := swamps[i]
	return Vector3(fposmod(c.x*.0137+c.z*.021,TAU),fposmod(c.x*.029-c.z*.011+1.7,TAU),fposmod(c.z*.017+2.9,TAU))

func shore_scale(i: int, angle: float) -> float:
	var ph := shore_phase(i)
	return 1.0+0.14*sin(3.0*angle+ph.x)+0.08*sin(5.0*angle+ph.y)+0.04*sin(8.0*angle+ph.z)

# 1 on the waterfall's upland shelf, 0 off it; the downstream edge is a cliff along the fall line.
func plateau_weight(pos: Vector3) -> float:
	if fall_height <= 0.0:
		return 0.0
	var u := pos.dot(axis)
	var v := pos.dot(side)
	var edge := fall_edge+3.0*sin((u-fall_river_u)*0.07)
	var cliff := smoothstep(edge-1.5,edge+1.5,v)
	var inner := 1.0-smoothstep(plateau_inner,plateau_inner+maxf(40.0,fall_height*3.3),v)
	var half := 62.0+10.0*sin(v*0.05+river_phase)
	var flank := 1.0-smoothstep(half-18.0,half+maxf(20.0,fall_height*2.7),absf(u-swamps[1].dot(axis)))
	return cliff*inner*flank

func coast_depth(pos: Vector3) -> float:
	var u := pos.dot(axis)
	var v := pos.dot(side)
	var warped_u := u+16*sin(v*.018+river_phase)+8*cos(v*.039+u*.011)
	var warped_v := v+18*sin(u*.017-river_phase)+8*cos(u*.036+v*.016)
	var depth := -INF
	for lobe in landforms:
		var shore_weight := smoothstep(85,145,minf(lobe.z,lobe.w))
		var delta := Vector2((lerpf(u,warped_u,shore_weight)-lobe.x)/lobe.z,(lerpf(v,warped_v,shore_weight)-lobe.y)/lobe.w)
		var ridge_depth := (1.0-delta.length())*minf(lobe.z,lobe.w)
		var blend := maxf(0,42-absf(depth-ridge_depth))/42
		depth = maxf(depth,ridge_depth)+blend*blend*10.5
	return depth + 5*sin(u*.044+river_phase)*cos(v*.036)+3*sin(v*.078+u*.025)

func outlet_point(distance_down: float) -> Vector3:
	return lake_outlet + outlet_direction*distance_down+outlet_side*outlet_bend*(sin(distance_down*.028+river_phase)-sin(river_phase))

func elevation(pos: Vector3) -> float:
	var flat := Vector2(pos.x,pos.z)
	var h := 1.6 + terrain_noise.get_noise_2d(pos.x,pos.z)*1.6
	for ridge in ridges:
		var across := flat-Vector2(ridge.x,ridge.z)
		var u := across.dot(Vector2(axis.x,axis.z))
		var v := across.dot(Vector2(side.x,side.z))
		if absf(u) > 42.0 or v < -16.0 or v > 75.0:
			continue
		var front := -10.0 + 1.5*sin(u*0.17) + 0.72*sin(u*0.41)
		var face := smoothstep(front,front+3.2,v)
		var ramp := 1.0-smoothstep(0.0,73.0,v)
		var ends := 1.0-smoothstep(16.0,42.0,absf(u))
		h += ridge.y*face*ramp*ends
	var pad_keep := 1.0   # 0 on a landmark's flattened pad, 1 away from every pad
	for pad in landmark_pads:
		var t := smoothstep(pad.y,pad.y+12.0,flat.distance_to(Vector2(pad.x,pad.z)))
		h *= t
		pad_keep *= t
	if fall_height > 0.0:
		# The upland the waterfall drops from: a broad shelf around the second marsh, walkable up its
		# sides and toward the crash, ending downstream in a cliff at the fall. It doesn't lift a landmark's
		# pad: on some islands its fringe reached the cave and raised the floor a metre inside it.
		var shelf := fall_height+1.0+0.7*terrain_noise.get_noise_2d(pos.x*.6+41,pos.z*.6)
		h = lerpf(h,maxf(h,shelf),plateau_weight(pos)*pad_keep)
	for i in range(swamps.size()):
		var marsh:=swamps[i]
		var delta := (flat-Vector2(marsh.x,marsh.z))/basin_sizes[i]
		var shore := delta.length()/shore_scale(i,atan2(delta.y,delta.x))
		h = lerpf(fall_height if i==1 else 0.0,h,smoothstep(0.95,1.57,shore))
	var depth := coast_depth(pos)
	var u_far := pos.dot(axis)
	if u_far>160:
		var range_weight := smoothstep(160,295,u_far)
		var crest := pos.dot(side)-landforms[2].y*.72-60*sin(u_far*.009+river_phase)
		# The range rises over ~80 m on its front (was 23 m, too steep to walk), so most of it can be
		# climbed on foot; its ledges are soft steps rather than 6 m walls.
		var ridge_weight := smoothstep(-145,5,crest)*(1.0-smoothstep(8,180,crest))
		var warp := terrain_noise.get_noise_2d(pos.x*.36+128,pos.z*.36-80)
		var spine := pow(1.0-absf(terrain_noise.get_noise_2d(pos.x*.40+warp*24,pos.z*.40)),3.0)
		var shoulder := smoothstep(270,490,u_far)*ridge_weight
		var ledge := spine*17.0
		var stepped := floorf(ledge/5.0)*5.0+smoothstep(0.0,1.0,fposmod(ledge,5.0)/5.0)*5.0
		h += shoulder*lerpf(ledge,stepped,0.08)
		h += range_weight*(6+5*terrain_noise.get_noise_2d(pos.x*.29,pos.z*.29)+ridge_weight*(40+22*sin(u_far*.017+river_phase)))
	if u_far>160:
		var last_lake := swamps.size()-1
		var lake_distance := ((flat-Vector2(lake_outlet.x,lake_outlet.z))/basin_sizes[last_lake]).length()
		h *= smoothstep(.92,1.9,lake_distance)
		var downstream := (pos-lake_outlet).dot(outlet_direction)
		if downstream>0 and downstream<=outlet_length:
			# Gorge sides wide enough to walk down to the water (was a 17 m drop from the ridge).
			var bank := absf((pos-outlet_point(downstream)).dot(outlet_side))
			h = lerpf(lerpf(-.8,-1.9,downstream/outlet_length),h,smoothstep(5,5+maxf(17.0,h*1.3),bank))
	var coast := 1.0-smoothstep(-6,12,depth)
	coast *= smoothstep(3.1,10.0,flat.distance_to(Vector2(dock.x,dock.z)))
	h = lerpf(h,-2.9,coast)-0.65*swamp_weight(pos)
	var v := pos.dot(side)
	var distance_down := absf(v)-river_origin(v)
	if distance_down > 0.0 and absf(v)<=river_mouth[0 if v>=0 else 1]:
		var offset := absf(pos.dot(axis)-river_center(v))
		var channel := (1.0-smoothstep(2.7,12.0,offset))*smoothstep(0.0,12.0,distance_down)
		var bed:=river_level(v)-0.33
		if fall_height>0 and v<0:
			# Cut the lip slightly upstream so interpolated terrain cannot poke through falling water.
			bed=minf(bed,river_level(v-3.0)-.4)
		h = lerpf(h,bed,channel)
		if fall_height>0 and v<0:
			# Plunge pool at the foot of the fall.
			var pool := 1.0-smoothstep(8.0,13.0,flat.distance_to(Vector2(plunge_pool.x,plunge_pool.z)))
			h = lerpf(h,plunge_pool.y-0.9,pool)
	var tip := landforms[4]
	if u_far>tip.x and (pos.dot(side)-tip.y)*islet_side>0:
		var local := Vector2(u_far,pos.dot(side))
		var end := Vector2(landforms[-1].x,landforms[-1].y)
		var start := Vector2(tip.x+34,tip.y+islet_side*tip.w*.78)
		var shore_path := local.distance_to(Geometry2D.get_closest_point_to_segment(local,start,end))
		h = maxf(h,lerpf(-1.23,-2.9,smoothstep(19,31,shore_path)))
	return h

func river_origin(v: float) -> float:
	return absf(swamps[0 if v>=0 else 1].dot(side))

# Choose the lower shoulder of each bend within its drainage corridor. Keep
# lake mouths and established bridge crossings anchored to the original channel.
func trace_channels() -> void:
	for bank in 2:
		var sign_v:=1.0 if bank==0 else -1.0
		var line:=PackedVector2Array()
		var previous:=natural_river_center(sign_v*river_origin(sign_v))
		for meter in range(0,ceili(river_mouth[bank]-river_origin(sign_v))+3,2):
			var v:=sign_v*(river_origin(sign_v)+meter)
			var center:=natural_river_center(v)
			var best:=INF
			var lowest:=center
			for offset in [-4,-2,0,2,4]:
				var u:=center+float(offset)*smoothstep(3,15,meter)*(1.0-smoothstep(river_mouth[bank]-14,river_mouth[bank],absf(v)))
				var point:=axis*u+side*v
				var grade:=terrain_noise.get_noise_2d(point.x,point.z)*1.6+.05*absf(u-previous)+.025*absf(offset)
				if grade<best:
					best=grade
					lowest=u
			previous=lerpf(previous,lowest,.58)
			line.append(Vector2(previous,river_level(v)))
		river_paths.append(line)

func river_center(v: float) -> float:
	var bank:=0 if v>=0 else 1
	if river_paths.size()!=2: return natural_river_center(v)
	var line:=river_paths[bank]
	var t:=clampf((absf(v)-river_origin(v))*.5,0,line.size()-1)
	var i:=floori(t)
	return lerpf(line[i].x,line[mini(i+1,line.size()-1)].x,t-i)

func natural_river_center(v: float) -> float:
	var d := maxf(0.0,absf(v)-river_origin(v))
	return swamps[0 if v>=0 else 1].dot(axis) + river_bend[0 if v>=0 else 1]*(sin(d*.037+river_phase)-sin(river_phase)) + river_drift[0 if v>=0 else 1]*d

func river_level(v: float) -> float:
	var head := fall_height*(1.0-smoothstep(fall_distance,fall_distance+2.0,absf(v)-river_origin(v))) if v<0 else 0.0
	return head+lerpf(-0.23,-1.22,smoothstep(river_origin(v)+10,river_mouth[0 if v>=0 else 1]-4,absf(v)))

func reserved_lowland(pos: Vector3) -> bool:
	var v := pos.dot(side)
	var meadow := (Vector2(pos.dot(axis),v)-meadow_center)/meadow_size
	return meadow.length_squared()<1.0 or (absf(v)>river_origin(v) and absf(pos.dot(axis)-river_center(v))<8.0)

func build_stream(sign_v: float) -> void:
	var mesh_builder := SurfaceTool.new()
	mesh_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := PackedVector3Array()
	for i in range(95):
		var v := sign_v*lerpf(river_origin(sign_v)+4.0,river_mouth[0 if sign_v>0 else 1],float(i)/94.0)
		var mid := axis*river_center(v)+side*v+Vector3.UP*river_level(v)
		var row := PackedVector3Array([mid-axis*9.0,mid+axis*9.0])
		if not last.is_empty():
			var points := [last[0],row[1],last[1],last[0],row[0],row[1]]
			if sign_v > 0:
				points.reverse()
			for point in points:
				mesh_builder.set_normal(Vector3.UP)
				mesh_builder.add_vertex(point)
		last = row
	var stream := mesh(self,mesh_builder.commit(),Vector3.ZERO,Color.WHITE)
	var mat := waters[0].duplicate() as ShaderMaterial
	mat.set_shader_parameter("current",Vector2(side.x,side.z)*sign_v*0.74)
	stream.material_override = mat
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	waters.append(mat)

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

# Indexed 128 m tiles, with exactly the same diagonals in rendering, physics and rooting.
func build_terrain() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://terrain.gdshader")
	mat.set_shader_parameter("island_axis",Vector2(axis.x,axis.z))
	var basins := PackedVector4Array()
	for i in 8:
		basins.append(Vector4(swamps[i].x,swamps[i].z,basin_sizes[i].x,basin_sizes[i].y) if i<swamps.size() else Vector4(9999,9999,1,1))
	mat.set_shader_parameter("basins",basins)
	terrain_body = StaticBody3D.new()
	terrain_body.collision_layer = 9
	add_child(terrain_body)
	var indices := PackedInt32Array()
	for z in CHUNK:
		for x in CHUNK:
			var i := z*(CHUNK+1)+x
			indices.append_array(PackedInt32Array([i,i+1,i+CHUNK+1,i+1,i+CHUNK+2,i+CHUNK+1]))
	for cz in range(-10,10):
		for cx in range(-10,10):
			var corner := Vector3(cx*128,0,cz*128)
			if coast_depth(corner+Vector3(64,0,64)) < -115: continue
			var heights := PackedFloat32Array()
			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			var habitats := PackedByteArray()
			for z in range(CHUNK+1):
				for x in range(CHUNK+1):
					var p := corner+Vector3(x*GRID_STEP,0,z*GRID_STEP)
					var y := elevation(p)
					heights.append(y)
					vertices.append(Vector3(x*GRID_STEP,y,z*GRID_STEP))
					var coast := coast_depth(p)
					var wet := freshwater_distance(p)
					var closure := regional_cover(p)*smoothstep(4,22,coast)
					colors.append(Color(closure,1.0-smoothstep(2,16,wet),1.0-smoothstep(4,11,coast),1))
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
			height_tiles[Vector2i(cx,cz)] = heights
			habitat_tiles[Vector2i(cx,cz)] = habitats
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=vertices
			arrays[Mesh.ARRAY_NORMAL]=normals
			arrays[Mesh.ARRAY_COLOR]=colors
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
	add_water(Vector3(0,-1.22,0),Vector2(3400,3400),false)
	for i in range(swamps.size()):
		add_water(swamps[i]+Vector3.UP*((fall_height if i==1 else 0.0)-.23),basin_sizes[i]*2.0,true,shore_phase(i))
	if fall_height>0:
		add_water(plunge_pool,Vector2(26,26),true,Vector3.ZERO,0.0)

	build_stream(1.0)
	build_stream(-1.0)
	build_lake_outlet()
	if fall_height>0:
		var v:=-(river_origin(-1)+fall_distance+2)
		var mist:=MeshInstance3D.new()
		var sheet:=QuadMesh.new()
		sheet.size=Vector2(10,3)
		mist.mesh=sheet
		mist.position=axis*river_center(v)+side*v+Vector3.UP*(river_level(v)+1.1)
		var spray:=ShaderMaterial.new()
		spray.shader=preload("res://waterfall_mist.gdshader")
		mist.material_override=spray
		mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist.visibility_range_end=165
		add_child(mist)

func build_lake_outlet() -> void:
	var ribbon := SurfaceTool.new()
	ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := PackedVector3Array()
	for i in range(129):
		var t := i/128.0
		var center := outlet_point(t*outlet_length)+Vector3.UP*lerpf(-.23,-1.22,t)
		var row := PackedVector3Array([center+outlet_side*9,center-outlet_side*9])
		if i>0:
			for point in [last[0],row[1],row[0],last[0],last[1],row[1]]:
				ribbon.set_normal(Vector3.UP)
				ribbon.add_vertex(point)
		last = row
	var surface_mesh := mesh(self,ribbon.commit(),Vector3.ZERO,Color.WHITE)
	var water := waters[0].duplicate() as ShaderMaterial
	water.set_shader_parameter("current",Vector2(outlet_direction.x,outlet_direction.z)*.74)
	surface_mesh.material_override = water
	surface_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	waters.append(water)

func add_water(pos: Vector3, size: Vector2, marsh: bool, phase := Vector3.ZERO, wander := 1.0) -> void:
	var plane := PlaneMesh.new()
	plane.size = size*(1.25 if marsh else 1.0)  # room for the shore to wander outward
	var water := mesh(self,plane,pos,Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://water.gdshader")
	mat.set_shader_parameter("marsh",marsh)
	mat.set_shader_parameter("basin_radius",size*.5)
	mat.set_shader_parameter("shore_phase",phase)
	mat.set_shader_parameter("shore_wander",wander if marsh else 0.0)
	mat.set_shader_parameter("ripple_map",preload("res://weather_noise.res"))
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	waters.append(mat)

func rock_mesh() -> ArrayMesh:
	var source := SphereMesh.new()
	source.radial_segments = 14
	source.rings = 7
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in range(vertices.size()):
		var p := vertices[i]
		var chipped := 1.0+rock_noise.get_noise_3dv(p)*0.36+rock_noise.get_noise_3dv(p*3.7)*0.075
		vertices[i] = p*chipped
		vertices[i].y = clampf(vertices[i].y,-0.43,0.42+p.x*0.11-p.z*0.06)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var builder := SurfaceTool.new()
	builder.create_from(raw,0)
	builder.generate_normals()
	return builder.commit()

func solid_rock(shape: Mesh, pos: Vector3, size: Vector3) -> void:
	if shape.resource_path.begins_with("res://flora/"):
		var kind:=shape.resource_path.get_file().get_basename()
		ecology.instances[kind]=int(ecology.instances.get(kind,0))+1
	var obj := mesh(self,shape,pos,Color("77746c"))
	obj.add_to_group("rocks")
	obj.scale = size
	surface(obj,Color("77746c"),Vector3(13,17,13),0.62,true)
	obj.create_convex_collision(true,false)

func build_treehouse() -> void:
	var platform := box(deck_center + Vector3.UP * 4, Vector3(5,0.35,5), Color("664932"))
	platform.set_meta("climbable",true)
	platform.rotation.y = atan2(-axis.z, axis.x)
	platform.get_child(0).hide()
	for i in range(13):
		timber(platform,Vector3(-2.31+i*0.385,0.05,0),Vector3(0.378,0.25,5),Color("735639").lightened((i%4)*0.04))
	for x in [-1.9,1.9]:
		var brace := timber(platform,Vector3(x,-0.9,-0.65),Vector3(0.17,2.1,0.17),Color("60452d"))
		brace.rotation.x = -0.64
		for z in [-2.31,2.31]:
			timber(platform,Vector3(x,0.59,z),Vector3(0.15,1.12,0.15),Color("76583b"))
		timber(platform,Vector3(x,0.92,0.9),Vector3(0.12,0.12,2.95),Color("866344"))
	landmark_perch.platform = platform
	var ladder := Node3D.new()
	add_child(ladder)
	ladder.position = landmark_perch.base
	ladder.rotation.y = platform.rotation.y + PI*0.5
	for x in [-0.49,0.49]:
		timber(ladder,Vector3(x,2.05,0),Vector3(0.125,4.19,0.12),Color("806346"))
	for i in range(12):
		timber(ladder,Vector3(0,0.24+i*0.34,0),Vector3(1.02,0.088,0.12),Color("a07b54"))
	var rope_mesh := CylinderMesh.new()
	rope_mesh.height = 4.04
	rope_mesh.top_radius = 0.035
	rope_mesh.bottom_radius = 0.035
	mesh(platform,rope_mesh,Vector3(1.45,-1.9,2.53),Color("a48b5e"))

func tree_clearance(pos: Vector3, clearance: float) -> bool:
	var horizontal := Vector2(pos.x,pos.z)
	for site in tree_sites:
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
		elif i < 88:
			var ridge := ridges[i%ridges.size()]
			spot = Vector3(ridge.x,0,ridge.z)+axis*rng.randf_range(-23,23)+side*rng.randf_range(-2,15)
		if not vegetation_ground(spot) or not tree_clearance(spot,1.05):
			continue
		spot.y = elevation(spot)
		bushes.append(spot)
		place_flora(variant(SHRUBS[habitat_at(spot)]),Transform3D(Basis(Vector3.UP,rng.randf()*TAU),spot),72.0)

func place_flora(species: String, pose: Transform3D, reach := 200.0) -> MeshInstance3D:
	if ecology.colors.has(species): ecology.record_glow(species,pose.origin)
	ecology.instances[species]=int(ecology.instances.get(species,0))+1
	var model := MeshInstance3D.new()
	model.mesh = flora[species]
	model.transform = pose
	model.visibility_range_end = reach
	add_child(model)
	if flora.has(species+" distant"):
		var distant := MeshInstance3D.new()
		distant.mesh = flora[species+" distant"]
		distant.transform = pose
		# Swap to the coarse leaves only well beyond leaf-reading distance (the swap is measured to the
		# whole tree, so it used to happen right beside you up in a neighbouring crown). Both versions cast
		# shadows so shadows don't blink at the swap, and a 2 m margin stops flicker at the threshold.
		var detail_distance := 74.0 if species in habitat_trees else clampf(32.0*pose.basis.y.length(),14.0,42.0)
		model.visibility_range_end = detail_distance
		model.visibility_range_end_margin = 2.0
		distant.visibility_range_begin = detail_distance
		distant.visibility_range_begin_margin = 2.0
		distant.visibility_range_end = reach
		add_child(distant)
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
		if group==UNDERGROWTH and i%9==1 and tree_clearance(pos,2.0) and not near_jungle_bridge(pos,8) and absf(pos.dot(side))>10 and pos.distance_to(tree)>13 and pos.distance_to(cave)>13:
			pos.y=ground_surface_height(pos)-.08
			add_jungle_plant(plants,BAMBOO[(i/9)%2],Transform3D(Basis(Vector3.UP,rng.randf()*TAU),pos))
	# Compose the view along the crash trail and the edges of the open battery route.
	for i in range(144):
		var along:=rng.randf_range(-14,24) if i<64 else rng.randf_range(-SHORE_RADIUS+12,113)
		var across:=rng.randf_range(5.5,13.0)*(1 if i%2==0 else -1)
		var pos:=axis*along+side*across
		if pos.distance_to(cave)<9 or pos.distance_to(tree)<11 or near_jungle_bridge(pos,6): continue
		pos.y=ground_surface_height(pos)-.04
		var kind: String=UNDERGROWTH[i%5] if i<64 else MEADOW[i%4]
		if i in [4,16,24,42]:
			pos=axis*(6+i*.27)+side*(6+i*.12)
			pos.y=ground_surface_height(pos)-.08
			kind=BAMBOO[i%3%2]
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
func crossing_clear(start: Vector3, end: Vector3) -> bool:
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
		var path := start.lerp(end,t)+across*0.55*sin(t*TAU)+Vector3.UP*(0.85*sin(t*TAU)+0.72)
		query.transform = Transform3D(Basis.IDENTITY,path)
		if not space.intersect_shape(query,1).is_empty():
			return false
	return true

# Saplings and palms: rooted like the big trees, solid trunks, but too small or smooth to climb.
func add_jungle_tree(kind: String, pos: Vector3, height: float, site_radius: float) -> void:
	if on_ridge_path(pos) or on_forest_walk(pos) or karst.in_rock(pos,1.0): return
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
	var key := [kind,Vector2i(floori(pose.origin.x/28.0),floori(pose.origin.z/28.0))]
	if not plants.has(key):
		plants[key] = []
	plants[key].append(pose)

# One MultiMesh per species per 28 m cell keeps thousands of floor plants to a few draw calls.
func batch_jungle_plants(plants: Dictionary) -> void:
	const REACH := {"Elephant Ear":78.0,"Creeper Mat":48.0,"Tide Fern":72.0,"Amethyst Rosette":60.0,"Lantern Shelves":64.0,"Lantern Orchid":64.0,"Curtain Vine":90.0}
	for key in plants:
		var poses: Array = plants[key]
		var center: Vector3 = poses[0].origin
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = flora[key[0]]
		batch.instance_count = poses.size()
		for i in range(poses.size()):
			var local: Transform3D=poses[i]
			local.origin-=center
			batch.set_instance_transform(i,local)
		var chunk := MultiMeshInstance3D.new()
		chunk.multimesh = batch
		chunk.position = center
		chunk.visibility_range_end = REACH.get(key[0],62.0)
		chunk.visibility_range_end_margin = 6.0
		if key[0] in ["Creeper Mat","Lantern Orchid","Curtain Vine"]:
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if flora.has(key[0]+" distant"):
			var far:=MultiMeshInstance3D.new()
			var reduced:=MultiMesh.new()
			reduced.transform_format=MultiMesh.TRANSFORM_3D
			reduced.mesh=flora[key[0]+" distant"]
			reduced.instance_count=poses.size()
			for i in poses.size():
				var t:Transform3D=poses[i]
				t.origin-=center
				reduced.set_instance_transform(i,t)
			far.multimesh=reduced
			far.position=center
			chunk.visibility_range_end=35
			chunk.visibility_range_end_margin=2
			far.visibility_range_begin=35
			far.visibility_range_begin_margin=2
			far.visibility_range_end=160 if batch.mesh.get_aabb().size.y>5 else 72
			far.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(far)
		add_child(chunk)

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
	var key := Vector2i(floori(p.x/128),floori(p.z/128))
	if not height_tiles.has(key): return elevation(p)
	var heights: PackedFloat32Array = height_tiles[key]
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
	var kind: String = (["Shelfwood","Veil Banyan","Crown Fern"]+CANOPY+COAST_TREES+habitat_trees)[species]
	if kind=="Crest Palm" and not tree_clearance(pos,6.8): return false
	var native_height: float = [29.0,18.0,13.0,15.0,19.0,8.0,9.0,11.0,14.0,24.0,10.0][species] if species<11 else float(skeletons[kind].height)
	if not landmark and facing==Vector3.ZERO and pos.distance_to(side*18+axis*3)>1 and on_forest_walk(pos): return false
	if not landmark and facing==Vector3.ZERO and on_ridge_path(pos,5):return false
	if not landmark and karst.in_rock(pos,1.5): return false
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
	pos.y = planting_height
	tree_sites.append(Vector3(pos.x,6.8 if kind=="Crest Palm" else 6.2 if height > 20.0 else (3.1 if height >= LOWEST_CLIMBABLE_TREE else 1.70),pos.z))
	var pose := Transform3D(model_basis,pos)
	if species>=11:
		var cell := Vector2i(floori(pos.x/64),floori(pos.z/64))
		if not proxy_cells.has(cell): proxy_cells[cell]=[]
		proxy_cells[cell].append([pose,kind])
	place_flora(kind,pose,215.0 if species>=11 else clampf(height*8.0,47.0,260.0))
	# Share the actual woody surface for trunk, buttress, and aerial-root collisions.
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
	elif height >= LOWEST_CLIMBABLE_TREE and skeletons.has(kind):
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
		spot.base = deck_center + side*2.05 + axis*1.10
		spot.seat = deck_center + Vector3.UP*4.18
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
		chunk.visibility_range_end = max_distance
		chunk.visibility_range_end_margin = 9.0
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
	var blender := SurfaceTool.new()
	blender.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(24):
		var angle := i*2.39996
		var direction := Vector3(cos(angle),0,sin(angle))
		var across := Vector3(-direction.z,0,direction.x)
		var root := direction*(0.82*sqrt(float(i)/24.0))
		var blade_height := 0.30+0.32*fmod(i*0.618,1.0)
		var tip := root+direction*0.13+Vector3.UP*blade_height
		for vertex in [root-across*0.023,tip,root+across*0.023]:
			blender.set_normal(Vector3.UP)
			blender.add_vertex(vertex)
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = preload("res://grass.gdshader")
	var ordinary := 110000  # denser grass underfoot (owner: the bare ground looked unrealistic)
	var chunks := {}
	var reed_chunks := {}
	var cattail_chunks := {}
	var grades := {}
	for i in range(ordinary + cover.size() * 150):
		var spot: Vector3
		var bank := false
		var scale_y := rng.randf_range(0.55,0.98)
		if i < ordinary:
			var angle := rng.randf_range(0,TAU)
			spot = Vector3(cos(angle),0,sin(angle)) * sqrt(rng.randf()) * (SHORE_RADIUS-2.0)
		else:
			var patch := cover[floori(float(i-ordinary)/150.0)]
			spot = patch + Vector3(rng.randf_range(-1.9,1.9),0,rng.randf_range(-1.9,1.9))
			bank = swamp_weight(patch) > 0.01
			scale_y = rng.randf_range(1.1,1.75)
		var sector := Vector2i(floori(spot.x/3.0),floori(spot.z/3.0))
		if i<ordinary and regional_cover(spot)>.65 and i%3!=0: continue
		if not grades.has(sector):
			grades[sector] = ground_grade(Vector3(sector.x*3.0+1.5,0,sector.y*3.0+1.5))
		if (absf(spot.dot(side)) > river_origin(spot.dot(side))+9 and absf(spot.dot(axis)-river_center(spot.dot(side))) < 4.2) or grades[sector] > 0.95 or spot.distance_to(cave) < 4.0 or swamp_weight(spot) > (0.9 if bank else 0.61):
			continue
		spot.y = ground_surface_height(spot)-0.035
		var width := rng.randf_range(0.65,1.25)
		var basis := Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(width,scale_y,width))
		basis=rooted_grass_basis(basis,spot)
		if bank:
			var reeds := cattail_chunks if i % 9 == 0 else reed_chunks
			add_vegetation(reeds,Transform3D(basis,spot),Color("44523c").lerp(Color("807c52"),rng.randf()))
		else:
			add_vegetation(chunks,Transform3D(basis,spot),Color("496441").lerp(Color("77844f"),rng.randf()))
	# Scatter the same grass over the outer valleys in patches with irregular edges.
	for i in range(24000):
		var center := axis*rng.randf_range(135,1040)+side*rng.randf_range(-480,480)
		if regional_cover(center)>.55 and i%4!=0: continue
		if coast_depth(center)<6 or ground_grade(center)>.88 or ground_surface_height(center)<.2: continue
		var grass_color := Color("496441").lerp(Color("77844f"),rng.randf())
		for j in range(23):
			var spot := center+Vector3(rng.randf_range(-8,8),0,rng.randf_range(-8,8))
			spot.y = ground_surface_height(spot)-.035
			if spot.y<-.2: continue
			var blade_basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(1.45,rng.randf_range(.58,1.02),1.45))
			add_vegetation(chunks,Transform3D(rooted_grass_basis(blade_basis,spot),spot),grass_color)
	build_vegetation(chunks,blender.commit(),grass_mat,55.0)
	build_vegetation(reed_chunks,marsh_reed_mesh(false),grass_mat,55.0)
	build_vegetation(cattail_chunks,marsh_reed_mesh(true),grass_mat,50.0)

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

func marker_at(pos: Vector3, label: String, height: float) -> void:
	var anchor := Node3D.new()
	add_child(anchor)
	anchor.position = pos
	marker(anchor,label,height)

func marker(parent: Node3D, label: String, height: float) -> void:
	var tag := Label3D.new()
	tag.text = label
	tag.font_size = 40
	tag.pixel_size = 0.012
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color("f8dfae")
	parent.add_child(tag)
	tag.position.y = height

func build_creature() -> void:
	add_child(creature)
	creature.position = field + side * 8
	creature.position.y = elevation(creature.position)
	creature.hide()
	var body: Node3D = preload("res://creatures/Hollow.scn").instantiate()
	creature.add_child(body)
	creature_anim = AnimationPlayer.new()
	body.add_child(creature_anim)
	creature_anim.add_animation_library("",preload("res://creatures/Hollow_anims.res"))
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
	lean = move_toward(lean, want, delta * 5.0)
	camera.position.x = lean * 0.42
	camera.rotation.z = -lean * 0.12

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
		var dark: bool = night_active() and not light.visible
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
	phantom = preload("res://creatures/Hollow.scn").instantiate()
	add_child(phantom)
	phantom.position = at
	phantom.look_at(Vector3(player.position.x, at.y, player.position.z))
	for mi in phantom.find_children("*", "MeshInstance3D", true, false):
		var shade := StandardMaterial3D.new()
		shade.albedo_color = Color(0.02, 0.02, 0.03, 0.55)
		shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(mi as MeshInstance3D).material_override = shade
	phantom_time = 4.0

func break_door() -> void:
	set_door_closed(false)
	door_broken = true
	show_message("The cave door broke!")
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
		show_caption(howl.position, "A distant howl")

func setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	for label in [hud,prompt,notice]:
		layer.add_child(label)
		label.add_theme_color_override("font_outline_color",Color("192021"))
		label.add_theme_constant_override("outline_size", 8)
		label.add_theme_font_size_override("font_size", 20)
	hud.position = Vector2(24,18)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt.offset_left = -310
	prompt.offset_right = 310
	prompt.offset_top = 24
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	notice.offset_left = -360
	notice.offset_right = 360
	notice.offset_top = -96
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size", 28)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	layer.add_child(controls)
	controls.add_theme_constant_override("outline_size", 6)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	controls.offset_left = 24
	controls.offset_bottom = -14
	controls.text = controls_text()
	# First-time hints, top right.
	var hint_style := StyleBoxFlat.new()
	hint_style.bg_color = Color(0.05, 0.08, 0.08, 0.78)
	hint_style.border_color = Color("c9a86a")
	hint_style.border_width_left = 3
	hint_style.content_margin_left = 14
	hint_style.content_margin_right = 14
	hint_style.content_margin_top = 10
	hint_style.content_margin_bottom = 10
	hint_box.add_theme_stylebox_override("panel", hint_style)
	hint_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	hint_box.offset_left = -430
	hint_box.offset_right = -20
	hint_box.offset_top = 20
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size.x = 380
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_box.add_child(hint_label)
	layer.add_child(hint_box)
	hint_box.hide()
	# Captions for the howls (the only sound), with where they came from.
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	caption.offset_left = -300
	caption.offset_right = 300
	caption.offset_top = -150
	caption.offset_bottom = -120
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 18)
	caption.add_theme_color_override("font_color", Color("e8d9b0"))
	caption.add_theme_color_override("font_outline_color", Color("192021"))
	caption.add_theme_constant_override("outline_size", 6)
	layer.add_child(caption)

# The controls line, from the current key bindings.
func controls_text() -> String:
	var k := func(id: String) -> String: return Prefs.key_name(id)
	var move: String = k.call("forward") + k.call("left") + k.call("back") + k.call("right")
	var text := "%s  Move     %s  Sprint     %s  Jump     %s  Crouch     %s  Flashlight     %s  Decoy     %s  Use" % [move, k.call("sprint"), k.call("jump"), k.call("crouch"), k.call("light"), k.call("decoy"), k.call("use")]
	text += "\n%s  Climb higher     %s  Platform     %s  Screen     %s  Rotate     %s  Map     %s  Ping     Right mouse  Shove" % [k.call("climb"), k.call("platform"), k.call("screen"), k.call("rotate"), k.call("map"), k.call("ping")]
	text += "\nEsc  Pause     H  How to play     O  Options     F11  Full screen" + ("     F9  Test: invisible" if OS.is_debug_build() else "")
	if story != null:
		text += "\n%s  Journal     %s  Binoculars (hold)     %s  Flare     %s  Glow stick     %s  Bandage" % [k.call("journal"), k.call("binoculars"), k.call("flare"), k.call("glowstick"), k.call("bandage")]
	return text

# Settings changed (or the game started): view, brightness, the controls line.
func apply_prefs() -> void:
	Prefs.ensure()
	camera.fov = Prefs.fov
	atmosphere.tonemap_exposure = Prefs.brightness
	controls.text = controls_text()

# A first-time hint: shown once per player (Options can show them all again).
func hint(id: String, text: String) -> void:
	if not Prefs.hint_due(id) or hint_time > 0.0:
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
	var k := func(id: String) -> String: return Prefs.key_name(id)
	if night_active() and time > 2.0:
		hint("hide", "It's dark, and things hunt at night. Crouch (%s) in bushes or tall grass to hide. Your flashlight (%s) helps you see, and helps them see you." % [k.call("crouch"), k.call("light")])
	if creature.visible and creature.position.distance_to(player.position) < 30.0:
		hint("creature", "That's a Hollow. It notices movement, light and running. Stay crouched and still until it looks away, or put something solid between you.")
	if perch == null and nearby_tree() != null and climb_path.is_empty():
		hint("tree", "%s climbs a big tree. Crouch in thick leaves up there to hide. Some creatures climb after you if they see you go up." % k.call("use"))
	if nearby_wood() != null:
		hint("wood", "Planks: %s at the cave builds a door, %s up a tree builds a platform, %s places a screen to crouch behind." % [k.call("use"), k.call("platform"), k.call("screen")])
	if carrying:
		hint("battery", "Carrying the battery: no sprinting or climbing. %s sets it down if you need to hide." % k.call("use"))
	if story == null and not night_active() and time > FIRST_DAWN + 3.0 and time < DAY - 30.0:
		hint("day", "Daylight: the creatures rest. This is the time to move the battery to the radio.")
	if story == null and time > DAY - 28.0 and time < DAY:
		hint("dusk", "Dusk. The second night is coming. The boat only comes at the second dawn, so find somewhere to hide.")
	if time > 25.0:
		hint("map", "%s shows the island map. %s pings a spot (or the creature you're looking at) for your crew." % [k.call("map"), k.call("ping")])
	if coop != null and me.down:
		hint("down", "You're down. Stay still: a teammate can help you up by holding %s beside you." % k.call("use"))
	if coop != null and coop.downed_near() != null:
		hint("revive", "A teammate is down. Hold %s beside them to help them up. Right-click shoves a creature off them (costs stamina)." % k.call("use"))
	if story != null:
		if not story.pages.is_empty():
			hint("journal", "%s opens the journal. The keeper's pages say where to go next; the objective line shows the way." % k.call("journal"))
		if story.submerged:
			hint("water", "Under water you can hold your breath for about 5 seconds. The diving mask from the fisherman's hut gives you 45.")
		if story.injured:
			hint("injured", "You're hurt: slow and no sprinting. %s uses a bandage. Another bad fall while hurt is fatal." % k.call("bandage"))
		if story.lit:
			hint("siege", "The lamp draws everything. Get inside the lighthouse, close the door, nail planks on it, and stay quiet: noise makes them batter the door.")

# Where a sound came from, in words, relative to where you're facing.
func direction_words(at: Vector3) -> String:
	var forward: Vector3 = -player.global_transform.basis.z
	forward.y = 0.0
	var dir: Vector3 = at - player.position
	dir.y = 0.0
	var distance := dir.length()
	var angle := rad_to_deg(forward.signed_angle_to(dir, Vector3.UP))
	var names := ["ahead", "ahead-left", "left", "behind-left", "behind", "behind-right", "right", "ahead-right"]
	var how_far := "close" if distance < 25.0 else ("near" if distance < 55.0 else "far")
	return "%s, %s" % [how_far, names[posmod(roundi(angle / 45.0), 8)]]

func show_caption(at: Vector3, what := "A howl") -> void:
	if not Prefs.captions or not started:
		return
	caption.text = "[%s, %s]" % [what, direction_words(at)]
	caption_time = 3.5

func show_message(message: String, seconds := 3.0) -> void:
	if quiet:
		return
	notice.text = message
	display_time = seconds

func _unhandled_input(event: InputEvent) -> void:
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
		var turn := 0.0023 * Prefs.sensitivity
		player.rotate_y(-event.relative.x * turn)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * turn * (-1.0 if Prefs.invert_y else 1.0),-1.45,1.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			playtest.open_note()
			return
		if event.keycode == KEY_F11:
			var mode := DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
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
		if event.keycode == KEY_X and not started:
			expedition_mode = not expedition_mode
			get_tree().reload_current_scene()
			return
		if event.keycode == KEY_C and not started:
			if not preload("res://story/expedition.gd").read_save().is_empty():
				expedition_mode = true
				resume = true
				get_tree().reload_current_scene()
			return
		if not started or ended or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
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
			"map": island_map.toggle()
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
	playtest.stats.shoves += 1
	var forward := -player.global_transform.basis.z
	if coop != null:
		coop.request("shove", [player.position, forward])
	else:
		show_message("You shove it back!" if shove_at(player.position, forward) else "Nothing close enough to shove.", 2.0)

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
		creature.position = creature.position + push * 1.4
		creature.position.y = ground_surface_height(creature.position)
		hunted = null
		hit = true
	for c in population.list:
		if c.body.visible and c.body.position.distance_to(from) < reach and (c.body.position - from).dot(push) > -0.3:
			population.end_chase(c, "investigate")
			c.target = c.body.position + push * 16.0
			c.cooldown = 30.0
			population.scar(c, "shove")
			c.body.position = c.body.position + push * 1.4
			c.body.position.y = ground_surface_height(c.body.position)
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

func throw_decoy() -> void:
	if decoys == 0 or not creature.visible:
		return
	decoys -= 1
	var direction := -player.transform.basis.z
	var landing := player.position + direction * 11.0
	if coop != null:
		coop.request("decoy",[landing])
		show_message("Decoy thrown")
		return
	var ignored: int = population.decoy(landing)
	if ignored > 0:
		show_message("Decoy thrown. Something out there didn't fall for it this time.", 3.0)
	if not chase:
		target = landing
		target.y = 0
		investigate = 7.0
	show_message("Decoy thrown")

func action() -> String:
	if not climb_path.is_empty() or me.down or me.escaped:
		return ""
	if coop != null and coop.downed_near() != null:
		return "revive"
	if placing_screen:
		return "place_screen"
	if perch != null:
		return "descend" if near_trunk() else ""
	if story != null:
		var story_key: String = story.action()
		if story_key != "":
			return story_key
	if player.position.distance_to(dock) < 4 and powered and time >= NIGHT:
		return "escape"
	if player.position.distance_to(radio) < 3 and carrying:
		return "power"
	if battery.visible and player.position.distance_to(battery.position) < 2.5:
		return "pickup"
	if player.position.distance_to(door.position) < 3.1:
		if door_built and not door_broken:
			return "open_door" if door.visible else "close_door"
		if wood > 0:
			return "build_door"
	if nearby_wood() != null:
		return "wood"
	if not carrying and nearby_tree() != null:
		return "climb"
	return "drop" if carrying else ""

var supply_spot := Vector3.ZERO

func nearby_wood() -> Node3D:
	for cache in supply_caches:
		if cache.visible and player.position.distance_to(cache.position) < 2.7:
			return cache
	return null

func nearby_tree() -> TreePerch:
	var closest: TreePerch
	var best := 3.6
	for site in perches:
		var distance := minf(player.position.distance_to(site.base),player.position.distance_to(site.trunk))
		if distance < best:
			closest = site
			best = distance
	return closest

func set_door_closed(closed: bool) -> void:
	door.visible = closed
	door.collision_layer = 1 if closed else 0

func interact() -> void:
	var key := action()
	match key:
		"wood":
			if coop != null:
				coop.request("wood",[supply_caches.find(nearby_wood())])
				return
			nearby_wood().hide()
			wood += 4
			show_message("Picked up four planks")
		"pickup":
			if coop != null:
				coop.request("pickup")
				return
			battery.hide()
			carrying = true
			moment("Picked up the battery")
		"drop":
			if coop != null:
				coop.request("drop",[player.position])
				return
			battery.position = player.position
			battery.show()
			carrying = false
		"power":
			if coop != null:
				coop.request("power")
				return
			powered = true
			carrying = false
			moment("Powered the radio")
			show_message("Rescue confirmed. Board at the dock after dawn.",5.0)
		"climb":
			var site := nearby_tree()
			if blocked(player.position+Vector3.UP*0.48,site.base+Vector3.UP*0.48):
				show_message("Circle the trunk to the low branch or ladder.")
				return
			prone = false
			perch = site
			if coop != null and not coop.is_host:
				coop.request("climbed",[perches.find(perch)])
			elif chase and (hunted == null or hunted == me) and creature.position.distance_to(player.position) < 25.0 and not blocked(creature.position+Vector3.UP*1.91,camera.global_position,5):
				pursue_tree(perch)
			climb_path = PackedVector3Array([perch.base])
			if perch != landmark_perch:
				climb_path.append_array(trunk_line(perch,perch.base.y+0.3,perch.climb_anchor.y,perch.approach))
			climb_path.append(climb_top(perch))
			if perch != landmark_perch:
				climb_path.append_array(trunk_arc(perch,perch.climb_anchor.y,perch.approach,perch.heading))
			climb_path.append(perch.seat)
		"descend":
			var landing := deck_center + side*2.65 + axis*1.45 + Vector3.UP*0.05
			if perch == landmark_perch and player.position.distance_to(landing+Vector3.UP*4.15) < 2.3:
				climb_path = PackedVector3Array([landing+Vector3.UP*4.15,landing])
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
			show_message("Door built. Step inside, then close it with E.")
			share_door()
		"open_door":
			set_door_closed(false)
			share_door()
		"close_door":
			if absf(player.position.z - door.position.z) > 0.55:
				set_door_closed(true)
				share_door()
		"escape":
			if coop != null:
				coop.request("escape")
				return
			finish(true,"You reached the rescue boat.")
		_:
			if story != null and key != "":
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
	for root in perches:
		if support.is_valid() and (support in root.wood or (root.higher!=null and support in root.higher.wood)):
			best=root
			break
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
			if mat == null or mat.resource_name != "Foliage":
				continue
			for v in model.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var cell := Vector3i((v/LEAF_CELL).floor())
				grid[cell] = grid.get(cell,0)+1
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
	show_message("Platform built. Aim at the edge and press B to add a screen.")

func make_platform(spot: Transform3D, perch_index: int) -> void:
	var platform := box(spot.origin,Vector3(2.56,0.22,2.3),Color("6c5032"))
	platform.set_meta("climbable",true)
	platform.basis = spot.basis
	branch_platforms.append(platform)
	platform.get_child(0).hide()
	for i in range(7):
		timber(platform,Vector3(-1.09+i*0.364,0,0),Vector3(0.358,0.22,2.3),Color("735639").lightened((i%3)*0.035))
	for x in [-0.87,0.87]:
		var support := timber(platform,Vector3(x,-0.53,-0.42),Vector3(0.11,1.3,0.11),Color("64472e"))
		support.rotation.x = -0.72
	if perch_index >= 0 and perch_index < perches.size():
		perches[perch_index].platform = platform

func make_screen(pos: Vector3, angle: float) -> void:
	var panel := box(pos,Vector3(1.46,1.13,0.14),Color("77573b"))
	panel.rotation.y = angle
	panel.collision_layer = 4
	panel.get_child(0).hide()
	for i in range(5):
		timber(panel,Vector3(0,-0.45+i*0.225,0),Vector3(1.46,0.225,0.14),Color("705234").lightened((i%3)*0.04))

func setup_build_preview() -> void:
	var panel := BoxMesh.new()
	panel.size = Vector3(1.46,1.13,0.14)
	preview = mesh(self,panel,Vector3.ZERO,Color.WHITE)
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
	show_message("Screen placed. Crouch behind it to break sight.")

func _process(delta: float) -> void:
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
		if kill_timer > 2.0 and not notice.visible:
			notice.show()

func _physics_process(delta: float) -> void:
	if not started or ended:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and coop == null and not bot:
		show_message("Paused\nClick to resume\nH  How to play     O  Options")
		return
	step_world(delta)

# One unpaused game step (split from _physics_process so headless tests can drive the real movement).
func step_world(delta: float) -> void:
	display_time -= delta
	if display_time <= 0:
		notice.text = ""
	if story != null:
		# Days repeat: just before the second dawn the clock wraps to the first dawn (same sun, moon and glow).
		time += delta*EXPEDITION_PACE
		if time >= NIGHT-2.0:
			if coop != null and not coop.is_host:
				time = NIGHT-2.01
			else:
				time = FIRST_DAWN+time-(NIGHT-2.0)
				story.new_day()
	else:
		time += delta
		if time >= DEADLINE and (coop == null or coop.is_host):
			if coop != null:
				coop.end_run(false,"The pickup window closed.")
			else:
				finish(false,"The pickup window closed.")
			return
	var move := Vector3.ZERO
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
	stamina = clampf(stamina + (-29.0 if sprinting else (0.0 if spore_time > 0.0 else 17.0))*delta,0,100)
	var waterline := -.23
	if fall_height>0 and (Vector2(player.position.x-swamps[1].x,player.position.z-swamps[1].z)/basin_sizes[1]).length()<1:
		waterline += fall_height
	wading = player.position.y < waterline and swamp_weight(player.position) > 0.44
	if wading:
		spore_time = 0.0  # water washes the spores off
	spore_time = maxf(spore_time-delta,0.0)
	snare_time = maxf(snare_time-delta,0.0)
	var speed: float = (6.9 if sprinting else (1.1 if prone else (2.25 if crouched else (3.05 if carrying else WALK))))*(0.5 if snare_time > 0.0 else 1.0)*(story.speed_factor() if story != null else 1.0)
	if not climb_path.is_empty():
		player.velocity = Vector3.ZERO
		jump_requested = false  # no stored jump firing the moment a climb ends
		advance_climb(delta)
	else:
		var horizontal := player.transform.basis * move.normalized() * speed * (0.58 if wading else 1.0)
		player.velocity.x = horizontal.x
		player.velocity.z = horizontal.z
		player.velocity.y -= 18.0 * delta
		if jump_requested and player.is_on_floor() and not placing_screen and not try_mantle():
			player.velocity.y = JUMP_CARRYING if carrying else JUMP
		jump_requested = false
		player.move_and_slide()
		if perch != null:
			step_over_twig(horizontal*delta)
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
	if player.is_on_floor() and player.position.y > -.8:
		last_dry_ground = player.position
	# Below the water: back to the last dry ground. The tide moves the line in the sea.
	if player.position.y < -1.35+(sea_offset if coast_depth(player.position) < 0.0 else 0.0):
		player.position = last_dry_ground + Vector3.UP*.18
		player.velocity = Vector3.ZERO
	if placing_screen:
		update_screen_preview()
	else:
		preview.hide()
	camera.position.y = move_toward(camera.position.y,0.35 if me.down else (0.42 if prone else (0.82 if crouched else 1.65)),delta*5)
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
	update_hud()

# --bot: a scripted player for the co-op smoke test. Walks out, fetches the battery, powers the radio and
# boards; helps up a downed teammate on the way. Teleports between steps (it tests the network, not walking).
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
	if story != null:
		bot_expedition()
		return
	if not bot_tried and time > 2.0:
		bot_tried = true
		ping()
		shove()
	if bot_stage == 0 and time > 9.0:
		bot_stage = 1
		player.position = battery.position + Vector3(0.6, 0.3, 0)
		player.velocity = Vector3.ZERO
		bot_wait = 1.0
	elif bot_stage == 1:
		if carrying:
			bot_stage = 2
			player.position = radio + Vector3(1.5, 0.5, 0)
			player.velocity = Vector3.ZERO
			bot_wait = 1.0
		elif battery.visible:
			player.position = battery.position + Vector3(0.6, 0.3, 0)
			if action() == "pickup":
				interact()
			bot_wait = 1.0
		elif powered:
			bot_stage = 3
	elif bot_stage == 2:
		if action() == "power":
			interact()
			bot_stage = 3
		elif not carrying:
			bot_stage = 1
		bot_wait = 1.0
	elif bot_stage == 3 and powered and time >= NIGHT:
		player.position = dock + Vector3(0, 0.5, 0)
		player.velocity = Vector3.ZERO
		bot_stage = 4
		bot_wait = 1.0
	elif bot_stage == 4 and action() == "escape":
		interact()
		bot_stage = 5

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
	match randi() % 18:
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

func update_light(clock := -1.0) -> void:
	if clock < 0.0:
		clock = time
	last_light_time = clock
	var first_day := clampf((clock-FIRST_DAWN)/(DAY-FIRST_DAWN),-0.26,1.06)
	var next_day := clampf((clock-NIGHT+2.0)/(DAY+12.0),-0.07,0.76)
	var solar_phase := first_day if clock < (DAY+NIGHT)*0.5 else next_day
	var solar_height := sin(solar_phase*PI)
	var sunlight := smoothstep(-0.03,0.25,solar_height)
	var darkness := 1.0-smoothstep(-0.14,0.15,solar_height)
	var warm := (1.0-smoothstep(0.08,0.56,absf(solar_height)))*(1.0-darkness*0.78)
	var glow := 1.0-smoothstep(FIRST_DAWN-12.0,FIRST_DAWN,clock) if clock < FIRST_DAWN else smoothstep(DAY,DAY+18.0,clock)*(1.0-smoothstep(NIGHT-14.0,NIGHT,clock))
	for material in glow_materials: material.emission_energy_multiplier=glow*.6  # stays coloured, below the bloom threshold
	ecology.light_nearby(player.position,glow)
	motes.visible = glow > 0.0
	mote_material.set_shader_parameter("intensity",glow)
	var lunar_phase := clampf((clock-DAY)/(NIGHT-DAY),-0.04,1.04)
	if clock < FIRST_DAWN + 5.0:
		lunar_phase = minf(1.04,0.61 + clock/FIRST_DAWN*0.39)
	var sun_dir := orbital_direction(solar_phase,1.14,0.0)
	var moon_dir := orbital_direction(lunar_phase,0.73,0.58)
	var horizon := Color("c4dcec").lerp(Color("e8b488"),warm).lerp(Color("1c2a42"),darkness).lerp(Color("4a5258").lerp(Color("141a22"),darkness),weather_dim*0.85)
	var upper := Color("3d7cc0").lerp(Color("5b6aa0"),warm).lerp(Color("070e1e"),darkness).lerp(Color("39424a").lerp(Color("080c12"),darkness),weather_dim*0.85)
	sky_material.set_shader_parameter("upper", upper)
	sky_material.set_shader_parameter("horizon", horizon)
	sky_material.set_shader_parameter("cloud_color",Color("fbfcff").lerp(Color("f4c49c"),warm).lerp(Color("1e2a3e"),darkness).lerp(Color("2c3238"),weather_dim*0.8))
	sky_material.set_shader_parameter("night",darkness)
	sky_material.set_shader_parameter("twilight",warm)
	sky_material.set_shader_parameter("sun_direction",sun_dir)
	sky_material.set_shader_parameter("moon_direction",moon_dir)
	# Under the jungle roof: dimmer, greener ambient, filtered sun and a thicker green-grey haze.
	var shade := canopy_shade
	atmosphere.ambient_light_color = Color("cfdde6").lerp(Color("7f9bcc"),darkness).lerp(Color("9fbfa4"),shade*0.5)
	atmosphere.ambient_light_energy = lerpf(0.68-0.12*warm,0.22,darkness)*(1.0-0.40*shade)*(1.0-0.88*indoor)*(1.0-0.45*weather_dim)+flash*1.6*(1.0-indoor)
	atmosphere.fog_light_color = horizon.lerp(Color("3d5a48").lerp(Color("0f1a1c"),darkness),shade*0.6)
	var marsh := swamp_weight(player.position)
	atmosphere.fog_density = lerpf(0.0015,0.010,darkness)+marsh*lerpf(0.0022,0.012,darkness)+shade*lerpf(0.0048,0.0055,darkness)+weather_dim*0.008+fog_extra
	atmosphere.fog_height_density = darkness*0.25 + marsh*lerpf(0.28,0.58,darkness)
	for water in waters:
		water.set_shader_parameter("sky_tint",horizon)
		water.set_shader_parameter("zenith",upper)
		water.set_shader_parameter("sun_direction",sun_dir)
		water.set_shader_parameter("moon_direction",moon_dir)
		water.set_shader_parameter("night",darkness)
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
	sun.light_color = Color("fff3de").lerp(Color("f4a468"),warm)
	sun.light_energy = sunlight*(1.16-warm*0.27)*(1.0-0.50*shade)*(1.0-0.7*weather_dim)
	sun.visible = sunlight > 0.012
	moon.look_at(-moon_dir)
	moon.light_color = moon_tint
	moon.light_energy = darkness*(0.20+0.52*maxf(moon_dir.y,0.0))*(1.0-0.68*shade)*(1.0-0.6*weather_dim)
	moon.visible = darkness > 0.02
	population.set_glow(darkness)

func orbital_direction(progress: float, lift: float, alignment: float) -> Vector3:
	var heading := -2.28 + progress*2.62 + alignment
	var angle := sin(progress*PI)*lift
	return Vector3(cos(heading)*cos(angle),sin(angle),sin(heading)*cos(angle))

func blocked(from: Vector3, to: Vector3, mask := 1) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from,to,mask)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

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
	me.light = light.visible
	me.spores = spore_time > 0.0
	me.wading = wading
	me.climbing = not climb_path.is_empty()
	me.climb_end_y = climb_path[climb_path.size()-1].y if me.climbing else player.position.y
	me.perch = perch
	me.leafy = crouched and perch_leafy()
	me.foliage = crouched and perch == null and foliage_hidden(1.5 if prone else 1.0)
	me.canopy = canopy_cover(player.position)
	me.carrying = carrying
	me.invisible = test_invisible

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
	var inside_cave: bool = f.position.distance_to(cave) < 2.3
	var hidden: bool = door.visible and inside_cave
	if f.leafy and distance > 5.5 and not f.climbing:
		hidden = true
	if f.foliage:
		hidden = true
	var facing := -creature.basis.z.dot(offset.normalized()) > 0.25
	# Jungle shade hides you; a lit flashlight mostly gives that back.
	var under_canopy: float = f.canopy*(0.15 if f.light else 0.42)
	var sight_range: float = (33.0 if f.light else (7.0 if f.prone else (10.5 if f.crouched else 20.0))) * (1.0-0.37*swamp_weight(f.position)) * (1.0-under_canopy)
	var seen: bool = not f.invisible and distance < sight_range*(1.8 if f.spores else 1.0) and (facing or distance < 3.0) and (not hidden or f.light or f.spores) and not blocked(creature.position + Vector3.UP * 1.91, f.eye,5)
	if seen:
		detection = minf(detection + delta * (2.8 if f.light else 1.7),1.0)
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
		if f.noisy and not f.invisible and distance < 14 and not chase and investigate < 1.0:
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
		goal = door.position + Vector3.FORWARD * 0.85
		goal.y = 0.0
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
		if Vector2(next.x,next.z).length() >= ISLAND_RADIUS-1.0:
			continue
		next.y = ground_surface_height(next)
		if absf(next.y-ground_surface_height(creature.position)) > step_size*1.35:
			continue
		return next
	return creature.position

func update_hud() -> void:
	var objective := "Find the battery in the clearing"
	if carrying:
		objective = "Carry the battery to the radio mast"
	if powered:
		objective = "Reach the dock. Board after the second dawn." if time < NIGHT else "Board the rescue boat at the dock."
	var phase := ("DAY" if time < DAY-28.0 else "DUSK") if time < DAY else ("NIGHT" if time < NIGHT else "DAWN")
	var limit := DAY if time < DAY else (NIGHT if time < NIGHT else DEADLINE)
	if time < FIRST_DAWN:
		phase = "NIGHT"
		limit = FIRST_DAWN
		if not carrying and not powered:
			objective = "Stay low. Find the battery in the clearing."
	var pace := 1.0
	if story != null:
		objective = story.objective()
		phase = "DAY %d  %s" % [story.day, phase]
		pace = EXPEDITION_PACE
		if time >= DAY:
			limit = NIGHT-2.0  # where the expedition clock wraps to the next dawn
	hud.text = "%s  %ds     WOOD %d     DECOYS %d     STAMINA %d     NERVE %d\n%s" % [phase,ceili((limit-time)/pace),wood,decoys,roundi(stamina),roundi(nerve*100.0),objective]
	if prone:
		hud.text += "\nLying flat (%s to get up)" % Prefs.key_name("prone")
	if story != null:
		hud.text += story.hud_lines()
	if coop != null:
		var crew: Array = []
		for s in survivors:
			if not s.local:
				var state := "aboard" if s.escaped else ("DOWN" if s.down else ("gone" if s.away else "%d m" % roundi(s.position.distance_to(player.position))))
				crew.append("%s %s" % [s.name, state])
		if not crew.is_empty():
			hud.text += "\nCREW  " + "   ".join(crew)
		if me.down:
			hud.text += "\nYou're down. Stay still: a teammate can help you up."
		if coop.revive_target != null:
			hud.text += "\nHelping %s up... %d%%" % [coop.revive_target.name, roundi(coop.revive_time/coop.REVIVE_TIME*100.0)]
	if test_invisible:
		hud.text += "\nINVISIBLE (TEST)  F9 to turn off"
	if spore_time > 0.0:
		hud.text += "\nSpores on you %ds: wade into water to wash them off" % ceili(spore_time)
	if snare_time > 0.0:
		hud.text += "\nRoots are holding your legs"
	if detection > 0.03 and not chase:
		hud.text += "\nCreature awareness %d%%" % roundi(detection*100)
	if crouched and perch == null and foliage_hidden() and not light.visible:
		hud.text += "\nConcealed in foliage"
	if crouched and perch_leafy() and not light.visible and climb_path.is_empty():
		hud.text += "\nHidden in the leaves"
	var actions := {"wood":"Collect wood","pickup":"Pick up battery","power":"Power radio and call rescue","drop":"Set down battery","climb":"Climb tree","descend":"Climb down","place_screen":"Place screen   •   T Rotate   •   B Cancel","build_door":"Build cave door","open_door":"Open cave door","close_door":"Close cave door","escape":"Board rescue boat","revive":"Help them up (hold)"}
	var key := action()
	var label: String = str(actions[key]) if actions.has(key) else (story.label(key) if story != null else key)
	prompt.text = "+" if key.is_empty() else "+\n%s  %s" % [Prefs.key_name("use"), label]
	if platform_spot() != null:
		prompt.text += "\n%s  Build platform (2 planks)" % Prefs.key_name("platform")
	if perch != null and perch.higher != null and climb_path.is_empty() and not placing_screen and near_trunk():
		prompt.text += "\n%s  Climb higher" % Prefs.key_name("climb")
	if perch != null and climb_path.is_empty() and not near_trunk():
		prompt.text += "\nWalk back to the trunk to climb"

# Expedition island alert: creatures notice you up to 80% faster as it climbs (0 in the rescue).
func alert_boost() -> float:
	return story.threats.alert*0.8 if story != null else 0.0

func foliage_hidden(reach := 1.0) -> bool:
	if story != null and story.sheltered(player.position):
		return true  # inside the keeper's cabin
	for bush in bushes:
		if player.position.distance_squared_to(bush) < 1.05*1.05*reach*reach:
			return true
	for grass in cover:
		if player.position.distance_squared_to(grass) < 1.9*1.9*reach*reach:
			return true
	return false

func finish(won: bool, reason: String) -> void:
	if ended:
		return
	ended = true
	if playtest != null:
		playtest.finished(won, reason)
	if kill_creature != null:
		notice.hide()  # shown once the kill has played (see _process)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	prompt.text = ""
	if coop != null:
		show_message(("ESCAPED" if won else "RUN ENDED") + "\n" + reason + "\n" + coop.end_text(),0.0)
		return
	show_message(("ESCAPED" if won else "RUN ENDED") + "\n" + reason + "\nPress R for a new island",0.0)






