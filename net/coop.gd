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
var crew_inv := {}                 # host: peer -> that player's expedition gear (for the crew save)
var inv_clock := 5.0
var sleeper_goal := {}             # client: nest Hollow index -> [position, heading]
var glider_puppets: Array = []     # client: bodies drawn where the host's gliders are
var door_seen := -1.0              # client: last door strength the host reported (shake when it drops)
var history: Array = []            # host: every shared event so far, replayed to a player who reconnects
var replaying := false             # applying a replay: no messages or journal pop-ups
var away_time := {}                # host: peer -> seconds since they dropped
const QUIET := ["msg", "flare", "ping", "end"]   # events not worth replaying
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
	Net.peer_rejoined.connect(_on_peer_rejoined)
	Net.peer_built.connect(_built)
	Net.status.connect(_on_status)
	Net.left_session.connect(_on_left_session)

# Called once the island is built: stand at the crash beside the others, then tell the host we're here.
func place_crew() -> void:
	var spot: Vector3 = g.side * (2.4 * g.me.slot)
	spot.y = g.ground_surface_height(spot) + 0.1
	if Net.match_params.has("rejoin_at"):
		spot = Net.match_params["rejoin_at"] + Vector3.UP * 0.3
	g.player.position = spot
	for s in g.survivors:
		if s.avatar != null:
			s.position = g.side * (2.4 * s.slot)
			s.position.y = g.ground_surface_height(s.position)
			s.avatar.position = s.position
	built_fingerprint = g.world_fingerprint()
	print("[coop] built the island; crew %s" % [by_peer.keys()])
	if not is_host:
		# The host runs every creature; until its snapshots say otherwise, none are in sight here.
		for c in g.population.list:
			c.body.visible = false
	else:
		for peer in Net.built_peers:   # clients that finished building before this host did
			_built(int(peer))
	Net.report_built()
	g.show_message("Waiting for the crew to reach the island...", 0.0)

func _built(peer: int) -> void:
	if built.has(peer):
		return
	built[peer] = true
	if g.started and by_peer.has(peer) and peer != 1:
		catch_up(peer)
		return
	_try_go()

# A player who reconnected has rebuilt the island: replay the run so far, give back their gear, let them in.
func catch_up(peer: int) -> void:
	var s = by_peer[peer]
	_rpc_replay.rpc_id(peer, history, g.time, crew_inv.get(peer, {}))
	world_event("back", [peer])
	print("[coop] %s is back in the run" % s.name)
	check_end()

@rpc("authority", "reliable")
func _rpc_replay(events: Array, host_time: float, gear: Dictionary) -> void:
	replaying = true
	for e in events:
		apply_event(e[0], e[1])
	replaying = false
	g.quiet = false
	if g.story != null and not gear.is_empty():
		g.story.set_inventory(gear)
	g.time = host_time
	g.started = true
	g.show_message("Back with the crew.", 3.0)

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
	if not Net.match_params.has("save"):
		g.time = test_start_time
	g.show_message("Stay low until first light. C to crouch.\nClick to take the mouse. Esc gives it back; the island doesn't pause.", 6.0)

