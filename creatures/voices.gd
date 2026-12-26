extends Node
# What you hear of the creatures. Every sound belongs to a movement, so this listens to the movements: the host and each
# teammate hear the same thing with nothing sent between them. The recordings are in audio/creatures/, made by
# audio/tools/make_voices.py. (The Lowlight's steps and breath are his own: story/threats.gd.)

const REACH := 60.0        # metres
const FAR := 120.0         # from here on a body moves every fourth frame: nobody can tell, and moving one costs 40 µs
const START := -1.0        # as the movement begins

# Creature -> movement -> [recordings, loudness, when]. "When" is a list of moments in the movement, in seconds, or a
# Vector2: now and then, with at least x and at most y seconds between.
const HEARD := {
	"Hollow": {
		"walk": [["hollow/step", -10.0, [0.22, 0.67]]],
		"run": [["hollow/step", -3.0, [0.05, 0.35]], ["hollow/rattle", -5.0, Vector2(2.5, 4.0)]],
		"scan": [["hollow/rattle", -8.0, Vector2(4.0, 9.0)]],
		"listen": [["hollow/rattle", -3.0, [0.1]]],
		"pounce": [["hollow/shriek", -2.0, [START]]],
		"recoil": [["hollow/shriek", -6.0, [START]]],
		"break_door": [["house/bang", -3.0, [0.26, 0.58, 0.98]], ["hollow/rattle", -6.0, Vector2(3.0, 6.0)]],
		"sleep": [["hollow/rattle", -9.0, Vector2(4.0, 11.0)]],
		"wake": [["hollow/rattle", -3.0, [0.05]], ["hollow/shriek", -4.0, [0.75]]],
		"kill": [["hollow/shriek", 2.0, [0.1]]]},
	"Lowlight": {"break_door": [["house/bang", 4.0, [0.96]]]},
	"Veilcap": {
		"wake": [["veilcap/creak", -6.0, [0.1]], ["veilcap/sigh", -6.0, [1.1]]],
		"idle": [["veilcap/sigh", -9.0, Vector2(7.0, 16.0)]],
		"walk": [["veilcap/creak", -9.0, [0.56]]],
		"root_snare": [["veilcap/creak", -1.0, [START]]],
		"spore_burst": [["veilcap/sigh", -5.0, [START]], ["veilcap/burst", 0.0, [0.9]]],
		"flinch": [["veilcap/sigh", -2.0, [START]]],
		"kill": [["veilcap/burst", 0.0, [0.4]], ["veilcap/sigh", 0.0, [0.9]]]},
	"Thornback": {
		"sleep": [["thornback/growl", -14.0, [0.4]]],
		"wake": [["thornback/growl", -3.0, [0.5]]],
		"idle": [["thornback/snort", -8.0, Vector2(4.0, 9.0)]],
		"look_around": [["thornback/snort", -6.0, Vector2(2.5, 6.0)]],
		"walk": [["thornback/step", -7.0, [0.32, 0.97]], ["thornback/snort", -10.0, Vector2(6.0, 12.0)]],
		"ram_warning": [["thornback/growl", 1.0, [START]], ["thornback/scrape", -2.0, [0.48, 0.78]]],
		"charge": [["thornback/roar", 1.0, [START]], ["thornback/step", 0.0, [0.03, 0.33]]],
		"ram": [["thornback/growl", 0.0, [START]], ["thornback/step", 4.0, [0.55]]],
		"smash": [["thornback/roar", 0.0, [START]], ["thornback/step", 4.0, [0.68]]],
		"swipe": [["thornback/growl", 0.0, [START]]],
		"stun": [["thornback/snort", 0.0, [0.3]]],
		"kill": [["thornback/roar", 2.0, [0.1]]]},
	"MireStalker": {
		"swim": [["stalker/breath", -9.0, Vector2(7.0, 15.0)]],
		"stalk": [["stalker/breath", -3.0, Vector2(2.6, 5.0)]],
		"lunge": [["stalker/scream", 0.0, [START]]],
		"kill": [["stalker/scream", 2.0, [0.2]]]},
	"CanopyGlider": {
		"circle": [["glider/wing", -8.0, [0.2, 0.64]], ["glider/cry", -4.0, Vector2(5.0, 11.0)]],
		"swoop": [["glider/cry", 2.0, [START]], ["glider/wing", 0.0, [0.68]]],
		"leave": [["glider/wing", -6.0, [0.09]]]},
}
# For anyone playing with captions: the sounds that warn you.
const CAPTIONS := {"hollow/rattle": "Clicking breath", "hollow/shriek": "A shriek", "veilcap/creak": "Something creaks", "veilcap/sigh": "A long sigh",
	"thornback/growl": "A growl", "thornback/roar": "A roar", "thornback/scrape": "Claws scrape the ground", "stalker/breath": "Wet breathing in the water",
	"stalker/scream": "A scream from the water", "glider/cry": "A thin cry above", "house/bang": "Banging on the door"}

