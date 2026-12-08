extends RefCounted

var g
var random := RandomNumberGenerator.new()
var instances := {}
var colors := {}
var cells := {}
var lamps:Array[OmniLight3D]=[]
var collision_shapes := {}
const TREES := [
	["Vine Column Tree","Karst Fig A","Emergent Giant","Giant Fan Palm A"],
	["Tiered Pagoda Tree","Teal Candle Conifer A","Giant Fan Palm B","Tree Fern B"],
	["Split-Leaf Understory Tree","Giant Fan Palm A","Tree Fern A","Giant Fan Palm B"],
	["Karst Fig B","Teal Candle Conifer B","Tiered Pagoda Tree","Tree Fern A"]]
const HERBS := [
	["Broad-Leaf Carpet","Split-Leaf Monstera","Moss Mound","Broad Paddle Plant"],
	["Jungle Tall Grass","Orange Fan Plant A","Heliconia Clump","Red-Heart Fan Palm"],
	["Lime Fern Carpet","Coiled Fiddlehead Clump","Red Spike Marsh Plant","Broad Paddle Plant"],
	["Leaf Litter Patch","Purple Fern Fan","Pink Bract Plant","Orange Fan Plant B"]]
const FLOOR_STONES := ["Moss-Shoulder Bank Stone","Fractured Ochre Wedge","Root-Crevice Chips","Mossy Boulder B"]
const WET_STONES := ["Thumbprint River Pebble","Quartz-Ribbon Skipping Stone","Shallow-Water Pebble Pocket","Cobble Bed"]
const NURSEWOOD := ["Fallen Giant Log A","Fallen Giant Log B","Root Arch","Mossy Root Stump"]
const NIGHT := ["Glow Tendril Plant","Glow Fan Bromeliad","Magenta Glow Fern","Giant Glow Mushroom A","Giant Glow Mushroom B"]

# v9: [colour, night strength] per glowing surface. (Owner: a realistic glow, a touch dimmer: the strengths
# were 3-3.6, which blew the caps out to white; the colour now holds, brightest under the cap and on the spots.)
const NIGHT_COLOURS := {
	"Giant Glow Mushroom A": {"Glow": [Color("c24bff"), 1.7], "Cap": [Color("5b1fa8"), 0.45], "Spots": [Color("3fe8ff"), 2.1]},
	"Giant Glow Mushroom B": {"Glow": [Color("2bd6ff"), 1.7], "Cap": [Color("0e5d80"), 0.45], "Spots": [Color("ff4fd6"), 2.1]},
	"Glow Fan Bromeliad": {"Glow": [Color("38b4ff"), 2.0]},
	"Magenta Glow Fern": {"Glow": [Color("ff3ccf"), 2.0]},
	"Glow Tendril Plant": {"Glow": [Color("3cffb1"), 2.0]},
}

func setup(game) -> void:
	g=game
	random.seed=g.world_seed ^ 728045
	for kind in JSON.parse_string(FileAccess.get_file_as_string("res://flora/ecosystem.json")):
		var mesh: ArrayMesh=load("res://flora/"+kind+".res")
		g.flora[kind]=mesh
		for i in mesh.get_surface_count():
			var mat=mesh.surface_get_material(i)
			if mat is StandardMaterial3D and mat.emission_enabled:
				# v9 (owner: Pandora-level nights): saturated glow colours, caps that glow too, and a night
				# strength per surface (island.update_light). Every surface has emission switched on, most of
				# them black: the plant's light colour is now its brightest glow, not its last surface (the
				# mushrooms' was the black spots, so their glow lights were black).
				var tint: Dictionary=NIGHT_COLOURS.get(kind,{})
				if tint.has(mat.resource_name):
					mat.emission=tint[mat.resource_name][0]
					mat.set_meta("night_energy",tint[mat.resource_name][1])
				g.glow_materials.append(mat)
				if mat.emission.get_luminance()>0.05 and (not colors.has(kind) or mat.emission.get_luminance()>colors[kind].get_luminance()):
					colors[kind]=mat.emission
	for kind in ["Giant Fan Palm A","Giant Fan Palm B"]:
		var h:=10.0 if kind.ends_with("A") else 8.0
		var lean:=.95 if kind.ends_with("A") else 2.5
		var trunk: Array=[]
		for i in 5:
			var t:=i*.25
			trunk.append([lean*t*t,h*t,.25*sin(t*PI)])
		g.skeletons[kind]={"height":h,"trunk":trunk,"trunkRadii":[.42,.32,.29,.27,.32],"crownReach":3.8,"branches":[]}

