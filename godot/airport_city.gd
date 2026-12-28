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

func _build_materials() -> void:
	var palettes := [
		[Color(0.24, 0.30, 0.36), Color(0.48, 0.55, 0.61)],
		[Color(0.34, 0.29, 0.25), Color(0.68, 0.59, 0.48)],
		[Color(0.18, 0.27, 0.34), Color(0.36, 0.49, 0.58)],
		[Color(0.34, 0.38, 0.39), Color(0.62, 0.66, 0.62)]
	]
	for palette in palettes:
		var material := StandardMaterial3D.new()
		material.albedo_texture = _noise_texture(palette[0], palette[1])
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
			if floors >= 5:
				_add_box(Vector3(width * 0.48, rng.randf_range(1.0, 2.2), depth * 0.55), center + Vector3(0.0, height * 0.5 + 0.8, 0.0), material, false)
			for floor_index in range(mini(floors, 6)):
				var y := 1.7 + float(floor_index) * (height / float(floors))
				for window_index in range(3):
					var wx := -width * 0.32 + float(window_index) * width * 0.32
					_add_box(Vector3(1.15, 1.25, 0.08), center + Vector3(wx, y - height * 0.5, -depth * 0.5 - 0.05), window_material, false)

func _build_airport_foreground() -> void:
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.13, 0.22, 0.17)
	green.roughness = 1.0
	var road := StandardMaterial3D.new()
	road.albedo_color = Color(0.075, 0.09, 0.105)
	road.roughness = 0.96
	_add_box(Vector3(330.0, 0.2, 92.0), Vector3(0.0, -0.32, -154.0), green, false)
	_add_box(Vector3(330.0, 0.16, 12.0), Vector3(0.0, -0.20, -137.0), road, false)
	var line := StandardMaterial3D.new()
	line.albedo_color = Color(0.88, 0.78, 0.48)
	for index in range(22):
		_add_box(Vector3(5.0, 0.025, 0.18), Vector3(-150.0 + float(index) * 14.0, -0.10, -137.0), line, false)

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
