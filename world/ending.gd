extends CanvasLayer
# The last thing you see.
#   aboard()  You got away: from the stern of the ship or the skiff you watch the island go down into the mist, and what
#             stands on its shore, watching you leave.
#   taken()   You didn't: your flashlight on the ground where it happened, and the feet of whatever stops beside it, until
#             the light goes out. Then the same place by grey daylight, and who stands there now.
# It is only for the eye. It plays when somebody plays, never in the checks; any key skips it, and then the words come.

signal over

const Body := preload("res://player/survivor_body.gd")
const Record := preload("res://net/survivor.gd")
const HALF_AWAY := 0.6       # how far they stand turned from you, in the morning
const CREEP := 1.1           # metres a second, for the feet

var g                        # island.gd
var view := Camera3D.new()
var dark := ColorRect.new()
var bars: Array[ColorRect] = []
var cast: Array[Node] = []   # everything made for the scene
var running := false
var moved := Callable()      # called every frame of a shot, with its age in seconds
var age := 0.0
var fell := 0.0              # the height you fell at

func setup(game) -> void:
	g = game
	layer = 5                  # under the words (overlay is 6)
	g.add_child(self)
	g.add_child(view)
	view.fov = 58.0
	view.far = g.camera.far
	view.near = 0.5            # leaves right in front of the lens would hide everything
	dark.color = Color.BLACK
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dark)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.anchor_top = 0.0 if top else 0.88
		bar.anchor_bottom = 0.12 if top else 1.0
		add_child(bar)
		bars.append(bar)
	hide()

func _process(delta: float) -> void:
	if running and moved.is_valid():
		age += delta
		moved.call(age)

func _input(event: InputEvent) -> void:
	if running and age > 0.5 and (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		get_viewport().set_input_as_handled()
		done()

# Plays the ending. `boat`: "ship" or "skiff" if you got away on it, "" if not.
func play(boat: String) -> void:
	running = true
	show()
	dark.color.a = 0.0
	g.hud.hide()
	if boat == "":
		if g.kill_creature != null:
			await wait(2.6)    # let it finish
		await taken()
	else:
		await aboard(boat)
	done()

func done() -> void:
	if not running:
		return
	running = false
	moved = Callable()
	for thing in cast:
		if is_instance_valid(thing):
			thing.queue_free()
	cast.clear()
	dark.color.a = 1.0
	for bar in bars:
		bar.hide()
	over.emit()

func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

# One picture that lasts `seconds`: `move` is called with its age, every frame.
func shot(seconds: float, move: Callable) -> void:
	if not running:
		return
	age = 0.0
	moved = move
	move.call(0.0)
	view.make_current()
	while running and age < seconds:
		await get_tree().process_frame
	moved = Callable()   # or it would go on showing and hiding things after its shot

func fade(to: float, seconds: float) -> void:
	create_tween().tween_property(dark, "color:a", to, seconds)

func look(from: Vector3, to: Vector3) -> void:
	view.global_position = from
	view.look_at(to)
	view.global_position.y += buried()

# How deep the lower corners of the picture are in the ground. Nothing nearer than view.near is drawn, so on a hillside
# you would see through the ground there.
func buried() -> float:
	var size := view.get_viewport().get_visible_rect().size
	var deep := 0.0
	for x in [0.0, size.x]:
		var corner := view.project_position(Vector2(x, size.y), view.near)
		deep = maxf(deep, g.ground_surface_height(corner)-corner.y)
	return deep

func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p), p.z)

# What you would stand on there: the ground, or the floor of a house.
func footing(p: Vector3) -> Vector3:
	var at := ground(p)
	var down := PhysicsRayQueryParameters3D.create(Vector3(p.x, minf(fell, at.y+2.5)+0.7, p.z), at, 1, [g.player.get_rid()])
	var hit: Dictionary = g.get_world_3d().direct_space_state.intersect_ray(down)
	return hit.position if not hit.is_empty() else at

# The same, or the water that stands on it.
func level(p: Vector3) -> Vector3:
	var at := footing(p)
	if g.water.depth_at(p) > 0.0:
		at.y = maxf(at.y, g.water.surface_at(p))
	return at

