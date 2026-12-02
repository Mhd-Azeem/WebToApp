extends Node3D

const MODELS := ["res://assets/humans/male.glb", "res://assets/humans/female.glb"]
const Clothing = preload("res://scripts/people/clothing.gdshader")
const HAIR := ["Hair_SimpleParted","Hair_Buzzed","Hair_Long","Hair_Buns"]
static var dressed_mesh_cache: Dictionary[int, ArrayMesh] = {}
static var eye_mesh_cache: Dictionary[int, ArrayMesh] = {}
var animations: AnimationPlayer
var eyes: MeshInstance3D
var blink_in := 2.0
var blink_elapsed := -1.0
var glance_amount := 0.0
var hair_attachment: BoneAttachment3D

func dress(model_index: int, tint := Color.WHITE, hairstyle := -1) -> void:
	var previous: StringName = animations.current_animation if is_instance_valid(animations) else "Idle"
	for child in get_children(): child.free()
	eyes=null
	set_process(false)
	var model := (load(MODELS[clampi(model_index,0,1)]) as PackedScene).instantiate() as Node3D
	add_child(model)
	animations = model.find_children("*","AnimationPlayer",true,false).front()
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if mesh.name.to_lower().contains("superhero"):
			var original := mesh.mesh.surface_get_material(0) as StandardMaterial3D
			if not dressed_mesh_cache.has(model_index):
				dressed_mesh_cache[model_index]=_tailored_mesh(mesh.mesh as ArrayMesh)
			mesh.mesh=dressed_mesh_cache[model_index]
			var material := ShaderMaterial.new()
			material.shader=Clothing
			material.set_shader_parameter("body_atlas",original.albedo_texture)
			material.set_shader_parameter("shirt_color",tint)
			mesh.set_surface_override_material(0,material)
		if mesh.name == &"Eyes": _configure_eyes(mesh, model_index)
		# Imported skinned meshes use the shared glTF skin and texture resources.
		mesh.visibility_range_end=72.0
	for animation_name in animations.get_animation_list():
		if animation_name not in ["Interact","Jump_Land","Jump_Start","Sitting_Enter","Sitting_Exit"]:
			animations.get_animation(animation_name).loop_mode=Animation.LOOP_LINEAR
	_add_hair(model,model_index,hairstyle)
	play(previous if not previous.is_empty() else "Idle",0)

func _tailored_mesh(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var cut := PackedVector2Array()
	cut.resize(vertices.size())
	for i in range(vertices.size()):
		var point := vertices[i]
		cut[i]=Vector2(point.x,point.y)
		var width := absf(point.x)
		var shirt := smoothstep(0.91,0.99,point.y)*(1.0-smoothstep(1.46,1.53,point.y))
		shirt *= 1.0-smoothstep(0.39,0.44,width)
		var denim := smoothstep(0.09,0.20,point.y)*(1.0-smoothstep(0.94,1.01,point.y))
		var hem := 1.0-smoothstep(0.0,0.042,absf(point.y-0.98))
		vertices[i]=point+normals[i]*(shirt*(0.019+0.009*hem)+denim*0.016)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_TEX_UV2]=cut
	for channel in range(Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_CUSTOM3+1): arrays[channel]=null
	var tailored := ArrayMesh.new()
	tailored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},
		source.surface_get_format(0)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	tailored.surface_set_material(0,source.surface_get_material(0))
	return tailored

func _add_hair(model: Node3D, model_index: int, hairstyle: int) -> void:
	var bone: Skeleton3D=model.find_children("*","Skeleton3D",true,false).front()
	var head_index := bone.find_bone("Head")
	if head_index<0: return
	var offset := bone.get_bone_global_rest(head_index).affine_inverse()*bone.global_transform.affine_inverse()*model.global_transform
	hair_attachment=BoneAttachment3D.new()
	hair_attachment.bone_idx=head_index
	bone.add_child(hair_attachment)
	var hairstyles := (load("res://assets/humans/hairstyles.glb") as PackedScene).instantiate() as Node3D
	var style := clampi(hairstyle,0,3) if hairstyle>=0 else (2 if model_index==1 else 0)
	for mesh: MeshInstance3D in hairstyles.find_children("*","MeshInstance3D",true,false):
		if not mesh.name.begins_with(HAIR[style]): mesh.free()
		else: mesh.visibility_range_end=55.0
	hair_attachment.add_child(hairstyles)
	hairstyles.transform=offset

func play(requested: StringName, blend := 0.17) -> void:
	var clip := StringName(String(requested).trim_suffix("_Loop"))
	if animations != null and animations.current_animation != clip and animations.has_animation(clip):
		animations.play(clip,blend)

func set_pace(ratio: float) -> void:
	if is_instance_valid(animations):
		animations.speed_scale=clampf(ratio,0.6,1.35)

func _configure_eyes(mesh: MeshInstance3D, model_index: int) -> void:
	if not eye_mesh_cache.has(model_index):
		var source := mesh.mesh as ArrayMesh
		var arrays := source.surface_get_arrays(0)
		# Eye material uses only the base UV set and skin weights.
		for channel in range(Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_CUSTOM3+1): arrays[channel]=null
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bounds := source.get_aabb()
		var shut := vertices.duplicate()
		var glance := vertices.duplicate()
		var eye_height := bounds.get_center().y
		for i in range(vertices.size()):
			var point := vertices[i]
			# Narrow the stylized eye opening, retaining the imported skin and eye texture.
			point.y=lerpf(eye_height,point.y,0.89)
			vertices[i]=point
			shut[i]=Vector3(point.x,lerpf(eye_height,point.y,0.04),point.z-0.008)
			glance[i]=point+Vector3(0.002,0.0004,-0.0008)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		var blink_shape := _eye_shape(arrays,shut)
		var glance_shape := _eye_shape(arrays,glance)
		var animated := ArrayMesh.new()
		animated.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
		animated.add_blend_shape(&"Blink")
		animated.add_blend_shape(&"Glance")
		var flags := source.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		animated.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[blink_shape,glance_shape],{},flags)
		animated.surface_set_material(0,source.surface_get_material(0))
		eye_mesh_cache[model_index]=animated
	mesh.mesh=eye_mesh_cache[model_index]
	eyes=mesh
	blink_in=randf_range(1.3,3.7)
	glance_amount=0.0
	blink_elapsed=-1.0
	set_process(true)

func _eye_shape(base_arrays: Array, vertices: PackedVector3Array) -> Array:
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX]=vertices
	shape[Mesh.ARRAY_NORMAL]=base_arrays[Mesh.ARRAY_NORMAL]
	shape[Mesh.ARRAY_TANGENT]=base_arrays[Mesh.ARRAY_TANGENT]
	return shape

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	var camera := get_viewport().get_camera_3d()
	if camera!=null and global_position.distance_squared_to(camera.global_position)>196.0: return
	blink_in-=delta
	if blink_in<=0.0:
		blink_elapsed=0.0
		blink_in=randf_range(2.5,5.0)
		glance_amount=randf_range(0.0,1.0)
	if blink_elapsed<0.0: return
	blink_elapsed+=delta
	var lid := clampf(minf(blink_elapsed/0.060,(0.17-blink_elapsed)/0.11),0.0,1.0)
	eyes.set_blend_shape_value(0,lid)
	eyes.set_blend_shape_value(1,glance_amount*(1.0-lid))
	if blink_elapsed>=0.17: blink_elapsed=-1.0
