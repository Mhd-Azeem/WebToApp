extends Node3D
const G=preload("res://scripts/geometry.gd")
const NAMES:=["Summer","Cloudy","Windy","Rainy"]
var camera: Camera3D
var sun: DirectionalLight3D
var environment: Environment
var car: VehicleBody3D
var mode:=0
var low:=true
var elapsed:=0.0
var rain: CPUParticles3D
var clouds: Array[Node3D]=[]
func _ready() -> void:
	rain=CPUParticles3D.new()
	rain.amount=350
	rain.lifetime=1.1
	rain.emitting=false
	rain.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents=Vector3(12,1,12)
	rain.direction=Vector3(0.35,-1,0.05)
	rain.spread=3
	rain.gravity=Vector3(0,-18,0)
	rain.initial_velocity_min=9
	rain.initial_velocity_max=15
	var streak:=BoxMesh.new()
	streak.size=Vector3(0.018,0.27,0.018)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(0.65,0.80,0.90,0.55)
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material=mat
	rain.mesh=streak
	add_child(rain)
	var cloud_mesh:=SphereMesh.new()
	cloud_mesh.radial_segments=12
	cloud_mesh.rings=6
	for i in range(9):
		var cloud:=Node3D.new()
		add_child(cloud)
		for j in range(3):
			var n:=MeshInstance3D.new()
			n.mesh=cloud_mesh
			n.scale=Vector3(32+j*9,3.5+j,15+j*4)
			n.position=Vector3(j*19,0,j*5)
			n.material_override=G.material("",Color(0.76,0.79,0.81))
			n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cloud.add_child(n)
		clouds.append(cloud)
	apply(0)
func cycle() -> void: apply((mode+1)%NAMES.size())
func apply(value: int) -> void:
	mode=value
	var cloudy:=mode!=0
	var wet:=mode==3
	sun.light_energy=[1.1,0.65,0.86,0.43][mode]
	sun.light_color=Color(0.77,0.84,0.94) if cloudy else Color(1,0.92,0.79)
	environment.ambient_light_energy=0.78 if cloudy else 0.65
	environment.fog_depth_begin=65 if wet else (130 if low else 280)
	environment.fog_depth_end=145 if wet else (185 if low else 420)
	var sky:=environment.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color=Color(0.34,0.39,0.45) if wet else (Color(0.49,0.56,0.63) if cloudy else Color(0.26,0.48,0.70))
	sky.sky_horizon_color=Color(0.63,0.67,0.70) if cloudy else Color(0.78,0.83,0.83)
	var asphalt:=G.material("asphalt")
	asphalt.roughness=0.32 if wet else 0.88
	asphalt.albedo_color=Color(0.65,0.68,0.72) if wet else Color.WHITE
	car.wheel_physics.surface_grip=0.72 if wet else 1.0
	rain.emitting=wet
	for cloud in clouds: cloud.visible=cloudy
func _process(delta: float) -> void:
	elapsed+=delta
	rain.global_position=camera.global_position+Vector3(0,8,0)
	var wind:=8.0 if mode in [2,3] else 2.0
	for i in range(clouds.size()):
		var x:=fposmod(i*43+elapsed*wind,360)-180
		clouds[i].global_position=Vector3(camera.global_position.x+x,75,camera.global_position.z+float(i%3-1)*70-35)