var g
var cast: Array[Dictionary] = []
var speakers: Array = []      # [an AudioStreamPlayer3D, the body it follows]
var next := 0

func setup(game) -> void:
	g = game
	for i in 10:
		var speaker: AudioStreamPlayer3D = g.sound.emitter(null, 8.0, REACH+20.0)
		speaker.bus = "Creatures"
		speakers.append([speaker, null])

# From now on, `body` is heard as its movements in `anim` play.
func give(kind: String, body: Node3D, anim: AnimationPlayer) -> void:
	cast.append({"kind": kind, "body": body, "anim": anim, "clip": "", "at": 0.0, "wait": randf_range(1.0, 5.0), "owed": 0.0})

func _process(delta: float) -> void:
	for s in speakers:
		if s[0].playing and is_instance_valid(s[1]):
			s[0].global_position = s[1].global_position+Vector3.UP
	cast = cast.filter(func(c: Dictionary) -> bool: return is_instance_valid(c.body))
	var ear: Vector3 = g.camera.global_position
	var far: float = FAR*76.0/g.camera.fov   # (the binoculars bring them nearer)
	for i in cast.size():
		var c := cast[i]
		var away: float = c.body.global_position.distance_to(ear)
		spare(c, away > far and c.kind != "Lowlight", delta, (Engine.get_process_frames()+i)%4 == 0)
		if not c.body.is_visible_in_tree() or not c.anim.is_playing() or away > REACH:
			c.clip = ""
			continue
		var clip: String = c.anim.current_animation
		var now: float = c.anim.current_animation_position
		var began: bool = clip != c.clip
		for sound in HEARD[c.kind].get(clip, []):
			if sound[2] is Vector2:
				c.wait -= delta
				if c.wait <= 0.0:
					c.wait = randf_range(sound[2].x, sound[2].y)
					make(sound[0], sound[1], c.body)
				continue
			for moment in sound[2]:
				if (began if moment == START else passed(moment, -0.01 if began else c.at, now)):
					make(sound[0], sound[1], c.body)
		c.clip = clip
		c.at = now

func spare(c: Dictionary, far: bool, delta: float, turn: bool) -> void:
	var anim: AnimationPlayer = c.anim
	if far != (anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL):
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if far else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		c.owed = 0.0
	if far and anim.active and anim.is_playing():
		c.owed += delta
		if turn:
			anim.advance(c.owed)
			c.owed = 0.0

# Did a movement pass this moment, on its way from `before` to `now`? It may have started over in between.
func passed(moment: float, before: float, now: float) -> bool:
	return (moment > before and moment <= now) if now >= before else (moment > before or moment <= now)

func make(sound: String, db: float, body: Node3D) -> void:
	var s: Array = speakers[next]
	next = (next+1)%speakers.size()
	s[1] = body
	s[0].stream = g.sound.sound_set("creatures/"+sound, 1.08, 3.0)
	s[0].global_position = body.global_position+Vector3.UP
	s[0].volume_db = db
	s[0].play()
	if CAPTIONS.has(sound) and g.caption_time <= 0.0 and body.global_position.distance_to(g.player.position) < 35.0:
		g.show_caption(body.global_position, CAPTIONS[sound])