func bed(p:Vector3)->Vector3:
	p.y=g.ground_surface_height(p)
	return p

func on_land(p:Vector3)->bool:
	return g.open_ground(p) and !g.karst.keep_open(p) and !g.karst.in_rock(p,.35) and g.ground_grade(p)<.72

func sprinkle(plants:Dictionary,kind:String,p:Vector3,size:float=1.0,angle:float=INF)->void:
	var yaw:=random.randf()*TAU if is_inf(angle) else angle
	g.add_jungle_plant(plants,kind,Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size),p))

func rescue_clear(p:Vector3,margin:float)->bool:
	if g.on_ridge_path(p,margin):return false
	var flat:=Vector3(p.x,0,p.z)
	var turn:Vector3=-g.axis*14-g.side*3
	var route:Array[Vector3]=[g.dock,turn,g.axis*18,g.field,g.radio]
	for j in range(1,route.size()):
		var a:=Vector3(route[j-1].x,0,route[j-1].z)
		var b:=Vector3(route[j].x,0,route[j].z)
		if flat.distance_squared_to(Geometry3D.get_closest_point_to_segment(flat,a,b))<margin*margin:return false
	return flat.distance_to(g.field+g.side*3)>17+margin*.5

func solid(kind:String,pose:Transform3D,woody:=false)->void:
	if !rescue_clear(pose.origin,5.0 if woody else 8.0):return
	if woody:pose.origin.y=g.rooted_height(kind,pose.basis,pose.origin)
	var model: MeshInstance3D=g.place_flora(kind,pose,360 if woody else 420)
	if !collision_shapes.has(kind):
		var mesh:ArrayMesh=g.flora[kind]
		var hull:=ArrayMesh.new()
		for s in mesh.get_surface_count():
			if woody and mesh.surface_get_material(s).resource_name not in ["Wood","Rock","Culm","Stipe"]: continue
			hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(s))
		# World update: rocks get a solid convex shape (a hollow trimesh let the player end up inside them);
		# woody things (logs, palms) keep their exact surface because you walk and climb on them.
		if hull.get_surface_count(): collision_shapes[kind]=hull.create_trimesh_shape() if woody else hull.create_convex_shape(true,false)
	if !collision_shapes.has(kind):return
	var body:=StaticBody3D.new()
	var hit:=CollisionShape3D.new()
	hit.shape=collision_shapes[kind]
	body.set_meta("asset",kind)
	body.add_child(hit)
	g.add_child(body)
	body.transform=pose
	if kind in ["Giant Fan Palm A","Giant Fan Palm B"]:
		body.set_meta("climbable",true)
		g.palm_perch(pose,pose.origin,body,kind)
	model.add_to_group("ecosystem_solids")

