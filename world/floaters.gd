extends Node
# Things that float (water update, phase 3), and the raft.
#   Floaters  logs, crates and barrels in the rivers, the lake and the lagoon. Buoyancy is sampled at
#             several points on each body against the water system's surface (waves included), so they
#             bob, tilt and drift with the current; they sleep when far from the player.
#   Raft      6 planks, built at the water's edge (E). Board with E, paddle where you look with W/S,
#             turn with A/D, E again to step off. It rocks on the waves and drifts with currents; out in
#             deep water no land creature can reach you.

const RAFT_COST := 6
const WAKE_RANGE := 140.0

var g   # island.gd
var w   # world/water.gd
var rng := RandomNumberGenerator.new()
var bodies: Array[RigidBody3D] = []
var raft: RigidBody3D
var rafting := false
var wake_timer := 0.0

func setup(game, water) -> void:
	g = game
	w = water
	rng.seed = int(g.world_seed)*613+29

# ---- bodies -------------------------------------------------------------------------------------

# `view` is a prop, drawn `size` times as large and `low` metres under the middle of the body.
func floating_body(shape: Shape3D, view: String, size: float, low: float, mass: float, points: PackedVector3Array, lift: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	body.linear_damp = 0.4
	body.angular_damp = 1.4
	body.can_sleep = false
	var hit := CollisionShape3D.new()
	hit.shape = shape
	body.add_child(hit)
	g.props.put(view, body, Vector3.DOWN*low).scale = Vector3.ONE*size
	body.set_meta("points", points)
	body.set_meta("lift", lift)  # newtons per point 0.5 m under (about 2.4x the weight in all: floats ~40% under)
	g.add_child(body)
	bodies.append(body)
	return body

func make_log(at: Vector3) -> RigidBody3D:
	var shape := CylinderShape3D.new()
	shape.radius = 0.28
	shape.height = 3.2
	var points := PackedVector3Array([Vector3(0, -1.4, 0), Vector3(0, -0.5, 0), Vector3(0, 0.5, 0), Vector3(0, 1.4, 0)])
	var body := floating_body(shape, "log", 1.0, 0.0, 110.0, points, 110.0*9.8*2.4/points.size())
	body.position = at
	body.rotation = Vector3(PI*0.5, rng.randf()*TAU, 0)
	return body

func make_crate(at: Vector3) -> RigidBody3D:
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.8, 0.7, 0.8)
	var points := PackedVector3Array()
	for x in [-0.35, 0.35]:
		for z in [-0.35, 0.35]:
			points.append(Vector3(x, -0.3, z))
	var body := floating_body(shape, "crate", 1.4, 0.34, 30.0, points, 30.0*9.8*2.4/points.size())
	body.position = at
	body.rotation.y = rng.randf()*TAU
	return body

func make_barrel(at: Vector3) -> RigidBody3D:
	var shape := CylinderShape3D.new()
	shape.radius = 0.32
	shape.height = 0.95
	var points := PackedVector3Array([Vector3(0, -0.4, 0.2), Vector3(0, -0.4, -0.2), Vector3(0.2, -0.4, 0), Vector3(-0.2, -0.4, 0)])
	var body := floating_body(shape, "barrel", 1.0, 0.43, 25.0, points, 25.0*9.8*2.6/points.size())
	body.position = at
	return body

func build() -> void:
	# Logs down each river, crates and barrels on the lake and in the lagoon.
	for p: Vector3 in g.river_points([0.35, 0.62], 3):  # world v7: down the biggest rivers
		var b: Dictionary = w.body_at(p)
		if b.type == w.RIVER:
			make_log(Vector3(p.x, b.surface+0.1, p.z))
	var lake: Vector3 = g.lake_outlet
	for k in range(3):
		var p := lake+Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-8, 8))
		var b: Dictionary = w.body_at(p)
		if b.type != w.NONE:
			(make_crate if k%2 == 0 else make_barrel).call(Vector3(p.x, b.surface+0.2, p.z))
	if w.lagoon_on:
		for k in range(6):
			var p: Vector3 = w.lagoon_center+w.lagoon_out*rng.randf_range(25.0, 90.0)+w.lagoon_along*rng.randf_range(-110.0, 110.0)
			var b: Dictionary = w.body_at(p)
			if b.type == w.SEA:
				(make_crate if k%3 != 2 else make_log).call(Vector3(p.x, b.surface+0.2, p.z))

func float_body(body: RigidBody3D, delta: float) -> void:
	var points: PackedVector3Array = body.get_meta("points")
	var lift: float = body.get_meta("lift")
	var wet := 0.0
	var flow := Vector3.ZERO
	for local in points:
		var at := body.to_global(local)
		var water: Dictionary = w.body_at(at)
		if water.type == w.NONE:
			continue
		var under := clampf((water.surface-at.y)/0.5, 0.0, 1.0)
		if under <= 0.0:
			continue
		body.apply_force(Vector3.UP*lift*under, at-body.global_position)
		wet += under/points.size()
		flow += water.flow*under/points.size()
	if wet > 0.0:
		var rel := body.linear_velocity-flow
		body.apply_central_force(-rel*body.mass*1.6*wet)
		body.apply_torque(-body.angular_velocity*body.mass*0.8*wet)
		if rel.length() > 0.6:
			w.add_drop(body.global_position, 0.6, 0.25)

func _physics_process(delta: float) -> void:
	if g == null:
		return
	for body in bodies:
		var near := near_someone(body) or body == raft
		body.freeze = not near
		if near:
			float_body(body, delta)

