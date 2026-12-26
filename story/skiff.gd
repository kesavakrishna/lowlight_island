extends RefCounted
# The keeper's skiff (the owner's design, 24 December 2026): a second, lesser way off the island. It lies pulled up on a far
# beach. The keeper took its motor apart so that nobody would take it out at night, and his note in the boat (a page of the
# journal) says where the pieces went: the motor head to the old wreck, the petrol to the plane in the marsh, the oars to the
# fisherman's hut. Fit all three, then start it after dark, when the night tide floats it. The motor takes 45 s to warm up,
# and every creature in range comes for the noise; then it is afloat, and there are 40 s to get aboard before it drifts out.
# Boarding ends the run; in co-op each player boards for themselves, as on the ship. The ship stays the true ending.

const PARTS := ["motor_head", "petrol", "oars"]
const NAMES := {"motor_head": "the motor head", "petrol": "the can of petrol", "oars": "the oars"}
const LEAD_NAMES := {"motor_head": "Motor head", "petrol": "Petrol", "oars": "Oars"}
const WARM_UP := 45.0           # seconds of noise before it floats
const WINDOW := 40.0            # seconds afloat before it drifts out
const HEARD := 320.0            # metres: creatures this far off come for the motor
const CALL_EVERY := 4.0
const NOTE := 10                # its page in expedition.PAGES
const LENGTH := 4.0
const BEAM := 1.4
const DEPTH := 0.55

var s                           # story/expedition.gd
var g                           # island.gd
var at := Vector3.INF           # where it lies on the sand (the keel's middle)
var sea := Vector3.FORWARD      # seaward from it
var afloat_at := Vector3.INF    # where the tide floats it
var spots := {}                 # part -> [where it lies, the place, as the note names it]
var fitted := {}
var clock := -1.0               # from WARM_UP+WINDOW down to 0 once the motor runs; -1 before
var floated := false            # the tide has taken it
var gone := false
var aboard := false             # you went with it
var boat: Node3D
var body: StaticBody3D
var shown := {}                 # part -> its node on the boat
var motor: AudioStreamPlayer3D
var call_clock := 0.0

func setup(story) -> void:
	s = story
	g = story.g

func exists() -> bool:
	return at != Vector3.INF

func afloat() -> bool:
	return clock > 0.0 and clock <= WINDOW and not gone

# A dry strip of sand by the sea, as far from the lighthouse and the crash as the island allows. Its own random numbers,
# so nothing else moves; the trees keep off it.
func plan() -> void:
	var pick := RandomNumberGenerator.new()
	pick.seed = g.world_seed+6113
	var best := -INF
	for attempt in 6000:
		var a := pick.randf()*TAU
		var p: Vector3 = s.ground(Vector3(cos(a), 0, sin(a))*pick.randf_range(150.0, 1050.0))
		var depth: float = g.coast_depth(p)
		if depth < 1.0 or depth > 9.0 or p.y < 0.1 or p.y > 4.0 or g.water.depth_at(p) > 0.0 or g.ground_grade(p) > 0.35:
			continue
		var span: float = s.flat_span(p, 2.0)
		if span > 1.2 or g.karst.in_rock(p, 3.0) or g.swamp_weight(p) > 0.1 or not g.tree_clearance(p, 4.0) or p.distance_to(s.sites.shipwreck) < 60.0:
			continue
		var score: float = minf(p.distance_to(s.lighthouse), Vector2(p.x-g.dock.x, p.z-g.dock.z).length())-span*40.0
		if score > best:
			best = score
			at = p
	if not exists():
		return
	var grad := Vector3(g.coast_depth(at+Vector3.RIGHT)-g.coast_depth(at+Vector3.LEFT), 0,
		g.coast_depth(at+Vector3.BACK)-g.coast_depth(at+Vector3.FORWARD))
	sea = -grad.normalized() if grad.length() > 0.001 else at.normalized()
	afloat_at = at
	for k in 80:   # out until the water would take its keel
		afloat_at += sea*0.5
		if g.water.depth_at(afloat_at) > 0.7:
			break
	s.reserve(at, 6.0)

