extends Node
# The island's water (water update, phases 2-3; see WATER-PLAN.md). One place that knows, everywhere:
# what water is there (sea, lake, marsh, river, pool), its surface (with the sea's moving waves and the
# tide), its depth and its flow. The shaders, swimming, currents, floating things, the raft and the
# creatures all ask here, so what you see is what carries you.
#
#   Seabed      the open sea now shelves away from the shore to about 30 m (island.elevation calls
#               shape_seabed); before, it was 1.7 m deep everywhere.
#   Lagoon      a showcase lagoon on the coast behind the crash (where the old dock was): sand flats,
#               coral heads, a sand cay, a reef crest where waves break, a channel, a drop-off.
#   Water map   a texture over the island the shaders read: surface height, sea flag, wave exposure,
#               reef mask (water_common.gdshaderinc).
#   Sea         a grid that follows the camera (moving waves) inside a far ring to the horizon.
#   Underwater  a full-screen view with distance fog by colour channel and light shafts.
#   Ripples     a wave-equation simulation on a grid round the player: steps, strokes, splashes, rain,
#               creatures and the raft all disturb it; at night it glows with plankton.
#   Swimming    look to steer: WASD where you look, Space up, C down, Shift fast stroke (stamina);
#               you float at the surface while you have stamina, sink slowly without; currents push.

enum { NONE = -1, SEA = 0, LAKE = 1, MARSH = 2, RIVER = 3, POOL = 4 }
const Prefs := preload("res://ui/prefs.gd")  # key bindings (swim up, dive and sprint follow rebinding)
const SEA_BASE := -1.22
const MOUTH := 4.0         # this far from the coast a river at sea level becomes the sea
# Must match WAVES in water_common.gdshaderinc: x, z direction, wavelength (m), amplitude (m).
const WAVES := [Vector4(0.94, 0.34, 38.0, 0.30), Vector4(0.61, 0.79, 21.0, 0.17), Vector4(-0.28, 0.96, 13.0, 0.09),
	Vector4(0.98, -0.19, 7.5, 0.05), Vector4(0.36, 0.93, 4.2, 0.028)]
const SWIM_DEPTH := 1.25            # water deeper than this floats you
const DEEP_FOR_CREATURES := 0.95    # land creatures won't go into water deeper than this
const MAP_RES := 384
const MAP_SIZE := 2600.0
const LAGOON_HALF := 150.0          # half the lagoon's length along the coast
const LAGOON_MID := 50.0            # metres offshore to the middle of the lagoon oval
const LAGOON_OUT := 64.0            # half its depth out to sea (the reef crest sits near 0.9 of this out)
const REEF_AT := 108.0              # about how far offshore the reef crest is, straight out from the middle
const CLARITY := {SEA: 30.0, LAKE: 15.0, MARSH: 3.5, RIVER: 5.0, POOL: 9.0}  # v9 swamp: murky green water over a muddy bed
const SCATTER := {SEA: Color(0.02, 0.13, 0.27), LAKE: Color(0.03, 0.17, 0.14), MARSH: Color(0.10, 0.17, 0.09),
	RIVER: Color(0.07, 0.13, 0.09), POOL: Color(0.04, 0.16, 0.15)}
# The haze you swim through (lighter than the colour the deep water shows from above). GLOOM (island.gd) muddies all of
# these: see clearness() and murk().
const UNDER_FOG := {SEA: Color(0.07, 0.34, 0.52), LAKE: Color(0.08, 0.3, 0.25), MARSH: Color(0.13, 0.16, 0.08),
	RIVER: Color(0.12, 0.17, 0.1), POOL: Color(0.08, 0.28, 0.27)}

var g  # island.gd
var time := 0.0
var sea_state := 0.65  # cohesion pass: a calm sea on a fair day (see _process)
var map_origin := Vector2(-MAP_SIZE*0.5, -MAP_SIZE*0.5)
var map_image: Image
var shared := {}  # kind of body -> its material (make_material)
var ssr_steps := 10
# Lagoon frame
var lagoon_on := false
var lagoon_center := Vector3.ZERO   # on the shoreline
var lagoon_out := Vector3.FORWARD   # seaward
var lagoon_along := Vector3.RIGHT
var channel_b := 0.0                # where the channel cuts the reef (along the coast)
var river_end := [INF, INF]         # where each river reaches the sea (island.build_stream stops its ribbon there)
var cay := Vector2.ZERO             # (offshore, along) of the sand cay
var lagoon_phase := Vector3.ZERO    # wobble of the lagoon oval
# Sea surface
var sea_near: MeshInstance3D
var sea_far: MeshInstance3D
var sea_mat: ShaderMaterial
var grid_subdivisions := 170
# Underwater view
var under_quad := MeshInstance3D.new()
var under_mat := ShaderMaterial.new()
var specks := GPUParticles3D.new()   # what floats in the water round you, and shows up in your flashlight
var underwater := false
var camera_body := NONE
var shafts := 1.0
var light_left := 1.0             # how much daylight or moonlight reaches your eyes: less the deeper you dive
# Ripples
var ripple_res := 256
var ripple_size := 32.0
var ripple_viewports: Array[SubViewport] = []
var ripple_mats: Array[ShaderMaterial] = []
var ripple_current := 0
var ripple_center := Vector2.ZERO
var ripple_resets := 0           # steps since the ripple buffers were cleared (see update_ripples)
var drops: Array[Vector4] = []
var rain_timer := 0.0
# Swimming
var swimming := false
var was_in_water := false
var stroke_timer := 0.0
var head_under := false
var splash_pending := 0.0

