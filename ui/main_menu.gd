extends CanvasLayer
# Main menu and loading screen (December 2026). Shown by island._ready when the game runs itself (never
# in tests or capture scripts), before the island is generated:
#   menu      MULTIPLAYER (a panel: your name, Host, or Join by address; net/session.gd), NEW GAME, LOAD GAME (continues the saved
#             expedition; greyed without one), SETTINGS (the pause menu's panel), QUIT
#   loading   after New or Load: the same picture, a progress bar and what is being built (island.stage)
#   then it fades away over the start screen and the music fades out.
# The picture (ui/menu_background.png, 1672x941) is drawn "cover" and gently animated by
# ui/menu_background.gdshader. The buttons sit where the picture's own menu is drawn (ITEM_Y); a dark
# shade covers that drawn menu until a clean picture replaces it.
# Music: "Guitar harmonics with echo" by quatricise (Freesound 882819), CC BY 4.0: credited on screen and in
# audio/CREDITS.md. Keep the credit if the track stays.

signal chosen(choice: String)  # "new", "load", "host" or "join" (the session is already running)

const PICTURE := "res://ui/menu_background.png"
const IMAGE := Vector2(1672, 941)
const ITEM_Y := [380.0, 455.0, 528.0, 602.0, 676.0]  # row centres in picture pixels
const ICON_X := 90.0
const TEXT_X := 153.0
const LINE_END := 392.0
const CREDIT := "Music: \"Guitar harmonics with echo\" by quatricise (freesound.org), CC BY 4.0"

var g  # island.gd
var root := Control.new()
var picture := TextureRect.new()
var picture_mat := ShaderMaterial.new()
var shade := Control.new()
var items: Array[MenuItem] = []
var loading := Control.new()
var heading := Label.new()
var step_label := Label.new()
var percent := Label.new()
var bar := Control.new()
var credit := Label.new()
var fireflies := CPUParticles2D.new()
var spores := CPUParticles2D.new()
var black := ColorRect.new()
var music := AudioStreamPlayer.new()
var click := AudioStreamPlayer.new()
var target := 0.0
var shown := 0.0
var blocks_input := true
var scale_k := 1.0
var origin := Vector2.ZERO

