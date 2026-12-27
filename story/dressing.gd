extends Node
# What people left behind: the furniture, lamps, marks and small things that show someone lived, waited or died in each
# place. It is all for the eye, and to hide behind: it changes no rule and draws no random numbers.

const LANTERN_HOOK := 0.36  # how high a lantern's handle is

var g
var s                       # story/expedition.gd
var base := Vector3.ZERO    # the place being dressed: the middle of its floor,
var out := Vector3.BACK     # ...the way out through its door,
var right := Vector3.RIGHT  # ...and what is on your right as you look out

var clock := 0.0
var houses: Array[MeshInstance3D] = []   # no rain falls in there (world/storm.gd)
var watchers: Array = []    # [the coat or the doll, the way it faced at first, how far it can turn, its movements or null]
var great_door: MeshInstance3D       # the lighthouse's: it swings when you shut it and jumps when something hits it
var splinters: MeshInstance3D
var great_door_yaw := 0.0
var door_seen := 0.0                 # its strength a moment ago
var hull: Node3D                     # the rescue ship, rocking
var searchlight: SpotLight3D
var hewn := 0                        # how many sides of rock the mine has so far
var hush := 20.0                     # seconds until you hear something in the house with you
var wick: QuadMesh                   # every flame's
var cups: Node3D                     # the wind gauge on the weather station: it spins up before you see why

func setup(game, story) -> void:
	g = game
	s = story
	g.add_child(self)

func _process(delta: float) -> void:
	clock += delta
	if not g.camera.is_inside_tree():
		return  # still loading: the player and the camera come last
	# While you look away, the coat and the doll turn to you.
	for w in watchers:
		var way: Vector3 = g.camera.global_position-w[0].global_position
		if w[3] != null:
			w[3].active = way.length() < 90.0
		if way.length() < 14.0 and not [0.3, 1.1, 1.9].any(func(up: float) -> bool: return g.camera.is_position_in_frustum(w[0].global_position+Vector3.UP*up)):
			w[0].rotation.y = w[1]+clampf(angle_difference(w[1], s.yaw_of(-way)), -w[2], w[2])
	# Under water near the drowned (world/reef.gd) you hear them breathe.
	if g.started and not g.ended and g.water.underwater:
		hush -= delta
		for w in watchers:
			if hush <= 0.0 and w[0].scene_file_path != "" and w[0].global_position.distance_to(g.camera.global_position) < 9.0:
				hush = randf_range(9.0, 22.0)
				g.sound.spot("creatures/house/whisper", w[0].global_position+Vector3.UP*2.0, -4.0)
	# Indoors at night: now and then a knock inside the wall, or a whisper just behind you. There is nothing there.
	if g.started and not g.ended and g.night_active() and s.indoor_at(g.player.position) > 0.0:
		hush -= delta
		if hush <= 0.0:
			hush = randf_range(28.0, 70.0)
			var behind: Vector3 = g.camera.global_position+g.camera.global_basis.z*1.5+g.camera.global_basis.x*randf_range(-0.8, 0.8)
			if randf() < 0.6:
				g.sound.spot("creatures/house/knock", behind+g.camera.global_basis.z, -5.0)
			else:
				g.sound.spot("creatures/house/whisper", behind, -11.0)
	cups.rotation.y -= delta*2.6*(1.0+maxf(1.6*g.weather_dim, 1.9*g.mood.fury))**2
	if s.door_hp < door_seen-0.2 and great_door != null and not s.door_broken:
		great_door.rotation.y = great_door_yaw+0.07*sin(clock*70.0)  # something is at it
		door_seen = move_toward(door_seen, s.door_hp, delta*8.0)
	elif s.door_hp > door_seen:
		door_seen = s.door_hp
	if hull != null:
		hull.rotation = Vector3(0.012*sin(clock*0.7), 0, 0.03*sin(clock*0.9))
		if not g.ended:   # (world/ending.gd rides the waves itself)
			hull.position.y = lerpf(hull.position.y, 0.7*g.water.swell(hull.global_position), minf(delta*1.5, 1.0))
		searchlight.rotation.y = 0.9*sin(clock*0.35)

# A door left ajar (world/doors.gd), hung at (x, z) on the left as you look out.
func ajar(x: float, z: float, wide: float, open: float) -> void:
	var hinge := Node3D.new()
	g.add_child(hinge)
	hinge.position = spot(x, 0.02, z)
	var leaf: MeshInstance3D = g.props.put("door", hinge, Vector3(wide*0.5, 0, 0))
	leaf.scale.x = wide/0.9
	g.doors.hang(hinge, s.yaw_of(-out), deg_to_rad(open), spot(x+wide*0.5, 0, z), wide)

# Something with a face. It can turn `most` degrees from the way it was put. Its movements only run while you are near.
func watches(thing: Node3D, most: float, moves: AnimationPlayer = null) -> void:
	watchers.append([thing, thing.rotation.y, deg_to_rad(most), moves])

