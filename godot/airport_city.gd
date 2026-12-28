extends Node3D
## Процедурный городской силуэт и атмосферные эффекты вокруг аэропорта.

var building_materials: Array[StandardMaterial3D] = []
var window_material: StandardMaterial3D

func _ready() -> void:
	_build_materials()
	_build_city_blocks()
	_build_airport_foreground()
	_build_atmosphere_particles()

func _noise_texture(base: Color, variation: Color) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	var gradient := Gradient.new()
	gradient.set_color(0, base)
	gradient.set_color(1, variation)
	var texture := NoiseTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.seamless = true
	texture.noise = noise
	texture.color_ramp = gradient
	return texture

func _surface_normal_texture(frequency: float, bump: float, seed_value: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = frequency
	noise.fractal_octaves = 3
	noise.seed = seed_value
	var texture := NoiseTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.seamless = true
	texture.noise = noise
	texture.as_normal_map = true
	texture.bump_strength = bump
	return texture

func _roughness_texture(frequency: float, low: float, high: float, seed_value: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = frequency
	noise.fractal_octaves = 3
	noise.seed = seed_value
	var ramp := Gradient.new()
	ramp.set_color(0, Color(low, low, low))
	ramp.set_color(1, Color(high, high, high))
	var texture := NoiseTexture2D.new()
	texture.width = 128
	texture.height = 128
	texture.seamless = true
	texture.noise = noise
	texture.color_ramp = ramp
	return texture

func _build_materials() -> void:
	var facade_normal := _surface_normal_texture(0.075, 0.22, 240128)
	var facade_roughness := _roughness_texture(0.045, 0.68, 0.94, 240129)
	var palettes := [
		[Color(0.24, 0.30, 0.36), Color(0.48, 0.55, 0.61)],
		[Color(0.34, 0.29, 0.25), Color(0.68, 0.59, 0.48)],
		[Color(0.18, 0.27, 0.34), Color(0.36, 0.49, 0.58)],
		[Color(0.34, 0.38, 0.39), Color(0.62, 0.66, 0.62)]
	]
	for palette in palettes:
		var material := StandardMaterial3D.new()
		material.albedo_texture = _noise_texture(palette[0], palette[1])
		material.normal_enabled = true
		material.normal_texture = facade_normal
		material.normal_scale = 0.28
		material.roughness_texture = facade_roughness
		material.roughness = 0.78
		material.metallic = 0.12
		material.metallic_specular = 0.42
		building_materials.append(material)
	window_material = StandardMaterial3D.new()
	window_material.albedo_color = Color(0.055, 0.14, 0.20, 0.82)
	window_material.metallic = 0.32
	window_material.roughness = 0.22
	window_material.emission_enabled = true
	window_material.emission = Color(0.035, 0.075, 0.09)
	window_material.emission_energy_multiplier = 0.35

func _add_box(size: Vector3, position_: Vector3, material: Material, shadow := true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position_
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

func _build_city_blocks() -> void:
	var rng := RandomNumberGenerator.new()
	var front_window_transforms: Array[Transform3D] = []
	var side_window_transforms: Array[Transform3D] = []
	for row in range(3):
		for column in range(17):
			var x := -154.0 + float(column) * 19.0
			var z := -94.0 - float(row) * 28.0
			if absf(x) < 52.0 and row == 0:
				continue
			rng.seed = 240128 + row * 101 + column * 17
			var width := rng.randf_range(9.0, 15.0)
			var depth := rng.randf_range(8.0, 13.0)
			var floors := rng.randi_range(2, 8)
			var height := float(floors) * rng.randf_range(2.8, 3.5)
			var center := Vector3(x + rng.randf_range(-3.0, 3.0), height * 0.5, z + rng.randf_range(-4.0, 4.0))
			var material := building_materials[rng.randi_range(0, building_materials.size() - 1)]
			_add_box(Vector3(width, height, depth), center, material)
			_add_building_architecture_details(center, width, height, depth, floors, material, rng)
			if floors >= 5:
				_add_box(Vector3(width * 0.48, rng.randf_range(1.0, 2.2), depth * 0.55), center + Vector3(0.0, height * 0.5 + 0.8, 0.0), material, false)
			for floor_index in range(mini(floors, 6)):
				var y := 1.7 + float(floor_index) * (height / float(floors))
				for window_index in range(3):
					var wx := -width * 0.32 + float(window_index) * width * 0.32
					front_window_transforms.append(Transform3D(Basis.IDENTITY, center + Vector3(wx, y - height * 0.5, -depth * 0.5 - 0.05)))
					front_window_transforms.append(Transform3D(Basis.IDENTITY, center + Vector3(wx, y - height * 0.5, depth * 0.5 + 0.05)))
				side_window_transforms.append(Transform3D(Basis.IDENTITY, center + Vector3(width * 0.5 + 0.05, y - height * 0.5, 0.0)))
	_add_window_multimesh(front_window_transforms, Vector3(1.15, 1.25, 0.08), "CityFacadeWindows")
	_add_window_multimesh(side_window_transforms, Vector3(0.08, 1.15, 1.25), "CitySideWindows")

func _add_window_multimesh(transforms: Array[Transform3D], size: Vector3, node_name: String) -> void:
	if transforms.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = size
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for index in range(transforms.size()):
		multi.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multi
	instance.material_override = window_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _add_building_architecture_details(center: Vector3, width: float, height: float, depth: float, floors: int, wall: Material, rng: RandomNumberGenerator) -> void:
	# Тонкие фасадные пояса и угловые пилоны разбивают большие однотонные поверхности.
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.66, 0.69, 0.70)
	trim.roughness = 0.72
	trim.metallic = 0.16
	var dark_trim := StandardMaterial3D.new()
	dark_trim.albedo_color = Color(0.12, 0.16, 0.19)
	dark_trim.roughness = 0.62
	dark_trim.metallic = 0.28
	var roof_y := center.y + height * 0.5
	_add_box(Vector3(width + 0.35, 0.22, depth + 0.35), Vector3(center.x, roof_y + 0.08, center.z), trim, false)
	for side in [-1.0, 1.0]:
		_add_box(Vector3(0.18, height * 0.88, 0.22), Vector3(center.x + side * (width * 0.5 - 0.12), center.y, center.z - depth * 0.5 - 0.12), trim, false)
	# Небольшие балконы встречаются не на каждом доме, чтобы кварталы не выглядели клонами.
	if floors >= 4 and rng.randf() > 0.38:
		var balcony_y := center.y - height * 0.5 + height * 0.62
		for balcony_index in range(2):
			var bx := center.x + (-1.0 if balcony_index == 0 else 1.0) * width * 0.22
			_add_box(Vector3(width * 0.34, 0.16, 0.85), Vector3(bx, balcony_y, center.z - depth * 0.5 - 0.48), dark_trim, false)
			_add_box(Vector3(width * 0.34, 0.52, 0.08), Vector3(bx, balcony_y + 0.28, center.z - depth * 0.5 - 0.88), trim, false)
	# На крышах — компактные вентиляционные короба, без тяжёлых дополнительных мешей.
	var roof_units := rng.randi_range(1, 2) if floors >= 4 else 1
	for unit_index in range(roof_units):
		var unit_size := Vector3(rng.randf_range(1.0, 1.8), rng.randf_range(0.55, 0.95), rng.randf_range(0.9, 1.5))
		var unit_x := center.x + rng.randf_range(-width * 0.25, width * 0.25)
		var unit_z := center.z + rng.randf_range(-depth * 0.22, depth * 0.22)
		_add_box(unit_size, Vector3(unit_x, roof_y + unit_size.y * 0.5 + 0.18, unit_z), dark_trim, false)
	# Цокольная полоса визуально связывает здание с тротуаром.
	_add_box(Vector3(width + 0.12, 0.32, depth + 0.12), Vector3(center.x, 0.20, center.z), dark_trim, false)


func _build_airport_foreground() -> void:
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.13, 0.22, 0.17)
	green.roughness = 1.0
	var road := StandardMaterial3D.new()
	road.albedo_texture = _noise_texture(Color(0.055, 0.065, 0.075), Color(0.12, 0.13, 0.14))
	road.normal_enabled = true
	road.normal_texture = _surface_normal_texture(0.13, 0.18, 240130)
	road.normal_scale = 0.22
	road.roughness_texture = _roughness_texture(0.07, 0.86, 0.99, 240131)
	road.roughness = 0.94
	var sidewalk := StandardMaterial3D.new()
	sidewalk.albedo_texture = _noise_texture(Color(0.38, 0.39, 0.37), Color(0.57, 0.55, 0.49))
	sidewalk.normal_enabled = true
	sidewalk.normal_texture = _surface_normal_texture(0.19, 0.12, 240132)
	sidewalk.normal_scale = 0.16
	sidewalk.roughness_texture = _roughness_texture(0.09, 0.82, 0.98, 240133)
	sidewalk.roughness = 0.92
	var curb := StandardMaterial3D.new()
	curb.albedo_color = Color(0.62, 0.63, 0.60)
	curb.roughness = 0.88
	var marking := StandardMaterial3D.new()
	marking.albedo_color = Color(0.91, 0.86, 0.68)
	marking.roughness = 0.8
	_add_box(Vector3(330.0, 0.2, 92.0), Vector3(0.0, -0.32, -154.0), green, false)
	_add_box(Vector3(330.0, 0.16, 12.0), Vector3(0.0, -0.20, -137.0), road, false)
	# Пешеходные тротуары и бордюры по обеим сторонам городской дороги.
	for side in [-1.0, 1.0]:
		_add_box(Vector3(330.0, 0.22, 4.8), Vector3(0.0, -0.12, -128.6 + side * 0.0), sidewalk, false)
		_add_box(Vector3(330.0, 0.22, 4.8), Vector3(0.0, -0.12, -145.4), sidewalk, false)
		_add_box(Vector3(330.0, 0.32, 0.28), Vector3(0.0, -0.02, -131.0), curb, false)
		_add_box(Vector3(330.0, 0.32, 0.28), Vector3(0.0, -0.02, -143.0), curb, false)
	# Небольшие бетонные плиты и брусчатка собираются одним MultiMesh для мобильного рендера.
	_add_paving_multimesh()
	for index in range(22):
		var x := -150.0 + float(index) * 14.0
		_add_box(Vector3(5.0, 0.025, 0.18), Vector3(x, -0.10, -137.0), marking, false)
	# Парковочные карманы и разметка рядом с тротуаром.
	for index in range(10):
		var x := -126.0 + float(index) * 28.0
		_add_box(Vector3(0.16, 0.025, 5.2), Vector3(x, -0.055, -124.0), marking, false)
	# Пешеходные переходы и короткие поперечные улицы формируют читаемые квартальные связи.
	for crossing_x in [-88.0, 0.0, 88.0]:
		for stripe in range(8):
			_add_box(Vector3(1.0, 0.035, 0.52), Vector3(crossing_x - 3.5 + float(stripe), -0.075, -137.0), marking, false)
		_add_box(Vector3(10.0, 0.12, 12.0), Vector3(crossing_x, -0.17, -137.0), road, false)
	# Тротуарные островки, газоны и невысокие ограждения у переходов.
	for island_x in [-44.0, 44.0]:
		_add_box(Vector3(8.0, 0.24, 2.2), Vector3(island_x, -0.02, -137.0), green, false)
		_add_box(Vector3(0.16, 0.9, 0.16), Vector3(island_x - 2.8, 0.42, -137.0), curb, false)
		_add_box(Vector3(0.16, 0.9, 0.16), Vector3(island_x + 2.8, 0.42, -137.0), curb, false)
		_add_box(Vector3(5.6, 0.12, 0.12), Vector3(island_x, 0.78, -137.0), curb, false)
	# Светофоры — геометрические модели без логотипов и сторонних брендированных элементов.
	_add_city_traffic_lights()
	# Настоящие низкополигональные деревья из проекта, повторно используем один импортированный ресурс.
	_add_city_trees()
	_add_city_street_furniture()
	_add_city_vehicles()
	_add_city_signage_and_bus_stops()

func _add_paving_multimesh() -> void:
	var tile_mesh := BoxMesh.new()
	tile_mesh.size = Vector3(1.35, 0.12, 0.62)
	var tile_material := StandardMaterial3D.new()
	tile_material.albedo_color = Color(0.48, 0.49, 0.47)
	tile_material.roughness = 0.96
	tile_mesh.material = tile_material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = tile_mesh
	var count := 0
	for side in [-1.0, 1.0]:
		for row in range(3):
			for column in range(112):
				count += 1
	multi.instance_count = count
	var instance_index := 0
	for side in [-1.0, 1.0]:
		for row in range(3):
			for column in range(112):
				var x := -166.0 + float(column) * 2.98 + (0.72 if row % 2 == 1 else 0.0)
				var z := -128.6 + float(row) * 0.72 if side < 0.0 else -145.4 + float(row) * 0.72
				var transform := Transform3D(Basis.IDENTITY, Vector3(x, -0.015, z))
				multi.set_instance_transform(instance_index, transform)
				instance_index += 1
	var paving := MultiMeshInstance3D.new()
	paving.name = "CityCobblestonePaving"
	paving.multimesh = multi
	paving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paving)

