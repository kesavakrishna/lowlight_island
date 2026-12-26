extends RefCounted
# The cable below the summit (STORY.md). The weather station's crew strung it to get down in a hurry, over whatever lies
# in the way. It still holds, but the pulley is gone: somebody took it to the gorge camp. Fit the pulley, and you can
# ride down, even with the fuel can. It screams all the way, so whatever is near hears you come. Jump lets go early.
#
# In co-op the host only remembers that the pulley is fitted. Each game moves the pulley by itself, over the head of
# whoever is riding.

const RING := 2.42      # metres above the ground: where the cable is tied at each end
const GRIP := 2.0      # how far below the cable your feet hang,
const BEHIND := 0.34    # ...and how far your eyes are behind the bar
const FASTEST := 15.0   # metres a second
const HEARD := 30.0     # metres: how far the pulley's scream carries
const RETURNS := 9.0    # metres a second: a weight on a line draws the pulley back up

var g                      # island.gd
var s                      # story/expedition.gd
var top := Vector3.INF     # the ground under the upper end,
var foot := Vector3.INF    # ...and under the lower one. INF: this island has no place for a cable
var span := 0.0            # metres along the ground from one to the other
var sag := 0.0
var fitted := false
var riding := false        # you are on it
var way := 0.0             # how far along the pulley is, in metres
var speed := 0.0
var pulley: Node3D
var scream := AudioStreamPlayer3D.new()

func setup(game, story) -> void:
	g = game
	s = story

# ---- planning -----------------------------------------------------------------------------------

func exists() -> bool:
	return top != Vector3.INF

# From somewhere near the station, down and across. The best cable has the deepest drop under it, and water if it can.
func plan() -> void:
	var dice := RandomNumberGenerator.new()   # its own, so that no other place moves
	dice.seed = int(g.world_seed)*77+3
	var best := 6.0
	for attempt in 6000:
		if attempt >= 2500 and exists():
			break   # only an island where that found nothing looks further away
		var a: Vector3 = s.ground(s.station+Vector3.RIGHT.rotated(Vector3.UP, dice.randf()*TAU)*dice.randf_range(14.0, 60.0+attempt*0.05))
		if not end_ok(a):
			continue
		for k in 5:
			var b: Vector3 = s.ground(a+Vector3.RIGHT.rotated(Vector3.UP, dice.randf()*TAU)*dice.randf_range(80.0 if attempt < 2500 else 60.0, 175.0))
			var long := Vector2(b.x-a.x, b.z-a.z).length()
			if a.y-b.y < long*0.1 or a.y-b.y > long*0.42 or not end_ok(b):
				continue
			var score := worth(a, b)-a.distance_to(s.station)*0.04
			if score > best:
				best = score
				lay(a, b)
	if not exists():
		return
	for at in range(0, int(span), 5):
		s.reserve(s.ground(point(at)), 3.5)
	s.reserve(top, 4.5)
	s.reserve(foot, 4.5)

func lay(a: Vector3, b: Vector3) -> void:
	top = a
	foot = b
	span = Vector2(b.x-a.x, b.z-a.z).length()
	sag = minf(span*0.025, (a.y-b.y)*0.2)

func end_ok(p: Vector3) -> bool:
	if not s.dry(p, 8.0) or s.flat_span(p, 2.0) > 1.3 or g.karst.in_rock(p, 3.0) or g.freshwater_distance(p) < 3.0 or s.indoor_at(p) > 0.0:
		return false
	for place in [s.station, s.cabin, s.camp, s.lighthouse, s.hut, s.sites.village, s.sites.tower, s.sites.sinkhole]:
		if place.distance_to(p) < 13.0:
			return false
	return s.ropes.all(func(r: Array) -> bool: return r[0].distance_to(p) > 7.0 and r[1].distance_to(p) > 7.0)

# How good a ride from a to b would be, or -INF if something is in the way.
func worth(a: Vector3, b: Vector3) -> float:
	var was := [top, foot, span, sag]
	lay(a, b)
	var deepest := 0.0
	var wet := 0.0
	for at in range(4, int(span)-3, 4):
		var p := point(at)
		var under: float = p.y-g.ground_surface_height(p)
		var near_an_end: bool = at < 10 or at > span-10
		if under < (2.0 if near_an_end else 3.8) or g.karst.in_rock(p, 2.5):
			deepest = -INF
			break
		deepest = maxf(deepest, under)
		if g.freshwater_distance(p) < 0.0:
			wet = 8.0
	top = was[0]
	foot = was[1]
	span = was[2]
	sag = was[3]
	return minf(deepest, 30.0)+wet

# The cable `at` metres from its upper end. It hangs a little.
func point(at: float) -> Vector3:
	var t := clampf(at/span, 0.0, 1.0)
	return top.lerp(foot, t)+Vector3.UP*(RING-4.0*sag*t*(1.0-t))

func direction() -> Vector3:
	return Vector3(foot.x-top.x, 0, foot.z-top.z).normalized()

