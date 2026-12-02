extends Node3D

const CrashBody = preload("res://scripts/crash_body.gd")
const Coupe = preload("res://scripts/coupe_visual.gd")
const G = preload("res://scripts/geometry.gd")
const Region = preload("res://scripts/regional_road.gd")
const Signals = preload("res://scripts/traffic_signal.gd")
const Audio = preload("res://scripts/engine_audio.gd")
const KINDS := ["sedan","truck","suv","hatchback","bus","van","motorcycle","tuk-tuk","taxi","pickup","estate"]
const PAINT := ["95a5b1","37618a","514f49","a43e36","dfbd72","d4d6d1","323941","488679","743e43","778a92","b9a266","3d5669","395749","9d7d73","667e87","59494e"]
const MAIN_X := [-96.0, 0.0, 96.0]
const LOOP_Z := [-960.0,-640.0,-320.0,-160.0,0.0,160.0,320.0,640.0,960.0]

var player: Node3D
var wrecks: Array[RefCounted] = []
var recoils: Array[Vector3] = []
var crash_stops: Array[float] = []
var enabled := false
var night := false
var density := 8
var vehicles: Array[CharacterBody3D] = []
var routes: Array[PackedVector3Array] = []
var targets: Array[int] = []
var speeds: Array[float] = []
var lanes: Array[float] = []
var pass_time: Array[float] = []
var passing: Array[bool] = []
var audio: AudioStreamPlayer3D
var recycle_cooldown := 0.0
var sound_elapsed := 0.0
var sound_gain := 0.65

func _ready() -> void:
	set_physics_process(false)
	audio = AudioStreamPlayer3D.new()
	audio.stream = Audio._stream("engine0", 54, 1.0, true)
	audio.max_distance = 45
	audio.unit_size = 7
	audio.volume_db = -28
	add_child(audio)

func set_enabled(value: bool) -> void:
	enabled = value
	if enabled: _populate()
	for i in range(vehicles.size()):
		_activate(i, enabled and i < density)
	if not enabled: audio.stop()
	set_physics_process(enabled)

func set_density(value: int) -> void:
	density = clampi(value, 0, PAINT.size())
	set_enabled(enabled)

func _activate(index: int, active: bool) -> void:
	var body := vehicles[index]
	if active and not body.visible:
		_recycle(index)
		active=body.position.x> -400.0
	body.visible = active
	body.collision_layer = 2 if active else 0

func _populate() -> void:
	while vehicles.size() < density:
		var i := vehicles.size()
		var kind: String = KINDS[i % KINDS.size()]
		var body := CharacterBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 11
		body.hide()
		add_child(body)
		var shape := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = {
			"bus": Vector3(2.2,2.5,6.3), "truck": Vector3(2.0,2.55,5.3),
			"motorcycle": Vector3(0.7,1.2,2.2), "tuk-tuk": Vector3(1.35,1.85,2.6),
			"van": Vector3(1.85,2,4.2), "suv": Vector3(1.85,1.8,4.1),
		}.get(kind,Vector3(1.85,1.3,4.1))
		shape.shape = bounds
		shape.position.y = bounds.size.y * 0.5 + 0.05
		body.add_child(shape)
		var color := Color.html(PAINT[i])
		var model := Coupe.traffic_model(body,color,kind)
		model.set_meta("vehicle_type",kind)
		model.position.y = -0.10
		model.set_meta("coupe",true)
		model.set_meta("paint",color)
		body.set_meta("traffic_index",i)
		body.set_meta("impact_weight",clampf(bounds.size.x*bounds.size.y*bounds.size.z/10.0,0.65,2.4))
		body.set_meta("damage",0.0)
		wrecks.append(CrashBody.new(model))
		recoils.append(Vector3.ZERO)
		crash_stops.append(0.0)
		vehicles.append(body)
		routes.append(PackedVector3Array())
		targets.append(0)
		speeds.append(0)
		lanes.append(4.6)
		pass_time.append(0)
		passing.append(false)