func understory(plants:Dictionary,c:Vector3,habitat:int,serial:int)->void:
	var plants_here:Array=HERBS[habitat]
	var dominant:String=plants_here[serial%plants_here.size()]
	var spread:=random.randf_range(1.9,4.4)
	for j in 9:
		var angle:=random.randf()*TAU
		var q:=bed(c+Vector3(cos(angle),0,sin(angle))*sqrt(random.randf())*spread)
		if !on_land(q):continue
		var kind:String=dominant if j%3 else plants_here[(serial+1+j)%plants_here.size()]
		sprinkle(plants,kind,q,random.randf_range(.62,1.12))
	if habitat==3 and serial%4==0:
		sprinkle(plants,"Needle Cushion - spreading" if serial%8==0 else "Needle Cushion",c,.92)
	var stone:=bed(c+g.side*spread*.6)
	if on_land(stone):
		sprinkle(plants,FLOOR_STONES[serial%4],stone-Vector3.UP*.016,random.randf_range(.85,1.32))
		for j in 3:
			var q:=bed(stone+g.axis*(j+1)*.27+g.side*random.randf_range(-.25,.25))
			if on_land(q):sprinkle(plants,"Root-Crevice Chips" if j==0 else "Thumbprint River Pebble",q,.74+j*.17)

func wooded_patch(plants:Dictionary,c:Vector3,h:int,i:int)->void:
	understory(plants,c,h,i)
	if !rescue_clear(c,5):return
	if !g.tree_clearance(c,5.3) or g.plain_weight(c)>.35:return
	var kind:String=TREES[(h+int(i/4))%4][i%4]
	if h==1 and i%9==3:kind="Crown Fern"
	var yaw:=random.randf()*TAU
	var scale_factor:=random.randf_range(.82,1.12)
	var pose:=Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_factor),c-Vector3.UP*.12)
	pose.origin.y=g.rooted_height(kind,pose.basis,c)
	solid(kind,pose,true)
	g.tree_sites.append(Vector3(c.x,2.0,c.z))
	if i%5==0:sprinkle(plants,"Lantern Shelves",pose*Vector3(.44,1.1,0),.85,yaw)
	if kind=="Vine Column Tree":sprinkle(plants,"Trunk Vine Wrap",pose*Vector3(0,2,0),1.35,yaw)
	if kind in ["Emergent Giant","Vine Column Tree"]:
		var branch:=pose*Vector3(0,29.3 if kind=="Emergent Giant" else 12.0,0)
		sprinkle(plants,"Hanging Moss Strands",branch,1.4,yaw)
	if i%6==0:
		var q:=bed(c+g.axis*random.randf_range(8,15))
		var wood:String=NURSEWOOD[int(i/6)%4]
		var radius:=10.5 if wood.begins_with("Fallen") else 4.1
		if on_land(q) and g.karst.site_ok(q,radius):
			solid(wood,Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*.79),q-Vector3.UP*.14),true)
			g.tree_sites.append(Vector3(q.x,radius,q.z))

