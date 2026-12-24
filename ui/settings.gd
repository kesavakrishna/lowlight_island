extends CanvasLayer
# Settings and pause menu (water update, phase 0). Esc releases the mouse and shows this panel; clicking
# outside it or on Resume goes back to the game. Settings persist in user://settings.cfg.
#   Quality presets   Low / Medium / High / Ultra. Medium is the target: 60 fps at 1080p on a GTX 1650.
#   Mouse sensitivity, master volume, full screen, frame-rate display (also F3).
# Later phases of the water update add their own detail (waves, reflections, ripples, reefs) to PRESETS.

const PATH := "user://settings.cfg"
const PRESET_NAMES := ["Low", "Medium", "High", "Ultra"]
# msaa: Viewport.MSAA_*, scale: 3D render scale (FSR below 1), shadow: directional atlas size,
# shadow_reach: how far the sun and moon cast shadows (m), lod: mesh LOD threshold (higher = coarser),
# far: where trees hand over to the merged far forest (m), grass: how far real grass reaches (m),
# ssao / ssil: screen-space ambient occlusion and indirect light.
# v8 turned MSAA off: its edge samples fall just outside leaf triangles, where the vertex colours are
# extrapolated, and converting a negative colour gave invalid values (bright green specks at night).
# Cohesion pass (owner: smooth, steady edges): colours are clamped before conversion
# (world/nature.gdshaderinc), so MSAA is back from Medium up, with the leaf and grass cut-outs smoothed across
# its samples (alpha to coverage). FXAA blurred the whole frame and could not steady thin leaves; Low keeps it.
const PRESETS := {
	"Low": {"msaa": 0, "fxaa": true, "scale": 0.77, "shadow": 2048, "shadow_reach": 70.0, "soft": 0, "lod": 2.0, "far": 90.0, "grass": 30.0, "plants": 0.65, "ssao": false, "ssil": false,
		"ssr": 0, "sea_grid": 110, "ripple_res": 128, "caustics": false, "shafts": false, "splits": 2, "fog_volume": 32},
	"Medium": {"msaa": 1, "scale": 1.0, "shadow": 2048, "shadow_reach": 100.0, "soft": 1, "lod": 1.0, "far": 120.0, "grass": 40.0, "plants": 0.8, "ssao": true, "ssil": false,
		"ssr": 10, "sea_grid": 170, "ripple_res": 256, "caustics": true, "shafts": true, "splits": 2, "fog_volume": 48},
	"High": {"msaa": 1, "scale": 1.0, "shadow": 4096, "shadow_reach": 170.0, "soft": 2, "lod": 1.0, "far": 170.0, "grass": 65.0, "ssao": true, "ssil": false,
		"ssr": 20, "sea_grid": 220, "ripple_res": 256, "caustics": true, "shafts": true, "splits": 4, "fog_volume": 64},
	"Ultra": {"msaa": 2, "scale": 1.0, "shadow": 8192, "shadow_reach": 240.0, "soft": 3, "lod": 0.75, "far": 220.0, "grass": 85.0, "ssao": true, "ssil": true,
		"ssr": 32, "sea_grid": 256, "ripple_res": 512, "caustics": true, "shafts": true, "splits": 4, "fog_volume": 96},
}

var g  # island.gd
var preset := "Medium"
var sensitivity := 1.0           # x the base turn rate
var volume := 0.8                # 0..1
var mix := {"Effects": 1.0, "Ambience": 0.8, "Creatures": 1.0}  # sound pass: per-bus levels (world/sound.gd buses), 0..1
var fullscreen := true
var show_fps := false
var head_bob := 1.0               # player/arms.gd: head bob, landing dip and lean (0 turns them off)
var menu_open := false            # opened from the main menu (ui/main_menu.gd) before the island exists

var panel := PanelContainer.new()
var fps_label := Label.new()
var preset_buttons := {}
var sensitivity_slider := HSlider.new()
var volume_slider := HSlider.new()
var fullscreen_box := CheckBox.new()
var fps_box := CheckBox.new()

