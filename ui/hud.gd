extends Control
# What you see on the screen while you play. Nothing stays there that you don't need right now (Kesav, 24 December
# 2026), so that you keep looking into the dark:
#   the middle     a small dot, and what you can do with the thing in front of you
#   the bottom     what is happening to you: out of breath, hurt, hidden, held by roots
#   bottom right   what you just picked up or used, for a few seconds
#   top left       what to do next, for a few seconds whenever it changes
#   Tab (hold)     all the rest: where to go, the time, what you carry, the sky, your crew and the keys
# The big words in the middle are island.show_message(), drawn by Notice below.

const Prefs := preload("res://ui/prefs.gd")
const LIGHT := preload("res://ui/fonts/Aileron-Light.ttf")
const PLAIN := preload("res://ui/fonts/Aileron-Regular.ttf")
const BOLD := preload("res://ui/fonts/Aileron-SemiBold.ttf")
const BONE := Color("e8e1d0")     # ordinary words
const DIM := Color("a8a293")      # small print
const ALARM := Color("e47a5a")    # this can kill you
const BREATH := Color("9fc4c4")
const GOAL_SHOWS := 9.0           # seconds
const CHANGE_SHOWS := 4.5
const NAMES := {"planks": "plank", "decoys": "decoy", "flares": "flare", "bandages": "bandage", "glow sticks": "glow stick",
	"smoke pots": "smoke pot", "bunches of herbs": "bunch of herbs"}

var g                             # island.gd
var line := ""                    # a plain line top left, for viewers such as the forest walk
var rows: Array = []              # what you can do: [action id, words]
var troubles: Array = []          # what is happening to you: [words, urgent, action id or ""]
var gauges := {}                  # name -> [how full, colour, how visible]
var stock := {}                   # what you carry
var changes := {}                 # the things that just changed -> seconds left on the screen
var goal := ""
var goal_time := 0.0
var status := 0.0                 # the Tab view: 0 away, 1 all there

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

# It steps aside for a page, the map and the menus.
func _process(_delta: float) -> void:
	if g != null and g.menus != null:
		visible = not (g.settings.panel.visible or g.menus.visible or g.island_map.visible or (g.story != null and g.story.journal.visible))

# Once a game step: work out what there is to say.
func step(delta: float) -> void:
	rows = things_to_do()
	troubles = what_is_happening()
	watch_gauges(delta)
	watch_stock(delta)
	var next: String = g.story.goal() if g.story != null else ""
	if next != goal:
		goal = next
		goal_time = GOAL_SHOWS
	goal_time = maxf(goal_time-delta, 0.0)
	status = move_toward(status, 1.0 if Prefs.pressed("status") else 0.0, delta*7.0)
	queue_redraw()

func things_to_do() -> Array:
	var out: Array = []
	var key: String = g.action()
	if key == "place_screen":
		return [["use", "Stand the screen here"], ["rotate", "Turn it"], ["screen", "Put it away"]]
	if key != "":
		out.append(["use", g.action_label(key)])
	if g.platform_spot() != null:
		out.append(["platform", "Build a platform (2 planks)"])
	if g.perch != null and g.climb_path.is_empty():
		if g.near_trunk() and g.perch.higher != null:
			out.append(["climb", "Climb higher"])
		elif not g.near_trunk():
			out.append(["", "Go back to the trunk to climb"])
	return out

# The worst first.
func what_is_happening() -> Array:
	var out: Array = []
	if g.test_invisible:
		out.append(["INVISIBLE (TEST). F9 to turn it off", true, ""])
	if g.me.down:
		out.append(["You're down. Lie still: a teammate can help you up", true, ""])
	if g.coop != null:
		for s in g.survivors:
			if s.down and not s.local:
				out.append(["%s is down, %s" % [s.name, way_to(s.position)], true, ""])
	if g.story != null:
		for words in g.story.warnings():
			out.append([words, true, ""])
	if g.snare_time > 0.0:
		out.append(["Roots are holding your legs", true, ""])
	if g.spore_time > 0.0:
		out.append(["Spores cling to you and glow. Water washes them off", true, ""])
	if g.story != null and g.story.injured:
		out.append(["You're hurt and can't run", true, "bandage" if g.story.bandages > 0 else ""])
	if g.carrying:
		out.append(["The fuel can is heavy. You can't run or climb", false, ""])
	if g.prone:
		out.append(["Lying flat", false, "prone"])
	if g.hidden():
		out.append(["Hidden", false, ""])
	return out