func banks(plants:Dictionary,stations:Array)->void:
	var i:=0
	for station in stations:
		i+=1
		if i%3!=0:continue
		var mid:Vector3=station[0]
		if g.karst.keep_open(mid): continue
		var across:Vector3=station[1]*(1 if sin(i*.17)>.0 else -1)
		var tangent:=across.cross(Vector3.UP)
		var level:float=station[2]
		var edge:=mid+across*2
		for step in 30:
			if g.ground_surface_height(edge)>level+.015:break
			edge+=across*.68
		if absf(g.ground_surface_height(edge)-level)>.9:continue
		for j in 8:
			var offset:=random.randf_range(-1.5,1.2)
			var q:=bed(edge+across*offset+tangent*random.randf_range(-2.4,2.4))
			if g.karst.keep_open(q) or absf(q.y-level)>1:continue
			var kind:String=WET_STONES[(i+j)%4] if j<3 else ("Coiled Fiddlehead Clump" if j%2 else "Lime Fern Carpet")
			if j>=3 and q.y<level:continue
			sprinkle(plants,kind,q,random.randf_range(.68,1.13))
		var back:=bed(edge+across*random.randf_range(2.8,5.7))
		if on_land(back):
			understory(plants,back,2,i)
			if i%5==0:sprinkle(plants,"Exposed Streambank Root Fan",back,.78,atan2(across.z,-across.x))
			if i%4==0:wooded_patch(plants,bed(back+across*3),2,i)
		# A wooded bend alternates with a gravel window. Loose crowns overlap across the bank;
		# the outside row supplies the dark background behind the smaller waterline plants.
		if sin(i*.074+.8)>-.50:
			for flank in [-1,1]:
				var bankward:=across*float(flank)
				var shelf:=bed(mid+bankward*random.randf_range(12.5,18))
				if g.karst.keep_open(shelf) or g.plain_weight(shelf)>.55 or g.coast_depth(shelf)<5 or shelf.y<level+.12:continue
				if g.tree_clearance(shelf,4) and g.ground_grade(shelf)<.70 and !g.reserved_lowland(shelf):
					var host:String=["Karst Fig A","Split-Leaf Understory Tree","Tree Fern B","Vine Column Tree"][int(i/12)%4]
					if flank<0:host="Giant Fan Palm A" if i%12==0 else "Split-Leaf Understory Tree"
					solid(host,Transform3D(Basis(Vector3.UP,random.randf()*TAU).scaled(Vector3.ONE*random.randf_range(.92,1.17)),shelf-Vector3.UP*.09),true)
					g.tree_sites.append(Vector3(shelf.x,2.3,shelf.z))
				var outside:=bed(shelf+bankward*random.randf_range(6,12))
				if i%6==0 and on_land(outside) and g.tree_clearance(outside,6) and g.plain_weight(outside)<.45:
					var broad:String="Emergent Giant" if i%24==0 else "Karst Fig B"
					solid(broad,Transform3D(Basis(Vector3.UP,random.randf()*TAU),outside-Vector3.UP*.16),true)
					g.tree_sites.append(Vector3(outside.x,3.8,outside.z))
				for m in 5:
					var q:=bed(shelf+bankward*random.randf_range(-2,3)+tangent*random.randf_range(-3.2,3.2))
					if on_land(q):sprinkle(plants,["Broad Paddle Plant","Split-Leaf Monstera","Lime Fern Carpet"][m%3],q,random.randf_range(.75,1.10))
		if i%27==0:
			var island:=bed(mid+across*2)
			if island.y<level and level-island.y<1.2:sprinkle(plants,"Root Mound Island",island,.62)

