extends RefCounted
# The crows, bats and crabs. They startle you, and they warn you (Kesav, 25 December 2026): nobody creeps up on a flock of
# crows, not you, and not the thing that is after you.
#   crows   sit in flocks on roofs, wrecks and open ground. Whatever comes near sends the whole flock up over the trees,
#           and it is heard. Crouch, and you can pass closer. Others wheel all day over the places where people died
#   bats    big fruit bats. They hang in the mine, the cave and the cabin until you wake them, and then pour out past you.
#           At nightfall they stream out of the mine, and all night a few hunt over the clearings
#   crabs   along the tide line; they keep out of your way
# In co-op every game moves its own. They answer to the same people and creatures, so they agree well enough. They fly and
# run in their shaders (world/life/); this script only says when. It has its own random numbers.

const HEARD := 30.0          # metres: how far a flock's alarm carries, when you are the one who raised it
const SEEN := 130.0          # metres: how far away a sitting crow is still drawn
const ON := ["plane_front", "plane_tail", "wing_long", "wing_stub", "engine", "hull", "wheelhouse", "cabin_shell", "hut_shell",
		"station_shell", "ruin_a", "ruin_b", "cross", "well"]   # what crows like to sit on
const WHEELING := AABB(Vector3(-26, -9, -26), Vector3(52, 18, 52))
const FLYING := AABB(Vector3(-160, -40, -160), Vector3(320, 90, 320))

class Flock:
	var at := Vector3.ZERO           # its middle
	var seats: Array[Vector3] = []   # where each of them sits
	var wide := 0.0                  # how far the outermost one sits from the middle
	var view: MultiMeshInstance3D
	var gone := -1.0                 # seconds since it went up, or -1 while it sits

class Roost:
	var at := Vector3.ZERO
	var view: MultiMeshInstance3D
	var gone := -1.0
	var nightly := false             # wakes when night falls, not when you come

var g                                # island.gd
var rng := RandomNumberGenerator.new()
var flocks: Array[Flock] = []
var roosts: Array[Roost] = []
var circles: Array[MultiMeshInstance3D] = []
var crabs := {}                      # 8 m cell -> one crab's place in it
var next := 0                        # the flock whose turn it is to look about
var caw_in := 20.0                   # seconds until one of them calls
var click_in := 0.0
var was_day := 1.0

func setup(game) -> void:
	g = game
	rng.seed = int(g.world_seed)*977+11

func build() -> void:
	settle_crows()
	wheel_over_the_dead()
	hang_bats()
	leave_crabs()
	print("wildlife: %d flocks, %d circling, %d roosts, %d crab spots" % [flocks.size(), circles.size(), roosts.size(), crabs.size()])

func crowd(animal: String, poses: Array[Transform3D], reach: float, look: Material) -> MultiMeshInstance3D:
	var view: MultiMeshInstance3D = g.critters.crowd(animal, poses.size(), reach, g.critters.WILD)
	view.material_override = look
	for i in poses.size():
		view.multimesh.set_instance_transform(i, poses[i])
		view.multimesh.set_instance_color(i, Color.WHITE)
		view.multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0.5, 0.5))
	g.critters.see_from(view, reach)
	g.add_child(view)
	return view

func coat(animal: String, change := {}) -> ShaderMaterial:
	var material: ShaderMaterial = g.critters.coat(animal, g.critters.WILD)
	if change.is_empty():
		return material
	material = material.duplicate()
	for what in change:
		material.set_shader_parameter(what, change[what])
	return material

func sized(size: float) -> Basis:
	return Basis.IDENTITY.scaled(Vector3.ONE*size)

# ---- crows --------------------------------------------------------------------------------------

