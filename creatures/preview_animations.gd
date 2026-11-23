extends SceneTree
# Renders pose sheets: each row is one animation, five moments across it, three-quarter view.
# Needs a window:
#   ../../work/godot/Godot_v4.5.1-stable_win64.exe --path . --windowed --resolution 1800x900 --script creatures/preview_animations.gd

const LAYOUT := {"Hollow": [1.45, 2.75], "Veilcap": [1.9, 3.0], "Thornback": [2.3, 3.45]}  # column gap, row height
const ROWS_PER_SHEET := 6
const COLUMNS := 5

var sheets: Array = []
var stage: Node3D
var frame := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://creatures/previews"))
	for creature in LAYOUT:
		var library: AnimationLibrary = load("res://creatures/" + creature + "_anims.res")
		var names := library.get_animation_list()
		for start in range(0, names.size(), ROWS_PER_SHEET):
			sheets.append([creature, names.slice(start, start + ROWS_PER_SHEET), start / ROWS_PER_SHEET + 1])
	next_sheet()

func next_sheet() -> void:
	if stage != null:
		stage.queue_free()
	stage = Node3D.new()
	root.add_child(stage)
	var sheet: Array = sheets.pop_front()
	stage.set_meta("file", build(sheet[0], sheet[1], sheet[2]))
	frame = 0

func _process(_delta: float) -> bool:
	frame += 1
	if frame < 12:
		return false
	var file: String = stage.get_meta("file")
	print(file, " ", error_string(root.get_texture().get_image().save_png("res://creatures/previews/" + file)))
	if sheets.is_empty():
		return true
	next_sheet()
	return false

func build(creature: String, clips: Array, part: int) -> String:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.17, 0.18, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.57, 0.6)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.1
	key.rotation = Vector3(deg_to_rad(-40), deg_to_rad(210), 0)
	stage.add_child(key)
	var scene: PackedScene = load("res://creatures/" + creature + ".scn")
	var library: AnimationLibrary = load("res://creatures/" + creature + "_anims.res")
	var gap: float = LAYOUT[creature][0]
	var row_h: float = LAYOUT[creature][1]
	for r in range(clips.size()):
		var clip: String = clips[r]
		var length := library.get_animation(clip).length
		var y := -r * row_h
		var label := Label3D.new()
		label.text = clip
		label.font_size = 96
		label.pixel_size = 0.004 * row_h
		label.position = Vector3(gap * 0.9, y + row_h * 0.45, 0)
		label.rotation.y = PI
		label.modulate = Color(0.9, 0.9, 0.85)
		stage.add_child(label)
		for c in range(COLUMNS):
			var body: Node3D = scene.instantiate()
			body.position = Vector3(-c * gap, y, 0)
			body.rotation.y = -0.65
			stage.add_child(body)
			var player := AnimationPlayer.new()
			body.add_child(player)
			player.add_animation_library("", library)
			player.play(clip)
			player.seek(length * c / (COLUMNS - 1) * 0.999, true)
			player.pause()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var left := gap * 1.8
	var right := -(COLUMNS - 1) * gap - gap * 0.6
	var top := row_h * 0.95
	var bottom := -(clips.size() - 1) * row_h - 0.1
	camera.size = maxf(top - bottom, (left - right) / (16.0 / 9.0))
	camera.position = Vector3((left + right) * 0.5, (top + bottom) * 0.5, -12)
	camera.rotation.y = PI
	stage.add_child(camera)
	camera.make_current()
	return "%s-poses-%d.png" % [creature.to_lower(), part]
