extends Node
# Session layer (autoload `Net`): host or join by address over ENet, the lobby roster, and starting a run.
# Ported from the dev branch's co-op build. The host owns the world (clock, creatures, battery, doors,
# who is down or aboard); each player's game moves its own body and reports it (net/coop.gd).
#
# A run starts with Net.start_match() on the host: every peer gets the same seed and mode, reloads
# island.tscn, builds the same island, and the host starts the clock once everyone has built it.

signal roster_changed
signal status(msg: String)
signal match_begin(params: Dictionary)
signal left_session(reason: String)
signal peer_left(peer_id: int)

const PROTOCOL_VERSION := 1
const DEFAULT_PORT := 24680
const MAX_PLAYERS := 4

var roster: Dictionary = {}     # peer_id -> {"name": String, "slot": int, "away": bool}
var in_session := false
var in_match := false
var is_host := false
var match_params: Dictionary = {}   # what every peer needs to build this run (seed, mode, roster)
var forced_seed := -1           # --seed=N replays an island on purpose
var min_players := 2            # --autostart / tests can lower this
var last_address := "127.0.0.1"
var player_name := ""
var last_mode := "rescue"       # the host's R rematch plays the same mode
var _pending_name := ""

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func host_session(port: int, pname: String) -> Error:
	leave_session()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		status.emit("Couldn't host on port %d (is another copy already hosting?)." % port)
		return err
	multiplayer.multiplayer_peer = p
	is_host = true
	in_session = true
	player_name = pname
	roster = {1: {"name": _clean_name(pname, 0), "slot": 0, "away": false}}
	status.emit("Hosting on port %d. Friends join with your address." % port)
	roster_changed.emit()
	return OK

func join_session(address: String, port: int, pname: String) -> Error:
	leave_session()
	last_address = address
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(address, port)
	if err != OK:
		status.emit("Couldn't start connecting to %s." % address)
		return err
	multiplayer.multiplayer_peer = p
	_pending_name = pname
	player_name = pname
	in_session = true
	is_host = false
	status.emit("Connecting to %s:%d ..." % [address, port])
	return OK

func leave_session(reason: String = "") -> void:
	var was := in_session
	var mp := multiplayer.multiplayer_peer
	if mp != null and not (mp is OfflineMultiplayerPeer):
		mp.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	roster = {}
	in_session = false
	in_match = false
	is_host = false
	match_params = {}
	if was:
		left_session.emit(reason)

func local_id() -> int:
	return multiplayer.get_unique_id()

func local_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out

# ------------------------------------------------------------------ host side

# mode: "rescue" or "expedition". save: a crew expedition save to continue (story/expedition.gd save_crew).
func start_match(mode := "rescue", save := {}) -> void:
	if not is_host:
		return
	if roster.size() < min_players:
		status.emit("Waiting for at least %d players." % min_players)
		return
	for id in roster.keys():
		if roster[id].get("away", false):
			roster.erase(id)
	var seed_value := forced_seed if forced_seed >= 0 else randi() % 1000000000
	var params := {"seed": seed_value, "mode": mode, "roster": roster.duplicate(true)}
	if not save.is_empty():
		params["seed"] = int(save["seed"])
		params["mode"] = "expedition"
		params["save"] = save
	last_mode = params["mode"]
	_begin_match.rpc(params)

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_relax_timeout(id)   # then wait for _register

# Building an island blocks a game for several seconds; don't drop the connection for that.
# island.gd also polls the network between build stages (keep_alive). A peer that is really gone is noticed
# at once if its game closed, or after 90 s if it froze.
func _relax_timeout(id: int) -> void:
	var mp := multiplayer.multiplayer_peer
	if mp is ENetMultiplayerPeer:
		var pp: ENetPacketPeer = mp.get_peer(id)
		if pp:
			pp.set_timeout(64, 30000, 90000)

func _on_peer_disconnected(id: int) -> void:
	print("[net] peer %d disconnected" % id)
	if not multiplayer.is_server() or not roster.has(id):
		return
	if in_match:
		roster[id]["away"] = true
	else:
		roster.erase(id)
	_sync_roster.rpc(roster)
	roster_changed.emit()
	peer_left.emit(id)

@rpc("any_peer", "reliable")
func _register(pname: String, version: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != PROTOCOL_VERSION:
		_reject(id, "Version mismatch: everyone needs the same build.")
		return
	if in_match:
		_reject(id, "A run is already in progress. Join after it ends.")
		return
	if roster.size() >= MAX_PLAYERS:
		_reject(id, "The crew is full (%d players)." % MAX_PLAYERS)
		return
	var used := {}
	for r in roster.values():
		used[r["slot"]] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	roster[id] = {"name": _clean_name(pname, slot), "slot": slot, "away": false}
	_sync_roster.rpc(roster)
	roster_changed.emit()

func _reject(id: int, reason: String) -> void:
	_rejected.rpc_id(id, reason)
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		var mp := multiplayer.multiplayer_peer
		if mp is ENetMultiplayerPeer:
			mp.disconnect_peer(id))

func _clean_name(n: String, slot: int) -> String:
	var s := n.strip_edges().substr(0, 16)
	if s.is_empty():
		s = "Survivor %d" % (slot + 1)
	return s

# ------------------------------------------------------------------ client side

func _on_connected() -> void:
	_relax_timeout(1)
	status.emit("Connected. Joining the crew...")
	_register.rpc_id(1, _pending_name, PROTOCOL_VERSION)

func _on_connection_failed() -> void:
	leave_session("Could not reach the host. Check the address and port, and that the host allowed the game through the firewall.")

func _on_server_disconnected() -> void:
	print("[net] lost the host")
	leave_session("The host closed the session.")

@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	leave_session(reason)

@rpc("authority", "reliable")
func _sync_roster(r: Dictionary) -> void:
	roster = r
	roster_changed.emit()

@rpc("authority", "call_local", "reliable")
func _begin_match(params: Dictionary) -> void:
	in_match = true
	match_params = params
	roster = params["roster"]
	match_begin.emit(params)

# The run ended: everyone goes back to the lobby state (the session stays open for a rematch).
func end_match() -> void:
	in_match = false
