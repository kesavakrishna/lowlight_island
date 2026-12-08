extends Node
# Multiplayer, stage 1: walk together (MULTIPLAYER-PLAN.md). One player hosts (a listen server: the host
# plays too), up to three friends join by address. Godot's high-level multiplayer over ENet.
#   * The island: the host sends its world seed; every generator draws from it, so each machine builds the
#     same island itself. NET_VERSION must match, so different builds never meet on different islands.
#   * Players: each machine sends its own player 20 times a second (position, facing, look, crouch, swim,
#     flashlight). The others are drawn as the passenger (player/passenger/Passenger.scn) with a simple
#     code-driven walk and their name over their head. No collision between players yet.
#   * Time of day: the host's clock. It keeps running while anyone is paused; the others follow it.
#   * Not shared yet: creatures (off in a session), the story and weather (each machine runs its own),
#     items and building. Saving is off, so a session never touches a solo save.
# The node is the island's child "Session" on every machine (RPCs find it by that path).

signal finished_joining(error: String)

const PORT := 7777
const MAX_FRIENDS := 3
const NET_VERSION := "lowlight-net-1"
const SEND_RATE := 20.0
const CLOCK_RATE := 1.0
const PASSENGER := "res://player/passenger/Passenger.scn"
const CONFIG := "user://multiplayer.cfg"

var g  # island.gd
var active := false
var hosting := false
var my_name := "Survivor"
var names := {}           # peer id -> name (everyone, including yourself)
var remotes := {}         # peer id -> Remote
var world_seed := -1      # from the host
var host_time := -1.0
var waiting := []         # joiners to welcome once the host's island has its seed
var send_clock := 0.0
var clock_clock := 0.0
var joining := false
var reached_host := false
var attempt := 0
var last_gap := 0.0      # how far this clock was from the host's at its last tick (tests)
var passenger: PackedScene

# --- Settings remembered between runs (name and the last address joined) ---

static func load_config() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG)
	return {"name": cfg.get_value("player", "name", ""), "address": cfg.get_value("player", "address", "")}

static func save_config(player_name: String, address: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG)
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "address", address)
	cfg.save(CONFIG)

static func clean_name(text: String) -> String:
	var n := text.strip_edges().replace("\n", " ")
	return n.substr(0, 20) if n != "" else "Survivor"

# --- Starting ---

func setup(game) -> void:
	g = game
	name = "Session"
	process_physics_priority = 10  # after the island's step, so the clock and positions sent are this frame's

# Returns "" or what went wrong.
func host(player_name: String) -> String:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_FRIENDS)
	if err != OK:
		return "Could not open port %d (%s). Is another game already hosting on this computer?" % [PORT, error_string(err)]
	my_name = clean_name(player_name)
	multiplayer.multiplayer_peer = peer
	hosting = true
	start()
	names[1] = my_name
	return ""

# Connects, then waits for the host's welcome (the seed and the clock). Returns "" or what went wrong.
func join(address: String, player_name: String) -> String:
	var host_address := address.strip_edges()
	var port := PORT
	if host_address.count(":") == 1:  # "address:port" (an IPv6 address has several colons)
		port = int(host_address.get_slice(":", 1))
		host_address = host_address.get_slice(":", 0)
	if host_address == "":
		return "Type the host's address first."
	my_name = clean_name(player_name)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_address, port)
	if err != OK:
		return "Could not start connecting (%s)." % error_string(err)
	multiplayer.multiplayer_peer = peer
	joining = true
	reached_host = false
	attempt += 1
	var this_attempt := attempt
	start()
	# 15 s to reach the host, then up to 90 s more for its island to be ready.
	get_tree().create_timer(15.0).timeout.connect(func() -> void:
		if joining and not reached_host and attempt == this_attempt:
			finished_joining.emit("No answer from %s. Check the address, and that the host is in the game." % address.strip_edges()))
	get_tree().create_timer(105.0).timeout.connect(func() -> void:
		if joining and attempt == this_attempt:
			finished_joining.emit("The host did not send its island."))
	var result: String = await finished_joining
	joining = false
	if result != "":
		stop()
	return result

func start() -> void:
	active = true
	if not multiplayer.peer_connected.is_connected(peer_joined):
		multiplayer.peer_connected.connect(peer_joined)
		multiplayer.peer_disconnected.connect(peer_left)
		multiplayer.connected_to_server.connect(connected)
		multiplayer.connection_failed.connect(func() -> void: if joining: finished_joining.emit("Could not reach the host."))
		multiplayer.server_disconnected.connect(host_left)
	passenger = load(PASSENGER)

