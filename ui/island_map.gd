extends Control
# The island map (M during a run): the generator's own grid drawn in ink on old paper (island_map.gdshader), with you,
# your crew, the places that matter and any pings written on it. Up is north (-z), as in world/map_terrain.gd's review map.

const Hud := preload("res://ui/hud.gd")
const KEEPER := preload("res://ui/fonts/Keeper.ttf")
const PAPER := preload("res://ui/paper_chart.webp")
const INK := Color("241d22")
const RED := Color("7c2018")
const MARGIN := 0.055      # bare paper round the drawing (a share of the sheet)

var game                   # island.gd
var chart := TextureRect.new()
var writing := Control.new()
var view := Rect2()        # the part of the generator's grid on the paper, 0..1
var hand := FontVariation.new()   # the keeper's hand, pressing harder

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	writing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for part in [chart, writing]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(part)
	writing.draw.connect(write_places)
	hand.base_font = KEEPER
	hand.variation_embolden = 0.5
	hide()

func toggle() -> void:
	visible = not visible
	if visible and chart.texture == null:
		draw_chart()

# Hand the generator's grid to the shader, which does the drawing.
func draw_chart() -> void:
	var gen = game.gen
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://ui/island_map.gdshader")
	ink.set_shader_parameter("paper", PAPER)
	ink.set_shader_parameter("heights", grid_picture(gen.height.to_byte_array(), Image.FORMAT_RF))
	ink.set_shader_parameter("coast", grid_picture(gen.coast.to_byte_array(), Image.FORMAT_RF))
	ink.set_shader_parameter("regions", grid_picture(gen.region, Image.FORMAT_R8))
	ink.set_shader_parameter("waters", grid_picture(gen.water_kind, Image.FORMAT_R8))
	# The whole island with a strip of sea round it, square.
	var low := Vector2(gen.N, gen.N)
	var high := Vector2.ZERO
	for z in range(0, gen.N, 4):
		for x in range(0, gen.N, 4):
			if gen.coast[z*gen.N+x] > 0.0:
				low = low.min(Vector2(x, z))
				high = high.max(Vector2(x, z))
	var side := maxf(high.x-low.x, high.y-low.y)+44.0
	view = Rect2(((low+high-Vector2(side, side))*0.5)/gen.N, Vector2(side, side)/gen.N)
	ink.set_shader_parameter("view", Vector4(view.position.x, view.position.y, view.size.x, view.size.y))
	ink.set_shader_parameter("margin", MARGIN)
	chart.material = ink
	chart.texture = PAPER
	chart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE

func grid_picture(data: PackedByteArray, format: Image.Format) -> ImageTexture:
	var picture := Image.create_from_data(game.gen.N, game.gen.N, false, format, data)
	if format == Image.FORMAT_RF:
		picture.convert(Image.FORMAT_RH)
	return ImageTexture.create_from_image(picture)

func to_map(p: Vector3) -> Vector2:
	var span: float = game.gen.N*game.gen.CELL
	var on := (Vector2(p.x-game.gen.ORIGIN, p.z-game.gen.ORIGIN)/span-view.position)/view.size
	return chart.position+chart.size*(Vector2(MARGIN, MARGIN)+on*(1.0-2.0*MARGIN))

func places() -> Array:
	var out: Array = [["The crash", Vector3.ZERO]]
	var st = game.story
	if st == null:
		return out
	out.append_array([["Lighthouse", st.lighthouse], ["Fisherman's hut", st.hut], ["Gorge camp", st.camp]])
	if st.pages.has(1) or st.pages.has(0):
		out.append(["Keeper's cabin", st.cabin])
	if st.pages.has(1):
		out.append_array([["Old mine", st.cell_center(st.mine_cells.back())], ["Flooded lab", st.lab], ["Weather station", st.station]])
	return out

func _process(_delta: float) -> void:
	if not visible:
		return
	var side := minf(size.x, size.y)*0.93
	chart.size = Vector2(side, side)
	chart.position = ((size-chart.size)*0.5).round()
	queue_redraw()
	writing.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.014, 0.018, 0.62))

# Words in pencil, with a little bare paper round them so that they can be read over the drawing.
func pencil(at: Vector2, words: String, letter := 23, colour := INK) -> void:
	writing.draw_string_outline(hand, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, 6, Color(0.69, 0.6, 0.45, 0.5))
	writing.draw_string(hand, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, colour)

func cross(at: Vector2, reach: float, colour: Color) -> void:
	writing.draw_line(at+Vector2(-reach, -reach*0.8), at+Vector2(reach, reach), colour, 1.8, true)
	writing.draw_line(at+Vector2(reach*0.9, -reach), at+Vector2(-reach, reach*0.8), colour, 1.8, true)

func write_places() -> void:
	if chart.texture == null:
		return
	var taken: Array[Rect2] = []   # names already written: nearby places stack theirs instead of writing over each other
	for place in places():
		var at := to_map(place[1])
		cross(at, 5.0, INK)
		var box := Rect2(at+Vector2(10, -13), Vector2(hand.get_string_size(place[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x, 22))
		if box.end.x > chart.position.x+chart.size.x*(1.0-MARGIN*0.6):
			box.position.x = at.x-10.0-box.size.x     # no room to the right: write it on the left
		var moved := true
		while moved:
			moved = false
			for other in taken:
				if other.intersects(box):
					box.position.y = other.end.y+1.0
					moved = true
		taken.append(box)
		if box.position.y > at.y:
			writing.draw_line(at, box.position+Vector2(-2, 11), Color(INK, 0.6), 1.0, true)
		pencil(box.position+Vector2(0, 17), place[0])
	for ping in game.pings:
		var at := to_map(ping[0])
		writing.draw_arc(at, 8.0, 0.3, TAU+0.1, 24, RED, 1.8, true)
		pencil(at+Vector2(12, 6), ping[1], 22, RED)
	for s in game.survivors:
		var at := to_map(s.position)
		if s.local:
			var facing: Vector3 = -game.player.global_transform.basis.z
			var dir := Vector2(facing.x, facing.z).normalized()
			var across := Vector2(-dir.y, dir.x)
			writing.draw_colored_polygon(PackedVector2Array([at+dir*12.0, at-dir*7.0+across*6.5, at-dir*3.0, at-dir*7.0-across*6.5]), RED)
		elif not s.away and not s.escaped:
			writing.draw_circle(at, 5.0, RED if s.down else Color("20384a"))
			pencil(at+Vector2(9, 6), s.name+(" (down)" if s.down else ""), 22, RED if s.down else Color("20384a"))
	# North, and how to put it away.
	var north := chart.position+chart.size*Vector2(0.905, 0.12)
	writing.draw_line(north+Vector2(0, 26), north+Vector2(1, -16), INK, 1.8, true)
	writing.draw_polyline(PackedVector2Array([north+Vector2(-7, -5), north+Vector2(1, -18), north+Vector2(8, -4)]), INK, 1.8, true)
	pencil(north+Vector2(-7, -24), "N", 24)
	var words := "%s puts it away" % game.Prefs.key_name("map")
	writing.draw_string(Hud.PLAIN, Vector2(chart.position.x+chart.size.x+22.0, size.y-34.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Hud.DIM)
