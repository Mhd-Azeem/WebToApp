extends RefCounted
static var traffic_templates := {}

static func traffic_model(parent: Node3D,color: Color,kind := "sedan") -> Node3D:
	if traffic_templates.has(kind):
		var copy := traffic_templates[kind].instantiate() as Node3D
		parent.add_child(copy)
		var paint := G.material("",color)
		paint.metallic=0.65
		paint.roughness=0.25
		for node in copy.find_children("*","MeshInstance3D",true,false):
			if node.has_meta("body_paint"): node.material_override=paint
		return copy
	var compact := kind in ["motorcycle","tuk-tuk"]
	var model := small_vehicle(parent,color,kind) if compact else build(parent,color,kind)
	for x in ([] if compact else [-0.94,0.94]):
		for z in [-1.3,1.3]:
			var wheel_root := Node3D.new()
			model.add_child(wheel_root)
			wheel_root.position=Vector3(x,0.45,z)
			wheel(wheel_root,x)
	merge_static(model)
	for node in model.find_children("*","",true,false): node.owner=model
	var template := PackedScene.new()
	template.pack(model)
	traffic_templates[kind]=template
	return model

static func merge_static(root: Node3D) -> void:
	# Traffic shares the detailed coupe without hundreds of separate draw calls.
	var groups := {}
	for n in root.find_children("*","MeshInstance3D",true,false):
		var node := n as MeshInstance3D
		var mat := node.material_override
		var key := mat.get_instance_id()
		if not groups.has(key): groups[key]=[]
		groups[key].append(node)
	for key in groups:
		var nodes: Array=groups[key]
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(nodes[0].material_override)
		for n in nodes:
			var node := n as MeshInstance3D
			var transform := root.global_transform.affine_inverse()*node.global_transform
			for surface in range(node.mesh.get_surface_count()):
				var arrays := node.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
				var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
				var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
				for index in range(indices.size() if not indices.is_empty() else vertices.size()):
					var v := indices[index] if not indices.is_empty() else index
					builder.set_normal((transform.basis*normals[v]).normalized())
					builder.set_uv(uv[v] if uv.size()>v else Vector2.ZERO)
					builder.add_vertex(transform*vertices[v])
			node.free()
		builder.index()
		var merged := MeshInstance3D.new()
		merged.mesh=builder.commit()
		# SurfaceTool retains the material after the source nodes are freed.
		if merged.mesh.surface_get_material(0)==root.get_meta("paint_material"):
			merged.set_meta("body_paint",true)
		merged.visibility_range_end=180
		root.add_child(merged)