# Thin lines that only show while they matter.
func watch_gauges(delta: float) -> void:
	var now := {}
	if g.stamina < 99.0:
		now["stamina"] = [g.stamina/100.0, ALARM if g.stamina < 15.0 else BONE]
	if g.story != null:
		if g.story.breath < 0.99:
			now["breath"] = [g.story.breath, ALARM if g.story.breath < 0.25 else BREATH]
		if g.story.prying:
			now["Prying the locker open"] = [g.story.pry_progress/g.story.PRY_TIME, BONE]
	if g.coop != null and g.coop.revive_target != null:
		now["Helping %s up" % g.coop.revive_target.name] = [g.coop.revive_time/g.coop.REVIVE_TIME, BONE]
	for id in now:
		gauges[id] = [now[id][0], now[id][1], move_toward(gauges[id][2] if gauges.has(id) else 0.0, 1.0, delta*6.0)]
	for id in gauges.keys():
		if not now.has(id):
			gauges[id][2] -= delta*2.0
			if gauges[id][2] <= 0.0:
				gauges.erase(id)

func watch_stock(delta: float) -> void:
	var now := {"planks": g.wood, "decoys": g.decoys}
	if g.story != null:
		now.merge({"flares": g.story.flares, "bandages": g.story.bandages, "glow sticks": g.story.glowsticks,
			"smoke pots": g.story.gear.smokepots, "bunches of herbs": g.story.gear.herbs})
	for id in now:
		if stock.has(id) and stock[id] != now[id]:
			changes[id] = CHANGE_SHOWS
	stock = now
	for id in changes.keys():
		changes[id] -= delta
		if changes[id] <= 0.0:
			changes.erase(id)

func counted(id: String) -> String:
	return "%d %s" % [stock[id], NAMES[id] if stock[id] == 1 else id]

# "120 m, behind you to the left"
func way_to(at: Vector3) -> String:
	return "%d m, %s" % [roundi(Vector2(at.x-g.player.position.x, at.z-g.player.position.z).length()), g.bearing_words(at)]

func clock_words() -> String:
	var t: float = g.time
	var dark: bool = t < g.FIRST_DAWN or t >= g.DAY
	var until: float = (g.FIRST_DAWN if t < g.FIRST_DAWN else (g.DAY if t < g.DAY else g.NIGHT-2.0))-t
	var minutes: float = until/g.EXPEDITION_PACE/60.0
	var how_long := "in less than a minute" if minutes < 0.9 else ("in about a minute" if minutes < 1.5 else "in about %d minutes" % roundi(minutes))
	var now := "Night" if dark else ("Dusk" if t > g.DAY-28.0 else "Day")
	return "%s. The sun %s %s." % [now, "comes up" if dark else "goes down", how_long]

func nerve_words() -> String:
	if g.nerve > 0.75: return "Your hands are steady."
	if g.nerve > 0.5: return "You keep looking behind you."
	if g.nerve > 0.25: return "Your hands won't stop shaking."
	return "You can't trust your own eyes."

# ---- drawing ------------------------------------------------------------------------------------

func _draw() -> void:
	if line != "":
		write(Vector2(24, 34), line, 16)
	if g == null or not g.started or g.ended:
		return
	if status > 0.0:
		draw_status()
	if status < 1.0:
		draw_middle(1.0-status)
		draw_goal(1.0-status)
		draw_changes(1.0-status)
	draw_bottom(1.0)

# Words with a soft dark edge: they have to be read over bright sand as well as in the dark.
func write(at: Vector2, words: String, letter := 17, colour := BONE, font: Font = PLAIN) -> float:
	draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, 6, Color(0.01, 0.015, 0.02, 0.5*colour.a))
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, colour)
	return width(words, letter, font)

func width(words: String, letter := 17, font: Font = PLAIN) -> float:
	return font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, letter).x

# A key in its little frame.
func write_key(at: Vector2, action: String, colour := BONE, letter := 13) -> float:
	var key := Prefs.key_name(action).to_upper()
	var box := Rect2(at.x, at.y-letter-1.0, maxf(width(key, letter, BOLD)+11.0, letter+9.0), letter+8.0)
	draw_rect(box.grow(1.0), Color(0.01, 0.015, 0.02, 0.45*colour.a))
	draw_rect(box, Color(colour, 0.55*colour.a), false, 1.0)
	draw_string(BOLD, Vector2(box.position.x, at.y+1.0), key, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, letter, colour)
	return box.size.x