func _add_city_trees() -> void:
	var tree_resource := load("res://assets/props/small_pine.glb") as PackedScene
	if tree_resource == null:
		return
	for index in range(14):
		var tree := tree_resource.instantiate() as Node3D
		if tree == null:
			continue
		tree.name = "CityPine_%02d" % index
		var side := -1.0 if index % 2 == 0 else 1.0
		var x := -145.0 + float(index) * 22.0
		tree.position = Vector3(x, -0.18, -111.0 if side < 0.0 else -163.0)
		var scale_value := 0.72 + float(index % 4) * 0.10
		tree.scale = Vector3.ONE * scale_value
		add_child(tree)

func _add_city_street_furniture() -> void:
	var bin_body := StandardMaterial3D.new()
	bin_body.albedo_color = Color(0.12, 0.25, 0.20)
	bin_body.roughness = 0.82
	var bin_lid := StandardMaterial3D.new()
	bin_lid.albedo_color = Color(0.08, 0.10, 0.11)
	bin_lid.metallic = 0.22
	bin_lid.roughness = 0.58
	var lamp_material := StandardMaterial3D.new()
	lamp_material.albedo_color = Color(0.18, 0.20, 0.22)
	lamp_material.metallic = 0.72
	lamp_material.roughness = 0.38
	var lamp_glow := StandardMaterial3D.new()
	lamp_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_glow.emission_enabled = true
	lamp_glow.emission = Color(1.0, 0.78, 0.48)
	lamp_glow.emission_energy_multiplier = 1.4
	for index in range(10):
		var x := -135.0 + float(index) * 30.0
		var bin_position := Vector3(x, 0.0, -126.2)
		_add_box(Vector3(0.72, 1.0, 0.66), bin_position + Vector3(0.0, 0.5, 0.0), bin_body, false)
		_add_box(Vector3(0.82, 0.12, 0.74), bin_position + Vector3(0.0, 1.05, 0.0), bin_lid, false)
		_add_box(Vector3(0.28, 0.04, 0.12), bin_position + Vector3(0.0, 0.88, -0.36), bin_lid, false)
		_add_box(Vector3(0.22, 7.0, 0.22), Vector3(x + 7.0, 3.5, -130.5), lamp_material, false)
		_add_box(Vector3(1.4, 0.16, 0.42), Vector3(x + 7.55, 7.0, -130.5), lamp_material, false)
		_add_box(Vector3(0.55, 0.10, 0.28), Vector3(x + 7.55, 6.88, -130.5), lamp_glow, false)