func hang_great_door(at: Vector3, facing: Vector3) -> void:
	enter(at, facing)
	great_door = put("great_door", 0.75, 0.03, 0)
	great_door_yaw = great_door.rotation.y
	splinters = put("great_door_broken", 0.1, 0.06, -1.1)

func swing_great_door(closed: bool) -> void:
	great_door.visible = not s.door_broken
	splinters.visible = s.door_broken
	g.create_tween().tween_property(great_door, "rotation:y", great_door_yaw+(0.0 if closed else deg_to_rad(104.0)), 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# The ship that comes at dawn: a tired trawler with her lamps lit.
func fit_out(ship: Node3D) -> void:
	hull = g.props.put("ship", ship, Vector3.ZERO)
	g.props.put("ship_windows", hull, Vector3.ZERO).material_override = s.glow_material(Color("ffd890"), 1.6)
	for lamp in [[Vector3(0, 3.4, 1.7), Color("ffd890"), 2.0, 9.0], [Vector3(0, 6.7, -2.6), Color("fff2d0"), 3.0, 22.0], [Vector3(-2.2, 2.9, -1.0), Color("ff3020"), 0.3, 5.0], [Vector3(2.2, 2.9, -1.0), Color("30ff60"), 0.25, 5.0]]:
		var light := glow_light(hull, lamp[0].y, lamp[1], lamp[2], lamp[3])
		light.position = lamp[0]
		light.distance_fade_enabled = false
	searchlight = SpotLight3D.new()
	hull.add_child(searchlight)
	searchlight.position = Vector3(0, 5.2, -0.2)
	searchlight.light_color = Color("fff2d0")
	searchlight.light_energy = 20.0
	searchlight.spot_range = 120.0
	searchlight.spot_angle = 9.0

# Before anything is planted: where the floors and the wreck will be, so that no grass comes up through them.
func clear_ground() -> void:
	for place in [[s.cabin, 3.3], [s.station, 3.0], [s.hut, 2.0], [s.lighthouse, 2.6], [s.gear.pots_place(), 1.1], [s.sites.sinkhole, 4.0]]:
		g.trails.floors.append(place)
	for z in 5:
		g.trails.floors.append([wreck()*(5.6+1.3*z), 1.5])
	for c in s.mine_cells:
		g.trails.floors.append([s.cell_center(c), 2.2])

# The way from where you wake to the front half of your plane.
func wreck() -> Vector3:
	return (-g.axis*5.1+g.side*2.2).normalized()

func enter(floor_middle: Vector3, facing: Vector3) -> void:
	base = floor_middle
	out = facing
	right = facing.cross(Vector3.UP)

func spot(x: float, y: float, z: float) -> Vector3:
	return base+right*x+Vector3.UP*y+out*z

# The turn, in degrees, that points a prop's back along `way`.
func turned(way: Vector3) -> Vector3:
	return Vector3(0, rad_to_deg(s.yaw_of(way)), 0)

# The walls, floor and roof of a building, and a far plainer copy that throws their shadows: every lamp draws those six
# times over.
func building(kind: String, y := 0.0) -> void:
	houses.append(put(kind+"_shell", 0, y, 0))
	houses.back().cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	put(kind+"_shadow", 0, y, 0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

# A prop `x` metres to the right, `y` up and `z` toward the door. At turn 0 its front looks out of the door.
func put(prop: String, x: float, y: float, z: float, turn := 0.0, solid := false, pitch := 0.0, roll := 0.0) -> MeshInstance3D:
	return g.props.put(prop, g, spot(x, y, z), turned(-out)+Vector3(pitch, turn, roll), solid)

# The same, but standing on the ground outside.
func lay(prop: String, x: float, z: float, turn := 0.0, solid := false, sink := 0.03, pitch := 0.0, roll := 0.0) -> MeshInstance3D:
	var item := put(prop, x, 0.0, z, turn, solid, pitch, roll)
	item.position.y = g.ground_surface_height(item.position)-sink
	return item

# A lamp. Its light shows in the mist. With `shadows`, walls, props and creatures stop it.
# Plants never do: they sway, and a light whose shadows sway is drawn all over again every frame, which once cost as much
# as the rest of the forest.
func glow_light(parent: Node3D, height: float, color: Color, bright: float, reach: float, shadows := false) -> OmniLight3D:
	var light := OmniLight3D.new()
	parent.add_child(light)
	light.position.y = height
	light.light_color = color
	light.light_energy = bright
	light.omni_range = reach
	light.light_volumetric_fog_energy = 1.6
	light.shadow_enabled = shadows
	light.shadow_caster_mask = g.props.LAMP_BLOCKER
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60.0
	light.distance_fade_length = 10.0
	light.distance_fade_shadow = 30.0
	return light

# The free place nearest to (x, z): `room` metres from any tree or rock.
func free_near(x: float, z: float, room: float) -> Vector2:
	for ring in 6:
		for way in 8:
			var at := Vector2(x, z)+Vector2.from_angle(way*TAU/8.0)*ring*1.4
			if g.tree_clearance(spot(at.x, 0, at.y), room) and not g.karst.in_rock(spot(at.x, 0, at.y), room):
				return at
	return Vector2(x, z)

func lantern(x: float, y: float, z: float, bright: float, reach: float) -> void:
	burn(put("lantern", x, y, z, 35.0), bright, reach)

# A lantern on a cord from the roof, its foot at `y`. It swings (world/hanging.gd), and the shadows in the room with it.
func hung_lantern(x: float, y: float, z: float, roof: float, bright: float, reach: float) -> void:
	var lamp := put("lantern", x, y, z, 35.0)
	var cord: MeshInstance3D = g.props.put("rope", lamp, Vector3.UP*LANTERN_HOOK)
	cord.scale = Vector3(0.45, roof-y-LANTERN_HOOK, 0.45)
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.hanging.add(lamp, Vector3.UP*(roof-y), 0.12, burn(lamp, bright, reach))

# A flame on a wick, at this height.
func flame(parent: Node3D, height: float) -> MeshInstance3D:
	if wick == null:
		wick = QuadMesh.new()
		wick.size = Vector2(0.044, 0.08)
		wick.material = ShaderMaterial.new()
		wick.material.shader = preload("res://world/life/flame.gdshader")
	var fire := MeshInstance3D.new()
	fire.mesh = wick
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.visibility_range_end = 60.0
	parent.add_child(fire)
	fire.position.y = height
	return fire

# Light a lantern, or a candle, whose flame sits `lower`. It falters when something is near (world/lamps.gd).
# Gives back the lamp, as world/lamps.gd keeps it.
func burn(body: MeshInstance3D, bright: float, reach: float, lower := 0.0) -> Variant:
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # or its own frame would black out the room
	g.lamps.add(glow_light(body, 0.17-lower, Color("ffac5c"), bright, reach, true))
	var lamp = g.lamps.lamps.back()
	lamp.flame = flame(body, 0.122-lower)
	lamp.moths = g.critters.moths_at(body, 0.2-lower)
	return lamp

# A lantern on a post, on the way to a door. It lights only its own patch of ground, so that whatever comes out of the door
# is a shape against the light behind it. Two in a row show you how fast the dark is coming (world/mood.gd).
func lamp_post(x: float, z: float) -> void:
	var free := free_near(x, z, 0.8)
	var foot := spot(free.x, 0, free.y)
	foot.y = g.ground_surface_height(foot)
	var inward := -signf(x)*right   # its arm reaches over the path
	var wood := post(foot-Vector3.UP*0.3, 2.05)
	var arm := post(foot+Vector3.UP*1.66-inward*0.12, 0.62)
	arm.basis = Basis(out, inward, out.cross(inward))*Basis.from_scale(Vector3(0.7, 0.31, 0.7))
	for piece in [wood, arm]:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # or it would stand in a black ring
	var lamp: MeshInstance3D = g.props.put("lantern", g, foot+inward*0.38+Vector3.UP*(1.68-LANTERN_HOOK), Vector3(0, 35.0+foot.x*50.0, 0))
	g.hanging.add(lamp, Vector3.UP*LANTERN_HOOK, 1.0, burn(lamp, 1.5, 5.5))

# A mark on a wall or floor (props/marks/). `facing` is the way the surface looks, `top` where the mark's top edge points.
func mark(picture: String, at: Vector3, facing: Vector3, wide: float, top := Vector3.UP, strength := 0.9) -> void:
	var decal := Decal.new()
	var art: Texture2D = load("res://props/marks/%s.png" % picture)
	g.add_child(decal)
	decal.texture_albedo = art
	decal.size = Vector3(wide, 0.5, wide*art.get_height()/art.get_width())
	decal.basis = Basis(facing.cross(-top), facing, -top)
	decal.position = at
	decal.modulate.a = strength
	decal.normal_fade = 0.4
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 28.0
	decal.distance_fade_length = 8.0

# ---- the places ---------------------------------------------------------------------------------

# Your own plane, hours ago. It broke in two as it slid through the clearing, and you came to on the grass between the halves.
func crash_site() -> void:
	enter(wreck()*6.6, -wreck())
	base.y = g.ground_surface_height(base)
	var hull := put("plane_front", 0, -0.34, 0, 180, true, -3.0, 5.0)
	for row in 3:
		g.props.put("seats" if row != 1 else "seats_broken", hull, Vector3(-0.5, 0.35, -0.5-1.05*row), Vector3.ZERO, true)
	g.props.put("suitcase", hull, Vector3(0.55, 0.36, -2.9), Vector3(0, 70, 0))
	g.props.put("shoe", hull, Vector3(0.35, 0.36, 0.2), Vector3(0, 200, 0))
	g.props.put("wing_stub", hull, Vector3(-0.8, 2.25, -0.9), Vector3(0, 0, -6))
	g.lamps.add(glow_light(hull, 2.0, Color("ff4a2e"), 5.0, 12.0, true))
	var tail_at := free_near(-3.5, 19.0, 3.4)
	var tail := lay("plane_tail", tail_at.x, tail_at.y, 205, true, 0.35, 0, -9)
	tail.translate_object_local(Vector3(0, 0, -4.0))  # its mesh sits where it was on the whole plane
	var wing_at := free_near(6.5, 3.0, 2.0)
	lay("wing_long", wing_at.x+2.5, wing_at.y, 195, true, -0.12, 0, 4)
	var engine_at := free_near(-5.0, 5.0, 1.4)
	var engine := lay("engine", engine_at.x, engine_at.y, 30, true, 0.0, -14, 25)
	smoke(engine.position+Vector3.UP*0.6)
	lay("seats", 1.3, 7.6, 140, false, -0.25, 78)  # yours
	# What it threw out as it slid: its own dice, so nothing else on the island moves.
	var dice := RandomNumberGenerator.new()
	dice.seed = int(g.world_seed)*7919+3
	for i in 30:
		var thing: String = ["scrap_a", "suitcase", "scrap_b", "shoe", "scrap_c", "suitcase_open", "scrap_a", "seats_broken", "scrap_b", "books"][i%10]
		var at := free_near(dice.randf_range(-7, 7), dice.randf_range(2.5, 21), 0.7)
		if at.distance_to(Vector2(0, 6.6)) > 1.5 and at.distance_to(Vector2(0, 3.2)) > 1.3:
			lay(thing, at.x, at.y, dice.randf()*360.0, false, 0.04, dice.randf_range(-9, 9), dice.randf_range(-9, 9))
	# Someone else got out. They didn't walk away.
	mark("stain", spot(0.5, 0, 1.6), Vector3.UP, 1.5, out)
	for step in [[0.9, 2.9, 0.25], [1.7, 4.6, 0.5], [3.0, 6.2, 0.75]]:
		mark("smear", spot(step[0], 0, step[1]), Vector3.UP, 0.8, -out.rotated(Vector3.UP, step[2]), 0.8)

# Thin smoke that keeps rising from something that burned.
func smoke(at: Vector3) -> void:
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	puff.gradient = Gradient.new()
	puff.gradient.colors = [Color.WHITE, Color(1, 1, 1, 0)]
	var look := StandardMaterial3D.new()
	look.albedo_texture = puff
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 0.6
	var quad := QuadMesh.new()
	quad.material = look
	var column := CPUParticles3D.new()
	column.mesh = quad
	column.amount = 26
	column.lifetime = 7.0
	column.preprocess = 7.0
	column.direction = Vector3(0.25, 1, 0.1)
	column.spread = 9.0
	column.gravity = Vector3.ZERO
	column.initial_velocity_min = 0.7
	column.initial_velocity_max = 1.1
	column.scale_amount_min = 1.0
	column.scale_amount_max = 1.6
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 2.0))
	column.scale_amount_curve = grow
	column.color_ramp = Gradient.new()
	column.color_ramp.offsets = [0.0, 0.15, 1.0]
	column.color_ramp.colors = [Color(0.1, 0.1, 0.1, 0.0), Color(0.12, 0.12, 0.12, 0.32), Color(0.22, 0.23, 0.24, 0.0)]
	column.visibility_range_end = 120.0
	g.add_child(column)
	column.position = at

