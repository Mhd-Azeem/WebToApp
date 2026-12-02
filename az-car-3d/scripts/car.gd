extends VehicleBody3D
const G = preload("res://scripts/geometry.gd")
const Coupe = preload("res://scripts/coupe_visual.gd")
const Transmission = preload("res://scripts/transmission.gd")
const WheelPhysics = preload("res://scripts/drivetrain/wheel_physics_controller.gd")
var transmission := Transmission.new()
@export var vehicle_configuration: Resource
var wheel_physics := WheelPhysics.new(transmission.config)
var handbrake := 0.0
var drive_force := 0.0
var gas := 0.0
var horn := 0.0
var effective_gas := 0.0
var effective_brake := 0.0
var controls_enabled := true
var pedal_brake := 0.0
var turn := 0.0
var clutch_pedal := 0.0 # Mechanical test input
var reverse_pressed := false
var drive_notice := ""
var signed_speed := 0.0
var wheels: Array[VehicleWheel3D] = []
var visual: Node3D
var body_hull := BoxShape3D.new()
var body_shape := CollisionShape3D.new()
const GARAGE_HULLS := [Vector3(1.78,0.90,4.00),Vector3(1.76,0.98,3.94),Vector3(1.86,1.28,4.10),Vector3(1.78,1.09,4.02),Vector3(1.90,1.22,4.30),Vector3(1.82,1.14,4.12)]
const GARAGE_MASS := [1.0,0.86,1.16,1.07,1.21,1.11]
const GARAGE_COM_HEIGHT := [0.0,0.04,0.18,0.06,0.14,0.07]
var garage_kind := "sedan"
var drive_multiplier := 1.0
var paint_material: StandardMaterial3D
var rim_material: StandardMaterial3D
var fuel_litres := 45.0
var damage := 0.0
var damage_enabled := true
const CrashBody = preload("res://scripts/crash_body.gd")
var crash_body: RefCounted
var impact_voice: AudioStreamPlayer3D
var impact_strength := 0.0
var contact_times := {}
var impact_time := 0.0
var approach_velocity := Vector3.ZERO
var recovery_point := Vector3(-3.5,1.0,120)
var recovery_heading := PI
var road_navigation: RefCounted
var recovery_elapsed := 0.0
var fuel_exhausted := false
var turn_signal := 0
var hazards := false
var high_beams := false

func _ready() -> void:
	if vehicle_configuration!=null:
		transmission=Transmission.new(vehicle_configuration)
		wheel_physics=WheelPhysics.new(transmission.config)
	transmission.mode=Transmission.Mode.AUTOMATIC
	transmission.fixed_drive=true
	mass = transmission.config.mass_kg
	collision_mask=3
	continuous_cd=true
	max_contacts_reported = 12
	contact_monitor = true
	# Replace Godot's default linear damping: road/air resistance is explicit.
	linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	linear_damp=0
	angular_damp=0.8
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = transmission.config.center_of_mass
	body_hull.size=GARAGE_HULLS[0]
	body_shape.shape=body_hull
	body_shape.position.y=0.8
	add_child(body_shape)
	visual = Coupe.build(self,Color(0.19,0.25,0.30))
	crash_body=CrashBody.new(visual)
	impact_voice=AudioStreamPlayer3D.new()
	impact_voice.stream=preload("res://scripts/engine_audio.gd")._stream("impact",0.0,0.26,false)
	impact_voice.max_distance=38
	add_child(impact_voice)
	for side in [-1.0,1.0]:
		for axle in [-1.0,1.0]:
			var x: float=side*transmission.config.track_width_m/2
			var z: float=axle*transmission.config.wheelbase_m/2
			var w := VehicleWheel3D.new()
			w.position=Vector3(x,0.45,z)
			w.wheel_radius=transmission.config.wheel_radius_m
			w.wheel_rest_length=transmission.config.suspension_rest_m
			w.suspension_stiffness=transmission.config.suspension_stiffness
			w.suspension_max_force=transmission.config.suspension_max_force_n
			w.damping_compression=transmission.config.suspension_compression
			w.damping_relaxation=transmission.config.suspension_relaxation
			w.wheel_friction_slip=transmission.config.tire_grip
			w.wheel_roll_influence=0.12
			w.use_as_steering=z>0
			w.use_as_traction=z<0
			add_child(w)
			wheels.append(w)
			Coupe.wheel(w,x)

