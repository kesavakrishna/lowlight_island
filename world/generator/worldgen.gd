extends RefCounted
# World v7: the island generator, rebuilt from scratch (WORLD-V7.md). A fixed pipeline, Rust-style, each
# step reading what the earlier ones made, all on one 4 m grid:
#   1 island    an irregular ~2 km island with headlands, bays and a few islets; signed coast distance
#   2 regions   grassland, forest & jungle, wetland, highlands & rock (Voronoi cells, warped borders),
#               assigned to meet the owner's mix; blended weights for smooth borders; beaches round the edge
#   3 height    shaped per region: rolling grassland, forest valleys, flat low wetland, stepped highland
#               plateaus with cliffs; the coast shelves into the sea
#   4 water     priority-flood + flow accumulation (8 m grid): rivers traced downhill from the highlands to
#               the sea, lakes in the hollows, waterfalls where a river drops; channels and lake beds carved;
#               wetland pools; one guaranteed great lake in the lowlands (the story's flooded lab)
#   5 topology  one bitmask per cell that every placer asks (Rust's topology map)
# Queries (bilinear unless noted): height_at, coast_at, weight(p, region), water_level_at, water_kind_at,
# flow_at, fresh_distance_at, slope_at, has(p, flag).

const CELL := 4.0
const N := 640
const ORIGIN := -1280.0
const SEA := -1.22
enum { GRASS = 0, FOREST = 1, WET = 2, HIGH = 3, BEACH = 4 }
const REGIONS := 5
enum { NONE = 0, LAKE = 1, MARSH = 2, RIVER = 3 }
# Topology flags.
const T_OCEAN := 1
const T_BEACH := 2
const T_COAST := 4
const T_RIVER := 8
const T_LAKE := 16
const T_MARSH := 32
const T_GRASS := 64
const T_FOREST := 128
const T_WETLAND := 256
const T_HIGHLAND := 512
const T_CLIFF := 1024
const T_STEEP := 2048
const T_BANK := 4096
const MIX := {GRASS: 0.35, FOREST: 0.30, WET: 0.10, HIGH: 0.15}  # of the land inside the beach band

var seed_value := 0
var rng := RandomNumberGenerator.new()
var height := PackedFloat32Array()
var coast := PackedFloat32Array()          # signed distance to the coast (m), + inland
var weights: Array[PackedFloat32Array] = []
var region := PackedByteArray()
var water_level := PackedFloat32Array()    # -100 where there is no fresh water
var water_kind := PackedByteArray()
var flow_x := PackedFloat32Array()
var flow_z := PackedFloat32Array()
var fresh_dist := PackedFloat32Array()     # distance to fresh water (m)
var topology := PackedInt32Array()
var rivers: Array = []                     # {points: PackedVector3Array (y = water level), widths, depths, falls: PackedInt32Array}
var lakes: Array = []                      # {center: Vector3 (y = level), radius: Vector2, cells: int, great: bool}
var falls: Array = []                      # {top: Vector3, foot: Vector3, drop: float, dir: Vector3}
var islets: Array[Vector3] = []            # x, radius, z
var seeds: Array = []                      # region cells: [Vector2 position, region]
var noise := {}

# Speed pass: every noise as a typed member (n2 looked each up in a dictionary on every call).
var nz_shape: FastNoiseLite
var nz_warp: FastNoiseLite
var nz_detail: FastNoiseLite
var nz_roll: FastNoiseLite
var nz_hill: FastNoiseLite
var nz_valley: FastNoiseLite
var nz_plateau: FastNoiseLite
var nz_ramp: FastNoiseLite
var nz_marsh: FastNoiseLite
var nz_beach: FastNoiseLite
var nz_delta: FastNoiseLite

func n2(key: String, x: float, z: float) -> float:
	return (noise[key] as FastNoiseLite).get_noise_2d(x, z)

func make_noise(key: String, frequency: float, octaves := 3) -> void:
	var f := FastNoiseLite.new()
	f.seed = rng.randi()
	f.frequency = frequency
	f.fractal_octaves = octaves
	noise[key] = f

func idx(x: int, z: int) -> int:
	return clampi(z, 0, N-1)*N+clampi(x, 0, N-1)

func cell_pos(x: int, z: int) -> Vector2:
	return Vector2(ORIGIN+x*CELL, ORIGIN+z*CELL)

# Load time: body(row) for every row. Each row reads shared data and writes only its own cells, through a local
# (writing a member or a list's element from many threads at once is a race), so the rows can run on worker
# threads: that cut a release build's load from about 64 to 53 s. They run on this thread because of a Godot bug
# (godotengine/godot#124010, in every release up to 4.8): the first time an untyped operator runs, a second thread
# can find its cache half written and call a null pointer. A `match` on named constants is such an operator:
# build_topology's crashed about one threaded build in a hundred (24 December 2026). The threaded version is in
# commit 2d6abc8 (in a debug build, loops calling the engine got at most 4 threads there): turn it back on once a
# Godot release fixes the bug.
func each_row(count: int, body: Callable, _calls_engine: bool) -> void:
	for row in count:
		body.call(row)

func build(seed_in: int) -> void:
	seed_value = seed_in
	rng.seed = seed_in
	var t0 := Time.get_ticks_msec()
	make_noise("shape", 0.0011, 3)
	make_noise("warp", 0.004, 2)
	make_noise("detail", 0.012, 3)
	make_noise("roll", 0.006, 3)
	make_noise("hill", 0.018, 2)
	make_noise("valley", 0.007, 3)
	make_noise("plateau", 0.004, 3)
	make_noise("ramp", 0.012, 2)
	make_noise("marsh", 0.03, 2)
	make_noise("beach", 0.008, 2)
	make_noise("delta", 0.03, 2)
	nz_shape = noise["shape"]
	nz_warp = noise["warp"]
	nz_detail = noise["detail"]
	nz_roll = noise["roll"]
	nz_hill = noise["hill"]
	nz_valley = noise["valley"]
	nz_plateau = noise["plateau"]
	nz_ramp = noise["ramp"]
	nz_marsh = noise["marsh"]
	nz_beach = noise["beach"]
	nz_delta = noise["delta"]
	var steps := {}
	var tick := Time.get_ticks_msec()
	build_island()
	steps["island"] = Time.get_ticks_msec()-tick; tick = Time.get_ticks_msec()
	build_regions()
	steps["regions"] = Time.get_ticks_msec()-tick; tick = Time.get_ticks_msec()
	build_height()
	steps["height"] = Time.get_ticks_msec()-tick; tick = Time.get_ticks_msec()
	build_water()
	steps["water"] = Time.get_ticks_msec()-tick; tick = Time.get_ticks_msec()
	soften_land()  # v8
	raise_banks()
	crash_pad()
	build_topology()
	steps["topology"] = Time.get_ticks_msec()-tick
	print("worldgen steps ", steps)
	print("worldgen: %d ms, %d rivers, %d lakes, %d falls" % [Time.get_ticks_msec()-t0, rivers.size(), lakes.size(), falls.size()])

# ---- 1 island ----------------------------------------------------------------------------------------
func build_island() -> void:
	var land := PackedFloat32Array()
	land.resize(N*N)
	var centre := Vector2.from_angle(rng.randf()*TAU)*180.0  # v8: scaled with the smaller island
	var lobes: Array = []
	for k in range(rng.randi_range(3, 5)):  # headlands push the coast out, bays pull it in
		lobes.append([rng.randf()*TAU, rng.randf_range(0.25, 0.6), rng.randf_range(-100.0, 95.0)])
	for k in range(rng.randi_range(3, 5)):
		var a := rng.randf()*TAU
		var r := rng.randf_range(830, 880)  # v8: the same gap beyond the smaller island's coast as before (was 1010-1060)
		islets.append(Vector3(centre.x+cos(a)*r, rng.randf_range(35, 80), centre.y+sin(a)*r))
	each_row(N, func(z: int) -> void:
		for x in range(N):
			var p := cell_pos(x, z)
			var w := Vector2(nz_warp.get_noise_2d(p.x, p.y), nz_warp.get_noise_2d(p.x+500, p.y-300))*90.0
			var q := p+w-centre  # the island is off-centre, so the crash site (origin) is in the lowlands
			var ang := atan2(q.y, q.x)
			var radius := 650.0+70.0*nz_shape.get_noise_2d(cos(ang)*400.0, sin(ang)*400.0)  # v8 (owner): about 1.5 km of land (was 840 + 90: about 2 km)
			for lobe in lobes:
				var d := absf(angle_difference(ang, lobe[0]))
				radius += float(lobe[2])*exp(-d*d/(float(lobe[1])*float(lobe[1])))
			var v := radius-q.length()
			for islet in islets:
				v = maxf(v, islet.y-Vector2(p.x-islet.x, p.y-islet.z).length())
			land[z*N+x] = v, true)
	# Signed distance to the coast (two-pass chamfer on the land mask), + inland, - offshore.
	coast = chamfer(land)

