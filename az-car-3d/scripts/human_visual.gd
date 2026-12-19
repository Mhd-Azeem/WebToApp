extends Node3D
# Articulated original placeholder; production rigged assets are not included.
const G=preload("res://scripts/geometry.gd")
const Rig=preload("res://scripts/rigged_character.gd")
var rig: Node3D
static var sphere: SphereMesh
var arms: Array[Node3D]=[]
var legs: Array[Node3D]=[]
var knees: Array[Node3D]=[]
var torso: Node3D
var phase:=0.0
func setup(female: bool,outfit: Color,skin: Color,detailed: bool=false) -> void:
	if detailed:
		rig=Node3D.new()
		rig.set_script(Rig)
		add_child(rig)
		if rig.setup(female,true): return
		rig.free()
		rig=null
	if sphere==null:
		sphere=SphereMesh.new()
		sphere.radius=0.5
		sphere.height=1
		sphere.radial_segments=10
		sphere.rings=6
	var cloth:=G.material("",outfit)
	var face:=G.material("",skin)
	var pants:=G.material("",Color(0.13,0.16,0.20))
	var shoes:=G.material("",Color(0.055,0.055,0.06))
	var hair:=G.material("",Color(0.08,0.045,0.025))
	torso=Node3D.new()
	add_child(torso)
	_part(torso,Vector3(0,1.12,0),Vector3(0.34 if female else 0.43,0.59,0.24),cloth)
	_part(torso,Vector3(0,0.84,0),Vector3(0.35,0.25,0.24),pants)
	_part(torso,Vector3(0,1.43,0),Vector3(0.12,0.18,0.12),face)
	_part(torso,Vector3(0,1.60,0),Vector3(0.21,0.27,0.22),face)
	_part(torso,Vector3(0,1.70,-0.018),Vector3(0.23,0.14,0.24),hair)
	if female: _part(torso,Vector3(0,1.51,-0.10),Vector3(0.22,0.36,0.13),hair)
	for side in [-1.0,1.0]:
		var arm:=Node3D.new()
		arm.position=Vector3(side*(0.20 if female else 0.24),1.37,0)
		torso.add_child(arm)
		arms.append(arm)
		_part(arm,Vector3(0,-0.14,0),Vector3(0.13,0.31,0.13),cloth)
		_part(arm,Vector3(0,-0.38,0.035),Vector3(0.10,0.29,0.10),face)
		var leg:=Node3D.new()
		leg.position=Vector3(side*0.105,0.84,0)
		torso.add_child(leg)
		legs.append(leg)
		_part(leg,Vector3(0,-0.20,0),Vector3(0.17,0.42,0.17),pants)
		var knee:=Node3D.new()
		knee.position.y=-0.40
		leg.add_child(knee)
		knees.append(knee)
		_part(knee,Vector3(0,-0.17,0),Vector3(0.13,0.37,0.13),pants)
		_part(knee,Vector3(0,-0.35,0.06),Vector3(0.15,0.13,0.25),shoes)
func _part(parent: Node3D,p: Vector3,size: Vector3,mat: Material) -> void:
	var n:=MeshInstance3D.new()
	n.mesh=sphere
	n.scale=size
	n.position=p
	n.material_override=mat
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
func animate(delta: float,speed: float,airborne: bool=false) -> void:
	if is_instance_valid(rig):
		rig.animate(delta,speed,airborne)
		return
	phase+=delta*(2+speed*2.8)
	var blend:=clampf(speed/2,0,1)
	var run:=clampf((speed-2)/2.5,0,1)
	var ease:=minf(delta*12,1)
	for i in range(2):
		var swing:=sin(phase+i*PI)
		arms[i].rotation.x=lerpf(arms[i].rotation.x,-0.65 if airborne else -swing*(0.5+run*0.45)*blend,ease)
		legs[i].rotation.x=lerpf(legs[i].rotation.x,0.35 if airborne else swing*(0.5+run*0.35)*blend,ease)
		knees[i].rotation.x=lerpf(knees[i].rotation.x,0.75 if airborne else maxf(0,-swing)*(0.65+run*0.45)*blend,ease)
	torso.position.y=absf(sin(phase))*0.045*blend if not airborne else 0
	torso.rotation.x=lerpf(torso.rotation.x,-0.15*run,ease)
