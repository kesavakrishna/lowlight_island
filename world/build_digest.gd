extends SceneTree
# A digest of everything the island build makes, to show a speed change leaves the island exactly as it was.
#   engine/Godot_console.exe --path . --audio-driver Dummy --resolution 640x360 --script world/build_digest.gd -- <seed> <out.txt>
# In a window: headless, the plant batches' buffers read back empty. One line per part (each generator field,
# each island field, each top-level node's whole subtree) with its SHA-256; diff two runs' files.

# Lookup caches added by speed work: not part of the island.
const CACHES := ["floor_cells", "floor_cells_count"]
var seen := {}  # object instance id -> its digest (shared meshes, materials, objects)
var counts := {"multimesh floats": 0, "mesh vertices": 0, "shape faces": 0}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var g = load("res://island.tscn").instantiate()
	g.world_seed = int(args[0]) if args.size() > 0 else 1057
	var out: String = args[1] if args.size() > 1 else "user://digest.txt"
	var t := Time.get_ticks_msec()
	root.add_child(g)
	await physics_frame
	print("built in %d ms" % (Time.get_ticks_msec()-t))
	t = Time.get_ticks_msec()
	var lines := PackedStringArray()
	for name in script_vars(g.gen):
		lines.append("gen.%s %s" % [name, digest_of(g.gen.get(name))])
	for name in script_vars(g):
		lines.append("island.%s %s" % [name, digest_of(g.get(name))])
	lines.append("rng.state %d" % g.rng.state)
	var i := 0
	for child in g.get_children():
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		var n := feed_tree(ctx, child)
		lines.append("node.%04d %s %d %s" % [i, child.get_class(), n, ctx.finish().hex_encode()])
		i += 1
	var all := HashingContext.new()
	all.start(HashingContext.HASH_SHA256)
	all.update("\n".join(lines).to_utf8_buffer())
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string("\n".join(lines)+"\n")
	f.close()
	print("digest %s  (%d parts, %s; %d ms)" % [all.finish().hex_encode().substr(0, 16), lines.size(), counts, Time.get_ticks_msec()-t])
	quit()

func script_vars(o: Object) -> PackedStringArray:
	var names := PackedStringArray()
	for p in o.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name not in CACHES:
			names.append(p.name)
	return names

func feed_tree(ctx: HashingContext, n: Node) -> int:
	var count := 1
	ctx.update(n.get_class().to_utf8_buffer())
	if n.get_script() != null:
		ctx.update(str(n.get_script().resource_path).to_utf8_buffer())
	if n is Node3D:
		ctx.update(var_to_bytes([n.transform, n.visible]))
	if n is GeometryInstance3D:
		ctx.update(var_to_bytes([n.cast_shadow, n.visibility_range_begin, n.visibility_range_end, n.visibility_range_begin_margin,
			n.visibility_range_end_margin, n.visibility_range_fade_mode, n.layers, n.get_instance_shader_parameter("lod_fade"),
			n.get_instance_shader_parameter("lod_centre")]))
		ctx.update(digest_of(n.material_override).to_utf8_buffer())
	if n is MeshInstance3D:
		ctx.update(digest_of(n.mesh).to_utf8_buffer())
		for s in n.get_surface_override_material_count():
			ctx.update(digest_of(n.get_surface_override_material(s)).to_utf8_buffer())
	if n is MultiMeshInstance3D and n.multimesh != null:
		var mm: MultiMesh = n.multimesh
		var buffer := mm.buffer
		counts["multimesh floats"] += buffer.size()
		ctx.update(var_to_bytes([mm.instance_count, mm.visible_instance_count, mm.transform_format, mm.use_colors, mm.use_custom_data]))
		ctx.update(var_to_bytes(buffer))
		ctx.update(digest_of(mm.mesh).to_utf8_buffer())
	if n is CollisionShape3D:
		ctx.update(digest_of(n.shape).to_utf8_buffer())
	if n is CollisionObject3D:
		ctx.update(var_to_bytes([n.collision_layer, n.collision_mask]))
	if n is Light3D:
		ctx.update(var_to_bytes([n.light_color, n.light_energy, n.shadow_enabled]))
	for c in n.get_children():
		count += feed_tree(ctx, c)
	return count

func digest_of(v) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	feed(ctx, v)
	return ctx.finish().hex_encode().substr(0, 24)

func feed(ctx: HashingContext, v) -> void:
	match typeof(v):
		TYPE_OBJECT:
			ctx.update(object_digest(v).to_utf8_buffer())
		TYPE_ARRAY:
			ctx.update(("[%d" % v.size()).to_utf8_buffer())
			for e in v:
				feed(ctx, e)
		TYPE_DICTIONARY:
			ctx.update(("{%d" % v.size()).to_utf8_buffer())
			for k in v:
				feed(ctx, k)
				feed(ctx, v[k])
		TYPE_RID:
			ctx.update("rid".to_utf8_buffer())
		TYPE_CALLABLE, TYPE_SIGNAL:
			ctx.update("callable".to_utf8_buffer())
		_:
			ctx.update(var_to_bytes(v))

func object_digest(o: Object) -> String:
	if o == null or not is_instance_valid(o):
		return "null"
	if o is Node:
		return "node:" + o.get_class()
	var id := o.get_instance_id()
	if seen.has(id):
		return seen[id]
	seen[id] = "cycle"
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(o.get_class().to_utf8_buffer())
	if o is Resource and o.resource_path != "" and not o.resource_path.contains("::"):
		ctx.update(("path:" + o.resource_path).to_utf8_buffer())  # loaded from disk: fixed
	elif o is ArrayMesh:
		for s in o.get_surface_count():
			var arrays: Array = o.surface_get_arrays(s)
			counts["mesh vertices"] += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			feed(ctx, arrays)
			ctx.update(var_to_bytes(o.surface_get_primitive_type(s)))
			feed(ctx, o.surface_get_material(s))
	elif o is ConcavePolygonShape3D:
		var faces: PackedVector3Array = o.get_faces()
		counts["shape faces"] += faces.size()/3
		ctx.update(var_to_bytes(faces))
	elif o is Resource:
		for p in o.get_property_list():
			if p.usage & PROPERTY_USAGE_STORAGE and p.name not in ["resource_local_to_scene", "resource_name", "script"]:
				ctx.update(p.name.to_utf8_buffer())
				feed(ctx, o.get(p.name))
	else:
		for p in o.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.name not in CACHES:
				ctx.update(p.name.to_utf8_buffer())
				feed(ctx, o.get(p.name))
	var d := ctx.finish().hex_encode().substr(0, 24)
	seen[id] = d
	return d
