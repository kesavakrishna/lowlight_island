extends RefCounted
# One person on the island, as the creatures see them. The local player's record is refreshed from
# island.gd's own state every step (refresh_local); a teammate's arrives from their game over the network
# (net/coop.gd). Creatures only ever read these records, so solo play and co-op share one rule set.

# One faded jacket for each player: on their body as the others see it, and on their own sleeves.
const JACKETS := [Color("855845"), Color("48606f"), Color("5d6a47"), Color("867146")]

var peer := 1
var name := "Survivor"
var slot := 0
var local := false
var position := Vector3.ZERO
var eye := Vector3(0, 1.65, 0)   # camera position: line of sight is checked to here
var look := Vector3.FORWARD      # where the camera (and flashlight) points
var yaw := 0.0
var pitch := 0.0
var speed := 0.0                 # horizontal metres per second
var crouched := false
var prone := false               # lying flat: lower than a crouch, hidden from farther
var light := false                # any light in their hands
var lantern := false              # ...the lantern: seen from further off, and it calms whoever is near
var masked := false               # smells of bitter herbs: noticed half as fast
var riding := false               # hanging from the old cable
var spores := false
var wading := false
var swimming := false
var rafting := false             # riding their raft (each player's raft is in their own game; teammates see it under them)
var raft_yaw := 0.0              # which way that raft faces
var noisy := false               # sprinting, or splashing through water
var noise := 0.0                 # how far this player's sounds carry right now (world/sound.gd noise), metres
var climbing := false            # on a climb route (up, down or round a trunk)
var climb_end_y := 0.0           # height the current climb route ends at
var perch = null                 # TreePerch the survivor stands in, or null on the ground
var leafy := false               # crouched in thick leaves up a tree
var foliage := false             # crouched in a bush or tall grass on the ground
var canopy := 0.0                # canopy_cover() where they stand
var carrying := false
var doing := ""                  # the one-off move their hands are making (player/arms.gd GESTURES)
var invisible := false           # F9 test invisibility
var boat := ""                   # the boat they escaped on: "ship" or "skiff"
var down := false                # caught in co-op: waiting for a teammate to help them up
var escaped := false
var away := false                # connection dropped (co-op)
var avatar: Node3D               # a teammate's body in this game (null for the local player)

func jacket() -> Color:
	return JACKETS[slot % JACKETS.size()]

func active() -> bool:
	return not down and not escaped and not away and not invisible
