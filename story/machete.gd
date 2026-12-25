extends RefCounted
# The keeper's machete (the owner's design, 24 December 2026). It lies at the abandoned village (story/sites.gd).
# E at a fallen trunk (island.gd fallen_trunks: the jungle's fallen trunks and the giants' fallen logs) chops two
# planks from it, once per trunk: for the lighthouse door, screens and platforms. Each blow carries a long way.

const CHOP_TIME := 2.4              # seconds of chopping
const CHOP_PLANKS := 2

var s                               # story/expedition.gd
var g                               # island.gd
var chopped := {}                   # index in g.fallen_trunks -> true
var chopping := -1                  # the trunk being chopped, or -1
var chop_progress := 0.0

func setup(story) -> void:
	s = story
	g = story.g

# A rusty blade on a dark grip, lying on the ground.
func blade_node(at: Vector3, facing: Vector3) -> Node3D:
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

func action() -> String:
	return "chop" if s.items.has("machete") and (chopping >= 0 or near_trunk() >= 0) else ""   # taking it put it in your items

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
	if chopping < 0:
		return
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

# Every game marks the trunk (co-op: the "chop" event); planks go to whoever chopped.
func chopped_trunk(i: int, by: int) -> void:
	chopped[i] = true
	if by == g.me.peer:
		g.wood += CHOP_PLANKS
		g.sound.act("planks", -4.0, 5.0)
		g.show_message("You hack two planks out of the log.", 2.5)

# What the whole crew shares: which trunks are chopped.
func world() -> Dictionary:
	return {"chopped": chopped.keys()}

func set_world(d: Dictionary) -> void:
	for i in d.get("chopped", []):
		chopped[int(i)] = true
