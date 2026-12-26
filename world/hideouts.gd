extends Node
# The two places near the crash where you can wait out a night: a cave under a slab of rock that slid down the hill, which
# you can close with a door of planks, and a lookout that somebody built up the big tree. They used to stand at sea level,
# metres under the new island; now both follow the ground.
# Neither draws anything from the island's shared rng.

const CAVE := preload("res://world/cave/cave.glb")
const DOORWAY := -2.45        # where the door hangs, on the way in (the cave looks along its own -Z)
const DECK_UP := 4.18         # how far the lookout's floor stands above the highest ground under it
const LADDER := Vector2(1.6, 2.95)   # where the ladder comes up, from the middle of the deck (along axis, along side)

var g                         # island.gd
var cave_pose: Transform3D
var hinge := Node3D.new()     # the cave's door hangs from this
var rock: MeshInstance3D      # the slab the cave is under
var swing: Tween

# ---- the cave -----------------------------------------------------------------------------------

# Before the island is built: a level floor for the cave, which looks downhill, toward the crash.
func choose_cave() -> void:
	var at: Vector3 = g.cave
	var uphill := Vector3.ZERO
	for k in 16:
		var way := Vector3.RIGHT.rotated(Vector3.UP, k*TAU/16.0)
		uphill += way*(g.gen.height_at(at+way*4.0)-g.gen.height_at(at))
	var way_out := (-at).normalized()-uphill*0.35
	way_out.y = 0.0
	cave_pose = Transform3D(Basis.looking_at(way_out.normalized()), at)
	g.gen.level(at, 6.5, 11.0)
	g.trails.floors.append([at, 2.9])   # nothing grows in there,
	g.trails.floors.append([cave_pose*Vector3(0, 0, -3.6), 1.6])   # nor where they went in and out

func build_cave() -> void:
	cave_pose.origin.y = g.ground_surface_height(cave_pose.origin)
	g.cave = cave_pose.origin
	var model := CAVE.instantiate()
	rock = model.find_child("cave", true, false)
	rock.owner = null
	rock.get_parent().remove_child(rock)
	model.free()
	g.add_child(rock)
	rock.transform = cave_pose
	rock.material_override = g.karst.material
	rock.layers |= g.props.LAMP_BLOCKER
	rock.add_to_group("rocks")
	rock.create_trimesh_collision()
	# What stops you when the door is shut. The door you see hangs beside it, and swings.
	g.door = g.box(cave_pose*Vector3(0, 1.0, DOORWAY), Vector3(1.9, 2.2, 0.23), Color.BLACK)
	g.door.basis = cave_pose.basis
	g.door.get_child(0).hide()
	g.add_child(hinge)
	hinge.transform = cave_pose*Transform3D(Basis.IDENTITY, Vector3(0.76, 0.02, DOORWAY))
	g.props.put("cave_door", hinge, Vector3.ZERO).scale.x = 1.15
	g.set_door_closed(false)
	furnish_cave()

# Someone has hidden here before. They kept count of the nights.
func furnish_cave() -> void:
	if g.story == null:
		return   # a viewer without the story
	var d = g.story.dressing
	d.enter(cave_pose.origin, -cave_pose.basis.z)
	d.put("bedroll", -0.75, 0.0, -1.55, 78)
	d.put("fire", 0.75, 0.0, -0.1, 20)
	d.put("crate", -1.45, 0.0, -0.35, 24, true)
	d.put("mug", -1.4, 0.44, -0.2, 60)
	d.put("tins", 1.25, 0.0, -1.15, 200)
	d.put("shoe", 0.35, 0.0, -1.95, 130)
	d.put("alarm_line", 0.0, 1.92, 0.35-DOORWAY)
	write_on_wall("tally", d.spot(0, 1.2, -0.5), d.right, 0.95)
	write_on_wall("no_light", d.spot(-0.1, 1.3, -1.0), -d.out, 1.3)
	write_on_wall("claws_deep", d.spot(-0.2, 1.1, 0.4), -d.right, 0.8)
	d.mark("stain", d.spot(-0.6, 0.02, -1.4), Vector3.UP, 1.5, d.out)
	d.burn(d.put("candle", -1.5, 0.44, -0.5), 2.2, 6.5, 0.032)

# The rock isn't flat: find it, and lay the mark along it.
func write_on_wall(picture: String, from: Vector3, way: Vector3, wide: float) -> void:
	var hit: Dictionary = g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from+way*4.0, 1))
	if not hit.is_empty():
		var facing: Vector3 = (hit.normal*Vector3(1, 0.2, 1)).normalized()
		g.story.dressing.mark(picture, hit.position, facing, wide, (Vector3.UP-facing*facing.y).normalized())

# Deep inside it is dark, whatever the hour.
func indoor_at(p: Vector3) -> float:
	return smoothstep(-2.6, 0.6, (cave_pose.affine_inverse()*p).z)*0.8 if inside(p) else 0.0

