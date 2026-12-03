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
				g.add_jungle_plant(plants, kind, Transform3D(turn.scaled(Vector3.ONE*rng.randf_range(0.7, 1.1)), spot))
				counts.glowing += 1
			elif rng.randf() < 0.55 and not on_top.is_empty():
				var kind: String = on_top[rng.randi()%on_top.size()]
				g.add_jungle_plant(plants, kind, Transform3D(turn.scaled(Vector3.ONE*rng.randf_range(0.6, 1.0)), at+Vector3.UP*0.12))
				counts.epiphytes += 1
			elif not hanging.is_empty():
				var kind: String = hanging[rng.randi()%hanging.size()]
				var length := rng.randf_range(0.8, 1.6)
				g.add_jungle_plant(plants, kind, Transform3D(turn.scaled(Vector3(1.0, length, 1.0)), at-Vector3.UP*0.1))
				counts.hanging += 1
	g.rng.state = saved