# Host: the players whose island is built and who are connected. Only they get events and snapshots;
# a player still building (at the start, or after a reconnect) would have no co-op node to receive them.
func remote_built() -> Array:
	var out: Array = []
	var connected := multiplayer.get_peers()
	for peer in built:
		if peer != g.me.peer and connected.has(peer):
			out.append(peer)
	return out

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
			if build_wait > 2.0:
				build_wait = 0.0
				Net.report_built()
		return
	if Net.reconnecting:
		return
	send_clock -= delta
	if send_clock <= 0.0:
		send_clock = SEND_RATE
		g.refresh_local()
		g.me.speed = Vector2(g.player.position.x - last_sent.x, g.player.position.z - last_sent.z).length() / SEND_RATE
		last_sent = g.player.position
		var mine := pack_state()
		if is_host:
			for peer in remote_built():
				_rpc_peer_state.rpc_id(peer, 1, mine)
		elif multiplayer.get_peers().has(1):
			_rpc_state.rpc_id(1, mine)
	if is_host:
		for peer in away_time.keys():
			away_time[peer] += delta
			if away_time[peer] > Net.RECONNECT_GRACE:
				away_time.erase(peer)
				give_up_on(peer)
	if is_host and test_down_at >= 0.0 and g.time > test_down_at:
		test_down_at = -1.0
		for s in g.survivors:
			if not s.local:
				down(s, g.creature, g.creature_anim, "Hollow")
				break
	if is_host and test_skip_night and g.powered and g.time < g.NIGHT:
		g.time = g.NIGHT + 1.0
	if is_host and test_skip_night and g.story != null and g.story.lit and not g.story.ship_ready:
		# Expedition test: jump into the night the lamp draws, then on to the dawn that brings the ship.
		if not g.story.saw_night_lit and not g.night_active():
			g.time = g.DAY + 1.0
		elif g.story.saw_night_lit and g.night_active():
			g.time = g.FIRST_DAWN + 1.0
	if g.story != null:
		inv_clock -= delta
		if inv_clock <= 0.0:
			inv_clock = 5.0
			send_inventory()
	if is_host and not g.ended:
		snap_clock -= delta
		if snap_clock <= 0.0:
			snap_clock = SNAP_RATE
			var snap := snapshot()
			for peer in remote_built():
				_rpc_snap.rpc_id(peer, snap)
		if g.story != null:
			story_clock -= delta
			if story_clock <= 0.0:
				story_clock = STORY_RATE
				var tale := story_snapshot()
				for peer in remote_built():
					_rpc_story.rpc_id(peer, tale)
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
		if g.story != null:
			for i in sleeper_goal:
				var body: Node3D = g.story.sleepers[i].body
				body.position = body.position.lerp(sleeper_goal[i][0], k)
				body.rotation.y = lerp_angle(body.rotation.y, sleeper_goal[i][1], k)
			for gl in glider_puppets:
				gl.flap += delta * 9.0
				for w in gl.wings:
					w[0].rotation.z = w[1] * sin(gl.flap) * 0.7

# Animation clips by number, so snapshots stay inside one network packet.
const CLIPS := ["", "idle", "walk", "run", "scan", "listen", "pounce", "howl", "climb", "break_door", "kill", "dormant", "wake",
	"flinch", "spore_burst", "root_snare", "look_around", "sleep", "charge", "ram_warning", "ram", "stun", "swipe", "smash"]
const KINDS := ["Hollow", "Veilcap", "Thornback"]
const STORY_RATE := 0.2
var story_clock := 0.0
var built_fingerprint := 0         # the island as built, before anything moves (smoke test)

static func clip_id(clip: String) -> int:
	return maxi(CLIPS.find(clip), 0)

const FLAGS := ["crouched", "light", "spores", "wading", "noisy", "climbing", "leafy", "foliage", "carrying", "invisible", "prone"]

func pack_state() -> Array:
	var me = g.me
	var bits := 0
	for i in FLAGS.size():
		if me.get(FLAGS[i]):
			bits |= 1 << i
	return [me.position, me.yaw, me.pitch, bits, me.canopy, g.perches.find(me.perch) if me.perch != null else -1, me.climb_end_y, me.speed, me.eye, me.look]

# Client -> host: this player's state. The host passes it on to everyone else who is ready.
@rpc("any_peer", "unreliable_ordered")
func _rpc_state(data: Array) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	set_state(sender, data)
	for peer in remote_built():
		if peer != sender:
			_rpc_peer_state.rpc_id(peer, sender, data)

@rpc("authority", "unreliable_ordered")
func _rpc_peer_state(peer: int, data: Array) -> void:
	set_state(peer, data)