func inside(p: Vector3) -> bool:
	if not hinge.is_inside_tree():
		return false
	var here := cave_pose.affine_inverse()*p
	return absf(here.x) < 2.2 and here.z > DOORWAY and here.z < 3.0 and here.y > -0.6 and here.y < 2.4

# Is anyone standing in the doorway?
func door_clear(p: Vector3) -> bool:
	var here := cave_pose.affine_inverse()*p
	return absf(here.z-DOORWAY) > 0.55 or absf(here.x) > 1.3

func doorstep() -> Vector3:
	var at := cave_pose*Vector3(0, 0, DOORWAY-0.85)
	return Vector3(at.x, g.ground_surface_height(at), at.z)

# island.door is shut, open or broken: swing what you see of it to match.
func show_door() -> void:
	hinge.visible = g.door_built
	if swing != null:
		swing.kill()
	var turned := Vector3.ZERO if g.door.visible else Vector3(0, deg_to_rad(-104.0), 0)
	if g.door_broken:
		turned = Vector3(deg_to_rad(86.0), 0, deg_to_rad(4.0))   # flat on the floor, inside
	var home := cave_pose*Transform3D(Basis.IDENTITY, Vector3(0.76, 0.02, DOORWAY))
	var there := (home*Transform3D(Basis.from_euler(turned), Vector3.ZERO)).basis
	if not g.started:
		hinge.basis = there
		return
	swing = create_tween()
	swing.tween_property(hinge, "quaternion", there.get_rotation_quaternion(), 0.28 if g.door_broken else 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

# ---- the lookout --------------------------------------------------------------------------------

# Before the big tree is planted (its climbing route needs to know): how high the deck stands.
func choose_lookout() -> void:
	var top := -INF
	for x in [-2.4, 0.0, 2.4]:
		for z in [-2.4, 0.0, 2.4]:
			top = maxf(top, g.ground_surface_height(g.deck_center+g.axis*x+g.side*z))
	g.deck_center.y = top

func ladder_foot() -> Vector3:
	var at: Vector3 = g.deck_center+g.axis*LADDER.x+g.side*LADDER.y
	return Vector3(at.x, g.ground_surface_height(at), at.z)

func build_lookout() -> void:
	var deck: StaticBody3D = g.box(g.deck_center+Vector3.UP*(DECK_UP-0.18), Vector3(5, 0.35, 5), Color.BLACK)
	deck.set_meta("climbable", true)
	deck.rotation.y = atan2(-g.axis.z, g.axis.x)
	deck.get_child(0).hide()
	g.landmark_perch.platform = deck
	var floor_at := Vector3(0, 0.18, 0)
	g.props.put("lookout", deck, floor_at, Vector3(0, 180, 0))
	g.props.put("awning", deck, floor_at, Vector3(0, 180, 0)).scale.y = 1.32
	# The ladder, from the ground to the gap in the rail, however far that is here.
	var foot := deck.to_local(ladder_foot())
	var top := Vector3(foot.x, floor_at.y+0.15, 2.62)
	var pieces := ceili((top.y-foot.y)/1.05)
	var lean := rad_to_deg(atan2(foot.z-top.z, top.y-foot.y))
	for i in pieces:
		var piece: MeshInstance3D = g.props.put("rung", deck, foot.lerp(top, float(i)/pieces), Vector3(-lean, 180, 0))
		piece.scale.y = foot.distance_to(top)/pieces
	if g.story == null:
		return
	# What they left up here.
	g.props.put("bedroll", deck, floor_at+Vector3(-1.05, 0, 0.35), Vector3(0, 95, 0))
	g.props.put("crate", deck, floor_at+Vector3(-1.75, 0, -1.0), Vector3(0, 12, 0), true)
	g.props.put("bottles", deck, floor_at+Vector3(-1.7, 0.44, -1.05), Vector3(0, 40, 0))
	g.props.put("shoe", deck, floor_at+Vector3(1.3, 0, 1.9), Vector3(0, 150, 0))
	g.props.put("alarm_line", deck, floor_at+Vector3(0.0, 1.75, 1.62), Vector3(0, 4, 0))
	var d = g.story.dressing
	d.enter(deck.to_global(floor_at), g.side)
	d.mark("claws_deep", deck.to_global(floor_at+Vector3(1.5, 0, 1.6)), Vector3.UP, 0.9, g.side)
	d.mark("smear", deck.to_global(floor_at+Vector3(1.55, 0, 0.7)), Vector3.UP, 0.8, g.side)
	var lamp: MeshInstance3D = g.props.put("lantern", deck, floor_at+Vector3(1.62, 1.45, -1.42), Vector3(0, 30, 0))
	g.hanging.add(lamp, Vector3.UP*d.LANTERN_HOOK, 0.8, d.burn(lamp, 3.0, 9.0))
