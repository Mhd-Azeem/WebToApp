extends CharacterBody3D

const HumanModel = preload("res://scripts/people/human_model.gd")
const Audio = preload("res://scripts/engine_audio.gd")
const HEIGHT := 1.76
const CROUCH_HEIGHT := 1.09
const RADIUS := 0.29
const JUMP_BUFFER := 0.13
const COYOTE_TIME := 0.10
const HARD_LANDING_SPEED := 8.5
var model: Node3D
var capsule: CapsuleShape3D
var collider: CollisionShape3D
var walk_input := Vector2.ZERO
var camera_yaw := 0.0
var sprint := false
var crouch := false
var jump := false
var locked := false
var live := false
var swimming := false
var landed_time := 0.0
var jump_buffer_left := 0.0
var coyote_left := 0.0
var stagger_left := 0.0
var standing_shape := CapsuleShape3D.new()
var footstep: AudioStreamPlayer3D
var step_elapsed := 0.0
var step_serial := 0

func _ready() -> void:
	collision_layer=8
	collision_mask=11
	floor_snap_length=0.38
	floor_max_angle=deg_to_rad(47)
	capsule=CapsuleShape3D.new()
	capsule.radius=RADIUS
	capsule.height=HEIGHT
	standing_shape.radius=RADIUS
	standing_shape.height=HEIGHT-0.06
	collider=CollisionShape3D.new()
	collider.shape=capsule
	collider.position.y=HEIGHT/2
	add_child(collider)
	model=HumanModel.new()
	add_child(model)
	footstep=AudioStreamPlayer3D.new()
	footstep.volume_db=-23.0
	footstep.unit_size=2.0
	footstep.max_distance=15.0
	add_child(footstep)
	set_live(false)

func set_live(value: bool) -> void:
	live=value
	collision_layer=8 if value else 0
	collider.set_deferred("disabled",not value)
	set_physics_process(value)
	velocity=Vector3.ZERO
	jump=false
	jump_buffer_left=0.0
	coyote_left=0.0
	landed_time=0.0
	stagger_left=0.0

func _physics_process(delta: float) -> void:
	if locked or model.animations==null: return
	var floor_before := is_on_floor()
	var dry_ground := global_position.x > -139.0
	swimming=not dry_ground and absf(global_position.z)<1150 and global_position.y<0.12
	var current_crouch := crouch and not swimming
	jump_buffer_left=JUMP_BUFFER if jump and not swimming and not crouch else maxf(0.0,jump_buffer_left-delta)
	coyote_left=COYOTE_TIME if floor_before else maxf(0.0,coyote_left-delta)
	stagger_left=maxf(0.0,stagger_left-delta)
	if not current_crouch and capsule.height<HEIGHT:
		current_crouch=_head_blocked()
	var height := CROUCH_HEIGHT if current_crouch else HEIGHT
	if capsule.height != height:
		capsule.height=height
		collider.position.y=height/2
	var planar := Vector3(walk_input.x,0,walk_input.y).rotated(Vector3.UP,camera_yaw)
	var input_strength := minf(walk_input.length(),1.0)
	var speed := input_strength*2.35
	if swimming or current_crouch: speed=input_strength*1.55
	elif sprint: speed=input_strength*5.5
	elif input_strength>0.58: speed=lerpf(1.36,3.45,(input_strength-0.58)/0.42)
	var recovery_factor := 0.28 if stagger_left>0.0 else 1.0
	var desired := planar.normalized()*speed*recovery_factor
	var horizontal := Vector3(velocity.x,0,velocity.z)
	var acceleration := 9.0 if floor_before or swimming else 4.2
	if desired.dot(horizontal)<=0.0 and horizontal.length_squared()>0.05:
		acceleration=13.0 if floor_before else acceleration
	horizontal=horizontal.move_toward(desired,delta*acceleration)
	velocity.x=horizontal.x
	velocity.z=horizontal.z
	if horizontal.length_squared()>0.015:
		model.rotation.y=lerp_angle(model.rotation.y,atan2(horizontal.x,horizontal.z),1.0-exp(-delta*12))
	if swimming:
		velocity.y=clampf((-0.34-global_position.y)*6.0,-2.0,2.0)
	elif jump_buffer_left>0.0 and coyote_left>0.0 and not current_crouch and stagger_left<=0.0:
		velocity.y=5.2
		coyote_left=0.0
		jump_buffer_left=0.0
		model.set_pace(1.0)
		model.play("Jump_Start",0.08)
	elif not floor_before:
		velocity.y=maxf(-26.0,velocity.y-16.0*delta)
	jump=false
	var before_fall := velocity.y
	if not swimming and floor_before and velocity.y<=0.0 and planar.length_squared()>0.1:
		_try_step(Vector3(velocity.x,0,velocity.z)*delta)
	var attempted_velocity := velocity
	move_and_slide()
	_check_vehicle_contact(attempted_velocity)
	_step_sound(delta)
	if is_on_floor() and not floor_before and before_fall < -4.2:
		landed_time=0.46 if before_fall < -HARD_LANDING_SPEED else 0.23
		stagger_left=maxf(stagger_left,landed_time if before_fall < -HARD_LANDING_SPEED else 0.0)
		model.set_pace(1.0)
		model.play("Jump_Land",0.08)
	landed_time=maxf(0,landed_time-delta)
	if landed_time<=0: _animate(current_crouch)
	if global_position.y < -14.0:
		global_position=Vector3(-6,1,120)
		velocity=Vector3.ZERO