func chamfer(field: PackedFloat32Array) -> PackedFloat32Array:
	var inside := PackedFloat32Array()
	var outside := PackedFloat32Array()
	inside.resize(N*N)
	outside.resize(N*N)
	for i in range(N*N):
		inside[i] = 1e6 if field[i] > 0.0 else 0.0
		outside[i] = 1e6 if field[i] <= 0.0 else 0.0
	for d: PackedFloat32Array in [inside, outside]:
		var a := CELL
		var b := CELL*1.4142
		for z in range(N):
			for x in range(N):
				var i := z*N+x
				var v := d[i]
				if v == 0.0:
					continue
				if x > 0: v = minf(v, d[i-1]+a)
				if z > 0:
					v = minf(v, d[i-N]+a)
					if x > 0: v = minf(v, d[i-N-1]+b)
					if x < N-1: v = minf(v, d[i-N+1]+b)
				d[i] = v
		for z in range(N-1, -1, -1):
			for x in range(N-1, -1, -1):
				var i := z*N+x
				var v := d[i]
				if v == 0.0:
					continue
				if x < N-1: v = minf(v, d[i+1]+a)
				if z < N-1:
					v = minf(v, d[i+N]+a)
					if x < N-1: v = minf(v, d[i+N+1]+b)
					if x > 0: v = minf(v, d[i+N-1]+b)
				d[i] = v
	var out := PackedFloat32Array()
	out.resize(N*N)
	for i in range(N*N):
		out[i] = inside[i]-CELL*0.5 if inside[i] > 0.0 else -outside[i]+CELL*0.5
	return out

# ---- 2 regions ---------------------------------------------------------------------------------------
const BEACH_BASE := {GRASS: 30.0, FOREST: 18.0, WET: 8.0, HIGH: 4.0}  # beach width by region (m)

func build_regions() -> void:
	# Region cells: Poisson-ish seeds over the land, then ranked into types to meet the mix.
	var points: Array[Vector2] = []
	for attempt in range(6000):
		var p := Vector2(rng.randf_range(-1100, 1100), rng.randf_range(-1100, 1100))
		if sample(coast, p) < 30.0:
			continue
		var ok := true
		for q in points:
			if p.distance_squared_to(q) < 150.0*150.0:
				ok = false
				break
		if ok:
			points.append(p)
	# Area per seed (nearest-seed counting on a coarse grid).
	var area := PackedFloat32Array()
	area.resize(points.size())
	# Nearest seed on a 16 m grid (the blur below smooths the borders), warped for natural edges.
	const CN := N/4
	var coarse := PackedInt32Array()
	coarse.resize(CN*CN)
	each_row(CN, func(z: int) -> void:
		for x in range(CN):
			var p := cell_pos(x*4+2, z*4+2)
			p += Vector2(nz_warp.get_noise_2d(p.x*1.7, p.y*1.7), nz_warp.get_noise_2d(p.x*1.7+90, p.y*1.7-40))*60.0  # natural borders
			var best := 0
			var bd := INF
			for k in range(points.size()):
				var d := p.distance_squared_to(points[k])
				if d < bd:
					bd = d
					best = k
			coarse[z*CN+x] = best, true)
	var owner := PackedInt32Array()
	owner.resize(N*N)
	each_row(N, func(z: int) -> void:
		for x in range(N):
			var i := z*N+x
			if coast[i] <= 0.0:
				owner[i] = -1
				continue
			# Speed-pass fix (organic borders): the nearest seed per 4 m cell, among the owners of the 3x3
			# coarse cells around it, with the same broad warp plus a finer one, so edges wander instead of
			# stepping on the 16 m grid.
			var cxi := mini(x/4, CN-1)
			var czi := mini(z/4, CN-1)
			var best := coarse[czi*CN+cxi]
			var p := cell_pos(x, z)
			p += Vector2(nz_warp.get_noise_2d(p.x*1.7, p.y*1.7), nz_warp.get_noise_2d(p.x*1.7+90, p.y*1.7-40))*60.0
			p += Vector2(nz_detail.get_noise_2d(p.x*1.3, p.y*1.3), nz_detail.get_noise_2d(p.x*1.3-50, p.y*1.3+70))*14.0
			var bd := p.distance_squared_to(points[best])
			for oz in range(-1, 2):
				for ox in range(-1, 2):
					var k := coarse[clampi(czi+oz, 0, CN-1)*CN+clampi(cxi+ox, 0, CN-1)]
					if k != best:
						var d := p.distance_squared_to(points[k])
						if d < bd:
							bd = d
							best = k
			owner[i] = best, true)
	for i in range(N*N):  # area per seed, counted in the same order as before
		if owner[i] >= 0:
			area[owner[i]] += 1.0
	var total := 0.0
	for a in area:
		total += a
	var kind := PackedInt32Array()
	kind.resize(points.size())
	kind.fill(-1)
	var crash := 0
	for k in range(points.size()):
		if points[k].length() < points[crash].length():
			crash = k
	# Highlands: the most inland cells, in one or two massifs (inland distance plus a broad noise).
	var score_high := func(k: int) -> float: return sample(coast, points[k])+400.0*nz_plateau.get_noise_2d(points[k].x*0.3, points[k].y*0.3)
	var score_wet := func(k: int) -> float: return -sample(coast, points[k])+300.0*nz_marsh.get_noise_2d(points[k].x*0.05, points[k].y*0.05)
	var score_forest := func(k: int) -> float: return nz_valley.get_noise_2d(points[k].x*0.4, points[k].y*0.4)
	# Owner, round 3: highlands meet the sea somewhere, as a headland of sea cliffs (and stacks offshore).
	var headland := -1
	for k in range(points.size()):
		if k != crash and sample(coast, points[k]) < 110.0 and points[k].length() > 300.0:
			if headland < 0 or nz_plateau.get_noise_2d(points[k].x*0.3, points[k].y*0.3) > nz_plateau.get_noise_2d(points[headland].x*0.3, points[headland].y*0.3):
				headland = k
	if headland >= 0:
		kind[headland] = HIGH
	for spec in [[HIGH, score_high], [WET, score_wet], [FOREST, score_forest]]:
		var order: Array = range(points.size())
		var scorer: Callable = spec[1]
		order.sort_custom(func(a: int, b: int) -> bool: return scorer.call(a) > scorer.call(b))
		var got := 0.0 if spec[0] != HIGH or headland < 0 else area[headland]
		for k in order:
			if got >= MIX[spec[0]]*total:
				break
			if kind[k] != -1 or k == crash:
				continue
			kind[k] = spec[0]
			got += area[k]
	for k in range(points.size()):
		if kind[k] == -1:
			kind[k] = GRASS
		seeds.append([points[k], kind[k]])
	# One-hot regions, beach band at the coast, then blurred into weights (smooth ~40 m borders).
	region.resize(N*N)
	weights.clear()
	for r in range(REGIONS):
		var w := PackedFloat32Array()
		w.resize(N*N)
		weights.append(w)
	each_row(N, func(z: int) -> void:
		var regions_row := region  # threads write cells through a local, never the member itself
		for x in range(N):
			var i := z*N+x
			var p := cell_pos(x, z)
			var r := GRASS
			if owner[i] >= 0:
				r = kind[owner[i]]
			# Coast by region (owner, round 3): wide sandy beaches by grassland, a narrower strand by forest,
			# a thin muddy edge by wetland (mangroves), almost none under the highland sea cliffs.
			var beach_width: float = BEACH_BASE.get(r, 26.0)+(14.0 if r == GRASS else 6.0)*nz_beach.get_noise_2d(p.x, p.y)
			if coast[i] < beach_width:
				r = BEACH
			regions_row[i] = r
			var w: PackedFloat32Array = weights[r]  # (weights[r][i] = ... would also write the list back: a race)
			w[i] = 1.0, true)
	for r in range(REGIONS):
		weights[r] = blur(blur(weights[r], 6), 6)

