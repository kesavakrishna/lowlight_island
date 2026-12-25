extends RefCounted
# The keeper's lantern, the smoke pots, the scent herbs and the machete (the owner's designs, 24 December 2026).
# Where they lie: the lantern by the keeper's cabin door, two smoke pots at the gorge camp (story/expedition.gd), the
# machete at the abandoned village (story/sites.gd), herbs on lake and marsh shores (plant_herbs here). What they do:
#   lantern  L stands it on the ground, lit, or picks it up. It lights its patch hands-free and falters like every lamp
#            when something comes near (world/lamps.gd). Creatures see it as they see a flashlight: from 70 m they come
#            to look, and whoever stands in its light is lit (island.gd refresh_local).
#   smoke    5 throws one: 20 s of cloud that nothing sees through, or into or out of (world/smoke.gd,
#            island.gd sight_blocked). Sound passes.
#   herbs    R rubs a bunch on: until dawn, creatures take 40% longer to notice you (net/survivor.gd scent()).
#   machete  E at a fallen trunk chops two planks from it, once per trunk: for the lighthouse door, screens and platforms.

const LANTERN_SEEN := 70.0          # metres: as far as a creature sees a flashlight
const LANTERN_LIGHTS := 4.0         # metres: whoever stands this close to it is lit
const LANTERN_LURES_EVERY := 6.0    # seconds between looks round for creatures that can see it
const CHOP_TIME := 2.4              # seconds of chopping
const CHOP_PLANKS := 2
const HERBS := 6                    # bunches growing on the island

var s                               # story/expedition.gd
var g                               # island.gd
var lantern := false                # you carry it (unlit)
var lantern_at = null               # Vector3 where it stands lit, or null
var lantern_node: MeshInstance3D
var lantern_lamp                    # its world/lamps.gd Lamp
var smoke_pots := 0
var herbs := 0
var scented := false                # rubbed with herbs, until dawn
var machete := false
var chopped := {}                   # index in g.fallen_trunks -> true
var chopping := -1                  # the trunk being chopped, or -1
var chop_progress := 0.0
var lure_clock := 0.0

func setup(story) -> void:
	s = story
	g = story.g

# ---- placing them -------------------------------------------------------------------------------

# Bunches of herbs where a lake or marsh meets dry ground, far apart. Their own random numbers, so nothing else moves.
func plant_herbs() -> void:
	var pick := RandomNumberGenerator.new()
	pick.seed = g.world_seed+4471
	var found: Array[Vector3] = []
	for attempt in 6000:
		if found.size() >= HERBS:
			break
		var p := Vector3(pick.randf_range(-700.0, 700.0), 0.0, pick.randf_range(-700.0, 700.0))
		var near: float = g.gen.fresh_distance_at(p)
		if near < 1.5 or near > 4.0 or g.swamp_weight(p) < 0.3:   # a lake or marsh shore, not a river bank
			continue
		if g.water.depth_at(p) > 0.0 or g.coast_depth(p) < 8.0 or g.ground_grade(p) > 0.5 or g.karst.in_rock(p, 1.0):
			continue
		if found.any(func(q: Vector3) -> bool: return q.distance_to(p) < 60.0):
			continue
		p = s.ground(p)
		found.append(p)
		var bunch: MeshInstance3D = g.place_flora("Lime Strapleaf", Transform3D(Basis(Vector3.UP, pick.randf()*TAU).scaled(Vector3.ONE*0.45), p), 60.0)
		s.add_pickup("herbs_%d" % found.size(), p+Vector3.UP*0.15, "Pick the bitter herbs", "herbs", -1, bunch)

# The machete at the village: a rusty blade on a dark grip, lying on the ground.
func machete_node(at: Vector3, facing: Vector3) -> Node3D:
	var held := Node3D.new()
	g.add_child(held)
	held.position = at+Vector3.UP*0.02
	held.rotation.y = s.yaw_of(facing)
	var blade := BoxMesh.new()
	blade.size = Vector3(0.055, 0.005, 0.46)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("6d6256")
	steel.metallic = 0.7
	steel.roughness = 0.62
	blade.material = steel
	var b := MeshInstance3D.new()
	b.mesh = blade
	b.position = Vector3(0.0, 0.0, -0.23)
	held.add_child(b)
	var grip := CylinderMesh.new()
	grip.top_radius = 0.016
	grip.bottom_radius = 0.018
	grip.height = 0.14
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("2e241b")
	wood.roughness = 0.9
	grip.material = wood
	var h := MeshInstance3D.new()
	h.mesh = grip
	h.rotation.x = PI*0.5
	h.position = Vector3(0.0, 0.012, 0.07)
	held.add_child(h)
	return held

