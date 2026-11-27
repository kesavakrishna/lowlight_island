extends Control
# The co-op lobby on the title screen (M). Host a crew or join one by address, see who's in, and (host)
# start the run. Everyone in the crew then builds the same island (Net.match_begin -> island.gd reloads).

var game                       # island.gd
var name_edit := LineEdit.new()
var address_edit := LineEdit.new()
var host_button := Button.new()
var join_button := Button.new()
var start_button := Button.new()
var expedition_button := Button.new()
var continue_button := Button.new()
var leave_button := Button.new()
var crew_label := Label.new()
var status_label := Label.new()
var hint_label := Label.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.05, 0.05, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -300
	panel.offset_right = 300
	panel.offset_top = -250
	panel.offset_bottom = 250
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var title := Label.new()
	title.text = "PLAY WITH FRIENDS"
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	var intro := Label.new()
	intro.text = "2 to 4 players. One of you hosts; the others join with the host's address.\nPlay the six-minute Rescue or the Expedition together. A caught player goes down: help them up with E."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)
	box.add_child(row("Your name", name_edit))
	name_edit.max_length = 16
	name_edit.placeholder_text = "Survivor"
	var session = game.net()
	name_edit.text = session.player_name
	box.add_child(row("Host address", address_edit))
	address_edit.text = session.last_address
	address_edit.placeholder_text = "e.g. 192.168.1.20 or a Tailscale address"
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	for b in [host_button, join_button, start_button, leave_button]:
		b.custom_minimum_size = Vector2(120, 36)
		buttons.add_child(b)
	host_button.text = "Host"
	join_button.text = "Join"
	start_button.text = "Start Rescue"
	leave_button.text = "Back"
	host_button.pressed.connect(func() -> void: session.host_session(session.DEFAULT_PORT, name_edit.text))
	join_button.pressed.connect(func() -> void:
		var address := address_edit.text.strip_edges()
		session.join_session(address if address != "" else "127.0.0.1", session.DEFAULT_PORT, name_edit.text))
	start_button.pressed.connect(func() -> void: session.start_match("rescue"))
	expedition_button.pressed.connect(func() -> void: session.start_match("expedition"))
	continue_button.pressed.connect(func() -> void:
		session.start_match("expedition", preload("res://story/expedition.gd").read_crew_save()))
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 10)
	box.add_child(modes)
	for b in [expedition_button, continue_button]:
		b.custom_minimum_size = Vector2(180, 36)
		modes.add_child(b)
	expedition_button.text = "Start Expedition"
	continue_button.text = "Continue crew expedition"
	leave_button.pressed.connect(_on_back)
	crew_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(crew_label)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", Color("e8c27a"))
	box.add_child(status_label)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_color_override("font_color", Color("a9b8b3"))
	hint_label.add_theme_font_size_override("font_size", 14)
	box.add_child(hint_label)
	session.status.connect(_on_status)
	session.left_session.connect(_on_left)
	refresh()
	name_edit.grab_focus()

func row(label_text: String, field: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 130
	r.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(field)
	return r

func refresh() -> void:
	var session = game.net()
	var names: Array = []
	var ids: Array = session.roster.keys()
	ids.sort_custom(func(a, b): return int(session.roster[a]["slot"]) < int(session.roster[b]["slot"]))
	for id in ids:
		names.append(str(session.roster[id]["name"]) + ("  (host)" if int(id) == 1 else ""))
	crew_label.text = ("Crew (%d/%d):  " % [names.size(), session.MAX_PLAYERS] + ",  ".join(names)) if session.in_session else "Not connected."
	host_button.disabled = session.in_session
	join_button.disabled = session.in_session
	start_button.visible = session.is_host
	start_button.disabled = session.roster.size() < session.min_players
	expedition_button.visible = session.is_host
	expedition_button.disabled = start_button.disabled
	var saved: Dictionary = preload("res://story/expedition.gd").read_crew_save()
	continue_button.visible = session.is_host and not saved.is_empty()
	continue_button.disabled = start_button.disabled
	if not saved.is_empty():
		continue_button.text = "Continue crew expedition (day %d)" % int(saved.get("day", 1))
	leave_button.text = "Leave" if session.in_session else "Back"
	if session.is_host:
		var addresses: Array = session.local_addresses()
		hint_label.text = "Friends on your network join with: %s (port %d). Allow the game through the Windows firewall if asked. Friends elsewhere: use Tailscale and give them your Tailscale address." % [", ".join(addresses) if not addresses.is_empty() else "your local IP address", session.DEFAULT_PORT]
	elif session.in_session:
		hint_label.text = "Waiting for the host to start the run."
	else:
		hint_label.text = "Everyone needs the same version of the game."

func _on_status(msg: String) -> void:
	status_label.text = msg
	refresh()

func _on_left(reason: String) -> void:
	status_label.text = reason
	refresh()

func _on_back() -> void:
	var session = game.net()
	if session.in_session:
		session.leave_session()
		refresh()
		return
	game.close_lobby()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_on_back()
		get_viewport().set_input_as_handled()