func blur(src: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(N*N)
	var out := PackedFloat32Array()
	out.resize(N*N)
	var span := 2*radius+1
	each_row(N, func(z: int) -> void:
		var acc := 0.0
		for x in range(-radius, radius+1):
			acc += src[z*N+clampi(x, 0, N-1)]
		for x in range(N):
			tmp[z*N+x] = acc/span
			acc += src[z*N+clampi(x+radius+1, 0, N-1)]-src[z*N+clampi(x-radius, 0, N-1)], false)
	each_row(N, func(x: int) -> void:  # the columns
		var acc := 0.0
		for z in range(-radius, radius+1):
			acc += tmp[clampi(z, 0, N-1)*N+x]
		for z in range(N):
			out[z*N+x] = acc/span
			acc += tmp[clampi(z+radius+1, 0, N-1)*N+x]-tmp[clampi(z-radius, 0, N-1)*N+x], false)
	return out

# ---- 3 height ----------------------------------------------------------------------------------------
func build_height() -> void:
	height.resize(N*N)
	each_row(N, func(z: int) -> void:
		var heights := height  # threads write cells through a local, never the member itself
		for x in range(N):
			var i := z*N+x
			var p := cell_pos(x, z)
			var c := coast[i]
			if c <= 0.0:
				# The shelf drops away offshore; v9: gently for the first 20 m, where the waves break and run up.
				heights[i] = maxf(lerpf(-1.3+c*0.06, -1.6+c*0.11-0.0004*c*c, smoothstep(0.0, 20.0, -c)), -32.0)
				continue
			var base := 0.6+minf(c*0.035, 5.0)
			var wg := weights[GRASS][i]
			var wf := weights[FOREST][i]
			var ww := weights[WET][i]
			var wh := weights[HIGH][i]
			var wb := weights[BEACH][i]
			var grass := 3.2*nz_roll.get_noise_2d(p.x, p.y)+1.0*nz_hill.get_noise_2d(p.x, p.y)+2.5
			var forest := 5.5*nz_valley.get_noise_2d(p.x, p.y)+1.6*nz_hill.get_noise_2d(p.x+300, p.y)+4.0
			var wet := 0.5+0.35*nz_marsh.get_noise_2d(p.x, p.y)
			# Highlands: broad plateaus in steps, with cliffs where the ramp noise is low.
			var plateau := 22.0+26.0*(0.5+0.5*nz_plateau.get_noise_2d(p.x, p.y))
			var step := 9.0
			var stepped := floorf(plateau/step)*step
			var ramp := smoothstep(-0.2, 0.3, nz_ramp.get_noise_2d(p.x, p.y))
			var frac := fposmod(plateau, step)/step
			var high := stepped+step*lerpf(smoothstep(0.93, 0.985, frac), frac, ramp)+1.5*nz_hill.get_noise_2d(p.x, p.y+700)  # sharp risers = cliffs; ramps where the ramp noise is high
			var beach := 0.4+c*0.04
			var h := (wg*grass+wf*forest+ww*wet+wh*high+wb*beach)/maxf(wg+wf+ww+wh+wb, 0.001)
			h = base*(1.0-wb)+h
			# The land meets the sea gently: never more than a slope of 1 in 12 in the first 40 m.
			# ... except under the highlands, where the land drops to the sea in cliffs (owner, round 3).
			var cliff := smoothstep(0.35, 0.7, wh)
			# v9: the shore starts at the sea's level (it started 1.5 m above it, a step down into the water at
			# every beach, so waves had no slope to run up) and rejoins the old profile 25 m inland.
			var shore := lerpf(SEA+0.34, 0.3, smoothstep(0.0, 25.0, c)*(1.0-cliff)+cliff)  # just above high tide (owner)
			h = minf(h, shore+c*lerpf(0.09, 1.6, cliff)+maxf(c-40.0, 0.0)*0.6)
			heights[i] = h, true)
	# Flatten the crash site (the expedition starts at the origin): the cells within 60 m of it.
	for z in range(N/2-16, N/2+17):
		for x in range(N/2-16, N/2+17):
			var p := cell_pos(x, z)
			var d := p.length()
			if d < 60.0:
				var i := z*N+x
				height[i] = lerpf(maxf(height[i], 3.0), height[i], smoothstep(18.0, 70.0, d))  # a gentle rise: water goes round it

# ---- 4 water -----------------------------------------------------------------------------------------
const HN := 320  # hydrology grid (8 m)

func hidx(x: int, z: int) -> int:
	return clampi(z, 0, HN-1)*HN+clampi(x, 0, HN-1)

func build_water() -> void:
	water_level.resize(N*N)
	water_level.fill(-100.0)
	water_kind.resize(N*N)
	flow_x.resize(N*N)
	flow_z.resize(N*N)
	# Downsample to 8 m.
	var h8 := PackedFloat32Array()
	h8.resize(HN*HN)
	for z in range(HN):
		for x in range(HN):
			h8[z*HN+x] = height[idx(x*2, z*2)]
	# Priority flood from the sea: filled heights drain everywhere; the order gives flow directions.
	var filled := h8.duplicate()
	var down := PackedInt32Array()
	down.resize(HN*HN)
	down.fill(-1)
	var done := PackedByteArray()
	done.resize(HN*HN)
	var heap := []  # [height, index] binary heap
	for i in range(HN*HN):
		var x := i%HN
		var z := i/HN
		if h8[i] < SEA+0.2 or x == 0 or z == 0 or x == HN-1 or z == HN-1:
			if h8[i] < SEA+0.2:
				done[i] = 1
				heap_push(heap, filled[i], i)
	var order := PackedInt32Array()
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	while not heap.is_empty():
		var top: Array = heap_pop(heap)
		var i: int = top[1]
		order.append(i)
		var x := i%HN
		var z := i/HN
		for d in dirs:
			var nx: int = x+d.x
			var nz: int = z+d.y
			if nx < 0 or nz < 0 or nx >= HN or nz >= HN:
				continue
			var j := nz*HN+nx
			if done[j]:
				continue
			done[j] = 1
			filled[j] = maxf(h8[j], filled[i]+0.002)
			down[j] = i
			heap_push(heap, filled[j], j)
	# Flow accumulation: from the top of the drainage order down.
	var acc := PackedFloat32Array()
	acc.resize(HN*HN)
	acc.fill(1.0)
	for k in range(order.size()-1, -1, -1):
		var i := order[k]
		if down[i] >= 0:
			acc[down[i]] += acc[i]
	# Lakes: hollows filled more than 1.2 m deep, big enough (>= 12 cells = 770 m2).
	var lake_id := PackedInt32Array()
	lake_id.resize(HN*HN)
	lake_id.fill(-1)
	for i in range(HN*HN):
		if lake_id[i] != -1 or filled[i]-h8[i] < 2.5 or h8[i] < SEA+0.5:
			continue
		var cells: Array[int] = [i]
		lake_id[i] = lakes.size()
		var head := 0
		while head < cells.size():
			var c: int = cells[head]
			head += 1
			for d in dirs:
				var nx: int = c%HN+d.x
				var nz: int = c/HN+d.y
				if nx < 0 or nz < 0 or nx >= HN or nz >= HN:
					continue
				var j := nz*HN+nx
				if lake_id[j] == -1 and filled[j]-h8[j] > 0.05 and absf(filled[j]-filled[i]) < 0.6:
					lake_id[j] = lakes.size()
					cells.append(j)
		var by_crash := false  # no lake over the crash site
		for c in cells:
			if Vector2(ORIGIN+(c%HN)*8.0, ORIGIN+(c/HN)*8.0).length() < 90.0:
				by_crash = true
				break
		if cells.size() < 30 or by_crash:
			for c in cells:
				lake_id[c] = -2
			continue
		var centre := Vector2.ZERO
		var lo := Vector2(INF, INF)
		var hi := -lo
		for c in cells:
			var p := Vector2(ORIGIN+(c%HN)*8.0, ORIGIN+(c/HN)*8.0)
			centre += p
			lo = lo.min(p)
			hi = hi.max(p)
		centre /= cells.size()
		lakes.append({"center": Vector3(centre.x, filled[i]-0.15, centre.y), "radius": (hi-lo)*0.5+Vector2(6, 6), "cells": cells, "great": false})
	carve_great_lake(h8, filled, down, acc)
	# Rivers: cells draining at least `threshold` cells, from the source down to the sea or a lake.
	var threshold := 300.0  # v8 (owner): far fewer streams (was 80: a dense network, too much water)
	var is_river := PackedByteArray()
	is_river.resize(HN*HN)
	for i in range(HN*HN):
		if acc[i] >= threshold and h8[i] > SEA+0.1 and lake_id[i] < 0:
			is_river[i] = 1
	var has_upstream := PackedByteArray()
	has_upstream.resize(HN*HN)
	for i in range(HN*HN):
		if is_river[i] and down[i] >= 0:
			has_upstream[down[i]] = 1
	var claimed := PackedByteArray()
	claimed.resize(HN*HN)
	var max_acc := 1.0
	for a in acc:
		max_acc = maxf(max_acc, a)
	var raw: Array = []  # [points, widths, depths] per river, before smoothing
	for i in range(HN*HN):
		if not is_river[i] or has_upstream[i]:
			continue
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		var depths := PackedFloat32Array()
		var c := i
		var level := INF
		while c >= 0:
			var p := Vector2(ORIGIN+(c%HN)*8.0, ORIGIN+(c/HN)*8.0)
			var strength := sqrt(acc[c]/max_acc)
			# Light erosion: rivers cut down into the highlands (gorges), more the bigger they are.
			var incise: float = weights[HIGH][idx(mini((c%HN)*2, N-1), mini((c/HN)*2, N-1))]*clampf(4.0+24.0*strength, 4.0, 13.0)
			level = minf(level, maxf(filled[c]-0.35-incise, SEA+0.05))
			points.append(Vector3(p.x, level, p.y))
			widths.append(2.4+16.0*strength)
			depths.append(0.4+2.6*smoothstep(0.3, 0.75, strength))  # streams knee-deep, main rivers deep in the middle
			if claimed[c] or h8[c] < SEA+0.1 or lake_id[c] >= 0:
				break
			claimed[c] = 1
			c = down[c]
		if points.size() >= 4:
			raw.append([points, widths, depths])
	# Stepped waterfalls (owner, round 2): the plateau risers make some; if fewer than three came out, the
	# biggest rivers get a two-step fall partway down (4 m then 3.5 m, 24 m apart) and run on in the
	# gorge the drop cuts below it.
	var natural := 0
	for r: Array in raw:
		var pts: PackedVector3Array = r[0]
		for k in range(1, pts.size()):
			if pts[k-1].y-pts[k].y >= 3.0 and sample(coast, Vector2(pts[k].x, pts[k].z)) > 60.0:
				natural += 1
	raw.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as PackedVector3Array).size() > (b[0] as PackedVector3Array).size())
	# Owner, round 3: where a main river (the three longest) leaves the highlands it drops in three steps
	# (3.5, 3 and 3 m, 16 m apart), each with a plunge pool below.
	for m in range(mini(3, raw.size())):
		var pts: PackedVector3Array = raw[m][0]
		for k in range(4, pts.size()-8):
			var q := Vector2(pts[k].x, pts[k].z)
			var q2 := Vector2(pts[k+5].x, pts[k+5].z)
			if sample_w(HIGH, q) >= 0.45 and sample_w(HIGH, q2) < 0.3 and sample(coast, q) > 100.0 and pts[k].y > SEA+10.0:
				for j in range(k, pts.size()):
					var cut := 3.5+(3.0 if j >= k+2 else 0.0)+(3.0 if j >= k+4 else 0.0)
					pts[j].y = maxf(pts[j].y-cut, minf(pts[j].y, SEA+0.05))
				raw[m][0] = pts
				natural += 3
				break
	for r: Array in raw:
		if natural >= 3:
			break
		var pts: PackedVector3Array = r[0]
		if pts.size() < 30:
			continue
		var best_k := -1
		var best_score := -INF
		for k in range(int(pts.size()*0.25), int(pts.size()*0.6)):
			var q := Vector2(pts[k].x, pts[k].z)
			if sample(coast, q) < 150.0 or pts[k].y < SEA+10.0 or q.length() < 120.0:
				continue
			var score := sample_w(HIGH, q)*2.0+sample_w(FOREST, q)
			if score > best_score:
				best_score = score
				best_k = k
		if best_k < 0:
			continue
		for j in range(best_k, pts.size()):
			var cut := 4.0+(3.5 if j >= best_k+3 else 0.0)
			pts[j].y = maxf(pts[j].y-cut, minf(pts[j].y, SEA+0.05))
		r[0] = pts
		natural += 2
	for r: Array in raw:
		rivers.append(smooth_river(r[0], r[1], r[2]))
	# Owner, round 3: deep rivers (over 1.3 m) get two fords, knee-deep for 12 m, a third and two thirds
	# of the way down.
	for r in rivers:
		var depths: PackedFloat32Array = r.depths
		var pts: PackedVector3Array = r.points
		r["fords"] = []
		var deepest := 0.0
		for d in depths:
			deepest = maxf(deepest, d)
		if deepest < 1.3:
			continue
		for f in [0.35, 0.7]:
			var at := int(pts.size()*f)
			for j in range(maxi(at-6, 0), mini(at+7, pts.size())):
				depths[j] = minf(depths[j], 0.45)
			r.fords.append(pts[at])
		r.depths = depths
	print("worldgen water: max accumulation %d, %d rivers before carving" % [int(max_acc), rivers.size()])
	carve_valleys()
	carve_rivers()
	# A fall another river later cut through has no water at its lip any more: drop it.
	falls = falls.filter(func(fl: Dictionary) -> bool: return absf(water_level_at(fl.top-fl.dir*3.0)-fl.top.y) < 1.0 and absf(water_level_at(fl.foot+fl.dir*4.0)-fl.foot.y) < 1.0)
	carve_lakes(h8, filled, lake_id)
	carve_deltas()
	carve_marsh()
	fresh_water_distance()

