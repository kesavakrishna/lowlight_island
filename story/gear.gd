extends RefCounted
# The small things that help (STORY.md): the lantern, smoke pots and bitter herbs. Everyone has their own; in co-op your
# friends see your lantern and your smoke.
#
#   Lantern     It hangs by the keeper's door. L lights it. It shows you everything round you, not just what is ahead, and
#               it steadies the nerve of everyone near it. But it is seen from further off than a flashlight, and from
#               every side. You need a free hand: climbing, swimming or carrying something heavy, it hangs shut at your belt.
#   Smoke pots  5 sets one down. Nothing sees through its smoke (world/smoke.gd).
#   Herbs       6 rubs a bunch on your clothes. For two minutes creatures notice you half as fast, and it takes the
#               Veilcaps' spores off you.

const MASKED_FOR := 120.0       # seconds the herbs last
const SEEN_FURTHER := 1.35      # how much further away a creature sees a lantern than a flashlight
const STEADIES := 9.0           # metres: how near you must be for a lantern to calm you

var g   # island.gd
var s   # story/expedition.gd
var smokepots := 0
var herbs := 0
var lantern_lit := false
var masked := 0.0

func setup(game, story) -> void:
	g = game
	s = story

func pots_place() -> Vector3:
	return s.ground(s.sites.village-g.axis*2.2+g.side*3.4)

# The lantern hangs beside the keeper's door. His herbs dry from the beam, and the fisherman's from his.
func build() -> void:
	var out: Vector3 = s.cabin_dir
	var right := out.cross(Vector3.UP)
	var lamp: MeshInstance3D = s.item_node("lantern", s.cabin_floor+out*1.98-right*1.25+Vector3.UP*1.28, -out)
	g.hanging.add(lamp, Vector3.UP*s.dressing.LANTERN_HOOK, 0.1)
	s.add_pickup("lantern", lamp.position, "Take the keeper's lantern", "lantern", -1, lamp)
	hang_herbs("herbs_cabin", s.cabin_floor+out*0.2-right*0.75+Vector3.UP*2.42, out)
	hang_herbs("herbs_hut", s.hut+Vector3.UP*2.2, g.axis)
	var pots: Node3D = s.item_node("smoke_pots", pots_place(), g.axis)
	s.add_pickup("smokepots_village", pots.position, "Take the smoke pots (3)", "smokepots", -1, pots)

func hang_herbs(id: String, nail: Vector3, facing: Vector3) -> void:
	var bunch: MeshInstance3D = s.item_node("herbs", nail, facing)
	g.props.put("herbs_b", bunch, Vector3(0.24, 0.0, 0.05), Vector3(0, 70, 0))
	s.add_pickup(id, nail+Vector3.DOWN*1.2, "Take the bitter herbs (2 bunches)", "herbs", -1, bunch)

func step(delta: float) -> void:
	masked = maxf(masked-delta, 0.0)
	if lantern_lit and g.water.swimming:
		lantern_lit = false
		g.show_message("The water puts your lantern out.", 2.0)

# ---- the lantern ---------------------------------------------------------------------------------

func use_lantern() -> void:
	if not s.items.has("lantern"):
		g.show_message("You have no lantern.", 1.5)
	elif not lantern_lit and not hand_free():
		g.show_message("You need a free hand for the lantern.", 2.0)
	else:
		lantern_lit = not lantern_lit
		g.sound.act("lantern" if lantern_lit else "lantern_out", -8.0, 2.0)
		g.hint("lantern", "The lantern steadies you and shows what is around you. But it can be seen from far away, on every side.", lantern_lit)

func hand_free() -> bool:
	return g.climb_path.is_empty() and not (g.water.swimming or g.carrying or g.prone or g.me.down or s.zipline.riding)

func lantern_up() -> bool:
	return lantern_lit and hand_free()

# Is someone standing here in the light of a lantern, their own or a friend's?
func by_lantern(at: Vector3) -> bool:
	return g.survivors.any(func(f) -> bool: return f.lantern and f.position.distance_to(at) < STEADIES)

# ---- smoke and herbs -----------------------------------------------------------------------------

func set_smoke_pot() -> void:
	if smokepots <= 0:
		g.show_message("No smoke pots.", 1.5)
		return
	if not hand_free() or not g.player.is_on_floor():
		g.show_message("You can't set it down here.", 1.5)
		return
	smokepots -= 1
	g.sound.act("smoke_pot", -4.0, 4.0)
	g.hint("smoke", "Nothing sees through the smoke. Slip away while it lasts: they will come and look.", true)
	var ahead: Vector3 = g.player.position-g.player.global_basis.z*0.7
	var at := Vector3(ahead.x, g.ground_surface_height(ahead) if g.perch == null else g.player.position.y, ahead.z)
	if s.coop():
		g.coop.request("smoke", [at])
		g.coop.send_inventory()
		return
	g.smoke.add(at)

func use_herbs() -> void:
	if herbs <= 0:
		g.show_message("No bitter herbs.", 1.5)
		return
	herbs -= 1
	masked = MASKED_FOR
	g.spore_time = 0.0
	g.sound.act("herbs", -5.0, 2.0)
	g.show_message("You rub the leaves into your clothes. For a while you smell of the island.", 3.0)
	if s.coop():
		g.coop.send_inventory()
