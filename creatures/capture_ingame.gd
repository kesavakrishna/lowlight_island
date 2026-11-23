extends SceneTree
# Player-height pictures of the creatures in a generated island, at night and at dusk.
# Needs a window:
#   ../../work/godot/Godot_v4.5.1-stable_win64.exe --path . --windowed --resolution 1600x900 --script creatures/capture_ingame.gd

var g
var shots := [["ingame-night.png", 200.0], ["ingame-dusk.png", 132.0]]
var frame := 0

func _initialize() -> void:
	call_deferred("setup")

func setup() -> void:
	g = load("res://island.tscn").instantiate()
	root.add_child(g)
	await physics_frame
	g.started = true
	stage(shots[0][1])

# Stand the player at the battery field looking across the open ground, with one of each creature
# placed in view (the population would normally keep them farther apart).
func stage(clock: float) -> void:
	g.time = clock
	var look: Vector3 = g.axis
	var spot: Vector3 = g.field - look * 4.0
	spot.y = g.ground_surface_height(spot) + 0.05
	g.player.position = spot
	g.player.look_at(spot + look * 10.0)
	g.camera.rotation.x = -0.02
	var right: Vector3 = look.cross(Vector3.UP)
	var placements := {"Hollow": spot + look * 9.0 - right * 3.2, "Veilcap": spot + look * 12.0 + right * 1.0, "Thornback": spot + look * 15.0 + right * 5.5}
	for kind in placements:
		for c in g.population.list:
			if c.kind == kind:
				var p: Vector3 = placements[kind]
				p.y = g.ground_surface_height(p)
				c.body.position = p
				c.body.look_at(Vector3(spot.x, p.y, spot.z))
				c.body.show()
				c.anim.play({"Hollow": "scan", "Veilcap": "idle", "Thornback": "ram_warning"}[kind])
				c.tier = 0
				break
	g.creature.hide()
	g.notice.hide()  # the game shows "Paused" while the mouse isn't captured
	g.update_light(clock)
	frame = 0

func _process(_delta: float) -> bool:
	if g == null or not g.is_inside_tree():
		return false
	g.population.tier_clock = 99.0  # keep the staged creatures visible
	frame += 1
	if frame < 20:
		return false
	var file: String = shots[0][0]
	print(file, " ", error_string(root.get_texture().get_image().save_png("res://creatures/previews/" + file)))
	shots.pop_front()
	if shots.is_empty():
		return true
	stage(shots[0][1])
	return false