func heap_push(heap: Array, key: float, value: int) -> void:
	heap.append([key, value])
	var i := heap.size()-1
	while i > 0:
		var p := (i-1)/2
		if heap[p][0] <= heap[i][0]:
			break
		var t = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p

func heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	var n := heap.size()
	while true:
		var l := i*2+1
		var r := l+1
		var m := i
		if l < n and heap[l][0] < heap[m][0]: m = l
		if r < n and heap[r][0] < heap[m][0]: m = r
		if m == i:
			break
		var t = heap[m]
		heap[m] = heap[i]
		heap[i] = t
		i = m
	return top

# Chaikin smoothing so rivers meander instead of following the 8 m grid; levels never rise downstream.
func smooth_river(points: PackedVector3Array, widths: PackedFloat32Array, depths: PackedFloat32Array) -> Dictionary:
	# Waterfalls first, on the raw 8 m path: wherever the water drops 2.5 m or more between two cells.
	var drops: Array = []
	for k in range(1, points.size()):
		if points[k-1].y-points[k].y >= 3.0 and sample(coast, Vector2(points[k].x, points[k].z)) > 60.0:
			drops.append([points[k-1], points[k], widths[k]])
	for pass_i in range(2):
		var p2 := PackedVector3Array([points[0]])
		var w2 := PackedFloat32Array([widths[0]])
		var d2 := PackedFloat32Array([depths[0]])
		for k in range(points.size()-1):
			p2.append(points[k].lerp(points[k+1], 0.25))
			p2.append(points[k].lerp(points[k+1], 0.75))
			w2.append(lerpf(widths[k], widths[k+1], 0.25))
			w2.append(lerpf(widths[k], widths[k+1], 0.75))
			d2.append(lerpf(depths[k], depths[k+1], 0.25))
			d2.append(lerpf(depths[k], depths[k+1], 0.75))
		p2.append(points[points.size()-1])
		w2.append(widths[widths.size()-1])
		d2.append(depths[depths.size()-1])
		points = p2
		widths = w2
		depths = d2
	for k in range(1, points.size()):
		points[k].y = minf(points[k].y, points[k-1].y)
	return {"points": points, "widths": widths, "depths": depths, "drops": drops}