func setup(game, with_buttons: bool) -> void:
	g = game
	layer = 4  # under the settings panel (5), over the game and its HUD
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks on the picture never reach the game
	add_child(root)
	var image := Image.load_from_file(PICTURE)
	picture.texture = ImageTexture.create_from_image(image)
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture_mat.shader = preload("res://ui/menu_background.gdshader")
	picture_mat.set_shader_parameter("dim", 0.0)
	picture_mat.set_shader_parameter("fade", 1.0)
	picture.material = picture_mat
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(picture)
	for p in [fireflies, spores]:
		root.add_child(p)
	setup_particles()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.draw.connect(draw_shade)
	root.add_child(shade)
	# The buttons.
	var save: Dictionary = preload("res://story/expedition.gd").read_save()
	var defs := [
		["MULTIPLAYER", "people", "multiplayer", false, "Host a game or join a friend's"],
		["NEW GAME", "play", "new", false, ""],
		["LOAD GAME", "folder", "load", save.is_empty(), "No saved expedition yet"],
		["SETTINGS", "gear", "settings", false, ""],
		["QUIT", "exit", "quit", false, ""],
	]
	for d in defs:
		var item := MenuItem.new()
		item.label = d[0]
		item.icon_kind = d[1]
		item.action = d[2]
		item.disabled = d[3]
		item.tooltip_text = d[4]
		item.note = ("DAY %d" % int(save.day)) if d[2] == "load" and not save.is_empty() else ("COMING SOON" if d[3] and d[2] == "" else "")
		item.pressed.connect(press.bind(item))
		root.add_child(item)
		items.append(item)
	for i in range(items.size()):
		items[i].focus_neighbor_top = items[(i+items.size()-1) % items.size()].get_path()
		items[i].focus_neighbor_bottom = items[(i+1) % items.size()].get_path()
	build_multiplayer()
	# The loading view, in the same column.
	loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading.modulate.a = 0.0
	root.add_child(loading)
	for l in [heading, step_label, percent]:
		l.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96))
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("shadow_offset_y", 2)
		loading.add_child(l)
	step_label.add_theme_color_override("font_color", Color(0.72, 0.8, 0.86))
	bar.draw.connect(draw_bar)
	loading.add_child(bar)
	credit.text = CREDIT
	credit.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95, 0.42))
	credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(credit)
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(black)
	# Music: the first 13.5 s of the track, looping (audio/music/menu.wav).
	music.stream = g.sound.stream("music/menu", true)
	music.bus = "UI"
	music.volume_db = -40.0
	add_child(music)
	music.play()
	click.stream = g.sound.stream("move/click")
	click.bus = "UI"
	click.volume_db = -12.0
	add_child(click)
	create_tween().tween_property(music, "volume_db", -6.0, 3.0).set_trans(Tween.TRANS_SINE)
	root.resized.connect(layout)
	layout()
	var fade := create_tween()
	fade.tween_property(black, "color:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	if with_buttons:
		for i in range(items.size()):
			var item := items[i]
			item.modulate.a = 0.0
			item.slide = -24.0
			var t := create_tween().set_parallel()
			t.tween_property(item, "modulate:a", 1.0, 0.7).set_delay(0.5+i*0.08)
			t.tween_property(item, "slide", 0.0, 0.9).set_delay(0.5+i*0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		items[1].grab_focus.call_deferred()
	else:
		for item in items:
			item.hide()
		show_loading("RETURNING TO YOUR ISLAND" if g.resume else "GROWING A NEW ISLAND")

# Picture pixels -> screen, matching the TextureRect's "cover" fit.
func at(p: Vector2) -> Vector2:
	return origin+p*scale_k

func layout() -> void:
	var size := root.size
	if size.x < 2.0:
		return
	scale_k = maxf(size.x/IMAGE.x, size.y/IMAGE.y)
	origin = (size-IMAGE*scale_k)*0.5
	var font := roundi(26.0*scale_k)
	for i in range(items.size()):
		var item := items[i]
		item.k = scale_k
		item.position = at(Vector2(40.0, ITEM_Y[i]-37.0))
		item.size = Vector2((LINE_END-40.0+60.0)*scale_k, 74.0*scale_k)
		item.font_size = font
		item.queue_redraw()
	loading.position = at(Vector2(TEXT_X-80.0, 430.0))
	loading.size = Vector2(420.0*scale_k, 200.0*scale_k)
	heading.position = Vector2.ZERO
	heading.add_theme_font_size_override("font_size", roundi(22.0*scale_k))
	step_label.position = Vector2(0, 40.0*scale_k)
	step_label.add_theme_font_size_override("font_size", roundi(17.0*scale_k))
	bar.position = Vector2(0, 86.0*scale_k)
	bar.size = Vector2(300.0*scale_k, 10.0*scale_k)
	percent.position = Vector2(312.0*scale_k, 74.0*scale_k)
	percent.add_theme_font_size_override("font_size", roundi(16.0*scale_k))
	credit.add_theme_font_size_override("font_size", maxi(roundi(12.0*scale_k), 11))
	credit.position = Vector2(18.0*scale_k, size.y-30.0*scale_k)
	fireflies.position = at(Vector2(1050, 640))
	fireflies.emission_rect_extents = Vector2(620, 260)*scale_k
	fireflies.scale_amount_min = 0.5*scale_k
	fireflies.scale_amount_max = 1.1*scale_k
	spores.position = at(Vector2(1440, 650))
	spores.emission_rect_extents = Vector2(240, 70)*scale_k
	spores.scale_amount_min = 0.35*scale_k
	spores.scale_amount_max = 0.7*scale_k
	layout_multiplayer()
	shade.queue_redraw()

func setup_particles() -> void:
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	dot.width = 32
	dot.height = 32
	var soft := Gradient.new()
	soft.set_color(0, Color(1, 1, 1, 1))
	soft.set_color(1, Color(1, 1, 1, 0))
	soft.add_point(0.25, Color(1, 1, 1, 0.55))
	dot.gradient = soft
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for p in [fireflies, spores]:
		p.texture = dot
		p.material = add
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		p.gravity = Vector2.ZERO
		p.direction = Vector2(0, -1)
		p.spread = 180.0
		p.preprocess = 10.0
		p.local_coords = false
	fireflies.amount = 34
	fireflies.lifetime = 9.0
	fireflies.initial_velocity_min = 3.0
	fireflies.initial_velocity_max = 9.0
	fireflies.angular_velocity_min = -20.0
	fireflies.angular_velocity_max = 20.0
	var warm := Gradient.new()
	warm.set_color(0, Color(1.0, 0.9, 0.5, 0.0))
	warm.set_color(1, Color(1.0, 0.9, 0.5, 0.0))
	warm.add_point(0.3, Color(1.0, 0.92, 0.55, 0.85))
	warm.add_point(0.55, Color(0.85, 1.0, 0.5, 0.25))
	warm.add_point(0.75, Color(1.0, 0.92, 0.55, 0.8))
	fireflies.color_ramp = warm
	spores.amount = 12
	spores.lifetime = 7.0
	spores.initial_velocity_min = 2.0
	spores.initial_velocity_max = 5.0
	spores.gravity = Vector2(0, -2.0)
	var cyan := Gradient.new()
	cyan.set_color(0, Color(0.5, 1.0, 1.0, 0.0))
	cyan.set_color(1, Color(0.5, 1.0, 1.0, 0.0))
	cyan.add_point(0.4, Color(0.55, 1.0, 0.95, 0.7))
	spores.color_ramp = cyan

# The separator above the first row. (The shade over the picture's drawn menu is in the picture's shader.)
func draw_shade() -> void:
	# The separator above the first row (the others belong to their rows).
	var y := at(Vector2(0, ITEM_Y[0]-37.0)).y
	if items.size() > 0 and items[0].visible:
		shade.draw_line(Vector2(at(Vector2(TEXT_X, 0)).x, y), Vector2(at(Vector2(LINE_END, 0)).x, y), Color(1, 1, 1, 0.16*items[0].modulate.a), maxf(1.0, scale_k))

func draw_bar() -> void:
	var w := bar.size.x
	var h := maxf(2.0, 3.0*scale_k)
	var y := bar.size.y*0.5
	bar.draw_rect(Rect2(0, y-h*0.5, w, h), Color(1, 1, 1, 0.14))
	bar.draw_rect(Rect2(0, y-h*0.5, w*shown, h), Color(1.0, 0.86, 0.6, 0.9))
	var pulse := 0.6+0.4*sin(Time.get_ticks_msec()*0.004)
	bar.draw_circle(Vector2(w*shown, y), h*2.4, Color(1.0, 0.8, 0.5, 0.25*pulse))
	bar.draw_circle(Vector2(w*shown, y), h*1.1, Color(1.0, 0.92, 0.75, 0.95))

func _process(delta: float) -> void:
	shown = lerpf(shown, target, 1.0-exp(-delta*5.0))
	percent.text = "%d%%" % roundi(shown*100.0)
	bar.queue_redraw()
	shade.queue_redraw()

func press(item: MenuItem) -> void:
	if not blocks_input or item.disabled:
		return
	click.play()
	match item.action:
		"new", "load":
			blocks_input = true
			for i in items:
				i.disabled = true
				create_tween().tween_property(i, "modulate:a", 0.0, 0.5)
			show_loading("GROWING A NEW ISLAND" if item.action == "new" else "RETURNING TO YOUR ISLAND")
			await get_tree().create_timer(0.6).timeout
			for i in items:
				i.hide()
			chosen.emit(item.action)
		"multiplayer":
			open_multiplayer(true)
		"settings":
			g.settings.menu_open = true
		"quit":
			get_tree().quit()

func show_loading(title: String) -> void:
	heading.text = title
	step_label.text = "Preparing..."
	create_tween().tween_property(loading, "modulate:a", 1.0, 0.8).set_delay(0.3)
	create_tween().tween_property(picture_mat, "shader_parameter/dim", 0.12, 1.5)

# From island.stage: share of the build done, and what comes next.
func progress(share: float, text: String) -> void:
	target = clampf(share, target, 1.0)
	step_label.text = text

# The island is ready: fade out over the start screen.
func finish() -> void:
	progress(1.0, "Ready")
	blocks_input = false
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := create_tween().set_parallel()
	for part in [loading, credit, fireflies, spores]:
		t.tween_property(part, "modulate:a", 0.0, 1.0).set_delay(0.5)
	t.tween_property(picture_mat, "shader_parameter/fade", 0.0, 1.4).set_delay(0.6).set_trans(Tween.TRANS_SINE)
	create_tween().tween_property(music, "volume_db", -60.0, 2.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(3.0).timeout
	queue_free()


# --- The multiplayer panel (net/session.gd): your name, then Host, or a friend's address and Join ---

var mp := VBoxContainer.new()
var mp_name := LineEdit.new()
var mp_address := LineEdit.new()
var mp_status := Label.new()
var mp_buttons: Array[Button] = []

func build_multiplayer() -> void:
	mp.visible = false
	mp.modulate.a = 0.0
	mp.add_theme_constant_override("separation", 8)
	root.add_child(mp)
	var remembered: Dictionary = preload("res://net/session.gd").load_config()
	mp_name.text = remembered.name
	mp_name.placeholder_text = "Survivor"
	mp_name.max_length = 20
	mp_address.text = remembered.address
	mp_address.placeholder_text = "e.g. 100.101.102.103"
	for part in [mp_caption("YOUR NAME"), mp_name, mp_button("HOST A GAME", mp_host),
			mp_caption("OR JOIN A FRIEND: THE HOST'S ADDRESS"), mp_address, mp_button("JOIN", mp_join),
			mp_button("BACK", mp_back), mp_status]:
		mp.add_child(part)
	mp_address.text_submitted.connect(func(_t: String) -> void: mp_join())
	mp_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mp_status.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))

func mp_caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.72, 0.8, 0.86))
	return l

