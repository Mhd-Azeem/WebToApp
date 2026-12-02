extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	if not condition:
		failures+=1
		push_error(message)

func run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	for i in range(45): await physics_frame
	var mobility = scene.on_foot
	check(mobility.driving() and scene.car.controls_enabled,"Driving starts with existing controls")
	scene.car.linear_velocity=Vector3(8,0,0)
	mobility.toggle(false)
	check(not mobility.walking and not mobility.busy,"Moving vehicle rejects exit")
	scene.car.linear_velocity=Vector3.ZERO
	await mobility.toggle(false)
	check(mobility.walking and mobility.person.live and not scene.car.controls_enabled,"Safe exit activates the walking body")
	check(scene.landscape.player==mobility.person and scene.rear_view.suspended,"Terrain follows the pedestrian and reverse camera suspends")
	scene.desktop_mode=false
	await process_frame
	for button: TouchScreenButton in mobility.buttons:
		check(button.shape is CircleShape2D and button.shape_centered,"Action uses a centered circular touch target")
	var body_meshes: Array[Node]=mobility.person.model.find_children("*","MeshInstance3D",true,false)
	var tailored: Array[Node]=body_meshes.filter(func(mesh: MeshInstance3D):
		return mesh.get_surface_override_material(0) is ShaderMaterial)
	check(tailored.size()==1 and tailored[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]!=null,
		"Player body carries rest-space wardrobe geometry through the skin")
	var person = mobility.person
	check(person.model.animations.has_animation("Sprint") and person.model.animations.has_animation("Sitting_Exit"),"Textured rig imports locomotion and seat clips")
	person.model.dress(1,Color.WHITE,3)
	check(is_instance_valid(person.model.hair_attachment) and person.model.hair_attachment.find_children("*","MeshInstance3D",true,false).size()==1, "Selected hairstyle attaches one textured mesh to the head bone")
	check(person.model.animations.has_animation("Walk"),"Alternate adult rig imports walking animation")
	var eyes: MeshInstance3D=person.model.eyes
	check(eyes!=null and eyes.mesh.get_blend_shape_count()==2,"Playable rig includes skinned blink and gaze shapes")
	person.model.blink_in=0.0
	person.model._process(0.06)
	check(eyes.get_blend_shape_value(0)>0.9,"Blink closes at its peak")
	person.model._process(0.12)
	check(eyes.get_blend_shape_value(0)==0.0,"Blink returns to the open pose")
	var origin: Vector3=person.global_position
	var start := InputEventKey.new()
	start.physical_keycode=KEY_W
	start.pressed=true
	Input.parse_input_event(start)
	for i in range(35): await physics_frame
	check(person.model.animations.current_animation in ["Walk","Jog_Fwd"],"Ground speed selects a locomotion clip")
	var stop := InputEventKey.new()
	stop.physical_keycode=KEY_W
	stop.pressed=false
	Input.parse_input_event(stop)
	check(person.global_position.distance_to(origin)>0.5,"Keyboard walking moves the rigid collision capsule")
	for i in range(18): await physics_frame
	var height: float=person.position.y
	person.jump=true
	for i in range(12): await physics_frame
	check(person.position.y>height+0.20,"Jump rises above the ground")
	person.position+=Vector3.UP*4.0
	person.velocity=Vector3.DOWN*12.0
	for frame in range(40):
		await physics_frame
		if person.stagger_left>0.0: break
	check(person.stagger_left>0.0 and person.is_on_floor(),"A hard landing activates the grounded recovery window")

	person.position=scene.car.to_global(Vector3(-1.65,0.1,0.22))
	await mobility.toggle(true)
	check(not mobility.walking and not mobility.driving() and not scene.car.controls_enabled,"Passenger seat suppresses driver input")
	await mobility.toggle(false)
	check(mobility.walking and person.position.distance_to(scene.car.position)>1.2,"Passenger exits through the selected side")
	var probe: Vector3=person.global_position+Vector3(0,0,2.4)
	var wall = scene.G.box(scene,person.global_position+Vector3(0,0.85,1.2),
		Vector3(2,2,0.24),scene.G.material("concrete"),true)
	await physics_frame
	check(not mobility._clear_approach(probe),"An obstruction blocks the approach to a car door")
	wall.queue_free()
	await physics_frame
	person.position=scene.car.to_global(Vector3(1.65,0.1,0.22))
	await mobility.toggle(false)
	check(mobility.driving() and scene.car.controls_enabled and not person.live,"Driver entry restores driving controls")
	scene.queue_free()
	await process_frame
	print("On-foot and vehicle transitions: ", "PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