func near_someone(body: RigidBody3D) -> bool:
	return g.survivors.any(func(f) -> bool: return (g.player if f.local else f).position.distance_to(body.position) < WAKE_RANGE)

# Co-op: everyone sees the host's logs and crates. This is where they are: number, place and turn (8 numbers each).
func places() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in bodies.size():
		var body := bodies[i]
		if body != raft and near_someone(body):
			var turn := body.quaternion
			out.append_array([i, body.position.x, body.position.y, body.position.z, turn.x, turn.y, turn.z, turn.w])
	return out

# The others nudge their own ones that way, five times a second. They still bob on this game's own waves.
func follow(data: PackedFloat32Array) -> void:
	for n in data.size()/8:
		var row := data.slice(n*8, n*8+8)
		var body := bodies[int(row[0])]
		var at := Vector3(row[1], row[2], row[3])
		var turn := Quaternion(row[4], row[5], row[6], row[7])
		if body.position.distance_to(at) > 4.0:
			body.position = at
			body.quaternion = turn
			body.linear_velocity = Vector3.ZERO
			continue
		var off := (at-body.position)*Vector3(1, 0.2, 1)
		body.linear_velocity += off*0.8
		var twist := (turn*body.quaternion.inverse()).normalized()
		body.angular_velocity += twist.get_axis()*wrapf(twist.get_angle(), -PI, PI)*0.8 if absf(twist.get_angle()) > 0.05 else Vector3.ZERO

# ---- the raft -----------------------------------------------------------------------------------

func raft_spot() -> Variant:
	var player: CharacterBody3D = g.player
	var forward: Vector3 = -player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	for reach in [2.5, 3.5, 4.5, 6.0, 7.5]:
		var q: Vector3 = player.position+forward*reach
		var b: Dictionary = w.body_at(q)
		if b.type != w.NONE and b.surface-g.ground_surface_height(q) > 0.55:
			return Vector3(q.x, b.surface+0.3, q.z)
	return null

func action() -> String:
	if rafting:
		return "leave_raft"
	if w.swimming:
		if raft != null and raft.global_position.distance_to(g.player.position) < 2.6:
			return "board_raft"
		return ""
	if raft != null and raft.global_position.distance_to(g.player.position) < 2.6:
		return "board_raft"
	if g.wood >= RAFT_COST and raft_spot() != null and (raft == null or raft.global_position.distance_to(g.player.position) > 40.0):
		return "build_raft"
	return ""

func label(key: String) -> String:
	match key:
		"build_raft": return "Build a raft (%d planks)" % RAFT_COST
		"board_raft": return "Board the raft"
		"leave_raft": return "Step off the raft"
	return ""

func interact(key: String) -> bool:
	match key:
		"build_raft":
			var at: Variant = raft_spot()
			if at == null:
				return true
			g.wood -= RAFT_COST
			if raft != null:
				bodies.erase(raft)
				raft.queue_free()
			raft = build_raft(at)
			g.show_message("You lash the planks into a raft. E to board.", 3.0)
		"board_raft":
			rafting = true
			w.swimming = false
			g.perch = null
			g.crouched = false
			g.show_message("On the raft. W/S paddle where you look, A/D turn, E to step off.", 4.0)
		"leave_raft":
			rafting = false
			var landing: Variant = shore_near()
			if landing != null:
				g.player.position = landing
			else:
				g.player.position = raft.global_position+raft.global_basis.x*1.9
			g.player.velocity = Vector3.ZERO
		_:
			return false
	return true

func build_raft(at: Vector3) -> RigidBody3D:
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 0.32, 3.2)
	var points := PackedVector3Array()
	for x in [-1.0, 1.0]:
		for z in [-1.4, 0.0, 1.4]:
			points.append(Vector3(x, -0.14, z))
	var body := floating_body(shape, "raft", 1.0, 0.06, 140.0, points, 140.0*9.8*3.0/points.size())
	body.angular_damp = 2.5
	body.position = at
	body.rotation.y = g.player.rotation.y
	return body

func shore_near() -> Variant:
	for r in [2.2, 3.0, 4.0]:
		for k in range(12):
			var a := TAU*k/12.0
			var q: Vector3 = raft.global_position+Vector3(cos(a), 0, sin(a))*r
			q.y = g.ground_surface_height(q)
			if w.body_at(q).type == w.NONE or w.depth_at(q) < 0.4:
				return q+Vector3.UP*0.1
	return null

# From island.step_world while on the raft: paddle and ride. Returns true when it moved the player.
func raft_step(delta: float, move: Vector3) -> bool:
	if not rafting:
		return false
	if raft == null:
		rafting = false
		return false
	var forward: Vector3 = -g.camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	if move.z != 0.0:
		raft.apply_central_force(forward*(-move.z)*raft.mass*2.4)
	if move.x != 0.0:
		raft.apply_torque(Vector3.UP*(-move.x)*raft.mass*1.4)
	g.player.velocity = Vector3.ZERO
	g.player.global_position = raft.to_global(Vector3(0, 0.2, 0))
	wake_timer -= delta
	if wake_timer <= 0.0 and raft.linear_velocity.length() > 0.4:
		wake_timer = 0.25
		w.add_drop(raft.global_position-raft.linear_velocity.normalized()*1.6, 0.8, 0.45)
	return true

func on_raft_in_deep_water() -> bool:
	return rafting and raft != null and w.too_deep(raft.global_position)
