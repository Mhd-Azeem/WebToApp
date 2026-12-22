extends Node3D
const G=preload("res://scripts/geometry.gd")
const Human=preload("res://scripts/human_visual.gd")
const Rig=preload("res://scripts/rigged_character.gd")
const Impact=preload("res://scripts/collision_math.gd")
var traffic: Node3D
var effects: Node3D
var previous_vehicles: Dictionary={}
var fallen: Dictionary={}
const MAX_FALLEN:=6
var npc_rigs: Array[Node3D]=[]
var car: VehicleBody3D
var player: CharacterBody3D
var avatar: Node3D
var walkers: Array[Node3D]=[]
var phases: Array[float]=[]
var female:=false
var on_foot:=false
var low:=true
var input_blocked:=false
var touch: Dictionary={}
var jump_requested:=false
var move_stick:=Vector2.ZERO
var move_yaw:=0.0
const WALK_SPEED:=2.0
const RUN_SPEED:=4.8
const GROUND_ACCEL:=22.0
const GROUND_STOP:=30.0
const AIR_ACCEL:=5.0

func _ready() -> void:
	player=CharacterBody3D.new()
	player.collision_layer=0
	player.collision_mask=3
	player.floor_snap_length=0.28
	player.floor_stop_on_slope=true
	player.floor_constant_speed=true
	var collider:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=0.25
	capsule.height=1.74
	collider.shape=capsule
	collider.position.y=0.87
	player.add_child(collider)
	add_child(player)
	player.hide()
	_make_avatar()
	for i in range(64):
		var w:=Node3D.new()
		w.set_script(Human)
		add_child(w)
		w.setup(i%2==1,Color.from_hsv(float(i%11)/11.0,0.48,0.65),Color(0.64,0.43,0.29).lerp(Color(0.91,0.72,0.56),float(i%5)/4.0))
		walkers.append(w)
		phases.append(fposmod(i*0.37,2.0))
	for sex in [false,true]:
		var rig:=Node3D.new()
		rig.set_script(Rig)
		add_child(rig)
		rig.setup(sex)
		rig.set_active(false)
		npc_rigs.append(rig)

func _make_avatar() -> void:
	if is_instance_valid(avatar): avatar.free()
	avatar=Node3D.new()
	avatar.set_script(Human)
	player.add_child(avatar)
	avatar.setup(female,Color(0.15,0.38,0.55) if female else Color(0.37,0.25,0.16),Color(0.71,0.51,0.36),true)
	var collider := player.get_child(0) as CollisionShape3D
	var capsule := collider.shape as CapsuleShape3D
	capsule.height=1.73 if female else 1.84
	collider.position.y=capsule.height*0.5
	if is_instance_valid(avatar.rig): avatar.rig.set_active(on_foot)

func switch_character() -> void:
	female=not female
	_make_avatar()

func toggle_walk() -> String:
	if not on_foot:
		if car.linear_velocity.length()>1.5: return "Stop the car first."
		var exit_pos:=car.to_global(Vector3(2.4,0.2,0))
		var q:=PhysicsRayQueryParameters3D.create(exit_pos+Vector3(0,2,0),exit_pos-Vector3(0,2,0))
		q.exclude=[car.get_rid()]
		var hit:=get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty(): exit_pos.y=hit.position.y+0.08
		player.global_position=exit_pos
		player.velocity=Vector3.ZERO
		player.rotation.y=car.rotation.y
		player.show()
		on_foot=true
		if is_instance_valid(avatar.rig): avatar.rig.set_active(true)
		car.handbrake=1
		car.release_controls()
		car.controls_enabled=false
		return "On foot"
	if player.global_position.distance_to(car.global_position)>5: return "Return to the car first."
	on_foot=false
	player.hide()
	if is_instance_valid(avatar.rig): avatar.rig.set_active(false)
	touch.clear()
	move_stick=Vector2.ZERO
	car.controls_enabled=true
	car.handbrake=0
	return "Driving"

func _physics_process(delta: float) -> void:
	_recover_fallen(delta)
	var focus:=player.global_position if on_foot else car.global_position
	var center:=floori((focus.z+40)/80)*80
	var count:=28 if low else 64
	for i in range(walkers.size()):
		var w:=walkers[i]
		if fallen.has(i): continue
		if i>=count:
			w.hide()
			continue
		var street: float=[-96.0,0.0,96.0][int(i/2)%3]
		var side: float=-1.0 if i%2==0 else 1.0
		var z_center:=float(center+(int(i/6)%9-4)*80+40)
		var speed:=0.85+float(i%5)*0.16
		phases[i]=fposmod(phases[i]+delta*speed/48,2)
		w.position=Vector3(street+side*9.15,0.18,z_center+lerpf(-24,24,1-absf(phases[i]-1)))
		w.rotation.y=0 if phases[i]<1 else PI
		w.visible=w.position.distance_to(focus)<(110 if low else 195) and absf(w.position.z)<935
		if w.visible: w.animate(delta,speed)
	_check_vehicle_hits(delta)
	_update_detailed_npcs(focus,delta)
	if not on_foot: return
	var x:=float(Input.is_key_pressed(KEY_D) or touch.get("right",false))-float(Input.is_key_pressed(KEY_A) or touch.get("left",false))
	var z:=float(Input.is_key_pressed(KEY_S) or touch.get("down",false))-float(Input.is_key_pressed(KEY_W) or touch.get("up",false))
	var movement:=Vector2(x,z)+move_stick
	movement=movement.limit_length(1.0)
	var direction:=Basis(Vector3.UP,move_yaw)*Vector3(movement.x,0,movement.y) if not input_blocked else Vector3.ZERO
	var speed:=RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) or touch.get("run",false) else WALK_SPEED
	var horizontal:=Vector2(player.velocity.x,player.velocity.z)
	var target_velocity:=Vector2(direction.x,direction.z)*speed
	var rate:=AIR_ACCEL if not player.is_on_floor() else (GROUND_STOP if target_velocity.length_squared()<0.001 or horizontal.dot(target_velocity)<0.0 else GROUND_ACCEL)
	# Limit acceleration as a vector so diagonal movement is not faster.
	horizontal=horizontal.move_toward(target_velocity,rate*delta)
	player.velocity.x=horizontal.x
	player.velocity.z=horizontal.y
	if player.is_on_floor():
		player.velocity.y=-0.1
		if jump_requested and not input_blocked: player.velocity.y=4.8
	else: player.velocity.y-=9.8*delta
	jump_requested=false
	player.move_and_slide()
	if direction.length_squared()>0.01:
		player.rotation.y=rotate_toward(player.rotation.y,atan2(direction.x,direction.z),delta*18.0)
	var actual:=player.get_real_velocity()
	avatar.animate(delta,Vector2(actual.x,actual.z).length(),not player.is_on_floor())
	if player.position.y < -5: player.global_position=car.global_position+Vector3(2.4,0.5,0)