# The keeper's home: 5.0 x 4.2 m. He counted the nights by his bed, until he stopped.
func cabin(floor_middle: Vector3, facing: Vector3) -> void:
	enter(floor_middle, facing)
	building("cabin")
	put("table", 1.4, 0, -1.3, 0, true)
	put("mug", 1.85, 0.75, -1.15, 40)
	put("plate", 1.0, 0.75, -1.45, 10)
	put("candle", 1.9, 0.75, -1.55)
	put("page_b", 1.05, 0.755, -1.1, 24)
	put("chair", 1.25, 0, -0.45, 168)
	put("chair_broken", -0.75, 0.2, 0.75, 60, false, 0, 88)
	put("shelf", 1.35, 0, -1.93, 0)
	put("books", 1.3, 0.92, -1.93)
	put("tins", 1.15, 1.35, -1.93)
	put("bottles", 1.6, 1.35, -1.95, 20)
	put("photo_a", 1.0, 0.92, -1.9, 12)
	put("cupboard", -0.35, 0, -1.84, 0, true)
	put("kettle", -0.45, 0.69, -1.84, 30)
	put("bed", -1.98, 0, -1.02, 90, true)
	watches(put("doll", -1.95, 0.52, -1.2, 60), 180.0)
	put("workbench", 2.16, 0, 0.75, 90, true)
	put("radio", 2.2, 0.88, 0.4, 90)
	put("rope_coil", 2.1, 0.88, 1.15).scale = Vector3.ONE*0.8
	put("stove", -2.05, 0, 1.45, -90, true)
	put("bucket", -1.55, 0, 1.75)
	watches(put("coat", 1.35, 0, 1.98, 180), 55.0)
	put("photo_b", -1.1, 1.45, -2.08)
	put("shoe", 0.15, 0.02, 1.2, 130)
	hung_lantern(0.72, 1.42, -1.05, 2.42, 7.0, 14.0)   # over the table
	lamp_post(1.9, 7.5)
	lamp_post(-1.9, 13.0)
	ajar(-0.64, 2.32, 1.27, 106.0)
	put("window_broken", 2.64, 1.05, -0.7, -90)
	put("window_broken", -2.64, 1.05, 0.2, 90)
	lay("barrel", -3.3, 1.2, 0, true)
	lay("crate_open", 3.3, 0.9, 40, true)
	lay("bucket", 3.1, 2.2, 20)
	lay("cross", -5.4, 3.0, 14)
	mark("tally", spot(-2.49, 1.35, -0.9), right, 1.3)
	mark("no_light", spot(-0.35, 1.98, -2.09), out, 1.5)
	mark("stain", spot(-0.5, 0, 0.5), Vector3.UP, 1.9, out)
	mark("smear", spot(-0.15, 0, 1.75), Vector3.UP, 0.7, -out)
	mark("claws_deep", spot(1.5, 1.35, 2.31), out, 0.8)
	mark("claws", spot(-1.6, 1.5, 2.31), out, 0.7)
	mark("hand_drag", spot(-0.78, 1.25, 2.09), -out, 0.22)
	mark("hand", spot(2.49, 1.2, 1.7), -right, 0.24)

