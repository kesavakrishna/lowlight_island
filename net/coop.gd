extends Node
# Co-op for island.gd. Added as the child "Coop" only in a co-op run (Net.in_match); solo play never creates it.
#
# Who owns what:
#   * Each game moves its own player (all of island.gd's walking, climbing and hiding code runs as in solo)
#     and sends its survivor record 20 times a second. Everyone builds the same island from the shared seed.
#   * The host owns the world: the clock, every creature (they hunt the nearest survivor, see
#     island.gd nearest_survivor), the battery, the radio, the cave door, the wood caches, who is down,
#     who is aboard, and when the run ends. Clients ask (request) and the host announces (world_event).
#   * Clients draw the host's creatures from a 15 Hz snapshot and keep the clock in step with it.
# A caught survivor goes down instead of ending the run; a teammate helps them up by holding E beside them.
# The run ends when nobody is left on their feet, or the pickup window closes.

const Survivor := preload("res://net/survivor.gd")
const SEND_RATE := 0.05
const SNAP_RATE := 1.0 / 15.0
const REVIVE_TIME := 2.5
const BUILD_WAIT := 90.0          # a game that never finishes building is left behind after this

var g                              # island.gd
var by_peer := {}                  # peer id -> Survivor
var is_host := false
var built := {}                    # host: peers whose island is built
var build_wait := 0.0
var send_clock := 0.0
var snap_clock := 0.0
var last_sent := Vector3.ZERO
var battery_carrier := 0           # peer id carrying the battery, 0 when it lies somewhere
var revive_target = null           # survivor this player is helping up (E held)
var revive_time := 0.0
var snapshots := 0                 # client: snapshots received (smoke test)
var remote_inputs := 0             # host: survivor states received (smoke test)
var hunted_peer := 0
var aware := 0.0
var creature_goal := Vector3.ZERO  # client: where the host last put the crash-site Hollow
var creature_yaw := 0.0
var pop_goal := {}                 # client: creature index -> [position, heading]
var results := ""
var test_down_at := -1.0           # --test-down=T (host): knock the first teammate down at time T
var test_start_time := 0.0        # --start-time=T (host): start the clock at T (e.g. 40 for daylight)
var test_skip_night := false       # --test-skip-night (host): jump to the pickup dawn once the radio is powered

func setup(game) -> void:
	g = game
	name = "Coop"
	is_host = Net.is_host
	var ids: Array = Net.roster.keys()
	ids.sort_custom(func(a, b): return int(Net.roster[a]["slot"]) < int(Net.roster[b]["slot"]))
	var everyone: Array = []
	for id in ids:
		var info: Dictionary = Net.roster[id]
		var s = g.me if int(id) == Net.local_id() else Survivor.new()
		s.peer = int(id)
		s.name = str(info["name"])
		s.slot = int(info["slot"])
		if not s.local and s != g.me:
			s.avatar = make_avatar(s)
		by_peer[s.peer] = s
		everyone.append(s)
	g.survivors = everyone
	Net.peer_left.connect(_on_peer_left)
	Net.left_session.connect(_on_left_session)

# Called once the island is built: stand at the crash beside the others, then tell the host we're here.
func place_crew() -> void:
	var spot: Vector3 = g.side * (2.4 * g.me.slot)
	spot.y = g.ground_surface_height(spot) + 0.1
	g.player.position = spot
	for s in g.survivors:
		if s.avatar != null:
			s.position = g.side * (2.4 * s.slot)
			s.position.y = g.ground_surface_height(s.position)
			s.avatar.position = s.position
	print("[coop] built the island; crew %s" % [by_peer.keys()])
	if is_host:
		_built(1)
	else:
		# The host runs every creature; until its snapshots say otherwise, none are in sight here.
		for c in g.population.list:
			c.body.visible = false
		_rpc_built.rpc_id(1)
	g.show_message("Waiting for the crew to reach the island...", 0.0)

@rpc("any_peer", "reliable")
func _rpc_built() -> void:
	if is_host:
		_built(multiplayer.get_remote_sender_id())

func _built(peer: int) -> void:
	built[peer] = true
	_try_go()

func _try_go() -> void:
	if g.started:
		return
	for s in g.survivors:
		if not s.away and not built.has(s.peer):
			return
	_rpc_go.rpc()

@rpc("authority", "call_local", "reliable")
func _rpc_go() -> void:
	print("[coop] go")
	g.started = true
	g.time = test_start_time
	g.show_message("Stay low until first light. C to crouch.\nClick to take the mouse. Esc gives it back; the island doesn't pause.", 6.0)