func mp_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		click.play()
		on_press.call())
	mp_buttons.append(b)
	return b

func layout_multiplayer() -> void:
	mp.position = at(Vector2(TEXT_X-20.0, ITEM_Y[0]-40.0))
	mp.size = Vector2(380.0*scale_k, 0.0)
	var font := roundi(19.0*scale_k)
	for c in mp.get_children():
		c.add_theme_font_size_override("font_size", font if c is Button or c is LineEdit else roundi(15.0*scale_k))
	for b in mp_buttons:
		b.custom_minimum_size.y = 44.0*scale_k
	for e in [mp_name, mp_address]:
		e.custom_minimum_size.y = 40.0*scale_k

func open_multiplayer(open: bool) -> void:
	for i in items:
		i.visible = not open
		i.disabled = open
	mp.visible = true
	create_tween().tween_property(mp, "modulate:a", 1.0 if open else 0.0, 0.3)
	if not open:
		await get_tree().create_timer(0.3).timeout
		mp.visible = false
		items[0].grab_focus()
	else:
		mp_status.text = ""
		mp_name.grab_focus()

func mp_busy(busy: bool, text: String) -> void:
	mp_status.text = text
	for b in mp_buttons:
		b.disabled = busy
	mp_name.editable = not busy
	mp_address.editable = not busy