# The lighthouse's ground floor, a round room 4.2 m across. Someone tried to hold it.
func lighthouse(floor_middle: Vector3, facing: Vector3) -> void:
	enter(floor_middle, facing)
	put("generator", 0.1, 0.05, -1.5, 0, true)  # it drives the lamp
	put("crate", -1.55, 0.05, -0.5, 25, true)
	put("bedroll", 1.45, 0.05, 0.1, 80)
	put("drum", 1.35, 0.05, -1.3, 0, true)
	put("tins", -1.2, 0.05, -1.3, 30)
	put("bottles", 1.6, 0.05, 0.75, 60)
	put("photo_a", -1.5, 0.53, -0.5, 40, false, -12)
	put("shoe", 0.5, 0.05, 0.4, 200)
	lantern(-1.65, 0.53, -0.3, 6.0, 13.0)
	lamp_post(2.0, 7.5)
	lamp_post(-2.0, 13.0)
	mark("tally", spot(0, 1.7, -2.24), out, 1.2)
	mark("hand", spot(-0.5, 1.35, -2.24), out, 0.24)
	mark("stain", spot(0.3, 0.05, 1.2), Vector3.UP, 1.7, out)
	mark("smear", spot(0.1, 0.05, 2.0), Vector3.UP, 0.8, -out)
	mark("claws_deep", spot(-1.35, 1.4, 2.35), out, 0.9)
	mark("claws_deep", spot(1.4, 1.1, 2.35), out, 0.8)
	mark("it_hears", spot(-2.15, 1.75, 0.6), right, 1.3)