func dress(plants:Dictionary)->void:
	var counts:=[0,0,0,0]
	for i in 36:
		var q:=bed(g.side*(18.0+random.randf_range(-10,11))+g.axis*random.randf_range(-5,20))
		if on_land(q) and q.distance_to(g.field)>17:understory(plants,q,0 if i%4 else 2,i)
	for attempt in 3000:
		var p:=bed(g.axis*random.randf_range(-145,1010)+g.side*random.randf_range(-505,505))
		if g.regional_cover(p)<.40 or !on_land(p) or g.plain_weight(p)>.45:continue
		var h:int=g.habitat_at(p)
		if counts[h]>=65:continue
		wooded_patch(plants,p,h,counts[h])
		counts[h]+=1
	for u in range(-185,1060,19):
		for v in range(-560,560,19):
			var c:=bed(g.axis*(u+random.randf_range(-5,5))+g.side*(v+random.randf_range(-5,5)))
			if !on_land(c):continue
			var h:int=g.habitat_at(c)
			var index:=absi(hash(Vector2i(u,v)))%30011
			understory(plants,c,h,index)
			var q:=bed(c+g.side*2)
			if on_land(q):sprinkle(plants,NIGHT[index%5],q,.72)
	# Trail shoulders have frequent stone/leaf pockets, interspersed with open soil.
	for i in range(2,g.forest_walk.size()-2,2):
		var mid:Vector3=g.forest_walk[i]
		var dir:Vector3=(g.forest_walk[i+1]-g.forest_walk[i-1]).normalized().cross(Vector3.UP)
		var p:=bed(mid+dir*(4.1 if i%6 else -4.6))
		if on_land(p):understory(plants,p,g.habitat_at(p),i)
	# Small luminous colonies around actual hosts, with long dark stretches between.
	var hosts:Array=[]
	for site in g.perches:
		if g.skeletons.has(site.kind) and g.skeletons[site.kind].branches.size()>2:
			hosts.append(site)
	hosts.sort_custom(func(a,b):return a.trunk.distance_squared_to(g.night_basin)<b.trunk.distance_squared_to(g.night_basin))
	for k in mini(5,hosts.size()):
		var host=hosts[k]
		var limb:Dictionary=g.skeletons[host.kind].branches[1]
		var fork:Vector3=host.pose*g.sk_point(limb.points[2])
		sprinkle(plants,"Hanging Glow Roots",fork,.64+.10*k)
		sprinkle(plants,"Ledge Bromeliad",fork,.82)
		for j in 6:
			var q:=bed(host.trunk+Vector3(cos(j*2.4),0,sin(j*2.4))*(2.2+.56*j))
			if on_land(q):sprinkle(plants,NIGHT[(k+j)%5],q,.65 if j%5>=3 else .93)
	for i in range(1,hosts.size(),23):
		var host=hosts[i]
		var limb:Dictionary=g.skeletons[host.kind].branches[1]
		var a:Vector3=host.pose*g.sk_point(limb.points[2])
		var other:Dictionary=g.skeletons[host.kind].branches[2]
		var b:Vector3=host.pose*g.sk_point(other.points[2])
		var span:=b-a
		if span.length()<3:continue
		var along:=Vector3(span.x,0,span.z).normalized()
		var basis:=Basis(span/13,Vector3.UP*.65,along.cross(Vector3.UP))
		g.add_jungle_plant(plants,"Liana Loop",Transform3D(basis,(a+b)*.5))

func reserve_nursewood()->void:
	var n:=0
	for attempt in 1600:
		var q:=bed(g.axis*random.randf_range(180,940)+g.side*random.randf_range(-470,470))
		if g.regional_cover(q)<.55 or g.ground_grade(q)>.19 or !g.karst.site_ok(q,12):continue
		var kind:String=NURSEWOOD[n%4]
		var yaw:=random.randf()*TAU
		solid(kind,Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*.79),q-Vector3.UP*.13),true)
		g.tree_sites.append(Vector3(q.x,10 if kind.begins_with("Fallen") else 4,q.z))
		n+=1
		if n==16:return







func record_glow(kind:String,p:Vector3)->void:
	var cell:=Vector2i(floori(p.x/12),floori(p.z/12))
	if !cells.has(cell):cells[cell]=[]
	cells[cell].append([p+Vector3.UP*.9,colors[kind]])

func light_nearby(p:Vector3,night:float)->void:
	while lamps.size()<8:  # v9: more, brighter, wider glow lights (Pandora-level nights)
		var lamp:=OmniLight3D.new()
		lamp.omni_range=6.5
		g.add_child(lamp)
		lamps.append(lamp)
	var cell:=Vector2i(floori(p.x/12),floori(p.z/12))
	var nearby:Array=[]
	if night>.01:
		for dx in range(-1,2):
			for dz in range(-1,2):
				nearby.append_array(cells.get(cell+Vector2i(dx,dz),[]))
	nearby.sort_custom(func(a,b):return p.distance_squared_to(a[0])<p.distance_squared_to(b[0]))
	for i in lamps.size():
		var lamp:=lamps[i]
		lamp.visible=i<nearby.size()
		if lamp.visible:
			lamp.position=nearby[i][0]
			lamp.light_color=nearby[i][1]
			lamp.light_volumetric_fog_energy=0.25  # v9: no glowing cloud in the fog round each plant
			lamp.light_energy=1.3*night*(1.0-smoothstep(12,20,p.distance_to(lamp.position)))