# A Hollow that does nothing but stand (or whatever `clip` says).
func hollow(at: Vector3, face: Vector3, clip := "idle") -> Node3D:
	var body: Node3D = preload("res://creatures/Hollow.scn").instantiate()
	g.add_child(body)
	cast.append(body)
	body.global_position = at
	turn(body, face)
	g.wardrobe.dress_from(body, at)
	var moves := AnimationPlayer.new()
	moves.name = "Moves"
	body.add_child(moves)
	moves.add_animation_library("", preload("res://creatures/Hollow_anims.res"))
	moves.play(clip)
	moves.seek(randf()*2.5)
	return body

func turn(body: Node3D, face: Vector3) -> void:
	body.look_at(Vector3(face.x, body.global_position.y, face.z))

# ---- you got away --------------------------------------------------------------------------------------------------

func aboard(boat: String) -> void:
	var s = g.story
	var ship := boat != "skiff"
	var hull: Node3D = s.ship if ship else s.skiff.boat
	var out: Vector3 = s.sea_dir if ship else s.skiff.sea
	var across := out.cross(Vector3.UP)
	var start: Vector3 = (s.jetty_end+out*16.0) if ship else s.skiff.afloat_at+out*3.0
	var calm: float = g.gen.SEA+g.sea_offset
	start.y = maxf(calm, g.water.surface_at(start))+(0.2 if ship else 0.42)
	clear_stage()
	# Those who came to the shore. They stop where the water begins, and watch.
	var landing: Vector3 = s.lighthouse if ship else s.skiff.at
	for k in 9:
		var p := landing+across*(k-4.0)*randf_range(3.2, 4.4)
		for step in 60:   # down to the water's edge
			if g.water.depth_at(p) > 0.12:
				break
			p += out*0.6
		hollow(ground(p), start)
	if ship:
		var giant: Node3D = preload("res://creatures/Lowlight.scn").instantiate()
		g.add_child(giant)
		cast.append(giant)
		giant.scale = Vector3.ONE*3.2
		giant.global_position = ground(landing-out*5.0+across*7.5)
		turn(giant, start)
		var moves := AnimationPlayer.new()
		giant.add_child(moves)
		moves.add_animation_library("", preload("res://creatures/Lowlight_anims.res"))
		moves.play("idle" if moves.has_animation("idle") else moves.get_animation_list()[0])
	# And those who have been in the water all along.
	var heads: Array[Node3D] = []
	if not ship:
		for k in 5:
			heads.append(hollow(start-out*(3.6+1.2*k)+across*(k*1.7-3.2)+Vector3.DOWN*3.0, start, "drowned"))
	var eye := Vector3(1.35, 3.5, 3.2) if ship else Vector3(0.25, 0.95, 1.15)   # on the hull: standing at the stern, or sitting in the bow
	var speed := 2.6 if ship else 1.7
	var ride := [start.y]       # how high she rides: over the highest wave along the hull, or the sea would stand in her
	dark.color.a = 1.0
	fade(0.0, 1.6)
	await shot(13.0, func(t: float) -> void:
		var gone := t*speed*minf(1.0, 0.4+t*0.1)
		var swell := calm
		for k in 3:
			swell = maxf(swell, g.water.surface_at(start+out*(gone+(k-1)*(6.5 if ship else 2.1))))
		ride[0] = lerpf(ride[0], swell+(0.2 if ship else 0.42), 0.15)
		hull.global_position = Vector3(start.x, ride[0], start.z)+out*gone
		hull.global_basis = (Basis.looking_at(out, Vector3.UP) if ship else Basis.looking_at(-out, Vector3.UP))*Basis(Vector3.FORWARD, 0.03*sin(t*0.9))*Basis(Vector3.RIGHT, 0.02*sin(t*1.3))
		var from := hull.global_transform*eye
		look(from, landing+Vector3.UP*(5.0 if ship else 1.4)+across*1.2*sin(t*0.21))
		for k in heads.size():   # one after the other they come up behind you, and come along for a while
			var up := smoothstep(2.4+0.9*k, 4.6+0.9*k, t)
			heads[k].global_position = start-out*(3.6+1.2*k-0.7*gone)+across*(k*1.7-3.2)+Vector3.UP*(0.8*up-3.0+0.04*sin(t*1.2+k))
			turn(heads[k], hull.global_position)
		if t > 10.5 and dark.color.a == 0.0:
			fade(1.0, 2.2))

# ---- you didn't ----------------------------------------------------------------------------------------------------