func setup(game) -> void:
	g = game
	layer = 5
	load_settings()
	build_ui()
	apply()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	preset = str(cfg.get_value("video", "preset", preset))
	if not PRESETS.has(preset):
		preset = "Medium"
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	show_fps = bool(cfg.get_value("video", "show_fps", show_fps))
	sensitivity = clampf(float(cfg.get_value("input", "sensitivity", sensitivity)), 0.2, 3.0)
	volume = clampf(float(cfg.get_value("audio", "volume", volume)), 0.0, 1.0)
	head_bob = clampf(float(cfg.get_value("input", "head_bob", head_bob)), 0.0, 1.0)
	for bus in mix:
		mix[bus] = clampf(float(cfg.get_value("audio", bus.to_lower(), mix[bus])), 0.0, 1.0)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "preset", preset)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("input", "head_bob", head_bob)
	cfg.set_value("audio", "volume", volume)
	for bus in mix:
		cfg.set_value("audio", bus.to_lower(), mix[bus])
	cfg.save(PATH)

# Apply everything that can change at run time. (The window mode is left alone when headless.)
func apply() -> void:
	var p: Dictionary = PRESETS[preset]
	var view: Viewport = g.get_viewport()
	view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][p.msaa]
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p.get("fxaa", false) else Viewport.SCREEN_SPACE_AA_DISABLED  # cheaper than MSAA over dense foliage
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if p.scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = p.scale
	view.mesh_lod_threshold = p.lod
	RenderingServer.directional_shadow_atlas_set_size(p.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][p.soft])
	RenderingServer.sub_surface_scattering_set_quality([RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW,
		RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH][p.soft])  # light sinking into skin
	g.sun.directional_shadow_max_distance = p.shadow_reach
	g.moon.directional_shadow_max_distance = p.shadow_reach*0.9
	g.set_shadow_reach(p.shadow_reach)  # speed pass: the shadow-only trees reach with it
	# v9: four shadow cascades on High and Ultra, two on Medium and Low (about 5 fps in the forest); the
	# volumetric light shafts at a resolution per preset.
	g.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if p.get("splits", 2) == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	RenderingServer.environment_set_volumetric_fog_volume_size(p.get("fog_volume", 64), 64)
	g.atmosphere.ssao_enabled = p.ssao
	g.atmosphere.ssil_enabled = p.ssil
	g.set_far_distance(p.far)  # world update: where trees hand over to the far forest
	g.set_plant_detail(p.get("plants", 1.0))  # speed pass: ground-plant reach
	g.grass_layer.set_reach(p.grass)  # and how far real grass reaches before the ground carries on in grass colour
	# World update: SSAO at half resolution and low quality on Medium, full on High and Ultra. (Volumetric
	# fog was tried for sun shafts: it darkened the far sea seen through the water and cost too much.)
	var fine: bool = p.ssil or p.shadow_reach > 120.0
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if fine else RenderingServer.ENV_SSAO_QUALITY_LOW,
		not fine, 0.5, 2, 50.0, 300.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	preload("res://world/sound.gd").ensure_buses()
	for bus in mix:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), linear_to_db(maxf(mix[bus], 0.0001)))
	if g.water != null:
		g.water.apply_quality(p)
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.window_get_mode()
		var full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if full != fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	fps_label.visible = show_fps
	for name_key in preset_buttons:
		preset_buttons[name_key].button_pressed = name_key == preset

func set_preset(name_key: String) -> void:
	preset = name_key
	apply()
	save_settings()

func turn_rate() -> float:
	return 0.0023*sensitivity

func toggle_fps() -> void:
	show_fps = not show_fps
	fps_box.button_pressed = show_fps
	apply()
	save_settings()

func toggle_fullscreen() -> void:
	fullscreen = not fullscreen
	fullscreen_box.button_pressed = fullscreen
	apply()
	save_settings()

