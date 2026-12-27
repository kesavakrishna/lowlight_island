extends RefCounted
# What the wind can move among the props: the tent, the awning, the nets, the coat, and what hangs on strings. Once, while
# loading, each point of these models gets told how freely it moves and which way; world/life/cloth.gdshader does the rest.

const LOOSE := {"tent": 0.13, "awning": 0.3, "net": 0.16, "coat": 0.05, "alarm_line": 0.09, "herbs": 0.05, "herbs_b": 0.05}   # metres, at most, in a storm
const TINS := [-0.61, -0.43, -0.27, -0.09, 0.08, 0.26, 0.42, 0.59]   # where they hang along the alarm line

# The same model, ready for the wind, in the kit's own paint.
static func loosen(prop: String, still: Mesh, paint: ORMMaterial3D) -> ArrayMesh:
	var parts := still.surface_get_arrays(0)
	var points: PackedVector3Array = parts[Mesh.ARRAY_VERTEX]
	var ways := PackedColorArray()
	var strings := PackedVector2Array()
	for p in points:
		var move := freedom(prop, p)
		var way := Vector3(move.x, move.y, move.z).normalized()*0.5+Vector3.ONE*0.5
		ways.append(Color(way.x, way.y, way.z, clampf(move.w, 0.0, 1.0)))
		strings.append(string(prop, p))
	parts[Mesh.ARRAY_COLOR] = ways
	parts[Mesh.ARRAY_TEX_UV2] = strings
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	mesh.custom_aabb = still.get_aabb().grow(LOOSE[prop])
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://world/life/cloth.gdshader")
	cloth.set_shader_parameter("paint", paint.albedo_texture)
	cloth.set_shader_parameter("orm", paint.orm_texture)
	cloth.set_shader_parameter("relief", paint.normal_texture)
	cloth.set_shader_parameter("loose", LOOSE[prop])
	mesh.surface_set_material(0, cloth)
	return mesh

# Which way a point can go (xyz), and how freely (w: 0 where it is tied or nailed, 1 where it moves the most).
static func freedom(prop: String, p: Vector3) -> Vector4:
	match prop:
		"tent":   # held along the ridge and the ground: the sides belly out
			var down := absf(p.z)/0.85
			var ends := smoothstep(0.55, 1.1, absf(p.x)/1.15)
			return Vector4(0, 0.54, 0.84*signf(p.z), sin(PI*clampf(down, 0.0, 1.0))*(0.7+0.3*ends))
		"awning":   # held at its four corners
			var x := clampf((p.x+1.65)/3.3, 0.0, 1.0)
			var z := clampf((p.z+1.6)/3.2, 0.0, 1.0)
			return Vector4(0, 1, 0, (sin(PI*x)+sin(PI*z))*0.5 if p.y > 1.5 and maxf(sin(PI*x), sin(PI*z)) > 0.3 else 0.0)
		"net":   # held along its top
			return Vector4(0, 0, -1, pow(clampf((1.65-p.y)/1.5, 0.0, 1.0), 1.4))
		"coat":
			return Vector4(0.5, 0, -1, pow(clampf((1.4-p.y)/0.85, 0.0, 1.0), 1.4))
		"alarm_line":
			return Vector4(0.25, 0, 1, clampf((-0.095*(1.0-pow(p.x/0.8, 2.0))-p.y)/0.22, 0.0, 1.0))
	return Vector4(0.4, 0, 1, clampf(-p.y/0.44, 0.0, 1.0))   # herbs, hung by their stalks

# Its rhythm, and 1 if it swings from a string.
static func string(prop: String, p: Vector3) -> Vector2:
	if prop == "alarm_line":
		var nearest: float = TINS[0]
		for x: float in TINS:
			if absf(p.x-x) < absf(p.x-nearest):
				nearest = x
		return Vector2(nearest, 1)
	return Vector2(0.4, 1) if prop.begins_with("herbs") else Vector2.ZERO
