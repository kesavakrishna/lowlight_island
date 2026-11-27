extends Control
# Playtest tools (ported from the dev branch):
#   * A report of every run, written when it ends to user://runs/<date>_<seed>.json: seed and mode, outcome,
#     a timeline of the key moments, and how the player played (distance, time crouched, flashlight, downs...).
#   * The results screen asks "What would you do differently next time?" and saves the answer in that report.
#   * F8 at any time: a quick note, saved to user://feedback.log with the time, seed and position.
# Headless runs (tests, bots) write nothing unless launched with --reports.

var game                         # island.gd
var timeline: Array = []         # [clock, text]
var stats := {"metres_walked": 0.0, "seconds_crouched": 0.0, "seconds_flashlight": 0.0, "seconds_sprinting": 0.0,
	"downs": 0, "revives_given": 0, "shoves": 0, "pings": 0, "notes": 0}
var notes: Array = []
var started_at := 0
var report_path := ""
var last_pos := Vector3.ZERO
var question := VBoxContainer.new()
var ask := Label.new()
var answer := LineEdit.new()
var note_box := LineEdit.new()
var enabled := true

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	enabled = DisplayServer.get_name() != "headless" or OS.get_cmdline_user_args().has("--reports")
	started_at = int(Time.get_unix_time_from_system())
	# The question under the results.
	question.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	question.offset_left = -330
	question.offset_right = 330
	question.offset_top = -210
	question.offset_bottom = -90
	ask.text = "What would you do differently next time?"
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ask.add_theme_font_size_override("font_size", 18)
	question.add_child(ask)
	answer.placeholder_text = "e.g. wait out the night in the cave, carry the battery along the river"
	answer.text_submitted.connect(func(_t: String) -> void: save_answer())
	question.add_child(answer)
	var save := Button.new()
	save.text = "Save answer with this run's report"
	save.pressed.connect(save_answer)
	question.add_child(save)
	add_child(question)
	question.hide()
	# F8 note box.
	note_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	note_box.offset_left = -330
	note_box.offset_right = 330
	note_box.offset_top = -64
	note_box.offset_bottom = -30
	note_box.placeholder_text = "Quick note for the developers (Enter to save, Esc to cancel)"
	note_box.text_submitted.connect(save_note)
	add_child(note_box)
	note_box.hide()

func moment(text: String) -> void:
	timeline.append([snappedf(game.time, 0.1), text])

# Called every game step while the run is on.
func track(delta: float) -> void:
	var p: Vector3 = game.player.position
	if game.player.is_on_floor():
		stats.metres_walked += Vector2(p.x - last_pos.x, p.z - last_pos.z).length()
	last_pos = p
	if game.crouched:
		stats.seconds_crouched += delta
	if game.light.visible:
		stats.seconds_flashlight += delta
	if game.me.noisy:
		stats.seconds_sprinting += delta

func open_note() -> void:
	note_box.text = ""
	note_box.show()
	note_box.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func save_note(text: String) -> void:
	note_box.hide()
	if text.strip_edges() == "":
		return
	var p: Vector3 = game.player.position
	var line := "[%s] seed=%d mode=%s clock=%.0f at=(%.0f, %.0f, %.0f): %s" % [Time.get_datetime_string_from_system(), game.world_seed,
		"expedition" if game.story != null else "rescue", game.time, p.x, p.y, p.z, text.strip_edges()]
	notes.append(line)
	stats.notes += 1
	if enabled:
		var file := FileAccess.open("user://feedback.log", FileAccess.READ_WRITE if FileAccess.file_exists("user://feedback.log") else FileAccess.WRITE)
		if file != null:
			file.seek_end()
			file.store_line(line)
	if not game.ended:
		game.show_message("Note saved. Thank you.", 2.0)

func _input(event: InputEvent) -> void:
	if note_box.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		note_box.hide()
		get_viewport().set_input_as_handled()

# The run ended: write the report and ask the question.
func finished(won: bool, reason: String) -> void:
	moment(("Escaped: " if won else "Run ended: ") + reason.get_slice("\n", 0))
	write_report(won, reason)
	question.show()
	ask.text = "What would you do differently next time?"
	answer.text = ""
	answer.show()

func write_report(won: bool, reason: String) -> void:
	if not enabled:
		return
	DirAccess.make_dir_recursive_absolute("user://runs")
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	report_path = "user://runs/%s_%d.json" % [stamp, game.world_seed]
	var crew: Array = []
	for s in game.survivors:
		crew.append({"name": s.name, "you": s.local, "escaped": s.escaped, "down": s.down, "lost_connection": s.away})
	var creatures := {}
	for c in game.population.list:
		creatures[c.kind] = int(creatures.get(c.kind, 0)) + 1
	var data := {"game": "Lowlight Island", "seed": game.world_seed, "mode": "expedition" if game.story != null else "rescue",
		"co_op": game.coop != null, "won": won, "reason": reason, "clock": snappedf(game.time, 0.1),
		"real_seconds": int(Time.get_unix_time_from_system()) - started_at, "crew": crew, "timeline": timeline,
		"stats": stats, "creatures": creatures, "notes": notes, "answer": ""}
	if game.story != null:
		data["day"] = game.story.day
		data["pages"] = game.story.pages.size()
		data["parts_fitted"] = game.story.installed.size()
		data["island_alert"] = snappedf(game.story.threats.alert, 0.01)
	if game.population.has_method("memory_report"):
		data["creature_memory"] = game.population.memory_report()
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "  "))

func save_answer() -> void:
	var text := answer.text.strip_edges()
	if text == "":
		return
	answer.release_focus()
	answer.hide()
	ask.text = "Saved with this run's report. Thank you."
	if enabled and report_path != "" and FileAccess.file_exists(report_path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(report_path))
		if data is Dictionary:
			data["answer"] = text
			var file := FileAccess.open(report_path, FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify(data, "  "))