func build() -> void:
	if not exists():
		return
	boat = Node3D.new()
	g.add_child(boat)
	beach()
	var paint := Color("4d5f5a")
	var plank := Color("6f5235")
	g.mesh(boat, shell(0.0, false), Vector3.ZERO, paint)
	g.mesh(boat, shell(0.035, true), Vector3.ZERO, plank)
	for z in [-0.2, -LENGTH*0.5+0.55]:   # the thwarts
		var sec := section((z+LENGTH*0.5)/LENGTH)
		s.wood(boat, Vector3(0, sec.z-sec.y*0.38, z), Vector3(sec.x*2.0-0.12, 0.05, 0.26), plank)
	body = StaticBody3D.new()
	var hull := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(BEAM*0.85, DEPTH, LENGTH*0.9)
	hull.shape = box
	hull.position = Vector3(0, -DEPTH*0.5+0.05, 0)
	body.add_child(hull)
	boat.add_child(body)
	# What the parts look like once fitted: the motor on the transom, the can by the stern seat, the oars along the thwarts.
	var head := Node3D.new()
	boat.add_child(head)
	motor_node(head, Vector3(0, 0.12, -LENGTH*0.5-0.16))
	shown["motor_head"] = head
	shown["petrol"] = g.props.put("fuel_can", boat, Vector3(0.36, -0.47, -LENGTH*0.5+0.95), Vector3(0, 20.0, 0))
	shown["oars"] = g.props.put("oars", boat, Vector3(0.25, -0.15, -1.0), Vector3(90.0, 0, 0))   # laid along the thwarts
	for part in PARTS:
		shown[part].visible = fitted.has(part)
	motor = g.sound.emitter(g.sound.stream("amb/motor", true), 18.0, 420.0)
	motor.reparent(boat, false)
	motor.volume_db = 3.0
	# The keeper's note, on the middle thwart.
	var note := Node3D.new()
	boat.add_child(note)
	note.position = Vector3(0.1, section(0.45).z-section(0.45).y*0.38+0.03, -0.2)
	g.props.put("page_b", note, Vector3.ZERO, Vector3(0, 25.0, 0))
	s.add_pickup("page_skiff", note.global_position, "Read the note", "", NOTE, note)
	# The parts, where the note says.
	var wreck: Vector3 = s.sites.shipwreck
	var motor_at: Vector3 = s.ground(wreck+Vector3(3.6, 0, 0))
	for k in 12:   # dry ground beside the wreck
		var q: Vector3 = s.ground(wreck+Vector3(cos(k*TAU/12.0+0.4), 0, sin(k*TAU/12.0+0.4))*3.6)
		if g.water.depth_at(q) == 0.0:
			motor_at = q
			break
	var loose := Node3D.new()
	g.add_child(loose)
	loose.position = motor_at
	motor_node(loose, Vector3.UP*0.21)
	spots["motor_head"] = [motor_at, "the old wreck"]
	s.add_pickup("motor_head", motor_at, "Take the outboard's motor head", "motor_head", -1, loose)
	var plane: Vector3 = s.sites.plane
	var can_at: Vector3 = Vector3(plane.x, g.water.surface_at(plane)+0.45, plane.z)-s.sites.plane_face*1.1   # on the cabin roof
	spots["petrol"] = [can_at, "the plane in the marsh"]
	s.add_pickup("petrol", can_at, "Take the can of petrol", "petrol", -1, s.item_node("fuel_can", can_at, s.sites.plane_face))
	var face := Vector3(s.shore.x-s.hut.x, 0, s.shore.z-s.hut.z).normalized()
	var oars_at: Vector3 = s.hut-face.cross(Vector3.UP)*0.95+face*0.3
	spots["oars"] = [oars_at, "the fisherman's hut"]
	var oars: Node3D = g.props.put("oars", g, oars_at)
	oars.basis = Basis(face, Vector3.UP, face.cross(Vector3.UP)).rotated(face, -0.2)   # leaning on the hut's side wall
	s.add_pickup("oars", oars_at, "Take the oars", "oars", -1, oars)
	g.name_place(at, "Beached Skiff")

# On the sand, its bow up the beach, lying along the slope with its keel bedded in, and leaning a little.
func beach() -> void:
	var bow: Vector3 = s.ground(at-sea*1.8)
	var stern: Vector3 = s.ground(at+sea*1.8)
	var z := (bow-stern).normalized()
	var x := Vector3.UP.cross(z).normalized()
	boat.basis = Basis(x, z.cross(x), z).rotated(z, 0.07)
	boat.position = (bow+stern)*0.5+Vector3.UP*(DEPTH-0.1)