# One big lowland lake for the story (its surface sits at -0.23, the old lake level the lab is built for).
func carve_great_lake(h8: PackedFloat32Array, filled: PackedFloat32Array, down: PackedInt32Array, acc: PackedFloat32Array) -> void:
	var best := Vector2.ZERO
	var best_score := -INF
	for attempt in range(3000):
		var p := Vector2(rng.randf_range(-900, 900), rng.randf_range(-900, 900))
		var c := sample(coast, p)
		if c < 130.0 or c > 380.0 or p.length() < 260.0:
			continue
		var score := sample_w(WET, p)*2.0+sample_w(GRASS, p)-sample_w(HIGH, p)*3.0-absf(c-220.0)*0.004
		if score > best_score:
			best_score = score
			best = p
	var radius := Vector2(rng.randf_range(70, 100), rng.randf_range(55, 80))
	var turn := rng.randf()*TAU
	var level := -0.23
	for z in range(N):
		for x in range(N):
			var p := cell_pos(x, z)-best
			var q := Vector2(p.x*cos(turn)+p.y*sin(turn), -p.x*sin(turn)+p.y*cos(turn))
			var e := (q/radius).length()*(1.0+0.12*nz_marsh.get_noise_2d(p.x*0.3, p.y*0.3))
			if e > 1.6:
				continue
			var i := z*N+x
			var bed := level-lerpf(0.35, 3.2, clampf(1.0-e, 0.0, 1.0)*1.6)
			if e < 1.0:
				height[i] = minf(height[i], bed)
				water_level[i] = level
				water_kind[i] = LAKE
			else:
				height[i] = minf(height[i], lerpf(level+0.15, maxf(height[i], level+0.3), smoothstep(1.0, 1.6, e)))
	lakes.append({"center": Vector3(best.x, level, best.y), "radius": radius*1.05, "cells": [], "great": true})

# Light erosion (owner, round 2): every river sits in a valley it has cut. A nearest-river field (two
# chamfer passes carrying the nearest river sample) gives each cell its distance to the water, the water's
# level and the channel's half width. The valley side then rises from a flood plain at a slope set by the
# region: gentle in grassland and wetland, a little steeper in forest, a rocky gorge wall in the highlands.
func carve_valleys() -> void:
	var sx := PackedFloat32Array()
	var sz := PackedFloat32Array()
	var sl := PackedFloat32Array()
	var sh := PackedFloat32Array()
	var owner := PackedInt32Array()
	owner.resize(N*N)
	owner.fill(-1)
	var dist := PackedFloat32Array()
	dist.resize(N*N)
	dist.fill(1e6)
	for r in rivers:
		var points: PackedVector3Array = r.points
		var widths: PackedFloat32Array = r.widths
		for k in range(points.size()):
			var p := points[k]
			var x := int(roundf((p.x-ORIGIN)/CELL))
			var z := int(roundf((p.z-ORIGIN)/CELL))
			if x < 0 or z < 0 or x >= N or z >= N:
				continue
			var i := z*N+x
			var q := cell_pos(x, z)
			var d := Vector2(q.x-p.x, q.y-p.z).length()
			if d < dist[i] or (owner[i] >= 0 and p.y < sl[owner[i]]):
				owner[i] = sx.size()
				dist[i] = d
				sx.append(p.x)
				sz.append(p.z)
				sl.append(p.y)
				sh.append(widths[k]*0.5)
	var offsets := [[-1, 0], [0, -1], [-1, -1], [1, -1]]
	for pass_i in range(2):
		var z0 := 0 if pass_i == 0 else N-1
		var z1 := N if pass_i == 0 else -1
		var dz_step := 1 if pass_i == 0 else -1
		var x0 := 0 if pass_i == 0 else N-1
		var x1 := N if pass_i == 0 else -1
		var z := z0
		while z != z1:
			var x := x0
			while x != x1:
				var i := z*N+x
				var q := cell_pos(x, z)
				for o in offsets:
					var nx: int = x+o[0]*dz_step
					var nz: int = z+o[1]*dz_step
					if nx < 0 or nz < 0 or nx >= N or nz >= N:
						continue
					var s := owner[nz*N+nx]
					if s < 0:
						continue
					var d := Vector2(q.x-sx[s], q.y-sz[s]).length()
					if d < dist[i] and d < 260.0:
						dist[i] = d
						owner[i] = s
				x += dz_step
			z += dz_step
	for i in range(N*N):
		var s := owner[i]
		if s < 0 or coast[i] <= 0.0:
			continue
		var half: float = sh[s]
		var plain: float = half*1.6+3.0  # flood plain either side of the channel
		var wh: float = weights[HIGH][i]
		var wf: float = weights[FOREST][i]
		var slope: float = lerpf(lerpf(0.11, 0.2, wf), 1.7, smoothstep(0.35, 0.75, wh))  # 1.7 = a 60 degree gorge wall
		var target: float = sl[s]+0.7+maxf(dist[i]-plain, 0.0)*slope
		if target < height[i]:
			# A soft minimum, so the valley rim rounds over instead of creasing.
			var k := 2.5
			var hdiff: float = clampf(0.5+0.5*(height[i]-target)/k, 0.0, 1.0)
			height[i] = lerpf(height[i], target, hdiff)-k*hdiff*(1.0-hdiff)

func carve_rivers() -> void:
	for r in rivers:
		var points: PackedVector3Array = r.points
		var widths: PackedFloat32Array = r.widths
		var depths: PackedFloat32Array = r.depths
		for k in range(points.size()-1):
			var a := points[k]
			var b := points[k+1]
			var seg := Vector2(b.x-a.x, b.z-a.z)
			var steps := maxi(1, int(seg.length()/2.0))
			for s in range(steps+1):
				var t := float(s)/steps
				var p := a.lerp(b, t)
				var w := lerpf(widths[k], widths[k+1], t)
				var depth := lerpf(depths[k], depths[k+1], t)
				var reach := w*1.5
				var cx := int((p.x-ORIGIN)/CELL)
				var cz := int((p.z-ORIGIN)/CELL)
				var cells := int(ceil(reach/CELL))+1
				for dz in range(-cells, cells+1):
					for dx in range(-cells, cells+1):
						var x := cx+dx
						var z := cz+dz
						if x < 0 or z < 0 or x >= N or z >= N:
							continue
						var i := z*N+x
						var q := cell_pos(x, z)
						var d := Vector2(q.x-p.x, q.y-p.z).length()
						if d > reach:
							continue
						var half := w*0.5
						var bed := p.y-depth*(1.0-0.6*smoothstep(0.0, half, d))
						var target := lerpf(bed, height[i], smoothstep(half, reach, d))
						if target < height[i]:
							height[i] = target
						if d < half+1.5 and height[i] < p.y and water_kind[i] != LAKE:
							if water_kind[i] != RIVER or p.y < water_level[i]:
								water_level[i] = p.y
								water_kind[i] = RIVER
								var fall_rate: float = (a.y-b.y)/maxf(seg.length(), 0.5)
								var dir := Vector2(seg.x, seg.y).normalized()*clampf(0.6+depth+fall_rate*30.0, 0.6, 3.0)  # steep reaches run as rapids
								flow_x[i] = dir.x
								flow_z[i] = dir.y
		# Waterfalls: where the water drops sharply.
		for drop in r.drops:
			var top: Vector3 = drop[0]
			var foot: Vector3 = drop[1]
			var dir := Vector3(foot.x-top.x, 0, foot.z-top.z).normalized()
			falls.append({"top": top, "foot": foot, "drop": top.y-foot.y, "dir": dir, "width": float(drop[2])})
			carve_fall(top, foot, dir, float(drop[2]))