# Planks across a walkway from a to b: about one piece a metre, and now and then a board is gone.
func deck(a: Vector3, b: Vector3, width: float) -> void:
	var way := b-a
	var count := maxi(1, roundi(way.length()))
	for i in count:
		var piece: MeshInstance3D = g.props.put(["deck_a", "deck_b", "deck_a", "deck_c", "deck_b"][i%5], g, a+way*(i+0.5)/count)
		piece.look_at_from_position(piece.position, piece.position+way)
		piece.scale = Vector3(width/1.5, 1, way.length()/count)

func post(foot: Vector3, height: float) -> MeshInstance3D:
	var wood: MeshInstance3D = g.props.put("post", g, foot, Vector3(0, 97.0*foot.x, 0))
	wood.scale.y = height*0.5
	return wood

func rope(top: Vector3, length: float) -> Node3D:
	var line := Node3D.new()
	g.add_child(line)
	line.position = top
	var count := ceili(length)
	for i in count:
		g.props.put("rope", line, Vector3.DOWN*length*(i+1)/count, Vector3(0, 110.0*i, 0)).scale.y = length/count
	return line

# One side of a mine cell, hewn rough. No two in a row are the same.
func rock_wall(at: Vector3, outward: Vector3) -> void:
	hewn += 1
	g.props.put(["rock_wall_a", "rock_wall_b", "rock_wall_c"][hewn%3], g, at, turned(outward))