func set_state(peer: int, data: Array) -> void:
	var s = by_peer.get(peer)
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
	var pop := PackedFloat32Array()      # index, x, y, z, heading per creature in sight
	var looks := PackedByteArray()       # clip id, kind id per creature
	for i in g.population.list.size():
		var c = g.population.list[i]
		if c.body.visible:
			pop.append_array([i, c.body.position.x, c.body.position.y, c.body.position.z, c.body.rotation.y])
			looks.append(clip_id(c.clip))
			looks.append(maxi(KINDS.find(c.kind), 0))
	var crash: Array = [g.creature.visible, g.creature.position, g.creature.rotation.y, clip_id(g.creature_anim.current_animation)]
	var hunted: int = g.hunted.peer if g.hunted != null else 0
	return [g.time, crash, pop, looks, hunted, g.detection, g.chase]

func story_snapshot() -> Array:
	var st = g.story
	if st == null:
		return []
	var nest: Array = []
	for sl in st.sleepers:
		nest.append([sl.body.position, sl.body.rotation.y, clip_id(sl.anim.current_animation)])
	var water: Array = []
	for sk in st.threats.stalkers:
		water.append([sk.body.visible, sk.body.position, sk.body.rotation.y, sk.state])
	var wings: Array = []
	for gl in st.threats.gliders:
		wings.append([gl.body.position, gl.body.rotation.y])
	var giant: Array = []
	if not st.threats.lowlight.is_empty():
		giant = [st.threats.lowlight.body.position, st.threats.lowlight.body.rotation.y, clip_id(st.threats.lowlight.anim.current_animation)]
	return [st.threats.alert, st.door_hp, st.stir, nest, water, wings, giant]

func apply_story_snapshot(data: Array) -> void:
	var st = g.story
	if st == null or data.size() < 7:
		return
	st.threats.alert = data[0]
	var hp: float = data[1]
	if door_seen >= 0.0 and hp < door_seen - 0.01 and st.inside_lighthouse(g.player.position):
		g.shake = maxf(g.shake, 0.2)
	door_seen = hp
	st.door_hp = hp
	st.stir = data[2]
	var nest: Array = data[3]
	for i in mini(nest.size(), st.sleepers.size()):
		var sl = st.sleepers[i]
		sleeper_goal[i] = [nest[i][0], nest[i][1]]
		var clip: String = CLIPS[int(nest[i][2])]
		if clip != "" and sl.anim.current_animation != clip and sl.anim.has_animation(clip):
			sl.anim.play(clip, 0.25)
	var water: Array = data[4]
	for i in mini(water.size(), st.threats.stalkers.size()):
		var sk = st.threats.stalkers[i]
		sk.body.visible = water[i][0]
		sk.body.position = sk.body.position.lerp(water[i][1], 0.5)
		sk.body.rotation.y = water[i][2]
		sk.state = water[i][3]
	var wings: Array = data[5]
	while glider_puppets.size() < wings.size():
		glider_puppets.append(st.threats.make_glider(wings[glider_puppets.size()][0]))
	while glider_puppets.size() > wings.size():
		glider_puppets.pop_back().body.queue_free()
	for i in wings.size():
		glider_puppets[i].body.position = glider_puppets[i].body.position.lerp(wings[i][0], 0.6)
		glider_puppets[i].body.rotation.y = wings[i][1]
	st.threats.gliders = glider_puppets
	var giant: Array = data[6]
	if giant.is_empty():
		if not st.threats.lowlight.is_empty():
			st.threats.lowlight.body.queue_free()
			st.threats.lowlight = {}
	else:
		if st.threats.lowlight.is_empty():
			var body: Node3D = preload("res://creatures/Lowlight.scn").instantiate()
			g.add_child(body)
			body.scale = Vector3.ONE * 3.2
			body.position = giant[0]
			var anim := AnimationPlayer.new()
			body.add_child(anim)
			anim.add_animation_library("", preload("res://creatures/Lowlight_anims.res"))
			st.threats.lowlight = {"body": body, "anim": anim}
		var lb: Node3D = st.threats.lowlight.body
		lb.position = lb.position.lerp(giant[0], 0.5)
		lb.rotation.y = giant[1]
		var lclip: String = CLIPS[int(giant[2])]
		var lanim: AnimationPlayer = st.threats.lowlight.anim
		if lclip != "" and lanim.current_animation != lclip and lanim.has_animation(lclip):
			lanim.play(lclip, 0.3)
		var d: float = lb.position.distance_to(g.player.position)
		if d < 45.0:
			g.shake = maxf(g.shake, 0.2 * (1.0 - d / 45.0))