func settle_crows() -> void:
	# On what people left: every wreck, roof and grave within 24 m of another shares a flock.
	var places: Array = []           # [middle, [things]]
	var liked := ON.map(func(name: String) -> Mesh: return g.props.meshes[name])
	for thing in g.get_children():
		if thing is MeshInstance3D and thing.mesh in liked:
			var near := places.filter(func(p: Array) -> bool: return p[0].distance_to(thing.position) < 24.0)
			if near.is_empty():
				places.append([thing.position, [thing]])
			else:
				near[0][1].append(thing)
	for p in places:
		var seats: Array[Vector3] = []
		for i in rng.randi_range(7, 10):
			var seat := seat_on(p[1][i%p[1].size()])
			if seat != Vector3.INF and seats.all(func(q: Vector3) -> bool: return q.distance_to(seat) > 0.5):
				seats.append(seat)
		add_flock(seats)
	# And on open ground, well apart.
	for attempt in 20000:
		if flocks.size() >= places.size()+18:
			break
		var p := Vector3(rng.randf_range(-800, 800), 0, rng.randf_range(-800, 800))
		if g.coast_depth(p) < 3.0 or g.freshwater_distance(p) < 4.0 or g.regional_cover(p) > 0.25 or g.ground_grade(p) > 0.35:
			continue
		if g.karst.in_rock(p, 5.0) or not g.tree_clearance(p, 5.0) or flocks.any(func(f: Flock) -> bool: return Vector2(f.at.x-p.x, f.at.z-p.z).length() < 70.0):
			continue
		var seats: Array[Vector3] = []
		for i in rng.randi_range(5, 9):
			var q := p+Vector3.RIGHT.rotated(Vector3.UP, rng.randf()*TAU)*4.0*sqrt(rng.randf())
			seats.append(Vector3(q.x, g.ground_surface_height(q), q.z))
		add_flock(seats)

# A place to sit on something: the highest thing under a random point of it that isn't too steep. INF if there is none.
func seat_on(thing: MeshInstance3D) -> Vector3:
	var shape: TriangleMesh = thing.mesh.generate_triangle_mesh()
	var pose := thing.global_transform
	var box := pose*thing.mesh.get_aabb()
	for attempt in 40:
		var from := Vector3(rng.randf_range(box.position.x, box.end.x), box.end.y+1.0, rng.randf_range(box.position.z, box.end.z))
		var hit: Dictionary = shape.intersect_ray(pose.affine_inverse()*from, pose.basis.inverse()*Vector3.DOWN)
		if not hit.is_empty():
			var seat: Vector3 = pose*hit.position
			if seat.y > box.position.y+box.size.y*0.45 and absf((pose.basis*hit.normal).normalized().y) > 0.6:
				return seat
	return Vector3.INF

func add_flock(seats: Array[Vector3]) -> void:
	if seats.size() < 2:
		return
	var flock := Flock.new()
	flock.seats = seats
	for p in seats:
		flock.at += p/seats.size()
	for p in seats:
		flock.wide = maxf(flock.wide, p.distance_to(flock.at))
	var poses: Array[Transform3D] = []
	for p in seats:
		var size := rng.randf_range(1.2, 1.45)
		poses.append(Transform3D(sized(size), p-flock.at+Vector3.UP*0.135*size))
	flock.view = crowd("crow", poses, SEEN, coat("crow"))
	flock.view.position = flock.at
	flocks.append(flock)

# By day they wheel high over the places where people died: you can see from far away where those are.
func wheel_over_the_dead() -> void:
	var s = g.story
	var wheeling := coat("crow", {"circling": true})
	for place in [s.dressing.wreck()*9.0, s.cell_center(s.mine_cells.back()), s.sites.plane, s.sites.village, s.sites.shipwreck, s.lab]:
		var poses: Array[Transform3D] = []
		for i in rng.randi_range(4, 7):
			poses.append(Transform3D(sized(rng.randf_range(1.3, 1.6)), Vector3.ZERO))
		var view := crowd("crow", poses, 520.0, wheeling)
		view.position = Vector3(place.x, g.ground_surface_height(place)+rng.randf_range(30.0, 42.0), place.z)
		view.custom_aabb = WHEELING
		circles.append(view)

# Who could send them up: [where, how near the nearest bird it has to come]. They hear you as the creatures do.
func comers() -> Array:
	var out := []
	for s in g.survivors:
		if s.active():
			out.append([s.position, clampf(s.noise, 3.0, 22.0)])
	for c in g.population.list:
		if g.population.up(c):
			out.append([c.body.global_position, 8.0])
	if g.creature.visible:
		out.append([g.creature.global_position, 8.0])
	for c in g.story.sleepers:
		if c.anim.current_animation != "sleep":
			out.append([c.body.global_position, 8.0])
	var threats = g.story.threats
	for c in threats.stalkers+threats.gliders:
		if c.body.visible:
			out.append([c.body.global_position, 8.0])
	if not threats.lowlight.is_empty():
		out.append([threats.lowlight.body.global_position, 42.0])   # they feel him coming long before you do
	return out

