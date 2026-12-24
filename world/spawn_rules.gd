extends RefCounted
# World v7 (owner, round 5): Rust-style spawn rules. Each plant family has rules for region, slope,
# height, distance to fresh water and shade; fitness() blends them softly (0..1), so plant communities
# fade into each other instead of stopping at a line. add_jungle_plant() keeps a plant with probability
# equal to its fitness, so every planting pass (drifts, banks, beds, glow groups) obeys the same rules
# while still growing in its own natural clusters.
#
# Rule fields (all optional):
#   regions  weight per region (GRASS, FOREST, WET, HIGH, BEACH); fitness uses the blended region weights
#   slope    max ground grade (rise over run) before it fades out
#   height   [min, max] metres above sea
#   water    [near, far]: fades in from `near` metres from fresh water and out by `far`
#   shade    +1 wants canopy shade, -1 wants open sun, 0 doesn't care

var g
const R_GRASS := 0
const R_FOREST := 1
const R_WET := 2
const R_HIGH := 3
const R_BEACH := 4

# First match wins (checked in order, by a word in the model's name).
const RULES := [
	["Glow", {"regions": [0.1, 1.0, 0.8, 0.6, 0.0], "slope": 0.6, "shade": 1.0}],
	["Mushroom", {"regions": [0.1, 1.0, 0.8, 0.6, 0.0], "slope": 0.6, "shade": 1.0}],
	["Mangrove", {"regions": [0.0, 0.2, 1.0, 0.0, 0.5], "water": [-5.0, 10.0]}],
	["Reed", {"regions": [0.4, 0.4, 1.0, 0.2, 0.3], "water": [-3.0, 5.0]}],
	["Lily", {"regions": [0.6, 0.6, 1.0, 0.4, 0.2], "water": [-6.0, 4.0]}],
	["Bank", {"regions": [0.6, 1.0, 1.0, 0.6, 0.2], "water": [-1.0, 9.0]}],
	["Brookwort", {"regions": [0.6, 1.0, 1.0, 0.6, 0.2], "water": [-1.0, 9.0]}],
	["Marsh", {"regions": [0.2, 0.3, 1.0, 0.1, 0.2], "water": [-2.0, 12.0]}],
	["Star Lily", {"regions": [1.0, 0.3, 0.3, 0.3, 0.2], "slope": 0.5, "shade": -1.0}],
	["Bract", {"regions": [1.0, 0.6, 0.4, 0.3, 0.2], "shade": -0.5}],
	["Hairgrass", {"regions": [1.0, 0.3, 0.6, 0.5, 0.4], "shade": -1.0}],
	["Heather", {"regions": [0.5, 0.2, 0.0, 1.0, 0.2], "height": [12.0, 200.0]}],
	["Cushion", {"regions": [0.4, 0.2, 0.0, 1.0, 0.2], "height": [12.0, 200.0]}],
	["Fern", {"regions": [0.3, 1.0, 0.8, 0.8, 0.0], "slope": 0.8, "shade": 0.6}],
	["Moss", {"regions": [0.2, 1.0, 0.8, 1.0, 0.0], "shade": 0.8}],
	["Monstera", {"regions": [0.1, 1.0, 0.8, 0.3, 0.0], "shade": 0.8, "height": [-1.0, 40.0]}],
	["Elephant Ear", {"regions": [0.1, 1.0, 1.0, 0.2, 0.0], "water": [-1.0, 40.0]}],
	["Palm", {"regions": [0.4, 0.8, 0.4, 0.3, 1.0]}],
]

func setup(game) -> void:
	g = game

func rule_for(kind: String) -> Dictionary:
	for entry in RULES:
		if kind.contains(entry[0]):
			return entry[1]
	return {}

func fitness(kind: String, p: Vector3) -> float:
	var rule := rule_for(kind)
	if rule.is_empty():
		return 1.0
	var fit := 1.0
	if rule.has("regions"):
		var w: Array = rule.regions
		var total := 0.0
		var sum := 0.0
		for r in range(5):
			var weight: float = g.gen.weight(p, r)
			total += weight
			sum += weight*float(w[r])
		fit *= clampf(sum/maxf(total, 0.001), 0.0, 1.0)
	if rule.has("slope"):
		fit *= 1.0-smoothstep(float(rule.slope)*0.7, float(rule.slope), g.gen.slope_at(p))
	if rule.has("height"):
		var h: float = p.y
		fit *= smoothstep(rule.height[0]-3.0, rule.height[0]+3.0, h)*(1.0-smoothstep(rule.height[1]-5.0, rule.height[1]+5.0, h))
	if rule.has("water"):
		var d: float = g.freshwater_distance(p)
		fit *= smoothstep(rule.water[0]-2.0, rule.water[0]+0.5, d)*(1.0-smoothstep(rule.water[1]*0.6, rule.water[1], d))
	if rule.has("shade"):
		var shade: float = g.regional_cover(p)
		var want: float = rule.shade
		fit *= lerpf(1.0, shade, maxf(want, 0.0))*lerpf(1.0, 1.0-shade*0.85, maxf(-want, 0.0))
	return fit
