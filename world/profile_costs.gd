extends SceneTree
# Speed pass: what each part of the island costs at a view. For each view (on one preset) it times the frame with
# everything on, then with one part off at a time (turned back on after), and prints the frame time, the GPU
# and CPU render times, the draw calls and triangles, and the script time. The gain when a part is off is what
# it costs. Needs a window (vsync off):
#   engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_costs.gd -- 1057 Medium Summit Crash Jungle
# With "play": only the frame with everything on, three times per view, with the game's own step (60 a second)
# and the light update (every frame) running as in play, the clock and the player held still.

const WARMUP := 60
const FRAMES := 120

var g
var vp: RID
var hold := []  # [time, player position] while "play" runs the game step (a member: a lambda keeps a local's old value)

func _initialize() -> void:
	call_deferred("run")

func eye(p: Vector3, lift := 1.65) -> Vector3:
	return Vector3(p.x, g.ground_surface_height(p)+lift, p.z)

# Every visible thing under `node` (or the node itself).
func drawn(node: Node) -> Array:
	var out := []
	if node == null or not node.is_inside_tree():
		return out
	if node is VisualInstance3D or node is GPUParticles3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(drawn(child))
	return out

func everything(cls: String) -> Array:
	return drawn(g).filter(func(n: Node) -> bool: return n.is_class(cls))

# One timed sample: [frame ms, gpu ms, cpu render ms, process ms, physics ms, draw calls (scene, shadow), triangles (scene, shadow), objects]
func sample() -> Array:
	for i in range(WARMUP):
		await process_frame
	var frame := 0.0
	var gpu := 0.0
	var cpu := 0.0
	var script := 0.0
	var physics := 0.0
	var last := Time.get_ticks_usec()
	for i in range(FRAMES):
		await process_frame
		var now := Time.get_ticks_usec()
		frame += (now-last)/1000.0
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		script += Performance.get_monitor(Performance.TIME_PROCESS)*1000.0
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0
	var info := func(kind: int, what: int) -> int: return RenderingServer.viewport_get_render_info(vp, kind, what)
	return [frame/FRAMES, gpu/FRAMES, cpu/FRAMES, script/FRAMES, physics/FRAMES,
		info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)]

func row(label: String, r: Array, base: Array) -> String:
	return "  %-44s %6.2f ms (%+6.2f)  gpu %5.2f  cpu %5.2f  script %5.2f  phys %5.2f  draws %5d+%5d  tris %5.1fM+%5.1fM  objects %5d" % [
		label, r[0], r[0]-base[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]/1e6, r[8]/1e6, r[9]]