func mp_host() -> void:
	preload("res://net/session.gd").save_config(mp_name.text, mp_address.text)
	var problem: String = g.session.host(mp_name.text)
	if problem != "":
		mp_status.text = problem
		return
	mp_start("host", "HOSTING A NEW ISLAND")

func mp_join() -> void:
	if mp_buttons[1].disabled:
		return
	preload("res://net/session.gd").save_config(mp_name.text, mp_address.text)
	mp_busy(true, "Connecting to %s..." % mp_address.text.strip_edges())
	var problem: String = await g.session.join(mp_address.text, mp_name.text)
	if problem != "":
		mp_busy(false, problem)
		return
	mp_start("join", "JOINING %s'S ISLAND" % str(g.session.names.get(1, "THE HOST")).to_upper())

func mp_back() -> void:
	open_multiplayer(false)

func mp_start(choice: String, title: String) -> void:
	mp_busy(true, "")
	create_tween().tween_property(mp, "modulate:a", 0.0, 0.5)
	show_loading(title)
	await get_tree().create_timer(0.6).timeout
	mp.hide()
	chosen.emit(choice)


# One menu row: icon, label, separator line under it; hover or focus lights it and slides it a little.
class MenuItem extends Button:
	var label := ""
	var icon_kind := ""
	var action := ""
	var note := ""
	var k := 1.0
	var font_size := 24
	var slide := 0.0:
		set(v):
			slide = v
			queue_redraw()
	var lit := 0.0:
		set(v):
			lit = v
			queue_redraw()

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		mouse_entered.connect(func() -> void: if not disabled: grab_focus())
		focus_entered.connect(func() -> void: create_tween().tween_property(self, "lit", 1.0, 0.18))
		focus_exited.connect(func() -> void: create_tween().tween_property(self, "lit", 0.0, 0.3))

	func _draw() -> void:
		var row := size.y
		var base := Color(0.86, 0.9, 0.95, 0.42 if disabled else 1.0)
		var bright := Color(1.0, 0.96, 0.88, 1.0)
		var colour := base.lerp(bright, lit*0.8)
		var shift := slide+6.0*k*lit
		var text_x := (153.0-40.0)*k+shift
		var line_end := (392.0-40.0)*k
		# Highlight band and a small warm marker.
		if lit > 0.01:
			var band := Rect2(text_x-24.0*k, 6.0*k, line_end-text_x+60.0*k, row-12.0*k)
			draw_polygon(PackedVector2Array([band.position, Vector2(band.end.x, band.position.y), band.end, Vector2(band.position.x, band.end.y)]),
				PackedColorArray([Color(1, 0.9, 0.7, 0.12*lit), Color(1, 0.9, 0.7, 0.0), Color(1, 0.9, 0.7, 0.0), Color(1, 0.9, 0.7, 0.12*lit)]))
			draw_rect(Rect2(text_x-26.0*k, row*0.5-13.0*k, 2.5*k, 26.0*k), Color(1.0, 0.82, 0.52, 0.9*lit))
		draw_icon(Vector2((90.0-40.0)*k+shift*0.5, row*0.5), 15.0*k, colour)
		var font := get_theme_default_font()
		var ascent := font.get_ascent(font_size)
		draw_string(font, Vector2(text_x, row*0.5+ascent*0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
		if note != "" and (lit > 0.01 or action == "load"):
			var small := roundi(font_size*0.55)
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, Vector2(text_x+w+14.0*k, row*0.5+ascent*0.2), note, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(colour, 0.65 if action == "load" else 0.8*lit))
		draw_line(Vector2((153.0-40.0)*k, row-0.5), Vector2(line_end, row-0.5), Color(1, 1, 1, 0.16), maxf(1.0, k))

	func draw_icon(c: Vector2, r: float, col: Color) -> void:
		match icon_kind:
			"play":
				draw_colored_polygon(PackedVector2Array([c+Vector2(-r*0.7, -r), c+Vector2(r*0.95, 0), c+Vector2(-r*0.7, r)]), col)
			"people":
				draw_circle(c+Vector2(-r*0.42, -r*0.42), r*0.36, Color(col, col.a*0.75))
				draw_circle(c+Vector2(r*0.45, -r*0.42), r*0.36, Color(col, col.a*0.75))
				draw_circle(c+Vector2(0, -r*0.28), r*0.42, col)
				draw_colored_polygon(arc(c+Vector2(-r*0.55, r*0.75), r*0.62), Color(col, col.a*0.75))
				draw_colored_polygon(arc(c+Vector2(r*0.58, r*0.75), r*0.62), Color(col, col.a*0.75))
				draw_colored_polygon(arc(c+Vector2(0, r*0.9), r*0.78), col)
			"folder":
				draw_colored_polygon(PackedVector2Array([c+Vector2(-r, -r*0.75), c+Vector2(-r*0.25, -r*0.75), c+Vector2(-r*0.05, -r*0.5), c+Vector2(r, -r*0.5),
					c+Vector2(r, r*0.8), c+Vector2(-r, r*0.8)]), col)
			"gear":
				var teeth := PackedVector2Array()
				for i in range(32):
					var a := i*TAU/32.0
					var rr := r*(1.0 if (i/2) % 2 == 0 else 0.78)
					teeth.append(c+Vector2(cos(a), sin(a))*rr)
				draw_colored_polygon(teeth, col)
				draw_circle(c, r*0.34, Color(0.05, 0.08, 0.11, 1.0))
			"exit":
				var w := maxf(1.5, r*0.16)
				draw_polyline(PackedVector2Array([c+Vector2(r*0.25, -r*0.45), c+Vector2(r*0.25, -r), c+Vector2(-r*0.85, -r), c+Vector2(-r*0.85, r), c+Vector2(r*0.25, r), c+Vector2(r*0.25, r*0.45)]), col, w)
				draw_line(c+Vector2(-r*0.25, 0), c+Vector2(r, 0), col, w)
				draw_colored_polygon(PackedVector2Array([c+Vector2(r*1.12, 0), c+Vector2(r*0.62, -r*0.42), c+Vector2(r*0.62, r*0.42)]), col)

	func arc(c: Vector2, r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in range(13):
			var a := PI+i*PI/12.0
			pts.append(c+Vector2(cos(a), sin(a)*0.85)*r)
		return pts