# Two tins with fuses, as the camp left them.
func smoke_pots_node(at: Vector3) -> Node3D:
	var pair := Node3D.new()
	g.add_child(pair)
	pair.position = at
	for i in 2:
		var can := CylinderMesh.new()
		can.top_radius = 0.055
		can.bottom_radius = 0.06
		can.height = 0.13
		var tin := StandardMaterial3D.new()
		tin.albedo_color = Color("4a4d45")
		tin.metallic = 0.6
		tin.roughness = 0.55
		can.material = tin
		var m := MeshInstance3D.new()
		m.mesh = can
		m.position = Vector3(i*0.14-0.07, 0.065, 0.0)
		pair.add_child(m)
	return pair

# ---- using them -----------------------------------------------------------------------------------

func toggle_lantern() -> void:
	if g.me.down or g.me.escaped or not g.climb_path.is_empty() or g.water.swimming:
		return
	if lantern_at != null and g.player.position.distance_to(lantern_at) < 2.2:
		if s.coop():
			g.coop.request("lantern", [false, Vector3.ZERO])
			return
		lift_lantern(g.me.peer)
		return
	if not lantern:
		g.show_message("Your lantern stands where you left it." if lantern_at != null else "You have no lantern.", 2.0)
		return
	var ahead: Vector3 = -g.player.global_basis.z
	ahead.y = 0.0
	var at: Vector3 = g.player.position+ahead.normalized()*0.6
	var floor_below: Dictionary = g.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(at+Vector3.UP*0.8, at+Vector3.DOWN*2.5, 1))
	at.y = floor_below.position.y if not floor_below.is_empty() else g.player.position.y
	if s.coop():
		g.coop.request("lantern", [true, at])
		return
	stand_lantern(at, g.me.peer)

# Every game draws it where it stands (co-op: the "lantern" event).
func stand_lantern(at: Vector3, by: int) -> void:
	if lantern_at != null:
		return
	if by == g.me.peer:
		lantern = false
		g.sound.act("metal", -10.0, 3.0)
		g.hint("lantern", "The lantern lights this spot hands-free, but anything out there sees it like a flashlight. L near it to pick it up.", true)
	lantern_at = at
	lantern_node = g.props.put("lantern", g, at, Vector3(0, fposmod(at.x*37.0, 360.0), 0))
	s.dressing.burn(lantern_node, 2.4, 9.0)
	lantern_lamp = g.lamps.lamps.back()

func lift_lantern(by: int) -> void:
	if lantern_at == null:
		return
	g.lamps.lamps.erase(lantern_lamp)
	lantern_node.queue_free()   # its light, flame and moths with it
	lantern_node = null
	lantern_lamp = null
	lantern_at = null
	if by == g.me.peer:
		lantern = true
		g.sound.act("metal", -12.0, 2.0)

# Whether someone at `p` stands in the lantern's light (a lamp the dark has put out lights nobody).
func lights(p: Vector3) -> bool:
	return lantern_at != null and lantern_lamp != null and lantern_lamp.life > 0.5 and p.distance_to(lantern_at) < LANTERN_LIGHTS

func throw_smoke() -> void:
	if smoke_pots <= 0:
		g.show_message("No smoke pots.", 1.5)
		return
	if g.me.down or g.me.escaped or not g.climb_path.is_empty():
		return
	smoke_pots -= 1
	g.sound.act("throw", -6.0, 2.0)
	g.hint("smoke", "Nothing sees through the smoke for about 20 seconds, but everything still hears you.", true)
	var path: Array = g.throw_path()
	if s.coop():
		g.coop.request("smoke", path)
		g.coop.send_inventory()
		return
	g.smoke(path[0], path[1])