# Rails through one cell of the mine: straight on, with timber over them, or round the corner.
func lay_rails(c: Vector2i, middle: Vector3, timber: String) -> void:
	var ways: Array[Vector3] = []
	for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if s.mine_cells.has(c+n) or (c == s.mine_cells.back() and n == Vector2i(1, 0)):
			ways.append(s.mine_dir*n.x+s.mine_across()*n.y)
	if ways.size() == 2 and ways[0].dot(ways[1]) > -0.5:
		var first := ways[0] if ways[0].rotated(Vector3.UP, PI*0.5).dot(ways[1]) > 0.5 else ways[1]
		g.props.put("rails_bend", g, middle, turned(-first))
		return
	var run: Vector3 = ways[0] if ways.size() == 2 else s.mine_dir
	var rise: float = g.ground_surface_height(middle+run*1.5)-g.ground_surface_height(middle-run*1.5)
	g.props.put("rails", g, middle, turned(run)-Vector3(rad_to_deg(atan2(rise, 3.0)), 0, 0))
	if ways.size() == 2:
		g.props.put(timber, g, middle, turned(run))

# The mine: rails, timber that has held the roof up too long, lamps that should have burned out in 1951, a warning at the
# way in, and at the other end the nests they made themselves.
func mine() -> void:
	var tunnel: Array = s.mine_cells.filter(func(c: Vector2i) -> bool: return c.x >= 2)
	for i in s.mine_cells.size():
		var c: Vector2i = s.mine_cells[i]
		var middle: Vector3 = s.cell_center(c)
		g.props.put("rock_roof_a" if i%2 == 0 else "rock_roof_b", g, middle+Vector3.UP*3.25, turned(s.mine_dir)+Vector3(0, 90.0*i, 0))
		if c.x >= 2 or c == Vector2i(1, 0):
			lay_rails(c, middle, ["timber_a", "timber_b", "timber_broken"][i%3])
	for i in tunnel.size():
		enter(s.cell_center(tunnel[i]), s.mine_dir)
		var wall_side := 1.0 if i%2 == 0 else -1.0
		if i%3 == 1:
			lantern(0.95*wall_side, 0.0, 0.3, 3.6, 7.0)
		if i%3 == 2:
			put("crate" if i%2 == 0 else "crate_open", 0.95*wall_side, 0, -0.4, 20.0*i)
			put("tins", 0.8*wall_side, 0, 0.5, 70.0*i)
	enter(s.cell_center(s.mine_cells.back()), s.mine_dir)
	put("barrel", -1.1, 0, -0.6)
	put("shoe", 0.35, 0, -0.9, 30)
	mark("turn_it_off", spot(1.24, 1.55, 0), -right, 1.4)
	put("mine_mouth", 0, 0, 1.75)
	put("rubble_a", -2.3, 0, 2.7, 40)
	put("shovel", 1.12, 0, 0.75, 90, false, -10)
	put("helmet", 0.85, 0, 1.1, 140, false, 12)
	enter(s.cell_center(Vector2i(1, 0)), s.mine_dir)
	put("mine_cart", -1.35, 0.42, 0.1, 70, true, 0, 84)
	put("rubble_b", -2.1, 0, 0.8, 10)
	enter(s.cell_center(Vector2i(0, 0)), s.mine_dir)
	put("shoe", -1.2, 0, 0.9, 80)
	put("shoe", -1.0, 0, 1.15, 230)
	put("suitcase", 1.2, 0, -0.9, 50)
	put("doll", 1.25, 0.2, -0.85, 20)
	mark("stain", spot(-0.9, 0, 0.8), Vector3.UP, 2.2, out)
	mark("smear", spot(0.2, 0, 1.9), Vector3.UP, 0.9, -out)
	mark("stain_dark", spot(0.8, 0, -0.8), Vector3.UP, 2.0, out)

# The research team's lab: 5.2 x 7.2 m, its floor under water, one tube still flickering over it.
func lab(floor_middle: Vector3, facing: Vector3, ceiling: float) -> void:
	enter(floor_middle, facing)
	var high := ceiling-floor_middle.y
	building("lab", high)  # hangs from the top of its walls, because the lake is deeper on some islands
	put("lab_floor", 0, 0, 0)
	put("desk", -1.5, 0, -1.3, -90, true)
	put("chair", -0.6, 0.12, -1.0, 40, false, 0, 80)
	put("locker", 1.75, 0, -3.2, 0, true)
	put("drum", -2.0, 0, 1.6, 0, true)
	put("drum", -1.5, 0.29, 2.4, 40, false, 90)
	put("cupboard", 2.25, 0, 0.6, 90, true)
	put("clue_board", 2.44, high-1.15, -1.4, 90)
	var strip := put("strip_light", 0, high-0.42, -0.4, 90, false, 0, 7)
	var tube: OmniLight3D = glow_light(g, 0.0, Color("cfe0c8"), 4.0, 11.0, true)
	tube.position = spot(0, high-0.5, -0.4)
	g.lamps.add(tube)
	g.hanging.add(strip, Vector3.UP*0.42, 0.0, g.lamps.lamps.back())
	put("page_a", 1.6, high-0.93, 0.6, 30)
	mark("it_hears", spot(-2.46, high-0.55, -1.2), right, 1.5)
	mark("claws_deep", spot(-0.4, high-0.7, -3.46), out, 0.9)
	mark("hand_drag", spot(0.5, high-0.6, -3.46), out, 0.24)