@rpc("authority", "unreliable_ordered")
func _rpc_snap(data: Array) -> void:
	snapshots += 1
	if not g.started:
		return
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
	var clip: String = CLIPS[int(crash[3])]
	if clip != "" and g.creature_anim.current_animation != clip and g.creature_anim.has_animation(clip):
		g.creature_anim.play(clip, 0.25)
	var seen := {}
	var pop: PackedFloat32Array = data[2]
	var looks: PackedByteArray = data[3]
	for n in pop.size() / 5:
		var i := int(pop[n * 5])
		if i < 0 or i > 400:
			continue
		var at := Vector3(pop[n * 5 + 1], pop[n * 5 + 2], pop[n * 5 + 3])
		while i >= g.population.list.size():   # a hunter the host spawned mid-run
			var spawned = g.population.add(KINDS[looks[n * 2 + 1]] if g.population.list.size() == i else "Hollow", at, 1)
			spawned.body.visible = false
		seen[i] = true
		var c = g.population.list[i]
		if not c.body.visible:
			c.body.visible = true
			c.body.position = at
		pop_goal[i] = [at, pop[n * 5 + 4]]
		var pclip: String = CLIPS[looks[n * 2]]
		if pclip != "" and (c.clip != pclip or not c.anim.is_playing()) and c.anim.has_animation(pclip):
			c.clip = pclip
			c.anim.play(pclip, 0.25)
	for i in pop_goal.keys():
		if not seen.has(i):
			pop_goal.erase(i)
			g.population.list[i].body.visible = false
	hunted_peer = data[4]
	var mine: bool = hunted_peer == g.me.peer
	g.detection = data[5] if mine else 0.0
	g.chase = data[6] if mine else false

@rpc("authority", "unreliable_ordered")
func _rpc_story(data: Array) -> void:
	apply_story_snapshot(data)

# ------------------------------------------------------------------ requests and world events

# A player's action that changes the shared world: the host decides, then announces it to everyone.
func request(kind: String, args: Array = []) -> void:
	if Net.reconnecting or not multiplayer.get_peers().has(1) and not is_host:
		return   # no host to ask right now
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
			if g.population.decoy(landing) > 0:
				tell(s, "Something out there didn't fall for the decoy this time.", 3.0)
			if not g.chase:
				g.target = Vector3(landing.x, 0, landing.z)
				g.investigate = 7.0
		"revive":
			var t = by_peer.get(int(args[0]))
			if t != null and t.down and not s.down and s.position.distance_to(t.position) < 3.5:
				world_event("revive", [t.peer, peer])
		"screen", "platform":
			world_event(kind, args + [peer])
		"lose":
			if not s.down:
				down(s, null, null, "", str(args[0]))
		"take":
			var i: int = args[0]
			if g.story != null and i >= 0 and i < g.story.pickups.size() and not g.story.pickups[i].taken and not s.down:
				world_event("take", [i, peer])
		"install":
			if g.story != null and not args[0].is_empty():
				world_event("install", [args[0], peer])
		"light":
			if g.story != null and g.story.installed.size() == 3 and not g.story.lit:
				world_event("light", [])
		"lh_door":
			if g.story != null:
				world_event("lh_door", [bool(args[0]), g.story.door_broken, g.story.door_hp])
		"lh_reinforce":
			if g.story != null and not g.story.door_broken:
				world_event("lh_door", [g.story.door_closed, false, minf(g.story.door_hp + 40.0, g.story.DOOR_MAX), peer])
		"rest":
			if g.story != null:
				g.story.save_game()
				tell(s, "You rest a moment. The host saved the crew's expedition (day %d)." % g.story.day, 3.0)
				if s.local:
					g.show_message("You rest a moment. The crew's expedition is saved (day %d)." % g.story.day, 3.0)
		"board":
			if g.story != null and g.story.ship_ready and not s.escaped and not s.down:
				world_event("escaped", [peer])
				check_end()
		"flare":
			if g.story != null:
				g.story.threats.flare_effect(args[0])
				world_event("flare", [args[0]])
		"glowstick":
			world_event("glowstick", [args[0]])
		"inv":
			crew_inv[peer] = args[0]
		"ping":
			world_event("ping", [args[0], args[1], peer])
		"shove":
			var hit: bool = g.shove_at(args[0], args[1])
			if s.local:
				g.show_message("You shove it back!" if hit else "Nothing close enough to shove.", 2.0)
			else:
				tell(s, "You shove it back!" if hit else "Nothing close enough to shove.", 2.0)

