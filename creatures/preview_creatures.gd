extends SceneTree
# Renders review images of the creature scenes into res://creatures/previews/.
# Needs a window (not --headless):
#   ../../work/godot/Godot_v4.5.1-stable_win64.exe --path . --windowed --resolution 1800x900 --script creatures/preview_creatures.gd

const CREATURES := ["Hollow", "Veilcap", "Thornback"]
const SPACING := {"Hollow": 1.3, "Veilcap": 1.75, "Thornback": 2.0}
const HALF_WIDTH := {"Hollow": 0.45, "Veilcap": 0.75, "Thornback": 0.9}
const VIEW_HEIGHT := {"Hollow": 2.75, "Veilcap": 2.85, "Thornback": 3.3}

var shots: Array[Callable] = []
var stage: Node3D
var frame := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://creatures/previews"))
	for creature in CREATURES:
		shots.append(turnaround.bind(creature))
	shots.append(lineup.bind(false))
	shots.append(lineup.bind(true))
	next_shot()

func next_shot() -> void:
	if stage != null:
		stage.queue_free()
	stage = Node3D.new()
	root.add_child(stage)
	var shot: Callable = shots.pop_front()
	stage.set_meta("file", shot.call())
	frame = 0

func _process(_delta: float) -> bool:
	frame += 1
	if frame < 12:
		return false
	var file: String = stage.get_meta("file")
	var err := root.get_texture().get_image().save_png("res://creatures/previews/" + file)
	print(file, " ", error_string(err))
	if shots.is_empty():
		return true
	next_shot()
	return false

func environment(night: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.07) if night else Color(0.17, 0.18, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.32, 0.5) if night else Color(0.55, 0.57, 0.6)
	env.ambient_light_energy = 0.35 if night else 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	var key := DirectionalLight3D.new()
	key.light_color = Color(0.6, 0.7, 1.0) if night else Color(1.0, 0.97, 0.92)
	key.light_energy = 0.55 if night else 1.1
	key.shadow_enabled = true
	key.rotation = Vector3(deg_to_rad(-38), deg_to_rad(205), 0)
	stage.add_child(key)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(40, 40)
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.06, 0.07) if night else Color(0.24, 0.25, 0.26)
	mat.roughness = 1.0
	ground.material_override = mat
	stage.add_child(ground)

func place(creature: String, pos: Vector3, yaw: float, glow: float) -> void:
	var scene: PackedScene = load("res://creatures/" + creature + ".scn")
	var body: Node3D = scene.instantiate()
	body.position = pos
	body.rotation.y = yaw
	stage.add_child(body)
	var mesh: MeshInstance3D = body.get_node("Skeleton/Body")
	var mat := mesh.material_override.duplicate() as ShaderMaterial
	mat.set_shader_parameter("glow", glow)
	mesh.material_override = mat

func human(pos: Vector3) -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.25
	capsule.height = 1.8
	var person := MeshInstance3D.new()
	person.mesh = capsule
	person.position = pos + Vector3.UP * 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.36, 0.42)
	person.material_override = mat
	stage.add_child(person)

# Front, side and back views on one sheet, with a 1.8 m person for scale. The camera looks along +Z,
# so a creature at yaw 0 (facing -Z) shows its front.
func turnaround(creature: String) -> String:
	environment(false)
	var gap: float = SPACING[creature]
	place(creature, Vector3(gap, 0, 0), 0.0, 0.0)
	place(creature, Vector3(0, 0, 0), -PI * 0.5, 0.0)
	place(creature, Vector3(-gap, 0, 0), PI, 0.0)
	var half: float = HALF_WIDTH[creature]
	var person_x := -gap - half - 0.55
	human(Vector3(person_x, 0, 0))
	var left := gap + half + 0.15
	var right := person_x - 0.45
	var aspect := 16.0 / 9.0
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(VIEW_HEIGHT[creature], (left - right) / aspect)
	camera.position = Vector3((left + right) * 0.5, camera.size * 0.5 - 0.08, -12)
	camera.rotation.y = PI
	stage.add_child(camera)
	camera.make_current()
	return creature.to_lower() + "-turnaround.png"

# All three together from a three-quarter view, by day or by moonlight with their glow on.
func lineup(night: bool) -> String:
	environment(night)
	place("Hollow", Vector3(1.9, 0, 0), 0.25, 1.0 if night else 0.0)
	place("Veilcap", Vector3(0, 0, 0.3), 0.1, 1.0 if night else 0.0)
	place("Thornback", Vector3(-2.3, 0, 0.1), -0.2, 1.0 if night else 0.0)
	human(Vector3(3.5, 0, 0.4))
	var camera := Camera3D.new()
	camera.fov = 34
	stage.add_child(camera)
	camera.look_at_from_position(Vector3(1.6, 1.9, -8.6), Vector3(0.0, 1.35, 0.0))
	camera.make_current()
	return "lineup-night.png" if night else "lineup-day.png"