func _recycle(index: int) -> void:
	wrecks[index].reset()
	recoils[index]=Vector3.ZERO
	crash_stops[index]=0.0
	vehicles[index].set_meta("damage",0.0)
	vehicles[index].set_meta("recoil_yaw",0.0)
	var focus := player.position if is_instance_valid(player) else Vector3(0,0,120)
	if focus.x>603 and absf(focus.z)<118:
		_recycle_lakeside(index,focus)
		return
	var region := 0
	for j in range(1,LOOP_Z.size()-1):
		if absf(focus.z-LOOP_Z[j]) < absf(focus.z-LOOP_Z[region]): region=j
	var north: float = LOOP_Z[maxi(0,region-1)]
	var south: float = LOOP_Z[mini(region+1,LOOP_Z.size()-1)]
	var x1: float = MAIN_X[0] if index%2==0 else MAIN_X[1]
	var x2: float = MAIN_X[1] if index%2==0 else MAIN_X[2]
	var corners := PackedVector3Array([Vector3(x1,0,north),Vector3(x2,0,north),Vector3(x2,0,south),Vector3(x1,0,south)])
	if index > 1 and index%3==0: corners.reverse()
	routes[index] = corners
	var preferred := index % 4
	var position_3d := Vector3.ZERO
	# Seed the two common vehicle classes on the closest parallel street.
	var forward := player.transform.basis.z if is_instance_valid(player) else Vector3.FORWARD
	if index < 2:
		var best_distance := INF
		for segment in range(4):
			var a := corners[segment]
			var b := corners[(segment+1)%4]
			if a.x == b.x and absf(a.x-focus.x) < best_distance:
				preferred = segment
				best_distance = absf(a.x-focus.x)
	for attempt in range(16):
		var segment := (preferred + attempt) % 4
		var a := corners[segment]
		var b := corners[(segment+1)%4]
		var direction := (b-a).normalized()
		var lead := 42.0 + 14.0 * floorf(index/4.0)
		if index < 2:
			lead = (32.0 + index*22.0) * (1 if direction.dot(forward) >= 0 else -1)
		var progress := clampf((focus-a).dot(direction) + lead * (1 if attempt < 8 else -1), 14, a.distance_to(b)-14)
		position_3d = a + direction*progress + _left(direction)*4.6
		targets[index] = (segment+1)%4
		if position_3d.distance_to(focus)<28: continue
		var clear := true
		for other in vehicles:
			if other!=vehicles[index] and other.visible and other.position.distance_to(position_3d)<11:
				clear=false
				break
		if clear: break
	var current := routes[index]
	var direction := (current[targets[index]] - current[posmod(targets[index]-1,4)]).normalized()
	vehicles[index].position = position_3d
	vehicles[index].rotation.y = atan2(direction.x,direction.z)
	speeds[index] = 0
	lanes[index] = 4.6
	pass_time[index] = 0
	passing[index] = false

func _recycle_lakeside(index: int, focus: Vector3) -> void:
	var route := PackedVector3Array(Region.LAKESIDE.slice(1,-1))
	if index%2==1: route.reverse()
	routes[index]=route
	var point := Vector3.ZERO
	for attempt in range(route.size()*2):
		var segment := (index+attempt)%route.size()
		var a := route[segment]
		var b := route[(segment+1)%route.size()]
		var heading := (b-a).normalized()
		var fraction := 0.3 if (index/route.size()+attempt/route.size())%2==0 else 0.72
		point=a.lerp(b,fraction)+_left(heading)*2.9
		if point.distance_to(focus)<21.0: continue
		var clear := true
		for other in vehicles:
			if other!=vehicles[index] and other.visible and other.position.distance_to(point)<7.5:
				clear=false
				break
		if not clear: continue
		targets[index]=(segment+1)%route.size()
		vehicles[index].position=point
		vehicles[index].rotation.y=atan2(heading.x,heading.z)
		speeds[index]=0.0
		lanes[index]=2.9
		pass_time[index]=0.0
		passing[index]=false
		return
	# Leave it out of range so the normal pool can try again as traffic clears.
	vehicles[index].position=Vector3(-500,0,0)

static func _left(direction: Vector3) -> Vector3:
	return Vector3(direction.z,0,-direction.x)

func _physics_process(delta: float) -> void:
	recycle_cooldown -= delta
	var refresh := recycle_cooldown <= 0
	if refresh: recycle_cooldown = 1.0
	var closest := -1
	var nearest_distance := 45.0
	for i in range(density):
		var body := vehicles[i]
		if night and i>=maxi(2,density-3):
			body.hide()
			body.collision_layer=0
			continue
		var distance := body.position.distance_to(player.position) if is_instance_valid(player) else 0.0
		if distance > 300 or not body.visible:
			if refresh:
				_recycle(i)
				var active := not is_instance_valid(player) or body.position.distance_to(player.position) <= 300.0
				body.visible=active
				body.collision_layer=2 if active else 0
			continue
		if distance < nearest_distance:
			closest = i
			nearest_distance = distance
		if crash_stops[i]>0.0:
			crash_stops[i]=maxf(0,crash_stops[i]-delta)
			body.rotation.y+=float(body.get_meta("recoil_yaw",0.0))*delta
			body.set_meta("recoil_yaw",move_toward(float(body.get_meta("recoil_yaw",0.0)),0.0,delta*3.0))
			body.move_and_collide(recoils[i]*delta)
			recoils[i]=recoils[i].move_toward(Vector3.ZERO,delta*11.0)
		else: _drive(i,delta)
	sound_elapsed += delta
	if sound_elapsed < 0.12: return
	sound_elapsed = 0
	if closest < 0 or sound_gain <= 0:
		audio.stop()
		return
	audio.position = vehicles[closest].position + Vector3.UP
	audio.pitch_scale = 0.65 + speeds[closest]*0.07
	audio.volume_db = -23 + linear_to_db(sound_gain)
	if not audio.playing: audio.play()

