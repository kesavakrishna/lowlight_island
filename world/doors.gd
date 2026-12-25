extends Node
# Doors left ajar. They never quite stay still, and now and then one creaks. When you reach for one with a creature behind
# you, it slams in your face and jams for a few seconds. A jammed door stops creatures as well as people. Nobody is ever hit by one:
# the doorway has to be clear.
# In co-op the host slams them (net/coop.gd, "slam"), so that a door is shut for everyone or for no one.

const JAMS := 4.0        # seconds
const RESTS := 25.0      # seconds before the same door does it again
const TEMPTS := 6.0      # metres: how close to it you have to be

class Door:
	var hinge: Node3D
	var shut := 0.0           # the angle at which it is shut,
	var open := 0.0           # ...and how much further it hangs open
	var swing := 1.0          # 0 shut, 1 open
	var middle := Vector3.ZERO
	var block: StaticBody3D   # what you walk into while it is jammed
	var jammed := 0.0         # seconds left
	var rest := 0.0
	var rhythm := 0.0
	var creaked := 0.0        # its angle at the last creak
	var hangs := INF          # the angle it was last moved to

var g                         # island.gd
var doors: Array[Door] = []
var clock := 0.0

# `middle` is the middle of the doorway, on the floor.
func hang(hinge: Node3D, shut: float, open: float, middle: Vector3, wide: float) -> void:
	var door := Door.new()
	door.hinge = hinge
	door.shut = shut
	door.open = open
	door.middle = middle
	door.rhythm = doors.size()*2.1
	door.block = g.box(middle+Vector3.UP*1.05, Vector3(wide, 2.1, 0.12), Color.BLACK)
	door.block.rotation.y = shut
	door.block.collision_layer = 0
	door.block.get_child(0).hide()  # you see the door itself
	doors.append(door)

func _process(delta: float) -> void:
	clock += delta
	for door in doors:
		door.swing = move_toward(door.swing, 0.0 if door.jammed > 0.0 else 1.0, delta*(9.0 if door.jammed > 0.0 else 0.5))
		var sway := deg_to_rad(16.0*sin(clock*0.23+door.rhythm)*sin(clock*0.61+door.rhythm*2.0))
		var angle := (door.open+sway)*smoothstep(0.0, 1.0, door.swing)
		if door.jammed > JAMS-0.5 and door.swing == 0.0:
			angle += 0.03*sin(clock*70.0)*(door.jammed-JAMS+0.5)  # it still shakes from the blow
		# Speed: a swaying door moves in half-degree steps (8 mm at its edge), because every move redraws the shadow of each
		# lamp near it: moving every frame kept the station's mast light redrawing (1 ms a frame).
		if door.swing < 1.0 or absf(angle-door.hangs) > deg_to_rad(0.5):
			door.hangs = angle
			door.hinge.rotation.y = door.shut+angle
		if absf(angle-door.creaked) > deg_to_rad(7.0):
			door.creaked = angle
			if g.started and door.jammed <= 0.0 and door.middle.distance_to(g.player.position) < 14.0:
				g.sound.spot("amb/creak", door.middle+Vector3.UP, -9.0)

func step(delta: float) -> void:
	for i in doors.size():
		var door := doors[i]
		door.rest -= delta
		if door.jammed > 0.0:
			door.jammed -= delta
			if door.jammed <= 0.0:
				door.block.collision_layer = 0
		elif door.rest <= 0.0 and g.coop == null and wants_to_slam(door):
			slam(i)
		elif door.rest <= 0.0 and g.coop != null and g.coop.is_host and wants_to_slam(door):
			g.coop.world_event("slam", [i])

func wants_to_slam(door: Door) -> bool:
	var chased := false
	for someone in g.survivors:
		var away: float = someone.position.distance_to(door.middle)
		if away < 1.5:
			return false
		if away < TEMPTS and someone.active() and g.mood.nearest_hunt(someone.position, 35.0) != Vector3.INF:
			chased = true
	return chased and g.mood.nearest_hunt(door.middle, 1.5) == Vector3.INF

func slam(i: int) -> void:
	var door := doors[i]
	door.jammed = JAMS
	door.rest = RESTS
	door.block.collision_layer = 1
	g.sound.spot("creatures/house/slam", door.middle+Vector3.UP, 0.0)
	if door.middle.distance_to(g.player.position) < 13.0:
		g.shake = maxf(g.shake, 0.15)
		g.show_caption(door.middle, "A door slams")

# The jammed door you are standing at, or null.
func jammed_near(at: Vector3) -> Door:
	for door in doors:
		if door.jammed > 0.0 and door.middle.distance_to(at) < 1.9:
			return door
	return null