# A waterfall needs a rock step, not a slope: from a line across the river at the lip, everything downstream
# (for 10 m, the river's width and a bank either side) drops to the pool below; the water follows the step.
func carve_fall(top: Vector3, foot: Vector3, dir: Vector3, width: float) -> void:
	var lip := top+dir*2.0
	var across := dir.cross(Vector3.UP)
	var half := width*0.5+6.0
	var cx := int((lip.x-ORIGIN)/CELL)
	var cz := int((lip.z-ORIGIN)/CELL)
	for dz in range(-8, 9):
		for dx in range(-8, 9):
			var x := cx+dx
			var z := cz+dz
			if x < 0 or z < 0 or x >= N or z >= N:
				continue
			var q := cell_pos(x, z)
			var rel := Vector3(q.x-lip.x, 0, q.y-lip.z)
			var down := rel.dot(dir)
			var side_d := absf(rel.dot(across))
			var i := z*N+x
			if down < 0.0 and down > -16.0 and side_d < half+4.0:
				# Upstream of the lip the rock stays up (the valley pass may have lowered it to the pool's
				# level): a channel held at the top level, banks rising from it. Fades out 16 m upstream.
				var keep := smoothstep(-16.0, -8.0, down)
				if side_d < width*0.5:
					height[i] = lerpf(height[i], top.y-0.9, keep)
					water_level[i] = top.y
					water_kind[i] = RIVER
				else:
					height[i] = maxf(height[i], lerpf(height[i], top.y+0.4+(side_d-width*0.5)*0.35, keep))
				continue
			if down < 0.0 or down > 10.0 or side_d > half:
				continue
			if down < 5.0 and side_d > width*0.5+1.5:  # the walls beside the curtain reach the top level
				height[i] = maxf(height[i], lerpf(top.y+0.4+(side_d-width*0.5)*0.35, height[i], smoothstep(3.0, 5.0, down)))
			var bank := smoothstep(width*0.5, half, side_d)
			var pool_bed := foot.y-1.6+bank*1.4
			# Rock walls stand either side of the curtain (a notch), the bowl opens out below it.
			var wall := maxf(smoothstep(width*0.5, width*0.5+3.0, side_d), smoothstep(4.0, 10.0, down))
			height[i] = minf(height[i], lerpf(pool_bed, height[i], wall))
			if side_d < width*0.5+2.0:
				water_level[i] = foot.y
				water_kind[i] = RIVER

func carve_lakes(h8: PackedFloat32Array, filled: PackedFloat32Array, lake_id: PackedInt32Array) -> void:
	for li in range(lakes.size()):
		var lake: Dictionary = lakes[li]
		if lake.great:
			continue
		var level: float = lake.center.y
		for c in lake.cells:
			var cx := (int(c)%HN)*2
			var cz := (int(c)/HN)*2
			for dz in range(-1, 3):
				for dx in range(-1, 3):
					var x := cx+dx
					var z := cz+dz
					if x < 0 or z < 0 or x >= N or z >= N:
						continue
					var i := z*N+x
					if height[i] < level+0.2:
						height[i] = minf(height[i], level-0.6)
						water_level[i] = level
						water_kind[i] = LAKE
	# Owner, round 3: some of the bigger lakes have an island (a low wooded mound off centre).
	for lake: Dictionary in lakes:
		if lake.great or lake.cells.size() < 120 or rng.randf() > 0.65:
			continue
		var r: Vector2 = lake.radius
		var level: float = lake.center.y
		var at := Vector2(lake.center.x, lake.center.z)+Vector2(rng.randf_range(-0.2, 0.2)*r.x, rng.randf_range(-0.2, 0.2)*r.y)
		var size := minf(r.x, r.y)*rng.randf_range(0.22, 0.32)
		var cx := int((at.x-ORIGIN)/CELL)
		var cz := int((at.y-ORIGIN)/CELL)
		var reach := int(size/CELL)+2
		for dz in range(-reach, reach+1):
			for dx in range(-reach, reach+1):
				var x := cx+dx
				var z := cz+dz
				if x < 0 or z < 0 or x >= N or z >= N:
					continue
				var i := z*N+x
				var d := cell_pos(x, z).distance_to(at)/size
				if d < 1.0 and water_kind[i] == LAKE:
					height[i] = maxf(height[i], level+0.4+2.2*(1.0-d*d))
					water_kind[i] = NONE
					water_level[i] = -100.0

# Owner, round 3: where a main river (8 m wide or more) meets the sea, its mouth spreads into a sandy delta:
# low sand flats with braided channels the sea fills.
func carve_deltas() -> void:
	for r in rivers:
		var pts: PackedVector3Array = r.points
		var widths: PackedFloat32Array = r.widths
		var mouth := pts[pts.size()-1]
		if widths[widths.size()-1] < 8.0 or sample(coast, Vector2(mouth.x, mouth.z)) > 8.0:
			continue
		var back := pts[maxi(pts.size()-25, 0)]
		var out := Vector2(mouth.x-back.x, mouth.z-back.z).normalized()
		var radius := 70.0
		var cx := int((mouth.x-ORIGIN)/CELL)
		var cz := int((mouth.z-ORIGIN)/CELL)
		var reach := int(radius/CELL)
		for dz in range(-reach, reach+1):
			for dx in range(-reach, reach+1):
				var x := cx+dx
				var z := cz+dz
				if x < 0 or z < 0 or x >= N or z >= N:
					continue
				var i := z*N+x
				if coast[i] <= 0.0 or water_kind[i] == LAKE:
					continue
				var rel := cell_pos(x, z)-Vector2(mouth.x, mouth.z)
				var upstream := -rel.dot(out)
				var fan := 1.0-smoothstep(0.55, 1.0, rel.length()/radius)
				fan *= 1.0-smoothstep(20.0, 60.0, upstream)  # reaches a little way back up the river
				if fan <= 0.0:
					continue
				var braid := nz_delta.get_noise_2d(rel.x*1.8, rel.y*1.8)
				var flat := SEA+0.35+0.4*(braid+1.0)*0.5
				if braid < -0.25:
					flat = SEA-0.45  # a channel the sea fills
				height[i] = lerpf(height[i], minf(height[i], flat), fan)
				weights[BEACH][i] = maxf(weights[BEACH][i], fan)

# Wetland pools: shallow standing water in the low wetland ground.
# v9 (owner: a beautiful, realistic swamp): flooded ground. One water table across the wetland (its ground
# blurred over about 25 m, so neighbouring pools lie level), and low, soft mounds rising out of it: shallow
# murky water spreads between them instead of separate puddles, each at its own height with a hard bank.
# Each connected pool then lies perfectly flat where the ground allows. Its own noise (no rng draw), so
# nothing generated later shifts.
func carve_marsh() -> void:
	var mound := FastNoiseLite.new()
	mound.seed = seed_value+5303
	mound.frequency = 0.07
	mound.fractal_octaves = 3
	var table := PackedFloat32Array(height)
	for pass_index in range(3):
		for axis_step in [1, N]:
			var next := PackedFloat32Array(table)
			for z in range(3, N-3):
				for x in range(3, N-3):
					var i := z*N+x
					if weights[WET][i] < 0.3:
						continue
					var s := 0.0
					for d in range(-3, 4):
						s += table[i+d*axis_step]
					next[i] = s/7.0
			table = next
	for z in range(3, N-3):
		for x in range(3, N-3):
			var i := z*N+x
			var w := weights[WET][i]
			if w < 0.4 or water_kind[i] != NONE or coast[i] < 14.0:
				continue
			var p := cell_pos(x, z)
			var flood := smoothstep(0.4, 0.75, w)
			var level := table[i]+0.05
			var ground := level-0.16+mound.get_noise_2d(p.x, p.y)*0.95  # mounds to about +0.5 m, pools to about -0.7 m
			height[i] = lerpf(height[i], ground, flood)
			if flood > 0.35 and height[i] < level-0.04:
				water_level[i] = level
				water_kind[i] = MARSH
				height[i] = maxf(height[i], level-0.75)  # shallow: wade through it
	# Each connected pool lies flat at its mean level when its table varies by less than 0.5 m.
	var seen := PackedByteArray()
	seen.resize(N*N)
	for start in range(N*N):
		if water_kind[start] != MARSH or seen[start] == 1:
			continue
		var pool: Array[int] = [start]
		seen[start] = 1
		var k := 0
		while k < pool.size():
			var i: int = pool[k]
			k += 1
			for o in [-1, 1, -N, N]:
				var j: int = i+o
				if j >= 0 and j < N*N and seen[j] == 0 and water_kind[j] == MARSH:
					seen[j] = 1
					pool.append(j)
		var low := INF
		var high := -INF
		var total := 0.0
		for i in pool:
			low = minf(low, water_level[i])
			high = maxf(high, water_level[i])
			total += water_level[i]
		if high-low > 0.5:
			continue
		var flat := total/pool.size()
		for i in pool:
			water_level[i] = flat
			height[i] = minf(height[i], flat-0.06)