func _drive(i: int, delta: float) -> void:
	var body := vehicles[i]
	var route := routes[i]
	var end := route[targets[i]]
	var start := route[posmod(targets[i]-1,route.size())]
	var heading := (end-start).normalized()
	var side := _left(heading)
	var remaining := (end-body.position).dot(heading)
	var lakeside := route.size()>4
	var city_signal := INF
	if not lakeside and absf(heading.z)>0.5:
		for z in [-160.0,-80.0,0.0,80.0,160.0]:
			var gap: float = (z-body.position.z)*heading.z
			if gap > 5 and gap < remaining+1: city_signal = minf(city_signal,gap)
	elif not lakeside and absf(end.z)<=160: city_signal = remaining
	var green := Signals.permits(absf(heading.z)>0.5)
	var gap_ahead := INF
	var pass_clear := true
	for j in range(density):
		if j==i or not vehicles[j].visible: continue
		var offset := vehicles[j].position-body.position
		var ahead := offset.dot(heading)
		var lateral := (vehicles[j].position-start).dot(side)
		if ahead>0 and absf(lateral-lanes[i])<2.25: gap_ahead=minf(gap_ahead,ahead)
		if ahead>-13 and ahead<32 and absf(lateral-1.7)<2.4: pass_clear=false
	# Use the travel lane's inner half for a short pass. Never cross the center line.
	var can_pass := not lakeside and remaining>43 and city_signal>33 and pass_clear and pass_time[i]<3
	if not passing[i] and can_pass and gap_ahead>8 and gap_ahead<19 and i%3!=1:
		passing[i]=true
	elif passing[i] and (not can_pass or pass_time[i]>2.9):
		passing[i]=false
	pass_time[i] = pass_time[i]+delta if passing[i] else maxf(0,pass_time[i]-delta*0.5)
	lanes[i] = move_toward(lanes[i],1.7 if passing[i] else (2.9 if lakeside else 4.6),delta*1.8)
	var next_heading := (route[(targets[i]+1)%route.size()]-end).normalized()
	var destination := end + (side+_left(next_heading))*lanes[i]
	if body.position.distance_squared_to(destination)<1.5:
		targets[i]=(targets[i]+1)%route.size()
		return
	var motion := destination-body.position
	if remaining>12:
		motion = heading*12 + side*(lanes[i]-(body.position-start).dot(side))
	var direction := motion.normalized()
	var desired := (5.5 if lakeside else 8.0) + i%4*1.6
	desired*=1.0-float(body.get_meta("damage",0.0))*0.4
	if remaining<16: desired=minf(desired,4.0)
	if not green and city_signal > 5 and city_signal < 28:
		desired=minf(desired,maxf(0,(city_signal-12)/1.4))
	if not passing[i]:
		desired=minf(desired,maxf(0,(gap_ahead-6.0)*0.65))
	var origin := body.position+Vector3.UP*0.8
	var query := PhysicsRayQueryParameters3D.create(origin,origin+direction*(4.8+speeds[i]*0.8),11)
	query.exclude=[body.get_rid()]
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty(): desired=0
	speeds[i]=move_toward(speeds[i],desired,delta*(7 if desired<speeds[i] else 2.5))
	body.rotation.y=lerp_angle(body.rotation.y,atan2(direction.x,direction.z),minf(1,delta*10))
	var collision := body.move_and_collide(direction * minf(motion.length(), speeds[i]*delta))
	if collision!=null:
		var other := collision.get_collider() as CollisionObject3D
		var closing := absf((direction*speeds[i]-collision.get_collider_velocity()).dot(collision.get_normal(0)))
		if is_instance_valid(other) and other.has_method("apply_impact"):
			other.apply_impact(body,collision.get_position(0),closing,direction*speeds[i])
		speeds[i] = 0

func receive_impact(body: CharacterBody3D, point: Vector3, direction: Vector3, strength: float, dents: bool) -> void:
	if not is_instance_valid(body) or not body.visible: return
	var index: int=body.get_meta("traffic_index")
	if dents:
		body.set_meta("damage",clampf(float(body.get_meta("damage"))+strength*0.31,0.0,1.0))
		wrecks[index].dent(point,strength*0.39)
	crash_stops[index]=lerpf(0.30,1.65,strength)
	var weight: float=body.get_meta("impact_weight")
	recoils[index]=direction*(1.1+strength*8.0)/weight
	var lever := point-body.global_position
	body.set_meta("recoil_yaw",clampf(lever.cross(direction).y*strength*2.0/weight,-1.5,1.5))
	speeds[index]=0.0