func _add_city_traffic_lights() -> void:
	var pole := StandardMaterial3D.new()
	pole.albedo_color = Color(0.12, 0.14, 0.16)
	pole.metallic = 0.68
	pole.roughness = 0.42
	var housing := StandardMaterial3D.new()
	housing.albedo_color = Color(0.045, 0.052, 0.06)
	housing.roughness = 0.72
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.5, 0.035, 0.025)
	red.emission_enabled = true
	red.emission = Color(0.8, 0.035, 0.015)
	red.emission_energy_multiplier = 0.8
	var amber := StandardMaterial3D.new()
	amber.albedo_color = Color(0.62, 0.27, 0.025)
	amber.emission_enabled = true
	amber.emission = Color(0.9, 0.28, 0.02)
	amber.emission_energy_multiplier = 0.65
	var green_light := StandardMaterial3D.new()
	green_light.albedo_color = Color(0.025, 0.38, 0.12)
	green_light.emission_enabled = true
	green_light.emission = Color(0.02, 0.75, 0.12)
	green_light.emission_energy_multiplier = 0.75
	for index in range(3):
		var x := -88.0 + float(index) * 88.0
		_add_box(Vector3(0.18, 5.4, 0.18), Vector3(x + 6.0, 2.7, -130.2), pole, false)
		_add_box(Vector3(0.78, 1.9, 0.52), Vector3(x + 6.0, 5.0, -130.2), housing, false)
		_add_box(Vector3(0.34, 0.34, 0.08), Vector3(x + 6.0, 5.55, -129.91), red, false)
		_add_box(Vector3(0.34, 0.34, 0.08), Vector3(x + 6.0, 5.0, -129.91), amber, false)
		_add_box(Vector3(0.34, 0.34, 0.08), Vector3(x + 6.0, 4.45, -129.91), green_light, false)