func fresh_water_distance() -> void:
	var field := PackedFloat32Array()
	field.resize(N*N)
	for i in range(N*N):
		field[i] = 1.0 if water_kind[i] != NONE else -1.0
	var signed := chamfer(field)
	fresh_dist.resize(N*N)
	for i in range(N*N):
		fresh_dist[i] = maxf(-signed[i], 0.0)

# ---- 5 topology --------------------------------------------------------------------------------------
func build_topology() -> void:
	topology.resize(N*N)
	each_row(N, func(z: int) -> void:
		var wg := weights[GRASS]
		var wf := weights[FOREST]
		var ww := weights[WET]
		var wh := weights[HIGH]
		var topo := topology  # threads write cells through a local, never the member itself
		for x in range(N):
			var i := z*N+x
			var t := 0
			if height[i] < SEA and coast[i] <= 0.0:
				t |= T_OCEAN
			if coast[i] > 0.0 and coast[i] < 80.0:
				t |= T_COAST
			if region[i] == BEACH and coast[i] > 0.0:
				t |= T_BEACH
			match int(water_kind[i]):
				RIVER: t |= T_RIVER
				LAKE: t |= T_LAKE
				MARSH: t |= T_MARSH
			if fresh_dist[i] > 0.0 and fresh_dist[i] < 10.0:
				t |= T_BANK
			if wg[i] > 0.5: t |= T_GRASS
			if wf[i] > 0.5: t |= T_FOREST
			if ww[i] > 0.5: t |= T_WETLAND
			if wh[i] > 0.5: t |= T_HIGHLAND
			var s := slope_cell(x, z)
			if s > 1.0: t |= T_CLIFF
			if s > 0.55: t |= T_STEEP
			topo[i] = t, false)

func slope_cell(x: int, z: int) -> float:
	var dx := height[idx(x+1, z)]-height[idx(x-1, z)]
	var dz := height[idx(x, z+1)]-height[idx(x, z-1)]
	return Vector2(dx, dz).length()/(2.0*CELL)

# ---- queries -----------------------------------------------------------------------------------------
func sample(field: PackedFloat32Array, p: Vector2) -> float:
	var fx := (p.x-ORIGIN)/CELL
	var fz := (p.y-ORIGIN)/CELL
	var x := clampi(int(floor(fx)), 0, N-2)
	var z := clampi(int(floor(fz)), 0, N-2)
	var tx := clampf(fx-x, 0.0, 1.0)
	var tz := clampf(fz-z, 0.0, 1.0)
	var i := z*N+x
	return lerpf(lerpf(field[i], field[i+1], tx), lerpf(field[i+N], field[i+N+1], tx), tz)

func sample_w(r: int, p: Vector2) -> float:
	return sample(weights[r], p)

func height_at(p: Vector3) -> float:
	return smooth_height(p)

# v8: the ground between grid points on a smooth curve (Catmull-Rom both ways), not straight lines: the
# terrain mesh samples every 2 m, so bilinear heights left a crease along every 4 m grid line (the faceted,
# pyramid-like hills). Clamped to the cell's corner heights, so it never dips below a bank or rises over a
# ridge (the water's fit depends on that).
func smooth_height(p: Vector3) -> float:
	var fx := (p.x-ORIGIN)/CELL
	var fz := (p.z-ORIGIN)/CELL
	var x := clampi(floori(fx), 1, N-3)
	var z := clampi(floori(fz), 1, N-3)
	var t := clampf(fx-x, 0.0, 1.0)
	var u := clampf(fz-z, 0.0, 1.0)
	# Load time (a million calls a build): the Catmull-Rom of each of the four rows written out, with no array.
	# The same sums in the same order, so the same heights to the last bit (2.2x faster).
	var hs := height
	var i := (z-1)*N+x
	var a := hs[i-1]; var b := hs[i]; var c := hs[i+1]; var d := hs[i+2]
	var r0 := b+0.5*t*(c-a+t*(2.0*a-5.0*b+4.0*c-d+t*(3.0*(b-c)+d-a)))
	i += N
	a = hs[i-1]; b = hs[i]; c = hs[i+1]; d = hs[i+2]
	var r1 := b+0.5*t*(c-a+t*(2.0*a-5.0*b+4.0*c-d+t*(3.0*(b-c)+d-a)))
	i += N
	var lo := minf(minf(hs[i-N], hs[i-N+1]), minf(hs[i], hs[i+1]))  # clamped to the cell's corners
	var hi := maxf(maxf(hs[i-N], hs[i-N+1]), maxf(hs[i], hs[i+1]))
	a = hs[i-1]; b = hs[i]; c = hs[i+1]; d = hs[i+2]
	var r2 := b+0.5*t*(c-a+t*(2.0*a-5.0*b+4.0*c-d+t*(3.0*(b-c)+d-a)))
	i += N
	a = hs[i-1]; b = hs[i]; c = hs[i+1]; d = hs[i+2]
	var r3 := b+0.5*t*(c-a+t*(2.0*a-5.0*b+4.0*c-d+t*(3.0*(b-c)+d-a)))
	return clampf(r1+0.5*u*(r2-r0+u*(2.0*r0-5.0*r1+4.0*r2-r3+u*(3.0*(r1-r2)+r3-r0))), lo, hi)

# Load time: sample() written out in the three lookups asked millions of times in a build (the same sums).
func coast_at(p: Vector3) -> float:
	var fx := (p.x-ORIGIN)/CELL
	var fz := (p.z-ORIGIN)/CELL
	var x := clampi(floori(fx), 0, N-2)
	var z := clampi(floori(fz), 0, N-2)
	var tx := clampf(fx-x, 0.0, 1.0)
	var i := z*N+x
	var f := coast
	return lerpf(lerpf(f[i], f[i+1], tx), lerpf(f[i+N], f[i+N+1], tx), clampf(fz-z, 0.0, 1.0))

func weight(p: Vector3, r: int) -> float:
	var fx := (p.x-ORIGIN)/CELL
	var fz := (p.z-ORIGIN)/CELL
	var x := clampi(floori(fx), 0, N-2)
	var z := clampi(floori(fz), 0, N-2)
	var tx := clampf(fx-x, 0.0, 1.0)
	var i := z*N+x
	var f: PackedFloat32Array = weights[r]
	return lerpf(lerpf(f[i], f[i+1], tx), lerpf(f[i+N], f[i+N+1], tx), clampf(fz-z, 0.0, 1.0))

func fresh_distance_at(p: Vector3) -> float:
	var fx := (p.x-ORIGIN)/CELL
	var fz := (p.z-ORIGIN)/CELL
	var x := clampi(floori(fx), 0, N-2)
	var z := clampi(floori(fz), 0, N-2)
	var tx := clampf(fx-x, 0.0, 1.0)
	var i := z*N+x
	var f := fresh_dist
	return lerpf(lerpf(f[i], f[i+1], tx), lerpf(f[i+N], f[i+N+1], tx), clampf(fz-z, 0.0, 1.0))

func nearest(p: Vector3) -> int:
	return idx(roundi((p.x-ORIGIN)/CELL), roundi((p.z-ORIGIN)/CELL))

# v8: the drawn water reaches past its own cells into the bank (island.build_fresh_water), so a point whose
# nearest node is dry can still be under water. This is the drawn surface itself: each wet node at its own
# level, each dry node beside water at min(the highest wet neighbour, its ground - 0.15), the same triangle
# split. Returns Vector2(kind, surface) where that surface stands above the ground at p, else kind NONE.
func node_surface(i: int) -> float:
	if water_kind[i] != NONE:
		return water_level[i]
	var near := -100.0
	for o in [-N-1, -N, -N+1, -1, 1, N-1, N, N+1]:
		if water_kind[i+o] != NONE:
			near = maxf(near, water_level[i+o])
	return minf(near, height[i]-0.15) if near > -99.0 else -100.0