# Shared original coupe artwork for player and traffic.
const G = preload("res://scripts/geometry.gd")
static func build(parent: Node3D, color: Color,kind := "sedan") -> Node3D:
	var visual := Node3D.new()
	parent.add_child(visual)
	# Original performance-coupe geometry: long sculpted hood, sloped glass,
	# broad haunches, rear diffuser, spoiler, split grille and detailed alloy wheels.
	var paint := G.material("",color)
	paint.clearcoat_enabled=true
	paint.clearcoat=0.56
	paint.clearcoat_roughness=0.25
	visual.set_meta("paint_material",paint)
	paint.metallic=0.65
	paint.roughness=0.25
	var trim := G.material("",Color(0.025,0.035,0.045))
	var chrome := G.material("",Color(0.53,0.60,0.66))
	chrome.metallic=0.85
	chrome.roughness=0.27
	if kind == "truck":
		_box_truck(visual, paint, trim, chrome)
		return visual
	var shell := G.profile_mesh(visual,[[-2.17,0.79,0.48,0.75],[-1.98,0.98,0.47,0.96],[-1.40,1.0,0.44,1.02],[-0.70,0.94,0.46,1.04],[0.5,0.94,0.46,1.03],[1.20,1.0,0.44,0.98],[1.85,0.93,0.47,0.85],[2.22,0.82,0.49,0.77]],paint)
	shell.set_meta("crumple_skin",true)
	var glass := G.material("",Color(0.055,0.10,0.135))
	glass.metallic=0.2
	glass.roughness=0.16
	if kind == "motorcycle":
		visual.scale = Vector3(0.31,0.69,0.48)
	elif kind == "tuk-tuk":
		visual.scale = Vector3(0.69,1.08,0.58)
	var height := 1.44
	var rear := -0.86
	if kind=="hatchback": rear=-1.65
	elif kind=="suv": height=1.78; rear=-1.65
	elif kind=="taxi": height=1.54; rear=-1.03
	elif kind=="pickup": height=1.65; rear=-0.70
	elif kind=="estate": height=1.60; rear=-1.69
	elif kind=="van": height=2.02; rear=-1.90
	elif kind=="bus": height=2.25; rear=-1.95
	elif kind=="motorcycle": height=1.18; rear=-0.15
	elif kind=="tuk-tuk": height=1.74; rear=-1.90
	var window_tail := -1.03 if kind=="pickup" else -2.0
	G.profile_mesh(visual,[[window_tail,0.81,1.0,1.08],[rear,0.70,1.01,height],[0.10,0.71,1.01,height],[0.99,0.83,1.0,1.08]],glass)
	G.profile_mesh(visual,[[rear,0.69,height-0.03,height+0.03],[rear+0.15,0.70,height-0.02,height+0.04],[0.10,0.70,height-0.02,height+0.04],[0.18,0.68,height-0.03,height+0.03]],paint)
	for z in [rear+0.12,-0.50,0.12]:
		for side in [-1,1]:
			G.box(visual,Vector3(side*0.71,(height+1.01)*0.5,z),Vector3(0.045,height-1.0,0.055),paint)
	if kind in ["van","bus"]:
		G.profile_mesh(visual,[[-2.12,0.82,0.9,height],[-1.94,0.82,0.9,height]],paint)
		for side in [-1,1]:
			G.box(visual,Vector3(side*0.75,1.4,-2.14),Vector3(0.10,0.40,0.04),G.material("",Color(0.7,0.025,0.03)))
	if kind=="bus": visual.scale=Vector3(1.15,1.10,1.45)
	var panel_gap := G.material("",Color("#303638"))
	var bumper_mesh := G.material("",Color("#363e41"))
	var lamp_glass := G.material("",Color("#859eaa"))
	lamp_glass.roughness=0.19
	lamp_glass.metallic=0.25
	var rubber := G.material("", Color("#23272b"))
	var reflector := G.material("", Color("#9c2730"))
	for side in [-1.0, 1.0]:
		G.box(visual,Vector3(side*0.986,0.78,0.56),Vector3(0.023,0.31,0.027),panel_gap)
		G.box(visual,Vector3(side*0.984,0.76,-0.83),Vector3(0.023,0.24,0.028),panel_gap)
		G.box(visual,Vector3(side*0.84,0.724,2.154),Vector3(0.17,0.07,0.055),bumper_mesh)
		G.box(visual,Vector3(side*0.66,0.793,2.181),Vector3(0.33,0.037,0.027),lamp_glass)
		# The body surface still carries the silhouette; these parts follow its edges.
		G.box(visual, Vector3(side * 0.89, 0.97, -0.43), Vector3(0.035, 0.035, 0.37), chrome)
		G.box(visual, Vector3(side * 0.88, 0.68, -0.75), Vector3(0.04, 0.32, 0.03), rubber)
		G.box(visual, Vector3(side * 0.69, 0.55, -2.166), Vector3(0.27, 0.06, 0.04), reflector)
		G.box(visual, Vector3(side * 0.34, 1.055, 1.16), Vector3(0.53, 0.028, 0.07), rubber)
		G.box(visual, Vector3(side * 0.90, 0.74, 1.55), Vector3(0.027, 0.07, 0.18), G.material("", Color("#b57535")))

	for side in [-1.0,1.0]:
		G.box(visual,Vector3(side*0.94,0.51,-0.1),Vector3(0.12,0.09,2.65),trim)
		G.box(visual,Vector3(side*0.83,1.24,-0.60),Vector3(0.055,0.43,0.08),paint)
		G.box(visual,Vector3(side*0.89,1.05,0),Vector3(0.045,0.05,2),chrome)
		G.box(visual,Vector3(side*1.04,1.05,0.63),Vector3(0.26,0.13,0.21),paint)
		G.box(visual,Vector3(side*0.965,0.99,-0.28),Vector3(0.035,0.035,0.17),chrome)
		# Paired slim LED headlights and sculpted front intake / split grille.
		G.box(visual,Vector3(side*0.65,0.81,2.12),Vector3(0.46,0.10,0.10),trim)
		var led := G.material("",Color(0.84,0.93,1))
		led.emission_enabled=true
		led.emission=Color(0.40,0.59,0.78)
		G.box(visual,Vector3(side*0.65,0.83,2.18),Vector3(0.42,0.022,0.022),led)
		G.box(visual,Vector3(side*0.21,0.66,2.21),Vector3(0.32,0.25,0.032),trim)
		for bar in range(4): G.box(visual,Vector3(side*0.21-0.10+bar*0.065,0.66,2.24),Vector3(0.014,0.21,0.018),chrome)
		G.box(visual,Vector3(side*0.69,0.53,2.11),Vector3(0.27,0.13,0.08),trim)
		# Continuous rear-light sections, diffuser and four exhaust tips.
		G.box(visual,Vector3(side*0.65,0.86,-2.06),Vector3(0.50,0.09,0.06),G.material("",Color(0.72,0.025,0.035)))
		for offset in [-0.07,0.07]:
			var exhaust := MeshInstance3D.new()
			var pipe := CylinderMesh.new()
			pipe.top_radius=0.06
			pipe.bottom_radius=0.06
			pipe.height=0.16
			pipe.radial_segments=12
			exhaust.mesh=pipe
			exhaust.position=Vector3(side*0.68+offset,0.43,-2.14)
			exhaust.rotation.x=PI/2
			exhaust.material_override=chrome
			visual.add_child(exhaust)
	G.box(visual,Vector3(0,0.43,-2.10),Vector3(1.45,0.11,0.24),trim)
	for x in [-0.55,-0.25,0.25,0.55]: G.box(visual,Vector3(x,0.41,-2.17),Vector3(0.035,0.15,0.23),trim)
	G.box(visual,Vector3(0,0.46,2.15),Vector3(1.62,0.06,0.28),trim)
	G.box(visual,Vector3(0,0.69,-2.20),Vector3(0.42,0.13,0.025),G.material("",Color(0.9,0.93,0.94)))
	var plate := G.label(visual,"AZ 003",Vector3(0,0.70,-2.225),12)
	plate.pixel_size=0.006
	plate.rotation.y=PI
	plate.modulate=Color(0.05,0.08,0.11)
	match kind:
		"suv":
			for side in [-1.0,1.0]:
				G.box(visual,Vector3(side*0.58,height+0.10,-0.74),Vector3(0.07,0.10,1.80),trim)
				G.box(visual,Vector3(side*0.98,0.59,-0.20),Vector3(0.13,0.17,2.62),trim)
			G.box(visual,Vector3(0,0.49,-2.19),Vector3(1.38,0.13,0.20),chrome)
		"hatchback":
			G.box(visual,Vector3(0,height-0.04,rear-0.09),Vector3(1.32,0.06,0.22),paint)
		"taxi":
			var taxi_sign := G.material("",Color("#f4bd49"))
			G.box(visual,Vector3(0,height+0.12,-0.27),Vector3(0.48,0.17,0.26),taxi_sign)
			for side in [-1.0,1.0]:
				for block in range(7):
					G.box(visual,Vector3(side*0.97,0.89,-0.63+block*0.16),Vector3(0.026,0.07,0.15),taxi_sign if block%2==0 else trim)
		"pickup":
			G.box(visual,Vector3(0,1.04,-1.57),Vector3(1.45,0.07,0.98),trim)
			G.box(visual,Vector3(0,1.13,-2.05),Vector3(1.74,0.18,0.11),paint)
			for side in [-1.0,1.0]:
				G.box(visual,Vector3(side*0.82,1.13,-1.52),Vector3(0.12,0.18,1.18),paint)
		"estate":
			for side in [-1.0,1.0]:
				G.box(visual,Vector3(side*0.54,height+0.10,-0.75),Vector3(0.07,0.10,1.55),trim)
			G.box(visual,Vector3(0,height-0.02,-1.62),Vector3(1.38,0.055,0.23),paint)
		"sedan":
			G.box(visual,Vector3(0,1.10,-1.87),Vector3(1.76,0.06,0.30),paint)
			for x in [-0.55,0.55]: G.box(visual,Vector3(x,1.02,-1.87),Vector3(0.06,0.15,0.12),trim)
	# VehicleBody3D forward is local +Z. Driver sits on local -X (right).
	G.box(visual,Vector3(-0.42,1.15,0.6),Vector3(0.28,0.08,0.28),G.material("",Color(0.05,0.05,0.05)))

	return visual

