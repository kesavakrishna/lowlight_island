extends RefCounted
# v9 forest pass (owner: new giant forms that frame the view): Great Limb Giants, Banyan Arches and Leaning
# Giants (world/make_flora.gd) stand through the forest about every 70 m, planted before the forest grows
# (their sites are reserved, so the forest grows round them and their limbs roof small clearings), each with
# epiphytes and vines on its limbs (overgrowth.decorate) and a mossy fallen giant log or two nearby.
# Its own seed; collision from the skeleton (island.skeleton_collision). Not climbable.

const KINDS := ["Great Limb Giant", "Banyan Arch", "Leaning Giant"]
const LOGS := ["Fallen Giant Log A", "Fallen Giant Log B"]

var g
var rng := RandomNumberGenerator.new()
var sites: Array = []  # [pose, kind] of each giant, decorated once the plant batches exist
var counts := {"giants": 0, "logs": 0}

func plant(game) -> void:
	g = game
	rng.seed = int(g.world_seed)+7717
	var kinds: Array = KINDS.filter(func(k: String) -> bool: return g.flora.has(k))
	if kinds.is_empty():
		return
	for cz in range(-15, 15):
		for cx in range(-15, 15):
			var p := Vector3((cx+rng.randf_range(0.2, 0.8))*70.0, 0, (cz+rng.randf_range(0.2, 0.8))*70.0)
			var kind: String = kinds[rng.randi()%kinds.size()]
			var turn := rng.randf()*TAU
			var size := rng.randf_range(0.85, 1.1)
			var chance := rng.randf()
			var forest: float = g.gen.weight(p, g.gen.FOREST)+g.gen.weight(p, g.gen.WET)*0.4
			if forest < 0.55 or chance > 0.55*forest:
				continue
			if p.length() < 70.0 or g.coast_depth(p) < 25.0 or g.freshwater_distance(p) < 8.0 or g.karst.in_rock(p, 12.0):
				continue
			if g.trails.on(p, 7.0) or g.ground_grade(p) > 0.35 or not g.tree_clearance(p, 14.0) or not g.open_ground(p):
				continue
			p.y = g.ground_surface_height(p)-0.3
			var pose := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE*size), p)
			g.place_flora(kind, pose, 320.0)
			if not g.trunk_shapes.has(kind):
				g.trunk_shapes[kind] = g.skeleton_collision(kind)
			var body := StaticBody3D.new()
			var hit := CollisionShape3D.new()
			hit.shape = g.trunk_shapes[kind]
			body.add_child(hit)
			body.transform = pose
			g.add_child(body)
			g.tree_sites.append(Vector3(p.x, 9.0*size, p.z))
			sites.append([pose, kind])
			counts.giants += 1
			# A fallen giant or two in the clearing it roofs.
			for j in range(rng.randi_range(0, 2)):
				var log_kind: String = LOGS[rng.randi()%LOGS.size()]
				var a := rng.randf()*TAU
				var q := p+Vector3(cos(a), 0, sin(a))*rng.randf_range(9.0, 14.0)
				if not g.flora.has(log_kind) or g.trails.on(q, 3.0) or g.karst.in_rock(q, 3.0) or g.freshwater_distance(q) < 3.0:
					continue
				q.y = g.ground_surface_height(q)-0.2
				var log_pose := Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(1.0, 1.4)), q)
				var view: MeshInstance3D = g.place_flora(log_kind, log_pose, 160.0)
				view.create_convex_collision(true, false)
				g.tree_sites.append(Vector3(q.x, 4.0, q.z))
				g.fallen_trunks.append([log_pose*Vector3(-12.0, 0.0, 0.0), log_pose*Vector3(10.5, 0.0, 0.0), 2.3*log_pose.basis.z.length()+1.2])
				counts.logs += 1
	print("giants: ", counts)

# Epiphytes and vines on each giant's limbs, once the planting batches exist.
func decorate(plants: Dictionary) -> void:
	g.overgrowth.rng.seed = int(g.world_seed)+6911
	for s in sites:
		g.overgrowth.decorate(g, plants, s[1], s[0], 1.4)