func setup(game) -> void:
	g = game

# How far you can see through it, in metres: at full gloom a third of what the clear tropical water allowed.
func clearness(body: int) -> float:
	return maxf(CLARITY[body]*lerpf(1.0, 0.34, g.GLOOM), 2.5)

func murk(clear: Color) -> Color:
	var grey := clear.get_luminance()*0.55
	return clear.lerp(Color(grey*0.78, grey, grey*0.86), g.GLOOM)

# ---- queries -------------------------------------------------------------------------------------

func exposure_at(p: Vector3) -> float:
	if map_image == null:
		return 1.0
	var uv := (Vector2(p.x, p.z)-map_origin)/MAP_SIZE*MAP_RES-Vector2(0.5, 0.5)
	if uv.x < 0.0 or uv.y < 0.0 or uv.x >= MAP_RES-1 or uv.y >= MAP_RES-1:
		return 1.0
	var i := Vector2i(floori(uv.x), floori(uv.y))
	var f := uv-Vector2(i)
	var a := map_image.get_pixel(i.x, i.y)
	var b := map_image.get_pixel(i.x+1, i.y)
	var c := map_image.get_pixel(i.x, i.y+1)
	var d := map_image.get_pixel(i.x+1, i.y+1)
	var m := a.lerp(b, f.x).lerp(c.lerp(d, f.x), f.y)
	# The swell only where the map says sea (G), as in water.gdshader: rivers and pools at sea level below the
	# coastal falls used to heave with it (owner, 4 Dec 2026: "the water downstream of a waterfall moves like
	# a wave").
	return minf(m.b, 1.0)*smoothstep(0.0, 0.5, m.g)

func wave_height(p: Vector3, scale: float) -> float:
	var h := 0.0
	for w in WAVES:
		var k: float = TAU/w.z
		var phase: float = (w.x*p.x+w.y*p.z)*k-sqrt(9.81*k)*time
		h += w.w*(sin(phase)-0.18*cos(2.0*phase))
	return h*scale

func sea_surface(p: Vector3) -> float:
	return SEA_BASE+g.sea_offset+wave_height(p, sea_state*exposure_at(p))

# How far the sea is above its calm level here, now.
func swell(p: Vector3) -> float:
	return wave_height(p, sea_state*exposure_at(p))

func lake_index(p: Vector3) -> int:
	for i in range(g.swamps.size()):
		var marsh: Vector3 = g.swamps[i]
		var delta: Vector2 = Vector2(p.x-marsh.x, p.z-marsh.z)/g.basin_sizes[i]
		if delta.length() < 0.98*g.shore_scale(i, atan2(delta.y, delta.x)):
			return i
	return -1

func lake_level(i: int) -> float:
	return -0.23+(g.fall_height if i == 1 else 0.0)

# The height of a river's water. A river that comes down to about sea level follows the tide in its last stretch, and a
# high tide lifts all its low reaches. water.gdshader draws the same.
func river_surface(level: float, coast: float) -> float:
	var sea: float = SEA_BASE+g.sea_offset
	return maxf(lerpf(level, sea, near_mouth(level, coast)), sea)

# How much the tide moves it, 0 to 1. Rivers that drop over the beach keep their own height to the end.
func near_mouth(level: float, coast: float) -> float:
	return (1.0-smoothstep(MOUTH+6.0, MOUTH+36.0, coast))*(1.0-smoothstep(0.25, 0.4, level-SEA_BASE))

# Where a river is the sea.
func is_mouth(level: float, coast: float) -> bool:
	return coast < MOUTH and level < SEA_BASE+0.4