static func _box_truck(root: Node3D, paint: Material, trim: Material, metal: Material) -> void:
	var cargo := G.material("", Color("#c5c9c7"))
	var glass := G.material("", Color("#334958"))
	G.box(root, Vector3(0,0.56,0), Vector3(1.66,0.25,5.1), trim)
	G.box(root, Vector3(0,1.66,-0.9), Vector3(2.0,1.84,3.40), cargo)
	G.box(root, Vector3(0,1.13,1.70), Vector3(1.92,0.91,1.68), paint)
	G.profile_mesh(root, [[0.90,0.94,1.55,2.32],[1.84,0.94,1.55,2.32],[2.45,0.88,1.55,1.84]], glass)
	G.box(root, Vector3(0,2.34,1.38), Vector3(1.87,0.10,1.04), paint)
	G.box(root, Vector3(0,0.76,2.56), Vector3(1.95,0.22,0.14), trim)
	G.box(root, Vector3(0,1.12,2.55), Vector3(0.90,0.26,0.06), trim)
	G.box(root, Vector3(0, 1.67, -2.615), Vector3(0.025, 1.72, 0.026), trim)
	G.box(root, Vector3(0, 0.60, -2.67), Vector3(1.91, 0.15, 0.19), trim)
	G.box(root, Vector3(0, 0.78, -2.67), Vector3(0.40, 0.12, 0.04), metal)
	for side in [-1.0, 1.0]:
		for y in [1.04, 2.28]:
			G.box(root, Vector3(side * 0.84, y, -2.64), Vector3(0.24, 0.09, 0.07), metal)
		G.box(root, Vector3(side * 0.39, 1.29, -2.66), Vector3(0.21, 0.045, 0.06), trim)
		G.box(root, Vector3(side * 0.81, 0.79, -2.66), Vector3(0.09, 0.09, 0.03), G.material("", Color("#db8d28")))

	for side in [-1,1]:
		G.box(root, Vector3(side*0.72,1.17,2.56), Vector3(0.33,0.19,0.07), cargo)
		G.box(root, Vector3(side*1.02,1.86,1.94), Vector3(0.16,0.25,0.14), trim)
		G.box(root, Vector3(side*0.38,1.63,-2.62), Vector3(0.04,1.62,0.05), metal)
		G.box(root, Vector3(side*0.79,0.79,-2.62), Vector3(0.29,0.13,0.06), G.material("",Color("#a72722")))
		for z in [-2.48,-1.72,-0.96,-0.20,0.66]:
			G.box(root, Vector3(side*1.01,1.66,z), Vector3(0.04,1.83,0.045), metal)

