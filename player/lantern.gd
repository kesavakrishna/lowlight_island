extends Node3D
# A lantern in somebody's left hand. It hangs from the fist, swings as they move, and lights everything round them. Yours
# hangs from your own arm (player/arms.gd), a teammate's from theirs (player/teammate.gd).

const SIZE := 0.72        # of the lanterns that stand about on tables
const HANGS := 0.27       # metres from the fist to its foot
const WEIGHT := 34.0      # how quickly it swings back,
const DRAG := 2.6         # ...and how soon it hangs still

var g                     # island.gd
var body: MeshInstance3D
var light: OmniLight3D
var swing := Vector2.ZERO      # how far its foot is off the plumb line, sideways and along
var swinging := Vector2.ZERO
var fist := Vector3.INF        # where the hand was,
var moving := Vector3.ZERO     # ...and how fast it went

func setup(game, mine: bool) -> void:
	g = game
	name = "Lantern"
	top_level = true
	body = g.props.put("lantern", self, Vector3.DOWN*HANGS)
	body.scale = Vector3.ONE*SIZE
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flame: MeshInstance3D = g.props.put("flame", body, Vector3.ZERO)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fire: StandardMaterial3D = g.story.glow_material(Color("ffb45e"), 4.0)
	flame.material_override = fire
	light = g.story.dressing.glow_light(self, 0.15*SIZE-HANGS, Color("ffac5c"), 4.0, 13.0, true)
	light.distance_fade_enabled = not mine
	if mine:   # your own flashlight would burn it white (player/own_body.gd)
		body.layers = g.own_body.SEEN
		flame.layers = g.own_body.SEEN
	g.lamps.add(light, fire, false, false)   # nothing puts it out but you
	hide()

# Both hands are busy: it stands somewhere at your feet, still burning.
func in_hand(held: bool) -> void:
	body.visible = held

func hang(at: Vector3, turned: float, delta: float) -> void:
	if fist == Vector3.INF or fist.distance_to(at) > 3.0 or delta <= 0.0:
		fist = at
		moving = Vector3.ZERO
	var now := (at-fist)/maxf(delta, 0.001)
	var jolt := (now-moving).limit_length(2.5)/HANGS
	moving = moving.lerp(now, minf(delta*20.0, 1.0))
	fist = at
	swinging -= Vector2(jolt.x, jolt.z)*0.35
	swinging -= (swing*WEIGHT+swinging*DRAG)*delta
	swing = (swing+swinging*delta).limit_length(0.8)
	var down := Vector3(swing.x, -1.0, swing.y).normalized()
	global_transform = Transform3D(Basis(Quaternion(Vector3.DOWN, down))*Basis(Vector3.UP, turned), at)
