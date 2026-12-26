extends Node3D
# What a storm looks like: rain that your flashlight shows up, drops bursting on the ground and the water, leaves torn
# loose by the wind, everything dark and shining with wet, and lightning that really strikes somewhere: the whole island
# is lit from there, so for a moment everything that stands in the dark has a shadow. story/weather.gd says when, and
# keeps the rules (stay off the high ground); nothing in here can hurt anyone. Every player's game makes its own.

const DROPS := 3800          # streaks round the camera (world/life/rain.gdshader moves them)
const SPLASHES := 460
const LEAVES := 130
const SPLASH_LASTS := 0.34   # as in splash.gdshader
const SOAKS_IN := 45.0       # seconds until everything is wet
const DRIES_IN := 260.0
const FLASHES := [[0.0, 1.0], [0.05, 0.25], [0.09, 0.9], [0.15, 0.1], [0.24, 0.65], [0.4, 0.0]]   # [seconds, how bright]
const SOUND := 340.0         # metres a second

var g
var raining := false
var soaked := 0.0
var clock := 0.0
var drops := ShaderMaterial.new()
var landing := ShaderMaterial.new()
var torn := ShaderMaterial.new()
var rain: MultiMeshInstance3D
var splashes: MultiMeshInstance3D
var leaves: MultiMeshInstance3D
var next_splash := 0
var owed := 0.0
var bolt := MeshInstance3D.new()
var spark := ShaderMaterial.new()
var glare := DirectionalLight3D.new()
var since := INF             # seconds since the last bolt

func build(game) -> void:
	g = game
	g.add_child(self)
	rain = crowd(streak(), DROPS, "rain", drops)
	leaves = crowd(streak(true), LEAVES, "blown", torn)
	splashes = crowd(crown(), SPLASHES, "splash", landing, true)
	for i in SPLASHES:
		splashes.multimesh.set_instance_custom_data(i, Color(-100, 0, 0))
	bolt.material_override = spark
	spark.shader = preload("res://world/life/bolt.gdshader")
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.extra_cull_margin = 500.0
	bolt.hide()
	add_child(bolt)
	glare.light_color = Color("c3d2ff")
	glare.shadow_enabled = true
	glare.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	glare.directional_shadow_max_distance = 70.0
	glare.light_volumetric_fog_energy = 0.6
	glare.light_specular = 0.35   # or wet sand turns into one white blot
	glare.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	glare.hide()
	add_child(glare)

func crowd(mesh: Mesh, many: int, look: String, paint: ShaderMaterial, own := false) -> MultiMeshInstance3D:
	var view := MultiMeshInstance3D.new()
	view.multimesh = MultiMesh.new()
	view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	view.multimesh.use_custom_data = own
	view.multimesh.mesh = mesh
	view.multimesh.instance_count = many
	paint.shader = load("res://world/life/%s.gdshader" % look)
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3.ONE*-2000.0, Vector3.ONE*4000.0)  # the shader puts them round the camera
	view.hide()
	add_child(view)
	return view

