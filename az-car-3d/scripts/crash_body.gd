extends RefCounted

var surface: MeshInstance3D
var original: ArrayMesh
var hits: Array[Vector4] = []

func _init(model: Node3D) -> void:
	for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if node.has_meta("crumple_skin") or node.has_meta("body_paint"):
			surface=node
			original=node.mesh as ArrayMesh
			break

func dent(world_point: Vector3, severity: float) -> void:
	if not is_instance_valid(surface) or original==null: return
	var point := surface.to_local(world_point)
	var bounds := original.get_aabb()
	point=point.clamp(bounds.position,bounds.end)
	for i in range(hits.size()):
		var hit := hits[i]
		if Vector3(hit.x,hit.y,hit.z).distance_to(point)<0.48:
			hits[i].w=minf(0.36,hit.w+severity)
			_rebuild()
			return
	if hits.size()>=8: hits.pop_front()
	hits.append(Vector4(point.x,point.y,point.z,minf(0.36,severity)))
	_rebuild()

func reset() -> void:
	if is_instance_valid(surface) and original!=null: surface.mesh=original
	hits.clear()

func _rebuild() -> void:
	var mesh := ArrayMesh.new()
	var center := original.get_aabb().get_center()
	for index in range(original.get_surface_count()):
		var arrays := original.surface_get_arrays(index)
		var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		for i in range(points.size()):
			var displacement := Vector3.ZERO
			for hit in hits:
				var location := Vector3(hit.x,hit.y,hit.z)
				var inward := (center-location)*Vector3(1.0,0.28,1.0)
				var weight := 1.0-smoothstep(0.0,0.85,points[i].distance_to(location))
				displacement+=inward.normalized()*hit.w*weight
			points[i]+=displacement.limit_length(0.38)
		arrays[Mesh.ARRAY_VERTEX]=points
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(index,original.surface_get_material(index))
	surface.mesh=mesh