func stop() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	active = false
	hosting = false
	for id in remotes.keys():
		remotes[id].queue_free()
	remotes.clear()

func _exit_tree() -> void:
	if active:
		stop()  # leaving the island (quit, restart) ends the session cleanly

# --- Joining handshake ---

# Building an island blocks the game for many seconds (a minute on a slow PC), long past ENet's usual
# 30 s timeout. While a joiner builds, both ends wait up to 3 minutes; then back to the usual timeout.
func patience(id: int, long: bool) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return
	if not multiplayer.get_peers().has(id):
		return  # gone already
	var link := enet.get_peer(id)
	if link == null:
		return
	if long:
		link.set_timeout(0, 120000, 180000)
	else:
		link.set_timeout(32, 5000, 30000)

# Back to noticing a lost connection within 30 s, once the packets held up by the build have been
# answered. (Straight away, ENet would count those as long unanswered and drop the friend.)
func settle(id: int) -> void:
	get_tree().create_timer(45.0).timeout.connect(func() -> void:
		if active:
			patience(id, false))

# The island calls this once it is built (a joiner's: back to the usual timeout with the host).
func built() -> void:
	if active and not hosting:
		settle(1)

func connected() -> void:
	reached_host = true
	patience(1, true)
	hello.rpc_id(1, NET_VERSION, my_name)

@rpc("any_peer", "reliable")
func hello(version: String, player_name: String) -> void:
	if not hosting:
		return
	var id := multiplayer.get_remote_sender_id()
	if version != NET_VERSION:
		refused.rpc_id(id, "The host has a different version of the game (%s, yours is %s)." % [NET_VERSION, version])
		return
	names[id] = clean_name(player_name)
	patience(id, true)  # their island takes a while to build
	waiting.append(id)

@rpc("authority", "reliable")
func refused(reason: String) -> void:
	if joining:
		finished_joining.emit(reason)

@rpc("authority", "reliable")
func welcome(seed_value: int, clock: float, roster: Dictionary) -> void:
	world_seed = seed_value
	host_time = clock
	names = roster
	names[multiplayer.get_unique_id()] = my_name
	if joining:
		finished_joining.emit("")

@rpc("authority", "reliable")
func set_roster(roster: Dictionary) -> void:
	var before := names.keys()
	names = roster
	for id in remotes:
		if names.has(id):
			remotes[id].set_player_name(names[id])
	for id in names:
		if not before.has(id) and id != multiplayer.get_unique_id() and g.started:
			g.show_message("%s joined." % names[id], 3.0)

func peer_joined(_id: int) -> void:
	pass  # the hello (or, between friends, their first state) introduces them

func peer_left(id: int) -> void:
	if remotes.has(id):
		remotes[id].queue_free()
		remotes.erase(id)
	if names.has(id):
		g.show_message("%s left." % names[id], 3.0)
		names.erase(id)
		if hosting:
			set_roster.rpc(names)

func host_left() -> void:
	stop()
	g.show_message("The host left. You are on your own now (the island stays).", 6.0)

# --- Every frame ---

func _physics_process(delta: float) -> void:
	if not active or joining:
		return
	# The clock: the island advances it only while you play (not paused, not before the first click). In a
	# session it runs for everyone all the time, and the host's is the one that counts.
	if not g.world_running() and g.world_seed >= 0:
		g.advance_clock(delta)
	if hosting:
		for id in waiting.duplicate():
			if g.world_seed >= 0:
				waiting.erase(id)
				print("multiplayer: welcoming %s (peer %d)" % [names[id], id])
				welcome.rpc_id(id, g.world_seed, g.time, names)
				if g.started:
					g.show_message("%s is joining." % names[id], 3.0)
				set_roster.rpc(names)
		clock_clock -= delta
		if clock_clock <= 0.0:
			clock_clock = 1.0/CLOCK_RATE
			clock.rpc(g.time)
	send_clock -= delta
	if send_clock <= 0.0 and g.started and is_instance_valid(g.player) and g.player.is_inside_tree():
		send_clock = 1.0/SEND_RATE
		var flags := int(g.crouched) | int(g.water.swimming) << 1 | int(g.light.visible) << 2 | int(not g.climb_path.is_empty()) << 3
		state.rpc(g.player.position, g.player.rotation.y, g.camera.rotation.x, flags)

@rpc("authority", "unreliable_ordered")
func clock(t: float) -> void:
	if hosting:
		return
	var gap: float = t-g.time
	last_gap = gap
	if absf(gap) > 3.0:
		g.time = t  # far off (just joined, or the day wrapped on one side first)
	else:
		g.time += gap*0.5

