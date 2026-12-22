extends SceneTree
const Rig=preload("res://scripts/rigged_character.gd")
func _initialize() -> void:
	call_deferred("check_assets")
func check_assets() -> void:
	for female in [false,true]:
		var rig:=Node3D.new()
		rig.set_script(Rig)
		root.add_child(rig)
		if not rig.setup(female,true):
			push_error("Character asset or animation missing")
			quit(1)
			return
		if rig.source_path!=(Rig.MAIN_FEMALE if female else Rig.MAIN_MALE):
			push_error("Playable character must use new main asset")
			quit(1)
			return
		for clip in ["Idle","Walk","Run","Jump"]:
			if not rig.animation.has_animation(clip):
				push_error("Missing "+clip)
				quit(1)
				return
		rig.free()
	print("Both supplied character models and all four animations imported")
	quit(0)
