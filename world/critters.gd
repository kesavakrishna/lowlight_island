extends RefCounted
# World v7 (owner, round 5): small ambient wildlife. No threats and no herds or birds yet.
#   moths        over the grasslands and flower drifts by day; at night only round the lamps (moths_at)
#   fish         in rivers and lakes, up and down their own stretch of water
#   frogs        on the banks of streams, lakes and marsh pools, hopping now and then
# (The night's glowing insects are the fireflies in island.gd's build_motes.) The three models are the props kit "life".
# Everything is a MultiMesh batched per 64 m tile with a short visibility range, and moves in its vertex shader only
# (world/life/), so it costs no script time per frame.

const KIT := "res://props/life/life"
const WILD := "res://props/wild/wild"   # the crows, bats and crabs of world/wildlife.gd

var g
var rng := RandomNumberGenerator.new()
var counts := {"moths": 0, "fish": 0, "frogs": 0}
var coats := {}        # shader name -> its material

func setup(game) -> void:
	g = game
	rng.seed = g.world_seed ^ 553311

func build() -> void:
	var moths := {}
	var fish := {}
	var frogs := {}
	# Moths: groups over the grassland, thicker where the flower drifts are.
	for s in g.gen.seeds:
		if s[1] != g.gen.GRASS:
			continue
		for k in range(rng.randi_range(4, 8)):
			var at := Vector3(s[0].x, 0, s[0].y)+Vector3(rng.randf_range(-70, 70), 0, rng.randf_range(-70, 70))
			if g.gen.weight(at, g.gen.GRASS) < 0.5 or g.freshwater_distance(at) < 2.0:
				continue
			var tint: Color = [Color("f2c94c"), Color("f2994a"), Color("56ccf2"), Color("bb6bd9"), Color("f4f1e8")][rng.randi()%5]
			for j in range(rng.randi_range(2, 6)):
				var p := at+Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))
				p.y = g.ground_surface_height(p)+rng.randf_range(0.6, 1.6)
				add(moths, p, rng.randf()*TAU, 1.6, tint.lerp(Color.WHITE, rng.randf()*0.2))
	# Fish and frogs: sample the water cells.
	for attempt in range(60000):
		var p := Vector3(rng.randf_range(-1150, 1150), 0, rng.randf_range(-1150, 1150))
		var kind: int = g.gen.water_kind_at(p)
		if kind == g.gen.NONE:
			# A bank: dry ground within 2 m of fresh water.
			if counts.frogs < 900 and g.gen.fresh_distance_at(p) < 2.0 and g.gen.coast_at(p) > 10.0 and rng.randf() < 0.5:
				p.y = g.ground_surface_height(p)
				add(frogs, p, rng.randf()*TAU, rng.randf_range(0.8, 1.3), Color(0.8, 0.85, 0.8).lerp(Color(1.15, 1.05, 0.8), rng.randf()))
				counts.frogs += 1
			continue
		var level: float = g.gen.water_level_at(p)
		var depth: float = level-g.ground_surface_height(p)
		if depth < 0.45 or counts.fish >= 2200:
			continue
		var heading := rng.randf()*TAU
		if kind == g.gen.RIVER:
			var flow: Vector3 = g.gen.flow_at(p)
			if flow.length() > 0.05:
				heading = atan2(-flow.x, -flow.z)
		for j in range(rng.randi_range(1, 4)):  # small shoals
			var q := p+Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.5, 1.5))
			q.y = level-minf(depth*0.5, 0.6)
			add(fish, q, heading+rng.randf_range(-0.3, 0.3), rng.randf_range(0.7, 1.4), Color(rng.randf(), 0, 0))
			counts.fish += 1
	counts.moths = commit(moths, "moth", 70.0)
	counts.fish = commit(fish, "fish", 45.0)
	counts.frogs = commit(frogs, "frog", 40.0)
	print("critters ", counts)

func add(groups: Dictionary, p: Vector3, yaw: float, size: float, colour: Color) -> void:
	var key := Vector2i(floori(p.x/64.0), floori(p.z/64.0))
	if not groups.has(key):
		groups[key] = []
	groups[key].append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE*size), p), colour])

func commit(groups: Dictionary, animal: String, reach: float) -> int:
	var total := 0
	for key in groups:
		var items: Array = groups[key]
		var centre: Vector3 = items[0][0].origin
		var view := crowd(animal, items.size(), reach)
		for i in range(items.size()):
			var t: Transform3D = items[i][0]
			t.origin -= centre
			view.multimesh.set_instance_transform(i, t)
			view.multimesh.set_instance_color(i, items[i][1])
			view.multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0, 0))
		see_from(view, reach)
		view.position = centre
		view.extra_cull_margin = 6.0
		g.add_child(view)
		total += items.size()
	return total

# Every animal of a batch is drawn when you are nearer than `reach`. The engine measures from the middle of them all, so
# without their spread the ones at the edge were gone while you stood beside them.
func see_from(view: MultiMeshInstance3D, reach: float) -> void:
	view.visibility_range_end = reach+view.multimesh.get_aabb().size.length()*0.5

func crowd(animal: String, count: int, reach: float, kit := KIT) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = g.props.meshes[animal]
	batch.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.material_override = coat(animal, kit)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = reach
	view.set_meta("alive", true)  # it moves, or its reach does (world/out_of_reach.gd)
	return view

func coat(animal: String, kit := KIT) -> ShaderMaterial:
	if not coats.has(animal):
		var material := ShaderMaterial.new()
		material.shader = load("res://world/life/%s.gdshader" % animal)
		material.set_shader_parameter("paint", load(kit+"_color.jpg"))
		material.set_shader_parameter("relief", load(kit+"_normal.jpg"))
		material.set_shader_parameter("orm", load(kit+"_orm.jpg"))
		coats[animal] = material
	return coats[animal]

# A few moths that circle a lamp all night. They go when it goes out (world/lamps.gd).
func moths_at(lamp: Node3D, height: float) -> Node3D:
	var view := crowd("moth", 6, 24.0)
	if not coats.has("lamp moth"):
		coats["lamp moth"] = coat("moth").duplicate()
		coats["lamp moth"].set_shader_parameter("at_lamp", true)
	view.material_override = coats["lamp moth"]
	for i in 6:
		view.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*randf_range(0.6, 1.1)), Vector3.ZERO))
		view.multimesh.set_instance_color(i, Color.WHITE)
		view.multimesh.set_instance_custom_data(i, Color(randf(), randf(), 0, 0))
	view.custom_aabb = AABB(Vector3.ONE*-0.8, Vector3.ONE*1.6)
	lamp.add_child(view)
	view.position.y = height
	return view