func watch(flock: Flock, delta: float) -> void:
	if flock.gone < 0.0:
		for c in comers():
			if flock.at.distance_to(c[0]) < c[1]+flock.wide and flock.seats.any(func(p: Vector3) -> bool: return p.distance_to(c[0]) < c[1]):
				send_up(flock, c[0])
				return
	else:
		flock.gone += delta
		flock.view.set_instance_shader_parameter("fled", flock.gone)
		if flock.gone > 20.0:
			flock.view.hide()
		# They come back when it is quiet, and only while you aren't looking.
		if flock.gone > 75.0 and out_of_sight(flock.at) and comers().all(func(c: Array) -> bool: return flock.at.distance_to(c[0]) > 30.0):
			flock.gone = -1.0
			flock.view.set_instance_shader_parameter("fled", -1.0)
			flock.view.custom_aabb = AABB()
			flock.view.visibility_range_end = SEEN
			flock.view.show()

func out_of_sight(at: Vector3) -> bool:
	var to: Vector3 = at-g.camera.global_position
	return to.length() > SEEN+5.0 or to.length() > 30.0 and to.normalized().dot(-g.camera.global_basis.z) < 0.2

func send_up(flock: Flock, from: Vector3) -> void:
	flock.gone = 0.0
	var away := flock.at-from
	away.y = 0.0
	if away.length() < 0.5:
		away = Vector3.RIGHT.rotated(Vector3.UP, randf()*TAU)
	flock.view.set_instance_shader_parameter("away", away.normalized())
	flock.view.set_instance_shader_parameter("fled", 0.0)
	flock.view.custom_aabb = FLYING
	flock.view.visibility_range_end = SEEN*2.5   # over the trees you see them from much further away
	var far := flock.at.distance_to(g.player.position)
	if far < 100.0:
		g.sound.spot("life/flock", flock.at+Vector3.UP*2.0, 4.0)
		g.hint("crows", "Crows fly up when anything comes close, and everything nearby hears it. Crouch to slip past them. When a flock goes up somewhere else, something is there.")
	# Not the ones on your own wreck: you have only just come to, and don't know better.
	if from.distance_to(g.player.position) < 0.5 and Vector2(flock.at.x, flock.at.z).length() > 45.0:
		g.sound.noise = maxf(g.sound.noise, HEARD)

# ---- bats ---------------------------------------------------------------------------------------

func hang_bats() -> void:
	var s = g.story
	# In the mine: three times on the way in, and out along the tunnel.
	var cells: Array = s.mine_cells
	for i in [cells.size()-3, cells.size()/2+1, cells.size()/3]:
		var c: Vector2i = cells[i]
		hang(under(["rock_roof_a", "rock_roof_b"], s.cell_center(c)+Vector3.UP*1.4, 1.2, 26), way_out_of_the_mine(c))
	# In the cabin, from the tie beams, and out through the door.
	s.dressing.enter(s.cabin_floor, s.cabin_dir)
	var d = s.dressing
	hang(under(["cabin_shell"], d.spot(0.3, 1.5, -0.4), 1.8, 26), [d.spot(0, 1.7, 1.4), d.spot(0, 1.5, 3.4), d.spot(0.5, 3.5, 9.0), d.spot(3.0, 12.0, 26.0)])
	# In the cave by the crash.
	var cave: Transform3D = g.hideouts.cave_pose
	hang(under(["cave"], cave*Vector3(0, 1.0, 0.7), 1.1, 20), [cave*Vector3(0, 1.4, -1.2), cave*Vector3(0, 1.3, -3.4), cave*Vector3(0.4, 3.0, -8.0), cave*Vector3(3.0, 12.0, -26.0)])
	# The ones that leave the mine at nightfall.
	var mouth: Vector3 = s.cell_center(cells.back())
	var crowded: Array[Vector3] = []
	for i in 110:
		crowded.append(mouth-s.mine_dir*1.5+Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(1.5, 2.3), rng.randf_range(-0.6, 0.6)))
	hang(crowded, way_out_of_the_mine(cells.back()), true)
	# And the ones that hunt all night, over open ground and still water.
	var hunting := coat("bat", {"hunting": true})
	var clearings := 0
	for attempt in 8000:
		var p := Vector3(rng.randf_range(-800, 800), 0, rng.randf_range(-800, 800))
		if g.coast_depth(p) < 2.0 or g.regional_cover(p) > 0.45 or not g.tree_clearance(p, 7.0) or g.karst.in_rock(p, 8.0):
			continue
		var poses: Array[Transform3D] = []
		for i in rng.randi_range(2, 4):
			poses.append(Transform3D(sized(rng.randf_range(1.3, 1.9)), Vector3.ZERO))
		var view := crowd("bat", poses, 38.0, hunting)
		view.position = Vector3(p.x, g.ground_surface_height(p)+rng.randf_range(3.5, 6.0), p.z)
		view.custom_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 6, 16))
		clearings += 1
		if clearings >= 60:
			break

