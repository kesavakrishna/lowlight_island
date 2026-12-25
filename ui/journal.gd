extends Control
# The pages you find, each on its own old paper in its writer's hand. J opens and closes it; the left and right arrow
# keys turn the pages. The keeper's hand is our own font (ui/fonts/Keeper.ttf); the other writers bend it their way.

const Hud := preload("res://ui/hud.gd")
const HAND := preload("res://ui/fonts/Keeper.ttf")
const PAPER := preload("res://ui/paper_page.webp")
const INK := Color("2a2226")
const SECOND_INK := Color("4a2a20")
const PAPER_SIZE := Vector2(546, 634)
const TEXT_WIDTH := 432.0
# Who wrote it: how far they lean, how wide and how heavy their letters are.
const WRITERS := {"keeper": [0.0, 1.0, 0.0], "printer": [-0.16, 1.14, 0.35], "careful": [-0.06, 0.94, -0.25], "shaky": [0.14, 1.06, 0.2]}

var pages: Array = []          # expedition.PAGES, in the order you found them
var shown := 0
var note := ""                 # small print at the very bottom
var fonts := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for who in WRITERS:
		var font := FontVariation.new()
		font.base_font = HAND
		font.variation_transform = Transform2D(Vector2(WRITERS[who][1], 0), Vector2(WRITERS[who][0], 1), Vector2.ZERO)
		font.variation_embolden = WRITERS[who][2]
		fonts[who] = font
	hide()

func open(found: Array, page: int, small_print: String) -> void:
	pages = found
	shown = clampi(page, 0, maxi(found.size()-1, 0))
	note = small_print
	show()
	queue_redraw()

func turn(by: int) -> void:
	var before := shown
	shown = clampi(shown+by, 0, maxi(pages.size()-1, 0))
	if shown != before:
		queue_redraw()

# How high the page's writing comes out in letters of this size.
func height(pieces: Array, letter: int) -> float:
	var total := 0.0
	for piece in pieces:
		total += fonts[piece[0]].get_multiline_string_size(piece[1], HORIZONTAL_ALIGNMENT_LEFT, TEXT_WIDTH, letter).y+letter*0.9
	return total

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.014, 0.018, 0.62))
	var page: Array = pages[shown] if not pages.is_empty() else ["", "", [["keeper", "No pages yet."]]]
	var middle := size*0.5-Vector2(0, 26)
	draw_set_transform(middle, -0.012 if shown%2 == 0 else 0.009, Vector2.ONE)   # nobody lays a page down straight
	draw_texture_rect(PAPER, Rect2(-PAPER_SIZE*0.5, PAPER_SIZE), false, Color(0.86, 0.84, 0.82))
	var letter := 30
	while letter > 17 and height(page[2], letter) > PAPER_SIZE.y-120.0:   # long pages are written smaller
		letter -= 1
	var y := -PAPER_SIZE.y*0.5+58.0+letter
	for i in page[2].size():
		var font: Font = fonts[page[2][i][0]]
		draw_multiline_string(font, Vector2(-TEXT_WIDTH*0.5+i*14.0, y), page[2][i][1], HORIZONTAL_ALIGNMENT_LEFT, TEXT_WIDTH-i*14.0, letter, -1, INK if i == 0 else SECOND_INK)
		y += font.get_multiline_string_size(page[2][i][1], HORIZONTAL_ALIGNMENT_LEFT, TEXT_WIDTH-i*14.0, letter).y+letter*0.9
	draw_set_transform(Vector2.ZERO)
	under(size.y-58.0, page[0], 17, Hud.BONE)
	under(size.y-37.0, page[1], 14, Hud.DIM)
	var keys := "%s closes it" % Hud.Prefs.key_name("journal")
	if pages.size() > 1:
		keys = "Page %d of %d     Left and right arrows turn the page     %s" % [shown+1, pages.size(), keys]
	under(size.y-14.0, keys if note == "" else keys+"     "+note, 12, Color(Hud.DIM, 0.7))

func under(y: float, words: String, letter: int, colour: Color) -> void:
	draw_string(Hud.PLAIN, Vector2(0, y), words, HORIZONTAL_ALIGNMENT_CENTER, size.x, letter, colour)