# The water at p: {"type", "surface", "flow"} (type NONE where there is none). Lakes, the pool and the
# rivers sit above the sea, so they are checked first.
func body_at(p: Vector3) -> Dictionary:
	# World v7: rivers, lakes and wetland pools are the generator's water cells.
	var kind: int = g.gen.water_kind_at(p)
	var wet_level: float = g.gen.water_level_at(p)
	if kind == g.gen.NONE:
		var edge: Vector2 = g.gen.edge_water(p)  # v8: the water's edge reaches into the bank, as drawn
		if int(edge.x) != g.gen.NONE:
			kind = int(edge.x)
			wet_level = edge.y
	if kind != g.gen.NONE:
		if kind == g.gen.RIVER:
			var coast: float = g.gen.coast_at(p)
			if not is_mouth(wet_level, coast):
				return {"type": RIVER, "surface": river_surface(wet_level, coast), "flow": g.gen.flow_at(p)}
		else:
			return {"type": LAKE if kind == g.gen.LAKE else MARSH, "surface": wet_level, "flow": Vector3.ZERO}
	var i := lake_index(p)
	if i >= 0 and false:  # (the old elliptical basins: replaced by the generator's lakes)
		return {"type": LAKE if g.basin_sizes[i].x > 25.0 or i == g.swamps.size()-1 else MARSH, "surface": lake_level(i), "flow": Vector3.ZERO}
	if g.fall_height > 0.0 and Vector2(p.x-g.plunge_pool.x, p.z-g.plunge_pool.z).length() < 12.5:
		return {"type": POOL, "surface": g.plunge_pool.y, "flow": Vector3.ZERO}
	var cascade: int = g.cascade_at(p)  # world update: the pools under the mesa waterfalls
	if cascade >= 0:
		return {"type": POOL, "surface": float(g.cascades[cascade][2]), "flow": Vector3.ZERO}
	var v: float = p.dot(g.side)
	var sign_v := 1.0 if v >= 0.0 else -1.0
	var mouth: float = g.river_mouth[0 if v >= 0.0 else 1]
	if absf(v) > g.river_origin(v)+4.0 and absf(v) < minf(mouth, river_end[0 if v >= 0.0 else 1]) and absf(p.dot(g.axis)-g.river_center(v)) < 9.0:
		var level: float = g.river_level(v)
		if level > SEA_BASE+g.sea_offset+0.05:
			return {"type": RIVER, "surface": level, "flow": river_flow(v, sign_v)}
	var down: float = (p-g.lake_outlet).dot(g.outlet_direction)
	if down > 0.0 and down < g.outlet_length and absf((p-g.outlet_point(down)).dot(g.outlet_side)) < 9.0:
		var level := lerpf(-0.23, SEA_BASE, down/g.outlet_length)
		if level > SEA_BASE+g.sea_offset+0.05:
			return {"type": RIVER, "surface": level, "flow": g.outlet_direction*1.1}
	var sea := sea_surface(p)
	if g.coast_depth(p) < 30.0 and g.ground_surface_height(p) < sea:
		return {"type": SEA, "surface": sea, "flow": lagoon_current(p)}
	return {"type": NONE, "surface": -100.0, "flow": Vector3.ZERO}

func surface_at(p: Vector3) -> float:
	return body_at(p).surface

func depth_at(p: Vector3) -> float:
	var b := body_at(p)
	if b.type == NONE:
		return 0.0
	return maxf(b.surface-g.ground_surface_height(p), 0.0)

func too_deep(p: Vector3) -> bool:
	return depth_at(p) > DEEP_FOR_CREATURES

# River flow: down the channel, faster where the bed drops (white water above the falls).
func river_flow(v: float, sign_v: float) -> Vector3:
	var a: Vector3 = g.axis*g.river_center(v)+g.side*v
	var b: Vector3 = g.axis*g.river_center(v+sign_v*2.0)+g.side*(v+sign_v*2.0)
	var dir := (b-a).normalized()
	return dir*river_speed(v, sign_v)

func river_speed(v: float, sign_v: float) -> float:
	var slope: float = (g.river_level(v)-g.river_level(v+sign_v*3.0))/3.0
	return clampf(0.9+slope*16.0, 0.9, 4.2)

# A gentle rip current seaward through the reef channel.
func lagoon_current(p: Vector3) -> Vector3:
	if not lagoon_on:
		return Vector3.ZERO
	var rel := p-lagoon_center
	var b := rel.dot(lagoon_along)
	var a := rel.dot(lagoon_out)
	if absf(b-channel_b) < 12.0 and a > 50.0 and a < REEF_AT+30.0:
		return lagoon_out*0.7
	return Vector3.ZERO

# ---- seabed and the showcase lagoon (called from island.elevation) -------------------------------

func seaward(p: Vector3) -> Vector3:
	var grad := Vector3(g.coast_depth(p+Vector3.RIGHT)-g.coast_depth(p+Vector3.LEFT), 0,
		g.coast_depth(p+Vector3.BACK)-g.coast_depth(p+Vector3.FORWARD))
	return -grad.normalized() if grad.length() > 0.001 else -g.axis

# A stretch of coast near the crash that faces open ocean: walk out from the crash in every direction
# to the shoreline, and keep the one with clear sea straight out for 260 m (no bay, no far shore).
func plan_lagoon() -> void:
	var best := Vector3.INF
	var best_out: Vector3 = -g.axis
	var best_score := -INF
	# Owner (world v7): the showcase lagoon sits at a river mouth when one meets open coast.
	var mouths: Array[Vector2] = []
	for r in g.gen.rivers:
		var pts: PackedVector3Array = r.points
		var widths: PackedFloat32Array = r.widths
		if widths[widths.size()-1] >= 6.0 and g.gen.coast_at(pts[pts.size()-1]) < 10.0:
			mouths.append(Vector2(pts[pts.size()-1].x, pts[pts.size()-1].z))
	for k in range(72):
		var dir := Vector3(cos(k*TAU/72.0), 0, sin(k*TAU/72.0))
		var p := Vector3.ZERO
		var found := false
		for step in range(300):  # world v7: a 2 km island
			p = dir*(60.0+step*4.0)
			if g.coast_depth(p) < 0.0:
				found = true
				break
		if not found:
			continue
		var out := seaward(p)
		var open := true
		for d in range(20, 280, 20):
			if g.coast_depth(p+out*d) > -d*0.45:
				open = false
				break
		# v8: and open water across the lagoon's width (on the smaller island a headland beside a curved bay
		# could stand inside the lagoon's footprint).
		var along := out.cross(Vector3.UP)
		for b in range(-120, 121, 30):
			if g.coast_depth(p+out*LAGOON_MID+along*b) > -4.0:
				open = false
				break
		var reach := Vector2(p.x, p.z).length()
		if not open or reach < 120.0 or reach > 1250.0:
			continue
		var score := -reach*0.02-out.dot(g.axis)*0.5  # nearer the middle distance, facing away from the far end
		var mouth_d := INF
		for m in mouths:
			mouth_d = minf(mouth_d, m.distance_to(Vector2(p.x, p.z)))
		score += 14.0*(1.0-smoothstep(30.0, 220.0, mouth_d))
		if score > best_score:
			best_score = score
			best = p
			best_out = out
	if best == Vector3.INF:  # no open coast near the crash: fall back to the old dock's shore
		best = g.dock
		for i in range(80):
			best_out = seaward(best)
			if g.coast_depth(best) < 0.0:
				break
			best += best_out
	lagoon_center = Vector3(best.x, 0, best.z)
	lagoon_out = best_out
	lagoon_along = best_out.cross(Vector3.UP)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(g.world_seed)*1543+7
	channel_b = rng.randf_range(-60.0, 60.0)
	cay = Vector2(rng.randf_range(40.0, 62.0), channel_b+(55.0 if rng.randf() < 0.5 else -55.0))
	lagoon_phase = Vector3(rng.randf()*TAU, rng.randf()*TAU, rng.randf()*TAU)
	lagoon_on = true