# ---- building -----------------------------------------------------------------------------------

func build() -> void:
	if not exists():
		return
	var down := direction()
	for end in [[top, down], [foot, -down]]:
		var post: Node3D = s.item_node("zip_post", end[0], end[1])
		post.visibility_range_end = 0.0   # you can see where it goes
	g.add_child(cable())
	pulley = s.item_node("zip_trolley", point(0.0), down)
	pulley.hide()
	scream.stream = g.sound.stream("move/pulley", true)
	scream.bus = "Effects"
	scream.unit_size = 9.0
	scream.max_distance = 140.0
	pulley.add_child(scream)
	g.name_place(top, "The Old Cable")
	# The pulley lies in the gorge camp.
	var lost: Node3D = s.item_node("zip_trolley", s.ground(s.camp+Vector3(g.plunge_pool.x-s.camp.x, 0, g.plunge_pool.z-s.camp.z).normalized().cross(Vector3.UP)*2.4)+Vector3.UP*0.06)
	lost.rotation.x = PI*0.5
	s.add_pickup("pulley", lost.position, "Take the cable pulley", "pulley", -1, lost)

func cable() -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := direction().cross(Vector3.UP)
	var sides := 5
	var pieces := 48
	for i in pieces+1:
		var middle := point(span*i/pieces)
		for k in sides:
			var round_it := side*cos(k*TAU/sides)+Vector3.UP*sin(k*TAU/sides)
			tool.set_normal(round_it)
			tool.add_vertex(middle+round_it*0.018)
	for i in pieces:
		for k in sides:
			var a := i*sides+k
			var b := i*sides+(k+1)%sides
			for v in [a, a+sides, b, b, a+sides, b+sides]:
				tool.add_index(v)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("2b2622")
	iron.roughness = 0.7
	iron.metallic_specular = 0.1   # along its length it would mirror the sky
	iron.cull_mode = BaseMaterial3D.CULL_DISABLED
	var line := MeshInstance3D.new()
	line.mesh = tool.commit()
	line.material_override = iron
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return line

# ---- using it -----------------------------------------------------------------------------------

func action() -> String:
	if not exists() or riding or g.player.position.distance_to(top) > 2.6:
		return ""
	if not fitted:
		return "zip_fit" if s.items.has("pulley") else "zip_look"
	return "zip_ride" if way < 1.0 else "zip_wait"

func label(key: String) -> String:
	return {"zip_fit": "Fit the pulley to the cable", "zip_look": "The cable still holds, but its pulley is gone",
		"zip_ride": "Ride the cable down", "zip_wait": "The pulley is on its way back up"}.get(key, "")

func interact(key: String) -> bool:
	match key:
		"zip_fit":
			s.items.erase("pulley")
			g.sound.act("metal", -3.0, 8.0)
			if s.coop():
				g.coop.request("zip_fit")
				g.coop.send_inventory()
			else:
				fit()
		"zip_ride": start()
		"zip_look", "zip_wait": g.show_message(label(key)+".", 2.0)
		_: return false
	return true

func fit() -> void:
	fitted = true
	s.held_by.erase("pulley")
	pulley.show()
	if not g.quiet:
		g.show_message("The pulley is back on the cable. It will take your weight. They will hear it.", 3.5)

func start() -> void:
	riding = true
	way = 0.4
	speed = 2.0
	g.perch = null
	g.crouched = false
	g.prone = false
	g.jump_requested = false
	g.climb_path.clear()

# From island.step_world while you are on it, instead of walking.
func ride(delta: float) -> void:
	var falls := (point(way).y-point(way+1.0).y)*42.0
	var last_bit := span-way < 13.0
	speed = move_toward(speed, 5.0 if last_bit else clampf(falls, 4.0, FASTEST), delta*(9.0 if last_bit else 5.0))
	way += speed*delta
	var player: CharacterBody3D = g.player
	player.velocity = Vector3.ZERO
	player.position = point(way)-Vector3.UP*GRIP-direction()*BEHIND
	g.last_dry_ground = foot
	g.shake = maxf(g.shake, speed*0.006)
	g.sound.noise = maxf(g.sound.noise, HEARD)
	if g.jump_requested or way >= span-0.8:
		g.jump_requested = false
		riding = false
		player.velocity = direction()*speed*0.6

# Every step, on every island: the pulley hangs over whoever rides it, and goes home when nobody does.
func step(delta: float) -> void:
	if not fitted:
		return
	var before := way
	for f in g.survivors:
		if f.riding and not f.local:
			way = clampf((f.position-top).dot(direction())+BEHIND, 0.0, span)
	if way == before and not riding:
		way = move_toward(way, 0.0, delta*RETURNS)
	pulley.position = point(way)
	var fast := absf(way-before)/maxf(delta, 0.001)
	g.sound.set_level(scream, clampf(fast/FASTEST, 0.0, 1.0), 0.0)
	scream.pitch_scale = 0.7+0.5*clampf(fast/FASTEST, 0.0, 1.2)