func _physics_process(delta: float) -> void:
	signed_speed = linear_velocity.dot(global_basis.z)
	var t := maxf(gas,float(Input.is_key_pressed(KEY_W)))
	var b := maxf(pedal_brake,float(Input.is_key_pressed(KEY_S)))
	if transmission.mode==Transmission.Mode.AUTOMATIC:
		var reverse := reverse_pressed or Input.is_physical_key_pressed(KEY_R)
		var direction := "R" if reverse else "D"
		if reverse:
			if t>0.0: b=1.0
			t=0.38
		if transmission.running: drive_notice=""
		if controls_enabled and transmission.running:
			if t>0.0 and b<0.05 and transmission.selector!=direction:
				if absf(signed_speed)>0.5:
					b=1.0
					drive_notice="Braking before changing direction"
				else:
					transmission.select(direction,signed_speed,1.0)
			if b>=0.05 or transmission.selector!=direction: t=0.0
			if is_zero_approx(t) and absf(signed_speed)<0.45: b=maxf(b,0.45)
	if fuel_exhausted: t = 0
	if damage_enabled: t *= 1.0 - damage * 0.45
	approach_velocity=linear_velocity
	impact_time+=delta
	impact_strength=move_toward(impact_strength,0.0,delta*3.8)
	if Engine.get_physics_frames()%120==0:
		for id in contact_times.keys():
			if impact_time-float(contact_times[id])>1.0: contact_times.erase(id)
	if not controls_enabled:
		t=0
		b=1
	effective_gas=t
	if transmission.running:
		var rpm_ratio := clampf(transmission.rpm / float(transmission.config.redline_rpm), 0, 1)
		var load := maxf(0.0, transmission.engine.load)
		var litres_per_hour := 0.85 + 30.0 * load * rpm_ratio + 3.0 * t
		fuel_litres = maxf(0, fuel_litres - delta * litres_per_hour / 3600.0)
		if fuel_litres == 0:
			fuel_exhausted = true
			transmission.start_stop()
	effective_brake=b
	if transmission.mode==Transmission.Mode.MANUAL:
		transmission.clutch=move_toward(transmission.clutch,clutch_pedal,delta*7.0)
	var steer_input := turn + float(Input.is_key_pressed(KEY_A))-float(Input.is_key_pressed(KEY_D))
	if not controls_enabled: steer_input=0
	var target_steer := clampf(steer_input,-1,1)*0.62/(1+signed_speed*signed_speed*0.014)
	var steering_rate := 4.2 if is_zero_approx(steer_input) else lerpf(3.4, 1.9, clampf(absf(signed_speed) / 24.0, 0.0, 1.0))
	steering = move_toward(steering, target_steer, delta * steering_rate)
	var wheel_omega := wheel_physics.feedback(wheels,signed_speed,delta)
	drive_force=transmission.update(delta,signed_speed,t,wheel_omega,wheel_physics.driven_contacts==2)
	wheel_physics.apply(self,wheels,drive_force*drive_multiplier,b,handbrake,transmission.mode==Transmission.Mode.AUTOMATIC and transmission.selector=="P",delta)
	if wheel_physics.grounded:
		apply_central_force(-global_basis.y*minf(500,signed_speed*signed_speed*transmission.config.downforce_coefficient))
	recovery_elapsed += delta
	if recovery_elapsed >= 0.35 and wheel_physics.grounded and global_basis.y.y > 0.85:
		recovery_elapsed = 0.0
		for wheel in wheels:
			var contact := wheel.get_contact_body() if wheel.is_in_contact() else null
			if is_instance_valid(contact) and contact.get_meta("surface", "") == "asphalt":
				recovery_point = position + Vector3.UP * 0.9
				recovery_heading = rotation.y
				break
	if position.y < -5: recover()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var strongest := {}
	for i in range(state.get_contact_count()):
		var other := state.get_contact_collider_object(i) as CollisionObject3D
		if not is_instance_valid(other) or (other.collision_layer & 3)==0: continue
		var impulse := state.get_contact_impulse(i)
		var point := state.get_contact_local_position(i)
		var relative := approach_velocity-state.get_contact_collider_velocity_at_position(i)
		var normal := state.get_contact_local_normal(i)
		# Road support and curb hops should not count as body crashes.
		if absf(normal.y)>0.65: continue
		var speed := maxf(absf(relative.dot(normal)),Vector2(impulse.x,impulse.z).length()/mass)
		if speed<3.1: continue
		var id := other.get_instance_id()
		if strongest.has(id) and strongest[id][0]>=speed: continue
		strongest[id]=[speed,point,other]
	for contact: Array in strongest.values():
		apply_impact(contact[2],contact[1],contact[0],approach_velocity)

