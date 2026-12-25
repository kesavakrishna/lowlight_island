extends RefCounted
# The old cable across the gorge by the waterfall (the owner's design, 24 December 2026). Someone strung it from a high
# bank down across the water; its pulley's line has rotted through. Tie the gorge camp's rope to the pulley (the rope
# stays yours: it still climbs) and it carries you down, fast and one way. The pulley squeals the whole ride, and every
# creature within 60 m hears it (world/sound.gd noise).

const RIDE_SPEED := 12.0        # metres a second along the cable
const SQUEAL_CARRIES := 60.0    # metres: how far creatures hear the pulley
const HANG := 2.05              # metres from the cable down to your feet
const HIGH_POST := 4.6          # the cable's height on its posts
const LOW_POST := 2.9
const CABLE_POINTS := 40        # the ride's path after the climb up the post: 39 along the cable, then the ground

var s                           # story/expedition.gd
var g                           # island.gd
var top := Vector3.INF          # the high anchor's foot
var bottom := Vector3.INF       # the low anchor's foot, across the water
var fixed := false
var riding := false
var squeal_clock := 0.0
var pulley: Node3D
var handle: Node3D

func setup(story) -> void:
	s = story
	g = story.g

func exists() -> bool:
	return top != Vector3.INF

# A high, dry bank near the plunge pool, and lower dry ground 35-85 m away across the water, with the cable well clear of
# the ground and rock all the way. Its own random numbers, so nothing else on the island moves; the trees keep off it.
func plan() -> void:
	if g.plunge_pool == Vector3.INF:
		return
	var pick := RandomNumberGenerator.new()
	pick.seed = g.world_seed+9127
	var pool: Vector3 = g.plunge_pool
	var best := 0.0
	for attempt in 900:
		var a := pick.randf()*TAU
		var h: Vector3 = s.ground(pool+Vector3(cos(a), 0, sin(a))*pick.randf_range(12.0, 45.0))
		if not firm(h) or h.y < pool.y+5.0:
			continue
		var b := pick.randf()*TAU
		var l: Vector3 = s.ground(h+Vector3(cos(b), 0, sin(b))*pick.randf_range(35.0, 85.0))
		var run := Vector2(l.x-h.x, l.z-h.z).length()
		var drop := (h.y+HIGH_POST)-(l.y+LOW_POST)
		if not firm(l) or drop < 0.08*run or drop > 0.35*run:
			continue
		var over_water := false
		var clear := true
		for k in range(1, 20):
			var p := cable_at(h, l, k/20.0)
			if p.y-g.ground_surface_height(p) < 3.0 or g.karst.in_rock(p, 1.5):
				clear = false
				break
			over_water = over_water or g.water.depth_at(p) > 0.3
		if not clear or not over_water:
			continue
		var score := run*minf(drop/run, 0.2)
		if score > best:
			best = score
			top = h
			bottom = l
	if not exists():
		return
	s.reserve(top, 3.0)
	s.reserve(bottom, 3.0)
	var span := Vector2(bottom.x-top.x, bottom.z-top.z).length()
	for k in range(1, int(span/6.0)):
		s.reserve(top.lerp(bottom, k*6.0/span), 3.5)   # no trees grow into the cable

func firm(p: Vector3) -> bool:
	return g.water.depth_at(p) == 0.0 and g.coast_depth(p) > 8.0 and g.ground_grade(p) < 0.4 and not g.karst.in_rock(p, 2.0) \
		and g.gen.fresh_distance_at(p) > 3.0 and g.tree_clearance(p, 3.0)   # clear of the camp, the rope climbs and other sites

# A point on the cable, t from the high post (0) to the low one (1), sagging a little in the middle.
func cable_at(h: Vector3, l: Vector3, t: float) -> Vector3:
	var a := h+Vector3.UP*HIGH_POST
	var b := l+Vector3.UP*LOW_POST
	return a.lerp(b, t)+Vector3.DOWN*1.2*4.0*t*(1.0-t)