func draw_middle(seen: float) -> void:
	var middle := size*0.5
	draw_circle(middle, 3.0, Color(0, 0, 0, 0.3*seen))
	draw_circle(middle, 1.7, Color(BONE, (0.35 if rows.is_empty() else 0.95)*seen))
	var y := middle.y+44.0
	for row in rows:
		var colour := Color(BONE, 0.95*seen)
		var key_wide: float = maxf(width(Prefs.key_name(row[0]).to_upper(), 13, BOLD)+11.0, 22.0)+9.0 if row[0] != "" else 0.0
		var x: float = middle.x-(key_wide+width(row[1]))*0.5
		if row[0] != "":
			write_key(Vector2(x, y), row[0], colour)
		write(Vector2(x+key_wide, y), row[1], 17, colour)
		y += 28.0

func draw_bottom(seen: float) -> void:
	var y := size.y-46.0
	for id in gauges:
		var share: float = clampf(gauges[id][0], 0.0, 1.0)
		var colour := Color(gauges[id][1], gauges[id][2]*seen)
		var box := Rect2(size.x*0.5-95.0, y, 190.0, 2.0)
		draw_rect(box.grow(1.0), Color(0, 0, 0, 0.35*colour.a))
		draw_rect(box, Color(colour, 0.16*colour.a))
		draw_rect(Rect2(size.x*0.5-95.0*share, y, 190.0*share, 2.0), Color(colour, 0.9*colour.a))  # it closes in from both ends
		y -= 14.0
		if id not in ["stamina", "breath"]:
			write(Vector2((size.x-width(id, 16))*0.5, y), id, 16, colour)
			y -= 24.0
	y -= 6.0
	for i in range(troubles.size()-1, -1, -1):
		var words: String = troubles[i][0]
		var colour := Color(ALARM if troubles[i][1] else BONE, 0.95*seen)
		var action: String = troubles[i][2]
		var key_wide := maxf(width(Prefs.key_name(action).to_upper(), 13, BOLD)+11.0, 22.0)+9.0 if action != "" else 0.0
		var x := (size.x-width(words, 16)-key_wide)*0.5
		write(Vector2(x, y), words, 16, colour)
		if action != "":
			write_key(Vector2(x+width(words, 16)+9.0, y), action, colour)
		y -= 25.0

func draw_changes(seen: float) -> void:
	var y := size.y-46.0
	for id in changes:
		var colour := Color(BONE, 0.95*seen*clampf(minf(changes[id]/0.8, (CHANGE_SHOWS-changes[id])/0.2), 0.0, 1.0))
		var words := counted(id)
		write(Vector2(size.x-40.0-width(words, 18), y), words, 18, colour)
		y -= 27.0

func draw_goal(seen: float) -> void:
	if goal_time <= 0.0:
		return
	var colour := Color(BONE, seen*clampf(minf(goal_time/1.2, (GOAL_SHOWS-goal_time)/0.6), 0.0, 1.0))
	draw_rect(Rect2(40, 38, 2, 24), Color(colour, 0.6*colour.a))
	write(Vector2(54, 57), goal, 20, colour)
	var key := write_key(Vector2(54, 86), "status", Color(DIM, colour.a), 11)
	write(Vector2(54+key+8, 85), "where, and what you carry", 14, Color(DIM, colour.a))