func world_event(kind: String, args: Array) -> void:
	if is_host:
		if not kind in QUIET:
			history.append([kind, args])
		for peer in remote_built():
			_rpc_event.rpc_id(peer, kind, args)
		apply_event(kind, args)

@rpc("authority", "reliable")
func _rpc_event(kind: String, args: Array) -> void:
	apply_event(kind, args)

func apply_event(kind: String, args: Array) -> void:
	var local: int = g.me.peer
	g.quiet = replaying
	if not replaying:
		log_moment(kind, args)
	if kind in ["battery", "power", "down", "revive", "escaped", "left", "end", "take", "install", "light", "ship", "day", "ping", "back", "rejoined"]:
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
				g.prone = false
				g.shake_nerve(0.25)
				g.climb_path.clear()
				g.light.visible = false
				g.show_message("%s You're down.\nStay still. A teammate can help you up." % str(args[1]), 6.0)
			else:
				g.shake_nerve(0.15)
				g.show_message("%s is down! Hold %s beside them to help them up." % [s.name, g.Prefs.key_name("use")], 5.0)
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
		"screen":
			if int(args[2]) != local or replaying:
				g.make_screen(args[0], args[1])
		"platform":
			if int(args[2]) != local or replaying:
				g.make_platform(args[0], int(args[1]))
		"msg":
			g.show_message(str(args[0]), float(args[1]))
		"take":
			var pick: Dictionary = g.story.pickups[int(args[0])]
			g.story.apply_take(pick, int(args[1]) == local, int(args[1]))
			if int(args[1]) == local:
				send_inventory()
		"install":
			if int(args[1]) == local:
				for part in args[0]:
					g.story.items.erase(part)   # fitted: no longer carried (apply_install marks it found)
			g.story.apply_install(args[0], int(args[1]))
		"light":
			g.story.apply_light()
		"lh_door":
			g.story.door_broken = bool(args[1])
			g.story.door_hp = float(args[2])
			g.story.set_door(bool(args[0]) and not g.story.door_broken)
			if args.size() > 3 and int(args[3]) == local:
				g.show_message("You nail a plank across the door (%d / %d)." % [roundi(g.story.door_hp), roundi(g.story.DOOR_MAX)], 2.0)
			elif g.story.door_broken:
				g.show_message("The door splinters inward!", 3.0)
		"ship":
			g.story.arrive_ship()
		"day":
			g.story.apply_day(args)
		"rope":
			if not is_host:
				g.story.collapse_rope(int(args[0]))
		"flare":
			g.story.threats.flare_light(args[0])
		"glowstick":
			g.story.place_glowstick(args[0])
		"shove":
			if int(args[0]) == local:
				g.show_message("You shove it back!" if bool(args[1]) else "Nothing close enough to shove.", 2.0)
		"untake":
			var back: Dictionary = g.story.pickups[int(args[0])]
			back.taken = false
			back.node.show()
			g.story.held_by.erase(back.item)
		"back":
			var s = by_peer.get(int(args[0]))
			if s != null:
				s.away = false
				if not s.local:
					g.show_message("%s is back." % s.name, 3.0)
		"rejoined":
			_remap(int(args[0]), int(args[1]))
		"scar":
			var i: int = args[0]
			if i >= 0 and i < g.population.list.size():
				g.population.add_scar(g.population.list[i])
		"ping":
			g.add_ping(args[0], str(args[1]), survivor_name(int(args[2])))
		"end":
			results = str(args[2])
			Net.end_match()
			g.finish(bool(args[0]), str(args[1]))

