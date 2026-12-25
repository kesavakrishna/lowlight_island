extends "res://island.gd"

var review_clock := 82.0

func _ready() -> void:
	population.enabled=false
	story_enabled = false  # a daytime viewer: no expedition story
	world_seed = 1057
	super()
	creature.hide()
	move_to_view(1)
	show_message("FOREST WALK\nClick to explore. N switches daylight and night.",0.0)

func move_to_view(view: int) -> void:
	var p: Vector3
	var target_view: Vector3
	if view==2:
		var distance_down:=outlet_length*.28
		p=outlet_point(distance_down)+outlet_side*12
		target_view=outlet_point(maxf(0,distance_down-20))
	elif view==3:
		p=night_basin-side*7.5+axis*2.0
		target_view=night_basin
	else:
		var index:=0
		for i in range(3,forest_walk.size()-4):
			var q:=forest_walk[i]
			if regional_cover(q)>.88 and q.dot(axis)>200 and freshwater_distance(q)>17 and ground_grade(q)<.2:
				index=i
				break
		p=forest_walk[index]
		target_view=forest_walk[index+3]
	p.y=ground_surface_height(p)+.12
	player.position=p
	player.velocity=Vector3.ZERO
	player.look_at(Vector3(target_view.x,p.y,target_view.z))
	camera.rotation.x=0
	perch=null
	climb_path.clear()
	time=review_clock
	update_light()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and started:
		match event.keycode:
			KEY_N:
				review_clock=192.0 if review_clock<DAY else 82.0
				time=review_clock
				update_light()
				return
			KEY_1,KEY_2,KEY_3:
				move_to_view(event.keycode-KEY_1+1)
				return
	var opening:=not started
	super(event)
	if opening and started: show_message("WASD to walk. E to climb a substantial tree.",4.0)

func step_world(delta: float) -> void:
	time=review_clock
	super(delta)

func update_creature(_delta: float, _sprinting: bool) -> void:
	creature.hide()

func update_hud(delta: float) -> void:
	super(delta)
	hud.line="Forest walk    1  Interior    2  River    3  Night grove    N  Day / night"


