extends Node3D
# Original procedural Colombo-inspired city blocks. No external assets or runtime downloads.
const G = preload("res://scripts/geometry.gd")
const COLUMNS := [-56.0, -40.0, 40.0, 56.0]
const CROSS_ROADS := [320.0, 640.0, 960.0]
var building_count := 0
var batches: Dictionary = {}
var cube := BoxMesh.new()
var rng := RandomNumberGenerator.new()

static func reserved_plot(x: float, z: float) -> bool:
	# Keep terrain level and trees out of the new interior city parcels.
	return absf(x) >= 28.0 and absf(x) <= 68.0 and absf(z) >= 220.0 and absf(z) <= 940.0

static func valid_row(z: float) -> bool:
	for cross in CROSS_ROADS:
		if absf(absf(z) - cross) < 25.0:
			return false
	return true

func _ready() -> void:
	rng.seed = 20261219
	cube.size = Vector3.ONE
	var glass := G.material("", Color(0.19, 0.30, 0.35))
	glass.roughness = 0.28
	glass.metallic = 0.18
	var blue_glass := G.material("", Color(0.29, 0.43, 0.51))
	blue_glass.roughness = 0.32
	var cream := G.material("", Color(0.75, 0.70, 0.58))
	var stone := G.material("", Color(0.55, 0.56, 0.53))
	var trim := G.material("", Color(0.85, 0.85, 0.80))
	var dark := G.material("", Color(0.21, 0.24, 0.25))
	var warm := G.material("", Color(0.65, 0.43, 0.33))
	var roof := G.material("concrete", Color(0.76, 0.77, 0.73))
	for direction in [-1.0, 1.0]:
		for row in range(240, 921, 32):
			var z: float = float(row) * direction
			if not valid_row(z):
				continue
			for x in COLUMNS:
				var kind: int = building_count % 4
				var floors := rng.randi_range(3, 6)
				if kind == 1:
					floors = rng.randi_range(7, 12)
				elif kind == 2:
					floors = rng.randi_range(4, 8)
				elif kind == 3:
					floors = rng.randi_range(2, 4)
				var wall: Material = [cream, stone, trim, warm][kind]
				_build(Vector3(x, 0, z), floors, kind, wall, glass if kind != 1 else blue_glass, trim, dark, roof)
				building_count += 1
	_flush()

func _build(p: Vector3, floors: int, kind: int, wall: Material, glass: Material, trim: Material, dark: Material, roof: Material) -> void:
	var w := rng.randf_range(9.2, 11.0)
	var d := rng.randf_range(14.0, 18.0)
	var h := float(floors) * 3.2
	# One simple physics shape per building, separate from decorative geometry.
	var body := StaticBody3D.new()
	body.position = p + Vector3(0, h * 0.5, 0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(w, h, d)
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	_part(p + Vector3(0, -0.12, 0), Vector3(w + 1.2, 0.30, d + 1.4), roof)
	_part(p + Vector3(0, h * 0.5, 0), Vector3(w, h, d), wall)
	_part(p + Vector3(0, h + 0.18, 0), Vector3(w + 0.5, 0.36, d + 0.5), trim)
	# Roof parapets, mechanical housings and water tank silhouettes.
	for side in [-1.0, 1.0]:
		_part(p + Vector3(side * w * 0.5, h + 0.48, 0), Vector3(0.22, 0.60, d), trim)
		_part(p + Vector3(0, h + 0.48, side * d * 0.5), Vector3(w, 0.60, 0.22), trim)
	_part(p + Vector3(0, h + 0.9, -d * 0.22), Vector3(w * 0.30, 1.8, d * 0.23), dark)
	if kind == 1:
		_part(p + Vector3(0, h + 2.5, -d * 0.22), Vector3(0.18, 2.0, 0.18), dark)
	# Extruded glass, columns and ledges on all four facades. Each floor has
	# repeated fenestration; alternating setbacks and balconies break the silhouette.
	for floor_index in range(floors):
		var y := float(floor_index) * 3.2 + 1.65
		var band_h := 2.15 if kind == 1 or floor_index == 0 else 1.58
		for side in [-1.0, 1.0]:
			_part(p + Vector3(0, y, side * (d * 0.5 + 0.045)), Vector3(w * 0.80, band_h, 0.09), glass)
			_part(p + Vector3(side * (w * 0.5 + 0.045), y, 0), Vector3(0.09, band_h, d * 0.80), glass)
			for divider in [-0.25, 0.0, 0.25]:
				_part(p + Vector3(w * divider, y, side * (d * 0.5 + 0.12)), Vector3(0.12, band_h, 0.16), trim)
				_part(p + Vector3(side * (w * 0.5 + 0.12), y, d * divider), Vector3(0.16, band_h, 0.12), trim)
			if kind == 0 or kind == 2:
				if floor_index > 0:
					_part(p + Vector3(0, y - 1.1, side * (d * 0.5 + 0.42)), Vector3(w * 0.72, 0.16, 0.84), trim)
					_part(p + Vector3(0, y - 0.68, side * (d * 0.5 + 0.78)), Vector3(w * 0.72, 0.65, 0.10), dark)
			elif kind == 1:
				_part(p + Vector3(0, y - 1.30, side * (d * 0.5 + 0.12)), Vector3(w, 0.17, 0.24), trim)
	# Shop entrances, raised canopies and a restrained local streetscape.
	_part(p + Vector3(0, 1.15, d * 0.5 + 0.11), Vector3(1.8, 2.3, 0.16), dark)
	_part(p + Vector3(0, 3.03, d * 0.5 + 0.52), Vector3(w * 0.90, 0.23, 1.04), trim)
	if kind == 3:
		_part(p + Vector3(0, 3.55, d * 0.5 + 0.13), Vector3(w * 0.72, 0.65, 0.20), warm_sign())

func warm_sign() -> Material:
	return G.material("", Color(0.36, 0.14, 0.10))

func _part(p: Vector3, size: Vector3, material: Material) -> void:
	# A shared unit cube with scaled transforms avoids separate meshes per detail.
	# Partition by spatial cells so distant blocks are culled together.
	var key := "%s:%s:%s" % [floori(p.x / 96.0), floori(p.z / 96.0), material.get_instance_id()]
	if not batches.has(key):
		batches[key] = {"material": material, "transforms": []}
	batches[key]["transforms"].append(Transform3D(Basis.IDENTITY.scaled(size), p))

func _flush() -> void:
	for key in batches:
		var data: Dictionary = batches[key]
		var transforms: Array = data["transforms"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = cube
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = mm
		instance.material_override = data["material"]
		instance.visibility_range_end = 430.0
		add_child(instance)
	batches.clear()
