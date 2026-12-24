extends RefCounted
# World v7 (owner, round 5): small ambient wildlife. No threats and no herds or birds yet.
#   butterflies  over the grasslands and flower drifts by day, gone at night
#   fish         in rivers and lakes, swimming to and fro under the surface
#   frogs        on the banks of streams, lakes and marsh pools, hopping now and then
# (The night's glowing insects are the fireflies in island.gd's build_motes.) Everything is a MultiMesh
# batched per 128 m tile with a short visibility range, and moves in its vertex shader only, so it costs
# no script time per frame.

var g
var rng := RandomNumberGenerator.new()
var counts := {"butterflies": 0, "fish": 0, "frogs": 0}

const BUTTERFLY_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
global uniform float night_amount;
global uniform float gloom;
varying float phase;
void vertex() {
	phase = INSTANCE_CUSTOM.x*6.283;
	float t = TIME*(0.35+0.15*INSTANCE_CUSTOM.y)+phase;
	// Wings flap about the body (x = 0); the whole insect wanders round its home spot.
	VERTEX.y += abs(VERTEX.x)*sin(TIME*15.0+phase)*1.3;
	vec3 wander = vec3(2.2*sin(t)+0.8*sin(t*2.3), 0.5*sin(t*1.7)+0.25*sin(TIME*3.1+phase), 2.0*cos(t*0.8)+0.7*cos(t*1.9));
	VERTEX += wander;
}
void fragment() {
	if (night_amount > 0.6) { discard; }
	vec2 w = UV*2.0-1.0;
	float wing = 1.0-smoothstep(0.75, 1.0, length(vec2(abs(w.x)-0.35, w.y)*vec2(1.3, 1.0)));
	if (wing < 0.5) { discard; }
	vec3 tint = mix(COLOR.rgb, vec3(0.42, 0.4, 0.35), 0.8*gloom);  // gloom turns the butterflies into pale moths
	ALBEDO = mix(tint, vec3(0.08), smoothstep(0.55, 0.75, length(vec2(abs(w.x)-0.35, w.y))));
	ROUGHNESS = 0.8;
}
"""

const FISH_SHADER := """
shader_type spatial;
render_mode cull_disabled;
global uniform float night_amount;
void vertex() {
	float phase = INSTANCE_CUSTOM.x*6.283;
	float reach = 0.8+2.0*INSTANCE_CUSTOM.y;
	float s = sin(TIME*0.25+phase);
	// To and fro along the fish's own axis (x), turning at each end; the tail swishes.
	float dir = sign(cos(TIME*0.25+phase));
	VERTEX.x *= dir;
	VERTEX.z += sin(VERTEX.x*9.0-TIME*9.0)*0.035*smoothstep(0.0, -0.2, VERTEX.x*dir);
	VERTEX.x += s*reach;
	VERTEX.z += 0.4*sin(TIME*0.6+phase*2.0);
}
void fragment() {
	ALBEDO = mix(vec3(0.42, 0.45, 0.38), vec3(0.75, 0.78, 0.72), COLOR.r)*(1.0-0.6*night_amount);
	ROUGHNESS = 0.35;
	METALLIC = 0.2;
}
"""

const FROG_SHADER := """
shader_type spatial;
void vertex() {
	float phase = INSTANCE_CUSTOM.x*6.283;
	float hop = pow(max(sin(TIME*0.45+phase), 0.0), 24.0);
	VERTEX.y += hop*0.22;
	VERTEX.x += hop*0.1;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.45;
}
"""

func setup(game) -> void:
	g = game
	rng.seed = g.world_seed ^ 553311

func build() -> void:
	var butterflies := {}
	var fish := {}
	var frogs := {}
	# Butterflies: groups over the grassland, thicker where the flower drifts are.
	for s in g.gen.seeds:
		if s[1] != g.gen.GRASS:
			continue
		for k in range(rng.randi_range(4, 8)):
			var at := Vector3(s[0].x, 0, s[0].y)+Vector3(rng.randf_range(-70, 70), 0, rng.randf_range(-70, 70))
			if g.gen.weight(at, g.gen.GRASS) < 0.5 or g.freshwater_distance(at) < 2.0:
				continue
			var tint: Color = [Color("f2c94c"), Color("f2994a"), Color("56ccf2"), Color("bb6bd9"), Color("f4f1e8")][rng.randi()%5]
			for j in range(rng.randi_range(2, 6)):
				var p := at+Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))
				p.y = g.ground_surface_height(p)+rng.randf_range(0.6, 1.6)
				add(butterflies, p, rng.randf()*TAU, 1.0, tint.lerp(Color.WHITE, rng.randf()*0.2))
	# Fish and frogs: sample the water cells.
	for attempt in range(60000):
		var p := Vector3(rng.randf_range(-1150, 1150), 0, rng.randf_range(-1150, 1150))
		var kind: int = g.gen.water_kind_at(p)
		if kind == g.gen.NONE:
			# A bank: dry ground within 2 m of fresh water.
			if counts.frogs < 900 and g.gen.fresh_distance_at(p) < 2.0 and g.gen.coast_at(p) > 10.0 and rng.randf() < 0.5:
				p.y = g.ground_surface_height(p)
				add(frogs, p, rng.randf()*TAU, rng.randf_range(0.8, 1.3), Color("4f7a2a").lerp(Color("8a9a3a"), rng.randf()))
				counts.frogs += 1
			continue
		var level: float = g.gen.water_level_at(p)
		var depth: float = level-g.ground_surface_height(p)
		if depth < 0.45 or counts.fish >= 2200:
			continue
		var heading := rng.randf()*TAU
		if kind == g.gen.RIVER:
			var flow: Vector3 = g.gen.flow_at(p)
			if flow.length() > 0.05:
				heading = atan2(-flow.z, flow.x)
		for j in range(rng.randi_range(1, 4)):  # small shoals
			var q := p+Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.5, 1.5))
			q.y = level-minf(depth*0.5, 0.6)
			add(fish, q, heading+rng.randf_range(-0.3, 0.3), rng.randf_range(0.7, 1.4), Color(rng.randf(), 0, 0))
			counts.fish += 1
	counts.butterflies = commit(butterflies, butterfly_mesh(), BUTTERFLY_SHADER, 70.0)
	counts.fish = commit(fish, fish_mesh(), FISH_SHADER, 45.0)
	counts.frogs = commit(frogs, frog_mesh(), FROG_SHADER, 40.0)
	print("critters ", counts)

func add(groups: Dictionary, p: Vector3, yaw: float, size: float, colour: Color) -> void:
	var key := Vector2i(floori(p.x/128.0), floori(p.z/128.0))
	if not groups.has(key):
		groups[key] = []
	groups[key].append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE*size), p), colour])

func commit(groups: Dictionary, mesh: Mesh, code: String, reach: float) -> int:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	var total := 0
	for key in groups:
		var items: Array = groups[key]
		var centre: Vector3 = items[0][0].origin
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.use_custom_data = true
		batch.mesh = mesh
		batch.instance_count = items.size()
		for i in range(items.size()):
			var t: Transform3D = items[i][0]
			t.origin -= centre
			batch.set_instance_transform(i, t)
			batch.set_instance_color(i, items[i][1])
			batch.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0, 0))
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		view.material_override = material
		view.position = centre
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_end = reach
		view.extra_cull_margin = 6.0
		g.add_child(view)
		total += items.size()
	return total

# Two wings, each a quad from the body out to the side, UV across both.
func butterfly_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.07
	var corners := [Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3(w, 0, w), Vector3(-w, 0, w)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color.WHITE)
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[k])
		st.add_vertex(corners[k])
	return st.commit()

# A small fish: a flattened diamond body along x (head +x) with a forked tail.
func fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var head := Vector3(0.16, 0, 0)
	var tail := Vector3(-0.12, 0, 0)
	var top := Vector3(0.02, 0.045, 0)
	var belly := Vector3(0.02, -0.035, 0)
	var left := Vector3(0.02, 0, 0.025)
	var right := Vector3(0.02, 0, -0.025)
	var fin_a := Vector3(-0.2, 0.05, 0)
	var fin_b := Vector3(-0.2, -0.04, 0)
	var tris := [[head, top, left], [head, right, top], [head, left, belly], [head, belly, right],
		[tail, left, top], [tail, top, right], [tail, belly, left], [tail, right, belly], [tail, fin_a, fin_b], [tail, fin_b, fin_a]]
	for tri in tris:
		var n: Vector3 = (tri[1]-tri[0]).cross(tri[2]-tri[0]).normalized()
		for v in tri:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()

# A squat frog: a low rounded body with two eye bumps.
func frog_mesh() -> ArrayMesh:
	var body := SphereMesh.new()
	body.radius = 0.06
	body.height = 0.07
	body.radial_segments = 8
	body.rings = 4
	var st := SurfaceTool.new()
	st.create_from(body, 0)
	var out := st.commit()
	var eyes := SphereMesh.new()
	eyes.radius = 0.018
	eyes.height = 0.036
	eyes.radial_segments = 6
	eyes.rings = 3
	for side in [-1.0, 1.0]:
		var e := SurfaceTool.new()
		e.create_from(eyes, 0)
		var arrays := e.commit_to_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in range(verts.size()):
			verts[i] += Vector3(0.035, 0.03, side*0.025)
		arrays[Mesh.ARRAY_VERTEX] = verts
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