# Places to hang from, in the nearest of these things: whatever is over random points around `from`.
func under(names: Array, from: Vector3, wide: float, count: int) -> Array[Vector3]:
	var over := names.map(func(name: String) -> Mesh: return g.hideouts.rock.mesh if name == "cave" else g.props.meshes[name])
	var thing: MeshInstance3D
	for t in g.get_children():
		if t is MeshInstance3D and t.mesh in over and (thing == null or t.global_position.distance_to(from) < thing.global_position.distance_to(from)):
			thing = t
	var out: Array[Vector3] = []
	if thing == null:
		return out
	var shape: TriangleMesh = thing.mesh.generate_triangle_mesh()
	var there := thing.global_transform.affine_inverse()
	for attempt in count*3:
		var p := from+Vector3.RIGHT.rotated(Vector3.UP, rng.randf()*TAU)*wide*sqrt(rng.randf())
		var hit: Dictionary = shape.intersect_ray(there*p, there.basis*Vector3.UP)
		if not hit.is_empty() and out.size() < count:
			out.append(thing.global_transform*Vector3(hit.position))
	return out

func way_out_of_the_mine(from: Vector2i) -> Array:
	var s = g.story
	# Back from the way in to every cell, and then forward again.
	var came := {s.mine_cells.back(): s.mine_cells.back()}
	var queue: Array = [s.mine_cells.back()]
	while not queue.is_empty() and not came.has(from):
		var c: Vector2i = queue.pop_front()
		for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if s.mine_cells.has(c+n) and not came.has(c+n):
				came[c+n] = c
				queue.append(c+n)
	var way: Array = []
	var c := from
	while came.has(c):
		var on: Vector2i = came[c]
		if way.is_empty() or on == c or on-c != c-way.back()[1]:   # only where it turns
			way.append([s.cell_center(c)+Vector3.UP*1.9, c])
		if on == c:
			break
		c = on
	var out := way.map(func(w: Array) -> Vector3: return w[0])
	var mouth: Vector3 = out.back()
	return out.slice(-6)+[mouth+s.mine_dir*3.5, mouth+s.mine_dir*10.0+Vector3.UP*4.0, mouth+s.mine_dir*34.0+Vector3.UP*17.0]

func hang(places: Array[Vector3], way: Array, nightly := false) -> void:
	if places.size() < 3:
		return
	var roost := Roost.new()
	for p in places:
		roost.at += p/places.size()
	var poses: Array[Transform3D] = []
	for p in places:
		var size := rng.randf_range(1.4, 2.0)
		poses.append(Transform3D(sized(size), p-roost.at+Vector3.DOWN*0.045*size))
	var route := PackedVector3Array([roost.at]+way)
	var turns := route.size()
	route.resize(10)
	roost.view = crowd("bat", poses, 160.0 if nightly else 45.0, coat("bat", {"way": route, "turns": turns, "spread": 14.0 if nightly else 1.5}))
	roost.view.position = roost.at
	roost.view.visible = not nightly
	roost.nightly = nightly
	roosts.append(roost)

func wake(roost: Roost) -> void:
	roost.gone = 0.0
	roost.view.show()
	roost.view.custom_aabb = FLYING
	roost.view.set_instance_shader_parameter("fled", 0.0)
	g.sound.spot("life/bats", roost.at.lerp(g.player.position, 0.4), 2.0)