func taken() -> void:
	var here: Vector3 = g.player.global_position
	fell = here.y
	var drowned: bool = g.water.depth_at(here) > 1.1
	var way := open_way(here)
	var side := way.cross(Vector3.UP)
	clear_stage()
	var torch := flashlight()
	torch.global_position = level(here)+Vector3.UP*0.05
	torch.look_at(torch.global_position+way+Vector3.UP*0.06)
	var beam: SpotLight3D = torch.get_node("Beam")
	if drowned:
		var top: float = g.water.surface_at(here)
		await shot(5.0, func(t: float) -> void:   # it sinks, turning, away from you
			torch.global_position = Vector3(here.x, maxf(top-0.6-0.55*t, g.ground_surface_height(here)+0.1), here.z)+way*(1.4+0.2*t)
			torch.rotation = Vector3(-0.9+0.5*sin(t*0.8), t*0.7, 0)
			look(Vector3(here.x, top-0.7-0.2*t, here.z)-way*0.5, torch.global_position)
			beam.light_energy = g.TORCH_LIGHT*(1.0-smoothstep(3.6, 4.6, t))*(0.4 if fmod(t*7.3, 1.0) > 0.8 and t > 2.0 else 1.0))
	else:
		# Feet come out of the dark, along the beam, and stop beside it. In a room too small for that, everything goes black
		# for a moment, and there they are.
		var run := clampf(reach(here, way), 1.5, 5.4)
		var blink := run < 3.0
		if blink:
			run = 0.75
		var legs := hollow(footing(here+way*run+side*0.35), here, "walk")
		var moves: AnimationPlayer = legs.get_node("Moves")
		await shot(6.4, func(t: float) -> void:
			var left := maxf(run-t*CREEP, 0.75)
			legs.global_position = footing(here+way*left+side*0.35)
			legs.visible = not blink or t > 2.7
			dark.color.a = 1.0 if blink and t > 2.6 and t < 2.95 else 0.0
			if left <= 0.75 and moves.current_animation == "walk":
				moves.play("idle", 0.4)
			look(level(here-way*1.5-side*0.65)+Vector3.UP*0.3, level(here)+way*3.0+Vector3.UP*(0.45+0.02*sin(t)))
			beam.light_energy = g.TORCH_LIGHT*(0.0 if t > 5.7 else (0.25 if t > 4.4 and fmod(t*5.1, 1.0) > 0.55 else 1.0)))
	if not running:
		return
	dark.color.a = 1.0
	g.sound.play("move/click", -10.0)
	torch.hide()
	for thing in cast:
		if thing is Node3D and thing != torch:
			thing.hide()
	await wait(1.6)
	if running:
		await risen(here, way)

# Some morning later. Whoever was taken stands where they fell.
func risen(here: Vector3, way: Vector3) -> void:
	g.time = 47.0
	g.weather_dim = 0.0
	g.mood.fury = 0.0
	g.story.weather.storm.step(0.0, 0.0, 0.0)
	g.fog_extra = maxf(g.fog_extra, 0.02)
	for who in g.survivors:   # the bodies your friends left behind
		if who.avatar != null:
			who.avatar.hide()
	g.update_light()
	if g.water.depth_at(here) > 0.5 or not g.tree_clearance(here, 1.6) or g.story.indoor_at(here) > 0.3:
		here = dry_place(here)
		way = open_way(here)
	var side := way.cross(Vector3.UP)
	var crowd: Array = []
	var left: Array = g.survivors.filter(func(who) -> bool: return not who.escaped and who != g.me)
	if not g.me.escaped:
		left.push_front(g.me)
	for who in left:
		var record := Record.new()
		record.slot = who.slot
		record.position = ground(here+way*(0.5*crowd.size())+side*(1.25*crowd.size()*(1 if crowd.size()%2 == 0 else -1)))
		record.yaw = atan2(-way.x, -way.z)-HALF_AWAY
		var body = Body.new()
		body.g = g
		body.s = record
		g.add_child(body)
		cast.append(body)
		body.global_position = record.position
		body.facing = record.yaw
		body.dress(record.jacket())
		body.outfit(who.slot)
		crowd.append(body)
	fade(0.0, 1.2)
	view.fov = 38.0
	var far := 2.7+0.9*(crowd.size()-1)
	var last := [0.0]
	await shot(5.2, func(t: float) -> void:
		var step: float = t-last[0]
		last[0] = t
		var snap := smoothstep(3.7, 3.86, t)
		var eye := ground(here-way*(far-0.16*t)-side*0.2)
		eye.y = maxf(eye.y+0.6, ground(here).y+1.5)
		look(eye, ground(here)+Vector3.UP*1.42)
		for body in crowd:
			body.move(step, Vector3.ZERO)
			var head: int = body.skeleton.find_bone("head")
			var over: Basis = body.skeleton.get_bone_global_pose(body.skeleton.get_bone_parent(head)).basis.orthonormalized()
			# Head down and to one side; and then, much too far round, it looks at you.
			var to: Vector3 = (eye-body.global_position)*Vector3(1, 0, 1)
			var round := Basis(Vector3.UP, (-body.global_basis.z).signed_angle_to(to, Vector3.UP)*snap)
			var bent := Basis(Vector3.RIGHT, lerpf(-0.45, 0.42, snap))*Basis(Vector3.FORWARD, 0.3)
			body.skeleton.set_bone_pose_rotation(head, (over.inverse()*round*bent*body.skeleton.get_bone_global_rest(head).basis).get_rotation_quaternion())
		if t > 4.35:
			dark.color.a = 1.0)
	if running:
		g.sound.play("scares/lost", -4.0)