func _head_blocked() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape=standing_shape
	query.transform=Transform3D(Basis.IDENTITY,global_position+Vector3.UP*(HEIGHT*0.5+0.02))
	query.collision_mask=collision_mask
	query.exclude=[get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _check_vehicle_contact(attempted_velocity: Vector3) -> void:
	if stagger_left>0.0 or swimming: return
	for contact_index in range(get_slide_collision_count()):
		var contact := get_slide_collision(contact_index)
		var other := contact.get_collider() as CollisionObject3D
		if other==null or (other.collision_layer & 2)==0: continue
		var normal := contact.get_normal()
		if absf(normal.y)>0.55: continue
		var outward := Vector3(normal.x,0.0,normal.z).normalized()
		var relative_speed := (contact.get_collider_velocity()-attempted_velocity).dot(outward)
		if relative_speed<3.8: continue
		stagger_left=clampf(relative_speed*0.04,0.24,0.55)
		velocity += outward*minf(2.8,relative_speed*0.30)
		break

func _try_step(motion: Vector3) -> void:
	if not test_move(global_transform,motion): return
	var lifted := global_transform.translated(Vector3.UP*0.30)
	if test_move(global_transform,Vector3.UP*0.30) or test_move(lifted,motion): return
	var result := KinematicCollision3D.new()
	if test_move(lifted.translated(motion),Vector3.DOWN*0.34,result) and result.get_normal().y>0.68:
		global_transform=lifted.translated(result.get_travel())

func _animate(low: bool) -> void:
	var actual_speed := Vector2(get_real_velocity().x,get_real_velocity().z).length()
	var moving := actual_speed>0.18
	var clip := "Idle"
	var reference_speed := 0.0
	if swimming:
		clip="Swim_Fwd" if moving else "Swim_Idle"
		reference_speed=1.55 if moving else 0.0
	elif not is_on_floor():
		if model.animations.current_animation=="Jump_Start" and model.animations.is_playing(): return
		clip="Jump"
	elif stagger_left>0.0:
		clip="Idle"
	elif low:
		clip="Crouch_Fwd" if moving else "Crouch_Idle"
		reference_speed=1.4 if moving else 0.0
	elif actual_speed>4.15:
		clip="Sprint"
		reference_speed=5.15
	elif actual_speed>2.45:
		clip="Jog_Fwd"
		reference_speed=3.3
	elif moving:
		clip="Walk"
		reference_speed=1.8
	model.play(clip)
	model.set_pace(actual_speed/reference_speed if reference_speed>0.0 else 1.0)

func _step_sound(delta: float) -> void:
	var speed := Vector2(get_real_velocity().x,get_real_velocity().z).length()
	if not is_on_floor() or swimming or speed<0.5:
		step_elapsed=0.0
		return
	step_elapsed+=delta
	if step_elapsed<clampf(0.64-speed*0.055,0.29,0.57): return
	step_elapsed=0.0
	var ray := PhysicsRayQueryParameters3D.create(position+Vector3.UP*0.14,position-Vector3.UP*0.33,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var surface: String=hit.collider.get_meta("surface","paving") if not hit.is_empty() else "paving"
	footstep.stream=Audio._stream("step_soft" if surface in ["sand","grass"] else "step_hard",0.0,0.115,false)
	step_serial+=1
	footstep.pitch_scale=0.94+float(step_serial%5)*0.03
	footstep.play()