func _update_detailed_npcs(focus: Vector3,delta: float) -> void:
	# Only two preloaded rig instances; low mode permits one close NPC when driving,
	# and none while the high-poly playable character is visible.
	var budget:=0 if low and on_foot else (1 if low else 2)
	for sex in range(npc_rigs.size()):
		var rig:=npc_rigs[sex]
		var nearest:=-1
		var distance:=25.0
		if budget>0 and rig.loaded:
			for i in range(sex,walkers.size(),2):
				var w:=walkers[i]
				if not w.visible or fallen.has(i): continue
				var d:=w.global_position.distance_to(focus)
				if d<distance:
					distance=d
					nearest=i
		rig.set_active(nearest>=0)
		if nearest>=0:
			var w:=walkers[nearest]
			rig.global_transform=w.global_transform
			rig.animate(delta,0.85+float(nearest%5)*0.16)
			w.hide()
			budget-=1

func _check_vehicle_hits(delta: float) -> void:
	var vehicles: Array[Node3D]=[car]
	if is_instance_valid(traffic) and traffic.enabled:
		for v in traffic.vehicles: vehicles.append(v)
	var next: Dictionary={}
	for vehicle in vehicles:
		var id:=vehicle.get_instance_id()
		var now:=vehicle.global_position
		var old: Vector3=previous_vehicles.get(id,now)
		next[id]=now
		if not previous_vehicles.has(id): continue
		var movement:=now-old
		if movement.length()>15.0: continue
		var velocity:=movement/maxf(delta,0.001)
		var speed:=Vector2(velocity.x,velocity.z).length()
		if speed<2.0: continue
		var half_length:=2.15
		var half_width:=1.0
		if vehicle!=car and vehicle.get_child_count()>1:
			var model:=vehicle.get_child(1)
			if model.get_meta("vehicle_type","")=="bus": half_length=3.2
		for i in range(walkers.size()):
			if fallen.size()>=MAX_FALLEN: break
			var w:=walkers[i]
			if fallen.has(i) or not w.visible or w.global_position.distance_to(now)>18.0: continue
			if Impact.swept_hit(w.global_position,old,now,vehicle.global_basis.z,half_width,half_length):
				_knockdown(i,vehicle,velocity,speed)
	previous_vehicles=next

func _knockdown(index: int,vehicle: Node3D,velocity: Vector3,speed: float) -> void:
	var w:=walkers[index]
	var body:=RigidBody3D.new()
	body.mass=75.0
	body.collision_layer=0
	body.collision_mask=1
	body.continuous_cd=true
	body.linear_damp=0.5
	body.angular_damp=1.2
	var mat:=PhysicsMaterial.new()
	mat.bounce=0.06
	mat.friction=0.85
	body.physics_material_override=mat
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=0.27
	capsule.height=1.65
	shape.shape=capsule
	body.add_child(shape)
	add_child(body)
	body.global_position=w.global_position+Vector3(0,0.83,0)
	body.rotation.y=w.rotation.y
	if vehicle is PhysicsBody3D: body.add_collision_exception_with(vehicle)
	body.add_collision_exception_with(car)
	w.reparent(body,false)
	w.position=Vector3(0,-0.83,0)
	w.rotation=Vector3.ZERO
	w.animate(0.08,0.0,true)
	body.linear_velocity=Impact.launch_velocity(velocity)
	var spin:=Vector3(velocity.z,0.25,-velocity.x).normalized()
	body.angular_velocity=spin*clampf(speed*0.22,1.2,6.0)
	fallen[index]={"body":body,"age":0.0}
	if is_instance_valid(effects): effects.pedestrian_hit(body.global_position,velocity.normalized(),speed)
	if vehicle==car:
		# Small momentum loss from a much lighter body, bounded independently of FPS.
		car.apply_central_impulse(-velocity.normalized()*minf(75.0*speed*0.3,700.0))
		car.impact_shake=maxf(car.impact_shake,minf(speed*0.012,0.24))

func _recover_fallen(delta: float) -> void:
	for index in fallen.keys():
		var entry: Dictionary=fallen[index]
		var body: RigidBody3D=entry["body"]
		entry["age"]+=delta
		if entry["age"]<7.0 and body.global_position.y>-5.0: continue
		var w:=walkers[index]
		w.reparent(self,false)
		w.rotation=Vector3.ZERO
		w.hide()
		body.queue_free()
		fallen.erase(index)
