extends SceneTree
# Your own body (player/own_body.gd): it stands under the camera with its feet on the ground, does what you do, keeps
# time with the footsteps you hear, throws a shadow in every light but your own, and gets out of the way when a creature
# has you.

const Survivor := preload("res://player/survivor_body.gd")
var game
var you
var failures := 0

func _initialize() -> void:
	call_deferred("check")

func report(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1

func steps(seconds: float) -> void:
	for i in roundi(seconds*60.0):
		game.step_world(1.0/60.0)
		await physics_frame

func place(at: Vector3) -> void:
	game.player.position = at
	game.player.velocity = Vector3.ZERO
	game.climb_path.clear()
	game.perch = null
	game.water.swimming = false

func neck_behind_eyes() -> float:
	var away: Vector3 = game.camera.global_position - you.skeleton.to_global(you.bone_place("neck").origin)
	return Vector2(away.x, away.z).length()

# How far the ankles are above the ground under them, the higher and the lower one.
func ankles() -> Array:
	var heights := []
	for end in ["_R", "_L"]:
		var at: Vector3 = you.skeleton.to_global(you.bone_place("foot"+end).origin)
		heights.append(at.y-game.ground_surface_height(at))
	return [heights.max(), heights.min()]

func check() -> void:
	load("res://story/expedition.gd").save_path = "user://test_body_save.json"
	load("res://story/expedition.gd").lore_path = "user://test_body_lore.json"
	game = load("res://island.tscn").instantiate()
	game.world_seed = 1057
	root.add_child(game)
	await physics_frame
	game.population.enabled = false
	game.test_invisible = true
	game.started = true
	you = game.own_body
	var start: Vector3 = game.player.position

	await steps(1.0)
	report(you.visible and you.clip == "idle", "you have a body (%s)" % you.clip)
	report(absf(neck_behind_eyes()-you.EYES) < 0.06, "its neck is just behind the camera (%.2f m)" % neck_behind_eyes())
	var feet := ankles()
	report(feet[0] < 0.17 and feet[1] > 0.04, "both feet on the ground (ankles %.2f and %.2f m up)" % feet)
	report(you.body.material_override.shader.resource_path.ends_with("own_body.gdshader") and you.body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the body you see has no head or arms and throws no shadow")
	var shade: MeshInstance3D = you.shade
	report(shade.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and shade.skeleton == you.body.skeleton, "a whole one throws your shadow")
	report(shade.layers & game.sun.shadow_caster_mask != 0 and shade.layers & game.props.LAMP_BLOCKER != 0, "the sun, the moon and the lamps see it")
	report(shade.layers & game.light.shadow_caster_mask == 0 and you.body.layers & game.light.light_cull_mask == 0, "your own flashlight shines past you")

	# Walking: your foot comes down when you hear the step.
	var off := 0.0
	var heard := 0
	var before: float = game.sound.stride_left
	game.scripted_move = Vector3(0, 0, -1)
	for i in 240:
		game.step_world(1.0/60.0)
		await physics_frame
		var now: float = game.sound.stride_left
		if now > before+0.3 and i > 60 and you.clip == "walk":
			heard += 1
			off = maxf(off, absf(wrapf((you.through()-0.25)*2.0, -0.5, 0.5)))
		before = now
	game.scripted_move = Vector3.ZERO
	report(heard > 2 and off < 0.2, "your feet land with the steps you hear (%d steps, at most %.2f of a step off)" % [heard, off])

	# What you do, it does.
	place(start)
	game.crouched = true
	await steps(0.6)
	report(you.clip == "crouch", "crouched (%s)" % you.clip)
	game.prone = true
	await steps(0.6)
	report(you.clip == "prone", "lying down (%s)" % you.clip)
	game.crouched = false
	game.prone = false
	await steps(0.6)
	game.jump_requested = true
	await steps(0.2)
	report(you.clip == "air", "in the air (%s)" % you.clip)
	await steps(1.0)
	report(you.clip == "idle", "and down again (%s)" % you.clip)
	var sea: Vector3 = game.water.lagoon_center+game.water.lagoon_out*40.0
	place(Vector3(sea.x, game.water.surface_at(sea)-1.25, sea.z))
	await steps(0.8)
	report(you.clip == "tread", "in deep water (%s)" % you.clip)

	# Out of the way.
	place(start)
	await steps(0.5)
	game.camera.fov = 20.0
	you.step(0.02)
	report(not you.visible, "not in the binoculars")
	game.camera.fov = 76.0
	you.step(0.02)
	report(you.visible, "back afterwards")
	game.kill_creature = game.creature
	you.step(0.02)
	report(not you.visible, "gone when a creature has you")
	print("own body checks: %d failed" % failures)
	quit(1 if failures > 0 else 0)