# Lagoon coordinates of p: x = metres out from the lagoon's shoreline (following the beach close in,
# then straight out to sea, so a bay with land on its far side still gets its reef), y = metres along
# the coast, z = metres from the nearest land (negative inland). Also the lateral fade at the ends.
func lagoon_coords(p: Vector3, coast: float) -> Vector4:
	var rel := p-lagoon_center
	var straight := rel.dot(lagoon_out)
	var b := rel.dot(lagoon_along)
	var off := -coast
	var a := lerpf(off, straight, smoothstep(10.0, 40.0, straight))
	var lateral := 1.0-smoothstep(LAGOON_HALF-45.0, LAGOON_HALF, absf(b))
	return Vector4(a, b, off, lateral)

# The lagoon is an irregular oval laid along the coast: x = along the coast (b / LAGOON_HALF),
# y = out from its middle ((a - LAGOON_MID) / LAGOON_OUT), with a wobble by angle so no edge is straight.
# 0 at the middle, about 0.9 at the reef crest (a ring round its seaward side), above 1 outside.
func lagoon_r(a: float, b: float) -> float:
	var q := Vector2(b/LAGOON_HALF, (a-LAGOON_MID)/LAGOON_OUT)
	var angle := atan2(q.y, q.x)
	var wobble := 1.0+0.1*sin(3.0*angle+lagoon_phase.x)+0.06*sin(5.0*angle+lagoon_phase.y)+0.035*sin(9.0*angle+lagoon_phase.z)
	return q.length()/wobble

# Offshore the bed shelves away to about 30 m; inside the lagoon it is sculpted. Land is untouched.
func shape_seabed(p: Vector3, h: float, coast: float) -> float:
	if coast < -6.0:
		h -= smoothstep(-10.0, -45.0, coast)*9.0+smoothstep(-40.0, -105.0, coast)*18.0
	if not lagoon_on or coast > 6.0:
		return h
	var c := lagoon_coords(p, coast)
	var a := c.x
	var b := c.y
	var r := lagoon_r(a, b)
	if r > 1.65 or a < -6.0:
		return h
	var n1: float = g.terrain_noise.get_noise_2d(p.x*0.9, p.z*0.9)
	var n2: float = g.terrain_noise.get_noise_2d(p.x*2.3+50.0, p.z*2.3)
	var bed := -2.55-0.45*n1                                                 # pale sand flats
	var heads := smoothstep(0.38, 0.6, n2)*smoothstep(22.0, 36.0, a)*(1.0-smoothstep(0.74, 0.84, r))
	bed = lerpf(bed, -1.6-0.2*n1, heads)                                     # coral heads
	var cay_d := Vector2(a, b).distance_to(cay)
	bed = maxf(bed, lerpf(0.55, -2.6, smoothstep(7.0, 17.0, cay_d)))        # the sand cay
	var ring := smoothstep(0.8, 0.88, r)*(1.0-smoothstep(0.95, 1.02, r))*smoothstep(20.0, 40.0, a)
	bed = lerpf(bed, -1.45-0.12*n2, ring)                                    # reef crest, just awash
	bed = lerpf(bed, -24.0, smoothstep(0.98, 1.35, r)*smoothstep(15.0, 45.0, a))  # the drop-off
	var channel := (1.0-smoothstep(7.0, 13.0, absf(b-channel_b)))*smoothstep(LAGOON_MID, LAGOON_MID+30.0, a)
	bed = lerpf(bed, minf(bed, -6.5), channel)                               # the channel out through the reef
	# Every shore has a gentle beach for its first 16 m; past that the rule falls away fast so it never
	# floors the lagoon (it used to hold the whole bed at -2.55 m and cancel the drop-off).
	bed = maxf(bed, lerpf(0.35, -2.55, smoothstep(-4.0, 16.0, c.z))-maxf(c.z-16.0, 0.0)*1.5)
	if c.z < 0.0:
		bed = lerpf(h, bed, smoothstep(-6.0, 0.0, c.z))  # the last few metres of land ease into the beach
	return lerpf(h, bed, 1.0-smoothstep(1.35, 1.65, r))

