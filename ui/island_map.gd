extends Control
# The island map (M during a run): the generator's own grid drawn once (regions, hill shade, rivers and
# lakes, as world/map_terrain.gd draws it), with you, your crew, the places that matter and any pings.
# Up is north (-z), as in world/map_terrain.gd's review map.

const STEP := 2            # draw every other generator cell (320 x 320): plenty on screen, quick to draw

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

func draw_island() -> Image:
	var gen = game.gen
	var n: int = gen.N
	var size: int = n / STEP
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var tints := [Color("8fb04a"), Color("2f5f2a"), Color("3f8a7a"), Color("b0a080"), Color("e0d0a0")]
	for z in range(size):
		for x in range(size):
			var i: int = z*STEP*n+x*STEP
			var c := Color("1d4d7a").lerp(Color("4aa0b0"), clampf(1.0+gen.height[i]/20.0, 0.0, 1.0))
			if gen.coast[i] > 0.0 or gen.height[i] > gen.SEA:
				c = tints[gen.region[i]]
				c = c*clampf(0.75+(gen.height[mini(i+1, n*n-1)]-gen.height[maxi(i-n, 0)])*0.15, 0.4, 1.3)
				c = c.lerp(Color.WHITE, clampf(gen.height[i]/120.0, 0.0, 0.4))
			match int(gen.water_kind[i]):
				1: c = Color("2a6fd0")
				2: c = Color("3aa8a0")
				3: c = Color("3a8ff0")
			img.set_pixel(x, z, c)
	return img

func to_map(p: Vector3) -> Vector2:
	var span: float = game.gen.N*game.gen.CELL
	return frame.position + Vector2((p.x-game.gen.ORIGIN)/span, (p.z-game.gen.ORIGIN)/span)*frame.size

func places() -> Array:
	var out: Array = [["Crash", Vector3.ZERO]]
	var st = game.story
	if st == null:
		return out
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
			var dir := Vector2(facing.x, facing.z).normalized()
			var across := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([at + dir * 11.0, at - dir * 6.0 + across * 6.0, at - dir * 6.0 - across * 6.0]), Color("ffffff"))
		elif not s.away and not s.escaped:
			draw_circle(at, 6.0, Color("e05050") if s.down else Color("7fd0ff"))
			draw_string(font, at + Vector2(8, 5), s.name + (" (down)" if s.down else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("bfe6ff"))
	draw_rect(Rect2(frame.position + Vector2(-10, -40), Vector2(frame.size.x + 20, 30)), Color(0.03, 0.05, 0.05, 0.9))
	draw_string(font, frame.position + Vector2(4, -19), "ISLAND MAP   (up = north)     %s  close" % game.Prefs.key_name("map"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("d8d8d0"))

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()