# ---- what the scenes need ------------------------------------------------------------------------------------------

# You are not in the picture, and nothing that was near you: whoever stands here now is part of the scene.
func clear_stage() -> void:
	g.arms.hide()
	g.own_body.hide()
	g.light.visible = false
	g.spill.visible = false
	for body in [g.creature, g.phantom, g.glimpsed]:
		if body != null:
			body.hide()
	var threats = g.story.threats
	var others: Array = g.population.list+threats.stalkers+threats.gliders+g.story.sleepers
	if not threats.lowlight.is_empty():
		others.append(threats.lowlight)
	if g.coop != null:
		others.append_array(g.coop.glider_puppets)
	for c in others:
		c.body.hide()

# How far you can walk that way, up to 9 m.
func reach(here: Vector3, way: Vector3) -> float:
	var far := 0.0
	while far < 9.0 and not g.blocked(ground(here)+Vector3.UP*0.5, ground(here+way*(far+0.5))+Vector3.UP*0.5) and g.tree_clearance(here+way*far, 0.5) \
			and absf(g.ground_surface_height(here+way*far)-g.ground_surface_height(here)) < 1.0:
		far += 0.5
	return far

# The way that is open the furthest, with room behind you for the camera.
func open_way(here: Vector3) -> Vector3:
	var best := Vector3.FORWARD
	var most := -1.0
	for k in 16:
		var way := Vector3.FORWARD.rotated(Vector3.UP, k*TAU/16.0)
		var room := reach(here, way)+3.0*minf(reach(here, -way), 3.0)
		if room > most:
			most = room
			best = way
	return best

func dry_place(near: Vector3) -> Vector3:
	for k in 400:
		var p := near+Vector3.RIGHT.rotated(Vector3.UP, k*2.4)*(2.0+k*0.25)
		if g.water.depth_at(p) <= 0.0 and g.tree_clearance(p, 2.5) and not g.karst.in_rock(p, 2.0) and g.ground_grade(p) < 0.3 and g.story.indoor_at(p) < 0.1:
			return p
	return near

# Yours, as it lies there: a stub of a black tube with a lit glass.
func flashlight() -> Node3D:
	var torch := Node3D.new()
	g.add_child(torch)
	cast.append(torch)
	for part in [[0.021, 0.021, 0.15, 0.03], [0.034, 0.024, 0.05, -0.065]]:
		var tube := CylinderMesh.new()
		tube.top_radius = part[0]
		tube.bottom_radius = part[1]
		tube.height = part[2]
		var piece: MeshInstance3D = g.mesh(torch, tube, Vector3(0, 0, part[3]), Color("1b1c1b"))
		piece.rotation.x = -PI*0.5
	var beam := SpotLight3D.new()
	beam.name = "Beam"
	torch.add_child(beam)
	beam.position.z = -0.1
	beam.light_color = g.light.light_color
	beam.light_energy = g.TORCH_LIGHT
	beam.spot_attenuation = g.TORCH_FALL
	beam.spot_range = 16.0
	beam.spot_angle = 27.0
	beam.shadow_enabled = true
	beam.light_volumetric_fog_energy = 1.0
	return torch