func survivor_name(peer: int) -> String:
	return by_peer[peer].name if by_peer.has(peer) else "Someone"

# ------------------------------------------------------------------ avatars (teammates' bodies)

func make_avatar(s) -> Node3D:
	var root := Node3D.new()
	root.name = "Avatar%d" % s.peer
	g.add_child(root)
	var jacket: Color = [Color("b8683f"), Color("4f7fa8"), Color("7f9f4c"), Color("b3913d")][s.slot % 4]
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	# A plain survivor: legs, jacket, arms, head and a pack. Faces -Z like the player.
	part(body, capsule(0.11, 0.86), Vector3(-0.12, 0.43, 0), Color("3c3f3a"))
	part(body, capsule(0.11, 0.86), Vector3(0.12, 0.43, 0), Color("3c3f3a"))
	part(body, capsule(0.24, 0.72), Vector3(0, 1.17, 0), jacket)
	var arm_l := part(body, capsule(0.075, 0.66), Vector3(-0.31, 1.13, 0), jacket.darkened(0.1))
	arm_l.rotation.z = 0.12
	var arm_r := part(body, capsule(0.075, 0.66), Vector3(0.31, 1.13, 0), jacket.darkened(0.1))
	arm_r.rotation.z = -0.12
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.13
	head_mesh.height = 0.27
	part(body, head_mesh, Vector3(0, 1.66, 0), Color("c9a588"))
	var pack_mesh := BoxMesh.new()
	pack_mesh.size = Vector3(0.34, 0.44, 0.18)
	part(body, pack_mesh, Vector3(0, 1.2, 0.24), jacket.darkened(0.5))
	var cell_mesh := BoxMesh.new()
	cell_mesh.size = Vector3(0.42, 0.3, 0.3)
	var cell := part(body, cell_mesh, Vector3(0, 1.0, -0.34), Color("d79543"))
	cell.name = "Battery"
	cell.hide()
	var lamp := SpotLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, 1.55, -0.22)
	lamp.spot_range = 24
	lamp.spot_angle = 30
	lamp.light_energy = 2.4
	lamp.light_color = Color("ffddae")
	lamp.hide()
	body.add_child(lamp)
	var tag := Label3D.new()
	tag.name = "Name"
	tag.text = s.name
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 2.05
	tag.font_size = 28
	tag.pixel_size = 0.004
	tag.outline_size = 6
	tag.modulate = Color(1, 1, 1, 0.8)
	root.add_child(tag)
	return root

func capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	return m

