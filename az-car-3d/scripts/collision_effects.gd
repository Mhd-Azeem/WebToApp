extends Node3D
# Bounded CPU effects for Android compatibility. Particles do not alter physics.
var smoke: Array[CPUParticles3D]=[]
var sparks: CPUParticles3D
var mist: CPUParticles3D
var low:=true
var car: VehicleBody3D
var impact_cooldown:=0.0

func _ready() -> void:
	for i in range(4):
		var p:=_particle(Color(0.63,0.64,0.66,0.34),Vector3(0.16,0.16,0.16),28,0.8)
		p.direction=Vector3.UP
		p.spread=55
		p.gravity=Vector3(0,0.7,0)
		p.initial_velocity_min=0.7
		p.initial_velocity_max=2.0
		p.scale_amount_min=0.6
		p.scale_amount_max=1.7
		smoke.append(p)
	sparks=_particle(Color(1,0.68,0.20,1),Vector3(0.025,0.12,0.025),18,0.42)
	sparks.one_shot=true
	sparks.explosiveness=1.0
	sparks.gravity=Vector3(0,-9.8,0)
	sparks.spread=55
	mist=_particle(Color(0.48,0.035,0.035,0.8),Vector3(0.035,0.035,0.035),10,0.34)
	mist.one_shot=true
	mist.explosiveness=1.0
	mist.gravity=Vector3(0,-9.8,0)
	mist.spread=42

func _particle(color: Color,size: Vector3,count: int,lifetime: float) -> CPUParticles3D:
	var p:=CPUParticles3D.new()
	p.amount=count
	p.lifetime=lifetime
	p.emitting=false
	p.local_coords=false
	var mesh:=SphereMesh.new()
	mesh.radius=0.5
	mesh.height=1.0
	mesh.radial_segments=6
	mesh.rings=3
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_receive_shadows=true
	mesh.material=mat
	p.mesh=mesh
	p.scale=size
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func _physics_process(delta: float) -> void:
	impact_cooldown=maxf(0,impact_cooldown-delta)
	if not is_instance_valid(car): return
	for i in range(smoke.size()):
		var p:=smoke[i]
		var w: VehicleWheel3D=car.wheels[i]
		var speed:=absf(car.signed_speed)
		var slip:=1.0-w.get_skidinfo() if w.is_in_contact() else 0.0
		var braking: bool=car.effective_brake>0.72 or car.handbrake>0.5
		var spinning: bool=absf(w.get_rpm())*TAU/60.0*w.wheel_radius>speed+4.0
		var active: bool=w.is_in_contact() and ((speed>4.0 and braking and slip>0.13) or (car.effective_gas>0.55 and spinning))
		p.global_position=w.get_contact_point()+Vector3(0,0.08,0) if w.is_in_contact() else w.global_position
		p.emitting=active and (not low or i%2==0)
	if car.pending_impact_speed>1.8:
		if impact_cooldown<=0:
			var v: Vector3=car.pending_impact_normal
			sparks.global_position=car.pending_impact_position
			sparks.direction=v.normalized() if v.length()>0.01 else Vector3.UP
			sparks.initial_velocity_min=2.0
			sparks.initial_velocity_max=clampf(car.pending_impact_speed*0.5,3.0,10.0)
			sparks.restart()
			sparks.emitting=true
			impact_cooldown=0.18
		car.pending_impact_speed=0

func pedestrian_hit(pos: Vector3,direction: Vector3,speed: float) -> void:
	if speed<5.0: return
	mist.global_position=pos
	mist.direction=(direction+Vector3(0,0.55,0)).normalized()
	mist.initial_velocity_min=1.0
	mist.initial_velocity_max=clampf(speed*0.2,2.0,5.0)
	mist.restart()
	mist.emitting=true