# Tab: a dark veil from the left, and everything you know.
func draw_status() -> void:
	var a := smoothstep(0.0, 1.0, status)
	var veil := Color(0.012, 0.018, 0.022)
	draw_rect(Rect2(Vector2.ZERO, size), Color(veil, 0.42*a))
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x*0.62, 0), Vector2(size.x*0.62, size.y), Vector2(0, size.y)]),
		PackedColorArray([Color(veil, 0.6*a), Color(veil, 0.0), Color(veil, 0.0), Color(veil, 0.6*a)]))
	var bone := Color(BONE, a)
	var dim := Color(DIM, a)
	var x := 72.0
	var y := 92.0
	write(Vector2(x, y), "Day %d" % g.story.day if g.story != null else "The island", 38, bone, LIGHT)
	y += 28.0
	write(Vector2(x, y), clock_words(), 16, dim)
	if g.story != null:
		y += 22.0
		write(Vector2(x, y), g.story.weather.words(), 16, dim)
		y += 56.0
		write(Vector2(x, y), goal, 21, bone)
		y += 34.0
		for lead in g.story.leads():     # [what, where, the spot, or INF when there is nowhere left to go for it]
			var lost: bool = lead[2] == Vector3.INF
			write(Vector2(x, y), lead[0], 17, Color(bone, a*(0.5 if lost else 1.0)))
			write(Vector2(x+170.0, y), lead[1] if lost else "%s%s" % [lead[1]+", " if lead[1] != "" else "", way_to(lead[2])], 17, Color(dim, a*(0.7 if lost else 1.0)))
			y += 26.0
	y += 34.0
	var carried: Array = []
	for id in stock:
		if stock[id] > 0:
			carried.append(counted(id))
	if g.story != null:
		carried.append_array(g.story.gear_names())
	write(Vector2(x, y), "You carry", 14, dim, BOLD)
	for words in wrapped(", ".join(PackedStringArray(carried)) if not carried.is_empty() else "nothing", 470.0):
		y += 26.0
		write(Vector2(x, y), words, 17, bone)
	y += 30.0
	write(Vector2(x, y), nerve_words(), 17, bone)
	if g.coop != null:
		y += 40.0
		write(Vector2(x, y), "Your crew", 14, dim, BOLD)
		for s in g.survivors:
			if not s.local:
				y += 26.0
				write(Vector2(x, y), s.name, 17, ALARM if s.down else bone)
				write(Vector2(x+170.0, y), "aboard the "+(s.boat if s.boat != "" else "boat") if s.escaped else ("connection lost" if s.away else ("down, " if s.down else "")+way_to(s.position)), 17, dim)
	draw_keys(a)

func draw_keys(a: float) -> void:
	var x := size.x-330.0
	var y := 88.0
	write(Vector2(x, y), "Keys", 14, Color(DIM, a), BOLD)
	for row in Prefs.ACTIONS:
		if row[0] == "status":
			continue
		y += 22.5
		var key := Prefs.key_name(row[0])
		write(Vector2(x+72.0-width(key, 14, BOLD), y), key, 14, Color(BONE, 0.9*a), BOLD)
		write(Vector2(x+88.0, y), row[1], 14, Color(DIM, a))
	for row in [["Right mouse", "Shove"], ["Esc", "Pause"]]:
		y += 22.5
		write(Vector2(x+72.0-width(row[0], 14, BOLD), y), row[0], 14, Color(BONE, 0.9*a), BOLD)
		write(Vector2(x+88.0, y), row[1], 14, Color(DIM, a))

func wrapped(words: String, wide: float) -> Array:
	var out: Array = [""]
	for word in words.split(" "):
		var longer: String = (out[-1]+" "+word).strip_edges()
		if width(longer) > wide:
			out.append(word)
		else:
			out[-1] = longer
	return out


# The big words in the middle of the screen. A first line in capitals ("DAY 2", "ESCAPED") is a title.
class Notice extends Control:
	const FADE := 0.35
	var text := "":
		set(new):
			if new != "" and new != last:
				last = new
				shown = 0.0
			text = new
	var last := ""            # still fading away after `text` is gone
	var shown := 0.0          # 0 gone, 1 all there

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		var before := shown
		shown = move_toward(shown, 1.0 if text != "" else 0.0, delta/FADE)
		if shown == 0.0:
			last = ""
		if shown != before:
			queue_redraw()

	func _draw() -> void:
		if last == "":
			return
		var lines := last.split("\n")
		var titled: bool = lines.size() > 0 and lines[0] == lines[0].to_upper() and lines[0].length() > 3
		var wide := 780.0
		var x := (size.x-wide)*0.5
		var y := size.y*0.5-118.0-(lines.size()-1)*14.0
		for i in lines.size():
			var title: bool = titled and i == 0
			var font: Font = LIGHT if title else PLAIN
			var letter := 46 if title else (20 if not titled else 17)
			var colour := Color(BONE, shown*(1.0 if title or not titled else 0.86))
			draw_multiline_string_outline(font, Vector2(x, y), lines[i], HORIZONTAL_ALIGNMENT_CENTER, wide, letter, -1, 8, Color(0.01, 0.015, 0.02, 0.5*shown))
			draw_multiline_string(font, Vector2(x, y), lines[i], HORIZONTAL_ALIGNMENT_CENTER, wide, letter, -1, colour)
			y += font.get_multiline_string_size(lines[i], HORIZONTAL_ALIGNMENT_CENTER, wide, letter).y+(22.0 if title else 7.0)