func part(parent: Node3D, m: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = at
	mi.material_override = g.material(color)
	parent.add_child(mi)
	return mi

func update_avatar(s, delta: float) -> void:
	var a: Node3D = s.avatar
	if a == null:
		return
	a.visible = not s.escaped and not s.away
	a.position = a.position.lerp(s.position, minf(delta * 14.0, 1.0))
	if a.position.distance_to(s.position) > 6.0:
		a.position = s.position
	a.rotation.y = lerp_angle(a.rotation.y, s.yaw, minf(delta * 12.0, 1.0))
	var body: Node3D = a.get_node("Body")
	var lying: float = 1.0 if s.down else 0.0
	body.rotation.x = move_toward(body.rotation.x, -PI * 0.5 * lying, delta * 4.0)
	body.position.y = 0.25 * lying
	body.scale.y = move_toward(body.scale.y, 0.62 if (s.crouched and not s.down) else 1.0, delta * 5.0)
	var lamp: SpotLight3D = body.get_node("Lamp")
	lamp.visible = s.light and not s.down
	lamp.rotation.x = s.pitch
	body.get_node("Battery").visible = s.carrying
	(a.get_node("Name") as Label3D).text = s.name + ("  (down)" if s.down else "")

# ------------------------------------------------------------------ per-frame sync

func _physics_process(delta: float) -> void:
	if g == null:
		return
	if is_host and not g.started:
		build_wait += delta
		if build_wait > BUILD_WAIT:
			for s in g.survivors:
				if not built.has(s.peer):
					s.away = true
			_try_go()
	if not g.started:
		if not is_host:
			# Keep telling the host we're ready until the run starts (it may still be building its island).
			build_wait += delta
			if build_wait > 2.0 and multiplayer.get_peers().has(1):
				build_wait = 0.0
				_rpc_built.rpc_id(1)
		return
	send_clock -= delta
	if send_clock <= 0.0:
		send_clock = SEND_RATE
		g.refresh_local()
		g.me.speed = Vector2(g.player.position.x - last_sent.x, g.player.position.z - last_sent.z).length() / SEND_RATE
		last_sent = g.player.position
		_rpc_state.rpc(pack_state())
	if is_host and test_down_at >= 0.0 and g.time > test_down_at:
		test_down_at = -1.0
		for s in g.survivors:
			if not s.local:
				down(s, g.creature, g.creature_anim, "Hollow")
				break
	if is_host and test_skip_night and g.powered and g.time < g.NIGHT:
		g.time = g.NIGHT + 1.0
	if is_host and not g.ended:
		snap_clock -= delta
		if snap_clock <= 0.0:
			snap_clock = SNAP_RATE
			_rpc_snap.rpc(snapshot())
	step_revive(delta)

func _process(delta: float) -> void:
	if g == null:
		return
	for s in g.survivors:
		update_avatar(s, delta)
	if not is_host:
		var k := minf(delta * 10.0, 1.0)
		g.creature.position = g.creature.position.lerp(creature_goal, k)
		g.creature.rotation.y = lerp_angle(g.creature.rotation.y, creature_yaw, k)
		for i in pop_goal:
			var c = g.population.list[i]
			var goal: Array = pop_goal[i]
			c.body.position = c.body.position.lerp(goal[0], k)
			c.body.rotation.y = lerp_angle(c.body.rotation.y, goal[1], k)

const FLAGS := ["crouched", "light", "spores", "wading", "noisy", "climbing", "leafy", "foliage", "carrying", "invisible"]

func pack_state() -> Array:
	var me = g.me
	var bits := 0
	for i in FLAGS.size():
		if me.get(FLAGS[i]):
			bits |= 1 << i
	return [me.position, me.yaw, me.pitch, bits, me.canopy, g.perches.find(me.perch) if me.perch != null else -1, me.climb_end_y, me.speed, me.eye, me.look]

@rpc("any_peer", "unreliable_ordered")
func _rpc_state(data: Array) -> void:
	var s = by_peer.get(multiplayer.get_remote_sender_id())
	if s == null or s.local or data.size() < 10:
		return
	remote_inputs += 1
	s.position = data[0]
	s.yaw = data[1]
	s.pitch = data[2]
	var bits: int = data[3]
	for i in FLAGS.size():
		s.set(FLAGS[i], bits & (1 << i) != 0)
	s.canopy = data[4]
	var index: int = data[5]
	s.perch = g.perches[index] if index >= 0 and index < g.perches.size() else null
	s.climb_end_y = data[6]
	s.speed = data[7]
	s.eye = data[8]
	s.look = data[9]

# Host -> clients: the clock and every creature a survivor could see.
func snapshot() -> Array:
	var pop: Array = []
	for i in g.population.list.size():
		var c = g.population.list[i]
		if c.body.visible:
			pop.append([i, c.body.position, c.body.rotation.y, c.clip])
	var crash: Array = [g.creature.visible, g.creature.position, g.creature.rotation.y, g.creature_anim.current_animation]
	var hunted: int = g.hunted.peer if g.hunted != null else 0
	return [g.time, crash, pop, hunted, g.detection, g.chase]

@rpc("authority", "unreliable_ordered")
func _rpc_snap(data: Array) -> void:
	snapshots += 1
	var host_time: float = data[0]
	if absf(host_time - g.time) > 0.5:
		g.time = host_time
	else:
		g.time = lerpf(g.time, host_time, 0.2)
	var crash: Array = data[1]
	var was_visible: bool = g.creature.visible
	g.creature.visible = crash[0]
	creature_goal = crash[1]
	creature_yaw = crash[2]
	if not was_visible:
		g.creature.position = creature_goal
	var clip: String = crash[3]
	if clip != "" and g.creature_anim.current_animation != clip and g.creature_anim.has_animation(clip):
		g.creature_anim.play(clip, 0.25)
	var seen := {}
	for entry in data[2]:
		var i: int = entry[0]
		if i < 0 or i >= g.population.list.size():
			continue
		seen[i] = true
		var c = g.population.list[i]
		if not c.body.visible:
			c.body.visible = true
			c.body.position = entry[1]
		pop_goal[i] = [entry[1], entry[2]]
		var pclip: String = entry[3]
		if pclip != "" and (c.clip != pclip or not c.anim.is_playing()) and c.anim.has_animation(pclip):
			c.clip = pclip
			c.anim.play(pclip, 0.25)
	for i in pop_goal.keys():
		if not seen.has(i):
			pop_goal.erase(i)
			g.population.list[i].body.visible = false
	hunted_peer = data[3]
	var mine: bool = hunted_peer == g.me.peer
	g.detection = data[4] if mine else 0.0
	g.chase = data[5] if mine else false

# ------------------------------------------------------------------ requests and world events

# A player's action that changes the shared world: the host decides, then announces it to everyone.
func request(kind: String, args: Array = []) -> void:
	if is_host:
		handle_request(1, kind, args)
	else:
		_rpc_request.rpc_id(1, kind, args)

@rpc("any_peer", "reliable")
func _rpc_request(kind: String, args: Array) -> void:
	if is_host:
		handle_request(multiplayer.get_remote_sender_id(), kind, args)

func handle_request(peer: int, kind: String, args: Array) -> void:
	var s = by_peer.get(peer)
	if s == null or g.ended:
		return
	match kind:
		"wood":
			var i: int = args[0]
			if i >= 0 and i < g.supply_caches.size() and g.supply_caches[i].visible:
				world_event("wood", [i, peer])
		"pickup":
			if g.battery.visible and battery_carrier == 0 and not s.down:
				world_event("battery", [false, g.battery.position, peer])
		"drop":
			if battery_carrier == peer:
				world_event("battery", [true, args[0], 0])
		"power":
			if battery_carrier == peer and not g.powered:
				world_event("power", [peer])
		"door":
			world_event("door", args)
		"escape":
			if g.powered and g.time >= g.NIGHT and not s.escaped and not s.down:
				world_event("escaped", [peer])
				check_end()
		"climbed":
			var i: int = args[0]
			if i >= 0 and i < g.perches.size() and g.chase and g.hunted == s and g.creature.position.distance_to(s.position) < 25.0 \
					and not g.blocked(g.creature.position + Vector3.UP * 1.91, s.eye, 5):
				g.pursue_tree(g.perches[i])
		"decoy":
			var landing: Vector3 = args[0]
			g.population.decoy(landing)
			if not g.chase:
				g.target = Vector3(landing.x, 0, landing.z)
				g.investigate = 7.0
		"revive":
			var t = by_peer.get(int(args[0]))
			if t != null and t.down and not s.down and s.position.distance_to(t.position) < 3.5:
				world_event("revive", [t.peer, peer])
		"screen", "platform":
			world_event(kind, args + [peer])

func world_event(kind: String, args: Array) -> void:
	if is_host:
		_rpc_event.rpc(kind, args)

@rpc("authority", "call_local", "reliable")
func _rpc_event(kind: String, args: Array) -> void:
	apply_event(kind, args)

func apply_event(kind: String, args: Array) -> void:
	var local: int = g.me.peer
	if kind in ["battery", "power", "down", "revive", "escaped", "left", "end"]:
		print("[coop] %s %s" % [kind, args])
	match kind:
		"wood":
			g.supply_caches[int(args[0])].hide()
			if int(args[1]) == local:
				g.wood += 4
				g.show_message("Picked up four planks")
		"battery":
			var lying: bool = args[0]
			battery_carrier = int(args[2])
			g.battery.position = args[1]
			g.battery.visible = lying
			g.carrying = battery_carrier == local
			for s in g.survivors:
				s.carrying = s.peer == battery_carrier
			if battery_carrier == local:
				g.show_message("You have the battery. Carry it to the radio mast.")
			elif battery_carrier != 0:
				g.show_message("%s has the battery." % survivor_name(battery_carrier))
		"power":
			g.powered = true
			battery_carrier = 0
			g.carrying = false
			for s in g.survivors:
				s.carrying = false
			g.show_message("%s powered the radio. Rescue confirmed: board at the dock after dawn." % survivor_name(int(args[0])), 6.0)
		"door":
			g.door_built = args[0]
			g.door_broken = args[1]
			g.set_door_closed(bool(args[2]) and g.door_built and not g.door_broken)
		"down":
			var s = by_peer.get(int(args[0]))
			if s == null:
				return
			s.down = true
			if s.local:
				g.carrying = false
				g.crouched = true
				g.climb_path.clear()
				g.light.visible = false
				g.show_message("A %s caught you. You're down.\nStay still. A teammate can help you up." % str(args[1]), 6.0)
			else:
				g.show_message("%s is down! Hold E beside them to help them up." % s.name, 5.0)
		"revive":
			var s = by_peer.get(int(args[0]))
			if s == null:
				return
			s.down = false
			if s.local:
				g.crouched = false
				g.show_message("%s helped you up." % survivor_name(int(args[1])), 4.0)
			elif int(args[1]) == local:
				g.show_message("You helped %s up." % s.name)
		"escaped":
			var s = by_peer.get(int(args[0]))
			if s == null:
				return
			s.escaped = true
			if s.local:
				g.carrying = false
				g.show_message("You're aboard the rescue boat.\nWaiting for the others...", 0.0)
			else:
				g.show_message("%s is aboard the boat." % s.name, 4.0)
		"left":
			var s = by_peer.get(int(args[0]))
			if s != null:
				s.away = true
				g.show_message("%s lost their connection." % s.name, 4.0)
		"screen":
			if int(args[2]) != local:
				g.make_screen(args[0], args[1])
		"platform":
			if int(args[2]) != local:
				g.make_platform(args[0], int(args[1]))
		"end":
			results = str(args[2])
			Net.end_match()
			g.finish(bool(args[0]), str(args[1]))

# ------------------------------------------------------------------ downs, revives, the end

# Host: a creature reached survivor s.
func down(s, body: Node3D, anim: AnimationPlayer, kind: String) -> void:
	if s.down or g.ended:
		return
	anim.speed_scale = 1.0
	anim.play("kill", 0.1)
	if body == g.creature:
		g.chase = false
		g.detection = 0.0
		g.investigate = 0.0
		g.pursuing_perch = null
		g.creature_up = false
		g.hunted = null
	else:
		for c in g.population.list:
			if c.body == body:
				g.population.end_chase(c, "patrol")
	if battery_carrier == s.peer:
		world_event("battery", [true, s.position, 0])
	world_event("down", [s.peer, kind])
	check_end()

func tell(s, message: String, seconds: float) -> void:
	if is_host and not s.local:
		_rpc_tell.rpc_id(s.peer, message, seconds)

@rpc("authority", "reliable")
func _rpc_tell(message: String, seconds: float) -> void:
	g.show_message(message, seconds)

func affect(s, what: String, value: float) -> void:
	if is_host and not s.local:
		_rpc_affect.rpc_id(s.peer, what, value)

@rpc("authority", "reliable")
func _rpc_affect(what: String, value: float) -> void:
	g.affect(g.me, what, value)

func howl(at: Vector3) -> void:
	if is_host:
		_rpc_howl.rpc(at)

@rpc("authority", "unreliable")
func _rpc_howl(at: Vector3) -> void:
	g.creature_howl(at)

# A teammate who is down within reach, for E.
func downed_near():
	for s in g.survivors:
		if s.down and not s.local and s.position.distance_to(g.player.position) < 2.2:
			return s
	return null

func start_revive(s) -> void:
	revive_target = s
	revive_time = 0.0

func step_revive(delta: float) -> void:
	if revive_target == null:
		return
	var holding := Input.is_physical_key_pressed(KEY_E) or DisplayServer.get_name() == "headless"
	if not holding or not revive_target.down or g.me.down or revive_target.position.distance_to(g.player.position) > 2.6:
		revive_target = null
		return
	revive_time += delta
	if revive_time >= REVIVE_TIME:
		request("revive", [revive_target.peer])
		revive_target = null

# Host: end the run once nobody is left on their feet.
func check_end() -> void:
	if g.ended:
		return
	for s in g.survivors:
		if s.active() or (s.invisible and not s.down and not s.escaped and not s.away):
			return
	var aboard := 0
	for s in g.survivors:
		if s.escaped:
			aboard += 1
	if aboard == 0:
		end_run(false, "Nobody made it to the boat.")
	elif aboard == g.survivors.size():
		end_run(true, "The whole crew reached the rescue boat.")
	else:
		end_run(true, "%d of %d reached the rescue boat." % [aboard, g.survivors.size()])

func end_run(won: bool, reason: String) -> void:
	var lines: Array = []
	for s in g.survivors:
		var fate := "aboard the boat" if s.escaped else ("down" if s.down else ("lost connection" if s.away else "left behind"))
		lines.append("%s: %s" % [s.name, fate])
	world_event("end", [won, reason, "\n".join(lines)])

func _on_peer_left(peer: int) -> void:
	if not is_host or not by_peer.has(peer):
		return
	if battery_carrier == peer:
		world_event("battery", [true, by_peer[peer].position, 0])
	world_event("left", [peer])
	if g.started:
		check_end()
	else:
		_try_go()

func _on_left_session(reason: String) -> void:
	if not g.ended:
		g.finish(false, reason if reason != "" else "The session ended.")

func end_text() -> String:
	var tail := "R  rematch on a new island     L  leave the crew" if is_host and Net.in_session else ("Waiting for the host to start a rematch.     L  leave the crew" if Net.in_session else "R  back to the title")
	return (results + "\n" if results != "" else "") + tail