# 0..1: coral heads and the reef crest (for coral placement, the shaders' reef mask and surf).
func reef_mask(p: Vector3) -> float:
	if not lagoon_on:
		return 0.0
	var c := lagoon_coords(p, g.coast_depth(p))
	var a := c.x
	var r := lagoon_r(a, c.y)
	if r > 1.05 or a < 15.0 or c.z < 8.0:
		return 0.0
	var n2: float = g.terrain_noise.get_noise_2d(p.x*2.3+50.0, p.z*2.3)
	var heads := smoothstep(0.38, 0.6, n2)*smoothstep(22.0, 36.0, a)*(1.0-smoothstep(0.74, 0.84, r))
	var ring := smoothstep(0.8, 0.88, r)*(1.0-smoothstep(0.95, 1.02, r))*smoothstep(20.0, 40.0, a)
	var channel := 1.0-smoothstep(7.0, 13.0, absf(c.y-channel_b))
	return clampf(maxf(heads, ring*(1.0-channel*smoothstep(LAGOON_MID, LAGOON_MID+30.0, a))), 0.0, 1.0)

# 0..1: the white-sand beach round the lagoon and on the cay (for the terrain shader).
func lagoon_beach(p: Vector3) -> float:
	if not lagoon_on:
		return 0.0
	var c := lagoon_coords(p, g.coast_depth(p))
	var near := 1.0-smoothstep(1.15, 1.45, lagoon_r(maxf(c.x, 0.0), c.y))
	var shore := smoothstep(-16.0, -6.0, c.z)
	var cay_d := Vector2(c.x, c.y).distance_to(cay)
	return maxf(shore*near, 1.0-smoothstep(12.0, 20.0, cay_d))

func in_lagoon(p: Vector3) -> bool:
	if not lagoon_on:
		return false
	var c := lagoon_coords(p, g.coast_depth(p))
	return c.x > -10.0 and lagoon_r(c.x, c.y) < 0.86

# A 128 m terrain tile far out at sea can be skipped when its whole seabed is down at the deep floor
# (nothing to see there through the water, and the deep floor stands in for it).
func deep_tile(corner: Vector3) -> bool:
	for offset in [Vector3(64, 0, 64), Vector3.ZERO, Vector3(128, 0, 0), Vector3(0, 0, 128), Vector3(128, 0, 128)]:
		if g.elevation(corner+offset) > -29.5:  # the deep shelf bottoms out at about -29.9, flush with the deep floor
			return false
	return true

# ---- building -------------------------------------------------------------------------------------

# Called once the terrain exists.
func build() -> void:
	bake_map()
	build_sea()
	build_underwater()
	build_ripples()
	var glow: Environment = g.atmosphere
	glow.glow_enabled = true
	glow.glow_hdr_threshold = 1.25  # only truly bright things bloom: plankton, glowing plants, the sun
	glow.glow_intensity = 0.85
	glow.glow_bloom = 0.0
	glow.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for level in range(7):
		glow.set_glow_level(level, 1.0 if level in [2, 3, 4] else 0.0)

func bake_map() -> void:
	map_image = Image.create(MAP_RES, MAP_RES, false, Image.FORMAT_RGBAF)
	var texel := MAP_SIZE/MAP_RES
	for z in range(MAP_RES):
		for x in range(MAP_RES):
			var p := Vector3(map_origin.x+(x+0.5)*texel, 0, map_origin.y+(z+0.5)*texel)
			var coast: float = g.coast_depth(p)
			var surface := -100.0
			var is_sea := 0.0
			var exposure := 1.0
			if coast < -60.0:
				surface = SEA_BASE
				is_sea = 1.0
			elif coast < 40.0 or g.freshwater_distance(p) < 15.0:
				var ground: float = g.ground_surface_height(p)
				var fresh: int = g.gen.water_kind_at(p)  # world v7: the generator's rivers, lakes and pools
				if fresh != g.gen.NONE and not (fresh == g.gen.RIVER and is_mouth(g.gen.water_level_at(p), coast-6.0)):  # (they overlap a little)
					surface = g.gen.water_level_at(p)
					exposure = 0.0  # fresh water never takes the sea's swell
				elif g.fall_height > 0.0 and Vector2(p.x-g.plunge_pool.x, p.z-g.plunge_pool.z).length() < 12.5:
					surface = g.plunge_pool.y
				elif g.cascade_at(p) >= 0:
					surface = float(g.cascades[g.cascade_at(p)][2])
				else:
					var river := body_at_static_river(p)
					if river > -99.0:
						surface = river
					elif ground < SEA_BASE+0.6 and coast < 30.0:
						surface = SEA_BASE
						is_sea = 1.0
				if is_sea > 0.0:
					var depth := SEA_BASE-ground
					exposure = clampf(0.12+depth/7.0, 0.12, 1.0)
					if in_lagoon(p):
						exposure = lerpf(exposure, 0.14, 0.9)
				elif surface < -99.0:
					exposure = 2.0+lagoon_beach(p)  # on land, B above 2 marks the lagoon's white sand
			# A: the reef, or below 0 where the tide fills a hollow behind the shore (still, dark water, not surf).
			map_image.set_pixel(x, z, Color(surface, is_sea, exposure, -smoothstep(5.0, 12.0, coast) if is_sea > 0.0 and coast > 5.0 else reef_mask(p)))
	var tex := ImageTexture.create_from_image(map_image)
	RenderingServer.global_shader_parameter_set("water_map", tex)
	RenderingServer.global_shader_parameter_set("water_map_rect", Vector4(map_origin.x, map_origin.y, MAP_SIZE, MAP_SIZE))