# The fisherman's hut, open toward the water: 2.8 x 3.0 m.
func hut(floor_middle: Vector3, facing: Vector3) -> void:
	enter(floor_middle, facing)
	building("hut")
	put("net", -1.38, 0.35, 0, -90)
	put("oars", 1.32, 0, -1.2, 90, false, 0, 4)
	put("lobster_pot", 1.0, 0, 0.7, 80, true)
	put("lobster_pot", 0.95, 0.36, 0.65, 96)
	put("crate", -0.95, 0, -1.1, 6, true)
	put("bucket", -0.9, 0.48, -1.05)
	put("bedroll", 0.1, 0, -0.2, 90)
	put("bottles", -1.1, 0, 0.35, 30)
	lantern(-1.05, 0.48, -1.25, 5.0, 13.0)
	lamp_post(-2.0, 6.5)
	lay("lobster_pot", 2.3, 1.3, 30)
	lay("barrel", -2.1, 0.6, 0, true)
	mark("stain", spot(0.2, 0.02, 0.3), Vector3.UP, 1.5, out)
	mark("claws", spot(0.6, 1.4, -1.42), out, 0.6)

# The weather station: 4.0 x 4.0 m. They worked out what lives here, and it didn't help.
func station(floor_middle: Vector3, facing: Vector3, mast_top: Vector3) -> void:
	enter(floor_middle, facing)
	building("station")
	cups = put("wind_cups", 1.5, 3.71, 1.4)
	cups.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # it never stops turning: the mast light would redraw every frame
	put("window_broken", -2.1, 1.15, 0.3, 90)
	put("clue_board", -0.7, 1.05, -1.95)
	for x in [-0.55, 0.55]:  # two tables pushed together: the fuel and the binoculars are on them
		put("table", x, 0, -1.4, 90.0-90.0*signf(x), true).scale = Vector3(0.88, 1.12, 0.9)
	put("desk", -1.5, 0, 0.3, -90, true)
	put("radio", -1.55, 0.76, 0.1, -90)
	put("page_a", -1.4, 0.77, 0.75, 70)
	put("mug", -1.25, 0.76, 0.5)
	put("chair", -0.6, 0, 0.4, 250)
	put("locker", 1.7, 0, 0.9, 90, true)
	put("shelf", 1.85, 0, -0.5, 90)
	put("books", 1.85, 0.92, -0.45, 90)
	put("tins", 1.85, 1.35, -0.6, 90)
	put("bedroll", 0.35, 0, 0.75, 4)
	hung_lantern(0.0, 1.42, -1.3, 2.42, 6.0, 13.0)
	lamp_post(2.0, 7.5)
	ajar(-0.68, 2.2, 1.36, 98.0)
	lay("generator", 3.1, -0.4, 90, true)
	lay("drum", 3.0, 1.2, 0, true)
	lay("drum", -3.1, 0.4, 0, true)
	mark("stain", spot(0.5, 0, 1.2), Vector3.UP, 1.8, out)
	mark("smear", spot(0.0, 0, 2.0), Vector3.UP, 0.8, -out)
	mark("hand_drag", spot(1.0, 1.2, 1.99), -out, 0.24)
	mark("claws_deep", spot(1.4, 1.5, 2.21), out, 0.9)
	mark("no_light", spot(1.98, 1.95, -0.4), -right, 1.4)
	# The mast light that drew them up the slope.
	var beacon: OmniLight3D = glow_light(g, 0.0, Color("ff3b22"), 4.0, 26.0, true)
	beacon.position = mast_top
	beacon.distance_fade_enabled = false
	var bulb := SphereMesh.new()
	bulb.radius = 0.14
	bulb.height = 0.28
	var glass: MeshInstance3D = g.mesh(g, bulb, mast_top, Color("ff3b22"))
	glass.material_override = s.glow_material(Color("ff3b22"), 4.0)
	g.lamps.add(beacon, glass.material_override, true)