func apply_impact(other: CollisionObject3D, point: Vector3, speed: float, travel: Vector3) -> void:
	if speed<3.1 or not is_instance_valid(other): return
	var id := other.get_instance_id()
	if impact_time-float(contact_times.get(id,-10.0))<0.65: return
	contact_times[id]=impact_time
	var force := clampf((speed-2.4)/19.0,0.0,1.0)
	impact_strength=maxf(impact_strength,force)
	if damage_enabled:
		damage=clampf(damage+0.26*force,0.0,1.0)
		crash_body.dent(point,force*0.35)
	if is_instance_valid(impact_voice):
		impact_voice.volume_db=lerpf(-21.0,-3.0,force)
		impact_voice.pitch_scale=lerpf(1.10,0.74,force)
		impact_voice.play()
	if other.has_meta("traffic_index"):
		var direction := other.global_position-global_position
		direction.y=0.0
		if direction.is_zero_approx(): direction=travel*Vector3(1,0,1)
		other.get_parent().call_deferred("receive_impact",other,point,direction.normalized(),force,damage_enabled)

func restore_body() -> void:
	crash_body.reset()

func apply_garage_vehicle(kind: String, index: int) -> void:
	if kind != garage_kind:
		visual.free()
		visual = Coupe.build(self,Color(0.19,0.25,0.30),kind)
		crash_body=CrashBody.new(visual)
		garage_kind=kind
		paint_material=null
		for mesh in visual.find_children("*","GeometryInstance3D",true,false): mesh.layers=4
	var config = transmission.config
	var mass_scale: float=GARAGE_MASS[index]
	mass=config.mass_kg*mass_scale
	body_hull.size=GARAGE_HULLS[index]
	body_shape.position.y=0.35+body_hull.size.y*0.5
	center_of_mass=config.center_of_mass+Vector3.UP*float(GARAGE_COM_HEIGHT[index])
	drive_multiplier=[1.0,0.70,0.90,0.82,0.94,0.89][index]
	for wheel in wheels:
		wheel.suspension_stiffness=config.suspension_stiffness*mass_scale
		wheel.suspension_max_force=config.suspension_max_force_n*mass_scale
		wheel.wheel_roll_influence=[0.12,0.15,0.19,0.15,0.18,0.16][index]

func apply_appearance(paint: Color, rims: Color) -> void:
	if paint_material==null:
		var original: StandardMaterial3D=visual.get_meta("paint_material")
		paint_material=original.duplicate()
		for mesh in visual.find_children("*","MeshInstance3D",true,false):
			if mesh.material_override==original: mesh.material_override=paint_material
	paint_material.albedo_color=paint
	if rim_material==null:
		var original := G.material("",Color(0.53,0.60,0.66))
		rim_material=original.duplicate()
		for wheel in wheels:
			for mesh in wheel.get_children():
				if mesh is MeshInstance3D and mesh.material_override==original:
					mesh.material_override=rim_material
	rim_material.albedo_color=rims

func recover() -> void:
	if road_navigation != null:
		var pose: Dictionary=road_navigation.recovery_pose(global_position,get_world_3d().direct_space_state,get_rid())
		if not pose.is_empty():
			recovery_point=pose.point
			recovery_heading=pose.heading
	_reset_motion(recovery_point, recovery_heading)
	if fuel_exhausted: transmission.start_stop()

func reset() -> void:
	_reset_motion(Vector3(-3.5,1.0,120), PI)

func _reset_motion(point: Vector3, heading: float) -> void:
	linear_velocity=Vector3.ZERO
	angular_velocity=Vector3.ZERO
	position=point
	rotation=Vector3(0,heading,0)
	approach_velocity = Vector3.ZERO
	contact_times.clear()
	impact_strength=0.0
	transmission.reset()
	drive_notice=""
	handbrake=0
	wheel_physics.last_speed=0
	wheel_physics.airborne_omega=0
	engine_force=0
	brake=0

func direction_label() -> String:
	match transmission.selector:
		"D": return "Forward"
		"R": return "Reverse"
		_: return "Automatic"

func toggle_ignition() -> void:
	if transmission.engine.state==Transmission.EngineMotor.State.STARTING: return
	if not transmission.running and absf(signed_speed)>0.5:
		drive_notice="Stop before starting the engine"
		return
	if not transmission.running:
		transmission.select("P",signed_speed,1.0)
	drive_notice=""
	transmission.start_stop()

func release_controls() -> void:
	horn=0
	gas=0
	pedal_brake=0
	turn=0
	clutch_pedal=0
	reverse_pressed=false



