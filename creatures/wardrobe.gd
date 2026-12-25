extends RefCounted
# Who the Hollows were. Five sets of clothes, cut to the Hollow's own body and moved by the same bones
# (creatures/hollow/Clothes.glb), so that no two look alike, and so that each tells you what happened here: the mine of
# 1951, the plane of 1962, the research station of 1984, the climbers and the fishermen (the pages are in
# story/expedition.gd). It is only for the eye: every Hollow hears, runs and kills the same.

const PEOPLE := ["miner", "passenger", "researcher", "climber", "fisherman"]
const SKINS := [Color("ffffff"), Color("d8cdb0"), Color("b4c4b4"), Color("c4aea6"), Color("a3adb8")]  # tints: grey, bog brown, drowned, bled, frozen
const FAR := 350.0  # how much farther off a place may be, in metres, before two of its people turn up in a row

var g
var closet: Node
var paint := ORMMaterial3D.new()
var worn := {}       # who -> how many wear their clothes

func setup(game) -> void:
	g = game
	closet = preload("res://creatures/hollow/Clothes.glb").instantiate()
	g.add_child(closet)
	closet.hide()
	closet.process_mode = Node.PROCESS_MODE_DISABLED
	paint.albedo_texture = preload("res://creatures/hollow/clothes_color.jpg")
	paint.orm_texture = preload("res://creatures/hollow/clothes_orm.jpg")
	paint.normal_enabled = true
	paint.normal_texture = preload("res://creatures/hollow/clothes_normal.jpg")

# Dresses a Hollow as someone this part of the island took.
func dress_from(body: Node3D, at: Vector3) -> void:
	var s = g.story
	if s == null:
		dress(body, PEOPLE[worn.size()%PEOPLE.size()])
		return
	var places := {"miner": [s.mine_start], "passenger": [Vector3.ZERO, s.sites.plane], "researcher": [s.lab, s.station],
		"climber": [s.camp], "fisherman": [s.hut, s.lighthouse, s.sites.shipwreck]}
	var best := ""
	var least := INF
	for who in PEOPLE:
		var far: float = places[who].map(func(p: Vector3) -> float: return p.distance_to(at)).min()+FAR*worn.get(who, 0)
		if far < least:
			least = far
			best = who
	dress(body, best)

func dress(body: Node3D, who: String) -> void:
	var nth: int = worn.get(who, 0)
	worn[who] = nth+1
	var skeleton: Skeleton3D = body.get_node("Skeleton")
	var clothes: MeshInstance3D = closet.find_child(who, true, false).duplicate()
	skeleton.add_child(clothes)
	clothes.skeleton = NodePath("..")
	clothes.material_override = paint
	clothes.extra_cull_margin = 1.5  # like the body's: the limbs reach far outside the resting pose
	clothes.layers |= g.props.LAMP_BLOCKER
	(skeleton.get_node("Body") as MeshInstance3D).set_instance_shader_parameter("tint", SKINS[(PEOPLE.find(who)+nth)%SKINS.size()])
	skeleton.scale = Vector3.ONE*[1.0, 1.04, 0.95, 1.02, 0.97][(nth*2+PEOPLE.find(who))%5]
