extends SceneTree
# World v7: top-down map of the generator alone (fast, no world built). Headless:
#   engine/Godot_console.exe --headless --path . --script world/map_terrain.gd -- <seed> [out.png]
# Regions tinted (grassland yellow-green, forest dark green, wetland teal, highland tan, beach sand),
# hill-shaded, rivers and lakes blue, waterfalls red, the crash site white.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var gen = load("res://world/generator/worldgen.gd").new()
	gen.build(int(args[0]) if args.size() > 0 else 1057)
	var size: int = gen.N
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var tints := [Color("8fb04a"), Color("2f5f2a"), Color("3f8a7a"), Color("b0a080"), Color("e0d0a0")]
	for z in range(size):
		for x in range(size):
			var i: int = z*size+x
			var c := Color("1d4d7a").lerp(Color("4aa0b0"), clampf(1.0+gen.height[i]/20.0, 0.0, 1.0))
			if gen.coast[i] > 0.0 or gen.height[i] > gen.SEA:
				c = tints[gen.region[i]]
				var shade: float = clampf(0.75+(gen.height[mini(i+1, size*size-1)]-gen.height[maxi(i-size, 0)])*0.15, 0.4, 1.3)
				c = c*shade
				c = c.lerp(Color.WHITE, clampf(gen.height[i]/120.0, 0.0, 0.4))
			match int(gen.water_kind[i]):
				1: c = Color("2a6fd0")
				2: c = Color("3aa8a0")
				3: c = Color("3a8ff0")
			img.set_pixel(x, z, c)
	for f in gen.falls:
		var p: Vector3 = f.top
		img.set_pixel(clampi(int((p.x-gen.ORIGIN)/gen.CELL), 0, size-1), clampi(int((p.z-gen.ORIGIN)/gen.CELL), 0, size-1), Color.RED)
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			img.set_pixel(size/2+dx, size/2+dz, Color.WHITE)
	img.save_png(args[1] if args.size() > 1 else "res://world/review/map.png")
	print("map saved")
	quit()