func body_at_static_river(p: Vector3) -> float:
	var v: float = p.dot(g.side)
	var mouth: float = g.river_mouth[0 if v >= 0.0 else 1]
	if absf(v) > g.river_origin(v)+4.0 and absf(v) < minf(mouth, river_end[0 if v >= 0.0 else 1]) and absf(p.dot(g.axis)-g.river_center(v)) < 9.0:
		var level: float = g.river_level(v)
		if level > SEA_BASE+0.05:
			return level
	var down: float = (p-g.lake_outlet).dot(g.outlet_direction)
	if down > 0.0 and down < g.outlet_length and absf((p-g.outlet_point(down)).dot(g.outlet_side)) < 9.0:
		return lerpf(-0.23, SEA_BASE, down/g.outlet_length)
	return -100.0

# The water material for a kind of body. Every stretch of that kind shares it: the ripple picture is another one each
# frame, and the engine then rebuilds every material that reads it (one for each of 84 stretches took 2 ms a frame).
func make_material(body: int) -> ShaderMaterial:
	if shared.has(body):
		return shared[body]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://water.gdshader")
	mat.set_shader_parameter("body", body)
	mat.set_shader_parameter("clarity", clearness(body)*lerpf(1.0, 0.5, g.GLOOM))  # from above it looks deeper than it is
	mat.set_shader_parameter("scatter_color", murk(SCATTER[body]))
	mat.set_shader_parameter("detail_map", preload("res://weather_noise.res"))
	if body == RIVER:
		mat.render_priority = 1  # over the sea, where one runs into the other
		mat.set_shader_parameter("falling", preload("res://world/ground/falling.webp"))
	mat.set_shader_parameter("ssr_steps", ssr_steps)
	shared[body] = mat
	return mat

func build_sea() -> void:
	sea_mat = make_material(SEA)
	sea_near = MeshInstance3D.new()
	var grid := PlaneMesh.new()
	grid.size = Vector2(256, 256)
	grid.subdivide_width = grid_subdivisions
	grid.subdivide_depth = grid_subdivisions
	sea_near.mesh = grid
	sea_near.material_override = sea_mat
	sea_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea_near.extra_cull_margin = 8.0
	g.add_child(sea_near)
	# The far ring: a square with a hole for the near grid, out to the horizon.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := 126.0
	var outer := 7000.0
	var corners_in := [Vector3(-inner, 0, -inner), Vector3(inner, 0, -inner), Vector3(inner, 0, inner), Vector3(-inner, 0, inner)]
	var corners_out := [Vector3(-outer, 0, -outer), Vector3(outer, 0, -outer), Vector3(outer, 0, outer), Vector3(-outer, 0, outer)]
	for k in range(4):
		var a: Vector3 = corners_in[k]
		var b: Vector3 = corners_in[(k+1)%4]
		var c: Vector3 = corners_out[(k+1)%4]
		var d: Vector3 = corners_out[k]
		for v in [a, d, c, a, c, b]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	sea_far = MeshInstance3D.new()
	sea_far.mesh = st.commit()
	sea_far.material_override = sea_mat
	sea_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea_far.extra_cull_margin = 50.0
	g.add_child(sea_far)
	sea_far.position.y = -0.06
	# The deep floor under the open sea where no terrain tiles are built: dark sand at 31 m, solid.
	var abyss := MeshInstance3D.new()
	var floor_plane := PlaneMesh.new()
	floor_plane.size = Vector2(9000, 9000)
	abyss.mesh = floor_plane
	var sand := StandardMaterial3D.new()
	sand.albedo_color = Color(0.42, 0.4, 0.34)
	sand.roughness = 1.0
	abyss.material_override = sand
	abyss.position.y = -30.0
	abyss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(abyss)
	var bottom := StaticBody3D.new()
	var plane_hit := CollisionShape3D.new()
	plane_hit.shape = WorldBoundaryShape3D.new()
	bottom.add_child(plane_hit)
	bottom.position.y = -30.0
	g.add_child(bottom)

func set_grid(subdivisions: int) -> void:
	grid_subdivisions = subdivisions
	if sea_near != null:
		var grid: PlaneMesh = sea_near.mesh
		grid.subdivide_width = subdivisions
		grid.subdivide_depth = subdivisions

func build_underwater() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	under_quad.mesh = quad
	under_mat.shader = preload("res://underwater.gdshader")
	under_mat.render_priority = 100
	under_quad.material_override = under_mat
	under_quad.extra_cull_margin = 16384.0
	under_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.camera.add_child(under_quad)
	under_quad.position = Vector3(0, 0, -0.2)
	under_quad.hide()
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(5.0, 3.5, 5.0)
	drift.gravity = Vector3(0, -0.012, 0)
	drift.spread = 180.0
	drift.initial_velocity_max = 0.09
	drift.scale_min = 0.35
	var dot := GradientTexture2D.new()
	dot.width = 16
	dot.height = 16
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var look := StandardMaterial3D.new()  # cut out, not see-through: the underwater view only knows solid things
	look.albedo_color = Color("8d8c7a")
	look.albedo_texture = dot
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	specks.process_material = drift
	specks.draw_pass_1 = QuadMesh.new()
	(specks.draw_pass_1 as QuadMesh).size = Vector2.ONE*0.014
	specks.material_override = look
	specks.amount = 420
	specks.lifetime = 9.0
	specks.preprocess = 9.0
	specks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	specks.emitting = false
	g.camera.add_child(specks)

