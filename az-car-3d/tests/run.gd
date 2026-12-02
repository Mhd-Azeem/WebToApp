extends SceneTree
const T = preload("res://scripts/transmission.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)
func _initialize() -> void:
	var mechanical := preload("res://tests/drivetrain_checks.gd").new()
	failures+=mechanical.run()
	call_deferred("world_test")
func world_test() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	scene.desktop_mode=false
	for pedal in scene.pedals.values(): pedal.visible=true
	for button in scene.touch_buttons: button.visible=true
	await physics_frame
	await physics_frame
	check(scene.traffic.enabled,"Traffic enabled on a fresh install")
	for i in range(2):
		var body: CharacterBody3D = scene.traffic.vehicles[i]
		var kind := "sedan" if i == 0 else "truck"
		var model := body.get_child(1)
		check(model.get_meta("vehicle_type")==kind and model.is_visible_in_tree(),"Visible starting " + kind)
		check(scene.camera.is_position_in_frustum(body.position+Vector3.UP),"Starting camera includes " + kind)
	# Isolate the following drivetrain scenarios from ambient vehicles.
	scene.settings.traffic_toggle.button_pressed=false
	check(scene.car.wheels.size()==4,"Four physics wheels")
	check(scene.car.global_position.x<0,"Car facing -Z starts on driver-left lane (-X)")
	check(scene.car.transmission.mode==T.Mode.AUTOMATIC and scene.car.transmission.selector=="P", "Fresh start is automatic")
	check(not scene.pedals.has("clutch"),"Clutch pedal is absent")
	for button in scene.touch_buttons:
		var id: String=button.get_meta("id")
		check(id not in ["mode","autoP","autoR","autoN","autoD"],"No transmission selector controls")

	# Native multitouch: gas, steering, and brake each keep their own touch.
	for finger in [1,2,3]:
		var touch := InputEventScreenTouch.new()
		touch.index=finger
		touch.position=[Vector2(70,600),Vector2(1170,610),Vector2(1040,610)][finger-1]
		touch.pressed=true
		root.push_input(touch,true)
	await process_frame
	check(scene.car.gas==0.25 and scene.car.turn==1 and scene.car.pedal_brake==1,"Simultaneous touch steering, gas, and brake")
	var drag := InputEventScreenDrag.new()
	drag.index=2
	drag.position=Vector2(1170,578)
	root.push_input(drag,true)
	check(absf(scene.car.gas-0.5)<0.01 and scene.car.pedal_brake==1,"Gas drag reaches 50 percent independently")
	drag.index=3
	drag.position=Vector2(1040,682)
	root.push_input(drag,true)
	check(absf(scene.car.pedal_brake-0.25)<0.01 and scene.car.gas==0.5,"Brake drag eases off independently")
	for finger in [1,2,3]:
		var release := InputEventScreenTouch.new()
		release.index=finger
		release.pressed=false
		root.push_input(release,true)
	check(scene.car.turn==0 and scene.car.gas==0 and scene.car.pedal_brake==0,"Touch release clears driving inputs")
	scene.car.release_controls()
	scene.car.reset()
	scene.held.clear()
	# Let suspension settle, then accelerate in automatic D.
	for i in range(180): await physics_frame
	scene.car.transmission.mode=T.Mode.AUTOMATIC
	scene.car.gas=1
	var start: Vector3=scene.car.position
	for i in range(240): await physics_frame
	check(scene.car.position.distance_to(start)>5,"Car must travel under engine power")
	check(scene.car.position.z<start.z,"Southbound D must travel toward negative Z")
	check(scene.car.position.y>-1,"Road collision supports car")
	print("Powered vehicle displacement: ",scene.car.position.distance_to(start),"m")
	# A real vehicle-to-vehicle collision transfers damage using the physics contact.
	scene.car.release_controls()
	scene.car.reset()
	for i in range(70): await physics_frame
	var parked: CharacterBody3D=scene.traffic.vehicles[0]
	parked.position=Vector3(-3.5,0,107)
	parked.rotation.y=PI
	parked.show()
	parked.collision_layer=2
	scene.car.linear_velocity=Vector3(0,0,-18)
	for i in range(54):
		await physics_frame
		if float(parked.get_meta("damage",0.0))>0.0: break
	check(scene.car.damage>0.04 and float(parked.get_meta("damage",0.0))>0.04,"A real crash damages both cars")
	check(not scene.car.crash_body.hits.is_empty() and not scene.traffic.wrecks[0].hits.is_empty(),"Player and traffic shells receive localized dents")
	check(scene.traffic.recoils[0].length()>1.0,"Traffic car receives a recoil response")
	check(scene.car.linear_velocity.length()<15.0,"The player car loses momentum at impact")
	parked.hide()
	parked.collision_layer=0
	scene.car.damage=0.0
	scene.car.restore_body()
	# Solid obstacle directly ahead; car must not pass through it.
	scene.car.reset()
	for i in range(120): await physics_frame
	var g = load("res://scripts/geometry.gd")
	var obstacle = g.box(scene,Vector3(-3.5,1,110),Vector3(8,2,1),g.material("concrete"),true)
	scene.car.transmission.mode=T.Mode.AUTOMATIC
	scene.car.gas=1
	for i in range(240): await physics_frame
	check(scene.car.position.z>109,"Physical barrier blocks vehicle")
	obstacle.queue_free()
	await physics_frame
	print("Scene / vehicle checks: ","PASS" if failures==0 else "FAIL")
	# Surfaces and clear passage at every former boundary, seam and outer loop.
	var space: PhysicsDirectSpaceState3D = scene.get_world_3d().direct_space_state
	for x in [-96.0,0.0,96.0,160.0]:
		for z in [-960.0,-640.0,-320.0,-188.0,-180.0,-160.0,160.0,180.0,188.0,320.0,640.0,960.0]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x,3,z),Vector3(x,-1,z))
			ray.exclude=[scene.car.get_rid()]
			var hit: Dictionary = space.intersect_ray(ray)
			check(not hit.is_empty() and hit.position.y<0.3,"Continuous road surface at %s / %s" % [x,z])
		for side in [-1.0,1.0]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x,0.7,side*170),Vector3(x,0.7,side*220))
			ray.exclude=[scene.car.get_rid()]
			check(space.intersect_ray(ray).is_empty(),"City exit has no blocking wall")
	for z in [-960.0,-640.0,-320.0,320.0,640.0,960.0]:
		for x in [-96.0,-48.0,0.0,48.0,96.0]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x,3,z),Vector3(x,-1,z))
			check(not space.intersect_ray(ray).is_empty(),"Cross-road loop collision")
	scene.camera_mode=0 # Camera cycle test starts from chase, independent of cockpit-first startup.
	scene._press("camera",true)
	check(scene.camera_mode==1,"Cockpit retained in camera cycle")
	scene._press("camera",true)
	await process_frame
	await process_frame
	check(scene.camera_mode==2 and scene.gauges.visible and scene.car.visual.visible,"Hood camera has gauges and visible hood")
	scene._press("horn",true)
	check(scene.car.horn==1,"Touch horn pressed")
	scene._press("horn",false)
	check(scene.car.horn==0,"Touch horn released")
	print("Road connectivity / hood / horn checks: ","PASS" if failures==0 else "FAIL")
	scene.car.reset()
	scene.car.position=Vector3(-3.5,1,-165)
	for i in range(120): await physics_frame
	scene.car.transmission.mode=T.Mode.AUTOMATIC
	scene.car.gas=1
	for i in range(600): await physics_frame
	check(scene.car.position.z < -250 and scene.car.position.y > -1,"Powered car crosses city boundary onto extended road")
	print("Extended-road powered drive: ",scene.car.position)
	scene.car.release_controls()
	scene.traffic.set_density(8)
	scene.settings.traffic_toggle.button_pressed=true
	await physics_frame
	await physics_frame
	var active_traffic: Array = scene.traffic.vehicles.filter(func(body: Node3D): return body.visible)
	check(scene.traffic.enabled and active_traffic.size()==8,"Settings enables bounded traffic")
	var colors := {}
	for body in active_traffic:
		var models: Array = body.get_children().filter(func(child: Node): return child.has_meta("coupe"))
		check(models.size()==1,"Traffic uses shared player coupe artwork")
		if models.size()==1:
			colors[str(models[0].get_meta("paint"))]=true
			check(models[0].find_children("*","MeshInstance3D",true,false).size()<20,"Detailed traffic model merged for bounded draw calls")
			var painted := 0
			for mesh_node in models[0].find_children("*","MeshInstance3D",true,false):
				if mesh_node.has_meta("body_paint"):
					painted+=1
					var mat: StandardMaterial3D=mesh_node.material_override if mesh_node.material_override!=null else mesh_node.mesh.surface_get_material(0)
					check(mat.albedo_color.is_equal_approx(models[0].get_meta("paint")),"Shared traffic geometry retains individual paint color")
			check(painted==1,"One merged paint surface per traffic coupe")
	check(colors.size()==8,"Eight different traffic paint colors")
	var before: Vector3=scene.traffic.vehicles[0].position
	for i in range(60): await physics_frame
	check(scene.traffic.vehicles[0].position.distance_to(before)>0.1,"Traffic moves along connected roads")
	scene.settings.traffic_toggle.button_pressed=false
	await physics_frame
	before=scene.traffic.vehicles[0].position
	for i in range(10): await physics_frame
	check(scene.traffic.vehicles[0].position==before and scene.traffic.vehicles[0].collision_layer==0,"Traffic off stops work and removes collision")
	scene.car.reset()
	scene.car.release_controls()
	for i in range(90): await physics_frame
	var reverse_touch := InputEventScreenTouch.new()
	reverse_touch.index=4
	reverse_touch.position=Vector2(1157,501)
	reverse_touch.pressed=true
	root.push_input(reverse_touch,true)
	for i in range(100): await physics_frame
	check(scene.rear_view.active and scene.car.signed_speed< -0.5,"Holding Reverse backs the car up and enables the rear camera")
	reverse_touch.pressed=false
	root.push_input(reverse_touch,true)
	check(not scene.car.reverse_pressed,"Reverse releases on touch up")
	scene.car.gas=1.0
	await physics_frame
	await physics_frame
	check(scene.car.transmission.selector=="R" and scene.car.effective_brake>0.5,"Accelerating while rolling backward brakes before changing direction")
	for i in range(125): await physics_frame
	check(scene.car.transmission.selector=="D" and scene.car.signed_speed>0.5,"Car automatically resumes forward drive")
	check(not scene.rear_view.active and scene.rear_view.viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Rear rendering disabled outside reverse")
	scene.car.release_controls()
	scene._press("settings",true)
	check(scene.settings.visible and not scene.car.controls_enabled,"Settings stops driving inputs")
	scene.settings.hide()
	check(scene.car.controls_enabled,"Closing settings restores control")
	print("Traffic / settings / reverse camera: ","PASS" if failures==0 else "FAIL")
	scene.car.reset()
	scene.car.position=Vector3(-3.5,1,850)
	scene.car.transmission.mode=T.Mode.AUTOMATIC
	var ratio := T.FIXED_FORWARD_RATIO
	var shift_count: int=scene.car.transmission.shift_serial
	for i in range(120): await physics_frame
	scene.car.gas=1
	var max_kph := 0.0
	for i in range(6000):
		await physics_frame
		max_kph=maxf(max_kph,absf(scene.car.signed_speed)*3.6)
		if scene.car.position.z< -800: scene.car.position.z=850
		if max_kph>140 and i>120: break
	check(max_kph>140,"Single-ratio drive reaches highway speed")
	check(is_equal_approx(scene.car.transmission.ratio(),ratio) and scene.car.transmission.shift_serial==shift_count,
		"High-speed acceleration retains one ratio without shift events")
	check(scene.car.position.y>-1,"High-speed road collision supports car")
	print("High-speed drive peak: ",max_kph," km/h, fixed ratio ",ratio,", position ",scene.car.position)
	var landscape = scene.find_child("Landscape",true,false)
	check(landscape!=null and landscape.tree_count>20 and landscape.terrain_count<100,"Terrain streaming bounds the active chunk count")
	var hill: Vector3=Vector3(305.2,0,507.3)
	landscape.stream_at(hill, true)
	await physics_frame
	hill.y=landscape.height_at(hill.x,hill.z)
	var terrain_hit: Dictionary = scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(hill+Vector3(0,15,0),hill-Vector3(0,5,0)))
	check(not terrain_hit.is_empty(),"Off-road terrain has collision")
	# Measure steering response under real physics, with parking holding position.
	scene.car.reset()
	scene.car.transmission.mode=T.Mode.AUTOMATIC
	scene.car.transmission.selector="P"
	scene.car.gas=0
	scene.car.turn=1
	for i in range(6): await physics_frame
	check(scene.car.steering>0.25,"Steering responds within 100 ms")
	scene.car.turn=0
	for i in range(12): await physics_frame
	check(absf(scene.car.steering)<0.05,"Steering returns promptly to center")
	print("Shared coupe / landscape / steering checks: ","PASS" if failures==0 else "FAIL")
	var physical := preload("res://tests/vehicle_scenarios.gd").new()
	failures+=await physical.run(scene)
	scene.queue_free()
	await process_frame
	quit(1 if failures else 0)

