extends SceneTree
# Top-down map of the generated land, without building the world (fast). Headless:
#   engine/Godot_console.exe --headless --path . --script world/map_terrain.gd -- <seed> [out.png]
# Height shaded green (low) to tan (high), karst mesas tinted red, water blue, the crash a white dot.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var g = load("res://island.gd").new()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	g.water.setup(g)
	g.generate_layout()
	var size := 400
	var span := 2600.0
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var mesa := 0
	var land := 0
	for y in range(size):
		for x in range(size):
			var p := Vector3((x/float(size)-0.5)*span, 0, (y/float(size)-0.5)*span)
			var h: float = g.elevation(p)
			var c := Color("1d4d7a")
			if h > g.water.SEA_BASE+0.1:
				land += 1
				var lift: float = g.karst_lift(p, g.coast_depth(p), p.dot(g.axis))
				c = Color("3f7a35").lerp(Color("c9b48a"), clampf(h/90.0, 0.0, 1.0))
				if lift > 3.0:
					mesa += 1
					c = c.lerp(Color("b0443a"), 0.45)
				if g.swamp_weight(p) > 0.3:
					c = Color("3a78a8")
			if p.length() < 8.0:
				c = Color.WHITE
			img.set_pixel(x, y, c)
	print("land %d px, mesa %.0f%% of land" % [land, 100.0*mesa/maxf(land, 1)])
	img.save_png(args[1] if args.size() > 1 else "res://world/review/map.png")
	g.free()
	quit()