func rub_herbs() -> void:
	if scented:
		g.show_message("You already reek of the herbs.", 1.5)
	elif herbs <= 0:
		g.show_message("No herbs. Bitter herbs grow where the lakes and marshes meet dry ground.", 2.5)
	else:
		herbs -= 1
		scented = true
		g.sound.act("bandage", -8.0)
		g.show_message("You crush the leaves and rub them on. Things will be slower to notice you until dawn.", 3.5)
		if s.coop():
			g.coop.send_inventory()

func dawn() -> void:
	if scented:
		scented = false
		g.show_message("The herbs' smell has worn off.", 2.5)

# The nearest fallen trunk within reach that still has planks in it, or -1.
func near_trunk() -> int:
	var p: Vector3 = g.player.position
	var best := -1
	var best_d := INF
	for i in g.fallen_trunks.size():
		if chopped.has(i):
			continue
		var trunk: Array = g.fallen_trunks[i]   # [one end, the other end, reach], on the ground
		var a: Vector3 = trunk[0]
		var ab: Vector3 = trunk[1]-a
		var t := clampf((p-a).dot(ab)/ab.length_squared(), 0.0, 1.0)
		var on: Vector3 = a+ab*t
		var d := Vector2(p.x-on.x, p.z-on.z).length()
		if d < trunk[2] and absf(p.y-on.y) < 2.5 and d < best_d:
			best_d = d
			best = i
	return best

func start_chop() -> void:
	chopping = near_trunk()
	chop_progress = 0.0

func step(delta: float) -> void:
	if chopping >= 0:
		update_chop(delta)
	lure_clock += delta
	if lure_clock >= LANTERN_LURES_EVERY:
		lure_clock = 0.0
		if s.host() and lantern_at != null and lantern_lamp.life > 0.5:
			lure_to_lantern()

func update_chop(delta: float) -> void:
	if near_trunk() != chopping or g.me.down:
		chopping = -1
		g.show_message("You stop chopping.", 1.5)
		return
	if fmod(chop_progress, 0.6) < delta:
		g.sound.act("hammer", -4.0, 14.0)  # each blow carries a long way
	chop_progress += delta
	if chop_progress < CHOP_TIME:
		return
	var i := chopping
	chopping = -1
	if s.coop():
		g.coop.request("chop", [i])
		return
	chopped_trunk(i, g.me.peer)

func chopped_trunk(i: int, by: int) -> void:
	chopped[i] = true
	if by == g.me.peer:
		g.wood += CHOP_PLANKS
		g.sound.act("planks", -4.0, 5.0)
		g.show_message("You hack two planks out of the log.", 2.5)

# Host: creatures that can see the lit lantern from where they are come to look, as at a flashlight.
func lure_to_lantern() -> void:
	var glow: Vector3 = lantern_at+Vector3.UP*0.45
	g.population.see_light(glow, LANTERN_SEEN)
	if g.creature.visible and not g.chase and g.creature.position.distance_to(glow) < 33.0 \
			and not g.sight_blocked(g.creature.position+Vector3.UP*1.91, glow):
		g.target = Vector3(glow.x, 0.0, glow.z)
		g.investigate = 7.0

# ---- keeping them ---------------------------------------------------------------------------------

func gear() -> Dictionary:
	return {"lantern": lantern, "smoke_pots": smoke_pots, "herbs": herbs, "scented": scented, "machete": machete}

func set_gear(d: Dictionary) -> void:
	lantern = bool(d.get("lantern", lantern))
	smoke_pots = int(d.get("smoke_pots", smoke_pots))
	herbs = int(d.get("herbs", herbs))
	scented = bool(d.get("scented", scented))
	machete = bool(d.get("machete", machete))

# What the whole crew shares: where the lantern stands, and which trunks are chopped.
func world() -> Dictionary:
	var at = [lantern_at.x, lantern_at.y, lantern_at.z] if lantern_at != null else []
	return {"lantern_at": at, "chopped": chopped.keys()}

func set_world(d: Dictionary) -> void:
	for i in d.get("chopped", []):
		chopped[int(i)] = true
	var at: Array = d.get("lantern_at", [])
	if at.size() == 3:
		stand_lantern(Vector3(at[0], at[1], at[2]), -1)

func gear_names() -> Array:
	var out: Array = []
	if lantern:
		out.append("the keeper's lantern (L)")
	if machete:
		out.append("a machete")
	return out
