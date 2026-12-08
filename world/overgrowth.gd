extends RefCounted
# v9 forest pass (owner: heavy overgrowth in the forest; night glow up in the trees): every climbable tree's
# main branches (its recorded skeleton) carry epiphytes on top (bromeliads, rosettes, fern baskets) and hang
# vines, moss strands and root veils underneath; some branches carry glowing bromeliads, ferns and glowing
# roots for the night. Placed from its own seed; the island's shared rng (used in add_jungle_plant) is put
# back afterwards, so nothing generated later shifts.

const ON_TOP := ["Ledge Bromeliad", "Branch Rosette", "Cup Bromeliad"]  # light models only: thousands of them (the fern basket is ~10,000 triangles)
const HANGING := ["Hanging Moss Strands", "Curtain Vine", "Liana Loop"]  # (the root veil is ~8,600 triangles)
const GLOWING := ["Glow Fan Bromeliad", "Magenta Glow Fern", "Hanging Glow Roots", "Hanging Lantern Fungus"]

var g
var rng := RandomNumberGenerator.new()
var counts := {"trees": 0, "epiphytes": 0, "hanging": 0, "glowing": 0}

func plant(game, plants: Dictionary) -> void:
	g = game
	rng.seed = int(g.world_seed)+6421
	var done := {}
	for site in g.perches:
		var key := Vector3i(site.pose.origin.round())
		if done.has(key):
			continue
		done[key] = true
		decorate(game, plants, site.kind, site.pose, 1.0)
	print("overgrowth: ", counts)

# One tree's branches (its recorded skeleton): epiphytes on top, vines and strands below, and on some
# branches glowing plants. `more` scales how many branches are dressed (the giants carry more). Uses this
# module's own rng; the island's shared rng is put back afterwards.
func decorate(game, plants: Dictionary, kind_of_tree: String, pose: Transform3D, more: float) -> void:
	g = game
	if not g.skeletons.has(kind_of_tree):
		return
	var skeleton: Dictionary = g.skeletons[kind_of_tree]
	if not skeleton.has("branches") or skeleton.branches.is_empty():
		return
	var saved: int = g.rng.state
	var on_top: Array = ON_TOP.filter(func(k: String) -> bool: return g.flora.has(k))
	var hanging: Array = HANGING.filter(func(k: String) -> bool: return g.flora.has(k))
	var glowing: Array = GLOWING.filter(func(k: String) -> bool: return g.flora.has(k))
	# Thick overgrowth in the forest, less on lone trees in the open.
	var p: Vector3 = pose.origin
	var forest: float = clampf(g.gen.weight(p, g.gen.FOREST)+g.gen.weight(p, g.gen.WET)*0.6, 0.0, 1.0)
	var share := clampf(lerpf(0.2, 0.72, forest)*more, 0.0, 1.0)
	counts.trees += 1
	for limb in skeleton.branches:
		var points: Array = limb.points
		if points.size() < 3 or rng.randf() > share:
			continue
		var glow_limb := rng.randf() < 0.22*forest*more
		for k in range(1, points.size()-1):
			if rng.randf() > 0.55*more:
				continue
			var at: Vector3 = pose*g.sk_point(points[k])
			var turn := Basis(Vector3.UP, rng.randf()*TAU)
			if glow_limb and not glowing.is_empty() and rng.randf() < 0.6:
				var kind: String = glowing[rng.randi()%glowing.size()]
				var hangs: bool = kind.begins_with("Hanging")
				var spot := at+(Vector3.DOWN*0.2 if hangs else Vector3.UP*0.15)
				var size := rng.randf_range(0.7, 1.1)
				var basis := turn.scaled(Vector3.ONE*size)
				if hangs:
					# v9: hanging things end well above the ground (the glow roots are 9 m long).
					var room: float = at.y-g.ground_surface_height(at)-1.0
					basis = turn.scaled(Vector3(size, clampf(room/(g.flora[kind].get_aabb().size.y), 0.15, size), size))
				g.add_jungle_plant(plants, kind, Transform3D(basis, spot))
				counts.glowing += 1
			elif rng.randf() < 0.55 and not on_top.is_empty():
				var kind: String = on_top[rng.randi()%on_top.size()]
				g.add_jungle_plant(plants, kind, Transform3D(turn.scaled(Vector3.ONE*rng.randf_range(0.6, 1.0)), at+Vector3.UP*0.12))
				counts.epiphytes += 1
			elif not hanging.is_empty():
				var kind: String = hanging[rng.randi()%hanging.size()]
				# Cohesion pass (owner: moss on some trees, placed beautifully, not at random): moss strands hang
				# only where the bark is mossy too (the island's moss field, world/nature.gd); elsewhere a vine.
				if kind == "Hanging Moss Strands" and g.nature.moss_at(p) < 0.3:
					kind = "Curtain Vine" if g.flora.has("Curtain Vine") and k % 2 == 0 else ("Liana Loop" if g.flora.has("Liana Loop") else kind)
				if kind == "Hanging Moss Strands" and g.nature.moss_at(p) < 0.3:
					continue
				var length := rng.randf_range(0.8, 1.6)
				var model: AABB = g.flora[kind].get_aabb()
				var room: float = at.y-g.ground_surface_height(at)-1.2
				var drop: float = clampf(room/model.size.y, 0.2, length)
				var basis := turn.scaled(Vector3(1.0, drop, 1.0))
				if model.size.x > 3.0:
					# v9 (owner: vines hanging in the air; keep a loop only where both ends touch wood): the
					# wide vines (curtain, liana loop) are fitted end to end between two points of their branch
					# (the model's top ends land exactly on them, the rise of the branch included); a stretch
					# too short for a loop gets no loop.
					var end_point: Vector3 = pose*g.sk_point(points[mini(k+2, points.size()-1)])
					var span := end_point-at
					if span.length() < 1.6 or Vector2(span.x, span.z).length() < 1.0:
						continue  # too short, or the branch climbs too steeply to hang a loop from
					var low: float = minf(at.y-g.ground_surface_height(at), end_point.y-g.ground_surface_height(end_point))-1.2
					var sag: float = clampf(minf(span.length()/model.size.x*1.6, low/model.size.y), 0.12, length)
					var x_axis := span/model.size.x
					var z_axis := x_axis.normalized().cross(Vector3.UP).normalized()
					var fitted := Basis(x_axis, Vector3.UP*sag, z_axis)
					var left := Vector3(model.position.x, 0, 0)  # the model's top ends lie on its x axis
					g.add_jungle_plant(plants, kind, Transform3D(fitted, at-Vector3.UP*0.08-fitted*left))
					counts.hanging += 1
					continue
				g.add_jungle_plant(plants, kind, Transform3D(basis, at-Vector3.UP*0.1))
				counts.hanging += 1
	g.rng.state = saved