# The run report's timeline, in words.
func log_moment(kind: String, args: Array) -> void:
	var who := func(i: int) -> String: return "You" if args.size() > i and int(args[i]) == g.me.peer else survivor_name(int(args[i])) if args.size() > i else "?"
	match kind:
		"battery": g.moment(("%s picked up the battery" % who.call(2)) if not bool(args[0]) else "The battery was set down")
		"power": g.moment("%s powered the radio" % who.call(0))
		"down":
			g.moment("%s went down: %s" % [who.call(0), str(args[1])])
			if int(args[0]) == g.me.peer:
				g.playtest.stats.downs += 1
		"revive":
			g.moment("%s helped %s up" % [who.call(1), who.call(0)])
			if int(args[1]) == g.me.peer:
				g.playtest.stats.revives_given += 1
		"escaped": g.moment("%s boarded" % who.call(0))
		"left": g.moment("%s lost their connection" % who.call(0))
		"back": g.moment("%s reconnected" % who.call(0))
		"take":
			var pick: Dictionary = g.story.pickups[int(args[0])]
			g.moment("%s took %s" % [who.call(1), pick.id])
		"install": g.moment("%s fitted %s" % [who.call(1), ", ".join(PackedStringArray(args[0]))])
		"light": g.moment("The lighthouse lamp was lit")
		"ship": g.moment("The ship arrived")
		"day": g.moment("Day %d began" % int(args[0]))
		"lh_door":
			if bool(args[1]):
				g.moment("The lighthouse door broke")

# ------------------------------------------------------------------ downs, revives, the end

# Host: a creature reached survivor s.
func down(s, body: Node3D, anim: AnimationPlayer, kind: String, reason := "") -> void:
	if s.down or g.ended:
		return
	if anim != null and anim.has_animation("kill"):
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
	world_event("down", [s.peer, reason if reason != "" else "A %s caught you." % kind])
	check_end()

func send_inventory() -> void:
	if g.story == null:
		return
	if is_host:
		crew_inv[1] = g.story.inventory()
	else:
		request("inv", [g.story.inventory()])

func crew_inventories() -> Dictionary:
	crew_inv[g.me.peer] = g.story.inventory()
	var out := {}
	for peer in crew_inv:
		if by_peer.has(peer):
			out[by_peer[peer].name] = crew_inv[peer]
	return out

func tell(s, message: String, seconds: float) -> void:
	if is_host and not s.local:
		if remote_built().has(s.peer):
			_rpc_tell.rpc_id(s.peer, message, seconds)

@rpc("authority", "reliable")
func _rpc_tell(message: String, seconds: float) -> void:
	g.show_message(message, seconds)

func affect(s, what: String, value: float) -> void:
	if is_host and not s.local:
		if remote_built().has(s.peer):
			_rpc_affect.rpc_id(s.peer, what, value)

@rpc("authority", "reliable")
func _rpc_affect(what: String, value: float) -> void:
	g.affect(g.me, what, value)

func howl(at: Vector3, lowlight := false) -> void:
	if is_host:
		for peer in remote_built():
			_rpc_howl.rpc_id(peer, at, lowlight)

