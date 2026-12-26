extends RefCounted
# The waterfalls: one full curtain from side to side, loose strands and drops in front of it, spray where it lands, and
# mist that the moon, the lamps and your flashlight show up. The rock round a fall is wet (world/limestone.gdshader).
# Where they are comes from the generator (gen.falls); world/sound.gd gives them their roar.

const PULL := 9.8
const DEEPER := 0.6         # how far the water goes on down into the pool
const FROM_LIP := 2.0       # where it leaves the rock, in metres past the lip
const THROWN := 2.6         # how much farther out it lands
const MOST := 12            # as many wet places as the rocks' shader knows (world/limestone.gdshader)

var g

func build(game) -> void:
	g = game
	var wet := PackedVector4Array()
	for f in g.gen.falls:
		var wide := maxf(float(f.width)+2.4, 6.0)
		var falls_for := sqrt(2.0*(f.top.y-f.foot.y+DEEPER)/PULL)
		curtain(f, wide, falls_for, false)
		curtain(f, wide*0.94, falls_for, true)
		mist(f, wide)
		spray(f, wide)
		var middle: Vector3 = (f.top+f.foot)*0.5+f.dir*2.0
		wet.append(Vector4(middle.x, middle.y, middle.z, wide*0.5+2.5+(f.top.y-f.foot.y)*0.4))
	wet.resize(MOST)
	for stone in [g.karst.material, g.karst.model_material, g.karst.pebble_material]:
		stone.set_shader_parameter("falls", wet)

# The path of falling water: out at a steady speed, down faster and faster. No two parts of the lip throw it equally far.
func curtain(f: Dictionary, wide: float, falls_for: float, loose: bool) -> void:
	var across: Vector3 = f.dir.cross(Vector3.UP)
	var uneven := FastNoiseLite.new()
	uneven.seed = int(f.top.x*7.0+f.top.z*13.0)+int(loose)
	uneven.frequency = 0.22
	var columns := clampi(roundi(wide/0.6), 8, 30)
	var rows := 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows+1:
		var t := falls_for*r/rows
		for c in columns+1:
			var x := (float(c)/columns-0.5)*wide
			var far := uneven.get_noise_1d(x)
			var out := FROM_LIP+0.3*far+THROWN*(1.0+0.35*far)*t/falls_for+(0.3*t/falls_for if loose else 0.0)
			st.set_uv(Vector2(x, t))
			st.set_uv2(Vector2(float(c)/columns, float(r)/rows))
			st.add_vertex(f.top+f.dir*out+across*x*(1.0-0.05*t/falls_for)+Vector3.UP*(0.06-0.1*absf(far)-0.5*PULL*t*t))
	for r in rows:
		for c in columns:
			var i := r*(columns+1)+c
			for corner in [i, i+1, i+columns+2, i, i+columns+2, i+columns+1]:
				st.add_index(corner)
	st.generate_normals()
	st.generate_tangents()
	var sheet := MeshInstance3D.new()
	sheet.mesh = st.commit()
	var water := ShaderMaterial.new()
	water.shader = preload("res://world/waterfall.gdshader")
	water.set_shader_parameter("falling", preload("res://world/ground/falling.webp"))
	water.set_shader_parameter("loose", loose)
	water.set_shader_parameter("wide", wide)
	sheet.material_override = water
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if loose:
		sheet.visibility_range_end = 90.0
	g.add_child(sheet)

# Near by it is real mist in the air, which takes the light; far off, where the game's mist ends, a soft picture of it.
func mist(f: Dictionary, wide: float) -> void:
	var drop: float = f.top.y-f.foot.y
	var lands: Vector3 = f.foot+f.dir*(FROM_LIP+THROWN)
	var air := FogMaterial.new()
	air.density = 0.08
	air.albedo = Color(0.66, 0.7, 0.7)
	air.height_falloff = 0.25
	air.edge_fade = 0.7
	var cloud := FogVolume.new()
	cloud.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	cloud.size = Vector3(wide*1.7, 5.0+drop*0.8, 13.0)
	cloud.material = air
	cloud.position = lands+Vector3.UP*(0.6+drop*0.15)
	cloud.basis = Basis.looking_at(f.dir, Vector3.UP)
	g.add_child(cloud)
	var far := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(wide*1.6, 3.5+drop*0.7)
	far.mesh = sheet
	far.position = lands+Vector3.UP*1.3
	var haze := ShaderMaterial.new()
	haze.shader = preload("res://waterfall_mist.gdshader")
	far.material_override = haze
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.visibility_range_begin = 40.0
	far.visibility_range_end = 190.0
	g.add_child(far)

# Drops thrown up where it lands.
func spray(f: Dictionary, wide: float) -> void:
	var drops := GPUParticles3D.new()
	drops.amount = clampi(roundi(wide*14.0), 60, 200)
	drops.lifetime = 0.8
	drops.randomness = 1.0
	var throw := ParticleProcessMaterial.new()
	throw.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	throw.emission_box_extents = Vector3(wide*0.45, 0.05, 0.6)
	throw.direction = Vector3(0, 1, -0.5)
	throw.spread = 38.0
	throw.initial_velocity_min = 1.0
	throw.initial_velocity_max = minf(1.5+(f.top.y-f.foot.y)*0.35, 5.0)
	throw.gravity = Vector3(0, -PULL, 0)
	throw.scale_min = 0.4
	throw.scale_max = 1.3
	drops.process_material = throw
	var drop := QuadMesh.new()
	drop.size = Vector2(0.05, 0.07)
	var look := StandardMaterial3D.new()
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	look.albedo_color = Color(0.75, 0.8, 0.8)
	look.roughness = 0.4
	drop.material = look
	drops.draw_pass_1 = drop
	drops.position = f.foot+f.dir*(FROM_LIP+THROWN)+Vector3.UP*0.05
	drops.basis = Basis.looking_at(f.dir, Vector3.UP)
	drops.visibility_aabb = AABB(Vector3(-wide*0.5-1.0, -1.0, -3.0), Vector3(wide+2.0, 5.0, 6.0))
	drops.visibility_range_end = 55.0
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(drops)