func edge_water(p: Vector3) -> Vector2:
	var fx := (p.x-ORIGIN)/CELL
	var fz := (p.z-ORIGIN)/CELL
	var x := floori(fx)
	var z := floori(fz)
	if x < 1 or z < 1 or x >= N-2 or z >= N-2:
		return Vector2(NONE, -100.0)
	var corners := [z*N+x, z*N+x+1, (z+1)*N+x+1, (z+1)*N+x]
	var kind := NONE
	for j in corners:
		if water_kind[j] != NONE and (kind == NONE or water_kind[j] == RIVER):
			kind = water_kind[j]
	if kind == NONE:
		return Vector2(NONE, -100.0)
	var h: Array[float] = []
	for j in corners:
		var s := node_surface(j)
		if s < -99.0:
			return Vector2(NONE, -100.0)
		h.append(s)
	var u := fx-x
	var v := fz-z
	var surface: float = h[0]+u*(h[1]-h[0])+v*(h[2]-h[1]) if u >= v else h[0]+v*(h[3]-h[0])+u*(h[2]-h[3])
	if surface > height_at(p)+0.02:
		return Vector2(kind, surface)
	return Vector2(NONE, -100.0)

func water_kind_at(p: Vector3) -> int:
	return water_kind[nearest(p)]

func water_level_at(p: Vector3) -> float:
	return water_level[nearest(p)]

func flow_at(p: Vector3) -> Vector3:
	var i := nearest(p)
	return Vector3(flow_x[i], 0, flow_z[i])

func has(p: Vector3, flag: int) -> bool:
	return topology[nearest(p)] & flag != 0

func slope_at(p: Vector3) -> float:
	return slope_cell(roundi((p.x-ORIGIN)/CELL), roundi((p.z-ORIGIN)/CELL))

# A level floor `inner` metres round a place, running out into the ground as it was by `outer` (the cave near the crash).
func level(at: Vector3, inner: float, outer: float) -> void:
	var floor_height := height_at(at)
	var c := Vector2i(roundi((at.x-ORIGIN)/CELL), roundi((at.z-ORIGIN)/CELL))
	var reach := ceili(outer/CELL)+1
	for z in range(c.y-reach, c.y+reach+1):
		for x in range(c.x-reach, c.x+reach+1):
			var away := cell_pos(x, z).distance_to(Vector2(at.x, at.z))
			height[z*N+x] = lerpf(floor_height, height[z*N+x], smoothstep(inner, outer, away))

# The crash site (the expedition's start, at the origin) is always dry, nearly flat ground: after all the
# carving (valleys, rivers, deltas), a pad at least 2.5 m above the sea within 22 m, blending out by 60 m,
# with no water on it.
func crash_pad() -> void:
	var reach := int(60.0/CELL)+1
	var c := N/2
	for dz in range(-reach, reach+1):
		for dx in range(-reach, reach+1):
			var x := c+dx
			var z := c+dz
			var i := z*N+x
			var d := cell_pos(x, z).length()
			if d > 60.0:
				continue
			var keep := smoothstep(22.0, 60.0, d)
			var pad := 2.5
			height[i] = lerpf(maxf(height[i], pad), height[i], keep) if height[i] < pad else lerpf(lerpf(height[i], pad+0.6, 0.6), height[i], keep)
			if d < 22.0 and water_kind[i] != NONE:
				water_kind[i] = NONE
				water_level[i] = -100.0

# Banks (speed-pass fix): a dry cell beside fresh water stands above it, so the shoreline is where the water
# meets the rising ground, not the square edge of the 4 m water cells.
func raise_banks() -> void:
	# v9 (owner: no sharp-edged banks): the shoreline is where the ground crosses the water level between a
	# wet and a dry node, so it used to follow the 4 m grid (straight runs and stair steps, and a 0.25 m lip
	# on the first dry ring). Now both sides of every shore follow one smooth signed distance: the water mask
	# blurred over two cells and wandered by noise. Wet margins shelve up towards it, dry ground rises
	# gently away from it, so the waterline is a smooth curve and banks are low and rounded.
	var reach := 3
	var level := PackedFloat32Array()  # the water level each node belongs to (its own, or the highest within 3 cells)
	level.resize(N*N)
	level.fill(-100.0)
	var dist := PackedFloat32Array()  # metres to the nearest wet node (within 3 cells)
	dist.resize(N*N)
	dist.fill(99.0)
	var wet := PackedFloat32Array()
	wet.resize(N*N)
	for z in range(reach, N-reach):
		for x in range(reach, N-reach):
			var w := z*N+x
			if water_kind[w] == NONE:
				continue
			wet[w] = 1.0
			for dz in range(-reach, reach+1):
				for dx in range(-reach, reach+1):
					var j := w+dz*N+dx
					if water_kind[j] != NONE:
						continue
					level[j] = maxf(level[j], water_level[w])
					dist[j] = minf(dist[j], sqrt(float(dx*dx+dz*dz))*CELL)
	var taps := [1.0/16.0, 4.0/16.0, 6.0/16.0, 4.0/16.0, 1.0/16.0]
	var across := PackedFloat32Array(wet)
	for z in range(N):
		for x in range(2, N-2):
			var s := 0.0
			for k in range(5):
				s += wet[z*N+x+k-2]*taps[k]
			across[z*N+x] = s
	var blurred := PackedFloat32Array(across)
	for z in range(2, N-2):
		for x in range(N):
			var s := 0.0
			for k in range(5):
				s += across[(z+k-2)*N+x]*taps[k]
			blurred[z*N+x] = s
	var wander := FastNoiseLite.new()  # its own seed, no draw from rng: nothing generated later shifts
	wander.seed = seed_value+4409
	wander.frequency = 0.045
	wander.fractal_octaves = 2
	var lifted := PackedFloat32Array(height)
	for z in range(reach, N-reach):
		for x in range(reach, N-reach):
			var i := z*N+x
			if coast[i] <= 2.0:
				continue
			var own := water_kind[i] != NONE
			var l: float = water_level[i] if own else level[i]
			if l < -99.0:
				continue
			var p := cell_pos(x, z)
			# Metres from the smoothed shoreline, positive on land (the blur reaches two cells; beyond it,
			# the plain distance to the water).
			var sd := (0.5-blurred[i]-wander.get_noise_2d(p.x, p.y)*0.2)*10.0
			if not own:
				sd = maxf(sd, dist[i]-2.0)  # continuous where the blur runs out (a jump there left a step)
			if not own:
				# A low bank: just above the water at the shore, rising 6 cm per metre, then the embankment's
				# back falls 25 cm per metre to the ground beyond (was a 0.25 m step, falling 1 m per cell).
				var target := l+0.08+0.06*clampf(sd, 0.0, 4.0)-0.25*maxf(sd-4.5, 0.0)
				if lifted[i] < target:
					lifted[i] = target
				continue
			# Shelving margins; the deep middle and the waterfall pools and lips keep their beds.
			if sd < -6.0:
				continue
			var near_fall := false
			for f in falls:
				if Vector2(p.x-f.foot.x, p.y-f.foot.z).length() < float(f.width)*0.5+14.0 or Vector2(p.x-f.top.x, p.y-f.top.z).length() < 10.0:
					near_fall = true
					break
			if near_fall:
				continue
			lifted[i] = minf(maxf(lifted[i], l-0.1+0.22*sd), l-0.08)
	height = lifted

# v8: rounds the sharp creases the valley carving leaves between channels (pyramid-like hills): two light
# passes of a neighbour average on dry land. The ground near fresh water (its banks hold the water) and
# steep risers (the limestone walls) are left as they are.
func soften_land() -> void:
	for pass_index in range(2):
		var soft := PackedFloat32Array(height)
		for z in range(1, N-1):
			for x in range(1, N-1):
				var i := z*N+x
				if water_kind[i] != NONE or coast[i] <= 3.0 or fresh_dist[i] < 10.0:
					continue
				var h := height[i]
				var a := height[i-1]
				var b := height[i+1]
				var c := height[i-N]
				var d := height[i+N]
				if maxf(maxf(absf(a-h), absf(b-h)), maxf(absf(c-h), absf(d-h))) > 3.6:  # steeper than about 42 degrees
					continue
				soft[i] = h*0.5+(a+b+c+d)*0.125
		height = soft
