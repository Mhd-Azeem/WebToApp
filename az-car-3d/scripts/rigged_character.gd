extends Node3D
# Runtime adapter for the supplied self-contained, rigged male and female GLBs.
const MALE := "res://assets/characters/male_rigged.glb"
const FEMALE := "res://assets/characters/female_rigged.glb"
const MAIN_MALE := "res://assets/characters/main_male.glb"
const MAIN_FEMALE := "res://assets/characters/main_female.glb"
static var scenes: Dictionary = {}
var animation: AnimationPlayer
var current_clip := ""
var loaded := false
var source_path := ""
func setup(female: bool, playable: bool=false) -> bool:
	var path := (MAIN_FEMALE if female else MAIN_MALE) if playable else (FEMALE if female else MALE)
	source_path=path
	if not ResourceLoader.exists(path, "PackedScene"): return false
	if not scenes.has(path): scenes[path]=load(path)
	var packed := scenes[path] as PackedScene
	if packed==null: return false
	var model:=packed.instantiate() as Node3D
	if model==null: return false
	add_child(model)
	for node in model.find_children("*","AnimationPlayer",true,false):
		animation=node as AnimationPlayer
		break
	if animation==null:
		model.free()
		return false
	for clip in ["Idle","Walk","Run","Jump"]:
		if not animation.has_animation(clip):
			model.free()
			animation=null
			return false
	for clip in ["Idle","Walk","Run"]:
		animation.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
	animation.get_animation("Jump").loop_mode=Animation.LOOP_NONE
	for node in model.find_children("*","MeshInstance3D",true,false):
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	loaded=true
	animate(0.0,0.0)
	return true
func animate(_delta: float,speed: float,airborne: bool=false) -> void:
	if not loaded: return
	var clip := "Jump" if airborne else ("Run" if speed>3.0 else ("Walk" if speed>0.12 else "Idle"))
	animation.speed_scale=clampf(speed/1.5,0.65,1.6) if clip=="Walk" else (clampf(speed/4.8,0.8,1.25) if clip=="Run" else 1.0)
	if current_clip!=clip:
		current_clip=clip
		animation.play(clip,0.14)
func set_active(active: bool) -> void:
	visible=active
	if loaded: animation.active=active