static func wheel(w: Node3D,x: float) -> void:
	var trim := G.material("",Color(0.025,0.035,0.045))
	var chrome := G.material("",Color(0.53,0.60,0.66))
	var tire := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius=0.34
	cylinder.bottom_radius=0.34
	cylinder.height=0.22
	cylinder.radial_segments=16
	tire.mesh=cylinder
	tire.rotation.z=PI/2
	tire.material_override=G.material("",Color(0.03,0.035,0.038))
	w.add_child(tire)
	var rim := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius=0.245
	disc.bottom_radius=0.245
	disc.height=0.235
	disc.radial_segments=16
	rim.mesh=disc
	rim.rotation.z=PI/2
	rim.material_override=trim
	w.add_child(rim)
	for spoke in range(5):
		var angle := spoke*TAU/5.0
		var arm := G.box(w,Vector3(signf(x)*0.128,sin(angle)*0.12,cos(angle)*0.12),Vector3(0.025,0.035,0.22),chrome)
		arm.rotation.x=-angle
	var hub := G.box(w,Vector3(signf(x)*0.143,0,0),Vector3(0.03,0.07,0.07),chrome)
	hub.rotation.x=PI/4


static func small_vehicle(parent: Node3D, color: Color, kind: String) -> Node3D:
	var model := Node3D.new()
	parent.add_child(model)
	var paint := G.material("",color)
	model.set_meta("paint_material",paint)
	var trim := G.material("",Color(0.07,0.09,0.10))
	var tuk := kind=="tuk-tuk"
	var rim := G.material("",Color(0.55,0.60,0.61))
	var tires := [Vector3(0,0.4,0.82)]
	if tuk:
		tires.append_array([Vector3(-0.52,0.4,-0.70),Vector3(0.52,0.4,-0.70)])
		G.box(model,Vector3(0,0.56,-0.18),Vector3(1.25,0.29,1.74),paint)
		G.box(model,Vector3(0,1.75,-0.18),Vector3(1.31,0.15,1.81),trim)
		G.box(model,Vector3(0,0.95,-0.76),Vector3(1.22,0.65,0.15),paint)
		for side in [-0.56,0.56]:
			for z in [-0.92,0.57]: G.box(model,Vector3(side,1.25,z),Vector3(0.055,1.0,0.055),rim)
	else:
		tires.append(Vector3(0,0.4,-0.84))
		G.box(model,Vector3(0,0.73,0.16),Vector3(0.37,0.38,0.72),paint)
		G.box(model,Vector3(0,0.91,-0.39),Vector3(0.37,0.15,0.66),trim)
	G.box(model,Vector3(0,0.80,0.69),Vector3(0.13,0.85,0.12),rim).rotation.x=-0.18
	G.box(model,Vector3(0,1.16,0.62),Vector3(0.62,0.06,0.085),trim)
	G.box(model,Vector3(0,0.99,0.84),Vector3(0.24,0.16,0.08),G.material("",Color(0.92,0.90,0.75)))
	for pos: Vector3 in tires:
		var tire := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius=0.30
		disc.bottom_radius=0.30
		disc.height=0.16
		disc.radial_segments=12
		tire.mesh=disc
		tire.position=pos
		tire.rotation.z=PI/2
		tire.material_override=trim
		model.add_child(tire)
	return model