# The climbers' camp by the gorge. The fire is out, but it hasn't been out for long.
func camp(middle: Vector3, facing: Vector3) -> void:
	enter(middle, facing)
	lay("tent", 0, -2.2, 90)
	lay("bedroll", 0.1, -2.2, 88)
	lay("fire", 0, 1.2)
	lay("kettle", 0.7, 1.0, 50)
	lay("mug", -0.65, 0.85, 10)
	lay("tins", -0.9, 1.6, 40)
	lay("bottles", 1.2, 1.9, 70)
	lay("suitcase_open", -1.9, 0.2, 60)
	lay("shoe", -0.6, 2.7, 150)
	lay("cross", 3.2, -2.4, 20)
	var embers: OmniLight3D = glow_light(g, 0.0, Color("ff5a1f"), 1.8, 7.0)
	embers.position = g.ground_surface_height(spot(0, 0, 1.2))*Vector3.UP+spot(0, 0, 1.2)*Vector3(1, 0, 1)+Vector3.UP*0.25
	g.lamps.add(embers)
	mark("smear", spot(-0.9, 0, 3.6), Vector3.UP, 1.1, out)
	mark("stain", spot(-0.7, 0, 2.6), Vector3.UP, 1.7, out)

# The village the four survivors of the plane built. There are four graves.
func village(middle: Vector3) -> void:
	enter(middle, g.axis)
	for i in 4:
		lay("cross", 3.6+1.25*i, -0.8+0.35*sin(i*2.0), 8.0*sin(i*3.0), false, 0.0, 0, 5.0*sin(i*5.0))
	lay("bucket", 1.2, 0.5, 30)
	lay("doll", -1.25, 0.3, 200, false, -0.06)
	lay("barrel", -3.4, 2.2, 0, true)
	lay("crate_open", -3.0, 3.2, 30, true)
	lay("chair", -4.2, -1.6, 90)
	lay("chair", -5.6, -1.6, -90)
	lay("table", -4.9, -3.2, 12, true)
	lay("lobster_pot", 2.4, 4.4, 60)
	lamp_post(1.6, 2.6)
	lamp_post(-4.4, 5.0)
	lamp_post(2.6, -5.6)
	mark("stain_dark", spot(-4.9, 0, -1.6), Vector3.UP, 2.6, out)

# The top of the watchtower, where someone kept watch until the food ran out.
func tower(deck_middle: Vector3) -> void:
	enter(deck_middle, Vector3.BACK)
	put("bedroll", -0.8, 0, 0, 90)
	put("tins", 0.4, 0, -1.1, 20)
	put("bottles", 0.95, 0, -1.0, 70)
	put("photo_b", -0.2, 0, -1.3, 10, false, -14)
	lantern(-0.95, 0, -1.2, 4.0, 13.0)
	mark("tally", spot(0, 0.5, -1.48), out, 1.1)

# The supply boat, thrown up the beach. The hole in her side leads into the hold.
func boat(at: Vector3, facing: Vector3) -> void:
	enter(at, facing)
	var hull: MeshInstance3D = put("hull", 0, -0.45, 0, 0, true, 2.0, 17.0)
	for part in [["deck", Vector3.ZERO, Vector3.ZERO, true], ["wheelhouse", Vector3(0, 1.32, 2.7), Vector3(-4, 3, 5), true], ["mast", Vector3(0, 1.4, -1.3), Vector3(8, 20, -34), false], ["bedroll", Vector3(0.4, 0.35, 1.2), Vector3(0, 80, 0), false],
			["crate_open", Vector3(-0.3, 0.3, -0.6), Vector3(0, 30, 8), false], ["barrel", Vector3(0.7, 0.35, -1.6), Vector3(0, 0, 80), false], ["net", Vector3(1.3, 0.6, 0.2), Vector3(0, 90, -14), false]]:
		g.props.put(part[0], hull, part[1], part[2], part[3])
	var hold := glow_light(hull, 0.9, Color("ffac5c"), 3.0, 9.0, true)
	g.lamps.add(hold)
	lay("barrel", 3.6, -2.4, 0, true)
	lay("oars", -3.2, 1.8, 20, false, 0.0, 84)
	lay("lobster_pot", 4.4, 2.6, 50)

# The plane in the marsh, down since 1962 and half swallowed. `roof` is where its cabin breaks the water.
func sunken_plane(roof: Vector3, facing: Vector3) -> void:
	enter(roof-Vector3.UP*2.42, facing)
	var green: ORMMaterial3D = g.props.meshes["plane_front"].surface_get_material(0).duplicate()
	green.albedo_color = Color("7c8a6a")
	for part in [put("plane_front", 0, 0, 0, 180, true, 3.0, 4.0), put("plane_tail", 0.35, -0.5, -2.2, 174, true, -5.0, -8.0), put("wing_stub", 1.0, 2.1, 1.0, 14, false, 0, -16), put("wing_long", -1.0, 2.0, 1.1, 190, false, 0, 20)]:
		part.material_override = green