# An outboard's motor head: the cowling, the shaft and the tiller.
func motor_node(parent: Node3D, base: Vector3) -> void:
	var paint := Color("2f3a33")
	var steel := Color("3a3833")
	var cowl := SphereMesh.new()   # the rounded cowl, longer than it is wide
	cowl.radius = 0.2
	cowl.height = 0.4
	g.mesh(parent, cowl, base+Vector3(0, 0.19, 0), paint).scale = Vector3(0.85, 1.0, 1.15)
	s.wood(parent, base+Vector3(0, 0.0, 0.0), Vector3(0.26, 0.06, 0.34), steel)   # the band under the cowl
	s.wood(parent, base+Vector3(0, -0.45, 0.02), Vector3(0.08, 0.6, 0.1), steel)
	s.wood(parent, base+Vector3(0, 0.12, 0.42), Vector3(0.05, 0.05, 0.5), steel)

# Half-width, keel depth below the gunwale, and the sheer's rise, at t from the transom (0) to the bow (1).
func section(t: float) -> Vector3:
	var w := BEAM*0.5*(0.86+0.14*minf(t/0.4, 1.0))*(1.0-pow(maxf(t-0.4, 0.0)/0.6, 2.0))
	return Vector3(w, DEPTH*(1.0-0.45*t*t*t), 0.2*t*t)

# One shell of the hull, `inset` metres in from the outside; its faces look out (or, inside, in).
func shell(inset: float, inside: bool) -> ArrayMesh:
	const STATIONS := 10
	const AROUND := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array[PackedVector3Array] = []
	for i in STATIONS+1:
		var t := float(i)/STATIONS
		var sec := section(t)
		var row := PackedVector3Array()
		for j in AROUND+1:
			var a := -PI*0.5+PI*j/AROUND
			row.append(Vector3(maxf(sec.x-inset, 0.0)*sin(a), sec.z-maxf(sec.y-inset, 0.05)*pow(cos(a), 0.6), -LENGTH*0.5+LENGTH*t+inset*(1.0-t)))
		rows.append(row)
	var flip := -1.0 if inside else 1.0
	for i in STATIONS:
		var mid := (section(float(i)/STATIONS).z+section(float(i+1)/STATIONS).z)*0.5-DEPTH*0.3
		for j in AROUND:
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i+1][j]
			var c: Vector3 = rows[i+1][j+1]
			var e: Vector3 = rows[i][j+1]
			var out := Vector3((a.x+c.x)*0.5, (a.y+c.y)*0.5-mid, 0.0)*flip
			tri(st, a, b, c, out)
			tri(st, a, c, e, out)
	var back: PackedVector3Array = rows[0]
	var centre := Vector3(0, back[0].y, back[0].z)
	for j in AROUND:   # the transom
		tri(st, centre, back[j], back[j+1], Vector3.BACK*-flip)
	return st.commit()

