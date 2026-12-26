extends RefCounted
# Speed pass: at any moment some 42,000 of the 44,000 plant and stone batches are further off than they are drawn, but the
# engine still asks each of them for every picture (up to 1 ms). So whole squares of them are switched off, in the renderer
# only, for as long as every batch in them is out of its own reach. Nothing that would be drawn is ever off, so the
# picture stays the same.

const SQUARE := 64.0
const STEP := 8.0   # no square goes unasked for longer than the eye takes to move this far
const TURNS := 8    # they are asked in this many parts, one a frame, so that no frame has to wait for all of them

var turns: Array[Array] = []           # squares: [least centre, greatest centre, furthest reach, the batches, off?]
var eyes := PackedVector3Array()       # where the eye was when each part was last asked

# Once the island is built. Only batches that lie still, with a reach that only a change of quality moves: not what
# world/critters.gd makes, nor the shadow-only trees (theirs is another one by the sun and by the moon).
func gather(island: Node) -> void:
	var squares := {}   # [x, z, about how far its batches reach]
	for n in island.get_children():
		if not n is MultiMeshInstance3D or n.visibility_range_end <= 0.0 or n.has_meta("alive") or n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var centre: Vector3 = (n.transform*n.get_aabb()).get_center()   # the engine measures from here
		var key := Vector3i(floori(centre.x/SQUARE), floori(centre.z/SQUARE), int(n.visibility_range_end/40.0))
		if not squares.has(key):
			squares[key] = [centre, centre, 0.0, [], false]
		var s: Array = squares[key]
		s[0] = s[0].min(centre)
		s[1] = s[1].max(centre)
		s[3].append(n)
	turns.resize(TURNS)
	var all := squares.values()
	for i in all.size():
		turns[i%TURNS].append(all[i])
	measure()

# Again after a change of quality, which moves the reaches.
func measure() -> void:
	for part in turns:
		for s: Array in part:
			s[2] = 0.0
			for n: MultiMeshInstance3D in s[3]:
				s[2] = maxf(s[2], n.visibility_range_end+n.visibility_range_end_margin)
	eyes.resize(turns.size())
	eyes.fill(Vector3.INF)

func look(from: Vector3) -> void:
	var asked := false
	for i in turns.size():
		var gone := from.distance_to(eyes[i])
		if gone < STEP*0.5 or (asked and gone < STEP):
			continue
		asked = true
		eyes[i] = from
		for s: Array in turns[i]:
			var off: bool = from.distance_to(from.clamp(s[0], s[1])) > s[2]+STEP+1.0
			if off != s[4]:
				s[4] = off
				for n: MultiMeshInstance3D in s[3]:
					RenderingServer.instance_set_visible(n.get_instance(), not off and n.is_visible_in_tree())
