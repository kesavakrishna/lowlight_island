extends Node
# Session layer (autoload `Net`): host or join by address over ENet, the lobby roster, and starting a run.
# Ported from the dev branch's co-op build. The host owns the world (clock, creatures, the story, doors,
# who is down or aboard); each player's game moves its own body and reports it (net/coop.gd).
#
# A run starts with Net.start_match() on the host: every peer gets the same seed and mode, reloads
# island.tscn, builds the same island, and the host starts the clock once everyone has built it.

signal roster_changed
signal status(msg: String)
signal match_begin(params: Dictionary)
signal left_session(reason: String)
signal peer_left(peer_id: int)
signal peer_rejoined(old_id: int, new_id: int)
signal peer_built(peer_id: int)

const PROTOCOL_VERSION := 5
const RECONNECT_GRACE := 120.0  # seconds a dropped player's slot waits for them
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
var last_mode := "expedition"   # the host's R rematch plays the same mode
var _pending_name := ""
var reconnecting := false        # client: trying to get back into a run
var built_peers := {}            # host: games that have finished building this run's island
var _tokens := {}                # host: reconnect token -> current peer id (this run only)
var _token := ""                 # client: our token for this run
var _last_port := DEFAULT_PORT
var _retry_until := 0.0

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
	if not reconnecting:
		leave_session()
	else:
		_close_peer()
	last_address = address
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(address, port)
	if err != OK:
		status.emit("Couldn't start connecting to %s." % address)
		return err
	multiplayer.multiplayer_peer = p
	_last_port = port
	_pending_name = pname
	player_name = pname
	in_session = true
	is_host = false
	status.emit(("Reconnecting to %s ..." if reconnecting else "Connecting to %s:%d ...") % ([address] if reconnecting else [address, port]))
	return OK

func leave_session(reason: String = "") -> void:
	var was := in_session
	if not reconnecting:
		_token = ""
	_tokens.clear()
	_close_peer()
	roster = {}
	in_session = false
	in_match = false
	is_host = false
	match_params = {}
	if was:
		left_session.emit(reason)

func _close_peer() -> void:
	var mp := multiplayer.multiplayer_peer
	if mp != null and not (mp is OfflineMultiplayerPeer):
		mp.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

# Tests: drop the connection on purpose (the reconnect takes over).
func debug_drop() -> void:
	if not is_host and in_match:
		_close_peer()
		_on_server_disconnected()

func local_id() -> int:
	return multiplayer.get_unique_id()

func local_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out

# ------------------------------------------------------------------ host side

# mode: "expedition" (the only mode). save: a crew expedition save to continue (story/expedition.gd save_crew).
func start_match(mode := "expedition", save := {}) -> void:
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
	match_params = params
	_tokens.clear()
	_begin_match.rpc(params)
	# A private token per player, good for this run only, so a dropped player can take their slot back.
	var crypto := Crypto.new()
	for id in roster.keys():
		if int(id) != 1:
			var token := crypto.generate_random_bytes(16).hex_encode()
			_tokens[token] = int(id)
			_rpc_token.rpc_id(int(id), token)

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
	for peer in multiplayer.get_peers():
		if reachable(peer):
			_sync_roster.rpc_id(peer, roster)
	roster_changed.emit()
	peer_left.emit(id)

# False for a player whose connection is already closing: when two leave in the same instant, the second is still
# listed while the first one's leaving is handled, and sending to it is an engine error.
func reachable(peer: int) -> bool:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null or not multiplayer.is_server():
		return true  # (a client reaches the others through the host)
	return enet.get_peer(peer).get_state() == ENetPacketPeer.STATE_CONNECTED

@rpc("any_peer", "reliable")
func _register(pname: String, version: int, token: String = "") -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != PROTOCOL_VERSION:
		_reject(id, "Version mismatch: everyone needs the same build.")
		return
	if in_match:
		_try_rejoin(id, token)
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

func _try_rejoin(id: int, token: String) -> void:
	if token == "" or not _tokens.has(token):
		_reject(id, "A run is already in progress. Join after it ends.")
		return
	var old: int = _tokens[token]
	if not roster.has(old) or not roster[old].get("away", false):
		_reject(id, "That place in the crew is still taken.")
		return
	var entry: Dictionary = roster[old]
	roster.erase(old)
	entry["away"] = false
	roster[id] = entry
	_tokens[token] = id
	print("[net] peer %d rejoined as %d (%s)" % [old, id, entry["name"]])
	peer_rejoined.emit(old, id)
	_sync_roster.rpc(roster)
	roster_changed.emit()
	var params := match_params.duplicate(true)
	params["roster"] = roster.duplicate(true)
	params["rejoin"] = true
	_begin_match.rpc_id(id, params)

# The grace period ran out for a dropped player: their place in the crew is gone for this run.
func forget_peer(id: int) -> void:
	if not is_host:
		return
	roster.erase(id)
	for t in _tokens.keys():
		if _tokens[t] == id:
			_tokens.erase(t)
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
	_register.rpc_id(1, _pending_name, PROTOCOL_VERSION, _token if reconnecting else "")

func _on_connection_failed() -> void:
	if reconnecting:
		_retry_later()
		return
	leave_session("Could not reach the host. Check the address and port, and that the host allowed the game through the firewall.")

func _on_server_disconnected() -> void:
	print("[net] lost the host")
	if in_match and _token != "" and not is_host:
		# Lost the connection mid-run: keep trying to get back into our place in the crew.
		if not reconnecting:
			reconnecting = true
			_retry_until = Time.get_ticks_msec() / 1000.0 + RECONNECT_GRACE - 5.0
			status.emit("Connection lost. Reconnecting...")
		_retry_later()
		return
	reconnecting = false
	leave_session("The host closed the session.")

func _retry_later() -> void:
	_close_peer()
	in_session = false
	if Time.get_ticks_msec() / 1000.0 > _retry_until or not reconnecting:
		reconnecting = false
		_token = ""
		in_match = false
		left_session.emit("Couldn't get back into the run. The host may have ended it.")
		return
	get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if reconnecting and not in_session:
			join_session(last_address, _last_port, player_name))

@rpc("authority", "reliable")
func _rpc_token(token: String) -> void:
	_token = token

@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	leave_session(reason)

@rpc("authority", "reliable")
func _sync_roster(r: Dictionary) -> void:
	roster = r
	roster_changed.emit()

@rpc("authority", "call_local", "reliable")
func _begin_match(params: Dictionary) -> void:
	built_peers.clear()
	in_match = true
	reconnecting = false
	match_params = params
	roster = params["roster"]
	match_begin.emit(params)

# "My island is built." Sent through this autoload, which always exists, so it can't arrive at a game whose
# co-op node isn't there yet (the host may still be building when a client finishes).
func report_built() -> void:
	if is_host:
		_note_built(1)
	elif multiplayer.get_peers().has(1):
		_rpc_island_built.rpc_id(1)

@rpc("any_peer", "reliable")
func _rpc_island_built() -> void:
	if multiplayer.is_server():
		_note_built(multiplayer.get_remote_sender_id())

func _note_built(id: int) -> void:
	built_peers[id] = true
	peer_built.emit(id)

# The run ended: everyone goes back to the lobby state (the session stays open for a rematch).
func end_match() -> void:
	in_match = false
