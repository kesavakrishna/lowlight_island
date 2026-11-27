extends RefCounted
# Player preferences, saved in user://options.cfg: key bindings, mouse, field of view, brightness, captions
# for the howls, and which first-time hints have been shown. Static, so island.gd, the story and the menus
# share one copy without an autoload (the headless checks run without autoloads).

const PATH := "user://options.cfg"   # not settings.cfg: the older dev build used that name in the same folder

# Rebindable actions: [id, label, default physical key]. Fixed keys (Esc, F11, mouse) aren't listed.
const ACTIONS := [
	["forward", "Move forward", KEY_W], ["back", "Move back", KEY_S], ["left", "Move left", KEY_A], ["right", "Move right", KEY_D],
	["sprint", "Sprint", KEY_SHIFT], ["jump", "Jump", KEY_SPACE], ["crouch", "Crouch", KEY_C], ["light", "Flashlight", KEY_F],
	["use", "Use", KEY_E], ["climb", "Climb higher", KEY_Q], ["platform", "Build platform", KEY_V], ["screen", "Place screen", KEY_B],
	["rotate", "Rotate screen", KEY_T], ["decoy", "Throw decoy", KEY_G], ["map", "Map", KEY_M], ["ping", "Ping", KEY_X],
	["journal", "Journal (Expedition)", KEY_J], ["binoculars", "Binoculars (hold)", KEY_Z], ["flare", "Flare", KEY_1],
	["glowstick", "Glow stick", KEY_2], ["bandage", "Bandage", KEY_H], ["prone", "Lie flat", KEY_CTRL],
	["lean_left", "Peek left (hold)", KEY_3], ["lean_right", "Peek right (hold)", KEY_4],
]

static var loaded := false
static var keys := {}             # action id -> physical keycode
static var sensitivity := 1.0     # times the default 0.0023 rad per pixel
static var invert_y := false
static var fov := 76.0
static var brightness := 1.0      # tonemap exposure multiplier
static var captions := true       # on-screen captions for howls, with direction
static var hints := true
static var hints_seen := {}

static func ensure() -> void:
	if loaded:
		return
	loaded = true
	for a in ACTIONS:
		keys[a[0]] = a[2]
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for a in ACTIONS:
		keys[a[0]] = int(cfg.get_value("keys", a[0], a[2]))
	sensitivity = float(cfg.get_value("view", "sensitivity", sensitivity))
	invert_y = bool(cfg.get_value("view", "invert_y", invert_y))
	fov = float(cfg.get_value("view", "fov", fov))
	brightness = float(cfg.get_value("view", "brightness", brightness))
	captions = bool(cfg.get_value("help", "captions", captions))
	hints = bool(cfg.get_value("help", "hints", hints))
	hints_seen = cfg.get_value("help", "seen", {})

static func save() -> void:
	ensure()
	if DisplayServer.get_name() == "headless":
		return   # tests and bots never change a player's options
	var cfg := ConfigFile.new()
	for id in keys:
		cfg.set_value("keys", id, keys[id])
	cfg.set_value("view", "sensitivity", sensitivity)
	cfg.set_value("view", "invert_y", invert_y)
	cfg.set_value("view", "fov", fov)
	cfg.set_value("view", "brightness", brightness)
	cfg.set_value("help", "captions", captions)
	cfg.set_value("help", "hints", hints)
	cfg.set_value("help", "seen", hints_seen)
	cfg.save(PATH)

static func key(id: String) -> int:
	ensure()
	return keys.get(id, KEY_NONE)

static func pressed(id: String) -> bool:
	return Input.is_physical_key_pressed(key(id))

# Which action a key press means (physical keycode), or "".
static func action_for(event: InputEventKey) -> String:
	ensure()
	var code := event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	for id in keys:
		if keys[id] == code:
			return id
	return ""

static func key_name(id: String) -> String:
	return OS.get_keycode_string(key(id))

static func rebind(id: String, code: int) -> void:
	ensure()
	for other in keys:   # a key does one thing: swap with whatever had it
		if keys[other] == code and other != id:
			keys[other] = keys[id]
	keys[id] = code
	save()

static func reset_keys() -> void:
	for a in ACTIONS:
		keys[a[0]] = a[2]
	save()

static func hint_due(id: String) -> bool:
	ensure()
	return hints and not hints_seen.has(id)

static func mark_hint(id: String) -> void:
	hints_seen[id] = true
	save()
