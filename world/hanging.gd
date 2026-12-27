extends Node
# What hangs from a nail or a hook: lanterns, and the lab's broken tube light. They sway a little in a draught, hard in a
# storm, and they start to rock when something is close, before you see what it is. Only for the eye and ear.

const DRAG := 0.55
const WIND := Vector2(0.924, 0.381)   # as in world/nature.gd
const SEEN := 55.0        # metres: further off they hang still
const LIGHT_MOVES := 13.0 # the light swings with its lamp only this close: each move redraws all the shadows it throws

class Hung:
	var item: Node3D
	var rest: Transform3D     # how it hangs when all is still
	var hook := Vector3.ZERO
	var pull := 0.0           # how quickly it swings back (the longer, the slower)
	var airy := 0.0           # 0 indoors, 1 out in the wind
	var lamp                  # its light, one of world/lamps.gd's, or null
	var glow := Vector3.ZERO  # where that light is when all is still
	var lean := Vector2.ZERO  # how far off the plumb line
	var speed := Vector2.ZERO
	var rhythm := 0.0
	var before := 0.0         # its speed along the swing a moment ago
	var quiet := 0.0          # seconds until it may creak again

var g                         # island.gd
var things: Array[Hung] = []
var clock := 0.0
var gusts := FastNoiseLite.new()

func setup(game) -> void:
	g = game
	gusts.frequency = 1.0

# `hook` is where it hangs from, seen from the item itself.
func add(item: Node3D, hook: Vector3, airy: float, lamp = null) -> void:
	var hung := Hung.new()
	hung.item = item
	if item is GeometryInstance3D:   # moving, it would have every lamp nearby redraw all its shadows: 1 ms a frame in the cabin
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hung.rest = item.global_transform
	hung.hook = item.global_transform*hook
	hung.pull = 9.8/maxf(hung.hook.distance_to(item.global_position), 0.2)
	hung.airy = airy
	hung.rhythm = things.size()*17.0
	if lamp != null:
		hung.lamp = lamp
		hung.glow = lamp.light.global_position
		lamp.light.top_level = true
		lamp.light.global_position = hung.glow
	things.append(hung)

func _process(delta: float) -> void:
	clock += delta
	if not g.camera.is_inside_tree():
		return
	var eye: Vector3 = g.camera.global_position
	for hung in things:
		if not is_instance_valid(hung.item) or not hung.item.is_visible_in_tree():
			continue
		var away := eye.distance_to(hung.hook)
		if away < SEEN:
			swing(hung, minf(delta, 0.05))
			hung.item.global_transform = at_rest(hung, hung.rest)
			if hung.lamp != null:
				var glow := at_rest(hung, Transform3D(Basis.IDENTITY, hung.glow)).origin
				if away > LIGHT_MOVES:
					glow = hung.glow
				if hung.lamp.light.global_position.distance_to(glow) > 0.008:
					hung.lamp.light.global_position = glow

# Where something that hangs with it is now.
func at_rest(hung: Hung, still: Transform3D) -> Transform3D:
	var tilt := Quaternion(Vector3.DOWN, Vector3(hung.lean.x, -1.0, hung.lean.y).normalized())
	return Transform3D(Basis(tilt)*still.basis, hung.hook+tilt*(still.origin-hung.hook))

func swing(hung: Hung, delta: float) -> void:
	var gust := 0.5+0.5*gusts.get_noise_1d(clock*0.6+hung.rhythm)
	var near: float = hung.lamp.danger if hung.lamp != null else 0.0
	# The wind leans on it, and something keeps it rocking: a draught, a storm, or steps that you can't hear yet.
	var wind: float = hung.airy*(0.02+0.3*g.weather_dim)*gust*hung.pull
	var rock: float = 0.02+0.25*hung.airy*g.weather_dim+0.4*maxf(g.mood.fury, smoothstep(0.35, 0.9, near))
	var way := Vector2.from_angle(hung.rhythm+0.4*sin(clock*0.21+hung.rhythm))
	var beat := sin(clock*sqrt(hung.pull)+hung.rhythm)*(0.6+0.8*gust)
	hung.speed += (WIND*wind+way*beat*rock-hung.lean*hung.pull-hung.speed*DRAG)*delta
	hung.lean = (hung.lean+hung.speed*delta).limit_length(0.7)
	# It creaks at the end of a wide swing.
	hung.quiet -= delta
	var now := hung.speed.dot(way)
	if now*hung.before < 0.0 and hung.lean.length() > 0.16 and hung.quiet <= 0.0 and g.started and hung.hook.distance_to(g.player.position) < 12.0:
		hung.quiet = 1.9
		g.sound.spot("amb/creak", hung.hook, -17.0)
	hung.before = now