func build() -> void:
	if not exists():
		return
	var wood := Color("4a3a2a")
	var along := (bottom-top)*Vector3(1, 0, 1)
	along = along.normalized()
	for end in [[top, HIGH_POST, -along], [bottom, LOW_POST, along]]:
		var foot: Vector3 = end[0]
		var tall: float = end[1]+0.4
		g.timber(g, foot+Vector3.UP*(tall*0.5-0.3), Vector3(0.26, tall+0.6, 0.26), wood)
		var back: Vector3 = s.ground(foot+end[2]*1.1)   # a brace behind the post takes the cable's pull
		beam(g.timber(g, Vector3.ZERO, Vector3(0.14, back.distance_to(foot+Vector3.UP*(tall-0.4)), 0.14), wood), back, foot+Vector3.UP*(tall-0.4))
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("77736a")   # weathered, pale enough to see against the fog
	steel.metallic = 0.5
	steel.roughness = 0.55
	const PIECES := 16
	for k in PIECES:
		var a := cable_at(top, bottom, float(k)/PIECES)
		var b := cable_at(top, bottom, float(k+1)/PIECES)
		var wire := CylinderMesh.new()
		wire.top_radius = 0.03
		wire.bottom_radius = 0.03
		wire.height = a.distance_to(b)
		wire.radial_segments = 6
		wire.rings = 1
		wire.material = steel
		var piece := MeshInstance3D.new()
		piece.mesh = wire
		g.add_child(piece)
		beam(piece, a, b)
	# The pulley: on the cable by the high post, its rotten line trailing on the ground until someone ties a rope to it.
	pulley = Node3D.new()
	g.add_child(pulley)
	pulley.position = cable_at(top, bottom, 0.03)
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.075
	wheel.bottom_radius = 0.075
	wheel.height = 0.05
	wheel.material = steel
	var w := MeshInstance3D.new()
	w.mesh = wheel
	w.rotation.z = PI*0.5   # its axle across the cable
	pulley.add_child(w)
	pulley.basis = Basis.looking_at(along, Vector3.UP)
	handle = Node3D.new()
	pulley.add_child(handle)
	g.props.put("rope", handle, Vector3.DOWN*0.3).scale.y = 0.3
	g.timber(handle, Vector3.DOWN*0.32, Vector3(0.5, 0.05, 0.05), wood)   # the bar you hang from, just over your head
	handle.visible = fixed
	g.name_place(top, "Old Cable")

# Lays a mesh whose length runs along its Y axis from a to b.
func beam(piece: Node3D, a: Vector3, b: Vector3) -> void:
	var y := (b-a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	piece.global_transform = Transform3D(Basis(x, y, x.cross(y)), (a+b)*0.5)

func near_top() -> bool:
	return exists() and Vector2(g.player.position.x-top.x, g.player.position.z-top.z).length() < 2.4 \
		and absf(g.player.position.y-top.y) < 2.0

func action() -> String:
	if not near_top() or riding:
		return ""
	return "zip_ride" if fixed else "zip_fix"

func label(key: String) -> String:
	match key:
		"zip_fix": return "Tie the rope to the old pulley" if s.items.has("grapple") else "The pulley's line has rotted through (needs a rope)"
		"zip_ride": return "Ride the cable down"
	return ""

func interact(key: String) -> bool:
	match key:
		"zip_fix":
			if not s.items.has("grapple"):
				g.show_message("The pulley's own line has rotted through. A good rope would do.", 2.5)
			elif s.coop():
				g.coop.request("zipline")
			else:
				mend(g.me.peer)
			return true
		"zip_ride":
			ride()
			return true
	return false

# Every game ties it at once (co-op: the "zipline" event).
func mend(by: int) -> void:
	fixed = true
	handle.visible = true
	if by == g.me.peer:
		g.sound.act("pry", -6.0, 4.0)
		g.show_message("You knot the camp's rope through the pulley. It will take you down, one way.", 3.0)
		g.hint("zipline", "The cable is fast, but the pulley screams the whole way down. Everything near it will come to look.", true)

# Up the post hand over hand to the bar, at the usual climbing speed, then down the cable.
func ride() -> void:
	var path := PackedVector3Array()
	var on := cable_at(top, bottom, 2/40.0)+Vector3.DOWN*HANG
	path.append(Vector3(g.player.position.x, on.y, g.player.position.z))
	for k in range(2, 41):
		path.append(cable_at(top, bottom, k/40.0)+Vector3.DOWN*HANG)
	var foot: Vector3 = s.ground(bottom+(bottom-top).normalized()*-1.5)
	path.append(foot+Vector3.UP*0.1)
	g.climb_path = path
	g.climb_speed = g.CLIMB_SPEED
	g.perch = null
	riding = true
	squeal_clock = 0.0
	handle.visible = false   # right over your own head, it would fill the view: your hands show you're holding on

func step(delta: float) -> void:
	if not riding:
		return
	if g.climb_path.is_empty():
		riding = false
		g.climb_speed = g.CLIMB_SPEED
		handle.visible = fixed
		return
	if g.climb_path.size() > CABLE_POINTS:
		return   # still climbing up to it
	g.climb_speed = RIDE_SPEED
	squeal_clock -= delta
	if squeal_clock <= 0.0:
		squeal_clock = 0.4
		g.sound.play("actions/door_open", -2.0, 2.3)   # a rusty wheel at speed
		g.sound.noise = maxf(g.sound.noise, SQUEAL_CARRIES)
	pulley.global_position = g.player.position+Vector3.UP*HANG

func world() -> Dictionary:
	return {"zip_fixed": fixed}

func set_world(d: Dictionary) -> void:
	if bool(d.get("zip_fixed", false)) and exists():
		fixed = true
		handle.visible = true
