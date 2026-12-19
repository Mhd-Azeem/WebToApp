extends Node3D
const G=preload("res://scripts/geometry.gd")
const Human=preload("res://scripts/human_visual.gd")
const Rig=preload("res://scripts/rigged_character.gd")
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

func _ready() -> void:
	player=CharacterBody3D.new()
	player.collision_layer=0
	player.collision_mask=3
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
		car.handbrake=1
		car.release_controls()
		car.controls_enabled=false
		return "On foot"
	if player.global_position.distance_to(car.global_position)>5: return "Return to the car first."
	on_foot=false
	player.hide()
	touch.clear()
	car.controls_enabled=true
	car.handbrake=0
	return "Driving"

func _physics_process(delta: float) -> void:
	var focus:=player.global_position if on_foot else car.global_position
	var center:=floori((focus.z+40)/80)*80
	var count:=28 if low else 64
	for i in range(walkers.size()):
		var w:=walkers[i]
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
	_update_detailed_npcs(focus,delta)
	if not on_foot: return
	var x:=float(Input.is_key_pressed(KEY_D) or touch.get("right",false))-float(Input.is_key_pressed(KEY_A) or touch.get("left",false))
	var z:=float(Input.is_key_pressed(KEY_S) or touch.get("down",false))-float(Input.is_key_pressed(KEY_W) or touch.get("up",false))
	var direction:=Vector3(x,0,z).normalized() if not input_blocked else Vector3.ZERO
	var speed:=4.8 if Input.is_key_pressed(KEY_SHIFT) or touch.get("run",false) else 2.0
	player.velocity.x=move_toward(player.velocity.x,direction.x*speed,delta*12)
	player.velocity.z=move_toward(player.velocity.z,direction.z*speed,delta*12)
	if player.is_on_floor():
		player.velocity.y=-0.1
		if jump_requested and not input_blocked: player.velocity.y=4.8
	else: player.velocity.y-=9.8*delta
	jump_requested=false
	player.move_and_slide()
	if direction.length_squared()>0.01:
		player.rotation.y=lerp_angle(player.rotation.y,atan2(direction.x,direction.z),minf(delta*10,1))
	avatar.animate(delta,Vector2(player.velocity.x,player.velocity.z).length(),not player.is_on_floor())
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
				if not w.visible: continue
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
