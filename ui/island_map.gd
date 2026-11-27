extends Control
# The island map (M during a run). A top-down picture of the island drawn once from the terrain, with you,
# your crew, the places that matter for the current mode, and any pings. North (up) is the island's long axis,
# the way the crash faces inland.

const U0 := -350.0
const U1 := 1150.0
const V0 := -750.0
const V1 := 750.0
const SIZE := 200          # pixels per side of the drawn island

var game                   # island.gd
var picture: ImageTexture
var frame := Rect2()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func toggle() -> void:
	visible = not visible
	if visible and picture == null:
		picture = ImageTexture.create_from_image(draw_island())
	queue_redraw()

# Sample the island once: sea, marsh, forest and height shading.
func draw_island() -> Image:
	var g = game
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var p: Vector3 = to_world(Vector2(x + 0.5, y + 0.5) / SIZE)
			var color := Color("1d3a4f")
			if g.coast_depth(p) > 0.0:
				var h: float = g.elevation(p)
				color = Color("6f7a4c").lerp(Color("b9b59a"), clampf(h / 90.0, 0.0, 1.0))
				if g.forest_field(p) > g.forest_cut:
					color = Color("2f4a2a").lerp(Color("5d6b48"), clampf(h / 120.0, 0.0, 1.0))
				if g.swamp_weight(p) > 0.44 or g.freshwater_distance(p) < 0.0:
					color = Color("3d6b70")
				color = color.darkened(0.25 * clampf(g.ground_grade(p) - 0.5, 0.0, 1.0))
			img.set_pixel(x, y, color)
	return img

# Map space (0..1, up = along the axis) to the world and back.
func to_world(m: Vector2) -> Vector3:
	var u := lerpf(U1, U0, m.y)
	var v := lerpf(V0, V1, m.x)
	return game.axis * u + game.side * v

func to_map(p: Vector3) -> Vector2:
	var u: float = p.dot(game.axis)
	var v: float = p.dot(game.side)
	return frame.position + Vector2(inverse_lerp(V0, V1, v), inverse_lerp(U1, U0, u)) * frame.size

func places() -> Array:
	var g = game
	var out: Array = [["Crash", Vector3.ZERO]]
	if g.story == null:
		if g.battery.visible:
			out.append(["Battery", g.battery.position])
		out.append_array([["Radio", g.radio], ["Dock", g.dock], ["Cave", g.cave], ["Treehouse", g.tree]])
	else:
		var st = g.story
		out.append_array([["Lighthouse", st.lighthouse], ["Fisherman's hut", st.hut], ["Gorge camp", st.camp]])
		if st.pages.has(1) or st.pages.has(0):
			out.append(["Keeper's cabin", st.cabin])
		if st.pages.has(1):
			out.append_array([["Old mine", st.cell_center(st.mine_cells.back())], ["Flooded lab", st.lab], ["Weather station", st.station]])
	return out

func _draw() -> void:
	if picture == null:
		return
	var view := get_viewport_rect().size
	var side := minf(view.x, view.y) * 0.76
	frame = Rect2((view - Vector2(side, side)) * 0.5 + Vector2(0, 24), Vector2(side, side))
	draw_rect(frame.grow(10.0), Color(0.03, 0.05, 0.05, 0.9))
	draw_texture_rect(picture, frame, false)
	var font := ThemeDB.fallback_font
	var taken: Array[Rect2] = []   # label boxes already drawn: nearby places stack their names instead of overlapping
	for place in places():
		var at := to_map(place[1])
		draw_circle(at, 5.0, Color("f2e3b6"))
		var box := Rect2(at + Vector2(8, -10), Vector2(font.get_string_size(place[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x, 18))
		var moved := true
		while moved:
			moved = false
			for other in taken:
				if other.intersects(box):
					box.position.y = other.end.y + 1.0
					moved = true
		taken.append(box)
		if box.position.y > at.y:
			draw_line(at, box.position + Vector2(-2, 9), Color(0.95, 0.89, 0.71, 0.6), 1.0)
		draw_string(font, box.position + Vector2(0, 14), place[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("f2e3b6"))
	for ping in game.pings:
		var at := to_map(ping[0])
		draw_circle(at, 6.0, Color("ff7a4a"))
		draw_string(font, at + Vector2(8, 5), ping[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ff9a72"))
	for s in game.survivors:
		var at := to_map(s.position)
		if s.local:
			var facing: Vector3 = -game.player.global_transform.basis.z
			var dir := Vector2(facing.dot(game.side), -facing.dot(game.axis)).normalized()
			var across := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([at + dir * 11.0, at - dir * 6.0 + across * 6.0, at - dir * 6.0 - across * 6.0]), Color("ffffff"))
		elif not s.away and not s.escaped:
			draw_circle(at, 6.0, Color("e05050") if s.down else Color("7fd0ff"))
			draw_string(font, at + Vector2(8, 5), s.name + (" (down)" if s.down else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("bfe6ff"))
	draw_rect(Rect2(frame.position + Vector2(-10, -40), Vector2(frame.size.x + 20, 30)), Color(0.03, 0.05, 0.05, 0.9))
	draw_string(font, frame.position + Vector2(4, -19), "ISLAND MAP   (up = inland from the crash)     %s  close" % game.Prefs.key_name("map"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("d8d8d0"))

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()