func run() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	root.add_child(g)
	await physics_frame
	for wait in range(600):  # let the far-tree impostors render first
		if g.impostors.ready_to_show: break
		await process_frame
	g.set_physics_process(false)
	g.started = true
	vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var s = g.story
	var camera := Camera3D.new()
	camera.fov = 76
	g.add_child(camera)
	camera.current = true
	var jungle: Vector3 = Vector3(g.jungles[0].x, 0, g.jungles[0].z) if not g.jungles.is_empty() else s.cabin
	var views := {
		"Crash": [eye(Vector3.ZERO), eye(g.axis*40.0+g.side*10.0, 1.0), 20.0],
		"Jungle": [eye(jungle), eye(jungle+g.axis*20.0, 2.0), 90.0],
		"Summit": [eye(s.station+Vector3(6, 0, 4)), eye(Vector3.ZERO, 0.0), 90.0],
		"Crash night": [eye(Vector3.ZERO), eye(g.axis*40.0+g.side*10.0, 1.0), 200.0],
	}
	var presets: Array = Array(args).filter(func(a: String) -> bool: return a in g.settings.PRESET_NAMES)
	g.settings.preset = presets[0] if not presets.is_empty() else "Medium"
	g.settings.fullscreen = args.has("full")  # the game opens fullscreen; the window is the old way to profile
	g.settings.apply()
	var only: Array = Array(args).filter(func(a: String) -> bool: return views.has(a))
	# The parts, each as [name, things to hide]; shadows and screen effects are switched, not hidden. Most of the
	# island is placed straight under it, so its top-level children are grouped by type and script (or name).
	var buckets := {}
	for child in g.get_children():
		if not (child is Node3D) or child == camera or child == g.player:
			continue
		var size := drawn(child).size()
		if size == 0:
			continue
		var key: String = child.get_class()
		if child.get_script() != null:
			key += " " + child.get_script().resource_path.get_file()
		elif not String(child.name).begins_with("@"):
			key += " " + String(child.name).rstrip("0123456789_")
		if not buckets.has(key):
			buckets[key] = [[], 0]
		buckets[key][0].append(child)
		buckets[key][1] += size
	var keys := buckets.keys()
	keys.sort_custom(func(a, b) -> bool: return buckets[a][1] > buckets[b][1])
	var parts := [["every flora batch", everything("MultiMeshInstance3D")], ["rocks (group)", get_nodes_in_group("rocks")],
		["omni and spot lights", everything("OmniLight3D")+everything("SpotLight3D")]]
	for key in keys.slice(0, 12):
		parts.append(["%s x%d" % [key, buckets[key][0].size()], buckets[key][0]])
	var lines: Array[String] = ["GPU %s, preset %s" % [RenderingServer.get_video_adapter_name(), g.settings.preset]]
	var play: bool = args.has("play")
	if play:
		physics_frame.connect(func() -> void:
			if hold.is_empty():
				return
			g.step_world(1.0/60.0)
			g.time = hold[0]
			g.player.position = hold[1]
			g.player.velocity = Vector3.ZERO)
		process_frame.connect(func() -> void:
			if not hold.is_empty() and hold.size() < 3:
				g.last_light_time = -1.0)  # in play the clock moves every frame
		parts.clear()
	for part in parts:
		lines.append("  %-44s %d nodes" % [part[0], part[1].size()])
	for view in views:
		if not only.is_empty() and not only.has(view):
			continue
		var pose: Array = views[view]
		camera.position = pose[0]
		camera.look_at(pose[1], Vector3.UP)
		g.player.position = pose[0]-Vector3.UP*1.65
		g.time = pose[2]
		g.canopy_shade = g.canopy_cover(g.player.position)
		g.update_light()
		hold = [pose[2], g.player.position] if play else []
		var base: Array = await sample()
		lines.append(view)
		lines.append(row("everything on", base, base))
		if play:
			for again in 2:
				lines.append(row("everything on, again", await sample(), base))
			if args.has("casters"):
				for round in 2:
					for c in g.caster_views:
						c.visibility_range_end = 230.0
					lines.append(row("shadow-only trees to 230 m (before)", await sample(), base))
					g.set_shadow_reach(g.sun.directional_shadow_max_distance)
					lines.append(row("shadow-only trees to %.0f m (now)" % g.caster_views[0].visibility_range_end, await sample(), base))
				continue
			if args.has("split"):
				var times := [0, 0, 0, 0]  # [pre-draw tick, drawing total, last post-draw tick, rest total]
				var pre := func() -> void:
					var now := Time.get_ticks_usec()
					if times[2] > 0:
						times[3] += now-times[2]
					times[0] = now
				var post := func() -> void:
					var now := Time.get_ticks_usec()
					times[1] += now-times[0]
					times[2] = now
				RenderingServer.frame_pre_draw.connect(pre)
				RenderingServer.frame_post_draw.connect(post)
				for i in range(FRAMES):
					await process_frame
				RenderingServer.frame_pre_draw.disconnect(pre)
				RenderingServer.frame_post_draw.disconnect(post)
				lines.append("  drawing (all views, the wait for the card and the screen) %.2f ms, everything else %.2f ms" % [times[1]/1000.0/FRAMES, times[3]/1000.0/FRAMES])
				continue
			if args.has("gpu"):
				var vpn: Viewport = root
				var tests := [
					["MSAA off", func(on: bool) -> void: vpn.msaa_3d = Viewport.MSAA_2X if on else Viewport.MSAA_DISABLED],
					["sun shadows off", func(on: bool) -> void: g.sun.shadow_enabled = on],
					["SSAO off", func(on: bool) -> void: g.atmosphere.ssao_enabled = on],
					["half resolution", func(on: bool) -> void: vpn.scaling_3d_scale = 1.0 if on else 0.5],
				]
				for t in tests:
					t[1].call(false)
					lines.append(row(t[0], await sample(), base))
					lines.append(row(t[0]+", again", await sample(), base))
					t[1].call(true)
					lines.append(row("  back on", await sample(), base))
				continue
			if not args.has("engine"):
				continue
			# Engine work on the main thread that the scripts' own timers miss, one kind at a time.
			var every: Array = root.find_children("*", "", true, false)
			var kinds := {
				"animation players and trees": every.filter(func(n: Node) -> bool: return n is AnimationMixer),
				"3D sound players": every.filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D),
				"CPU particles": every.filter(func(n: Node) -> bool: return n is CPUParticles3D),
				"GPU particles": every.filter(func(n: Node) -> bool: return n is GPUParticles3D),
				"nodes with _physics_process": every.filter(func(n: Node) -> bool: return n != g and n.is_physics_processing()),
				"rigid bodies": every.filter(func(n: Node) -> bool: return n is RigidBody3D),
				"areas": every.filter(func(n: Node) -> bool: return n is Area3D),
				"skeletons": every.filter(func(n: Node) -> bool: return n is Skeleton3D),
			}
			for kind in kinds:
				var nodes: Array = kinds[kind]
				var modes := nodes.map(func(n: Node) -> int: return n.process_mode)
				for n in nodes:
					n.process_mode = Node.PROCESS_MODE_DISABLED
				lines.append(row("%s off (%d)" % [kind, nodes.size()], await sample(), base))
				for i in nodes.size():
					nodes[i].process_mode = modes[i]
			hold.append("still")  # a third entry: the light update is no longer forced
			lines.append(row("light update off", await sample(), base))
			hold.resize(2)
			var layers: Array = every.filter(func(n: Node) -> bool: return n is CanvasLayer and n.visible)
			for n in layers:
				n.hide()
			lines.append(row("on-screen layers hidden (%d)" % layers.size(), await sample(), base))
			for n in layers:
				n.show()
			PhysicsServer3D.set_active(false)
			lines.append(row("physics server off", await sample(), base))
			PhysicsServer3D.set_active(true)
			hold = []
			lines.append(row("game step off (as before)", await sample(), base))
			hold = [pose[2], g.player.position]
			continue
		for part in parts:
			var was := []
			for n in part[1]:
				was.append(n.visible)
				n.visible = false
			lines.append(row(part[0]+" off", await sample(), base))
			for i in part[1].size():
				part[1][i].visible = was[i]
		# Flora shadows: normal casters stop casting, and the shadow-only stand-ins are hidden.
		var flora: Array = everything("MultiMeshInstance3D")
		var only_shadow := flora.filter(func(n: Node) -> bool: return n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and n.visible)
		var casting := flora.filter(func(n: Node) -> bool: return n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		for n in only_shadow:
			n.visible = false
		lines.append(row("flora shadow-only stand-ins hidden (%d)" % only_shadow.size(), await sample(), base))
		for n in casting:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lines.append(row("...and the rest cast none (%d)" % casting.size(), await sample(), base))
		for n in casting:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for n in only_shadow:
			n.visible = true
		var sun_shadow: bool = g.sun.shadow_enabled
		g.sun.shadow_enabled = false
		g.moon.shadow_enabled = false
		lines.append(row("sun and moon shadows off", await sample(), base))
		g.sun.shadow_enabled = sun_shadow
		g.moon.shadow_enabled = sun_shadow
		var env: Environment = g.atmosphere
		var effects := {"ssao_enabled": env.ssao_enabled, "ssr_enabled": env.ssr_enabled, "glow_enabled": env.glow_enabled,
			"fog_enabled": env.fog_enabled, "volumetric_fog_enabled": env.volumetric_fog_enabled}
		for key in effects:
			env.set(key, false)
		lines.append(row("screen effects off", await sample(), base))
		for key in effects:
			env.set(key, effects[key])
		var msaa: int = root.msaa_3d
		root.msaa_3d = Viewport.MSAA_DISABLED
		lines.append(row("MSAA off", await sample(), base))
		root.msaa_3d = msaa
		var processing := []
		for n in g.find_children("*", "", true, false):
			if n.is_processing():
				processing.append(n)
				n.set_process(false)
		lines.append(row("scripts' _process off (%d)" % processing.size(), await sample(), base))
		for n in processing:
			n.set_process(true)
		for n in processing:  # and one at a time
			n.set_process(false)
			var what: String = n.get_script().resource_path.get_file() if n.get_script() != null else String(n.name)
			lines.append(row("  _process off: " + what, await sample(), base))
			n.set_process(true)
	for line in lines:
		print(line)
	quit()