@rpc("any_peer", "unreliable_ordered")
func state(pos: Vector3, yaw: float, pitch: float, flags: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not names.has(id) or passenger == null:  # (strangers, and anyone before the hello)
		return
	if hosting and not remotes.has(id):
		settle(id)  # they are in
	if not remotes.has(id):
		var r := Remote.new()
		r.setup(passenger.instantiate(), names[id])
		add_child(r)
		remotes[id] = r
		if g.started:
			g.show_message("%s is here." % names[id], 3.0)
	remotes[id].receive(pos, yaw, pitch, flags)

func _process(_delta: float) -> void:
	for id in remotes:
		remotes[id].distance_to_you = remotes[id].position.distance_to(g.player.position) if is_instance_valid(g.player) else 0.0

# The HUD line: who is here.
func hud_line() -> String:
	if not active:
		return ""
	var others := []
	for id in names:
		if id != multiplayer.get_unique_id():
			var where := ""
			if remotes.has(id):
				where = " %dm" % roundi(remotes[id].distance_to_you)
			others.append(names[id]+where)
	var line := "\nHOSTING" if hosting else "\nIN %s'S GAME" % str(names.get(1, "THE HOST")).to_upper()
	return line + ("   with " + ", ".join(others) if not others.is_empty() else "   waiting for friends")

# The host's addresses, for telling friends where to join (Tailscale's start with 100.).
static func local_addresses() -> Array:
	var out := []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	out.sort_custom(func(x: String, y: String) -> bool: return x.begins_with("100.") and not y.begins_with("100."))
	return out


# Another player: the passenger figure, eased toward their last sent state, with a code-driven walk.
class Remote extends Node3D:
	var body: Node3D
	var skeleton: Skeleton3D
	var label := Label3D.new()
	var lamp := SpotLight3D.new()
	var player_name := ""
	var target := Vector3.ZERO
	var target_yaw := 0.0
	var pitch := 0.0
	var flags := 0
	var speed := 0.0
	var last_pos := Vector3.ZERO
	var last_time := 0.0
	var history := []     # [time, position] of recent packets
	var fresh := true
	var phase := 0.0
	var crouch := 0.0
	var swim := 0.0
	var distance_to_you := 0.0
	var bones := {}       # name -> [index, rest local rotation, rest global basis]
	var leg := 0.9        # hip to ankle, metres
	var arm_drop := 0.0   # how far the rest pose holds the arms out from the sides (radians)

	func setup(figure: Node3D, who: String) -> void:
		body = figure
		add_child(body)
		skeleton = body.find_child("Skeleton*", true, false) as Skeleton3D
		for b in ["upperleg01.L", "upperleg01.R", "lowerleg01.L", "lowerleg01.R", "upperarm01.L", "upperarm01.R", "lowerarm01.L", "lowerarm01.R", "spine03", "neck01", "head"]:
			var i := skeleton.find_bone(b)
			if i >= 0:
				bones[b] = [i, skeleton.get_bone_rest(i).basis.get_rotation_quaternion(), skeleton.get_bone_global_rest(i).basis.orthonormalized()]
		var hip := skeleton.find_bone("upperleg01.L")
		var ankle := skeleton.find_bone("foot.L")
		if hip >= 0 and ankle >= 0:
			leg = skeleton.get_bone_global_rest(hip).origin.distance_to(skeleton.get_bone_global_rest(ankle).origin)
		var shoulder := skeleton.find_bone("upperarm01.L")
		var elbow := skeleton.find_bone("lowerarm01.L")
		if shoulder >= 0 and elbow >= 0:
			var d := skeleton.get_bone_global_rest(elbow).origin-skeleton.get_bone_global_rest(shoulder).origin
			arm_drop = maxf(atan2(absf(d.x), -d.y)-deg_to_rad(9.0), 0.0)  # down to the sides, just clear of the hips
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true  # friends stay findable behind trees
		label.fixed_size = true
		label.pixel_size = 0.0011
		label.font_size = 26
		label.outline_size = 8
		label.modulate = Color(1.0, 0.95, 0.85)
		label.position.y = 1.98
		add_child(label)
		lamp.spot_range = 24
		lamp.spot_angle = 30
		lamp.light_energy = 2.4
		lamp.light_color = Color("ffddae")
		lamp.position = Vector3(0.18, 1.3, -0.4)  # held at the chest, ahead of the face
		lamp.hide()
		add_child(lamp)
		set_player_name(who)

	func set_player_name(who: String) -> void:
		player_name = who
		label.text = who

	func receive(pos: Vector3, yaw: float, look: float, f: int) -> void:
		var now := Time.get_ticks_msec()/1000.0
		if fresh or pos.distance_to(target) > 8.0:
			position = pos  # first sight, or a jump across the map (respawn, fall rescue)
			rotation.y = yaw
			fresh = false
			history.clear()
		history.append([now, pos])
		while history.size() > 2 and now-history[0][0] > 0.4:
			history.pop_front()  # speed over the last 0.4 s: packets arrive in bunches
		var span: float = now-history[0][0]
		if span > 0.12:
			var from: Vector3 = history[0][1]
			speed = Vector2(pos.x-from.x, pos.z-from.z).length()/span
		last_pos = pos
		last_time = now
		target = pos
		target_yaw = yaw
		pitch = look
		flags = f

	func _process(delta: float) -> void:
		if Time.get_ticks_msec()/1000.0-last_time > 0.4:
			speed = move_toward(speed, 0.0, delta*8.0)  # no news: they stopped (or the packets did)
		position = position.lerp(target, 1.0-exp(-delta*14.0))
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0-exp(-delta*14.0))
		var crouched := flags & 1 != 0
		var swimming := flags & 2 != 0
		var climbing := flags & 8 != 0
		lamp.visible = flags & 4 != 0
		lamp.rotation.x = pitch
		crouch = move_toward(crouch, 1.0 if crouched and not swimming else 0.0, delta*4.0)
		swim = move_toward(swim, 1.0 if swimming else 0.0, delta*3.0)
		var moving := clampf(speed/4.5, 0.0, 1.35)
		phase = fmod(phase+delta*(speed/1.5 if not swimming else 2.2)*TAU*0.5, TAU)
		pose(moving, climbing)
		label.text = player_name if distance_to_you < 20.0 else "%s  %dm" % [player_name, roundi(distance_to_you)]

	# Rotates a bone about a model-space axis through its joint, from its rest pose.
	func turn(b: String, axis: Vector3, angle: float) -> void:
		turn_by(b, Basis(axis, angle))

	func turn_by(b: String, rot: Basis) -> void:
		if not bones.has(b):
			return
		var e: Array = bones[b]
		var g_rest: Basis = e[2]
		var local := Quaternion(g_rest.inverse()*rot*g_rest)
		skeleton.set_bone_pose_rotation(e[0], (e[1]*local).normalized())

	func pose(moving: float, climbing: bool) -> void:
		var s := sin(phase)
		var swing := deg_to_rad(27.0)*moving*(1.0-swim)
		var knee_bend := deg_to_rad(55.0)*crouch
		var kick := deg_to_rad(22.0)*swim*sin(phase*2.0)
		if climbing:
			swing = 0.0
		# Legs: +X turns a hanging leg forward (the model faces -Z).
		for side in [["L", 1.0], ["R", -1.0]]:
			var k: float = side[1]
			turn("upperleg01."+side[0], Vector3.RIGHT, swing*s*k+knee_bend+kick*k)
			var lift := maxf(0.0, -s*k)*deg_to_rad(40.0)*moving*(1.0-swim)  # the back leg's knee bends as it swings through
			turn("lowerleg01."+side[0], Vector3.RIGHT, -lift-knee_bend*2.0-absf(kick)*0.5)
			# Arms: counter-swing; reaching up while climbing, forward strokes while swimming.
			var arm := -swing*s*k*0.8
			if climbing:
				arm = deg_to_rad(150.0)+deg_to_rad(20.0)*sin(Time.get_ticks_msec()*0.004+k)
			arm = lerpf(arm, deg_to_rad(150.0)*0.5*(1.0+sin(phase+k*1.6)), swim)
			# (the left arm hangs on the -X side: turning it about +Z brings it in)
			turn_by("upperarm01."+side[0], Basis(Vector3.RIGHT, arm)*Basis(Vector3.BACK, arm_drop*k*(1.0-swim)))
			turn("lowerarm01."+side[0], Vector3.RIGHT, deg_to_rad(12.0+18.0*moving)*(1.0-swim))
		turn("spine03", Vector3.RIGHT, -deg_to_rad(10.0)*moving-deg_to_rad(18.0)*crouch)
		turn("neck01", Vector3.RIGHT, clampf(pitch*0.5, -0.5, 0.5))  # looking up tips the head back
		# The whole figure: lowered by the knee bend, a bob in step, lying forward to swim.
		var drop := leg*(1.0-cos(knee_bend))
		body.position.y = -drop+absf(s)*0.03*moving*(1.0-swim)-swim*0.15
		body.rotation.x = -deg_to_rad(78.0)*swim
		body.position.z = 1.3*swim  # head, not feet, where the swimmer is
		if swim > 0.0:
			body.position.y = lerpf(body.position.y, 1.2, swim)  # the swimmer's body lies at the surface, under the head
