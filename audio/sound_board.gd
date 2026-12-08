extends SceneTree
# Sound board (sound pass): listen to every sound in the game in one window. Open with Sound-Board.cmd.
#   Footsteps   each surface as a short walk, run or crouch at the game's pace
#   Movement    one random take per click (bushes, wading, splash, landing, climbing...)
#   Ambience    the looping beds: click to start or stop each, several can play together
#   One-shots   birds, creaks, thunder
# Uses world/sound.gd's own loading, so it plays exactly the files and variations the game uses.

const Sound := preload("res://world/sound.gd")
var s: Node
var beds := {}
var walker: Timer
var walk_left := 0
var walk_set := ""
var walk_db := 0.0
var voice := 0
var voices: Array[AudioStreamPlayer] = []
var status := Label.new()

func _initialize() -> void:
	Sound.ensure_buses()
	s = Sound.new()
	root.add_child(s)
	s.set_process(false)
	for i in range(6):
		var v := AudioStreamPlayer.new()
		v.bus = "Effects"
		root.add_child(v)
		voices.append(v)
	walker = Timer.new()
	root.add_child(walker)
	walker.timeout.connect(walk_step)
	build()

func build() -> void:
	root.title = "Lowlight Island: sound board"
	var bg := ColorRect.new()
	bg.color = Color("1b2124")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 24
	scroll.offset_top = 16
	scroll.offset_right = -24
	scroll.offset_bottom = -16
	root.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	scroll.add_child(col)
	status.text = "Click a button to listen. All sounds are CC0 (audio/CREDITS.md)."
	col.add_child(status)

	heading(col, "Footsteps (each plays 6 steps)")
	for name in s.SURFACES:
		var line := row(col, name)
		var path: String = s.SURFACES[name][0]
		button(line, "walk", func() -> void: walk(path, 0.43, 0.0))
		button(line, "run", func() -> void: walk("steps/rock_run" if name == "rock" else path, 0.31, 4.0))
		button(line, "crouch", func() -> void: walk(path, 0.62, -9.0))

	heading(col, "Movement (one random take per click)")
	var flow := HFlowContainer.new()
	col.add_child(flow)
	for path in ["move/bush", "move/wade", "move/splash", "move/land_rock", "move/cloth", "move/climb", "move/gasp", "move/click", "steps/leaves"]:
		button(flow, path.get_file(), func() -> void: once(path, 0.0))

	heading(col, "Ambience beds (click to start / stop; they mix)")
	flow = HFlowContainer.new()
	col.add_child(flow)
	var loops := {}
	for name in s.BEDS:
		loops[name] = s.BEDS[name][0]
	loops["breath"] = "move/breath"
	loops["river"] = "amb/river"
	loops["stream"] = "amb/stream"
	loops["waterfall"] = "amb/waterfall"
	for name in loops:
		var b := Button.new()
		b.text = name
		b.toggle_mode = true
		b.toggled.connect(func(on: bool) -> void: toggle_bed(name, loops[name], on))
		flow.add_child(b)
	var stop := Button.new()
	stop.text = "stop all"
	stop.pressed.connect(func() -> void:
		for b in flow.get_children():
			if b is Button and b.toggle_mode:
				b.button_pressed = false)
	flow.add_child(stop)

	heading(col, "One-shots")
	flow = HFlowContainer.new()
	col.add_child(flow)
	for path in ["amb/birds", "amb/creak", "amb/thunder"]:
		button(flow, path.get_file(), func() -> void: once(path, 0.0))

func heading(col: Control, text: String) -> void:
	var l := Label.new()
	l.text = "\n" + text
	l.add_theme_font_size_override("font_size", 20)
	col.add_child(l)

func row(col: Control, text: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	col.add_child(line)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(110, 0)
	line.add_child(l)
	return line

func button(parent: Control, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)

func once(path: String, db: float) -> void:
	var set_ = s.sound_set(path, 1.06, 2.0)
	if set_.streams_count == 0:
		status.text = "missing: " + path
		return
	var v := voices[voice]
	voice = (voice+1) % voices.size()
	v.stream = set_
	v.volume_db = db
	v.play()
	status.text = "%s (%d takes)" % [path, set_.streams_count]

func walk(path: String, interval: float, db: float) -> void:
	walk_set = path
	walk_db = db
	walk_left = 6
	walker.wait_time = interval
	walker.start()
	walk_step()

func walk_step() -> void:
	if walk_left <= 0:
		walker.stop()
		return
	walk_left -= 1
	once(walk_set, walk_db)

func toggle_bed(name: String, path: String, on: bool) -> void:
	if not beds.has(name):
		var p := AudioStreamPlayer.new()
		p.stream = s.stream(path, true)
		p.bus = "Ambience"
		root.add_child(p)
		beds[name] = p
	var p: AudioStreamPlayer = beds[name]
	if p.stream == null:
		status.text = "missing: " + path
		return
	if on:
		p.play()
		status.text = "%s: %s (%.0f s loop)" % [name, path, p.stream.get_length()]
	else:
		p.stop()