func build_ripples() -> void:
	for i in range(2):
		var vp := SubViewport.new()
		vp.size = Vector2i(ripple_res, ripple_res)
		vp.use_hdr_2d = true
		vp.transparent_bg = false
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		var rect := ColorRect.new()
		rect.size = Vector2(ripple_res, ripple_res)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://ripple_sim.gdshader")
		mat.set_shader_parameter("texel", 1.0/ripple_res)
		rect.material = mat
		vp.add_child(rect)
		add_child(vp)
		ripple_viewports.append(vp)
		ripple_mats.append(mat)
	ripple_mats[0].set_shader_parameter("previous", ripple_viewports[1].get_texture())
	ripple_mats[1].set_shader_parameter("previous", ripple_viewports[0].get_texture())

func set_ripple_resolution(res: int, size: float) -> void:
	ripple_res = res
	ripple_size = size
	for i in range(ripple_viewports.size()):
		ripple_viewports[i].size = Vector2i(res, res)
		(ripple_viewports[i].get_child(0) as ColorRect).size = Vector2(res, res)
		ripple_mats[i].set_shader_parameter("texel", 1.0/res)

# ---- per frame ------------------------------------------------------------------------------------

func add_drop(at: Vector3, radius: float, strength: float) -> void:
	if drops.size() >= 32:
		return
	var uv := (Vector2(at.x, at.z)-(ripple_center-Vector2.ONE*ripple_size*0.5))/ripple_size
	if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
		return
	drops.append(Vector4(uv.x, uv.y, radius/ripple_size, strength))

func _process(delta: float) -> void:
	if g == null or sea_mat == null:
		return
	time += delta
	sea_state = lerpf(0.65, 2.5, g.weather_dim)  # cohesion pass (owner: calm water): a gentler swell on a fair day
	var cam: Vector3 = g.camera.global_position
	RenderingServer.global_shader_parameter_set("water_time", time)
	RenderingServer.global_shader_parameter_set("sea_level", SEA_BASE+g.sea_offset)
	RenderingServer.global_shader_parameter_set("sea_state", sea_state)
	var snap := 4.0
	sea_near.position = Vector3(snappedf(cam.x, snap), 0, snappedf(cam.z, snap))
	sea_far.position = Vector3(sea_near.position.x, -0.06, sea_near.position.z)
	# Underwater view.
	var body := body_at(cam)
	underwater = body.type != NONE and cam.y < body.surface-0.03
	camera_body = body.type if underwater else NONE
	light_left = exp(-(body.surface-cam.y)*0.16*g.GLOOM) if underwater else 1.0
	under_quad.visible = underwater
	specks.emitting = underwater
	specks.visible = underwater
	if underwater:
		under_mat.set_shader_parameter("clarity", clearness(body.type))
		under_mat.set_shader_parameter("fog_color", murk(UNDER_FOG[body.type]))
		under_mat.set_shader_parameter("surface_y", body.surface)
		under_mat.set_shader_parameter("shafts", shafts)
	update_ripples(delta)

func update_ripples(delta: float) -> void:
	if ripple_viewports.is_empty():
		return
	var p: Vector3 = g.player.position
	var texel := ripple_size/ripple_res
	var center := Vector2(snappedf(p.x, texel), snappedf(p.z, texel))
	var shift := (center-ripple_center)/ripple_size
	if shift.length() > 0.5:
		shift = Vector2.ZERO  # jumped (teleport): start over
		ripple_resets = 0
	ripple_center = center
	# Rain on the water.
	if g.weather_dim > 0.4:
		rain_timer -= delta
		while rain_timer <= 0.0 and drops.size() < 24:
			rain_timer += 0.012
			var r := Vector3(center.x+randf_range(-0.5, 0.5)*ripple_size, 0, center.y+randf_range(-0.5, 0.5)*ripple_size)
			add_drop(r, 0.09, randf_range(0.15, 0.4))
	ripple_current = 1-ripple_current
	var mat := ripple_mats[ripple_current]
	mat.set_shader_parameter("shift", shift)
	# The first steps clear both buffers: a new render target holds undefined memory (it read as huge
	# ripples, white foam all round the player).
	mat.set_shader_parameter("reset", ripple_resets < 4)
	ripple_resets += 1
	mat.set_shader_parameter("drop_count", drops.size())
	var packed := drops.duplicate()
	while packed.size() < 32:
		packed.append(Vector4.ZERO)
	mat.set_shader_parameter("drops", packed)
	drops.clear()
	ripple_viewports[ripple_current].render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.global_shader_parameter_set("ripple_tex", ripple_viewports[ripple_current].get_texture())
	RenderingServer.global_shader_parameter_set("ripple_rect", Vector4(center.x-ripple_size*0.5, center.y-ripple_size*0.5, ripple_size, ripple_size))

# ---- swimming (from island.step_world; returns true when it moved the player) ---------------------

func feet_in_water() -> Dictionary:
	var p: Vector3 = g.player.position
	var b := body_at(p)
	if b.type == NONE or p.y > b.surface-0.05:
		return {}
	# Standing on something (the lab floor, the jetty, a rock) the water is as deep as it is over your feet;
	# otherwise down to whatever is below you (a built floor or the ground).
	var player: CharacterBody3D = g.player
	b["depth"] = b.surface-(p.y if player.is_on_floor() else floor_below(p))
	return b

