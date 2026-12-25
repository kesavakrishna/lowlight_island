extends Control
# The How to play card (H on the title or while the mouse is free) and the Options panel (O): mouse, view,
# brightness, captions, hints and key bindings. One overlay shows either page.

const Prefs := preload("res://ui/prefs.gd")

var game                           # island.gd
var page := ""
var panel := PanelContainer.new()
var body := VBoxContainer.new()
var waiting_for := ""              # action being rebound (next key press)
var bind_buttons := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.05, 0.05, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -390
	panel.offset_right = 390
	panel.offset_top = -320
	panel.offset_bottom = 320
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	hide()

func open(which: String) -> void:
	page = which
	for child in body.get_children():
		child.queue_free()
	bind_buttons.clear()
	waiting_for = ""
	if which == "help":
		build_help()
	else:
		build_options()
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	hide()
	page = ""
	waiting_for = ""

func heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", preload("res://ui/fonts/Aileron-Light.ttf"))
	l.add_theme_font_size_override("font_size", 28)
	body.add_child(l)

func para(text: String, size := 16) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 720
	l.add_theme_font_size_override("font_size", size)
	body.add_child(l)

func build_help() -> void:
	var k := func(id: String) -> String: return Prefs.key_name(id)
	heading("How to play")
	para("You crashed on an island that hunts at night. The creatures go by sight, light and sound, and you can't fight them: you hide. Crouch (%s) in bushes, tall grass or thick leaves up a tree, keep your flashlight (%s) off when they're near, and don't run past them." % [k.call("crouch"), k.call("light")])
	para("Watch the place itself. Lamps falter when something is close. When it hunts you, they go out one by one, the mist closes in and doors slam. When they burn again, it has lost you. Crows fly up when anything comes near them, you included, and everything hears it: crouch to slip past. A flock that goes up somewhere else means something is there.")
	para("Search the wreck, then the keeper's cabin. Find the Power Core, the Lens and the Fuel, fit them at the lighthouse and light the lamp. Hold the lighthouse through the night it draws, and board the ship at dawn. Days repeat; there's no deadline.")
	para("The ones who hid here before you left things that help. A lantern (%s) steadies you, but it is seen from far away. Nothing sees through the smoke of a smoke pot (%s). Bitter herbs (%s) hide your smell. And below the weather station hangs a cable that you could ride, if you had its pulley." % [k.call("lantern"), k.call("smoke"), k.call("herbs")])
	para("Hold %s to see where to go, what you carry and every key. %s opens the map, %s the pages you have found." % [k.call("status"), k.call("map"), k.call("journal")])
	para("With friends, a creature that catches you knocks you down instead of ending the run. A teammate holds %s beside you to help you up. %s marks a spot or a creature for the crew, and the right mouse button shoves a creature off someone." % [k.call("use"), k.call("ping")])
	heading("Keys")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	body.add_child(grid)
	var rows: Array = Prefs.ACTIONS.map(func(a: Array) -> Array: return [Prefs.key_name(a[0]), a[1]])
	rows.append_array([["Right mouse", "Shove"], ["Esc", "Free the mouse (alone: pause)"], ["F11", "Full screen"], ["O", "Options"]])
	for row in rows:
		for i in 2:
			var l := Label.new()
			l.text = row[i]
			l.custom_minimum_size.x = 250 if i == 1 else 96
			l.add_theme_font_size_override("font_size", 15)
			l.modulate.a = 1.0 if i == 0 else 0.75
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if i == 0 else HORIZONTAL_ALIGNMENT_LEFT
			grid.add_child(l)
	var close_button := Button.new()
	close_button.text = "Close (Esc)"
	close_button.pressed.connect(close)
	body.add_child(close_button)

func slider(label: String, lo: float, hi: float, step: float, value: float, apply: Callable) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 220
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size.x = 300
	var shown := Label.new()
	shown.text = str(snappedf(value, step))
	s.value_changed.connect(func(v: float) -> void:
		shown.text = str(snappedf(v, step))
		apply.call(v)
		Prefs.save()
		game.apply_prefs())
	row.add_child(s)
	row.add_child(shown)
	body.add_child(row)

func toggle(label: String, value: bool, apply: Callable) -> void:
	var c := CheckBox.new()
	c.text = label
	c.button_pressed = value
	c.toggled.connect(func(on: bool) -> void:
		apply.call(on)
		Prefs.save()
		game.apply_prefs())
	body.add_child(c)

func build_options() -> void:
	Prefs.ensure()
	heading("Controls")
	para("Mouse sensitivity, graphics, volume and head bob are in the pause menu (Esc).", 15)
	toggle("Invert mouse up/down", Prefs.invert_y, func(on: bool) -> void: Prefs.invert_y = on)
	slider("Field of view", 60.0, 100.0, 1.0, Prefs.fov, func(v: float) -> void: Prefs.fov = v)
	slider("Brightness", 0.6, 1.8, 0.05, Prefs.brightness, func(v: float) -> void: Prefs.brightness = v)
	toggle("Captions for howls (with direction)", Prefs.captions, func(on: bool) -> void: Prefs.captions = on)
	toggle("First-time hints", Prefs.hints, func(on: bool) -> void: Prefs.hints = on)
	var reset_hints := Button.new()
	reset_hints.text = "Show every hint again"
	reset_hints.pressed.connect(func() -> void:
		Prefs.hints_seen = {}
		Prefs.save())
	body.add_child(reset_hints)
	heading("Keys (click one, then press the new key)")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	body.add_child(grid)
	for a in Prefs.ACTIONS:
		var l := Label.new()
		l.text = a[1]
		l.custom_minimum_size.x = 190
		grid.add_child(l)
		var b := Button.new()
		b.custom_minimum_size.x = 150
		b.text = Prefs.key_name(a[0])
		var id: String = a[0]
		b.pressed.connect(func() -> void:
			waiting_for = id
			b.text = "press a key...")
		grid.add_child(b)
		bind_buttons[id] = b
	var row := HBoxContainer.new()
	body.add_child(row)
	var defaults := Button.new()
	defaults.text = "Default keys"
	defaults.pressed.connect(func() -> void:
		Prefs.reset_keys()
		open("options"))
	row.add_child(defaults)
	var close_button := Button.new()
	close_button.text = "Close (Esc)"
	close_button.pressed.connect(close)
	row.add_child(close_button)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if waiting_for != "":
			if event.keycode != KEY_ESCAPE:
				Prefs.rebind(waiting_for, event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
			var keep := waiting_for
			waiting_for = ""
			for id in bind_buttons:
				bind_buttons[id].text = Prefs.key_name(id)
			if bind_buttons.has(keep):
				bind_buttons[keep].release_focus()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE or (page == "help" and event.keycode == KEY_H) or (page == "options" and event.keycode == KEY_O):
			close()
			get_viewport().set_input_as_handled()