func watch_bats(delta: float) -> void:
	var night_falls: bool = was_day >= 0.3 and g.daylight < 0.3
	was_day = g.daylight
	for roost in roosts:
		if roost.gone >= 0.0:
			roost.gone += delta
			roost.view.set_instance_shader_parameter("fled", roost.gone)
			if roost.gone > (30.0 if roost.nightly else 16.0):
				roost.view.hide()
			if roost.gone > 1200.0 and out_of_sight(roost.at) and g.player.position.distance_to(roost.at) > 45.0:
				roost.gone = -1.0
				roost.view.custom_aabb = AABB()
				roost.view.set_instance_shader_parameter("fled", -1.0)
				roost.view.visible = not roost.nightly
		elif roost.nightly:
			if night_falls and g.player.position.distance_to(roost.at) < 150.0:
				wake(roost)
		elif g.player.position.distance_to(roost.at) < (3.6 if g.crouched else 5.2) and clear_way(roost):
			wake(roost)

# They wait until you can see them, and until the way out is open (the cave has a door).
func clear_way(roost: Roost) -> bool:
	if roost.at.distance_to(g.cave) < 5.0 and g.door.visible:
		return false
	return not g.blocked(g.camera.global_position, roost.at+Vector3.DOWN*0.3)

# ---- crabs --------------------------------------------------------------------------------------

func leave_crabs() -> void:
	var groups := {}
	var count := 0
	for attempt in 60000:
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		if absf(g.coast_depth(p)) > 14.0:
			continue
		p.y = g.ground_surface_height(p)
		var above: float = p.y-g.water.SEA_BASE
		if above < 0.15 or above > 1.7 or g.karst.in_rock(p, 1.0):
			continue
		for k in rng.randi_range(1, 4):
			var q := p+Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2.5, 2.5))
			q.y = g.ground_surface_height(q)
			if q.y < g.water.SEA_BASE or q.y > g.water.SEA_BASE+2.2:
				continue
			var key := Vector2i(floori(q.x/64.0), floori(q.z/64.0))
			if not groups.has(key):
				groups[key] = []
			groups[key].append(q)
			crabs[Vector2i(floori(q.x/8.0), floori(q.z/8.0))] = q
			count += 1
		if count > 700:
			break
	for key in groups:
		var poses: Array[Transform3D] = []
		var middle: Vector3 = groups[key][0]
		for q in groups[key]:
			poses.append(Transform3D(sized(rng.randf_range(0.6, 1.25)), q-middle))
		var view := crowd("crab", poses, 34.0, coat("crab"))
		view.position = middle
		view.extra_cull_margin = 4.0
		for i in poses.size():
			var q: Vector3 = groups[key][i]
			var rise := Vector2(g.ground_surface_height(q+Vector3.RIGHT)-g.ground_surface_height(q-Vector3.RIGHT), g.ground_surface_height(q+Vector3.BACK)-g.ground_surface_height(q-Vector3.BACK))*0.5
			view.multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0.5+0.5*clampf(rise.x, -1.0, 1.0), 0.5+0.5*clampf(rise.y, -1.0, 1.0)))

# ---- every step ---------------------------------------------------------------------------------

func step(delta: float) -> void:
	var here: Vector3 = g.player.position
	RenderingServer.global_shader_parameter_set("intruder", here)
	# Flocks in the air are moved on every step; of the ones that sit, three look about.
	for flock in flocks:
		if flock.gone >= 0.0:
			watch(flock, delta)
	for i in mini(3, flocks.size()):
		next = (next+1)%flocks.size()
		if flocks[next].gone < 0.0 and flocks[next].at.distance_to(here) < 160.0:
			watch(flocks[next], delta)
	watch_bats(delta)
	caw_in -= delta
	if caw_in < 0.0:
		caw_in = randf_range(14.0, 38.0)
		var near := flocks.filter(func(f: Flock) -> bool: return f.gone < 0.0 and f.at.distance_to(here) < 80.0)
		if not near.is_empty() and g.daylight > 0.25 and g.indoor < 0.5:
			g.sound.spot("life/caw", near.pick_random().at+Vector3.UP, -3.0)
	click_in -= delta
	if click_in < 0.0 and Vector2(g.player.velocity.x, g.player.velocity.z).length() > 0.6:
		click_in = randf_range(0.7, 2.2)
		var cell := Vector2i(floori(here.x/8.0), floori(here.z/8.0))
		var crab: Vector3 = crabs.get(cell, Vector3.INF)
		if crab.distance_to(here) < 6.0:
			g.sound.spot("life/crabs", crab, -9.0)