func wading() -> bool:
	var b := feet_in_water()
	return not b.is_empty() and b.depth < SWIM_DEPTH

func swim_step(delta: float, move: Vector3) -> bool:
	var player: CharacterBody3D = g.player
	var b := feet_in_water()
	var deep: bool = not b.is_empty() and b.depth > (SWIM_DEPTH-0.15 if swimming else SWIM_DEPTH)
	if not deep:
		if swimming and not b.is_empty():
			add_drop(player.position, 0.6, 0.8)
		swimming = false
		was_in_water = not b.is_empty()
		return false
	if not swimming:
		swimming = true
		# Into deep water: a splash, and a fall into it doesn't hurt.
		var speed_in: float = absf(player.velocity.y)
		add_drop(player.position, 0.9 if speed_in > 6.0 else 0.5, 2.2 if speed_in > 6.0 else 1.0)
		splash_pending = minf(speed_in, 14.0)
		if g.story != null:
			g.story.last_vy = 0.0
	g.crouched = false
	g.perch = null
	var basis: Basis = g.camera.global_basis
	var forward: Vector3 = -basis.z
	var right: Vector3 = basis.x
	var dir := forward*(-move.z)+right*move.x
	var up := float(Prefs.pressed("jump"))-float(Prefs.pressed("crouch"))  # rebindable, like walking
	var tired: bool = g.stamina <= 0.5
	var fast: bool = Prefs.pressed("sprint") and g.stamina > 4.0 and dir.length() > 0.1
	var speed: float = (3.3 if fast else 2.1)*(g.story.speed_factor() if g.story != null else 1.0)
	var vel: Vector3 = dir.normalized()*speed if dir.length() > 0.1 else Vector3.ZERO
	vel.y += up*1.9
	# Float: hold the head just above the waves while you have stamina; sink slowly without it.
	var surface: float = b.surface
	var head := player.position.y+1.42
	var diving: bool = up < 0.0 or (dir.length() > 0.1 and forward.y < -0.35 and move.z < 0.0)
	if tired:
		vel.y -= 0.5
	elif not diving:
		vel.y += clampf((surface+0.12-head)*3.2, -1.2, 1.8)
	vel += b.flow*(1.0 if b.type != SEA else 0.6)
	# Stamina: strokes cost a little, fast strokes a lot; white water drains it too.
	var drain := (16.0 if fast else (3.0 if dir.length() > 0.1 else 1.2))+(9.0 if b.flow.length() > 2.4 else 0.0)
	g.stamina = clampf(g.stamina-drain*delta, 0.0, 100.0)
	player.velocity = player.velocity.lerp(vel, minf(delta*5.0, 1.0))
	player.move_and_slide()
	# Climb out onto a ledge, rock or boards just above the surface.
	if player.is_on_wall() and dir.length() > 0.1 and head > surface-0.4:
		var flat := Vector3(dir.x, 0, dir.z).normalized()
		var lift := player.global_transform.translated(Vector3.UP*1.35)
		if not player.test_move(player.global_transform, Vector3.UP*1.35) and not player.test_move(lift, flat*0.6):
			player.global_position += Vector3.UP*1.35+flat*0.6
			player.velocity = Vector3.ZERO
			swimming = false
	# Strokes stir the water.
	stroke_timer -= delta
	if stroke_timer <= 0.0 and (dir.length() > 0.1 or absf(up) > 0.1):
		stroke_timer = 0.32 if fast else 0.55
		if head > surface-0.5:
			add_drop(player.position+forward*0.6, 0.35, 0.55 if fast else 0.35)
	head_under = g.camera.global_position.y < surface-0.03
	was_in_water = true
	return true

# Wading: the current pulls at you, and you leave a wake.
func wade_effects(delta: float, horizontal: Vector3) -> Vector3:
	var b := feet_in_water()
	if b.is_empty():
		return Vector3.ZERO
	if horizontal.length() > 0.5:
		stroke_timer -= delta
		if stroke_timer <= 0.0:
			stroke_timer = 0.28
			add_drop(g.player.position, 0.3, 0.3)
	return b.flow*0.6

# ---- quality --------------------------------------------------------------------------------------

func apply_quality(p: Dictionary) -> void:
	ssr_steps = p.get("ssr", 10)
	for mat: ShaderMaterial in shared.values():
		mat.set_shader_parameter("ssr_steps", ssr_steps)
	set_grid(p.get("sea_grid", 170))
	if not ripple_viewports.is_empty():
		set_ripple_resolution(p.get("ripple_res", 256), 32.0)
	shafts = 1.0 if p.get("shafts", true) else 0.0
	RenderingServer.global_shader_parameter_set("caustics_strength", lerpf(1.0, 0.35, g.GLOOM) if p.get("caustics", true) else 0.0)

# The first solid thing below p (a built floor, a jetty, the terrain), within 4 m; else the terrain.
func floor_below(p: Vector3) -> float:
	var ground: float = g.ground_surface_height(p)
	var space: PhysicsDirectSpaceState3D = g.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.3, p-Vector3.UP*4.0, 1)
	query.exclude = [g.player.get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	return maxf(ground, hit.position.y) if not hit.is_empty() else ground