func streak(flat := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_normal(Vector3.UP)
		st.set_uv(c)
		st.add_vertex(Vector3(c.x*2.0-1.0, 0, c.y*2.0-1.0) if flat else Vector3(c.x-0.5, c.y, 0))
	return st.commit()

# A ring on the ground, and two upright cards for the drops that jump.
func crown() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for card in 3:
		for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(Vector3.UP)
			st.set_uv(c)
			st.set_uv2(Vector2(0.0 if card == 0 else 1.0, 0))
			if card == 0:
				st.add_vertex(Vector3(c.x-0.5, 0.0, c.y-0.5)*0.17)
			else:
				st.add_vertex((Vector3(c.x-0.5, 1.0-c.y, 0)*Vector3(0.15, 0.11, 1)).rotated(Vector3.UP, card*PI*0.5))
	return st.commit()

# Called every step (story/weather.gd). `strength`: 0 on a fair day to 1 in a storm. `damp`: fog alone wets things a little.
func step(delta: float, strength: float, damp: float) -> void:
	clock += delta
	var falls := smoothstep(0.35, 0.9, strength)
	soaked = move_toward(soaked, maxf(minf(falls*1.5, 1.0), damp), delta/(SOAKS_IN if falls > 0.0 or damp > soaked else DRIES_IN))
	RenderingServer.global_shader_parameter_set("soaked", soaked)
	RenderingServer.global_shader_parameter_set("rain", falls)
	var here: Vector3 = g.player.global_position
	var indoors: float = g.story.indoor_at(here)
	var house := near_house(here)
	raining = falls > 0.0 and not g.water.underwater and (indoors < 0.3 or house != null)
	rain.visible = raining
	if raining:
		drops.set_shader_parameter("heavy", falls*(1.0-0.55*g.canopy_shade))  # under thick trees less gets through
		drops.set_shader_parameter("slant", 2.0+5.0*strength)
		if house != null:
			var box: AABB = house.mesh.get_aabb()
			drops.set_shader_parameter("house", (house.global_transform*Transform3D(Basis().scaled(box.size*0.5), box.get_center())).affine_inverse())
	splash(delta, falls if raining else 0.0, here)
	var gale: float = maxf(smoothstep(0.5, 1.0, strength), 0.7*g.mood.fury)
	leaves.visible = gale > 0.05 and indoors < 0.3 and not g.water.underwater
	torn.set_shader_parameter("many", gale*(0.35+0.65*g.regional_cover(here)))

func near_house(p: Vector3) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var least := 26.0
	for house in g.story.dressing.houses:
		var far: float = house.global_position.distance_to(p)
		if far < least:
			least = far
			best = house
	return best

# ---- where it lands ------------------------------------------------------------------------------------------------

func splash(delta: float, falls: float, here: Vector3) -> void:
	splashes.visible = falls > 0.0
	if falls <= 0.0:
		return
	landing.set_shader_parameter("clock", clock)
	owed = minf(owed+delta*falls*SPLASHES/SPLASH_LASTS, 40.0)
	while owed >= 1.0:
		owed -= 1.0
		var p: Vector3 = here+Vector3.RIGHT.rotated(Vector3.UP, randf()*TAU)*12.0*pow(randf(), 0.7)
		if g.story.indoor_at(Vector3(p.x, g.ground_surface_height(p)+0.5, p.z)) > 0.3:
			continue
		var deep: float = g.water.depth_at(p)
		p.y = (g.water.surface_at(p) if deep > 0.0 else g.ground_surface_height(p))+0.012
		splashes.multimesh.set_instance_transform(next_splash, Transform3D(Basis(Vector3.UP, randf()*TAU).scaled(Vector3.ONE*randf_range(0.6, 1.3)), p))
		splashes.multimesh.set_instance_custom_data(next_splash, Color(clock, 1.0 if deep > 0.0 else 0.0, 0))
		next_splash = (next_splash+1)%SPLASHES

# ---- lightning -----------------------------------------------------------------------------------------------------

# A bolt from the clouds, somewhere out there, or `where` you say. Returns how many metres away: the thunder takes a second
# for every 340.
func strike(where := Vector3.INF) -> float:
	var from: Vector3 = g.camera.global_position
	var at := where if where != Vector3.INF else from+Vector3.RIGHT.rotated(Vector3.UP, randf()*TAU)*randf_range(180.0, 950.0)
	var away := Vector2(at.x-from.x, at.z-from.z).length()
	at.y = maxf(g.ground_surface_height(at), g.gen.SEA)
	var top := at+Vector3(randf_range(-90, 90), 340.0, randf_range(-90, 90))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := jagged(top, at, 6, 0.11)
	ribbon(st, trunk, from, away*0.006+0.8, 1.0)
	for i in randi_range(5, 9):
		var k := randi_range(6, trunk.size()-14)
		var way: Vector3 = (trunk[k+6]-trunk[k]).normalized().rotated(Vector3(randf()-0.5, randf()-0.5, randf()-0.5).normalized(), randf_range(0.4, 1.1))
		ribbon(st, jagged(trunk[k], trunk[k]+way*randf_range(40.0, 130.0), 4, 0.14), from, away*0.0035+0.4, randf_range(0.25, 0.6))
	bolt.mesh = st.commit()
	glare.global_transform = Transform3D(Basis.looking_at(from-(at.lerp(top, 0.55)), Vector3.UP), from)
	since = 0.0
	return away

# A line that has been broken over and over.
func jagged(a: Vector3, b: Vector3, times: int, wild: float) -> PackedVector3Array:
	var line := PackedVector3Array([a, b])
	for n in times:
		var finer := PackedVector3Array()
		for i in line.size()-1:
			var off := line[i].distance_to(line[i+1])*wild
			finer.append(line[i])
			finer.append((line[i]+line[i+1])*0.5+Vector3(randf_range(-off, off), randf_range(-off, off)*0.4, randf_range(-off, off)))
		finer.append(line[-1])
		line = finer
	return line

func ribbon(st: SurfaceTool, line: PackedVector3Array, eye: Vector3, wide: float, bright: float) -> void:
	for i in line.size()-1:
		var side := (line[i+1]-line[i]).cross(line[i]-eye).normalized()*wide*0.5
		var thin := 1.0-0.6*float(i)/line.size() if bright < 1.0 else 1.0
		var quad := [[line[i]-side, 0.0], [line[i]+side, 1.0], [line[i+1]+side, 1.0], [line[i+1]-side, 0.0]]
		for c in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(quad[c][1], bright*thin))
			st.add_vertex(quad[c][0])

func _process(delta: float) -> void:
	flicker(delta)   # on its own, or a bolt that ends the run would stay lit

func flicker(delta: float) -> void:
	since += delta
	var now := 0.0
	for i in FLASHES.size()-1:
		if since >= FLASHES[i][0] and since < FLASHES[i+1][0]:
			now = lerpf(FLASHES[i][1], FLASHES[i+1][1], inverse_lerp(FLASHES[i][0], FLASHES[i+1][0], since))
	bolt.visible = now > 0.0
	glare.visible = now > 0.05
	spark.set_shader_parameter("glow", now)
	glare.light_energy = 3.2*now
	g.flash = now
