extends SceneTree
# World v7 generator check: timing, land mix, rivers/lakes/falls, and walkability (can you walk from the
# crash to the top of every plateau without climbing a slope steeper than 48 degrees?).
func _initialize() -> void:
	var seed_value := int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1057
	var gen = load("res://world/generator/worldgen.gd").new()
	gen.build(seed_value)
	var N: int = gen.N
	var counts := [0,0,0,0,0]
	var land := 0
	for i in range(N*N):
		if gen.coast[i] > 0.0:
			land += 1
			counts[gen.region[i]] += 1
	print("crash ground %.2f m, coast %.0f m" % [gen.height[(N/2)*N+N/2], gen.coast[(N/2)*N+N/2]])
	print("land km2 ", land*16.0/1e6, " mix ", counts.map(func(c): return snappedf(float(c)/land, 0.01)))
	var drops := []
	for f in gen.falls:
		drops.append(snappedf(f.drop, 0.1))
	print("falls ", drops)
	# Walkability flood fill from the crash, on dry land, max step tan(48) * distance.
	var max_rise: float = tan(deg_to_rad(48.0))*gen.CELL
	var seen := PackedByteArray()
	seen.resize(N*N)
	var start: int = (N/2)*N+N/2
	var queue: Array[int] = [start]
	seen[start] = 1
	var head := 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var x := i%N
		var z := i/N
		for o in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var nx: int = x+o.x
			var nz: int = z+o.y
			if nx < 0 or nz < 0 or nx >= N or nz >= N:
				continue
			var j := nz*N+nx
			if seen[j] or gen.coast[j] <= 0.0 or gen.water_kind[j] != gen.NONE:
				continue
			if absf(gen.height[j]-gen.height[i]) > max_rise:
				continue
			seen[j] = 1
			queue.append(j)
	var high := 0
	var high_reached := 0
	var dry := 0
	for i in range(N*N):
		if gen.coast[i] > 0.0 and gen.water_kind[i] == gen.NONE:
			dry += 1
			if gen.height[i] > 15.0:
				high += 1
				if seen[i]:
					high_reached += 1
	var cliffs := 0
	for i in range(N*N):
		if gen.coast[i] > 0.0 and gen.topology[i] & gen.T_CLIFF:
			cliffs += 1
	print("cliff cells %.2f%% of land" % (100.0*cliffs/land))
	var far := 0.0
	for i in range(N*N):
		if gen.coast[i] > 30.0 and gen.water_kind[i] == gen.NONE:
			far = maxf(far, gen.fresh_dist[i])
	var fords := 0
	for r in gen.rivers:
		fords += r.fords.size()
	print("rivers %d, fords %d, lake islands?, farthest from fresh water %.0f m" % [gen.rivers.size(), fords, far])
	print("walkable: %.1f%% of dry land reachable from the crash, %.1f%% of land above 15 m" % [100.0*head/dry, 100.0*high_reached/maxi(high, 1)])
	quit()