func _add_city_vehicles() -> void:
	# Используем уже включённые в репозиторий лицензированные GLB-модели.
	var vehicle_paths := [
		"res://assets/ground_services/follow-me-car-b3c6a5.glb",
		"res://assets/ground_services/follow-me-car-b3c6a5.glb",
		"res://assets/ground_services/apron-passenger-bus-c46aef.glb"
	]
	var vehicle_positions := [
		Vector3(-112.0, 0.0, -137.0),
		Vector3(-72.0, 0.0, -137.0),
		Vector3(54.0, 0.0, -137.0)
	]
	for index in range(vehicle_paths.size()):
		var packed := load(vehicle_paths[index]) as PackedScene
		if packed == null:
			continue
		var vehicle := packed.instantiate() as Node3D
		if vehicle == null:
			continue
		vehicle.name = "CityRoadVehicle_%02d" % index
		vehicle.position = vehicle_positions[index]
		vehicle.rotation_degrees.y = 90.0
		vehicle.scale = Vector3.ONE * (0.82 if index == 0 else 0.92)
		add_child(vehicle)



func _add_city_signage_and_bus_stops() -> void:
	var post_material := StandardMaterial3D.new()
	post_material.albedo_color = Color(0.13, 0.16, 0.19)
	post_material.metallic = 0.62
	post_material.roughness = 0.48
	var sign_material := StandardMaterial3D.new()
	sign_material.albedo_color = Color(0.035, 0.19, 0.30)
	sign_material.metallic = 0.18
	sign_material.roughness = 0.52
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.48, 0.66, 0.72, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.18
	glass.metallic = 0.12
	var seat_material := StandardMaterial3D.new()
	seat_material.albedo_color = Color(0.18, 0.22, 0.25)
	seat_material.roughness = 0.76
	var sign_positions := [-88.0, 0.0, 88.0]
	for index in range(sign_positions.size()):
		var x: float = sign_positions[index] - 7.0
		_add_box(Vector3(0.16, 3.2, 0.16), Vector3(x, 1.6, -128.2), post_material, false)
		_add_box(Vector3(3.2, 1.05, 0.16), Vector3(x + 1.35, 2.95, -128.2), sign_material, false)
		var label := Label3D.new()
		label.text = "AIRPORT" if index == 1 else "CITY"
		label.font_size = 42
		label.pixel_size = 0.009
		label.modulate = Color(0.94, 0.97, 1.0)
		label.outline_size = 6
		label.position = Vector3(x + 1.35, 2.95, -128.08)
		add_child(label)
	# Небольшая остановка рядом с автобусной площадкой: стеклянные панели, крыша и скамья.
	var stop_x := 67.0
	var stop_z := -126.0
	_add_box(Vector3(7.2, 0.16, 2.5), Vector3(stop_x, 3.0, stop_z), post_material, false)
	for side in [-1.0, 1.0]:
		_add_box(Vector3(0.12, 2.8, 0.12), Vector3(stop_x + side * 3.45, 1.45, stop_z), post_material, false)
		_add_box(Vector3(0.12, 2.55, 2.1), Vector3(stop_x + side * 3.45, 1.42, stop_z + 0.18), glass, false)
	_add_box(Vector3(6.8, 0.12, 0.12), Vector3(stop_x, 1.2, stop_z + 1.05), post_material, false)
	_add_box(Vector3(3.8, 0.28, 0.72), Vector3(stop_x - 0.5, 0.72, stop_z + 0.55), seat_material, false)
	for leg_x in [-2.0, 1.0]:
		_add_box(Vector3(0.12, 0.62, 0.12), Vector3(stop_x + leg_x, 0.34, stop_z + 0.55), post_material, false)
	_add_box(Vector3(1.0, 1.65, 0.12), Vector3(stop_x - 4.0, 1.25, stop_z), sign_material, false)
	var stop_label := Label3D.new()
	stop_label.text = "BUS"
	stop_label.font_size = 36
	stop_label.pixel_size = 0.009
	stop_label.modulate = Color(0.96, 0.98, 1.0)
	stop_label.position = Vector3(stop_x - 4.0, 1.25, stop_z + 0.075)
	add_child(stop_label)
	# Велопарковка и урна у остановки делают пространство более похожим на реальный городской тротуар.
	for rack_x in [-1.2, 0.0, 1.2]:
		var rack := MeshInstance3D.new()
		var tube := TorusMesh.new()
		tube.inner_radius = 0.28
		tube.outer_radius = 0.36
		tube.rings = 6
		tube.ring_segments = 10
		rack.mesh = tube
		rack.material_override = post_material
		rack.position = Vector3(stop_x + rack_x, 0.52, stop_z - 1.1)
		rack.rotation_degrees.x = 90.0
		add_child(rack)


func _build_atmosphere_particles() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "AirportAtmosphereParticles"
	particles.amount = 28
	particles.lifetime = 9.0
	particles.emitting = true
	particles.position = Vector3(0.0, 4.0, -35.0)
	particles.visibility_aabb = AABB(Vector3(-72.0, -3.0, -52.0), Vector3(144.0, 18.0, 42.0))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(66.0, 7.0, 18.0)
	process.direction = Vector3(0.15, 0.22, -0.1)
	process.spread = 38.0
	process.initial_velocity_min = 0.08
	process.initial_velocity_max = 0.28
	process.gravity = Vector3(0.0, -0.015, 0.0)
	process.scale_min = 0.025
	process.scale_max = 0.07
	particles.process_material = process
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.12
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particle_material.albedo_color = Color(0.8, 0.88, 0.96, 0.22)
	particles.draw_pass_1 = sphere
	particles.material_override = particle_material
	add_child(particles)