func _process(_delta: float) -> void:
	if show_fps:
		fps_label.text = "%d FPS  %s" % [Engine.get_frames_per_second(), preset]
	panel.visible = menu_open or (g.started and not g.ended and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)

func row(parent: Control, text: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	parent.add_child(line)
	var tag := Label.new()
	tag.text = text
	tag.custom_minimum_size = Vector2(150, 0)
	line.add_child(tag)
	return line

func build_ui() -> void:
	add_child(fps_label)
	fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fps_label.offset_left = -220
	fps_label.offset_right = -20
	fps_label.offset_top = 16
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.add_theme_constant_override("outline_size", 6)
	fps_label.add_theme_color_override("font_outline_color", Color("192021"))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(520, 0)
	panel.offset_left = -260
	panel.offset_right = 260
	panel.offset_top = -190
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.1, 0.93)
	style.border_color = Color("6f8a8c")
	style.set_border_width_all(2)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	var quality := row(column, "Quality")
	var group := ButtonGroup.new()
	for name_key in PRESET_NAMES:
		var button := Button.new()
		button.text = name_key
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(set_preset.bind(name_key))
		quality.add_child(button)
		preset_buttons[name_key] = button
	var mouse := row(column, "Mouse sensitivity")
	sensitivity_slider.min_value = 0.2
	sensitivity_slider.max_value = 3.0
	sensitivity_slider.step = 0.05
	sensitivity_slider.value = sensitivity
	sensitivity_slider.custom_minimum_size = Vector2(250, 0)
	sensitivity_slider.value_changed.connect(func(v: float) -> void:
		sensitivity = v
		save_settings())
	mouse.add_child(sensitivity_slider)
	var bob_line := row(column, "Head bob")
	var bob_slider := HSlider.new()
	bob_slider.min_value = 0.0
	bob_slider.max_value = 1.0
	bob_slider.step = 0.05
	bob_slider.value = head_bob
	bob_slider.custom_minimum_size = Vector2(250, 0)
	bob_slider.value_changed.connect(func(v: float) -> void:
		head_bob = v
		save_settings())
	bob_line.add_child(bob_slider)
	var sound := row(column, "Volume")
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05
	volume_slider.value = volume
	volume_slider.custom_minimum_size = Vector2(250, 0)
	volume_slider.value_changed.connect(func(v: float) -> void:
		volume = v
		apply()
		save_settings())
	sound.add_child(volume_slider)
	for bus in mix:
		var line := row(column, "  " + bus)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = mix[bus]
		slider.custom_minimum_size = Vector2(250, 0)
		slider.value_changed.connect(func(v: float) -> void:
			mix[bus] = v
			apply()
			save_settings())
		line.add_child(slider)
	var screen := row(column, "Display")
	fullscreen_box.text = "Full screen (F11)"
	fullscreen_box.button_pressed = fullscreen
	fullscreen_box.pressed.connect(toggle_fullscreen)
	screen.add_child(fullscreen_box)
	fps_box.text = "Show FPS (F3)"
	fps_box.button_pressed = show_fps
	fps_box.pressed.connect(toggle_fps)
	screen.add_child(fps_box)
	# How to play and Controls (ui/menus.gd) open over this panel once the island is built.
	for page in [["How to play (H)", "help"], ["Controls, keys, captions and hints (O)", "options"]]:
		var b := Button.new()
		b.text = page[0]
		var which: String = page[1]
		b.pressed.connect(func() -> void:
			if g.menus != null:
				g.menus.open(which))
		column.add_child(b)
	var resume := Button.new()
	resume.text = "Resume (or click outside)"
	resume.pressed.connect(func() -> void:
		if menu_open:
			menu_open = false  # back to the main menu
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	column.add_child(resume)
	var quit := Button.new()
	quit.text = "Quit game"
	quit.pressed.connect(func() -> void: get_tree().quit())
	column.add_child(quit)
	panel.hide()