@rpc("authority", "unreliable")
func _rpc_howl(at: Vector3, lowlight: bool) -> void:
	g.creature_howl(at, lowlight)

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
	var holding: bool = g.Prefs.pressed("use") or DisplayServer.get_name() == "headless"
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
		if s.away and away_time.has(s.peer):
			return   # still waiting for them to reconnect
	var aboard := 0
	for s in g.survivors:
		if s.escaped:
			aboard += 1
	var boat := "the ship" if g.story != null else "the rescue boat"
	if aboard == 0:
		end_run(false, "Nobody made it to %s." % boat)
	elif aboard == g.survivors.size():
		end_run(true, ("The whole crew reached %s." % boat) + ("\n" + g.story.ending_text() if g.story != null else ""))
	else:
		end_run(true, "%d of %d reached %s." % [aboard, g.survivors.size(), boat] + ("\n" + g.story.ending_text() if g.story != null else ""))

func end_run(won: bool, reason: String) -> void:
	var lines: Array = []
	for s in g.survivors:
		var fate := ("aboard the ship" if g.story != null else "aboard the boat") if s.escaped else ("down" if s.down else ("lost connection" if s.away else "left behind"))
		lines.append("%s: %s" % [s.name, fate])
	world_event("end", [won, reason, "\n".join(lines)])

func _on_peer_rejoined(old: int, new: int) -> void:
	if not is_host or not by_peer.has(old):
		return
	world_event("rejoined", [old, new])   # everyone (and the history) now uses the new id
	var params: Dictionary = Net.match_params
	params["rejoin_at"] = by_peer[new].position if by_peer.has(new) else Vector3.ZERO
	away_time.erase(new)
	built.erase(new)

# Rename a player's peer id everywhere (they reconnected under a new connection).
func _remap(old: int, new: int) -> void:
	if not by_peer.has(old):
		return
	var s = by_peer[old]
	by_peer.erase(old)
	s.peer = new
	by_peer[new] = s
	if battery_carrier == old:
		battery_carrier = new
	if crew_inv.has(old):
		crew_inv[new] = crew_inv[old]
		crew_inv.erase(old)
	if g.story != null:
		for item in g.story.held_by:
			if g.story.held_by[item] == old:
				g.story.held_by[item] = new
	for e in history:
		var args: Array = e[1]
		for i in args.size():
			if typeof(args[i]) == TYPE_INT and args[i] == old:
				args[i] = new

func _on_peer_left(peer: int) -> void:
	if not is_host or not by_peer.has(peer):
		return
	if battery_carrier == peer:
		world_event("battery", [true, by_peer[peer].position, 0])
	away_time[peer] = 0.0
	built.erase(peer)
	world_event("left", [peer])
	world_event("msg", ["%s lost their connection. Their place is held for %d s." % [survivor_name(peer), roundi(Net.RECONNECT_GRACE)], 4.0])
	if g.started:
		check_end()
	else:
		_try_go()

# A dropped player didn't come back in time: lighthouse parts they carried go back where they were found.
func give_up_on(peer: int) -> void:
	Net.forget_peer(peer)
	if g.story != null:
		for i in g.story.pickups.size():
			var pick: Dictionary = g.story.pickups[i]
			if pick.taken and pick.item in g.story.PARTS and g.story.held_by.get(pick.item, -1) == peer and not g.story.installed.has(pick.item):
				world_event("untake", [i])
	world_event("msg", ["%s didn't make it back." % survivor_name(peer), 4.0])
	check_end()

func _on_status(message: String) -> void:
	if Net.reconnecting:
		g.show_message(message, 0.0)

func _on_left_session(reason: String) -> void:
	if Net.reconnecting:
		g.show_message("Connection lost. Reconnecting to the crew...", 0.0)
		return
	if not g.ended:
		g.finish(false, reason if reason != "" else "The session ended.")

func end_text() -> String:
	var tail := "R  rematch on a new island     L  leave the crew" if is_host and Net.in_session else ("Waiting for the host to start a rematch.     L  leave the crew" if Net.in_session else "R  back to the title")
	return (results + "\n" if results != "" else "") + tail