# A triangle whose face looks toward `want` (Godot's front faces wind clockwise).
func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, want: Vector3) -> void:
	var n := (c-a).cross(b-a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(want) < 0.0:
		var swap := b
		b = c
		c = swap
		n = -n
	for v in [a, b, c]:
		st.set_normal(n.normalized())
		st.add_vertex(v)

func near() -> bool:
	if not exists() or gone:
		return false
	var p: Vector3 = boat.global_position
	return Vector2(g.player.position.x-p.x, g.player.position.z-p.z).length() < 3.4 and absf(g.player.position.y-p.y) < 2.5

func carried() -> Array:
	return PARTS.filter(func(part: String) -> bool: return s.items.has(part) and not fitted.has(part))

func action() -> String:
	if not near():
		return ""
	if not carried().is_empty():
		return "skiff_fit"
	if fitted.size() == PARTS.size():
		if clock < 0.0:
			return "skiff_start"
		if afloat():
			return "skiff_board"
	return ""

func label(key: String) -> String:
	match key:
		"skiff_fit": return "Fit " + ", ".join(PackedStringArray(carried().map(func(part: String) -> String: return NAMES[part])))
		"skiff_start": return "Start the motor (everything will hear it)" if g.night_active() else "Wait for dark: only the night tide floats it"
		"skiff_board": return "Climb aboard the skiff"
	return ""

func interact(key: String) -> bool:
	match key:
		"skiff_fit":
			if s.coop():
				g.coop.request("skiff_fit", [carried()])
			else:
				fit(carried(), g.me.peer)
		"skiff_start":
			if not g.night_active():
				g.show_message("It's stranded until the night tide comes in. Come back after dark.", 3.0)
			elif s.coop():
				g.coop.request("skiff_start")
			else:
				start()
		"skiff_board":
			if s.coop():
				g.coop.request("skiff_board")
			else:
				aboard = true
				g.finish(true, ending_text())
		_:
			return false
	return true

# Every game fits them at once (co-op: the "skiff_fit" event).
func fit(parts: Array, by: int) -> void:
	for part in parts:
		fitted[part] = true
		s.items.erase(part)
		s.held_by.erase(part)
		if shown.has(part):
			shown[part].show()
	s.update_load()
	g.sound.spot("actions/metal", boat.global_position+Vector3.UP*0.5, -2.0)
	var who: String = "" if by == g.me.peer or not s.coop() else g.coop.survivor_name(by)+" worked on the skiff. "
	var left := PARTS.size()-fitted.size()
	g.show_message(who+("It's ready. Start it after dark, and be ready to leave." if left == 0 else "Fitted. It still needs %d more." % left), 4.0)

# The motor catches (co-op: the "skiff_start" event, on every game).
func start() -> void:
	if clock >= 0.0 or gone:
		return
	clock = WARM_UP+WINDOW
	call_clock = 0.0
	motor.pitch_scale = 0.6
	motor.play()
	g.show_message("The motor coughs, and catches. It is LOUD: everything on the island heard that.\nIt needs to warm up before the tide will take it. Hold on, close by.", 6.0)

func step(delta: float) -> void:
	if clock < 0.0 or gone:
		return
	clock = maxf(clock-delta, 0.0)
	motor.pitch_scale = lerpf(0.6, 1.0, clampf((WARM_UP+WINDOW-clock)/WARM_UP, 0.0, 1.0))*(1.12 if afloat() else 1.0)
	if s.host():
		call_clock -= delta
		if call_clock <= 0.0:
			call_clock = CALL_EVERY
			g.population.alert(boat.global_position, HEARD)
	if afloat() and not floated:
		floated = true
		var float_y: float = g.water.surface_at(afloat_at)+DEPTH-0.3
		var slide: Tween = g.create_tween().set_parallel()
		slide.tween_property(boat, "position", Vector3(afloat_at.x, float_y, afloat_at.z), 4.0).set_trans(Tween.TRANS_SINE)
		slide.tween_property(boat, "quaternion", Basis.looking_at(sea, Vector3.UP).get_rotation_quaternion(), 4.0)   # level on the water
		g.show_message("It's afloat! Get aboard: %d seconds." % int(WINDOW), 5.0)
	if clock <= 0.0 and s.host():
		if s.coop():
			g.coop.world_event("skiff_gone", [])
		else:
			leave()

# It drifts out on the tide, with whoever got aboard (co-op: the "skiff_gone" event).
func leave() -> void:
	if gone:
		return
	gone = true
	clock = 0.0
	body.get_child(0).disabled = true
	var way: Tween = g.create_tween()
	way.tween_property(boat, "position", boat.position+sea*160.0, 24.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	way.parallel().tween_property(motor, "volume_db", -40.0, 24.0)
	way.tween_callback(boat.hide)
	if not aboard and not g.me.escaped:
		g.show_message("The skiff drifts out on the tide without you.", 4.0)

func ending_text() -> String:
	return "The keeper's skiff carried you out past the islets on day %d.\n" % s.day + \
		("Behind you the lighthouse still burns. The ship will find nobody waiting." if s.lit else "Behind you the lighthouse is dark. Nobody will ever come to ask what happened here.")

# For the Tab list, once the note is read.
func leads() -> Array:
	if not exists() or gone or not s.pages.has(NOTE):
		return []
	var out: Array = []
	for part in PARTS:
		if fitted.has(part):
			continue
		var name: String = LEAD_NAMES[part]
		if s.items.has(part):
			out.append([name, "you have it", Vector3.INF])
		elif s.held_by.has(part):
			out.append([name, g.coop.survivor_name(s.held_by[part])+" has it", Vector3.INF])
		else:
			out.append([name, spots[part][1], spots[part][0]])
	out.append(["The skiff", "start it after dark" if fitted.size() == PARTS.size() else "fit what you find", at])
	return out

func goal() -> String:
	if clock <= 0.0 or gone:
		return ""
	return "Get aboard the skiff!" if afloat() else "Hold on: the skiff's motor is warming up"

func warnings() -> Array:
	return ["The motor can be heard across the island"] if clock > 0.0 and not gone else []

func gear_names() -> Array:
	return carried().map(func(part: String) -> String: return NAMES[part])

func world() -> Dictionary:
	return {"skiff_fitted": fitted.keys(), "skiff_gone": gone}

func set_world(d: Dictionary) -> void:
	if not exists():
		return
	for part in d.get("skiff_fitted", []):
		fitted[part] = true
		if shown.has(part):
			shown[part].show()
	if bool(d.get("skiff_gone", false)):
		gone = true
		boat.hide()
		body.get_child(0).disabled = true
