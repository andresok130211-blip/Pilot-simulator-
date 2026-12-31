extends Node3D
## Локальный город у выбранного аэропорта. Геометрия детерминирована кодом аэропорта.
signal exit_requested

const CITY_LIMIT := 325.0
const CityLook := preload("res://city_look.gd")
const CityPlayer := preload("res://city_player.gd")
const JOY_RADIUS := 74.0
const WALK_SPEED := 5.2
const HOTEL_ROOM_POS := Vector3(1000.0, 0.0, 1000.0)

var airport: Dictionary = {}
var hub: Dictionary = {}
var city_name := "Город"
var airport_code := ""
var rng := RandomNumberGenerator.new()
var world_root: Node3D
var interior_root: Node3D
var camera: Camera3D
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var ui: CanvasLayer
var title_label: Label
var clock_label: Label
var hint_label: Label
var action_button: Button
var hotel_sleep_button: Button
var hotel_exit_button: Button
var notice_label: Label
var player_position := Vector3(0.0, 0.0, 142.0)
var yaw := 0.0
var pitch := -0.14
var touch_move_id := -1
var touch_look_id := -1
var touch_origin := Vector2.ZERO
var touch_move := Vector2.ZERO
var clock_hours := 16.5
var city_nights := 0
var city_seconds := 0.0
var in_hotel := false
var saved_outside_position := Vector3.ZERO
var saved_outside_yaw := 0.0
var current_interaction := -1
var interactions: Array[Dictionary] = []
var collision_rects: Array[Rect2] = []
var window_nodes: Array[GeometryInstance3D] = []
var street_lights: Array[Light3D] = []
var city_asset_pack: Dictionary = {}
var city_asset_templates: Dictionary = {}
var city_asset_pack_loaded := false
var city_surface_texture_cache: Dictionary = {}
var street_lamp_glow_materials: Array[StandardMaterial3D] = []
var moving_cars: Array[Dictionary] = []
var city_buses: Array[Dictionary] = []
var parked_city_vehicles: Array[Dictionary] = []
var owned_city_car_nodes: Array[Node3D] = []
var owned_city_car_data: Array[Dictionary] = []
var selected_owned_car_index := -1
var driving_car_index := -1
var driving_rental := false
var rental_car_node: Node3D
var rental_car_data: Dictionary = {}
var driving_speed := 0.0
var driving_service_distance := 0.0
var driving_tire_wear_distance := 0.0
var drive_camera_orbit := 0.0
var drive_gas := false
var drive_brake := false
var drive_gas_button: Button
var drive_brake_button: Button
var drive_exit_button: Button
var drive_hint_label: Label
var pedestrians: Array[Dictionary] = []
var crossing_pedestrians: Array[Dictionary] = []
var traffic_signal_heads: Array[Dictionary] = []
var pedestrian_signal_heads: Array[Dictionary] = []
var city_collision_notice_cooldown := 0.0
var notice_time := 0.0
var police_response_node: Node3D
var police_response_active := false
var police_arrest_pending := false
var police_arrest_timer := 0.0
var police_response_speed := 0.0
var traffic_violation_cooldown := 0.0
var traffic_camera_inside: Dictionary = {}
var city_stop_sign_stopped_seconds: Dictionary = {}
var traffic_fines_total := 0
var _last_clock_minute := -1
var _base_city_hue := 0.55
var career_data: Dictionary = {"cash": 250000, "owned_cars": [], "owned_cars_by_city": {}, "rental_until": 0.0, "airport_owned": false, "airport_role": "pilot"}
var career_panel: PanelContainer
var career_status: Label
var world_ref: Node
var look: Node3D = null
var avatar: Node3D = null
var third_person := true
var player_heading := PI
var walk_velocity := Vector3.ZERO
var _camera_distance := 4.6
var joy_base: Panel
var joy_knob: Panel
var view_button: Button
var _hint_seconds := 12.0
var building_specs: Array = []
var tree_points: Array[Vector3] = []

func start(airport_data: Dictionary, hub_data: Dictionary) -> void:
	airport = airport_data.duplicate(true)
	hub = hub_data.duplicate(true)
	airport_code = str(hub.get("loc", airport.get("id", "APT")))
	city_name = str(hub.get("city", airport.get("city", "Город")))
	rng.seed = absi(airport_code.hash()) + 7919
	_base_city_hue = rng.randf_range(0.48, 0.68)
	var save_data = Sim.g("game_dump")
	if save_data is Dictionary:
		clock_hours = float(save_data.get("city_clock", 16.5))
		city_nights = int(save_data.get("city_nights", 0))
		city_seconds = float(save_data.get("city_seconds", 0.0))
		var saved_career = save_data.get("city_career", {})
		if saved_career is Dictionary:
			career_data = saved_career.duplicate(true)
	world_root = Node3D.new()
	world_root.name = "CityWorld"
	add_child(world_root)
	_build_environment()
	_build_city()
	_refresh_owned_city_cars()
	_refresh_rental_vehicle()
	look = CityLook.new()
	look.name = "CityLook"
	add_child(look)
	look.build(self)
	_build_hotel_room()
	_build_player()
	_build_ui()
	_apply_clock()
	_update_clock_label()

func _material(color: Color, roughness := 0.85, emission := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.04
	material.metallic_specular = 0.42
	material.clearcoat_enabled = false
	if emission:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.15
	return material


func _city_surface_material(color: Color, surface: String, roughness: float = 0.85, uv_repeat: float = 1.0) -> StandardMaterial3D:
	var textures: Dictionary = city_surface_texture_cache.get(surface, {})
	if textures.is_empty():
		textures = _build_city_surface_texture_pair(surface)
		city_surface_texture_cache[surface] = textures
	var material := _material(color, roughness)
	material.albedo_texture = textures.get("albedo") as Texture2D
	material.normal_enabled = true
	material.normal_texture = textures.get("normal") as Texture2D
	material.normal_scale = 0.22
	material.uv1_scale = Vector3(uv_repeat, uv_repeat, 1.0)
	return material


func _build_city_surface_texture_pair(surface: String) -> Dictionary:
	const IMAGE_SIZE := 128
	var albedo_image := Image.create(IMAGE_SIZE, IMAGE_SIZE, false, Image.FORMAT_RGBA8)
	var normal_image := Image.create(IMAGE_SIZE, IMAGE_SIZE, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(IMAGE_SIZE * IMAGE_SIZE)
	for y in range(IMAGE_SIZE):
		for x in range(IMAGE_SIZE):
			var wave := sin(float(x) * 0.19 + float(y) * 0.07) * 0.5 + cos(float(y) * 0.17 - float(x) * 0.11) * 0.5
			var grain := sin(float(x) * 1.73 + float(y) * 2.19) * 0.5 + cos(float(y) * 1.31 - float(x) * 0.83) * 0.5
			var joint := false
			match surface:
				"concrete":
					joint = x % 32 <= 1 or y % 32 <= 1
				"paving":
					var paving_row := int(y / 24)
					var paving_x := (x + (paving_row % 2) * 12) % 24
					joint = paving_x <= 1 or y % 24 <= 1
				"facade":
					var facade_row := int(y / 16)
					var facade_x := (x + (facade_row % 2) * 16) % 32
					joint = facade_x <= 1 or y % 16 <= 1
			var shade := 0.94 + wave * 0.035 + grain * 0.025
			if surface == "grass":
				shade = 0.94 + wave * 0.07 + grain * 0.055
			elif surface == "asphalt":
				shade = 0.92 + wave * 0.028 + grain * 0.045
			elif surface == "paving" or surface == "concrete":
				shade = 0.95 + wave * 0.025 + grain * 0.02
			if joint:
				shade = 0.56
			shade = clampf(shade, 0.48, 1.08)
			albedo_image.set_pixel(x, y, Color(shade, shade, shade, 1.0))
			var height_value := wave * 0.012 + grain * 0.006
			if joint:
				height_value -= 0.035
			heights[y * IMAGE_SIZE + x] = height_value
	for y in range(IMAGE_SIZE):
		for x in range(IMAGE_SIZE):
			var left := heights[y * IMAGE_SIZE + (x + IMAGE_SIZE - 1) % IMAGE_SIZE]
			var right := heights[y * IMAGE_SIZE + (x + 1) % IMAGE_SIZE]
			var up := heights[((y + IMAGE_SIZE - 1) % IMAGE_SIZE) * IMAGE_SIZE + x]
			var down := heights[((y + 1) % IMAGE_SIZE) * IMAGE_SIZE + x]
			var normal := Vector3(-(right - left) * 18.0, -(down - up) * 18.0, 1.0).normalized()
			normal_image.set_pixel(x, y, Color(normal.x * 0.5 + 0.5, normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5, 1.0))
	albedo_image.generate_mipmaps()
	normal_image.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo_image),
		"normal": ImageTexture.create_from_image(normal_image)
	}

func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, collision := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	if collision:
		collision_rects.append(Rect2(Vector2(pos.x - size.x * 0.5, pos.z - size.z * 0.5), Vector2(size.x, size.z)).grow(1.2))
	return instance

func _build_environment() -> void:
	var world_environment := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_material = ProceduralSkyMaterial.new()
	var cloud_noise := FastNoiseLite.new()
	cloud_noise.seed = int(rng.seed % 100000)
	cloud_noise.frequency = 0.012
	cloud_noise.fractal_octaves = 4
	var clouds := NoiseTexture2D.new()
	clouds.width = 1024
	clouds.height = 512
	clouds.seamless = true
	clouds.noise = cloud_noise
	var ramp := Gradient.new()
	ramp.set_offset(0, 0.48); ramp.set_color(0, Color(0, 0, 0, 0))
	ramp.set_offset(1, 0.82); ramp.set_color(1, Color(1, 1, 1, 1))
	clouds.color_ramp = ramp
	sky_material.sky_cover = clouds
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.76, 0.82)
	environment.ambient_light_energy = 0.85
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# Лёгкое свечение ярких окон и фонарей, без тяжёлых постэффектов.
	environment.glow_enabled = true
	environment.glow_intensity = 0.32
	environment.glow_bloom = 0.06
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 1.06
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.62, 0.70, 0.78)
	environment.fog_density = 0.00045
	environment.fog_sky_affect = 0.15
	world_environment.environment = environment
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 28.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	# одна карта теней вблизи: четыре каскада по умолчанию — вчетверо больше отрисовок на телефоне
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)

func _build_city() -> void:
	var ground := _city_surface_material(Color(0.28, 0.38, 0.21), "grass", 0.98, 44.0)
	var asphalt := _city_surface_material(Color(0.20, 0.21, 0.23), "asphalt", 0.97, 64.0)
	var sidewalk := _city_surface_material(Color(0.46, 0.45, 0.43), "concrete", 0.94, 56.0)
	var plaza_mat := _city_surface_material(Color(0.52, 0.45, 0.37), "paving", 0.92, 28.0)
	var water := _material(Color(0.07, 0.31, 0.43), 0.22)
	_box(world_root, Vector3(700.0, 0.6, 700.0), Vector3(0.0, -0.42, 0.0), ground)
	# Главные проспекты и поперечные улицы формируют понятный каркас города.
	for x in [-250.0, -80.0, 80.0, 250.0]:
		_box(world_root, Vector3(18.0, 0.12, 650.0), Vector3(x, 0.0, 0.0), asphalt)
		_box(world_root, Vector3(19.0, 0.16, 650.0), Vector3(x - 18.5, -0.035, 0.0), sidewalk)
		_box(world_root, Vector3(19.0, 0.16, 650.0), Vector3(x + 18.5, -0.035, 0.0), sidewalk)
	for z in [-250.0, -80.0, 80.0, 250.0]:
		_box(world_root, Vector3(650.0, 0.12, 18.0), Vector3(0.0, 0.0, z), asphalt)
		_box(world_root, Vector3(650.0, 0.16, 19.0), Vector3(0.0, -0.035, z - 18.5), sidewalk)
		_box(world_root, Vector3(650.0, 0.16, 19.0), Vector3(0.0, -0.035, z + 18.5), sidewalk)
	# Площадь, парк, набережная и мост — разные ориентиры в планировке.
	_box(world_root, Vector3(78.0, 0.18, 78.0), Vector3(0.0, 0.02, 0.0), plaza_mat)
	_box(world_root, Vector3(110.0, 0.20, 84.0), Vector3(180.0, -0.02, 180.0), _material(Color(0.17, 0.34, 0.20)))
	_box(world_root, Vector3(700.0, 0.15, 34.0), Vector3(0.0, -0.08, 306.0), water)
	_box(world_root, Vector3(92.0, 0.32, 24.0), Vector3(-8.0, 0.08, 278.0), sidewalk)
	# Застройка нескольких разных районов. Код аэропорта задаёт свой seed, высоты и палитру.
	for bx in [-175.0, 0.0, 175.0]:
		for bz in [-175.0, 0.0, 175.0]:
			for side in [-1.0, 1.0]:
				var px: float = float(bx) + float(side) * rng.randf_range(20.0, 34.0)
				var pz: float = float(bz) + rng.randf_range(-24.0, 24.0)
				if Vector2(px - 180.0, pz - 180.0).length() < 65.0:
					continue
				if Vector2(px + 45.0, pz + 60.0).length() < 42.0:
					continue
				# Три центральных квартала освобождаем от однотипных коробок:
				# здесь будут отдельные жилые, смешанные и общественные GLB-здания.
				var central_asset_block := absf(px) > 130.0 and absf(px) < 220.0 and absf(pz) > 140.0 and absf(pz) < 220.0
				var selected_asset_quadrant := (px < 0.0 and pz < 0.0) or (px > 0.0 and pz < 0.0) or (px < 0.0 and pz > 0.0)
				if central_asset_block and selected_asset_quadrant:
					continue
				var zone := 0
				if px < -70.0: zone = 1
				elif px > 70.0: zone = 2
				_add_building(Vector3(px, 0.0, pz), zone)
	# Городская доминанта, силуэт которой меняется между аэропортами.
	var landmark_height := rng.randf_range(54.0, 108.0)
	var landmark := _add_building(Vector3(38.0, 0.0, 184.0), 3, Vector2(25.0, 25.0), landmark_height)
	var spire := CylinderMesh.new()
	spire.top_radius = 0.25
	spire.bottom_radius = 1.0
	spire.height = 15.0
	var spire_node := MeshInstance3D.new()
	spire_node.mesh = spire
	spire_node.material_override = _material(Color(0.72, 0.76, 0.82), 0.28)
	spire_node.position = Vector3(0.0, landmark_height + 7.5, 0.0)
	landmark.add_child(spire_node)
	# Центральный фонтан и деревья дают игроку дополнительные ориентиры.
	var fountain := CylinderMesh.new()
	fountain.top_radius = 7.0
	fountain.bottom_radius = 8.0
	fountain.height = 0.6
	var fountain_node := MeshInstance3D.new()
	fountain_node.mesh = fountain
	fountain_node.material_override = _material(Color(0.18, 0.45, 0.58), 0.25)
	fountain_node.position = Vector3(0.0, 0.42, 0.0)
	world_root.add_child(fountain_node)
	for i in range(12):
		var angle := TAU * float(i) / 12.0
		_add_tree(Vector3(180.0 + cos(angle) * rng.randf_range(24.0, 46.0), 0.0, 180.0 + sin(angle) * rng.randf_range(22.0, 38.0)))
	_add_tree(Vector3(-35.0, 0.0, 25.0))
	_add_tree(Vector3(35.0, 0.0, 25.0))
	_add_city_park()
	_add_street_lights()
	_add_city_transit_and_parking()
	_add_city_bus_terminal()
	_add_city_bus_stop_shelters()
	_add_city_outdoor_fitness()
	_add_city_plaza_furniture()
	_add_city_riverside_prom()
	_add_city_riverside_viewpoint()
	_add_special_building("ГОСТИНИЦА", Vector3(-44.0, 0.0, -62.0), Vector2(30.0, 23.0), 22.0, Color(0.48, 0.36, 0.25))
	_add_special_building("КАФЕ", Vector3(47.0, 0.0, -62.0), Vector2(24.0, 20.0), 10.0, Color(0.65, 0.36, 0.19))
	_add_special_building("МАГАЗИНЫ", Vector3(155.0, 0.0, 60.0), Vector2(34.0, 22.0), 13.0, Color(0.30, 0.46, 0.60))
	_add_special_building("АВТОСАЛОН", Vector3(-155.0, 0.0, -62.0), Vector2(36.0, 26.0), 14.0, Color(0.16, 0.34, 0.48))
	_add_special_building("ПРОКАТ", Vector3(155.0, 0.0, -62.0), Vector2(30.0, 22.0), 11.0, Color(0.28, 0.42, 0.34))
	_add_special_building("АВТОСЕРВИС", Vector3(92.0, 0.0, -62.0), Vector2(28.0, 22.0), 10.0, Color(0.28, 0.36, 0.40))
	_add_special_building("АДМИНИСТРАЦИЯ АЭРОПОРТА", Vector3(-155.0, 0.0, 62.0), Vector2(38.0, 25.0), 17.0, Color(0.32, 0.34, 0.42))
	_add_city_sign()
	_add_city_enforcement_cameras()
	_add_city_speed_limit_signs()
	_add_city_stop_signs()
	_add_city_road_markings()
	_add_city_curb_and_tactile_details()
	_add_city_drainage_details()
	_add_city_public_realm_details()
	_add_city_street_furniture()
	_add_traffic_and_people()
	_add_city_library_assets()
	_add_city_central_district_assets()



func _load_city_asset_pack() -> void:
	if city_asset_pack_loaded:
		return
	city_asset_pack_loaded = true
	for pack_path in ["res://assets/city_library_pack.json", "res://assets/city_library_pack_urban.json", "res://assets/city_library_pack_services.json", "res://assets/city_library_pack_environment.json", "res://assets/city_library_pack_waterways.json"]:
		var pack_file := FileAccess.open(pack_path, FileAccess.READ)
		if pack_file == null:
			push_warning("City GLB asset library is not available: " + pack_path)
			continue
		var parsed: Variant = JSON.parse_string(pack_file.get_as_text())
		if typeof(parsed) != TYPE_DICTIONARY:
			push_warning("City GLB asset library JSON is invalid: " + pack_path)
			continue
		var entries: Variant = parsed.get("assets", {})
		if typeof(entries) == TYPE_DICTIONARY:
			for asset_key in entries:
				city_asset_pack[str(asset_key)] = entries[asset_key]

func _get_city_asset_template(asset_id: String) -> Node3D:
	_load_city_asset_pack()
	if city_asset_templates.has(asset_id):
		return city_asset_templates[asset_id] as Node3D
	var asset_data: Dictionary = city_asset_pack.get(asset_id, {})
	if asset_data.is_empty():
		push_warning("City asset is missing: " + asset_id)
		return null
	var encoded := str(asset_data.get("glb_base64", ""))
	if encoded.is_empty():
		return null
	var glb_bytes: PackedByteArray = Marshalls.base64_to_raw(encoded)
	var gltf_document := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var import_error: int = gltf_document.append_from_buffer(glb_bytes, "res://", gltf_state)
	if import_error != OK:
		push_warning("Could not decode city GLB asset: " + asset_id)
		return null
	var template := gltf_document.generate_scene(gltf_state)
	if template == null:
		push_warning("Could not create city GLB scene: " + asset_id)
		return null
	city_asset_templates[asset_id] = template
	return template

func _add_city_library_asset(asset_id: String, position: Vector3, scale_factor: float, yaw_degrees: float = 0.0) -> Node3D:
	var template := _get_city_asset_template(asset_id)
	if template == null:
		return null
	var instance := template.duplicate() as Node3D
	if instance == null:
		return null
	instance.name = "CityAsset_" + asset_id.replace("/", "_")
	instance.position = position
	instance.scale = Vector3.ONE * scale_factor
	instance.rotation.y = deg_to_rad(yaw_degrees)
	world_root.add_child(instance)
	return instance

func _add_city_library_assets() -> void:
	# Внешние кварталы получают отдельные модульные здания; существующая застройка сохраняется.
	_add_city_library_asset("comercial/escritorio", Vector3(290.0, 0.0, -180.0), 8.0)
	_add_city_library_asset("residencial/predio_alto", Vector3(-290.0, 0.0, -180.0), 8.0)
	_add_city_library_asset("publicos/hospital", Vector3(-290.0, 0.0, 180.0), 4.0)
	_add_city_library_asset("publicos/escola", Vector3(-290.0, 0.0, 0.0), 4.0)
	_add_city_library_asset("industrial/galpao", Vector3(290.0, 0.0, 180.0), 8.0)
	_add_city_library_asset("comercial/loja_esquina", Vector3(290.0, 0.0, 0.0), 8.0)

	# Новая короткая сервисная улица с парковочным карманом у складского квартала.
	for tile_index in range(4):
		_add_city_library_asset("ruas/asfalto_reta", Vector3(285.0, 0.0, 87.0 + float(tile_index) * 14.0), 7.0)
	_add_city_library_asset("ruas/estacionamento", Vector3(285.0, 0.0, 143.0), 7.0)

	# Небольшие реальные модели у парка и набережной дополняют уже созданную мебель.
	_add_city_library_asset("parques/parque_linear", Vector3(180.0, 0.0, 180.0), 3.0)
	_add_city_library_asset("beira_rio/trapiche", Vector3(160.0, 0.0, 306.0), 5.0)
	_add_city_library_asset("mobiliario/banco_praca", Vector3(158.0, 0.0, 170.0), 1.25)
	_add_city_library_asset("mobiliario/bebedouro", Vector3(190.0, 0.0, 170.0), 1.35)
	_add_city_library_asset("mobiliario/bicicletario", Vector3(204.0, 0.0, 175.0), 1.35)
	_add_city_library_asset("mobiliario/lixeira", Vector3(170.0, 0.0, 198.0), 1.35)
	_add_city_library_asset("mobiliario/poste_luz", Vector3(215.0, 0.0, 190.0), 1.8)
	_add_city_library_asset("mobiliario/semaforo", Vector3(250.0, 0.0, 80.0), 2.0)
	_add_city_library_asset("mobiliario/ponto_onibus", Vector3(145.0, 0.0, 112.0), 2.5)

	# Деревья и холмы создают более выразительный силуэт окраины.
	_add_city_library_asset("terreno/morro", Vector3(-300.0, 0.0, -300.0), 6.0)
	_add_city_library_asset("terreno/morro", Vector3(300.0, 0.0, -300.0), 6.0)
	_add_city_library_asset("vegetacao/araucaria", Vector3(135.0, 0.0, 205.0), 2.0)
	_add_city_library_asset("vegetacao/ipe_amarelo", Vector3(220.0, 0.0, 220.0), 2.0)
	_add_city_library_asset("vegetacao/arbustos", Vector3(200.0, 0.0, 205.0), 1.5)

	# Статичный транспорт у общественных объектов не вмешивается в дорожную физику.
	_add_city_library_asset("veiculos/taxi", Vector3(220.0, 0.0, -120.0), 2.0)
	_add_city_library_asset("veiculos/ambulancia", Vector3(-270.0, 0.0, 205.0), 2.0)

	# Новые квартальные модели и общественный транспорт из второй CC0-библиотеки.
	_add_city_library_asset("comercial/banco", Vector3(320.0, 0.0, -175.0), 8.0)
	_add_city_library_asset("comercial/hotel", Vector3(-320.0, 0.0, -175.0), 7.0)
	_add_city_library_asset("comercial/mercado", Vector3(320.0, 0.0, 8.0), 8.0)
	_add_city_library_asset("comercial/posto_combustivel", Vector3(-320.0, 0.0, 8.0), 8.0)
	_add_city_library_asset("comercial/restaurante", Vector3(320.0, 0.0, 185.0), 7.0)
	_add_city_library_asset("comercial/shopping", Vector3(-320.0, 0.0, 185.0), 7.0)
	_add_city_library_asset("residencial/casas_geminadas", Vector3(175.0, 0.0, -275.0), 4.0)
	_add_city_library_asset("residencial/predio_apartamentos", Vector3(320.0, 0.0, -275.0), 7.0)
	_add_city_library_asset("residencial/predio_economico", Vector3(-320.0, 0.0, -275.0), 7.0)
	_add_city_library_asset("agua/caixa_dagua", Vector3(325.0, 0.0, 260.0), 4.0)
	_add_city_library_asset("energia/torre_celular", Vector3(-325.0, 0.0, 260.0), 4.0)
	_add_city_library_asset("energia/subestacao", Vector3(270.0, 0.0, 275.0), 4.0)
	_add_city_library_asset("veiculos/caminhao", Vector3(300.0, 0.0, 215.0), 2.0)
	_add_city_library_asset("veiculos/caminhao_bombeiros", Vector3(-300.0, 0.0, 215.0), 2.0)
	_add_city_library_asset("veiculos/caminhao_lixo", Vector3(260.0, 0.0, 215.0), 2.0)
	_add_city_library_asset("veiculos/bicicleta", Vector3(225.0, 0.0, 175.0), 1.5)
	_add_city_library_asset("transporte/rodoviaria", Vector3(160.0, 0.0, -285.0), 5.0)
	_add_city_library_asset("transporte/estacao_trem", Vector3(-160.0, 0.0, -285.0), 5.0)

	# Новые квартальные общественные и промышленные объекты третьего пакета.
	_add_city_library_asset("publicos/policia", Vector3(320.0, 0.0, 100.0), 7.0)
	_add_city_library_asset("publicos/biblioteca", Vector3(-320.0, 0.0, 100.0), 7.0)
	_add_city_library_asset("publicos/posto_saude", Vector3(225.0, 0.0, 305.0), 5.0)
	_add_city_library_asset("publicos/monumento", Vector3(0.0, 0.0, 325.0), 5.0)
	_add_city_library_asset("publicos/museu", Vector3(100.0, 0.0, 325.0), 3.0)
	_add_city_library_asset("industrial/fabrica", Vector3(-160.0, 0.0, 325.0), 4.0)
	_add_city_library_asset("industrial/canteiro_obras_grande", Vector3(-300.0, 0.0, 305.0), 3.5)
	_add_city_library_asset("industrial/oficina", Vector3(160.0, 0.0, -325.0), 5.0)
	_add_city_library_asset("parques/parque", Vector3(0.0, 0.0, -315.0), 2.0)
	_add_city_library_asset("parques/parede_verde", Vector3(-225.0, 0.0, -315.0), 5.0)
	_add_city_library_asset("parques/telhado_verde", Vector3(225.0, 0.0, -315.0), 5.0)
	_add_city_library_asset("residencial/casa_alto_padrao", Vector3(180.0, 0.0, 325.0), 4.0)
	_add_city_library_asset("residencial/casa_economica", Vector3(255.0, 0.0, 325.0), 4.0)
	_add_city_library_asset("residencial/casa_simples", Vector3(-225.0, 0.0, 325.0), 4.0)
	_add_city_library_asset("residencial/casa_sobrado", Vector3(-255.0, 0.0, 245.0), 4.0)

	# Уличные коммунальные элементы, знаки и озеленение.
	_add_city_library_asset("mobiliario/hidrante", Vector3(288.0, 0.0, 105.0), 1.5)
	_add_city_library_asset("mobiliario/lixeira_seletiva", Vector3(-288.0, 0.0, 105.0), 1.5)
	_add_city_library_asset("mobiliario/placa_pare", Vector3(245.0, 0.0, 95.0), 1.5)
	_add_city_library_asset("mobiliario/semaforo_pedestre", Vector3(-245.0, 0.0, 95.0), 1.5)
	_add_city_library_asset("mobiliario/poste_energia", Vector3(-280.0, 0.0, 255.0), 1.4)
	_add_city_library_asset("mobiliario/quiosque", Vector3(190.0, 0.0, 205.0), 1.6)
	_add_city_library_asset("mobiliario/vaso_planta", Vector3(205.0, 0.0, 185.0), 1.3)
	_add_city_library_asset("mobiliario/cerca_madeira", Vector3(-205.0, 0.0, 300.0), 1.3)
	_add_city_library_asset("veiculos/caminhao_pipa", Vector3(-270.0, 0.0, 220.0), 1.8)
	_add_city_library_asset("beira_rio/garca", Vector3(155.0, 0.0, 302.0), 1.2)

	# Четвёртый пакет: дополнительные городские и природные детали в свободных зонах.
	_add_city_library_asset("ruas/ciclovia", Vector3(-335.0, 0.0, -80.0), 5.5)
	_add_city_library_asset("mobiliario/parquinho", Vector3(100.0, 0.0, 240.0), 1.0)
	_add_city_library_asset("mobiliario/orelhao", Vector3(260.0, 0.0, 115.0), 1.5)
	_add_city_library_asset("energia/torre_transmissao", Vector3(335.0, 0.0, -240.0), 1.3)
	_add_city_library_asset("agua/reservatorio", Vector3(335.0, 0.0, 240.0), 1.4)

	# Пятая библиотека: детали речного берега и инфраструктуры.
	_add_city_library_asset("beira_rio/barco_pesca", Vector3(265.0, 0.0, 308.0), 1.15)
	_add_city_library_asset("beira_rio/capivara", Vector3(300.0, 0.0, 318.0), 1.0)
	_add_city_library_asset("mobiliario/placa_educativa", Vector3(125.0, 0.0, 322.0), 1.2)
	_add_city_library_asset("comercial/posto_recarga", Vector3(335.0, 0.0, -80.0), 3.5)

	# Второй комплект окружения: переправа через реку, тоннель и загородные окраины.
	_add_city_library_asset("nature/concrete_bridge", Vector3(-250.0, 0.0, 306.0), 1.0)
	_add_city_library_asset("nature/wooden_bridge", Vector3(250.0, 0.0, 306.0), 1.0)
	_add_city_library_asset("nature/tunnel_portal", Vector3(250.0, 0.0, -300.0), 1.0)
	_add_city_library_asset("nature/stone_arch_bridge", Vector3(-300.0, 0.0, -300.0), 1.0)
	_add_city_library_asset("nature/stone_retaining_wall", Vector3(-300.0, 0.0, -270.0), 1.0, 90.0)
	_add_city_library_asset("nature/sandstone_formation", Vector3(-325.0, 0.0, -320.0), 0.72)
	_add_city_library_asset("nature/pond_with_pier", Vector3(310.0, 0.0, 310.0), 0.72)
	_add_city_library_asset("nature/waterfall", Vector3(315.0, 0.0, -315.0), 0.65)

	# Промышленная и сельская окраина с башнями, складами и деревянными постройками.
	_add_city_library_asset("nature/grain_silo", Vector3(310.0, 0.0, 145.0), 0.72)
	_add_city_library_asset("nature/wooden_water_tower", Vector3(-310.0, 0.0, 145.0), 0.72)
	_add_city_library_asset("nature/small_farmhouse", Vector3(-315.0, 0.0, 95.0), 0.82)
	_add_city_library_asset("nature/barn", Vector3(315.0, 0.0, 95.0), 0.72)
	_add_city_library_asset("nature/wire_fence", Vector3(-315.0, 0.0, 45.0), 1.0)
	_add_city_library_asset("nature/railway_track_wooden_sleepers", Vector3(300.0, 0.0, -145.0), 1.0)
	_add_city_library_asset("nature/level_crossing_signal", Vector3(296.0, 0.0, -145.0), 0.9)

	# Разные кроны, сухие деревья, камни и прибрежные растения для естественного силуэта.
	_add_city_library_asset("nature/pine_tree_tall", Vector3(-325.0, 0.0, 250.0), 0.72)
	_add_city_library_asset("nature/broadleaf_tree", Vector3(-315.0, 0.0, 220.0), 0.9)
	_add_city_library_asset("nature/dead_tree", Vector3(325.0, 0.0, -240.0), 0.9)
	_add_city_library_asset("nature/reeds", Vector3(325.0, 0.0, 290.0), 1.0)
	_add_city_library_asset("nature/old_general_store", Vector3(-315.0, 0.0, -95.0), 0.9)
	_add_city_library_asset("nature/old_wooden_house", Vector3(-315.0, 0.0, -155.0), 0.9)
	_add_city_library_asset("nature/palm_tree", Vector3(320.0, 0.0, 260.0), 0.85)

func _add_city_central_district_assets() -> void:
	# Модели ставятся в центральных кварталах рядом с улицами, а не только на дальней окраине.
	var placements: Array[Dictionary] = [
		{"asset": "residencial/predio_apartamentos", "position": Vector3(-165.0, 0.0, -165.0), "scale": 7.0, "yaw": 90.0},
		{"asset": "residencial/casa_medio_alta", "position": Vector3(-205.0, 0.0, -205.0), "scale": 4.8, "yaw": 0.0},
		{"asset": "comercial/predio_misto", "position": Vector3(165.0, 0.0, -165.0), "scale": 7.0, "yaw": 180.0},
		{"asset": "comercial/loja_simples", "position": Vector3(205.0, 0.0, -205.0), "scale": 5.0, "yaw": 180.0},
		{"asset": "publicos/universidade", "position": Vector3(-165.0, 0.0, 165.0), "scale": 4.5, "yaw": 90.0},
		{"asset": "residencial/casa_sotao", "position": Vector3(-205.0, 0.0, 205.0), "scale": 4.0, "yaw": 90.0}
	]
	for index in range(placements.size()):
		var spec: Dictionary = placements[index]
		var asset_position: Vector3 = spec.get("position", Vector3.ZERO)
		var node := _add_city_library_asset(
			str(spec.get("asset", "")),
			asset_position,
			float(spec.get("scale", 1.0)),
			float(spec.get("yaw", 0.0))
		)
		if node != null:
			node.name = "CityCoreBuilding_%02d" % index


func _add_city_public_realm_details() -> void:
	var metal := _material(Color(0.16, 0.21, 0.24), 0.48)
	var sign_face := _material(Color(0.035, 0.20, 0.25), 0.56)
	var warm := _material(Color(0.91, 0.72, 0.42), 0.82)
	var planter_stone := _material(Color(0.43, 0.46, 0.44), 0.92)
	var wood := _material(Color(0.38, 0.26, 0.17), 0.84)
	# Отдельная личная парковка у автосалона: купленные машины физически видны в городе.
	_box(world_root, Vector3(88.0, 0.14, 13.0), Vector3(-153.0, 0.055, -105.0), _material(Color(0.075, 0.085, 0.095), 0.96))
	var parking_lines: Array[Transform3D] = []
	for bay_index in range(9):
		var line_x := -197.5 + float(bay_index) * 11.0
		parking_lines.append(Transform3D(Basis.IDENTITY, Vector3(line_x, 0.145, -105.0)))
	parking_lines.append(Transform3D(Basis.IDENTITY, Vector3(-153.0, 0.145, -111.0)))
	_add_city_marking_multimesh(parking_lines, Vector3(0.12, 0.035, 11.5), _material(Color(0.88, 0.90, 0.88), 0.88), "PersonalGarageParkingLines")
	var garage_sign := Label3D.new()
	garage_sign.text = "ЛИЧНАЯ ПАРКОВКА"
	garage_sign.font_size = 24
	garage_sign.pixel_size = 0.012
	garage_sign.position = Vector3(-153.0, 3.2, -113.0)
	garage_sign.modulate = Color(0.96, 0.96, 0.90)
	world_root.add_child(garage_sign)
	# Уличные указатели на перекрёстках — с опорами и отдельными табличками.
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			var sign_root := Node3D.new()
			sign_root.name = "StreetNameSign_%d_%d" % [int(cross_x), int(cross_z)]
			sign_root.position = Vector3(cross_x + 12.0, 0.0, cross_z + 12.0)
			world_root.add_child(sign_root)
			_box(sign_root, Vector3(0.14, 3.8, 0.14), Vector3(0.0, 1.9, 0.0), metal)
			_box(sign_root, Vector3(2.8, 0.62, 0.12), Vector3(1.25, 3.35, 0.0), sign_face)
			_box(sign_root, Vector3(2.8, 0.62, 0.12), Vector3(1.25, 2.62, 0.0), sign_face)
			var avenue := Label3D.new()
			avenue.text = "ПРОСПЕКТ"
			avenue.font_size = 18
			avenue.pixel_size = 0.010
			avenue.position = Vector3(1.25, 3.25, -0.075)
			avenue.modulate = Color(0.92, 0.96, 0.91)
			sign_root.add_child(avenue)
			var district := Label3D.new()
			district.text = "ЦЕНТР"
			district.font_size = 18
			district.pixel_size = 0.010
			district.position = Vector3(1.25, 2.52, -0.075)
			district.modulate = Color(0.92, 0.96, 0.91)
			sign_root.add_child(district)
	# Урны и невысокие клумбы группируются у тротуаров, не сужая переходы.
	for detail_index in range(8):
		var angle := TAU * float(detail_index) / 8.0
		var point := Vector3(cos(angle) * 47.0, 0.0, sin(angle) * 47.0)
		var planter := Node3D.new()
		planter.name = "CentralPlanter_%02d" % detail_index
		planter.position = point
		world_root.add_child(planter)
		_box(planter, Vector3(2.2, 0.48, 1.8), Vector3.ZERO, planter_stone)
		_box(planter, Vector3(1.9, 0.18, 1.5), Vector3(0.0, 0.30, 0.0), _material(Color(0.20, 0.31, 0.18), 0.98))
		for shrub_index in range(3):
			var shrub_mesh := SphereMesh.new()
			shrub_mesh.radius = 0.34
			shrub_mesh.height = 0.58
			var shrub := MeshInstance3D.new()
			shrub.mesh = shrub_mesh
			shrub.material_override = _material(Color(0.19, 0.38, 0.22), 0.96)
			shrub.position = Vector3(-0.55 + float(shrub_index) * 0.55, 0.60, 0.0)
			planter.add_child(shrub)
	# Защитные столбики у площади обозначают границу пешеходной зоны.
	for bollard_index in range(12):
		var side := -1.0 if bollard_index < 6 else 1.0
		var local_index := bollard_index % 6
		var bollard := Node3D.new()
		bollard.name = "PlazaBollard_%02d" % bollard_index
		bollard.position = Vector3(side * 39.0, 0.0, -25.0 + float(local_index) * 10.0)
		world_root.add_child(bollard)
		var post := CylinderMesh.new()
		post.top_radius = 0.13
		post.bottom_radius = 0.18
		post.height = 0.82
		var post_node := MeshInstance3D.new()
		post_node.mesh = post
		post_node.material_override = metal
		post_node.position.y = 0.41
		post_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bollard.add_child(post_node)
		_box(bollard, Vector3(0.25, 0.12, 0.25), Vector3(0.0, 0.76, 0.0), warm)


func _add_city_street_furniture() -> void:
	var metal := _material(Color(0.13, 0.18, 0.21), 0.46)
	var wood := _material(Color(0.40, 0.27, 0.17), 0.84)
	var stone := _material(Color(0.48, 0.49, 0.46), 0.92)
	var accent := _material(Color(0.84, 0.62, 0.30), 0.72)
	# Уличные скамейки на широких тротуарах около общественных зданий.
	var bench_spots := [
		Vector3(65.0, 0.0, -76.0),
		Vector3(132.0, 0.0, 48.0),
		Vector3(-132.0, 0.0, 48.0),
		Vector3(0.0, 0.0, 338.0)
	]
	for index in range(bench_spots.size()):
		var bench := Node3D.new()
		bench.name = "StreetBench_%02d" % index
		bench.position = bench_spots[index]
		world_root.add_child(bench)
		_box(bench, Vector3(2.5, 0.15, 0.68), Vector3(0.0, 0.78, 0.0), wood)
		_box(bench, Vector3(2.5, 0.68, 0.13), Vector3(0.0, 1.12, 0.27), wood)
		for leg_x in [-0.95, 0.95]:
			_box(bench, Vector3(0.14, 0.72, 0.14), Vector3(leg_x, 0.38, -0.08), metal)
	# Урны с отдельной крышкой и светлой окантовкой — возле остановок и скамеек.
	var bin_spots := [
		Vector3(56.0, 0.0, -77.0),
		Vector3(143.0, 0.0, 48.0),
		Vector3(-143.0, 0.0, 48.0),
		Vector3(-150.0, 0.0, 100.0),
		Vector3(150.0, 0.0, 100.0),
		Vector3(24.0, 0.0, 338.0)
	]
	for index in range(bin_spots.size()):
		var bin := Node3D.new()
		bin.name = "StreetBin_%02d" % index
		bin.position = bin_spots[index]
		world_root.add_child(bin)
		_box(bin, Vector3(0.62, 1.02, 0.62), Vector3(0.0, 0.53, 0.0), metal)
		_box(bin, Vector3(0.76, 0.12, 0.76), Vector3(0.0, 1.10, 0.0), stone)
		_box(bin, Vector3(0.66, 0.08, 0.66), Vector3(0.0, 1.20, 0.0), accent)
	# Велопарковки-дуги у кафе и торгового квартала.
	var rack_spots := [Vector3(60.0, 0.0, -83.0), Vector3(137.0, 0.0, 58.0)]
	for rack_index in range(rack_spots.size()):
		var rack := Node3D.new()
		rack.name = "BicycleRack_%02d" % rack_index
		rack.position = rack_spots[rack_index]
		world_root.add_child(rack)
		for arc_index in range(3):
			var arc := Node3D.new()
			arc.position = Vector3(float(arc_index) * 1.65 - 1.65, 0.0, 0.0)
			rack.add_child(arc)
			_box(arc, Vector3(0.10, 0.78, 0.10), Vector3(-0.42, 0.39, 0.0), metal)
			_box(arc, Vector3(0.10, 0.78, 0.10), Vector3(0.42, 0.39, 0.0), metal)
			_box(arc, Vector3(0.94, 0.10, 0.10), Vector3(0.0, 0.78, 0.0), metal)


func _add_city_park() -> void:
	var park := Node3D.new()
	park.name = "CityPark"
	world_root.add_child(park)
	var paths := Node3D.new()
	paths.name = "ParkPaths"
	park.add_child(paths)
	var benches := Node3D.new()
	benches.name = "ParkBenches"
	park.add_child(benches)
	var playground := Node3D.new()
	playground.name = "ParkPlayground"
	park.add_child(playground)
	var flowerbeds := Node3D.new()
	flowerbeds.name = "ParkFlowerbeds"
	park.add_child(flowerbeds)
	var lamps := Node3D.new()
	lamps.name = "ParkLamps"
	park.add_child(lamps)
	var path_material := _material(Color(0.66, 0.63, 0.54), 0.94)
	var edge_material := _material(Color(0.37, 0.39, 0.35), 0.9)
	var wood := _material(Color(0.39, 0.23, 0.13), 0.82)
	var metal := _material(Color(0.16, 0.20, 0.23), 0.48)
	var flower_colors: Array[Color] = [Color(0.86, 0.34, 0.42), Color(0.94, 0.70, 0.28), Color(0.68, 0.48, 0.82)]
	# Дорожки образуют центральную ось, поперечную связь и прогулочную петлю.
	_box(paths, Vector3(7.0, 0.12, 72.0), Vector3(180.0, 0.13, 180.0), path_material)
	_box(paths, Vector3(98.0, 0.12, 6.0), Vector3(180.0, 0.13, 180.0), path_material)
	_box(paths, Vector3(6.0, 0.12, 42.0), Vector3(148.0, 0.13, 180.0), path_material)
	_box(paths, Vector3(6.0, 0.12, 42.0), Vector3(212.0, 0.13, 180.0), path_material)
	_box(paths, Vector3(70.0, 0.12, 5.0), Vector3(180.0, 0.13, 160.0), path_material)
	_box(paths, Vector3(70.0, 0.12, 5.0), Vector3(180.0, 0.13, 200.0), path_material)
	for bench_index in range(6):
		var side := -1.0 if bench_index % 2 == 0 else 1.0
		var row_index := float(bench_index / 2)
		var bench_x := 157.0 + row_index * 23.0
		var bench_z := 169.0 if side < 0.0 else 191.0
		var bench := Node3D.new()
		bench.name = "ParkBench_%02d" % bench_index
		bench.position = Vector3(bench_x, 0.0, bench_z)
		benches.add_child(bench)
		_box(bench, Vector3(2.4, 0.16, 0.72), Vector3(0.0, 0.78, 0.0), wood)
		_box(bench, Vector3(2.4, 0.72, 0.14), Vector3(0.0, 1.15, 0.29), wood)
		for leg_x in [-0.88, 0.88]:
			_box(bench, Vector3(0.14, 0.72, 0.14), Vector3(leg_x, 0.38, -0.12), metal)
			_box(bench, Vector3(0.14, 0.72, 0.14), Vector3(leg_x, 0.38, 0.28), metal)
	# Игровая зона: качели и горка — декоративные объекты без вмешательства в физику.
	_box(playground, Vector3(27.0, 0.12, 20.0), Vector3(180.0, 0.16, 180.0), _material(Color(0.47, 0.48, 0.40), 0.98))
	var swing_frame := Node3D.new()
	swing_frame.name = "SwingSet"
	swing_frame.position = Vector3(171.0, 0.0, 178.0)
	playground.add_child(swing_frame)
	for frame_x in [-3.0, 3.0]:
		_box(swing_frame, Vector3(0.18, 3.5, 0.18), Vector3(frame_x, 1.75, 0.0), metal)
		_box(swing_frame, Vector3(0.18, 3.5, 0.18), Vector3(frame_x, 1.75, 2.4), metal)
	_box(swing_frame, Vector3(6.6, 0.20, 2.8), Vector3(0.0, 3.48, 1.2), metal)
	for swing_index in range(2):
		var swing_x := -1.25 + float(swing_index) * 2.5
		for chain_z in [0.55, 1.85]:
			_box(swing_frame, Vector3(0.055, 1.65, 0.055), Vector3(swing_x, 2.55, chain_z), metal)
		_box(swing_frame, Vector3(1.05, 0.14, 0.42), Vector3(swing_x, 1.68, 1.2), wood)
	var slide := Node3D.new()
	slide.name = "PlaygroundSlide"
	slide.position = Vector3(190.0, 0.0, 181.0)
	playground.add_child(slide)
	_box(slide, Vector3(0.18, 2.8, 0.18), Vector3(-1.0, 1.4, -1.0), metal)
	_box(slide, Vector3(0.18, 2.8, 0.18), Vector3(1.0, 1.4, -1.0), metal)
	_box(slide, Vector3(2.5, 0.18, 2.2), Vector3(0.0, 2.85, -1.0), wood)
	var ramp := _box(slide, Vector3(1.5, 0.16, 4.0), Vector3(0.0, 1.25, 1.1), _material(Color(0.22, 0.48, 0.68), 0.42))
	ramp.rotation.x = deg_to_rad(-24.0)
	for bed_index in range(8):
		var angle := TAU * float(bed_index) / 8.0
		var bed := Node3D.new()
		bed.name = "Flowerbed_%02d" % bed_index
		bed.position = Vector3(180.0 + cos(angle) * 43.0, 0.0, 180.0 + sin(angle) * 31.0)
		flowerbeds.add_child(bed)
		_box(bed, Vector3(5.2, 0.34, 3.2), Vector3.ZERO, edge_material)
		_box(bed, Vector3(4.7, 0.20, 2.7), Vector3(0.0, 0.24, 0.0), _material(Color(0.20, 0.28, 0.16)))
		for flower_index in range(5):
			var flower_mesh := SphereMesh.new()
			flower_mesh.radius = 0.28
			flower_mesh.height = 0.48
			var flower_node := MeshInstance3D.new()
			flower_node.mesh = flower_mesh
			flower_node.material_override = _material(flower_colors[(bed_index + flower_index) % flower_colors.size()], 0.72)
			flower_node.position = Vector3(-1.5 + float(flower_index) * 0.72, 0.58, 0.0 if flower_index % 2 == 0 else 0.55)
			bed.add_child(flower_node)
	var lamp_glow := _material(Color(1.0, 0.78, 0.48), 0.32, true)
	lamp_glow.emission_energy_multiplier = 1.3
	for lamp_index in range(6):
		var lamp_angle := TAU * float(lamp_index) / 6.0
		var lamp := Node3D.new()
		lamp.name = "ParkLamp_%02d" % lamp_index
		lamp.position = Vector3(180.0 + cos(lamp_angle) * 34.0, 0.0, 180.0 + sin(lamp_angle) * 27.0)
		lamps.add_child(lamp)
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = 0.07
		post_mesh.bottom_radius = 0.11
		post_mesh.height = 2.7
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = metal
		post.position.y = 1.35
		lamp.add_child(post)
		_box(lamp, Vector3(0.48, 0.20, 0.48), Vector3(0.0, 2.78, 0.0), lamp_glow)
	var shrub_material := _material(Color(0.18, 0.34, 0.20), 0.94)
	for shrub_index in range(10):
		var shrub_angle := TAU * float(shrub_index) / 10.0
		var shrub_mesh := SphereMesh.new()
		shrub_mesh.radius = 1.15
		shrub_mesh.height = 1.5
		var shrub := MeshInstance3D.new()
		shrub.mesh = shrub_mesh
		shrub.material_override = shrub_material
		shrub.position = Vector3(180.0 + cos(shrub_angle) * 49.0, 0.72, 180.0 + sin(shrub_angle) * 34.0)
		park.add_child(shrub)

func _add_building(pos: Vector3, zone: int, footprint := Vector2(24.0, 22.0), forced_height := -1.0) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	world_root.add_child(root)
	var height := forced_height
	if height < 0.0:
		match zone:
			1: height = rng.randf_range(7.0, 15.0)
			2: height = rng.randf_range(8.0, 21.0)
			3: height = rng.randf_range(48.0, 95.0)
			_: height = rng.randf_range(18.0, 48.0)
	var hue := _base_city_hue + rng.randf_range(-0.15, 0.15)
	var saturation := rng.randf_range(0.12, 0.38)
	var value := rng.randf_range(0.50, 0.78)
	if zone == 1: value = rng.randf_range(0.62, 0.84)
	if zone == 2: saturation = rng.randf_range(0.04, 0.20)
	var facade := Color.from_hsv(fposmod(hue, 1.0), saturation, value)
	if zone == 3: facade = Color(0.30, 0.38, 0.48)
	var body := _box(root, Vector3(footprint.x, height, footprint.y), Vector3(0.0, height * 0.5, 0.0), _city_surface_material(facade, "facade", 0.86, 6.0), true)
	var roof_color := facade.darkened(0.28)
	_box(root, Vector3(footprint.x + 1.0, 0.65, footprint.y + 1.0), Vector3(0.0, height + 0.30, 0.0), _city_surface_material(roof_color, "concrete", 0.92, 4.0))
	var architecture := Node3D.new()
	architecture.name = "ArchitectureDetails"
	root.add_child(architecture)
	var trim := _material(facade.darkened(0.34), 0.62)
	# Вертикальные пилястры и межэтажные пояса разбивают большие пустые фасады.
	if zone != 3 and height > 9.0:
		for edge_x in [-1.0, 1.0]:
			_box(architecture, Vector3(0.34, height, 0.34), Vector3(edge_x * (footprint.x * 0.5 - 0.28), height * 0.5, -footprint.y * 0.5 - 0.16), trim)
			_box(architecture, Vector3(0.34, height, 0.34), Vector3(edge_x * (footprint.x * 0.5 - 0.28), height * 0.5, footprint.y * 0.5 + 0.16), trim)
		for floor_y in range(1, int(floor(height / 4.0))):
			var band_y := float(floor_y) * 4.0
			_box(architecture, Vector3(footprint.x + 0.28, 0.16, 0.22), Vector3(0.0, band_y, -footprint.y * 0.5 - 0.14), trim)
			_box(architecture, Vector3(footprint.x + 0.28, 0.16, 0.22), Vector3(0.0, band_y, footprint.y * 0.5 + 0.14), trim)
			_box(architecture, Vector3(0.22, 0.16, footprint.y + 0.28), Vector3(footprint.x * 0.5 + 0.14, band_y, 0.0), trim)
			_box(architecture, Vector3(0.22, 0.16, footprint.y + 0.28), Vector3(-footprint.x * 0.5 - 0.14, band_y, 0.0), trim)
	# Низкий парапет и угловые вертикальные акценты формируют силуэт крыши.
	_box(architecture, Vector3(footprint.x + 0.5, 0.48, 0.24), Vector3(0.0, height + 0.86, -footprint.y * 0.5), trim)
	_box(architecture, Vector3(footprint.x + 0.5, 0.48, 0.24), Vector3(0.0, height + 0.86, footprint.y * 0.5), trim)
	for edge_x in [-1.0, 1.0]:
		_box(architecture, Vector3(0.24, 0.48, footprint.y + 0.5), Vector3(edge_x * (footprint.x * 0.5), height + 0.86, 0.0), trim)
	# На жилых домах — небольшие балконы с плитой и ограждением.
	if zone == 2 and height > 10.0:
		var balcony_count := 2 if height < 16.0 else 3
		for balcony_index in range(balcony_count):
			var balcony_y := 5.2 + float(balcony_index) * 4.1
			if balcony_y > height - 2.0:
				continue
			var balcony_x := -footprint.x * 0.18 if balcony_index % 2 == 0 else footprint.x * 0.18
			_box(architecture, Vector3(footprint.x * 0.38, 0.16, 1.15), Vector3(balcony_x, balcony_y, -footprint.y * 0.5 - 0.62), trim)
			_box(architecture, Vector3(footprint.x * 0.38, 0.10, 0.10), Vector3(balcony_x, balcony_y + 0.88, -footprint.y * 0.5 - 1.12), _material(Color(0.72, 0.76, 0.78), 0.32))
			for rail_x in [-1.0, 1.0]:
				_box(architecture, Vector3(0.09, 0.88, 0.10), Vector3(balcony_x + rail_x * footprint.x * 0.19, balcony_y + 0.44, -footprint.y * 0.5 - 1.12), trim)
	# Крышные вентиляционные блоки добавляют узнаваемые технические детали.
	if zone <= 2:
		var unit_material := _material(Color(0.34, 0.38, 0.40), 0.72)
		for unit_index in range(2):
			var unit_x := -footprint.x * 0.24 + float(unit_index) * footprint.x * 0.48
			_box(architecture, Vector3(2.4, 1.05, 1.8), Vector3(unit_x, height + 1.12, footprint.y * 0.16), unit_material)
			_box(architecture, Vector3(1.7, 0.12, 0.16), Vector3(unit_x, height + 1.72, footprint.y * 0.16), trim)
	var glass := _material(Color(0.15, 0.28, 0.38), 0.22, true)
	var glass_height := clampf(height * 0.52, 2.2, 14.0)
	var glass_width := footprint.x * 0.70
	var win := _box(root, Vector3(glass_width, glass_height, 0.15), Vector3(0.0, height * 0.57, -footprint.y * 0.5 - 0.09), glass)
	window_nodes.append(win)
	# Повторяющиеся оконные блоки на четырёх фасадах: один MultiMesh вместо
	# сотен отдельных узлов, чтобы добавить глубину здания без лишних draw calls.
	var window_mesh := BoxMesh.new()
	window_mesh.size = Vector3(1.65, 1.35, 0.12)
	var window_multi := MultiMesh.new()
	window_multi.transform_format = MultiMesh.TRANSFORM_3D
	window_multi.mesh = window_mesh
	var window_transforms: Array[Transform3D] = []
	var columns := maxi(2, int(floor(footprint.x / 5.0)))
	var floors := clampi(int(floor(height / 3.8)), 1, 18)
	for floor_index in range(floors):
		var window_y := 2.0 + float(floor_index) * 3.65
		if window_y > height - 1.1: continue
		for column_index in range(columns):
			var window_x := -footprint.x * 0.5 + 2.5 + float(column_index) * (footprint.x - 5.0) / float(maxi(columns - 1, 1))
			window_transforms.append(Transform3D(Basis.IDENTITY, Vector3(window_x, window_y, -footprint.y * 0.5 - 0.13)))
			window_transforms.append(Transform3D(Basis(Vector3.UP, PI), Vector3(window_x, window_y, footprint.y * 0.5 + 0.13)))
			window_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(footprint.x * 0.5 + 0.13, window_y, -footprint.y * 0.5 + 2.5 + float(column_index) * maxf(0.0, footprint.y - 5.0) / float(maxi(columns - 1, 1)))))
			window_transforms.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-footprint.x * 0.5 - 0.13, window_y, -footprint.y * 0.5 + 2.5 + float(column_index) * maxf(0.0, footprint.y - 5.0) / float(maxi(columns - 1, 1)))))
	window_multi.instance_count = window_transforms.size()
	for window_index in range(window_transforms.size()):
		window_multi.set_instance_transform(window_index, window_transforms[window_index])
	var facade_windows := MultiMeshInstance3D.new()
	facade_windows.name = "FacadeWindowGrid"
	facade_windows.multimesh = window_multi
	facade_windows.material_override = glass
	facade_windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(facade_windows)
	window_nodes.append(facade_windows)
	building_specs.append({"root": root, "size": footprint, "height": height, "zone": zone})
	return root




func _add_city_plaza_furniture() -> void:
	var plaza := Node3D.new()
	plaza.name = "CityPlazaFurniture"
	world_root.add_child(plaza)
	var stone := _material(Color(0.52, 0.53, 0.50), 0.92)
	var dark := _material(Color(0.13, 0.18, 0.20), 0.48)
	var wood := _material(Color(0.43, 0.27, 0.16), 0.82)
	var glass := _material(Color(0.18, 0.34, 0.40), 0.24, true)
	var canopy := _material(Color(0.78, 0.67, 0.48), 0.78)
	# Небольшой павильон с прилавком, витриной и козырьком.
	var kiosk := Node3D.new()
	kiosk.name = "PlazaKiosk"
	kiosk.position = Vector3(-23.0, 0.0, -22.0)
	plaza.add_child(kiosk)
	_box(kiosk, Vector3(7.0, 3.2, 5.2), Vector3(0.0, 1.6, 0.0), stone)
	_box(kiosk, Vector3(5.8, 1.35, 0.16), Vector3(0.0, 2.0, 2.68), glass)
	_box(kiosk, Vector3(7.8, 0.22, 6.0), Vector3(0.0, 3.32, 0.0), dark)
	_box(kiosk, Vector3(7.4, 0.16, 1.4), Vector3(0.0, 2.55, 3.15), canopy)
	_box(kiosk, Vector3(5.8, 0.16, 0.45), Vector3(0.0, 1.05, 2.82), wood)
	var kiosk_sign := Label3D.new()
	kiosk_sign.name = "KioskSign"
	kiosk_sign.text = "КАФЕ • НАПИТКИ"
	kiosk_sign.font_size = 26
	kiosk_sign.pixel_size = 0.012
	kiosk_sign.position = Vector3(0.0, 2.95, 2.78)
	kiosk_sign.modulate = Color(0.96, 0.93, 0.83)
	kiosk.add_child(kiosk_sign)
	# Пергола с опорами и ламелями над зоной отдыха.
	var pergola := Node3D.new()
	pergola.name = "PlazaPergola"
	pergola.position = Vector3(22.0, 0.0, -21.0)
	plaza.add_child(pergola)
	for px in [-4.0, 4.0]:
		for pz in [-2.4, 2.4]:
			_box(pergola, Vector3(0.18, 3.0, 0.18), Vector3(px, 1.5, pz), dark)
	_box(pergola, Vector3(8.5, 0.18, 5.4), Vector3(0.0, 3.05, 0.0), wood)
	for slat_index in range(9):
		var slat_x := -3.8 + float(slat_index) * 0.95
		_box(pergola, Vector3(0.10, 0.12, 5.1), Vector3(slat_x, 3.20, 0.0), canopy)
	# Скамейки по краям площади, не перекрывающие фонтан и главные проходы.
	var seating := Node3D.new()
	seating.name = "PlazaBenches"
	plaza.add_child(seating)
	for bench_index in range(4):
		var bench := Node3D.new()
		bench.name = "PlazaBench_%02d" % bench_index
		bench.position = Vector3(-20.0 + float(bench_index % 2) * 40.0, 0.0, 22.0 + float(bench_index / 2) * 7.0)
		seating.add_child(bench)
		_box(bench, Vector3(3.0, 0.16, 0.72), Vector3(0.0, 0.78, 0.0), wood)
		_box(bench, Vector3(3.0, 0.68, 0.14), Vector3(0.0, 1.12, 0.28), wood)
		for leg_x in [-1.15, 1.15]:
			_box(bench, Vector3(0.14, 0.72, 0.14), Vector3(leg_x, 0.38, -0.10), dark)
	# Урны у мест отдыха.
	var bins := Node3D.new()
	bins.name = "PlazaBins"
	plaza.add_child(bins)
	for bin_index in range(2):
		var bin := Node3D.new()
		bin.name = "PlazaBin_%02d" % bin_index
		bin.position = Vector3(-7.0 + float(bin_index) * 14.0, 0.0, 29.0)
		bins.add_child(bin)
		_box(bin, Vector3(0.62, 1.05, 0.62), Vector3(0.0, 0.55, 0.0), dark)
		_box(bin, Vector3(0.72, 0.12, 0.72), Vector3(0.0, 1.12, 0.0), stone)

func _add_city_outdoor_fitness() -> void:
	var fitness := Node3D.new()
	fitness.name = "CityOutdoorFitness"
	fitness.position = Vector3(112.0, 0.0, -25.0)
	world_root.add_child(fitness)
	var rubber := _material(Color(0.18, 0.25, 0.27), 0.96)
	var rubber_edge := _material(Color(0.90, 0.64, 0.22), 0.76)
	var steel := _material(Color(0.12, 0.16, 0.19), 0.38)
	var grip := _material(Color(0.30, 0.38, 0.40), 0.52)
	_box(fitness, Vector3(23.0, 0.22, 17.0), Vector3(0.0, 0.14, 0.0), rubber)
	_box(fitness, Vector3(23.0, 0.10, 0.22), Vector3(0.0, 0.31, -8.35), rubber_edge)
	_box(fitness, Vector3(23.0, 0.10, 0.22), Vector3(0.0, 0.31, 8.35), rubber_edge)
	_box(fitness, Vector3(0.22, 0.10, 17.0), Vector3(-11.35, 0.31, 0.0), rubber_edge)
	_box(fitness, Vector3(0.22, 0.10, 17.0), Vector3(11.35, 0.31, 0.0), rubber_edge)
	# Турник с двумя перекладинами разной высоты.
	var pull_up := Node3D.new()
	pull_up.name = "PullUpStation"
	pull_up.position = Vector3(-6.0, 0.0, -3.2)
	fitness.add_child(pull_up)
	for post_x in [-1.25, 1.25]:
		_box(pull_up, Vector3(0.16, 2.45, 0.16), Vector3(post_x, 1.23, 0.0), steel)
	_box(pull_up, Vector3(2.65, 0.12, 0.12), Vector3(0.0, 2.42, 0.0), grip)
	_box(pull_up, Vector3(2.65, 0.12, 0.12), Vector3(0.0, 1.72, 0.0), grip)
	# Параллельные брусья.
	var bars := Node3D.new()
	bars.name = "ParallelBarsStation"
	bars.position = Vector3(2.2, 0.0, -3.0)
	fitness.add_child(bars)
	for bar_x in [-0.85, 0.85]:
		for support_z in [-1.35, 1.35]:
			_box(bars, Vector3(0.14, 1.05, 0.14), Vector3(bar_x, 0.53, support_z), steel)
		_box(bars, Vector3(0.12, 0.12, 3.05), Vector3(bar_x, 1.05, 0.0), grip)
	# Низкое балансировочное бревно с контрастными торцами.
	var balance := Node3D.new()
	balance.name = "BalanceBeamStation"
	balance.position = Vector3(-5.0, 0.0, 4.7)
	fitness.add_child(balance)
	_box(balance, Vector3(5.2, 0.22, 0.48), Vector3(0.0, 0.72, 0.0), grip)
	for end_x in [-2.35, 2.35]:
		_box(balance, Vector3(0.18, 0.18, 0.62), Vector3(end_x, 0.72, 0.0), rubber_edge)
	for support_x in [-1.8, 1.8]:
		_box(balance, Vector3(0.18, 0.65, 0.18), Vector3(support_x, 0.34, 0.0), steel)
	# Две ступени для простых упражнений.
	var steps := Node3D.new()
	steps.name = "StepPlatformStation"
	steps.position = Vector3(4.5, 0.0, 4.4)
	fitness.add_child(steps)
	_box(steps, Vector3(2.6, 0.28, 1.9), Vector3(0.0, 0.28, 0.0), grip)
	_box(steps, Vector3(2.6, 0.28, 1.9), Vector3(0.0, 0.70, -2.4), grip)
	_box(steps, Vector3(2.8, 0.08, 2.1), Vector3(0.0, 0.46, 0.0), rubber_edge)
	_box(steps, Vector3(2.8, 0.08, 2.1), Vector3(0.0, 0.88, -2.4), rubber_edge)
	var info := Label3D.new()
	info.name = "FitnessSign"
	info.text = "OUTDOOR FITNESS"
	info.font_size = 30
	info.pixel_size = 0.012
	info.position = Vector3(0.0, 3.0, -7.7)
	info.modulate = Color(0.95, 0.96, 0.90)
	fitness.add_child(info)


func _add_city_riverside_prom() -> void:
	var promenade := Node3D.new()
	promenade.name = "CityRiversidePromenade"
	promenade.position = Vector3(0.0, 0.0, 0.0)
	world_root.add_child(promenade)
	var paving := _city_surface_material(Color(0.72, 0.69, 0.60), "paving", 0.94, 24.0)
	var edge := _material(Color(0.30, 0.34, 0.34), 0.78)
	var metal := _material(Color(0.12, 0.17, 0.19), 0.42)
	var wood := _material(Color(0.38, 0.27, 0.18), 0.84)
	# Непрерывная прогулочная дорожка вдоль северного берега.
	_box(promenade, Vector3(640.0, 0.18, 7.0), Vector3(0.0, 0.02, 331.0), paving)
	_box(promenade, Vector3(640.0, 0.12, 0.28), Vector3(0.0, 0.14, 327.35), edge)
	_box(promenade, Vector3(640.0, 0.12, 0.28), Vector3(0.0, 0.14, 334.65), edge)
	# Низкие секции ограждения защищают край у воды, оставляя проходы.
	for section in range(16):
		var section_x := -300.0 + float(section) * 40.0
		for post_x in [section_x, section_x + 38.0]:
			_box(promenade, Vector3(0.16, 1.0, 0.16), Vector3(post_x, 0.62, 324.0), metal)
		_box(promenade, Vector3(38.0, 0.10, 0.12), Vector3(section_x + 19.0, 1.02, 324.0), wood)
	# Ритм фонарей и озеленения делает набережную читаемой ночью.
	for fixture_index in range(8):
		var fixture_x := -280.0 + float(fixture_index) * 80.0
		var lamp := Node3D.new()
		lamp.name = "PromenadeLamp_%02d" % fixture_index
		lamp.position = Vector3(fixture_x, 0.0, 336.0)
		promenade.add_child(lamp)
		_box(lamp, Vector3(0.22, 3.2, 0.22), Vector3(0.0, 1.6, 0.0), metal)
		_box(lamp, Vector3(1.0, 0.12, 0.42), Vector3(0.36, 3.12, -0.02), edge)
		var planter := Node3D.new()
		planter.name = "PromenadePlanter_%02d" % fixture_index
		planter.position = Vector3(fixture_x + 22.0, 0.0, 336.0)
		promenade.add_child(planter)
		_box(planter, Vector3(3.2, 0.48, 2.4), Vector3(0.0, 0.24, 0.0), wood)
		for shrub_x in [-0.85, 0.0, 0.85]:
			var shrub := MeshInstance3D.new()
			var shrub_mesh := SphereMesh.new()
			shrub_mesh.radius = 0.62
			shrub_mesh.height = 1.0
			shrub.mesh = shrub_mesh
			shrub.material_override = _material(Color(0.18, 0.34, 0.20), 0.96)
			shrub.position = Vector3(shrub_x, 0.82, 0.0)
			planter.add_child(shrub)
	# Выделенная велополоса отделяет велосипедное движение от пешеходной части.
	var cycle_lane := Node3D.new()
	cycle_lane.name = "PromenadeCycleLane"
	promenade.add_child(cycle_lane)
	var lane_surface := _material(Color(0.20, 0.39, 0.38), 0.88)
	var lane_marking := _material(Color(0.88, 0.90, 0.84), 0.72)
	_box(cycle_lane, Vector3(640.0, 0.025, 2.0), Vector3(0.0, 0.13, 330.0), lane_surface)
	# Непрерывные краевые линии и прерывистая осевая разметка.
	for edge_z in [328.98, 331.02]:
		_box(cycle_lane, Vector3(640.0, 0.035, 0.09), Vector3(0.0, 0.16, edge_z), lane_marking)
	for dash_index in range(32):
		var dash_x := -310.0 + float(dash_index) * 20.0
		_box(cycle_lane, Vector3(8.0, 0.035, 0.055), Vector3(dash_x, 0.16, 330.0), lane_marking)


	# Небольшие сервисные стойки позволяют обслужить велосипед прямо на маршруте.
	for repair_index in range(2):
		var repair := Node3D.new()
		repair.name = "PromenadeBikeRepair_%02d" % repair_index
		repair.position = Vector3(-240.0 + float(repair_index) * 480.0, 0.0, 335.8)
		promenade.add_child(repair)
		var repair_metal := _material(Color(0.16, 0.23, 0.25), 0.46)
		var repair_accent := _material(Color(0.86, 0.66, 0.28), 0.62)
		_box(repair, Vector3(0.18, 1.65, 0.18), Vector3(0.0, 0.83, 0.0), repair_metal)
		_box(repair, Vector3(0.82, 0.12, 0.18), Vector3(0.0, 1.62, 0.0), repair_metal)
		_box(repair, Vector3(0.16, 0.72, 0.16), Vector3(0.62, 0.36, 0.0), repair_accent)
		_box(repair, Vector3(0.52, 0.10, 0.30), Vector3(0.62, 0.08, 0.0), repair_metal)
		var repair_label := Label3D.new()
		repair_label.name = "RepairLabel"
		repair_label.text = "BIKE\nSERVICE"
		repair_label.font_size = 18
		repair_label.pixel_size = 0.009
		repair_label.position = Vector3(0.0, 2.0, 0.0)
		repair_label.modulate = Color(0.96, 0.94, 0.82)
		repair.add_child(repair_label)


func _add_city_riverside_viewpoint() -> void:
	var viewpoint := Node3D.new()
	viewpoint.name = "CityRiversideViewpoint"
	viewpoint.position = Vector3(0.0, 0.0, 0.0)
	world_root.add_child(viewpoint)
	var deck_material := _material(Color(0.42, 0.31, 0.21), 0.82)
	var stone := _material(Color(0.48, 0.50, 0.48), 0.92)
	var metal := _material(Color(0.13, 0.18, 0.20), 0.44)
	var glass := _material(Color(0.18, 0.38, 0.43), 0.22, true)
	# Небольшая смотровая площадка примыкает к прогулочной дорожке.
	_box(viewpoint, Vector3(26.0, 0.24, 12.0), Vector3(0.0, 0.18, 344.0), deck_material)
	_box(viewpoint, Vector3(4.0, 0.14, 3.6), Vector3(0.0, 0.10, 336.2), stone)
	# Пологий доступный въезд соединяет прогулочную дорожку со смотровой площадкой.
	var access_ramp := Node3D.new()
	access_ramp.name = "ViewpointAccessibleRamp"
	viewpoint.add_child(access_ramp)
	var ramp_surface := _box(access_ramp, Vector3(4.0, 0.12, 4.0), Vector3(0.0, 0.16, 337.8), stone)
	ramp_surface.rotation.x = deg_to_rad(-1.4)
	var tactile := _material(Color(0.82, 0.68, 0.40), 0.88)
	for tactile_index in range(5):
		_box(access_ramp, Vector3(0.12, 0.025, 0.48), Vector3(-0.48 + float(tactile_index) * 0.24, 0.245, 335.65), tactile)
	var handrail := _material(Color(0.20, 0.25, 0.27), 0.48)
	for rail_x in [-2.15, 2.15]:
		for support_z in [336.3, 339.2]:
			_box(access_ramp, Vector3(0.10, 0.82, 0.10), Vector3(rail_x, 0.56, support_z), handrail)
		_box(access_ramp, Vector3(0.10, 0.10, 3.2), Vector3(rail_x, 0.98, 337.8), handrail)
	# Перила по внешнему краю и бокам площадки.
	for x in [-12.5, -6.25, 0.0, 6.25, 12.5]:
		_box(viewpoint, Vector3(0.14, 1.15, 0.14), Vector3(x, 0.86, 349.5), metal)
	_box(viewpoint, Vector3(26.0, 0.12, 0.14), Vector3(0.0, 1.38, 349.5), metal)
	for z in [340.0, 348.0]:
		for x in [-12.8, 12.8]:
			_box(viewpoint, Vector3(0.14, 1.15, 0.14), Vector3(x, 0.86, z), metal)
	# Две скамейки обращены к воде, не перекрывая вход с дорожки.
	for bench_index in range(2):
		var bench := Node3D.new()
		bench.name = "ViewpointBench_%02d" % bench_index
		bench.position = Vector3(-6.0 + float(bench_index) * 12.0, 0.0, 341.0)
		viewpoint.add_child(bench)
		_box(bench, Vector3(3.2, 0.16, 0.72), Vector3(0.0, 0.82, 0.0), deck_material)
		_box(bench, Vector3(3.2, 0.72, 0.14), Vector3(0.0, 1.18, 0.28), deck_material)
		for leg_x in [-1.25, 1.25]:
			_box(bench, Vector3(0.14, 0.76, 0.14), Vector3(leg_x, 0.4, -0.08), metal)
	# Информационная панель отмечает смотровую точку.
	var information := Node3D.new()
	information.name = "ViewpointInformation"
	information.position = Vector3(0.0, 0.0, 338.8)
	viewpoint.add_child(information)
	_box(information, Vector3(3.8, 2.0, 0.16), Vector3(0.0, 2.0, 0.0), glass)
	_box(information, Vector3(4.2, 0.16, 0.32), Vector3(0.0, 3.08, 0.0), metal)
	var label := Label3D.new()
	label.name = "ViewpointLabel"
	label.text = "RIVERSIDE VIEW"
	label.font_size = 24
	label.pixel_size = 0.012
	label.position = Vector3(0.0, 2.0, -0.12)
	label.modulate = Color(0.94, 0.97, 0.94)
	information.add_child(label)
	# Велопарковка у входа подчёркивает связь набережной с веломаршрутом.
	var rack := Node3D.new()
	rack.name = "ViewpointBikeRack"
	rack.position = Vector3(16.0, 0.0, 338.0)
	viewpoint.add_child(rack)
	for rack_index in range(4):
		var rack_x := float(rack_index) * 0.85
		_box(rack, Vector3(0.10, 0.72, 0.10), Vector3(rack_x, 0.36, 0.0), metal)
		_box(rack, Vector3(0.10, 0.72, 0.10), Vector3(rack_x, 0.36, 0.72), metal)
		_box(rack, Vector3(0.10, 0.10, 0.82), Vector3(rack_x, 0.72, 0.36), metal)

func _add_city_bus_terminal() -> void:
	var terminal := Node3D.new()
	terminal.name = "CityBusTerminal"
	terminal.position = Vector3(-145.0, 0.0, 132.0)
	world_root.add_child(terminal)
	var concrete := _material(Color(0.47, 0.49, 0.48), 0.92)
	var dark_metal := _material(Color(0.12, 0.16, 0.19), 0.46)
	var glass := _material(Color(0.18, 0.34, 0.42), 0.18, true)
	var roof := _material(Color(0.16, 0.25, 0.30), 0.5)
	var warm := _material(Color(0.95, 0.68, 0.30), 0.35, true)
	# Небольшой зал ожидания с панорамным остеклением и навесом.
	var hall := Node3D.new()
	hall.name = "TerminalHall"
	terminal.add_child(hall)
	_box(hall, Vector3(19.0, 4.8, 8.0), Vector3(0.0, 2.4, -7.0), concrete)
	_box(hall, Vector3(17.2, 3.2, 0.16), Vector3(0.0, 2.35, -2.88), glass)
	for x in [-8.7, -4.4, 0.0, 4.4, 8.7]:
		_box(hall, Vector3(0.16, 3.6, 0.22), Vector3(x, 2.35, -2.78), dark_metal)
	_box(hall, Vector3(21.0, 0.42, 9.5), Vector3(0.0, 4.9, -7.0), roof)
	_box(hall, Vector3(5.2, 0.22, 0.28), Vector3(0.0, 3.95, -2.65), warm)
	# Посадочная площадка, два автобусных кармана и защищённые навесы.
	var platforms := Node3D.new()
	platforms.name = "TerminalPlatforms"
	terminal.add_child(platforms)
	# Общая бетонная площадка принадлежит терминалу, чтобы контейнер платформ
	# содержал ровно два посадочных кармана, используемых маршрутным автобусом.
	_box(terminal, Vector3(34.0, 0.20, 17.0), Vector3(0.0, 0.12, 7.0), concrete)
	for bay_index in range(2):
		var bay_x := -9.0 + float(bay_index) * 18.0
		var bay := Node3D.new()
		bay.name = "BusBay_%02d" % (bay_index + 1)
		bay.position = Vector3(bay_x, 0.0, 7.0)
		platforms.add_child(bay)
		_box(bay, Vector3(12.5, 0.16, 5.2), Vector3(0.0, 0.24, 0.0), roof)
		for support_x in [-5.7, 5.7]:
			_box(bay, Vector3(0.16, 3.1, 0.16), Vector3(support_x, 1.65, -1.9), dark_metal)
			_box(bay, Vector3(0.16, 3.1, 0.16), Vector3(support_x, 1.65, 1.9), dark_metal)
		_box(bay, Vector3(11.0, 0.12, 0.12), Vector3(0.0, 1.2, 2.1), dark_metal)
		_box(bay, Vector3(2.8, 1.1, 0.14), Vector3(0.0, 2.15, -2.35), glass)
	# Посадочные номера и понятная навигация.
	var sign_material := _material(Color(0.025, 0.16, 0.20), 0.42)
	for sign_index in range(2):
		var sign_root := Node3D.new()
		sign_root.name = "BaySign_%02d" % (sign_index + 1)
		sign_root.position = Vector3(-9.0 + float(sign_index) * 18.0, 0.0, 12.0)
		terminal.add_child(sign_root)
		_box(sign_root, Vector3(2.4, 1.45, 0.18), Vector3(0.0, 3.4, 0.0), sign_material)
		var sign_label := Label3D.new()
		sign_label.text = "АВТОБУС  %d" % (sign_index + 1)
		sign_label.font_size = 28
		sign_label.pixel_size = 0.012
		sign_label.position = Vector3(0.0, 3.4, -0.12)
		sign_label.modulate = Color(0.94, 0.97, 0.94)
		sign_root.add_child(sign_label)
	# Пешеходная связь с существующими остановками и стойка велопарковки.
	_box(terminal, Vector3(4.0, 0.10, 28.0), Vector3(0.0, 0.08, -22.0), concrete)
	var bike_rack := Node3D.new()
	bike_rack.name = "BikeRack"
	bike_rack.position = Vector3(13.5, 0.0, -7.0)
	terminal.add_child(bike_rack)
	for rack_index in range(4):
		var rack_x := float(rack_index) * 1.25
		_box(bike_rack, Vector3(0.08, 0.85, 0.08), Vector3(rack_x, 0.48, 0.0), dark_metal)
		_box(bike_rack, Vector3(0.08, 0.85, 0.08), Vector3(rack_x, 0.48, 1.0), dark_metal)
	_box(bike_rack, Vector3(4.0, 0.08, 1.0), Vector3(1.9, 0.9, 0.5), dark_metal)

func _add_city_bus_stop_shelters() -> void:
	var metal := _material(Color(0.12, 0.18, 0.21), 0.42)
	var glass := _material(Color(0.22, 0.40, 0.46), 0.22, true)
	var roof := _material(Color(0.10, 0.22, 0.28), 0.48)
	var bench_wood := _material(Color(0.42, 0.29, 0.18), 0.82)
	var sign_glow := _material(Color(0.90, 0.68, 0.30), 0.38, true)
	for stop_index in range(2):
		var direction := -1.0 if stop_index == 0 else 1.0
		var stop := Node3D.new()
		stop.name = "CityBusStop_%02d" % (stop_index + 1)
		stop.position = Vector3(direction * 145.0, 0.0, 104.0)
		world_root.add_child(stop)
		# Навес открыт со стороны тротуара и обращён к автобусной полосе.
		for support_x in [-3.6, 3.6]:
			for support_z in [-1.15, 1.15]:
				_box(stop, Vector3(0.14, 2.65, 0.14), Vector3(support_x, 1.35, support_z), metal)
		_box(stop, Vector3(8.0, 0.20, 3.0), Vector3(0.0, 2.78, 0.0), roof)
		_box(stop, Vector3(7.5, 1.65, 0.10), Vector3(0.0, 1.45, 1.12), glass)
		for frame_x in [-3.72, 0.0, 3.72]:
			_box(stop, Vector3(0.10, 1.8, 0.16), Vector3(frame_x, 1.45, 1.10), metal)
		# Скамья и небольшая информационная панель.
		_box(stop, Vector3(4.2, 0.16, 0.62), Vector3(0.0, 0.72, 0.18), bench_wood)
		_box(stop, Vector3(4.2, 0.62, 0.14), Vector3(0.0, 1.02, 0.48), bench_wood)
		var post := Node3D.new()
		post.name = "StopInformationPost"
		post.position = Vector3(-4.65, 0.0, -0.75)
		stop.add_child(post)
		_box(post, Vector3(0.12, 3.0, 0.12), Vector3(0.0, 1.5, 0.0), metal)
		_box(post, Vector3(1.0, 1.55, 0.16), Vector3(0.0, 2.72, 0.0), roof)
		var route_label := Label3D.new()
		route_label.text = "АВТОБУС\n01"
		route_label.font_size = 24
		route_label.pixel_size = 0.012
		route_label.position = Vector3(0.0, 2.78, -0.11)
		route_label.modulate = Color(0.98, 0.92, 0.72)
		post.add_child(route_label)
		_box(stop, Vector3(0.9, 0.06, 3.0), Vector3(0.0, 0.12, -2.35), sign_glow)

func _add_special_building(label: String, pos: Vector3, footprint: Vector2, height: float, color: Color) -> void:
	var root := _add_building(pos, 1, footprint, height)
	root.name = "CityDistrict_" + label.replace(" ", "_")
	var front_z := -footprint.y * 0.5 - 0.16
	var storefront := Node3D.new()
	storefront.name = "StorefrontDetails"
	root.add_child(storefront)
	var frame := _material(color.darkened(0.42), 0.48)
	var glass := _material(Color(0.10, 0.25, 0.34), 0.16, true)
	var warm_glass := _material(Color(0.48, 0.58, 0.55), 0.22, true)
	# Панорамные витрины первого этажа с тонкими стойками и цоколем.
	var pane_width := maxf(2.4, footprint.x * 0.25)
	for index in range(3):
		var pane_x := (float(index) - 1.0) * (pane_width + 0.34)
		_box(storefront, Vector3(pane_width, 2.65, 0.16), Vector3(pane_x, 1.75, front_z), glass if index != 1 else warm_glass)
		_box(storefront, Vector3(0.12, 2.95, 0.22), Vector3(pane_x - pane_width * 0.5, 1.72, front_z - 0.04), frame)
		_box(storefront, Vector3(0.12, 2.95, 0.22), Vector3(pane_x + pane_width * 0.5, 1.72, front_z - 0.04), frame)
		_box(storefront, Vector3(pane_width + 0.22, 0.14, 0.24), Vector3(pane_x, 0.30, front_z - 0.05), frame)
		# Тонкий козырёк над каждой витриной с контрастной передней кромкой.
		var awning_color := _material(color.lightened(0.16), 0.68)
		_box(storefront, Vector3(pane_width + 0.82, 0.16, 1.18), Vector3(pane_x, 3.18, front_z - 0.72), awning_color)
		_box(storefront, Vector3(pane_width + 0.82, 0.30, 0.12), Vector3(pane_x, 3.02, front_z - 1.28), frame)
		for support_x in [-1.0, 1.0]:
			_box(storefront, Vector3(0.10, 0.52, 0.10), Vector3(pane_x + support_x * (pane_width * 0.5 + 0.24), 2.82, front_z - 1.18), frame)
	# Центральная входная дверь, ручка и небольшая ступень.
	_box(storefront, Vector3(1.35, 2.55, 0.20), Vector3(0.0, 1.62, front_z - 0.16), _material(Color(0.12, 0.19, 0.23), 0.25))
	_box(storefront, Vector3(0.055, 0.62, 0.08), Vector3(0.48, 1.55, front_z - 0.30), _material(Color(0.82, 0.72, 0.48), 0.28))
	_box(storefront, Vector3(3.2, 0.22, 1.25), Vector3(0.0, 3.20, front_z - 0.62), _material(color, 0.62))
	_box(storefront, Vector3(footprint.x * 0.72, 0.20, 0.34), Vector3(0.0, 3.92, front_z - 0.22), frame)
	var sign_label := Label3D.new()
	sign_label.text = label
	sign_label.font_size = 48
	sign_label.pixel_size = 0.012
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.position = Vector3(0.0, 4.0, front_z - 0.45)
	sign_label.modulate = Color(1.0, 0.92, 0.68)
	storefront.add_child(sign_label)
	# Небольшие уличные светильники подчёркивают вход и витрины.
	var sconce_material := _material(Color(1.0, 0.72, 0.40), 0.25, true)
	sconce_material.emission_energy_multiplier = 0.8
	for lamp_x in [-footprint.x * 0.34, footprint.x * 0.34]:
		_box(storefront, Vector3(0.32, 0.42, 0.18), Vector3(lamp_x, 3.0, front_z - 0.25), sconce_material)
	var kind := "hotel" if label == "ГОСТИНИЦА" else ("cafe" if label == "КАФЕ" else "shop")
	if label == "АВТОСАЛОН": kind = "dealership"
	elif label == "ПРОКАТ": kind = "rental"
	elif label == "АВТОСЕРВИС": kind = "car_service"
	elif label == "АДМИНИСТРАЦИЯ АЭРОПОРТА": kind = "airport_office"
	interactions.append({"name": label, "kind": kind, "position": Vector3(pos.x, 0.0, pos.z - footprint.y * 0.5 - 10.0)})
	
func _add_tree(pos: Vector3) -> void:
	tree_points.append(pos)   # сами деревья рисует city_look.gd

func _add_street_lights() -> void:
	var pole_material := _material(Color(0.18, 0.20, 0.23), 0.45)
	var housing_material := _material(Color(0.075, 0.09, 0.11), 0.48)
	for x in [-80.0, 80.0]:
		for z in [-210.0, -35.0, 140.0, 245.0]:
			var pole_root := Node3D.new()
			pole_root.name = "CityStreetLamp_%02d" % street_lights.size()
			pole_root.position = Vector3(x + 12.0, 0.0, z + 12.0)
			world_root.add_child(pole_root)
			var pole := CylinderMesh.new()
			pole.top_radius = 0.10
			pole.bottom_radius = 0.16
			pole.height = 6.5
			var pole_mesh := MeshInstance3D.new()
			pole_mesh.mesh = pole
			pole_mesh.material_override = pole_material
			pole_mesh.position.y = 3.25
			pole_root.add_child(pole_mesh)
			_box(pole_root, Vector3(1.35, 0.12, 0.14), Vector3(0.58, 6.20, 0.0), pole_material, false)
			_box(pole_root, Vector3(0.88, 0.20, 0.62), Vector3(1.04, 6.08, 0.0), housing_material, false)
			var glow_material := _material(Color(1.0, 0.78, 0.52), 0.25, true)
			glow_material.emission_energy_multiplier = 0.08
			var bulb_mesh := SphereMesh.new()
			bulb_mesh.radius = 0.22
			bulb_mesh.height = 0.44
			var bulb := MeshInstance3D.new()
			bulb.mesh = bulb_mesh
			bulb.material_override = glow_material
			bulb.position = Vector3(1.04, 5.91, 0.0)
			pole_root.add_child(bulb)
			street_lamp_glow_materials.append(glow_material)
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(1.04, 5.85, 0.0)
			lamp.light_color = Color(1.0, 0.78, 0.52)
			lamp.light_energy = 0.8
			lamp.omni_range = 18.0
			lamp.visible = false
			pole_root.add_child(lamp)
			street_lights.append(lamp)

func _add_city_transit_and_parking() -> void:
	var frame_material := _material(Color(0.13, 0.17, 0.20), 0.48)
	var glass_material := _material(Color(0.30, 0.48, 0.56), 0.22)
	var bench_material := _material(Color(0.34, 0.25, 0.17), 0.78)
	var board_material := _material(Color(0.035, 0.18, 0.23), 0.54)
	# Обе остановки стоят на одной стороне прямого автобусного коридора.
	var stop_positions := [Vector3(-145.0, 0.0, 94.0), Vector3(145.0, 0.0, 94.0)]
	for index in range(stop_positions.size()):
		var stop_root := Node3D.new()
		stop_root.name = "CityBusStop_%02d" % (index + 1)
		stop_root.position = stop_positions[index]
		world_root.add_child(stop_root)
		_box(stop_root, Vector3(8.2, 0.18, 2.85), Vector3(0.0, 3.10, 0.0), frame_material, false)
		for side in [-1.0, 1.0]:
			_box(stop_root, Vector3(0.14, 3.0, 0.14), Vector3(side * 3.90, 1.50, -1.25), frame_material, false)
			_box(stop_root, Vector3(0.14, 2.82, 0.14), Vector3(side * 3.90, 1.41, 1.25), frame_material, false)
			_box(stop_root, Vector3(0.10, 2.52, 1.95), Vector3(side * 3.90, 1.43, 0.0), glass_material, false)
		_box(stop_root, Vector3(7.5, 0.10, 0.12), Vector3(0.0, 1.12, -1.20), frame_material, false)
		_box(stop_root, Vector3(3.9, 0.30, 0.68), Vector3(0.2, 0.76, 0.40), bench_material, false)
		for leg_x in [-1.45, 1.75]:
			_box(stop_root, Vector3(0.12, 0.70, 0.12), Vector3(leg_x, 0.37, 0.40), frame_material, false)
		_box(stop_root, Vector3(1.10, 1.55, 0.16), Vector3(-4.65, 1.35, 0.0), board_material, false)
		var route_label := Label3D.new()
		route_label.text = "BUS\nLINE 1"
		route_label.font_size = 34
		route_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		route_label.pixel_size = 0.009
		route_label.modulate = Color(0.92, 0.98, 1.0)
		route_label.position = Vector3(-4.65, 1.35, 0.10)
		stop_root.add_child(route_label)
		var timetable := Label3D.new()
		timetable.text = "CENTRE  •  PARK"
		timetable.font_size = 22
		timetable.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		timetable.pixel_size = 0.007
		timetable.modulate = Color(0.90, 0.94, 0.88)
		timetable.position = Vector3(0.0, 2.0, -1.36)
		stop_root.add_child(timetable)
	# Небольшая общественная парковка рядом с торговым кварталом.
	var parking_root := Node3D.new()
	parking_root.name = "CityPublicParking"
	parking_root.position = Vector3(160.0, 0.0, 121.5)
	world_root.add_child(parking_root)
	_box(parking_root, Vector3(108.0, 0.10, 25.0), Vector3.ZERO, _material(Color(0.09, 0.10, 0.11), 0.96), false)
	var bay_transforms: Array[Transform3D] = []
	for index in range(11):
		var x: float = -49.0 + float(index) * 9.8
		bay_transforms.append(Transform3D(Basis.IDENTITY, Vector3(160.0 + x, 0.075, 121.0)))
	_add_city_marking_multimesh(bay_transforms, Vector3(0.13, 0.035, 18.0), _material(Color(0.88, 0.90, 0.86), 0.86), "CityParkingBayLines")
	var parking_sign := Node3D.new()
	parking_sign.position = Vector3(-51.0, 0.0, 0.0)
	parking_root.add_child(parking_sign)
	_box(parking_sign, Vector3(0.16, 3.8, 0.16), Vector3(0.0, 1.9, 0.0), frame_material, false)
	_box(parking_sign, Vector3(1.45, 1.55, 0.14), Vector3(0.0, 3.65, 0.0), board_material, false)
	var p_label := Label3D.new()
	p_label.text = "P"
	p_label.font_size = 58
	p_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	p_label.pixel_size = 0.010
	p_label.modulate = Color(0.96, 0.98, 1.0)
	p_label.position = Vector3(0.0, 3.65, -0.09)
	parking_sign.add_child(p_label)
	var charger_material := _material(Color(0.11, 0.18, 0.20), 0.5)
	var charger_light := _material(Color(0.10, 0.78, 0.46), 0.35, true)
	charger_light.emission_energy_multiplier = 0.7
	for charger_x in [-35.0, 35.0]:
		_box(parking_root, Vector3(0.68, 1.45, 0.52), Vector3(charger_x, 0.80, 8.5), charger_material, false)
		_box(parking_root, Vector3(0.25, 0.12, 0.06), Vector3(charger_x, 1.25, 8.20), charger_light, false)
	# Несколько припаркованных машин заполняют часть парковочных мест.
	parked_city_vehicles.clear()
	var parked_colors := [Color(0.22, 0.36, 0.58), Color(0.68, 0.68, 0.62), Color(0.16, 0.18, 0.20), Color(0.56, 0.20, 0.16)]
	var parking_slots := [-44.1, -14.7, 14.7, 44.1]
	for index in range(parking_slots.size()):
		var parked_data := _create_city_vehicle(30 + index, parked_colors[index])
		var parked_node: Node3D = parked_data.node
		parked_node.position = Vector3(160.0 + parking_slots[index], 0.0, 121.5)
		parked_node.rotation.y = PI * 0.5
		for lamp in parked_data.front_lamps:
			(lamp as MeshInstance3D).visible = false
		for lamp in parked_data.brake_lamps:
			(lamp as MeshInstance3D).visible = false
		for lamp in parked_data.hazard_lamps:
			(lamp as MeshInstance3D).visible = false
		parked_city_vehicles.append(parked_data)
	_create_city_route_bus()

func _create_city_route_bus() -> void:
	city_buses.clear()
	var bus := Node3D.new()
	bus.name = "CityRouteBus_01"
	world_root.add_child(bus)
	var body_material := _material(Color(0.84, 0.86, 0.82), 0.46)
	var lower_material := _material(Color(0.12, 0.18, 0.23), 0.58)
	var stripe_material := _material(Color(0.04, 0.46, 0.39), 0.40)
	var glass_material := _material(Color(0.08, 0.17, 0.22), 0.18)
	var rubber_material := _material(Color(0.025, 0.03, 0.035), 0.94)
	var hub_material := _material(Color(0.53, 0.57, 0.60), 0.30)
	var white_light := _material(Color(0.90, 0.96, 1.0), 0.28, true)
	var red_light := _material(Color(0.85, 0.035, 0.025), 0.30, true)
	var amber_light := _material(Color(1.0, 0.38, 0.035), 0.30, true)
	white_light.emission_energy_multiplier = 0.60
	red_light.emission_energy_multiplier = 0.85
	amber_light.emission_energy_multiplier = 0.65
	_box(bus, Vector3(8.8, 1.95, 2.34), Vector3(0.0, 1.55, 0.0), body_material, false)
	_box(bus, Vector3(8.55, 0.24, 2.40), Vector3(-0.05, 2.63, 0.0), body_material, false)
	_box(bus, Vector3(8.65, 0.32, 2.42), Vector3(0.0, 0.70, 0.0), lower_material, false)
	_box(bus, Vector3(8.56, 0.24, 2.44), Vector3(0.0, 1.02, 0.0), stripe_material, false)
	_box(bus, Vector3(0.10, 0.94, 2.05), Vector3(4.43, 2.10, 0.0), glass_material, false)
	_box(bus, Vector3(0.10, 0.82, 2.04), Vector3(-4.43, 2.12, 0.0), glass_material, false)
	var door_nodes: Array[MeshInstance3D] = []
	for side in [-1.0, 1.0]:
		for window_index in range(4):
			var window_x: float = -2.80 + float(window_index) * 1.55
			_box(bus, Vector3(1.30, 0.82, 0.055), Vector3(window_x, 2.08, side * 1.19), glass_material, false)
		# Двери есть с обеих сторон, чтобы автобус оставался читаемым при движении туда и обратно.
		var door := _box(bus, Vector3(0.82, 1.54, 0.065), Vector3(2.34, 1.77, side * 1.205), lower_material, false)
		door.visible = false
		door_nodes.append(door)
		var door_window := _box(bus, Vector3(0.68, 0.60, 0.075), Vector3(2.34, 2.20, side * 1.205), glass_material, false)
		door_window.visible = false
		door_nodes.append(door_window)
	var wheels: Array[MeshInstance3D] = []
	for axle_x in [-2.85, 0.0, 2.85]:
		for side in [-1.0, 1.0]:
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.46
			wheel_mesh.bottom_radius = 0.46
			wheel_mesh.height = 0.30
			wheel_mesh.radial_segments = 14
			var wheel := MeshInstance3D.new()
			wheel.mesh = wheel_mesh
			wheel.material_override = rubber_material
			wheel.position = Vector3(axle_x, 0.48, side * 1.18)
			wheel.rotation_degrees.x = 90.0
			bus.add_child(wheel)
			wheels.append(wheel)
			var hub_mesh := CylinderMesh.new()
			hub_mesh.top_radius = 0.20
			hub_mesh.bottom_radius = 0.20
			hub_mesh.height = 0.315
			hub_mesh.radial_segments = 12
			var hub := MeshInstance3D.new()
			hub.mesh = hub_mesh
			hub.material_override = hub_material
			hub.position = wheel.position
			hub.rotation_degrees.x = 90.0
			bus.add_child(hub)
	var front_lamps: Array[MeshInstance3D] = []
	var brake_lamps: Array[MeshInstance3D] = []
	var indicators: Array[MeshInstance3D] = []
	for side in [-1.0, 1.0]:
		front_lamps.append(_box(bus, Vector3(0.12, 0.22, 0.32), Vector3(4.46, 1.38, side * 0.82), white_light, false))
		brake_lamps.append(_box(bus, Vector3(0.12, 0.24, 0.32), Vector3(-4.46, 1.38, side * 0.82), red_light, false))
		indicators.append(_box(bus, Vector3(0.14, 0.18, 0.20), Vector3(4.45, 1.12, side * 1.02), amber_light, false))
		indicators.append(_box(bus, Vector3(0.14, 0.18, 0.20), Vector3(-4.45, 1.12, side * 1.02), amber_light, false))
	_box(bus, Vector3(0.10, 0.24, 1.80), Vector3(4.48, 0.91, 0.0), lower_material, false)
	_box(bus, Vector3(0.10, 0.24, 1.80), Vector3(-4.48, 0.91, 0.0), lower_material, false)
	var destination := Label3D.new()
	destination.text = "CITY LOOP  ·  1"
	destination.font_size = 30
	destination.pixel_size = 0.010
	destination.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	destination.modulate = Color(0.92, 0.98, 0.88)
	destination.position = Vector3(0.0, 3.05, 0.0)
	bus.add_child(destination)
	bus.position = Vector3(-145.0, 0.0, 87.0)
	city_buses.append({
		"node": bus,
		"coordinate": -145.0,
		"direction": 1.0,
		"speed": 0.0,
		"base_speed": 7.6,
		"stop_timer": 0.0,
		"wheel_nodes": wheels,
		"front_lamps": front_lamps,
		"brake_lamps": brake_lamps,
		"indicators": indicators,
		"door_nodes": door_nodes
	})

func _update_city_buses(delta: float) -> void:
	for bus_data in city_buses:
		var bus: Node3D = bus_data.node
		if not is_instance_valid(bus):
			continue
		var stop_timer := float(bus_data.stop_timer)
		if stop_timer > 0.0:
			stop_timer = maxf(0.0, stop_timer - delta)
			bus_data.stop_timer = stop_timer
			bus_data.speed = 0.0
			for lamp in bus_data.brake_lamps:
				(lamp as MeshInstance3D).visible = true
			for door in bus_data.door_nodes:
				(door as MeshInstance3D).visible = true
			var flash := int(city_seconds * 2.0) % 2 == 0
			for lamp in bus_data.indicators:
				(lamp as MeshInstance3D).visible = flash
			if stop_timer <= 0.0:
				for door in bus_data.door_nodes:
					(door as MeshInstance3D).visible = false
				for lamp in bus_data.indicators:
					(lamp as MeshInstance3D).visible = false
				var next_direction := -float(bus_data.direction)
				bus_data.direction = next_direction
				bus.rotation.y = PI if next_direction < 0.0 else 0.0
			continue
		var direction := float(bus_data.direction)
		var coordinate := float(bus_data.coordinate)
		var destination_x := 145.0 if direction > 0.0 else -145.0
		var distance_to_stop := maxf(0.0, (destination_x - coordinate) * direction)
		var target_speed := float(bus_data.base_speed)
		if distance_to_stop < 11.0:
			var approach_speed := sqrt(2.0 * 2.6 * maxf(0.0, distance_to_stop - 1.2))
			target_speed = minf(target_speed, approach_speed)
		# Автобус тоже уступает пешеходам, которые уже находятся на переходе.
		for crossing_data in crossing_pedestrians:
			if not bool(crossing_data.active):
				continue
			var crossing_person: Node3D = crossing_data.node
			var crossing_gap := Vector2(bus.position.x - crossing_person.position.x, bus.position.z - crossing_person.position.z).length()
			if crossing_gap < 14.0:
				var crossing_safe_speed := sqrt(2.0 * 6.0 * maxf(0.0, crossing_gap - 6.5))
				target_speed = minf(target_speed, crossing_safe_speed)
		var speed := move_toward(float(bus_data.speed), target_speed, (5.0 if target_speed < float(bus_data.speed) else 2.6) * delta)
		var next_coordinate := coordinate + direction * speed * delta
		var arrived := (direction > 0.0 and next_coordinate >= destination_x) or (direction < 0.0 and next_coordinate <= destination_x)
		if arrived:
			next_coordinate = destination_x
			speed = 0.0
			bus_data.stop_timer = 4.0
			for door in bus_data.door_nodes:
				(door as MeshInstance3D).visible = true
			for lamp in bus_data.brake_lamps:
				(lamp as MeshInstance3D).visible = true
			var terminal_flash := int(city_seconds * 2.0) % 2 == 0
			for lamp in bus_data.indicators:
				(lamp as MeshInstance3D).visible = terminal_flash
		for wheel in bus_data.wheel_nodes:
			(wheel as MeshInstance3D).rotate_z(direction * speed * delta / 0.46)
		for lamp in bus_data.brake_lamps:
			(lamp as MeshInstance3D).visible = target_speed + 0.6 < float(bus_data.speed) or arrived
		for lamp in bus_data.front_lamps:
			(lamp as MeshInstance3D).visible = clock_hours < 6.5 or clock_hours > 19.0
		bus_data.coordinate = next_coordinate
		bus_data.speed = speed
		bus.position = Vector3(next_coordinate, 0.0, 87.0)
		if arrived:
			var flash := int(city_seconds * 2.0) % 2 == 0
			for lamp in bus_data.indicators:
				(lamp as MeshInstance3D).visible = flash

func _add_city_sign() -> void:
	var sign_root := Node3D.new()
	sign_root.position = Vector3(0.0, 0.0, 292.0)
	world_root.add_child(sign_root)
	var panel := _box(sign_root, Vector3(34.0, 5.0, 0.8), Vector3(0.0, 7.0, 0.0), _material(Color(0.08, 0.23, 0.28)))
	var label := Label3D.new()
	label.text = "%s  ·  %s" % [city_name.to_upper(), airport_code]
	label.font_size = 48
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 7.0, -0.55)
	label.modulate = Color(0.92, 0.96, 0.91)
	sign_root.add_child(label)

func _add_city_road_markings() -> void:
	var yellow := _material(Color(0.92, 0.72, 0.20), 0.82)
	var white := _material(Color(0.88, 0.90, 0.88), 0.88)
	var dash_transforms: Array[Transform3D] = []
	var crosswalk_transforms: Array[Transform3D] = []
	var horizontal_stop_transforms: Array[Transform3D] = []
	var vertical_stop_transforms: Array[Transform3D] = []
	var horizontal_solid_transforms: Array[Transform3D] = []
	var vertical_solid_transforms: Array[Transform3D] = []
	var arrow_stems: Array[Transform3D] = []
	var arrow_heads: Array[Transform3D] = []
	# Пунктир на обычных улицах и двойная сплошная между встречными потоками
	# на центральных проспектах.
	for road_z in [-250.0, 250.0]:
		for index in range(40):
			var x := -310.0 + float(index) * 16.0
			if absf(x - 80.0) < 14.0 or absf(x + 80.0) < 14.0:
				continue
			dash_transforms.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.085, road_z)))
	for road_x in [-250.0, 250.0]:
		for index in range(40):
			var z := -310.0 + float(index) * 16.0
			if absf(z - 80.0) < 14.0 or absf(z + 80.0) < 14.0:
				continue
			dash_transforms.append(Transform3D(Basis.IDENTITY, Vector3(road_x, 0.085, z)))
	for road_center in [-80.0, 80.0]:
		for index in range(40):
			var along_x := -310.0 + float(index) * 16.0
			if absf(along_x - 80.0) < 14.0 or absf(along_x + 80.0) < 14.0:
				continue
			horizontal_solid_transforms.append(Transform3D(Basis.IDENTITY, Vector3(along_x, 0.087, road_center - 0.42)))
			horizontal_solid_transforms.append(Transform3D(Basis.IDENTITY, Vector3(along_x, 0.087, road_center + 0.42)))
			var along_z := -310.0 + float(index) * 16.0
			if absf(along_z - 80.0) < 14.0 or absf(along_z + 80.0) < 14.0:
				continue
			vertical_solid_transforms.append(Transform3D(Basis.IDENTITY, Vector3(road_center - 0.42, 0.087, along_z)))
			vertical_solid_transforms.append(Transform3D(Basis.IDENTITY, Vector3(road_center + 0.42, 0.087, along_z)))
	# Пешеходные переходы и стоп-линии вокруг четырёх центральных перекрёстков.
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			for approach in [-11.5, 11.5]:
				var stripe_x: float = float(cross_x) + float(approach)
				for stripe in range(7):
					var stripe_z: float = float(cross_z) - 6.0 + float(stripe) * 2.0
					crosswalk_transforms.append(Transform3D(Basis.IDENTITY, Vector3(stripe_x, 0.09, stripe_z)))
				var stripe_z2: float = float(cross_z) + float(approach)
				for stripe2 in range(7):
					var stripe_x2: float = float(cross_x) - 6.0 + float(stripe2) * 2.0
					crosswalk_transforms.append(Transform3D(Basis.IDENTITY, Vector3(stripe_x2, 0.09, stripe_z2)))
				horizontal_stop_transforms.append(Transform3D(Basis.IDENTITY, Vector3(cross_x + signf(approach) * 8.0, 0.09, cross_z)))
				vertical_stop_transforms.append(Transform3D(Basis.IDENTITY, Vector3(cross_x, 0.09, cross_z + signf(approach) * 8.0)))
	# Дополняем пешеходные переходы на восьми внешних перекрёстках,
	# где уже установлены знаки STOP и дорожные камеры.
	for intersection_x in [-250.0, 250.0]:
		for lane_z in [-80.0, 80.0]:
			for approach in [-11.5, 11.5]:
				var stripe_x: float = float(intersection_x) + float(approach)
				for stripe in range(7):
					var stripe_z: float = float(lane_z) - 6.0 + float(stripe) * 2.0
					crosswalk_transforms.append(Transform3D(Basis.IDENTITY, Vector3(stripe_x, 0.09, stripe_z)))
				var stripe_z2: float = float(lane_z) + float(approach)
				for stripe2 in range(7):
					var stripe_x2: float = float(intersection_x) - 6.0 + float(stripe2) * 2.0
					crosswalk_transforms.append(Transform3D(Basis.IDENTITY, Vector3(stripe_x2, 0.09, stripe_z2)))
	for intersection_z in [-250.0, 250.0]:
		for lane_x in [-80.0, 80.0]:
			for approach in [-11.5, 11.5]:
				var stripe_x: float = float(lane_x) + float(approach)
				for stripe in range(7):
					var stripe_z: float = float(intersection_z) - 6.0 + float(stripe) * 2.0
					crosswalk_transforms.append(Transform3D(Basis.IDENTITY, Vector3(stripe_x, 0.09, stripe_z)))
				var stripe_z2: float = float(intersection_z) + float(approach)
				for stripe2 in range(7):
					var stripe_x2: float = float(lane_x) - 6.0 + float(stripe2) * 2.0
					crosswalk_transforms.append(Transform3D(Basis.IDENTITY, Vector3(stripe_x2, 0.09, stripe_z2)))
	_add_city_marking_multimesh(dash_transforms, Vector3(5.2, 0.035, 0.16), yellow, "CityLaneCenterLines")
	_add_city_marking_multimesh(horizontal_solid_transforms, Vector3(16.0, 0.035, 0.14), yellow, "CityHorizontalDoubleSolidLines")
	_add_city_marking_multimesh(vertical_solid_transforms, Vector3(0.14, 0.035, 16.0), yellow, "CityVerticalDoubleSolidLines")
	_add_city_marking_multimesh(crosswalk_transforms, Vector3(0.82, 0.035, 0.92), white, "CityPedestrianCrossings")
	_add_city_marking_multimesh(horizontal_stop_transforms, Vector3(0.20, 0.035, 14.5), white, "CityHorizontalStopLines")
	_add_city_marking_multimesh(vertical_stop_transforms, Vector3(14.5, 0.035, 0.20), white, "CityVerticalStopLines")
	# Направляющие стрелки перед центральными перекрёстками.
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			_append_city_direction_arrow(arrow_stems, arrow_heads, Vector3(cross_x - 18.0, 0.105, cross_z - 3.0), Vector2(1.0, 0.0))
			_append_city_direction_arrow(arrow_stems, arrow_heads, Vector3(cross_x + 18.0, 0.105, cross_z + 3.0), Vector2(-1.0, 0.0))
			_append_city_direction_arrow(arrow_stems, arrow_heads, Vector3(cross_x - 3.0, 0.105, cross_z - 18.0), Vector2(0.0, 1.0))
			_append_city_direction_arrow(arrow_stems, arrow_heads, Vector3(cross_x + 3.0, 0.105, cross_z + 18.0), Vector2(0.0, -1.0))
	_add_city_marking_multimesh(arrow_stems, Vector3(3.2, 0.04, 0.22), white, "CityDirectionArrowStems")
	_add_city_marking_multimesh(arrow_heads, Vector3(1.35, 0.04, 0.22), white, "CityDirectionArrowHeads")

func _add_city_curb_and_tactile_details() -> void:
	var curb_material := _material(Color(0.68, 0.70, 0.68), 0.92)
	var tactile_material := _material(Color(0.88, 0.68, 0.30), 0.86)
	var curb_transforms: Array[Transform3D] = []
	var tactile_transforms: Array[Transform3D] = []
	# Светлые кромки визуально отделяют проезжую часть от тротуаров.
	for road_x in [-250.0, -80.0, 80.0, 250.0]:
		for side in [-1.0, 1.0]:
			for segment in range(32):
				var z := -310.0 + float(segment) * 20.0
				if absf(z - 80.0) < 22.0 or absf(z + 80.0) < 22.0:
					continue
				curb_transforms.append(Transform3D(Basis.IDENTITY, Vector3(road_x + side * 9.05, 0.105, z)))
	for road_z in [-250.0, -80.0, 80.0, 250.0]:
		for side in [-1.0, 1.0]:
			for segment in range(32):
				var x := -310.0 + float(segment) * 20.0
				if absf(x - 80.0) < 22.0 or absf(x + 80.0) < 22.0:
					continue
				curb_transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 0.105, road_z + side * 9.05)))
	_add_city_marking_multimesh(curb_transforms, Vector3(0.22, 0.07, 17.0), curb_material, "CityRoadEdgeCurbs")
	# Тактильные полосы обозначают подход к переходам на четырёх перекрёстках.
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			for side_x in [-1.0, 1.0]:
				for side_z in [-1.0, 1.0]:
					var pad_center := Vector3(cross_x + side_x * 11.5, 0.0825, cross_z + side_z * 9.8)
					for rib in range(7):
						var rib_x := -0.9 + float(rib) * 0.30
						tactile_transforms.append(Transform3D(Basis.IDENTITY, pad_center + Vector3(rib_x, 0.0, 0.0)))
	# Тактильные полосы также ведут к переходам на внешних STOP-перекрёстках.
	for intersection_x in [-250.0, 250.0]:
		for lane_z in [-80.0, 80.0]:
			for side_x in [-1.0, 1.0]:
				for side_z in [-1.0, 1.0]:
					var pad_center := Vector3(intersection_x + side_x * 11.5, 0.0825, lane_z + side_z * 9.8)
					for rib in range(7):
						var rib_x := -0.9 + float(rib) * 0.30
						tactile_transforms.append(Transform3D(Basis.IDENTITY, pad_center + Vector3(rib_x, 0.0, 0.0)))
	for intersection_z in [-250.0, 250.0]:
		for lane_x in [-80.0, 80.0]:
			for side_x in [-1.0, 1.0]:
				for side_z in [-1.0, 1.0]:
					var pad_center := Vector3(lane_x + side_x * 11.5, 0.0825, intersection_z + side_z * 9.8)
					for rib in range(7):
						var rib_x := -0.9 + float(rib) * 0.30
						tactile_transforms.append(Transform3D(Basis.IDENTITY, pad_center + Vector3(rib_x, 0.0, 0.0)))
	_add_city_marking_multimesh(tactile_transforms, Vector3(0.12, 0.045, 1.65), tactile_material, "CityTactileCrossingPads")

func _add_city_drainage_details() -> void:
	var grate_frame_material := _material(Color(0.16, 0.19, 0.20), 0.72)
	var grate_bar_material := _material(Color(0.35, 0.39, 0.40), 0.58)
	var grate_frames: Array[Transform3D] = []
	var grate_bars: Array[Transform3D] = []
	# Ливневые решётки повторяются вдоль бордюров, но не попадают на переходы.
	for road_x in [-250.0, -80.0, 80.0, 250.0]:
		for side in [-1.0, 1.0]:
			for road_z in [-270.0, -135.0, 135.0, 270.0]:
				var center := Vector3(road_x + side * 6.7, 0.112, road_z)
				grate_frames.append(Transform3D(Basis.IDENTITY, center))
				for bar_index in range(7):
					var bar_z := -0.39 + float(bar_index) * 0.13
					grate_bars.append(Transform3D(Basis.IDENTITY, center + Vector3(0.0, 0.027, bar_z)))
	for road_z in [-250.0, -80.0, 80.0, 250.0]:
		for side in [-1.0, 1.0]:
			for road_x in [-270.0, -135.0, 135.0, 270.0]:
				var center := Vector3(road_x, 0.112, road_z + side * 6.7)
				var rotated := Basis(Vector3.UP, PI * 0.5)
				grate_frames.append(Transform3D(rotated, center))
				for bar_index in range(7):
					var bar_x := -0.39 + float(bar_index) * 0.13
					grate_bars.append(Transform3D(rotated, center + Vector3(bar_x, 0.027, 0.0)))
	_add_city_marking_multimesh(grate_frames, Vector3(0.52, 0.045, 1.05), grate_frame_material, "CityStormDrainFrames")
	_add_city_marking_multimesh(grate_bars, Vector3(0.48, 0.025, 0.045), grate_bar_material, "CityStormDrainBars")

	# Люки вынесены в отдельный instanced mesh: один общий ресурс вместо множества узлов.
	var cover_mesh := CylinderMesh.new()
	cover_mesh.top_radius = 0.52
	cover_mesh.bottom_radius = 0.52
	cover_mesh.height = 0.065
	cover_mesh.radial_segments = 16
	var cover_transforms: Array[Transform3D] = []
	for road_x in [-250.0, -80.0, 80.0, 250.0]:
		for road_z in [-165.0, 165.0]:
			cover_transforms.append(Transform3D(Basis.IDENTITY, Vector3(road_x + 4.3, 0.115, road_z)))
	for road_z in [-250.0, -80.0, 80.0, 250.0]:
		for road_x in [-165.0, 165.0]:
			cover_transforms.append(Transform3D(Basis.IDENTITY, Vector3(road_x, 0.115, road_z + 4.3)))
	var covers := MultiMesh.new()
	covers.transform_format = MultiMesh.TRANSFORM_3D
	covers.mesh = cover_mesh
	covers.instance_count = cover_transforms.size()
	for index in range(cover_transforms.size()):
		covers.set_instance_transform(index, cover_transforms[index])
	var cover_instance := MultiMeshInstance3D.new()
	cover_instance.name = "CityManholeCovers"
	cover_instance.multimesh = covers
	cover_instance.material_override = _material(Color(0.30, 0.33, 0.34), 0.78)
	cover_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(cover_instance)

func _append_city_direction_arrow(stems: Array[Transform3D], heads: Array[Transform3D], position: Vector3, direction: Vector2) -> void:
	var angle := atan2(direction.y, direction.x)
	var arrow_basis := Basis(Vector3.UP, -angle)
	var forward := Vector3(direction.x, 0.0, direction.y)
	var tip := position + forward * 1.55
	stems.append(Transform3D(arrow_basis, position - forward * 0.35))
	for side in [-1.0, 1.0]:
		var arm_direction := (-direction).rotated(side * 0.68)
		var arm_basis := Basis(Vector3.UP, -atan2(arm_direction.y, arm_direction.x))
		var arm_forward := Vector3(arm_direction.x, 0.0, arm_direction.y)
		heads.append(Transform3D(arm_basis, tip + arm_forward * 0.58))

func _add_city_marking_multimesh(transforms: Array[Transform3D], size: Vector3, material: Material, node_name: String) -> void:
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
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(instance)

func _add_city_enforcement_cameras() -> void:
	# Камеры — визуальные дорожные комплексы: корпус, объектив, табличка и опора.
	var camera_body := _material(Color(0.16, 0.20, 0.24), 0.38)
	var camera_lens := _material(Color(0.10, 0.34, 0.48), 0.22, true)
	var pole_material := _material(Color(0.28, 0.31, 0.33), 0.55)
	var sign_material := _material(Color(0.92, 0.92, 0.86), 0.78)
	var camera_spots := [
		Vector3(91.0, 0.0, 70.0), Vector3(-91.0, 0.0, -70.0),
		Vector3(70.0, 0.0, -91.0), Vector3(-70.0, 0.0, 91.0),
		Vector3(241.0, 0.0, 70.0), Vector3(-241.0, 0.0, -70.0)
	]
	for index in range(camera_spots.size()):
		var spot: Vector3 = camera_spots[index]
		var rig := Node3D.new()
		rig.name = "TrafficEnforcementCamera_%02d" % index
		rig.position = spot
		world_root.add_child(rig)
		var pole := CylinderMesh.new()
		pole.top_radius = 0.10
		pole.bottom_radius = 0.15
		pole.height = 5.2
		var pole_node := MeshInstance3D.new()
		pole_node.mesh = pole
		pole_node.material_override = pole_material
		pole_node.position.y = 2.6
		pole_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(pole_node)
		_box(rig, Vector3(0.78, 0.42, 0.48), Vector3(0.0, 5.15, 0.0), camera_body)
		_box(rig, Vector3(0.20, 0.16, 0.08), Vector3(0.0, 5.15, -0.27), camera_lens)
		_box(rig, Vector3(0.95, 0.62, 0.08), Vector3(0.0, 4.25, 0.0), sign_material)
		var label := Label3D.new()
		label.text = "КАМЕРА\nКОНТРОЛЬ"
		label.font_size = 24
		label.pixel_size = 0.012
		label.position = Vector3(0.0, 4.20, -0.055)
		label.modulate = Color(0.08, 0.12, 0.16)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		rig.add_child(label)
		rig.rotation.y = float(index % 4) * PI * 0.5
	# Полицейская машина появляется только после зарегистрированного нарушения.
	police_response_node = Node3D.new()
	police_response_node.name = "CityPoliceResponse"
	police_response_node.visible = false
	world_root.add_child(police_response_node)
	_box(police_response_node, Vector3(2.0, 0.72, 4.1), Vector3(0.0, 0.72, 0.0), _material(Color(0.88, 0.90, 0.92), 0.42))
	_box(police_response_node, Vector3(1.82, 0.68, 2.15), Vector3(0.0, 1.35, -0.05), _material(Color(0.10, 0.17, 0.24), 0.35))
	_box(police_response_node, Vector3(2.02, 0.12, 1.45), Vector3(0.0, 1.78, 0.0), _material(Color(0.12, 0.16, 0.20), 0.3))
	_box(police_response_node, Vector3(0.62, 0.16, 0.24), Vector3(-0.43, 1.86, 0.0), _material(Color(0.12, 0.34, 1.0), 0.28, true))
	_box(police_response_node, Vector3(0.62, 0.16, 0.24), Vector3(0.43, 1.86, 0.0), _material(Color(1.0, 0.12, 0.10), 0.28, true))
	_box(police_response_node, Vector3(0.18, 0.18, 0.08), Vector3(0.0, 1.52, -1.12), _material(Color(0.92, 0.96, 1.0), 0.3, true))
	police_response_node.position = Vector3(-250.0, 0.0, -250.0)


func _add_city_stop_signs() -> void:
	var pole_material := _material(Color(0.20, 0.23, 0.25), 0.56)
	var border_material := _material(Color(0.96, 0.96, 0.92), 0.78)
	var red_material := _material(Color(0.76, 0.08, 0.07), 0.72)
	var sign_index := 0
	# STOP установлен на каждом подходе к восьми внешним перекрёсткам.
	for axis_value in ["x", "z"]:
		var axis := str(axis_value)
		for intersection_coordinate in [-250.0, 250.0]:
			for lane_coordinate in [-80.0, 80.0]:
				for direction_value in [-1.0, 1.0]:
					var direction := float(direction_value)
					var stop_line := float(intersection_coordinate) - direction * 8.0
					var sign_root := Node3D.new()
					sign_root.name = "CityStopSign_%02d" % sign_index
					if axis == "x":
						sign_root.position = Vector3(stop_line - direction * 2.3, 0.0, float(lane_coordinate) + signf(float(lane_coordinate)) * 9.5)
						sign_root.rotation.y = PI * 0.5 * direction
					else:
						sign_root.position = Vector3(float(lane_coordinate) + signf(float(lane_coordinate)) * 9.5, 0.0, stop_line - direction * 2.3)
						sign_root.rotation.y = 0.0 if direction > 0.0 else PI
					world_root.add_child(sign_root)
					_box(sign_root, Vector3(0.12, 3.2, 0.12), Vector3(0.0, 1.6, 0.0), pole_material)
					var outer_mesh := CylinderMesh.new()
					outer_mesh.top_radius = 0.72
					outer_mesh.bottom_radius = 0.72
					outer_mesh.height = 0.12
					outer_mesh.radial_segments = 8
					var outer := MeshInstance3D.new()
					outer.mesh = outer_mesh
					outer.material_override = border_material
					outer.position = Vector3(0.0, 3.18, 0.0)
					outer.rotation.x = PI * 0.5
					outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					sign_root.add_child(outer)
					var inner_mesh := CylinderMesh.new()
					inner_mesh.top_radius = 0.62
					inner_mesh.bottom_radius = 0.62
					inner_mesh.height = 0.13
					inner_mesh.radial_segments = 8
					var inner := MeshInstance3D.new()
					inner.mesh = inner_mesh
					inner.material_override = red_material
					inner.position = Vector3(0.0, 3.18, -0.07)
					inner.rotation.x = PI * 0.5
					inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					sign_root.add_child(inner)
					var label := Label3D.new()
					label.text = "STOP"
					label.font_size = 30
					label.pixel_size = 0.012
					label.position = Vector3(0.0, 3.18, -0.15)
					label.modulate = Color(1.0, 1.0, 1.0)
					sign_root.add_child(label)
					sign_index += 1


func _city_stop_sign_line_crossed(old_coordinate: float, new_coordinate: float, lane_coordinate: float, direction: float) -> bool:
	if is_zero_approx(direction):
		return false
	for stop_coordinate in [-250.0, 250.0]:
		for stop_lane in [-80.0, 80.0]:
			if absf(lane_coordinate - float(stop_lane)) > 9.5:
				continue
			var stop_line := float(stop_coordinate) - direction * 8.0
			var crossed_line := (old_coordinate < stop_line and new_coordinate >= stop_line) if direction > 0.0 else (old_coordinate > stop_line and new_coordinate <= stop_line)
			if crossed_line:
				return true
	return false


func _city_camera_speed_limit(camera_index: int) -> float:
	# Центральные улицы — 30 км/ч, крайние проспекты — 50 км/ч.
	return 30.0 if camera_index >= 0 and camera_index < 4 else 50.0


func _add_city_speed_limit_signs() -> void:
	var pole_material := _material(Color(0.22, 0.25, 0.27), 0.58)
	var red_material := _material(Color(0.80, 0.07, 0.06), 0.50)
	var white_material := _material(Color(0.96, 0.96, 0.92), 0.78)
	var sign_positions: Array[Vector3] = [
		Vector3(98.0, 0.0, 70.0), Vector3(-98.0, 0.0, -70.0),
		Vector3(70.0, 0.0, -98.0), Vector3(-70.0, 0.0, 98.0),
		Vector3(264.0, 0.0, 70.0), Vector3(-264.0, 0.0, -70.0)
	]
	for index in range(sign_positions.size()):
		var limit := int(_city_camera_speed_limit(index))
		var sign_root := Node3D.new()
		sign_root.name = "CitySpeedLimitSign_%02d" % index
		sign_root.position = sign_positions[index]
		world_root.add_child(sign_root)
		var post := CylinderMesh.new()
		post.top_radius = 0.09
		post.bottom_radius = 0.12
		post.height = 3.4
		var post_node := MeshInstance3D.new()
		post_node.mesh = post
		post_node.material_override = pole_material
		post_node.position.y = 1.7
		post_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(post_node)
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = 0.78
		rim_mesh.bottom_radius = 0.78
		rim_mesh.height = 0.14
		rim_mesh.radial_segments = 24
		var rim := MeshInstance3D.new()
		rim.mesh = rim_mesh
		rim.material_override = red_material
		rim.position = Vector3(0.0, 3.25, 0.0)
		rim.rotation.x = PI * 0.5
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(rim)
		var face_mesh := CylinderMesh.new()
		face_mesh.top_radius = 0.65
		face_mesh.bottom_radius = 0.65
		face_mesh.height = 0.15
		face_mesh.radial_segments = 24
		var face := MeshInstance3D.new()
		face.mesh = face_mesh
		face.material_override = white_material
		face.position = Vector3(0.0, 3.25, -0.04)
		face.rotation.x = PI * 0.5
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign_root.add_child(face)
		var label := Label3D.new()
		label.text = str(limit)
		label.font_size = 44
		label.pixel_size = 0.014
		label.position = Vector3(0.0, 3.25, -0.14)
		label.modulate = Color(0.08, 0.09, 0.10)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign_root.add_child(label)


func _check_driving_traffic_cameras(car_node: Node3D) -> void:
	if not is_instance_valid(car_node):
		return
	# Координаты совпадают с установленными в городе комплексами фиксации.
	var camera_spots := [
		Vector3(91.0, 0.0, 70.0), Vector3(-91.0, 0.0, -70.0),
		Vector3(70.0, 0.0, -91.0), Vector3(-70.0, 0.0, 91.0),
		Vector3(241.0, 0.0, 70.0), Vector3(-241.0, 0.0, -70.0)
	]
	for index in range(camera_spots.size()):
		var distance := Vector2(car_node.position.x - camera_spots[index].x, car_node.position.z - camera_spots[index].z).length()
		var inside := bool(traffic_camera_inside.get(index, false))
		if distance <= 7.0 and not inside:
			traffic_camera_inside[index] = true
			check_player_camera_violation(absf(driving_speed) * 3.6, _city_camera_speed_limit(index))
		elif distance >= 12.0 and inside:
			traffic_camera_inside[index] = false


func check_player_camera_violation(speed_kmh: float, speed_limit_kmh: float, crossed_solid_line := false, ran_red_light := false, ignored_stop_sign := false) -> void:
	# Точка интеграции для городского контроллера автомобиля: вызывается при проезде камеры.
	if traffic_violation_cooldown > 0.0:
		return
	if speed_kmh > speed_limit_kmh + 5.0:
		report_player_traffic_violation("превышение скорости", 1)
	elif crossed_solid_line:
		report_player_traffic_violation("пересечение сплошной линии", 1)
	elif ran_red_light:
		report_player_traffic_violation("проезд на красный свет", 2)
	elif ignored_stop_sign:
		report_player_traffic_violation("игнорирование знака STOP", 1)


func report_player_traffic_violation(violation: String, severity := 1) -> void:
	# Этот публичный метод вызывается контроллером транспорта при фиксации нарушения.
	if traffic_violation_cooldown > 0.0 or police_arrest_timer > 0.0:
		return
	var serious := severity >= 3
	var fine := 2500 if severity >= 2 else 900
	career_data.cash = maxi(0, int(career_data.get("cash", 250000)) - fine)
	traffic_fines_total += fine
	_save_career()
	traffic_violation_cooldown = 18.0
	police_arrest_pending = serious
	police_response_active = true
	if police_response_node != null and is_instance_valid(police_response_node):
		police_response_node.visible = true
		police_response_node.position = Vector3(-250.0, 0.0, -250.0)
	_show_notice("Камера/патруль: %s. Штраф %s ₽. Полиция направлена к вам." % [violation, str(fine)])


func _update_city_police(delta: float) -> void:
	traffic_violation_cooldown = maxf(0.0, traffic_violation_cooldown - delta)
	if police_arrest_timer > 0.0:
		police_arrest_timer = maxf(0.0, police_arrest_timer - delta)
		if police_arrest_timer <= 0.0:
			_show_notice("Проверка завершена. Вы можете продолжить движение.")
	if not police_response_active or police_response_node == null or not is_instance_valid(police_response_node):
		return
	if in_hotel:
		return
	var target := player_position
	var offset := target - police_response_node.position
	offset.y = 0.0
	var distance := offset.length()
	if distance > 5.5:
		var direction := offset / maxf(distance, 0.001)
		police_response_node.position += direction * minf(distance - 5.5, 15.0 * delta)
		police_response_node.rotation.y = atan2(direction.x, direction.z)
	else:
		police_response_active = false
		police_response_node.visible = false
		if police_arrest_pending:
			police_arrest_pending = false
			police_arrest_timer = 12.0
			_show_notice("Полиция остановила вас для оформления серьёзного нарушения. Задержание: 12 игровых секунд.")
		else:
			_show_notice("Полиция проверила документы. Штраф оформлен, можете ехать дальше.")


func _add_traffic_and_people() -> void:
	# Восемь полос на двух перекрёстных проспектах. Модели собраны из простых
	# мешей и не зависят от сторонних автомобильных ассетов или их лицензий.
	var car_colors := [
		Color(0.72, 0.16, 0.13), Color(0.15, 0.28, 0.64),
		Color(0.76, 0.72, 0.60), Color(0.15, 0.42, 0.30),
		Color(0.58, 0.61, 0.64), Color(0.68, 0.34, 0.12),
		Color(0.18, 0.24, 0.28), Color(0.42, 0.22, 0.52)
	]
	var lanes := [
		{"axis": "x", "lane": 77.0, "direction": 1.0, "start": -255.0},
		{"axis": "x", "lane": 83.0, "direction": -1.0, "start": 255.0},
		{"axis": "x", "lane": -83.0, "direction": 1.0, "start": -145.0},
		{"axis": "x", "lane": -77.0, "direction": -1.0, "start": 145.0},
		{"axis": "z", "lane": 77.0, "direction": 1.0, "start": -255.0},
		{"axis": "z", "lane": 83.0, "direction": -1.0, "start": 255.0},
		{"axis": "z", "lane": -83.0, "direction": 1.0, "start": -145.0},
		{"axis": "z", "lane": -77.0, "direction": -1.0, "start": 145.0}
	]
	for i in range(lanes.size()):
		var spec: Dictionary = lanes[i]
		var axis := str(spec.axis)
		var direction := float(spec.direction)
		var car_data := _create_city_vehicle(i, car_colors[i])
		var car: Node3D = car_data.node
		car_data.axis = axis
		car_data.lane = float(spec.lane)
		car_data.direction = direction
		car_data.coordinate = float(spec.start)
		car_data.base_speed = rng.randf_range(8.5, 11.5)
		car_data.speed = car_data.base_speed
		if axis == "x":
			car.position = Vector3(car_data.coordinate, 0.0, car_data.lane)
			car.rotation.y = 0.0 if direction > 0.0 else PI
		else:
			car.position = Vector3(car_data.lane, 0.0, car_data.coordinate)
			car.rotation.y = -PI * 0.5 if direction > 0.0 else PI * 0.5
		moving_cars.append(car_data)
	_add_city_traffic_signals()
	_add_crossing_pedestrians()
	var pedestrian_routes: Array = [
		[Vector3(-66.0, 0.0, -66.0), Vector3(66.0, 0.0, -66.0), Vector3(66.0, 0.0, 66.0), Vector3(-66.0, 0.0, 66.0)],
		[Vector3(-94.0, 0.0, -94.0), Vector3(-94.0, 0.0, 94.0), Vector3(94.0, 0.0, 94.0), Vector3(94.0, 0.0, -94.0)],
		[Vector3(132.0, 0.0, 132.0), Vector3(228.0, 0.0, 132.0), Vector3(228.0, 0.0, 228.0), Vector3(132.0, 0.0, 228.0)],
		[Vector3(-172.0, 0.0, 112.0), Vector3(-118.0, 0.0, 112.0), Vector3(-118.0, 0.0, 152.0), Vector3(-172.0, 0.0, 152.0)]
	]
	for i in range(12):
		var person := Node3D.new()
		person.name = "CityPedestrian_%02d" % i
		world_root.add_child(person)
		var clothing_color := Color.from_hsv(rng.randf_range(0.0, 1.0), 0.48, 0.82)
		var rig := _add_city_pedestrian_rig(person, clothing_color)
		var route: Array = pedestrian_routes[i % pedestrian_routes.size()].duplicate()
		var route_start := int(floor(float(i) / float(pedestrian_routes.size()))) % route.size()
		var ordered_route: Array[Vector3] = []
		for step_index in range(route.size()):
			ordered_route.append(route[(route_start + step_index) % route.size()])
		person.position = ordered_route[0]
		var npc_names: Array[String] = ["Алексей", "Мария", "Даниил", "София", "Максим", "Анна", "Илья", "Ева", "Артём", "Полина", "Михаил", "Виктория"]
		var npc_jobs: Array[String] = ["courier", "parkkeeper", "bus_worker"]
		var npc_job := npc_jobs[i % npc_jobs.size()]
		var npc_name := npc_names[i % npc_names.size()]
		var npc_label := Label3D.new()
		npc_label.name = "NpcNameLabel"
		npc_label.text = npc_name
		npc_label.font_size = 30
		npc_label.pixel_size = 0.010
		npc_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		npc_label.position = Vector3(0.0, 2.15, 0.0)
		npc_label.modulate = Color(0.94, 0.97, 1.0)
		person.add_child(npc_label)
		var npc_data := {
			"node": person,
			"rig": rig,
			"route": ordered_route,
			"waypoint": 1,
			"pace": rng.randf_range(1.0, 1.45),
			"phase": rng.randf_range(0.0, TAU),
			"npc_name": npc_name,
			"job": npc_job
		}
		pedestrians.append(npc_data)
		interactions.append({
			"name": npc_name,
			"kind": "npc",
			"node": person,
			"position": person.position,
			"npc_name": npc_name,
			"job": npc_job
		})

func _add_crossing_pedestrians() -> void:
	crossing_pedestrians.clear()
	var clothing_colors := [
		Color(0.82, 0.28, 0.15), Color(0.16, 0.38, 0.70),
		Color(0.76, 0.59, 0.22), Color(0.22, 0.52, 0.36)
	]
	var index := 0
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			var along_x_start := Vector3(cross_x - 11.5, 0.0, cross_z - 17.0)
			var along_x_end := Vector3(cross_x - 11.5, 0.0, cross_z + 17.0)
			_create_crossing_pedestrian(along_x_start, along_x_end, "x", clothing_colors[index % clothing_colors.size()])
			index += 1
			var along_z_start := Vector3(cross_x - 17.0, 0.0, cross_z - 11.5)
			var along_z_end := Vector3(cross_x + 17.0, 0.0, cross_z - 11.5)
			_create_crossing_pedestrian(along_z_start, along_z_end, "z", clothing_colors[index % clothing_colors.size()])
			index += 1

func _add_city_pedestrian_rig(person: Node3D, clothing_color: Color) -> Dictionary:
	# Низкополигональная фигура с четырьмя подвижными конечностями.
	var clothing := _material(clothing_color, 0.84)
	var skin := _material(Color(0.70, 0.53, 0.40), 0.92)
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.29
	torso_mesh.height = 1.02
	var torso := MeshInstance3D.new()
	torso.mesh = torso_mesh
	torso.material_override = clothing
	torso.position.y = 0.98
	person.add_child(torso)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.22
	head_mesh.height = 0.44
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = skin
	head.position.y = 1.70
	person.add_child(head)
	var arms: Array[Node3D] = []
	var legs: Array[Node3D] = []
	var shoe_material := _material(Color(0.055, 0.06, 0.07), 0.94)
	for side in [-1.0, 1.0]:
		var arm_pivot := Node3D.new()
		arm_pivot.name = "PedArmLeft" if side < 0.0 else "PedArmRight"
		arm_pivot.position = Vector3(side * 0.35, 1.30, 0.0)
		person.add_child(arm_pivot)
		var arm_mesh := CapsuleMesh.new()
		arm_mesh.radius = 0.13
		arm_mesh.height = 0.76
		var arm := MeshInstance3D.new()
		arm.mesh = arm_mesh
		arm.material_override = clothing
		arm.position.y = -0.34
		arm_pivot.add_child(arm)
		arms.append(arm_pivot)
		var leg_pivot := Node3D.new()
		leg_pivot.name = "PedLegLeft" if side < 0.0 else "PedLegRight"
		leg_pivot.position = Vector3(side * 0.16, 0.58, 0.0)
		person.add_child(leg_pivot)
		var leg_mesh := CapsuleMesh.new()
		leg_mesh.radius = 0.15
		leg_mesh.height = 0.78
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.material_override = _material(clothing_color.darkened(0.18), 0.84)
		leg.position.y = -0.34
		leg_pivot.add_child(leg)
		var shoe_mesh := BoxMesh.new()
		shoe_mesh.size = Vector3(0.22, 0.12, 0.38)
		var shoe := MeshInstance3D.new()
		shoe.mesh = shoe_mesh
		shoe.material_override = shoe_material
		shoe.position = Vector3(0.0, -0.52, 0.10)
		leg_pivot.add_child(shoe)
		legs.append(leg_pivot)
	return {"arms": arms, "legs": legs}

func _animate_city_pedestrian(rig: Dictionary, phase: float) -> void:
	var swing := sin(phase) * 0.48
	var arms: Array = rig.get("arms", [])
	var legs: Array = rig.get("legs", [])
	for index in range(mini(arms.size(), legs.size())):
		var side := -1.0 if index == 0 else 1.0
		var arm := arms[index] as Node3D
		var leg := legs[index] as Node3D
		if is_instance_valid(arm):
			arm.rotation.x = swing * side
		if is_instance_valid(leg):
			leg.rotation.x = -swing * side

func _create_crossing_pedestrian(start_position: Vector3, finish_position: Vector3, signal_axis: String, clothing_color: Color) -> void:
	var person := Node3D.new()
	person.name = "CityCrossingPedestrian_%02d" % crossing_pedestrians.size()
	person.position = start_position
	world_root.add_child(person)
	var rig := _add_city_pedestrian_rig(person, clothing_color)
	crossing_pedestrians.append({
		"node": person,
		"rig": rig,
		"axis": signal_axis,
		"start": start_position,
		"finish": finish_position,
		"active": false,
		"phase": float(crossing_pedestrians.size()) * 0.73,
		"speed": 1.55
	})

func _update_city_pedestrian_crossings(delta: float) -> void:
	for pedestrian_data in crossing_pedestrians:
		var person: Node3D = pedestrian_data.node
		if not is_instance_valid(person):
			continue
		if not bool(pedestrian_data.active) and _pedestrian_signal_state(str(pedestrian_data.axis)) == 2:
			pedestrian_data.active = true
		if not bool(pedestrian_data.active):
			_animate_city_pedestrian(pedestrian_data.rig, 0.0)
			continue
		var target: Vector3 = pedestrian_data.finish
		var current := person.position
		var remaining := Vector2(target.x - current.x, target.z - current.z).length()
		var step := float(pedestrian_data.speed) * delta
		if remaining <= step + 0.001:
			person.position = target
			var previous_start: Vector3 = pedestrian_data.start
			pedestrian_data.start = target
			pedestrian_data.finish = previous_start
			pedestrian_data.active = false
			_animate_city_pedestrian(pedestrian_data.rig, 0.0)
		else:
			var direction := Vector3(target.x - current.x, 0.0, target.z - current.z).normalized()
			person.position += direction * step
			person.rotation.y = atan2(direction.x, direction.z)
			_animate_city_pedestrian(pedestrian_data.rig, city_seconds * 8.0 + float(pedestrian_data.phase))

func _create_city_vehicle(index: int, color: Color) -> Dictionary:
	var car := Node3D.new()
	car.name = "CityTrafficVehicle_%02d" % index
	world_root.add_child(car)
	var body_material := _material(color, 0.42)
	var roof_material := _material(color.lightened(0.12), 0.48)
	var glass_material := _material(Color(0.10, 0.18, 0.24), 0.20)
	var rubber_material := _material(Color(0.025, 0.03, 0.035), 0.94)
	var bumper_material := _material(Color(0.075, 0.085, 0.095), 0.78)
	var white_lamp := _material(Color(0.86, 0.91, 1.0), 0.3, true)
	var red_lamp := _material(Color(0.72, 0.035, 0.025), 0.35, true)
	var amber_lamp := _material(Color(1.0, 0.42, 0.06), 0.35, true)
	white_lamp.emission_energy_multiplier = 0.55
	red_lamp.emission_energy_multiplier = 0.65
	amber_lamp.emission_energy_multiplier = 0.5
	CityLook.car_shell(car, body_material, roof_material, glass_material)
	var side_trim := _material(Color(0.12, 0.14, 0.16), 0.68)
	var mirror_material := _material(Color(0.46, 0.52, 0.56), 0.25)
	var plate_material := _material(Color(0.82, 0.85, 0.82), 0.54)
	var grille_material := _material(Color(0.035, 0.042, 0.05), 0.72)
	for side in [-1.0, 1.0]:
		_box(car, Vector3(0.28, 0.16, 0.24), Vector3(0.72, 1.48, side * 1.04), mirror_material)
		_box(car, Vector3(0.055, 0.66, 0.035), Vector3(0.72, 1.05, side * 0.985), side_trim)
		_box(car, Vector3(0.055, 0.66, 0.035), Vector3(-0.78, 1.05, side * 0.985), side_trim)
	_box(car, Vector3(0.07, 0.22, 0.82), Vector3(2.245, 0.82, 0.0), grille_material)
	_box(car, Vector3(0.07, 0.18, 0.74), Vector3(-2.245, 0.78, 0.0), plate_material)
	var front_bumper := _box(car, Vector3(0.20, 0.24, 1.86), Vector3(2.27, 0.55, 0.0), bumper_material)
	var rear_bumper := _box(car, Vector3(0.20, 0.24, 1.86), Vector3(-2.27, 0.55, 0.0), bumper_material)
	var front_lamps: Array[MeshInstance3D] = []
	var rear_lamps: Array[MeshInstance3D] = []
	var hazard_lamps: Array[MeshInstance3D] = []
	for side in [-1.0, 1.0]:
		front_lamps.append(_box(car, Vector3(0.13, 0.22, 0.36), Vector3(2.22, 1.02, side * 0.62), white_lamp))
		rear_lamps.append(_box(car, Vector3(0.13, 0.24, 0.36), Vector3(-2.22, 1.02, side * 0.62), red_lamp))
		hazard_lamps.append(_box(car, Vector3(0.12, 0.15, 0.18), Vector3(2.20, 0.95, side * 0.88), amber_lamp))
		hazard_lamps.append(_box(car, Vector3(0.12, 0.15, 0.18), Vector3(-2.20, 0.95, side * 0.88), amber_lamp))
	var wheel_nodes: Array[MeshInstance3D] = []
	var hub_nodes: Array[MeshInstance3D] = []
	var hub_material := _material(Color(0.48, 0.52, 0.56), 0.32)
	for x_side in [-1.0, 1.0]:
		for z_side in [-1.0, 1.0]:
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.40
			wheel_mesh.bottom_radius = 0.40
			wheel_mesh.height = 0.28
			wheel_mesh.radial_segments = 12
			var wheel := MeshInstance3D.new()
			wheel.mesh = wheel_mesh
			wheel.material_override = rubber_material
			wheel.position = Vector3(x_side * 1.34, 0.43, z_side * 0.96)
			wheel.rotation_degrees.x = 90.0
			car.add_child(wheel)
			wheel_nodes.append(wheel)
			var hub_mesh := CylinderMesh.new()
			hub_mesh.top_radius = 0.17
			hub_mesh.bottom_radius = 0.17
			hub_mesh.height = 0.30
			hub_mesh.radial_segments = 12
			var hub_node := MeshInstance3D.new()
			hub_node.mesh = hub_mesh
			hub_node.material_override = hub_material
			hub_node.position = wheel.position
			hub_node.rotation_degrees.x = 90.0
			car.add_child(hub_node)
			hub_nodes.append(hub_node)
	var brake_lamps: Array[MeshInstance3D] = []
	var brake_material := _material(Color(1.0, 0.055, 0.025), 0.32, true)
	brake_material.emission_energy_multiplier = 1.15
	for side in [-1.0, 1.0]:
		var brake_lamp := _box(car, Vector3(0.14, 0.20, 0.27), Vector3(-2.23, 1.04, side * 0.62), brake_material)
		brake_lamp.visible = false
		brake_lamps.append(brake_lamp)
	var front_damage := _box(car, Vector3(0.20, 0.32, 1.42), Vector3(2.18, 1.00, 0.0), bumper_material)
	var rear_damage := _box(car, Vector3(0.20, 0.32, 1.42), Vector3(-2.18, 1.00, 0.0), bumper_material)
	front_damage.visible = false
	rear_damage.visible = false
	return {
		"node": car,
		"body_material": body_material,
		"front_bumper": front_bumper,
		"rear_bumper": rear_bumper,
		"front_damage": front_damage,
		"rear_damage": rear_damage,
		"front_lamps": front_lamps,
		"rear_lamps": rear_lamps,
		"brake_lamps": brake_lamps,
		"hazard_lamps": hazard_lamps,
		"wheel_nodes": wheel_nodes,
		"hub_nodes": hub_nodes,
		"glass_material": glass_material,
		"health": 100.0,
		"damage_level": 0,
		"wrecked": false,
		"smoke": null,
		"impact_cooldown": 0.0,
		"speed": 0.0,
		"base_speed": 0.0
	}

func _add_city_traffic_signals() -> void:
	traffic_signal_heads.clear()
	var pole_material := _material(Color(0.12, 0.15, 0.18), 0.5)
	var housing_material := _material(Color(0.025, 0.03, 0.035), 0.7)
	var red_material := _material(Color(0.66, 0.025, 0.018), 0.35, true)
	var amber_material := _material(Color(0.8, 0.28, 0.025), 0.35, true)
	var green_material := _material(Color(0.025, 0.48, 0.12), 0.35, true)
	for material in [red_material, amber_material, green_material]:
		material.emission_energy_multiplier = 0.85
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			# Четыре головки смотрят навстречу каждому из четырёх потоков.
			_add_city_signal_head(Vector3(cross_x - 9.0, 0.0, cross_z - 9.0), "x", -PI * 0.5, pole_material, housing_material, red_material, amber_material, green_material)
			_add_city_signal_head(Vector3(cross_x + 9.0, 0.0, cross_z + 9.0), "x", PI * 0.5, pole_material, housing_material, red_material, amber_material, green_material)
			_add_city_signal_head(Vector3(cross_x + 9.0, 0.0, cross_z - 9.0), "z", PI, pole_material, housing_material, red_material, amber_material, green_material)
			_add_city_signal_head(Vector3(cross_x - 9.0, 0.0, cross_z + 9.0), "z", 0.0, pole_material, housing_material, red_material, amber_material, green_material)
	_add_city_pedestrian_signals()

func _add_city_pedestrian_signals() -> void:
	pedestrian_signal_heads.clear()
	var pole_material := _material(Color(0.20, 0.23, 0.25), 0.58)
	var housing_material := _material(Color(0.025, 0.03, 0.035), 0.68)
	var red_material := _material(Color(0.76, 0.025, 0.02), 0.32, true)
	var green_material := _material(Color(0.02, 0.72, 0.16), 0.32, true)
	red_material.emission_energy_multiplier = 0.95
	green_material.emission_energy_multiplier = 0.95
	var signal_specs: Array[Dictionary] = [
		{"offset": Vector3(-12.0, 0.0, -12.0), "axis": "x", "rotation": -PI * 0.5},
		{"offset": Vector3(12.0, 0.0, 12.0), "axis": "x", "rotation": PI * 0.5},
		{"offset": Vector3(12.0, 0.0, -12.0), "axis": "z", "rotation": PI},
		{"offset": Vector3(-12.0, 0.0, 12.0), "axis": "z", "rotation": 0.0}
	]
	var signal_index := 0
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			for spec in signal_specs:
				var root_node := Node3D.new()
				root_node.name = "CityPedestrianSignal_%02d" % signal_index
				var signal_offset: Vector3 = spec.get("offset", Vector3.ZERO)
				root_node.position = Vector3(float(cross_x), 0.0, float(cross_z)) + signal_offset
				root_node.rotation.y = float(spec.rotation)
				world_root.add_child(root_node)
				var pole_mesh := CylinderMesh.new()
				pole_mesh.top_radius = 0.075
				pole_mesh.bottom_radius = 0.11
				pole_mesh.height = 2.55
				var pole := MeshInstance3D.new()
				pole.mesh = pole_mesh
				pole.material_override = pole_material
				pole.position.y = 1.275
				pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root_node.add_child(pole)
				var housing := _box(root_node, Vector3(0.58, 1.05, 0.28), Vector3(0.0, 2.35, 0.0), housing_material)
				housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var red_mesh := SphereMesh.new()
				red_mesh.radius = 0.14
				red_mesh.height = 0.28
				var red := MeshInstance3D.new()
				red.mesh = red_mesh
				red.material_override = red_material
				red.position = Vector3(0.0, 2.68, -0.18)
				red.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root_node.add_child(red)
				var green_parts: Array[MeshInstance3D] = []
				var green_head_mesh := SphereMesh.new()
				green_head_mesh.radius = 0.075
				green_head_mesh.height = 0.15
				var green_head := MeshInstance3D.new()
				green_head.mesh = green_head_mesh
				green_head.material_override = green_material
				green_head.position = Vector3(0.0, 2.38, -0.19)
				green_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root_node.add_child(green_head)
				green_parts.append(green_head)
				var torso := _box(root_node, Vector3(0.075, 0.25, 0.055), Vector3(0.0, 2.19, -0.19), green_material)
				torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				green_parts.append(torso)
				var left_arm := _box(root_node, Vector3(0.24, 0.055, 0.055), Vector3(-0.02, 2.22, -0.19), green_material)
				left_arm.rotation.z = -0.30
				left_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				green_parts.append(left_arm)
				var left_leg := _box(root_node, Vector3(0.065, 0.22, 0.055), Vector3(-0.065, 2.02, -0.19), green_material)
				left_leg.rotation.z = -0.30
				left_leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				green_parts.append(left_leg)
				var right_leg := _box(root_node, Vector3(0.065, 0.22, 0.055), Vector3(0.065, 2.02, -0.19), green_material)
				right_leg.rotation.z = 0.30
				right_leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				green_parts.append(right_leg)
				pedestrian_signal_heads.append({"axis": str(spec.axis), "red": red, "green_parts": green_parts})
				signal_index += 1


func _add_city_signal_head(pos: Vector3, axis: String, facing_rotation: float, pole_material: Material, housing_material: Material, red_material: Material, amber_material: Material, green_material: Material) -> void:
	var root_node := Node3D.new()
	root_node.position = pos
	root_node.rotation.y = facing_rotation
	world_root.add_child(root_node)
	_box(root_node, Vector3(0.16, 4.2, 0.16), Vector3(0.0, 2.1, 0.0), pole_material)
	_box(root_node, Vector3(0.62, 1.72, 0.48), Vector3(0.0, 4.45, 0.0), housing_material)
	var red := MeshInstance3D.new()
	var amber := MeshInstance3D.new()
	var green := MeshInstance3D.new()
	for pair in [[red, red_material, 4.93], [amber, amber_material, 4.45], [green, green_material, 3.97]]:
		var bulb := pair[0] as MeshInstance3D
		var sphere := SphereMesh.new()
		sphere.radius = 0.16
		sphere.height = 0.32
		bulb.mesh = sphere
		bulb.material_override = pair[1] as Material
		bulb.position = Vector3(0.0, float(pair[2]), -0.26)
		root_node.add_child(bulb)
	traffic_signal_heads.append({"axis": axis, "red": red, "amber": amber, "green": green})

func _traffic_signal_state(axis: String) -> int:
	# 20-секундный безопасный цикл: сначала восток-запад, затем север-юг.
	var phase := fposmod(city_seconds, 20.0)
	if axis == "x":
		if phase < 8.5: return 2
		if phase < 10.0: return 1
		return 0
	if phase >= 10.0 and phase < 18.5: return 2
	if phase >= 18.5: return 1
	return 0

func _pedestrian_signal_state(axis: String) -> int:
	# 2 = можно идти, 1 = завершить переход, 0 = стой.
	var phase := fposmod(city_seconds, 20.0)
	if axis == "x":
		if phase >= 10.0 and phase < 18.5:
			return 2
		if phase >= 18.5:
			return 1
		return 0
	if phase < 8.5:
		return 2
	if phase < 10.0:
		return 1
	return 0


func _update_city_signal_visuals() -> void:
	for head in traffic_signal_heads:
		var state := _traffic_signal_state(str(head.axis))
		(head.red as MeshInstance3D).visible = state == 0
		(head.amber as MeshInstance3D).visible = state == 1
		(head.green as MeshInstance3D).visible = state == 2
	for head in pedestrian_signal_heads:
		var can_walk := _pedestrian_signal_state(str(head.axis)) == 2
		(head.red as MeshInstance3D).visible = not can_walk
		for green_part in head.green_parts:
			(green_part as MeshInstance3D).visible = can_walk

func _distance_to_next_intersection(axis: String, coordinate: float, direction: float) -> float:
	var nearest := 650.0
	for crossing in [-80.0, 80.0]:
		var gap := fposmod((float(crossing) - coordinate) * direction, 650.0)
		if gap < 0.01:
			gap = 650.0
		nearest = minf(nearest, gap)
	return nearest

func _update_city_traffic(delta: float) -> void:
	_update_city_signal_visuals()
	for car_data in moving_cars:
		car_data.impact_cooldown = maxf(0.0, float(car_data.impact_cooldown) - delta)
		var car: Node3D = car_data.node
		if not is_instance_valid(car) or bool(car_data.wrecked):
			car_data.speed = 0.0
			continue
		var axis := str(car_data.axis)
		var lane := float(car_data.lane)
		var direction := float(car_data.direction)
		var coordinate := float(car_data.coordinate)
		var target_speed := float(car_data.base_speed)
		var intersection_distance := _distance_to_next_intersection(axis, coordinate, direction)
		var signal_state := _traffic_signal_state(axis)
		if signal_state == 0 or (signal_state == 1 and intersection_distance > 7.0):
			var safe_speed := sqrt(2.0 * 8.0 * maxf(0.0, intersection_distance - 8.0))
			target_speed = minf(target_speed, safe_speed)
		# Дистанция до машины впереди рассчитывается по замкнутому участку дороги.
		for other in moving_cars:
			if other == car_data or str(other.axis) != axis:
				continue
			if absf(float(other.lane) - lane) > 0.25 or float(other.direction) != direction:
				continue
			var other_coordinate := float(other.coordinate)
			var gap := fposmod((other_coordinate - coordinate) * direction, 650.0)
			if gap > 0.1 and gap < 20.0:
				var following_speed := sqrt(2.0 * 6.0 * maxf(0.0, gap - 5.0))
				target_speed = minf(target_speed, following_speed)
		# Машины уступают пешеходу, если игрок подошёл вплотную к проезжей части.
		if not in_hotel:
			var player_gap := Vector2(car.position.x - player_position.x, car.position.z - player_position.z).length()
			if player_gap < 11.0:
				var pedestrian_safe_speed := sqrt(2.0 * 7.0 * maxf(0.0, player_gap - 4.0))
				target_speed = minf(target_speed, pedestrian_safe_speed)
		for crossing_data in crossing_pedestrians:
			if not bool(crossing_data.active) or str(crossing_data.axis) != axis:
				continue
			var crossing_person: Node3D = crossing_data.node
			var crossing_gap := Vector2(car.position.x - crossing_person.position.x, car.position.z - crossing_person.position.z).length()
			if crossing_gap < 12.0:
				var crossing_safe_speed := sqrt(2.0 * 6.0 * maxf(0.0, crossing_gap - 6.0))
				target_speed = minf(target_speed, crossing_safe_speed)
		var current_speed := float(car_data.speed)
		var response := 15.0 if target_speed < current_speed else 4.0
		current_speed = move_toward(current_speed, target_speed, response * delta)
		car_data.speed = current_speed
		coordinate = fposmod(coordinate + direction * current_speed * delta + CITY_LIMIT, CITY_LIMIT * 2.0) - CITY_LIMIT
		car_data.coordinate = coordinate
		if axis == "x":
			car.position = Vector3(coordinate, 0.0, lane)
		else:
			car.position = Vector3(lane, 0.0, coordinate)
		var wheel_nodes: Array = car_data.wheel_nodes
		for wheel in wheel_nodes:
			(wheel as MeshInstance3D).rotate_z(direction * current_speed * delta / 0.40)
		var brake_lamps: Array = car_data.brake_lamps
		var braking := target_speed + 0.7 < current_speed or current_speed < 0.7
		for lamp in brake_lamps:
			(lamp as MeshInstance3D).visible = braking
		var front_lamps: Array = car_data.front_lamps
		var headlights_on := clock_hours < 6.5 or clock_hours > 19.0
		for lamp in front_lamps:
			(lamp as MeshInstance3D).visible = headlights_on
		var hazard_lamps: Array = car_data.hazard_lamps
		var hazards_on := int(city_seconds * 3.0) % 2 == 0 and int(car_data.damage_level) >= 2
		for lamp in hazard_lamps:
			(lamp as MeshInstance3D).visible = hazards_on
	_resolve_city_vehicle_collisions()

func _resolve_city_vehicle_collisions() -> void:
	for i in range(moving_cars.size()):
		var first: Dictionary = moving_cars[i]
		var first_node: Node3D = first.node
		if not is_instance_valid(first_node):
			continue
		for j in range(i + 1, moving_cars.size()):
			var second: Dictionary = moving_cars[j]
			var second_node: Node3D = second.node
			if not is_instance_valid(second_node):
				continue
			var offset := Vector2(second_node.position.x - first_node.position.x, second_node.position.z - first_node.position.z)
			var distance := offset.length()
			if distance > 4.0 or float(first.impact_cooldown) > 0.0 or float(second.impact_cooldown) > 0.0:
				continue
			var first_velocity := Vector2.ZERO
			var second_velocity := Vector2.ZERO
			if str(first.axis) == "x":
				first_velocity.x = float(first.direction) * float(first.speed)
			else:
				first_velocity.y = float(first.direction) * float(first.speed)
			if str(second.axis) == "x":
				second_velocity.x = float(second.direction) * float(second.speed)
			else:
				second_velocity.y = float(second.direction) * float(second.speed)
			var impact_speed := (first_velocity - second_velocity).length()
			if impact_speed < 2.0:
				continue
			var first_local := first_node.global_transform.basis.inverse() * (second_node.global_position - first_node.global_position)
			var second_local := second_node.global_transform.basis.inverse() * (first_node.global_position - second_node.global_position)
			_damage_city_vehicle(first, clampf(impact_speed * 2.7, 8.0, 42.0), "front" if first_local.x >= 0.0 else "rear")
			_damage_city_vehicle(second, clampf(impact_speed * 2.7, 8.0, 42.0), "front" if second_local.x >= 0.0 else "rear")
			first.impact_cooldown = 2.0
			second.impact_cooldown = 2.0
			first.speed = minf(float(first.speed), 1.5)
			second.speed = minf(float(second.speed), 1.5)
			if distance > 0.01:
				var correction := offset.normalized() * ((4.1 - distance) * 0.5)
				first_node.position.x -= correction.x
				first_node.position.z -= correction.y
				second_node.position.x += correction.x
				second_node.position.z += correction.y
			if city_collision_notice_cooldown <= 0.0:
				if notice_label != null:
					_show_notice("Столкновение городских автомобилей: машины получили повреждения.")
				city_collision_notice_cooldown = 3.0

func _damage_city_vehicle(car_data: Dictionary, amount: float, impact_side: String) -> void:
	if bool(car_data.wrecked):
		return
	var health := maxf(0.0, float(car_data.health) - amount)
	car_data.health = health
	var level := 3 if health <= 0.0 else (2 if health <= 35.0 else (1 if health <= 75.0 else 0))
	if level <= int(car_data.damage_level):
		return
	car_data.damage_level = level
	var is_front := impact_side == "front"
	var bumper := car_data.front_bumper as MeshInstance3D if is_front else car_data.rear_bumper as MeshInstance3D
	var damage_mark := car_data.front_damage as MeshInstance3D if is_front else car_data.rear_damage as MeshInstance3D
	bumper.scale.x = 0.72 if level == 1 else (0.50 if level == 2 else 0.30)
	bumper.position.x += -0.10 if is_front else 0.10
	damage_mark.visible = level >= 2
	var body_material := car_data.body_material as StandardMaterial3D
	body_material.albedo_color = body_material.albedo_color.darkened(0.10 if level == 1 else 0.25)
	if level >= 2:
		var lamps: Array = car_data.front_lamps if is_front else car_data.rear_lamps
		if not lamps.is_empty():
			(lamps[0] as MeshInstance3D).visible = false
	if health <= 0.0:
		car_data.wrecked = true
		car_data.speed = 0.0
		_spawn_city_vehicle_smoke(car_data)

func _spawn_city_vehicle_smoke(car_data: Dictionary) -> void:
	if car_data.smoke != null:
		return
	var car: Node3D = car_data.node
	var smoke := GPUParticles3D.new()
	smoke.name = "VehicleDamageSmoke"
	smoke.amount = 7
	smoke.lifetime = 1.6
	smoke.emitting = true
	smoke.position = Vector3(0.0, 2.35, 0.0)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.32, 0.12, 0.32)
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 20.0
	process.initial_velocity_min = 0.12
	process.initial_velocity_max = 0.42
	process.gravity = Vector3(0.0, -0.04, 0.0)
	process.scale_min = 0.12
	process.scale_max = 0.25
	smoke.process_material = process
	var puff := SphereMesh.new()
	puff.radius = 0.12
	puff.height = 0.24
	var smoke_material := StandardMaterial3D.new()
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.albedo_color = Color(0.22, 0.24, 0.25, 0.42)
	smoke.draw_pass_1 = puff
	smoke.material_override = smoke_material
	car.add_child(smoke)
	car_data.smoke = smoke

func _build_hotel_room() -> void:
	interior_root = Node3D.new()
	interior_root.name = "HotelRoom"
	interior_root.position = HOTEL_ROOM_POS
	add_child(interior_root)
	var wall := _material(Color(0.76, 0.72, 0.63))
	var floor := _material(Color(0.32, 0.25, 0.19))
	var white := _material(Color(0.88, 0.86, 0.79))
	_box(interior_root, Vector3(13.0, 0.35, 12.0), Vector3(0.0, -0.2, 0.0), floor)
	_box(interior_root, Vector3(13.0, 4.0, 0.35), Vector3(0.0, 1.8, -6.0), wall)
	_box(interior_root, Vector3(0.35, 4.0, 12.0), Vector3(-6.5, 1.8, 0.0), wall)
	_box(interior_root, Vector3(0.35, 4.0, 12.0), Vector3(6.5, 1.8, 0.0), wall)
	_box(interior_root, Vector3(13.0, 4.0, 0.35), Vector3(0.0, 1.8, 6.0), wall)
	_box(interior_root, Vector3(13.2, 0.3, 12.2), Vector3(0.0, 3.9, 0.0), white)
	_box(interior_root, Vector3(3.4, 0.65, 5.0), Vector3(-2.2, 0.35, -1.0), white)
	_box(interior_root, Vector3(3.6, 0.35, 5.2), Vector3(-2.2, 0.82, -1.0), _material(Color(0.35, 0.48, 0.66)))
	_box(interior_root, Vector3(3.6, 0.9, 0.35), Vector3(-2.2, 1.25, -3.35), white)
	_box(interior_root, Vector3(2.0, 1.2, 0.35), Vector3(3.8, 0.9, -2.0), _material(Color(0.31, 0.23, 0.16)))
	var bedside_light := OmniLight3D.new()
	bedside_light.position = Vector3(3.8, 2.5, -2.0)
	bedside_light.light_color = Color(1.0, 0.78, 0.5)
	bedside_light.light_energy = 0.8
	bedside_light.omni_range = 9.0
	interior_root.add_child(bedside_light)
	interior_root.visible = false

func _build_player() -> void:
	camera = Camera3D.new()
	camera.fov = 76.0
	camera.near = 0.08
	camera.far = 3200.0
	# без этого действуют небо и свет аэропорта из основной сцены, а не городские
	camera.environment = environment
	add_child(camera)
	camera.make_current()
	avatar = CityPlayer.new()
	avatar.name = "CityPlayerAvatar"
	add_child(avatar)
	avatar.position = player_position
	avatar.rotation.y = player_heading
	_update_camera()

func _make_label(parent: Control, text: String, size: int, pos: Vector2) -> Label:
	var label := Label.new()
	label.text = text
	label.position = pos
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.015, 0.025, 0.045, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	parent.add_child(label)
	return label

func _make_button(parent: Control, text: String, pos: Vector2, size: Vector2, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.position = pos
	button.size = size
	button.add_theme_font_size_override("font_size", 20)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.12, 0.20, 0.95)
	style.border_color = Color(0.55, 0.72, 0.86, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 15
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	var top := Panel.new()
	top.position = Vector2(18.0, 16.0)
	top.custom_minimum_size = Vector2(470.0, 76.0)
	top.size = Vector2(470.0, 76.0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.055, 0.09, 0.82)
	style.set_corner_radius_all(14)
	style.border_color = Color(0.35, 0.55, 0.72, 0.65)
	style.set_border_width_all(1)
	top.add_theme_stylebox_override("panel", style)
	root.add_child(top)
	title_label = _make_label(top, "%s  ·  %s" % [city_name, airport_code], 23, Vector2(15.0, 8.0))
	clock_label = _make_label(top, "16:30", 20, Vector2(16.0, 40.0))
	var exit := _make_button(root, "В МЕНЮ", Vector2.ZERO, Vector2(160.0, 54.0), func(): exit_requested.emit())
	exit.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	exit.offset_left = -178.0
	exit.offset_top = 18.0
	exit.offset_right = -18.0
	exit.offset_bottom = 72.0
	hint_label = _make_label(root, "Джойстик — идти, до упора — бежать · справа — смотреть", 17, Vector2(22.0, 104.0))
	joy_base = _make_circle(root, JOY_RADIUS * 2.0, Color(0.05, 0.08, 0.14, 0.35), Color(1.0, 1.0, 1.0, 0.55))
	joy_knob = _make_circle(root, 66.0, Color(0.92, 0.95, 1.0, 0.82), Color(0.35, 0.55, 0.85, 0.9))
	view_button = _make_button(root, "ВИД", Vector2.ZERO, Vector2(160.0, 48.0), _toggle_view)
	view_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	view_button.offset_left = -178.0; view_button.offset_top = 84.0; view_button.offset_right = -18.0; view_button.offset_bottom = 132.0
	_rest_joystick()
	notice_label = _make_label(root, "", 21, Vector2(250.0, 110.0))
	notice_label.custom_minimum_size = Vector2(780.0, 70.0)
	action_button = _make_button(root, "ВЗАИМОДЕЙСТВОВАТЬ", Vector2.ZERO, Vector2(300.0, 68.0), _interact)
	action_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	action_button.offset_left = -320.0
	action_button.offset_top = -92.0
	action_button.offset_right = -18.0
	action_button.offset_bottom = -18.0
	action_button.visible = false
	drive_gas_button = _make_button(root, "ГАЗ", Vector2.ZERO, Vector2(118.0, 58.0), func(): pass)
	drive_gas_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drive_gas_button.offset_left = -270.0; drive_gas_button.offset_top = -166.0; drive_gas_button.offset_right = -148.0; drive_gas_button.offset_bottom = -108.0
	drive_gas_button.button_down.connect(func(): drive_gas = true)
	drive_gas_button.button_up.connect(func(): drive_gas = false)
	drive_gas_button.visible = false
	drive_brake_button = _make_button(root, "ТОРМОЗ", Vector2.ZERO, Vector2(118.0, 58.0), func(): pass)
	drive_brake_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drive_brake_button.offset_left = -138.0; drive_brake_button.offset_top = -166.0; drive_brake_button.offset_right = -16.0; drive_brake_button.offset_bottom = -108.0
	drive_brake_button.button_down.connect(func(): drive_brake = true)
	drive_brake_button.button_up.connect(func(): drive_brake = false)
	drive_brake_button.visible = false
	drive_exit_button = _make_button(root, "ВЫЙТИ ИЗ АВТО", Vector2.ZERO, Vector2(210.0, 54.0), _exit_owned_car)
	drive_exit_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	drive_exit_button.offset_left = 18.0; drive_exit_button.offset_top = -76.0; drive_exit_button.offset_right = 228.0; drive_exit_button.offset_bottom = -18.0
	drive_exit_button.visible = false
	drive_hint_label = _make_label(root, "Руль — левый джойстик · газ/тормоз — справа", 16, Vector2(22.0, 142.0))
	drive_hint_label.visible = false
	hotel_sleep_button = _make_button(root, "ПРОСПАТЬ ДО 07:00", Vector2.ZERO, Vector2(320.0, 68.0), _sleep_until_morning)
	hotel_sleep_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hotel_sleep_button.offset_left = -340.0
	hotel_sleep_button.offset_top = -92.0
	hotel_sleep_button.offset_right = -18.0
	hotel_sleep_button.offset_bottom = -18.0
	hotel_sleep_button.visible = false
	hotel_exit_button = _make_button(root, "ВЕРНУТЬСЯ НА УЛИЦУ", Vector2.ZERO, Vector2(280.0, 58.0), _leave_hotel)
	hotel_exit_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hotel_exit_button.offset_left = 18.0
	hotel_exit_button.offset_top = -76.0
	hotel_exit_button.offset_right = 298.0
	hotel_exit_button.offset_bottom = -18.0
	hotel_exit_button.visible = false

func _make_circle(parent: Control, diameter: float, fill: Color, border: Color) -> Panel:
	var panel := Panel.new()
	panel.size = Vector2(diameter, diameter)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(int(diameter * 0.5))
	style.anti_aliasing_size = 1.4
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

func _place_joystick(center: Vector2, tilt: Vector2) -> void:
	if joy_base == null: return
	joy_base.position = center - joy_base.size * 0.5
	joy_knob.position = center + tilt * JOY_RADIUS - joy_knob.size * 0.5

func _rest_joystick() -> void:
	if joy_base == null or not is_inside_tree(): return
	var view := get_viewport().get_visible_rect().size
	_place_joystick(Vector2(148.0, view.y - (196.0 if driving_car_index >= 0 else 136.0)), Vector2.ZERO)

func _update_camera() -> void:
	if not is_instance_valid(camera):
		return
	if avatar != null:
		avatar.visible = third_person and not in_hotel and driving_car_index < 0
	if in_hotel:
		camera.position = HOTEL_ROOM_POS + Vector3(0.0, 1.7, 4.0)
		camera.rotation = Vector3(-0.08, 0.22, 0.0)
	elif driving_car_index >= 0:
		var driven_car: Node3D = rental_car_node if driving_rental else (owned_city_car_nodes[driving_car_index] if driving_car_index < owned_city_car_nodes.size() else null)
		if is_instance_valid(driven_car):
			var camera_yaw := yaw + drive_camera_orbit
			var forward := Vector3(-sin(camera_yaw), 0.0, -cos(camera_yaw))
			camera.position = driven_car.position - forward * 7.2 + Vector3(0.0, 3.2 + pitch * 1.8, 0.0)
			camera.look_at(driven_car.position + Vector3(0.0, 1.15, 0.0), Vector3.UP)
	elif not third_person:
		camera.position = player_position + Vector3(0.0, 1.68, 0.0)
		camera.rotation = Vector3(pitch, yaw, 0.0)
	else:
		# камера за спиной; в стену не заезжает
		var pivot := player_position + Vector3(0.0, 1.62, 0.0)
		var back := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.BACK
		var reach := 4.6
		for step in range(1, 13):
			var distance := 4.6 * float(step) / 12.0
			if _camera_blocked(pivot + back * distance):
				reach = maxf(0.7, 4.6 * float(step - 1) / 12.0)
				break
		_camera_distance = reach if reach < _camera_distance else move_toward(_camera_distance, reach, 0.12)
		var at := pivot + back * _camera_distance + Vector3(0.0, 0.35, 0.0)
		at.y = maxf(at.y, 0.35)
		camera.position = at
		camera.rotation = Vector3(pitch, yaw, 0.0)

func _camera_blocked(point: Vector3) -> bool:
	var flat := Vector2(point.x, point.z)
	for rect in collision_rects:
		if rect.size.x > 6.0 and rect.size.y > 6.0 and rect.grow(-0.5).has_point(flat):
			return true
	return false

func _toggle_view() -> void:
	third_person = not third_person
	pitch = -0.14 if third_person else -0.04
	_update_camera()

func _walk_blocked(point: Vector3) -> bool:
	var flat := Vector2(point.x, point.z)
	for rect in collision_rects:
		if rect.has_point(flat) and not rect.has_point(Vector2(player_position.x, player_position.z)):
			return true
	return false


func _format_clock() -> String:
	var hour := int(floor(clock_hours)) % 24
	var minute := int(floor((clock_hours - floor(clock_hours)) * 60.0))
	return "%02d:%02d" % [hour, minute]

func _update_clock_label() -> void:
	if clock_label != null:
		clock_label.text = "Местное время  %s  ·  Ночёвок: %d" % [_format_clock(), city_nights]

func _apply_clock() -> void:
	var night := clock_hours >= 20.0 or clock_hours < 6.0
	var dawn := clock_hours >= 6.0 and clock_hours < 8.0
	var sunset := clock_hours >= 17.0 and clock_hours < 20.0
	var top := Color(0.20, 0.42, 0.72)
	var horizon := Color(0.66, 0.76, 0.86)
	var ambient := Color(0.60, 0.68, 0.82)
	var ambient_energy := 0.50
	var sun_color := Color(1.0, 0.95, 0.85)
	var energy := 0.88
	var elevation := -44.0
	if sunset:
		top = Color(0.22, 0.24, 0.47)
		horizon = Color(0.96, 0.58, 0.36)
		ambient = Color(0.66, 0.54, 0.60)
		ambient_energy = 0.55
		sun_color = Color(1.0, 0.64, 0.38)
		energy = 0.85
		elevation = -16.0
	elif night:
		top = Color(0.012, 0.022, 0.065)
		horizon = Color(0.10, 0.13, 0.23)
		ambient = Color(0.34, 0.42, 0.66)
		ambient_energy = 0.34
		sun_color = Color(0.55, 0.66, 0.95)
		energy = 0.14
		elevation = -30.0
	elif dawn:
		top = Color(0.30, 0.40, 0.62)
		horizon = Color(0.94, 0.68, 0.50)
		ambient = Color(0.64, 0.60, 0.68)
		ambient_energy = 0.55
		sun_color = Color(1.0, 0.76, 0.56)
		energy = 0.75
		elevation = -14.0
	sky_material.sky_top_color = top
	sky_material.sky_horizon_color = horizon
	sky_material.ground_horizon_color = horizon
	sky_material.ground_bottom_color = horizon.darkened(0.12)
	sky_material.sky_cover_modulate = Color(horizon.r, horizon.g, horizon.b, 0.10 if night else 0.40).lightened(0.35)
	environment.fog_light_color = horizon
	environment.ambient_light_color = ambient
	environment.ambient_light_energy = ambient_energy
	sun.light_energy = energy
	sun.light_color = sun_color
	sun.rotation_degrees = Vector3(elevation, 38.0, 0.0)
	for lamp in street_lights:
		lamp.visible = night or sunset
	for glow_material in street_lamp_glow_materials:
		glow_material.emission_energy_multiplier = 1.55 if night else (0.72 if sunset or dawn else 0.08)
	for window in window_nodes:
		var material := window.material_override as StandardMaterial3D
		if material != null:
			material.emission_energy_multiplier = 1.1 if night or sunset else 0.15
	if look != null:
		look.set_night(1.0 if night else (0.55 if sunset and clock_hours >= 18.5 else (0.2 if sunset or dawn else 0.0)))

func _update_interaction() -> void:
	if in_hotel:
		action_button.visible = false
		return
	current_interaction = -1
	var best := 19.0
	for i in range(interactions.size()):
		var interaction: Dictionary = interactions[i]
		var target_position: Vector3 = interaction.position
		if interaction.has("node"):
			var target_node := interaction.node as Node3D
			if not is_instance_valid(target_node):
				continue
			target_position = target_node.position
		var distance := Vector2(player_position.x - target_position.x, player_position.z - target_position.z).length()
		var interaction_range := 7.5 if str(interaction.kind) == "npc" else 19.0
		if distance < minf(best, interaction_range):
			best = distance
			current_interaction = i
	action_button.visible = current_interaction >= 0 and driving_car_index < 0
	if current_interaction >= 0:
		var selected: Dictionary = interactions[current_interaction]
		action_button.text = ("ПОГОВОРИТЬ: " if str(selected.kind) == "npc" else "ВОЙТИ: ") + str(selected.name)

func _interact() -> void:
	if current_interaction < 0 or current_interaction >= interactions.size():
		return
	var kind := str(interactions[current_interaction].kind)
	match kind:
		"npc":
			_interact_with_npc(interactions[current_interaction])
		"hotel":
			_enter_hotel()
		"cafe":
			_show_notice("Кафе %s: здесь можно сделать остановку во время прогулки." % city_name)
		"shop":
			_show_notice("Торговый квартал %s. Магазины и сервисы будут расширяться." % city_name)
		"dealership":
			_open_career_panel("АВТОСАЛОН · " + city_name, [["Городской седан · 180 000 ₽", "buy_sedan"], ["Семейный внедорожник · 420 000 ₽", "buy_suv"], ["Электромобиль · 650 000 ₽", "buy_ev"], ["Мой гараж и модернизация", "open_garage"]])
		"rental":
			_open_rental_panel()
		"car_service":
			_open_car_service_panel()
		"airport_office":
			_open_airport_management_panel()


func _pilot_progress() -> Dictionary:
	var progress: Variant = Sim.g("game_hub")
	return progress if progress is Dictionary else {}

func _airport_role_access(role: String, progress: Dictionary) -> Dictionary:
	var flights := int(progress.get("flights", 0))
	var landings := int(progress.get("landings", 0))
	var xp := int(progress.get("xp", 0))
	if role == "ground":
		return {"unlocked": flights >= 5 and xp >= 1500, "requirement": "5 завершённых рейсов и 1 500 XP (звание «Пилот»)"}
	if role == "atc":
		return {"unlocked": flights >= 15 and landings >= 10 and xp >= 3500, "requirement": "15 рейсов, 10 посадок и 3 500 XP (звание «Командир»)"}
	return {"unlocked": false, "requirement": "Неизвестная должность"}

func _open_airport_management_panel() -> void:
	var progress := _pilot_progress()
	var ground_access := _airport_role_access("ground", progress)
	var atc_access := _airport_role_access("atc", progress)
	var role := str(career_data.get("airport_role", "pilot"))
	var choices: Array = []
	var panel_title := "ДОПОЛНИТЕЛЬНАЯ КАРЬЕРА · " + airport_code
	if role == "ground" and bool(ground_access.unlocked):
		panel_title = "НАЗЕМНЫЕ СЛУЖБЫ · " + airport_code
		choices = [
			["Обслужить багаж следующего рейса", "ground_baggage"],
			["Заправить самолёт", "ground_refuel"],
			["Подготовить посадку пассажиров", "ground_boarding"],
			["Проверить прибытие техники и получить оплату", "ground_check_service"],
			["Подготовить выталкивание", "ground_pushback"],
			["Сменить должность", "airport_change_role"]
		]
	elif role == "atc" and bool(atc_access.unlocked):
		panel_title = "ДИСПЕТЧЕРСКАЯ · " + airport_code
		choices = [
			["Разрешить вылет следующему рейсу", "atc_clear_departure"],
			["Удержать рейс на рулении", "atc_hold_taxi"],
			["Разрешить посадку следующему рейсу", "atc_clear_landing"],
			["Сменить должность", "airport_change_role"]
		]
	else:
		choices = [
			["Наземные службы · %s" % ("ДОСТУПНО" if bool(ground_access.unlocked) else "ЗАКРЫТО"), "role_ground"],
			["Диспетчерская · %s" % ("ДОСТУПНО" if bool(atc_access.unlocked) else "ЗАКРЫТО"), "role_atc"],
			["Карьера пилота", "pilot_career_stats"],
			["Статистика аэропорта", "airport_stats"]
		]
	_open_career_panel(panel_title, choices)
	if career_status != null:
		career_status.text = "Основная профессия: пилот · %s · %d XP\nРейсы: %d · посадки: %d\nНаземные службы: %s\nДиспетчерская: %s" % [
			str(progress.get("rank", "Курсант")), int(progress.get("xp", 0)), int(progress.get("flights", 0)), int(progress.get("landings", 0)),
			str(ground_access.requirement), str(atc_access.requirement)
		]

func _airport_operation(action: String) -> void:
	var progress := _pilot_progress()
	var expected_role := "atc" if action.begins_with("atc_") else "ground"
	var access := _airport_role_access(expected_role, progress)
	if not bool(access.unlocked):
		_show_notice("Должность пока закрыта. Требование: %s." % str(access.requirement))
		return
	if str(career_data.get("airport_role", "pilot")) != expected_role:
		_show_notice("Сначала выберите открытую должность в администрации аэропорта.")
		return
	if world_ref == null or not is_instance_valid(world_ref) or not world_ref.has_method("airport_career_command"):
		_show_notice("Связь с диспетчерской пока недоступна. Вернитесь в аэропорт и повторите операцию.")
		return
	var live_result: Dictionary = world_ref.call("airport_career_command", airport_code, action)
	if not bool(live_result.get("ok", false)):
		_show_notice(str(live_result.get("message", "Операция сейчас недоступна.")))
		return
	var operations: Dictionary = career_data.get("airport_operations", {})
	if action in ["ground_baggage", "ground_refuel", "ground_boarding"]:
		var dispatches: Dictionary = career_data.get("airport_dispatches", {})
		dispatches[action] = int(dispatches.get(action, 0)) + 1
		career_data.airport_dispatches = dispatches
		_show_notice("%s Оплата начислится после прибытия техники." % str(live_result.get("message", "Заказ передан.")))
		_save_career()
		return
	var reward := 0
	var completion_message := str(live_result.get("message", "Операция завершена."))
	if action == "ground_check_service":
		var completed: Array = live_result.get("completed_services", [])
		var service_actions := {"refuel": "ground_refuel", "baggage": "ground_baggage", "boarding": "ground_boarding"}
		for service_key in completed:
			var completed_action := str(service_actions.get(str(service_key), ""))
			if completed_action.is_empty(): continue
			operations[completed_action] = int(operations.get(completed_action, 0)) + 1
			reward += 2000
		completion_message = "Подтверждено операций: %d." % completed.size()
	elif action.begins_with("atc_") or action == "ground_pushback":
		operations[action] = int(operations.get(action, 0)) + 1
		reward = 2500 if expected_role == "atc" else 3500
	career_data.airport_operations = operations
	if reward > 0:
		career_data.cash = int(career_data.get("cash", 0)) + reward
		_show_notice("%s · +%s ₽" % [completion_message, str(reward)])
	else:
		_show_notice(completion_message)
	_save_career()
	if career_status != null and is_instance_valid(career_status):
		career_status.text = "Баланс: %s ₽" % str(int(career_data.get("cash", 0)))

func _interact_with_npc(npc: Dictionary) -> void:
	var npc_name := str(npc.get("npc_name", "Житель"))
	_show_notice("%s: основная карьера здесь — пилот. Дополнительные должности аэропорта открываются по мере роста опыта и количества рейсов." % npc_name)

func _save_career() -> void:
	Sim.g("game_opt", "\"city_career\",%s" % JSON.stringify(career_data))
	Sim.persist()

func _open_career_panel(title: String, choices: Array) -> void:
	if career_panel != null and is_instance_valid(career_panel):
		career_panel.queue_free()
	career_panel = PanelContainer.new()
	career_panel.set_anchors_preset(Control.PRESET_CENTER)
	career_panel.position = Vector2(-270.0, -210.0)
	career_panel.custom_minimum_size = Vector2(540.0, 420.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.055, 0.09, 0.98)
	style.border_color = Color(0.42, 0.68, 0.82)
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	career_panel.add_theme_stylebox_override("panel", style)
	ui.add_child(career_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	career_panel.add_child(column)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 26)
	column.add_child(heading)
	career_status = Label.new()
	career_status.text = "Баланс: %s ₽" % str(int(career_data.get("cash", 250000)))
	career_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(career_status)
	for choice in choices:
		var button := Button.new()
		button.text = str(choice[0])
		button.custom_minimum_size = Vector2(0.0, 54.0)
		button.pressed.connect(_career_action.bind(str(choice[1])))
		column.add_child(button)
	var close := Button.new()
	close.text = "ЗАКРЫТЬ"
	close.pressed.connect(func(): career_panel.queue_free())
	column.add_child(close)

func _career_action(action: String) -> void:
	if action.begins_with("atc_") or action.begins_with("ground_"):
		_airport_operation(action)
		return
	if action == "open_garage":
		_open_garage_panel()
		return
	if action == "garage_close":
		if career_panel != null and is_instance_valid(career_panel): career_panel.queue_free()
		return
	if action == "garage_back_dealership":
		_open_career_panel("АВТОСАЛОН · " + city_name, [["Городской седан · 180 000 ₽", "buy_sedan"], ["Семейный внедорожник · 420 000 ₽", "buy_suv"], ["Электромобиль · 650 000 ₽", "buy_ev"], ["Мой гараж и модернизация", "open_garage"]])
		return
	if action.begins_with("garage_select_"):
		_open_car_upgrade_panel(int(action.trim_prefix("garage_select_")))
		return
	if action.begins_with("garage_drive_"):
		if career_panel != null and is_instance_valid(career_panel): career_panel.queue_free()
		_enter_owned_car(int(action.trim_prefix("garage_drive_")))
		return
	if action == "rental_drive":
		if career_panel != null and is_instance_valid(career_panel): career_panel.queue_free()
		_enter_rental_car()
		return
	if action.begins_with("service_"):
		_service_selected_car(action.trim_prefix("service_"))
		return
	if action.begins_with("upgrade_"):
		_upgrade_selected_car(action.trim_prefix("upgrade_"))
		return
	if action == "airport_change_role":
		_open_airport_management_panel()
		return
	if action == "pilot_career_stats":
		var progress := _pilot_progress()
		_open_career_panel("КАРЬЕРА ПИЛОТА", [
			["Звание: %s · XP: %d" % [str(progress.get("rank", "Курсант")), int(progress.get("xp", 0))], "pilot_stats_close"],
			["Рейсы: %d · посадки: %d" % [int(progress.get("flights", 0)), int(progress.get("landings", 0))], "pilot_stats_close"]
		])
		return
	if action == "rental_status":
		if career_panel != null and is_instance_valid(career_panel): career_panel.queue_free()
		return
	if action == "pilot_stats_close" or action == "airport_stats_close":
		if career_panel != null and is_instance_valid(career_panel):
			career_panel.queue_free()
		return
	if action == "airport_stats":
		var ops: Dictionary = career_data.get("airport_operations", {})
		var total := 0
		for value in ops.values():
			total += int(value)
		_open_career_panel("СТАТИСТИКА АЭРОПОРТА", [["Выполнено операций: %d" % total, "airport_stats_close"]])
		return
	var cash := int(career_data.get("cash", 250000))
	var cost := 0
	match action:
		"buy_sedan": cost = 180000
		"buy_suv": cost = 420000
		"buy_ev": cost = 650000
		"rent_car": cost = 12000
		"rent_van": cost = 28000
	if action.begins_with("rent_") and float(career_data.get("rental_until", 0.0)) > city_seconds:
		_show_notice("У вас уже есть арендованный транспорт. Сначала верните его.")
		return
	if action.begins_with("buy_") or action.begins_with("rent_"):
		if cash < cost:
			_show_notice("Недостаточно средств. Баланс: %s ₽." % str(cash))
			return
		career_data.cash = cash - cost
	if action.begins_with("buy_"):
		var model := action.trim_prefix("buy_")
		var cars := _city_car_records()
		cars.append({"model": model, "paint": _car_default_color(model).to_html(), "upgrades": {"engine": 0, "brakes": 0, "suspension": 0}})
		_save_city_car_records(cars)
		_refresh_owned_city_cars()
		_show_notice("Покупка оформлена! %s теперь стоит в личном гараже города %s." % [_car_display_name(model), city_name])
	elif action == "rent_car" or action == "rent_van":
		career_data.rental_until = city_seconds + 1440.0
		career_data.rental_type = "городской автомобиль" if action == "rent_car" else "микроавтобус"
		career_data.rental_city = airport_code
		career_data.rental_city_name = city_name
		career_data.rental_position = []
		career_data.rental_yaw = 0.0
		_refresh_rental_vehicle()
		_show_notice("Транспорт арендован на одни игровые сутки. Он ждёт вас у проката.")
	elif action == "return_rental":
		if float(career_data.get("rental_until", 0.0)) <= city_seconds:
			_show_notice("Нет активной аренды.")
		elif str(career_data.get("rental_city", airport_code)) != airport_code:
			_show_notice("Арендованный транспорт находится в городе %s. Верните его там." % str(career_data.get("rental_city_name", "аренды")))
		else:
			_end_rental("Аренда завершена. Спасибо, что вернули транспорт.")
	elif action == "role_atc" or action == "role_ground":
		var progress := _pilot_progress()
		var role := "atc" if action == "role_atc" else "ground"
		var access := _airport_role_access(role, progress)
		if not bool(access.unlocked):
			_show_notice("Должность пока закрыта. Требование: %s." % str(access.requirement))
			return
		career_data.airport_role = role
		_show_notice("Дополнительная должность открыта: %s." % ("диспетчер" if role == "atc" else "специалист наземных служб"))
		_save_career()
		_open_airport_management_panel()
		return
	_save_career()
	if career_status != null and is_instance_valid(career_status):
		career_status.text = "Баланс: %s ₽" % str(int(career_data.get("cash", 250000)))

func _open_rental_panel() -> void:
	var until := float(career_data.get("rental_until", 0.0))
	var choices: Array = []
	if until > city_seconds:
		var rental_city := str(career_data.get("rental_city", airport_code))
		if rental_city == airport_code:
			var remaining := maxi(0, int(ceil(until - city_seconds)))
			choices.append(["Сесть за руль · %s" % str(career_data.get("rental_type", "автомобиль")), "rental_drive"])
			choices.append(["Осталось: %d ч %d мин" % [remaining / 60, remaining % 60], "rental_status"])
			choices.append(["Вернуть транспорт", "return_rental"])
		else:
			choices.append(["Транспорт арендован в другом городе", "rental_status"])
			choices.append(["Вернуть можно в городе аренды", "rental_status"])
	else:
		choices.append(["Арендовать автомобиль · 12 000 ₽ / сутки", "rent_car"])
		choices.append(["Арендовать микроавтобус · 28 000 ₽ / сутки", "rent_van"])
	_open_career_panel("ПРОКАТ ТРАНСПОРТА · " + city_name, choices)


func _refresh_rental_vehicle() -> void:
	if is_instance_valid(rental_car_node): rental_car_node.queue_free()
	rental_car_node = null
	rental_car_data.clear()
	if float(career_data.get("rental_until", 0.0)) <= city_seconds: return
	if str(career_data.get("rental_city", airport_code)) != airport_code: return
	var is_van := str(career_data.get("rental_type", "городской автомобиль")) == "микроавтобус"
	var color := Color(0.82, 0.72, 0.36) if is_van else Color(0.20, 0.55, 0.72)
	rental_car_data = _create_city_vehicle(990, color)
	rental_car_node = rental_car_data.node
	rental_car_node.name = "RentalVehicle_%s" % airport_code
	var saved_position: Array = career_data.get("rental_position", [])
	if saved_position.size() >= 3:
		rental_car_node.position = Vector3(float(saved_position[0]), 0.0, float(saved_position[2]))
	else:
		rental_car_node.position = Vector3(-172.0, 0.0, -88.0)
	rental_car_node.rotation.y = float(career_data.get("rental_yaw", 0.0))
	for lamp in rental_car_data.front_lamps: (lamp as MeshInstance3D).visible = false
	for lamp in rental_car_data.brake_lamps: (lamp as MeshInstance3D).visible = false
	if is_van:
		_box(rental_car_node, Vector3(2.7, 0.62, 1.52), Vector3(-0.15, 2.45, 0.0), _material(color.lightened(0.10), 0.52))


func _end_rental(message: String) -> void:
	if driving_rental: _exit_owned_car()
	if is_instance_valid(rental_car_node): rental_car_node.queue_free()
	rental_car_node = null
	rental_car_data.clear()
	career_data.rental_until = 0.0
	career_data.rental_city = ""
	career_data.rental_position = []
	_save_career()
	_show_notice(message)


func _city_car_records() -> Array:
	var by_city: Dictionary = career_data.get("owned_cars_by_city", {})
	var records: Variant = by_city.get(airport_code, [])
	return records if records is Array else []


func _save_city_car_records(records: Array) -> void:
	var by_city: Dictionary = career_data.get("owned_cars_by_city", {})
	by_city[airport_code] = records
	career_data.owned_cars_by_city = by_city


func _car_default_color(model: String) -> Color:
	match model:
		"suv": return Color(0.18, 0.28, 0.34)
		"ev": return Color(0.18, 0.48, 0.68)
		_: return Color(0.68, 0.72, 0.76)


func _car_display_name(model: String) -> String:
	match model:
		"suv": return "Семейный внедорожник"
		"ev": return "Электромобиль"
		_: return "Городской седан"


func _refresh_owned_city_cars() -> void:
	for old_node in owned_city_car_nodes:
		if is_instance_valid(old_node):
			old_node.queue_free()
	owned_city_car_nodes.clear()
	owned_city_car_data.clear()
	var records := _city_car_records()
	for index in range(mini(records.size(), 8)):
		var record: Dictionary = records[index]
		var model := str(record.get("model", "sedan"))
		var paint := Color.from_string(str(record.get("paint", _car_default_color(model).to_html())), _car_default_color(model))
		var car_data := _create_city_vehicle(700 + index, paint)
		var car_node: Node3D = car_data.node
		var glass_tints := [Color(0.10, 0.18, 0.24), Color(0.055, 0.075, 0.10), Color(0.16, 0.22, 0.26)]
		var tint_index := clampi(int(record.get("glass_tint", 0)), 0, glass_tints.size() - 1)
		(car_data.glass_material as StandardMaterial3D).albedo_color = glass_tints[tint_index]
		var rim_colors := [Color(0.48, 0.52, 0.56), Color(0.12, 0.14, 0.16), Color(0.72, 0.60, 0.34), Color(0.72, 0.76, 0.80)]
		var rim_index := clampi(int(record.get("rim_style", 0)), 0, rim_colors.size() - 1)
		for hub in car_data.hub_nodes:
			(hub as MeshInstance3D).material_override = _material(rim_colors[rim_index], 0.32)
		if bool(record.get("body_kit", false)):
			var kit_material := _material(Color(0.055, 0.065, 0.075), 0.58)
			_box(car_node, Vector3(0.46, 0.12, 1.94), Vector3(-1.78, 1.35, 0.0), kit_material)
			_box(car_node, Vector3(3.2, 0.12, 0.08), Vector3(0.0, 0.50, 0.98), kit_material)
			_box(car_node, Vector3(3.2, 0.12, 0.08), Vector3(0.0, 0.50, -0.98), kit_material)
		car_node.name = "OwnedCar_%s_%02d" % [airport_code, index]
		var saved_position: Array = record.get("position", [])
		if saved_position.size() >= 3:
			car_node.position = Vector3(float(saved_position[0]), 0.0, float(saved_position[2]))
		else:
			car_node.position = Vector3(-190.0 + float(index) * 10.5, 0.0, -105.0)
		car_node.rotation.y = float(record.get("yaw", 0.0))
		# В гараже двигатель и ходовая не анимируются, фары выключены до появления системы вождения.
		for lamp in car_data.front_lamps:
			(lamp as MeshInstance3D).visible = false
		for lamp in car_data.rear_lamps:
			(lamp as MeshInstance3D).visible = true
		for lamp in car_data.brake_lamps:
			(lamp as MeshInstance3D).visible = false
		owned_city_car_nodes.append(car_node)
		owned_city_car_data.append(car_data)


func _open_garage_panel() -> void:
	var records := _city_car_records()
	var choices: Array = []
	if records.is_empty():
		choices.append(["В этом городе пока нет личных машин", "garage_close"])
	else:
		for index in range(records.size()):
			var record: Dictionary = records[index]
			var model := str(record.get("model", "sedan"))
			var upgrades: Dictionary = record.get("upgrades", {})
			var total_upgrades := int(upgrades.get("engine", 0)) + int(upgrades.get("brakes", 0)) + int(upgrades.get("suspension", 0))
			choices.append(["%s №%d · улучшений: %d" % [_car_display_name(model), index + 1, total_upgrades], "garage_select_%d" % index])
	choices.append(["Вернуться в автосалон", "garage_back_dealership"])
	_open_career_panel("ЛИЧНЫЙ ГАРАЖ · " + city_name, choices)
	if career_status != null:
		career_status.text = "Машины закреплены за городом %s (%s). В других городах будет отдельный гараж." % [city_name, airport_code]


func _open_car_service_panel() -> void:
	var records := _city_car_records()
	var choices: Array = []
	if records.is_empty():
		choices.append(["Сначала приобретите автомобиль", "garage_close"])
	else:
		for index in range(records.size()):
			var record: Dictionary = records[index]
			var model := str(record.get("model", "sedan"))
			choices.append(["%s №%d · двигатель %d%% · шины %d%%" % [_car_display_name(model), index + 1, int(record.get("engine_condition", 100)), int(record.get("tire_condition", 100))], "service_select_%d" % index])
	_open_career_panel("АВТОСЕРВИС · " + city_name, choices)


func _open_selected_service_panel(index: int) -> void:
	var records := _city_car_records()
	if index < 0 or index >= records.size():
		_show_notice("Машина не найдена в этом городе.")
		return
	selected_owned_car_index = index
	var record: Dictionary = records[index]
	_open_career_panel("ОБСЛУЖИВАНИЕ · " + _car_display_name(str(record.get("model", "sedan"))), [
		["Комплексный ремонт кузова · 15 000 ₽ · состояние %d%%" % int(record.get("car_condition", 100)), "service_repair"],
		["Замена масла и диагностика · 8 000 ₽ · двигатель %d%%" % int(record.get("engine_condition", 100)), "service_engine"],
		["Новый комплект шин · 10 000 ₽ · износ %d%%" % (100 - int(record.get("tire_condition", 100))), "service_tires"],
		["Спортивный обвес · 35 000 ₽ · %s" % ("установлен" if bool(record.get("body_kit", false)) else "не установлен"), "service_kit"],
		["Сменить диски · 12 000 ₽ · вариант %d/4" % (int(record.get("rim_style", 0)) + 1), "service_rims"],
		["Тонировка стёкол · 9 000 ₽ · вариант %d/3" % (int(record.get("glass_tint", 0)) + 1), "service_tint"],
		["Вернуться к списку машин", "service_back"]
	])


func _service_selected_car(service: String) -> void:
	if service.begins_with("select_"):
		if career_panel != null and is_instance_valid(career_panel): career_panel.queue_free()
		_open_selected_service_panel(int(service.trim_prefix("select_")))
		return
	if service == "back":
		_open_car_service_panel()
		return
	var records := _city_car_records()
	if selected_owned_car_index < 0 or selected_owned_car_index >= records.size():
		_show_notice("Выберите машину в списке автосервиса.")
		return
	var record: Dictionary = records[selected_owned_car_index]
	var costs := {"repair": 15000, "engine": 8000, "tires": 10000, "kit": 35000, "rims": 12000, "tint": 9000}
	var cost := int(costs.get(service, 0))
	if cost <= 0: return
	var cash := int(career_data.get("cash", 0))
	if cash < cost:
		_show_notice("Недостаточно средств. Требуется %d ₽." % cost)
		return
	career_data.cash = cash - cost
	match service:
		"repair":
			record.car_condition = 100
			_show_notice("Кузов и основные узлы восстановлены.")
		"engine":
			record.engine_condition = 100
			_show_notice("Масло заменено, двигатель прошёл диагностику.")
		"tires":
			record.tire_condition = 100
			_show_notice("Установлен новый комплект шин.")
		"kit":
			record.body_kit = not bool(record.get("body_kit", false))
			_show_notice("Спортивный обвес %s." % ("установлен" if bool(record.body_kit) else "снят"))
		"rims":
			record.rim_style = (int(record.get("rim_style", 0)) + 1) % 4
			_show_notice("Стиль дисков изменён. Вариант %d из 4." % (int(record.rim_style) + 1))
		"tint":
			record.glass_tint = (int(record.get("glass_tint", 0)) + 1) % 3
			_show_notice("Тонировка стёкол изменена. Вариант %d из 3." % (int(record.glass_tint) + 1))
	records[selected_owned_car_index] = record
	_save_city_car_records(records)
	_save_career()
	_refresh_owned_city_cars()
	_open_selected_service_panel(selected_owned_car_index)


func _open_car_upgrade_panel(index: int) -> void:
	var records := _city_car_records()
	if index < 0 or index >= records.size():
		_show_notice("Эта машина больше не найдена в гараже.")
		return
	selected_owned_car_index = index
	var record: Dictionary = records[index]
	var upgrades: Dictionary = record.get("upgrades", {})
	var choices := [
		["Двигатель · уровень %d/3 · 35 000 ₽" % int(upgrades.get("engine", 0)), "upgrade_engine"],
		["Тормоза · уровень %d/3 · 22 000 ₽" % int(upgrades.get("brakes", 0)), "upgrade_brakes"],
		["Подвеска · уровень %d/3 · 26 000 ₽" % int(upgrades.get("suspension", 0)), "upgrade_suspension"],
		["Покрасить кузов · 8 000 ₽", "upgrade_paint"],
		["СЕСТЬ ЗА РУЛЬ", "garage_drive_%d" % index],
		["Назад в гараж", "open_garage"]
	]
	_open_career_panel(_car_display_name(str(record.get("model", "sedan"))).to_upper(), choices)
	if career_status != null:
		career_status.text = "Улучшения сохраняются только у этой машины в городе %s." % city_name


func _upgrade_selected_car(upgrade: String) -> void:
	var records := _city_car_records()
	if selected_owned_car_index < 0 or selected_owned_car_index >= records.size():
		_show_notice("Сначала выберите автомобиль в гараже.")
		return
	var record: Dictionary = records[selected_owned_car_index]
	var upgrades: Dictionary = record.get("upgrades", {})
	var level := int(upgrades.get(upgrade, 0))
	if upgrade == "paint":
		var paints := ["D8E0E6", "263F56", "9C3430", "E0B64B", "202326", "F2F0E8"]
		var current := str(record.get("paint", _car_default_color(str(record.get("model", "sedan"))).to_html())).to_upper()
		var paint_index := paints.find(current)
		record.paint = paints[(paint_index + 1) % paints.size()]
		records[selected_owned_car_index] = record
		_save_city_car_records(records)
		_save_career()
		_refresh_owned_city_cars()
		_show_notice("Новый цвет кузова сохранён. Машина остаётся в этом городе.")
		_open_car_upgrade_panel(selected_owned_car_index)
		return
	if level >= 3:
		_show_notice("Это улучшение уже достигло максимального уровня.")
		return
	var cost := 35000 if upgrade == "engine" else (22000 if upgrade == "brakes" else 26000)
	var cash := int(career_data.get("cash", 0))
	if cash < cost:
		_show_notice("Недостаточно средств. Нужно %s ₽." % str(cost))
		return
	career_data.cash = cash - cost
	upgrades[upgrade] = level + 1
	record.upgrades = upgrades
	records[selected_owned_car_index] = record
	_save_city_car_records(records)
	_save_career()
	_show_notice("Модернизация выполнена: %s · уровень %d/3." % [upgrade, level + 1])
	_open_car_upgrade_panel(selected_owned_car_index)


func _enter_hotel() -> void:
	saved_outside_position = player_position
	saved_outside_yaw = yaw
	in_hotel = true
	world_root.visible = false
	interior_root.visible = true
	hotel_sleep_button.visible = true
	hotel_exit_button.visible = true
	action_button.visible = false
	hint_label.text = "Вы в гостиничном номере. Можно переночевать или вернуться на улицу."
	_update_camera()
	_show_notice("Гостиничный номер · отдых восстановит силы пилота.")

func _leave_hotel() -> void:
	in_hotel = false
	world_root.visible = true
	interior_root.visible = false
	hotel_sleep_button.visible = false
	hotel_exit_button.visible = false
	hint_label.text = "Левая половина экрана — движение · правая — обзор"
	player_position = saved_outside_position
	yaw = saved_outside_yaw
	_update_camera()
	_update_interaction()

func _sleep_until_morning() -> void:
	var dump = Sim.g("game_dump")
	if dump is Dictionary:
		city_nights = int(dump.get("city_nights", city_nights)) + 1
	# Ночёвка проходит внутриигровую ночь, снимает накопленную усталость и сохраняется.
	Sim.g("game_opt", "\"fatigue\",0")
	Sim.g("game_opt", "\"city_clock\",7.0")
	Sim.g("game_opt", "\"city_nights\",%d" % city_nights)
	Sim.g("game_opt", "\"city_seconds\",%s" % str(city_seconds))
	Sim.persist()
	clock_hours = 7.0
	_apply_clock()
	_update_clock_label()
	_leave_hotel()
	_show_notice("Доброе утро! Вы выспались, усталость восстановлена.")

func _show_notice(message: String) -> void:
	if notice_label != null and is_instance_valid(notice_label):
		notice_label.text = message
	notice_time = 4.0

func _enter_owned_car(index: int) -> void:
	var records := _city_car_records()
	if index < 0 or index >= records.size() or index >= owned_city_car_nodes.size():
		_show_notice("Автомобиль не найден в гараже этого города.")
		return
	var car_node := owned_city_car_nodes[index]
	if not is_instance_valid(car_node): return
	driving_car_index = index
	driving_rental = false
	var selected_record: Dictionary = records[index]
	driving_service_distance = float(selected_record.get("service_distance", 0.0))
	driving_tire_wear_distance = float(selected_record.get("tire_wear_distance", 0.0))
	driving_speed = 0.0
	drive_camera_orbit = 0.0
	player_position = car_node.position
	yaw = wrapf(float(car_node.rotation.y) - PI * 0.5, -PI, PI)
	action_button.visible = false
	drive_gas = false; drive_brake = false
	drive_gas_button.visible = true; drive_brake_button.visible = true; drive_exit_button.visible = true; drive_hint_label.visible = true
	hint_label.text = "Вы за рулём. Левый джойстик — поворот и движение, газ/тормоз — справа."
	_show_notice("Вы сели за руль. Уступайте дорогу пешеходам и соблюдайте сигналы.")
	_update_camera()


func _enter_rental_car() -> void:
	if float(career_data.get("rental_until", 0.0)) <= city_seconds or not is_instance_valid(rental_car_node):
		_show_notice("Аренда закончилась или транспорт недоступен.")
		return
	driving_car_index = 0
	driving_rental = true
	driving_speed = 0.0
	drive_camera_orbit = 0.0
	player_position = rental_car_node.position
	yaw = wrapf(float(rental_car_node.rotation.y) - PI * 0.5, -PI, PI)
	action_button.visible = false
	drive_gas = false; drive_brake = false
	drive_gas_button.visible = true; drive_brake_button.visible = true; drive_exit_button.visible = true; drive_hint_label.visible = true
	hint_label.text = "Арендованный транспорт · левый джойстик — руль"
	_show_notice("Вы за рулём арендованного транспорта. Возвратите его до окончания срока.")
	_update_camera()


func _exit_owned_car() -> void:
	if driving_car_index < 0: return
	var index := driving_car_index
	if driving_rental:
		if is_instance_valid(rental_car_node):
			var side := Vector3(cos(yaw), 0.0, -sin(yaw))
			player_position = rental_car_node.position + side * 3.0
			career_data.rental_position = [rental_car_node.position.x, 0.0, rental_car_node.position.z]
			career_data.rental_yaw = rental_car_node.rotation.y
			_save_career()
	elif index < owned_city_car_nodes.size():
		var car_node := owned_city_car_nodes[index]
		if is_instance_valid(car_node):
			var side := Vector3(cos(yaw), 0.0, -sin(yaw))
			player_position = car_node.position + side * 3.0
			var records := _city_car_records()
			if index < records.size():
				var record: Dictionary = records[index]
				record.position = [car_node.position.x, 0.0, car_node.position.z]
				record.yaw = car_node.rotation.y
				records[index] = record
				_save_city_car_records(records)
				_save_career()
	driving_car_index = -1
	driving_rental = false
	driving_speed = 0.0
	drive_gas = false; drive_brake = false
	if drive_gas_button != null: drive_gas_button.visible = false
	if drive_brake_button != null: drive_brake_button.visible = false
	if drive_exit_button != null: drive_exit_button.visible = false
	if drive_hint_label != null: drive_hint_label.visible = false
	hint_label.text = "Левая половина экрана — движение · правая — обзор"
	_update_camera()
	_update_interaction()


func _update_driving(delta: float) -> void:
	if driving_car_index < 0: return
	var car_node: Node3D = rental_car_node if driving_rental else (owned_city_car_nodes[driving_car_index] if driving_car_index < owned_city_car_nodes.size() else null)
	if not is_instance_valid(car_node): _exit_owned_car(); return
	var record: Dictionary = {"model": "suv" if str(career_data.get("rental_type", "")) == "микроавтобус" else "sedan", "upgrades": {}}
	if not driving_rental:
		var records := _city_car_records()
		if driving_car_index >= records.size(): _exit_owned_car(); return
		record = records[driving_car_index]
	var upgrades: Dictionary = record.get("upgrades", {})
	var steer_input := Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left")
	var pedal_input := Input.get_action_strength("ui_up") - Input.get_action_strength("ui_down")
	if absf(touch_move.x) > absf(steer_input): steer_input = touch_move.x
	if absf(touch_move.y) > absf(pedal_input): pedal_input = touch_move.y
	var engine_level := int(upgrades.get("engine", 0))
	var brake_level := int(upgrades.get("brakes", 0))
	var suspension_level := int(upgrades.get("suspension", 0))
	var model := str(record.get("model", "sedan"))
	var engine_condition := float(record.get("engine_condition", 100)) / 100.0
	var tire_condition := float(record.get("tire_condition", 100)) / 100.0
	var max_speed := (25.0 + float(engine_level) * 4.0 + (3.0 if model == "ev" else (1.0 if model == "suv" else 0.0))) * lerpf(0.78, 1.0, engine_condition)
	var acceleration := (8.0 + float(engine_level) * 1.6) * lerpf(0.65, 1.0, engine_condition)
	var braking := 13.0 + float(brake_level) * 2.2
	if drive_gas: pedal_input = maxf(pedal_input, 1.0)
	if drive_brake: pedal_input = minf(pedal_input, -1.0)
	if pedal_input > 0.05:
		driving_speed = move_toward(driving_speed, max_speed * pedal_input, acceleration * delta)
	elif pedal_input < -0.05:
		driving_speed = move_toward(driving_speed, -max_speed * 0.22, acceleration * 0.55 * delta)
	else:
		driving_speed = move_toward(driving_speed, 0.0, 2.0 * delta)
	if drive_brake:
		driving_speed = move_toward(driving_speed, 0.0, braking * delta)
	var speed_ratio := clampf(absf(driving_speed) / maxf(max_speed, 1.0), 0.0, 1.0)
	var steering_rate := lerpf(1.45, 0.48, speed_ratio) * (1.0 + float(suspension_level) * 0.035) * lerpf(0.68, 1.0, tire_condition)
	if absf(driving_speed) > 0.35:
		yaw -= steer_input * steering_rate * delta * signf(driving_speed)
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var previous_position := car_node.position
	var next_position := car_node.position + forward * driving_speed * delta
	var service_changed := false
	if not driving_rental and absf(driving_speed) > 2.0:
		var driven_distance := absf(driving_speed) * delta
		driving_service_distance += driven_distance
		driving_tire_wear_distance += driven_distance
		if driving_tire_wear_distance >= 1500.0:
			driving_tire_wear_distance = fposmod(driving_tire_wear_distance, 1500.0)
			record.tire_condition = maxi(35, int(record.get("tire_condition", 100)) - 1)
			service_changed = true
		if driving_service_distance >= 4500.0:
			driving_service_distance = fposmod(driving_service_distance, 4500.0)
			record.engine_condition = maxi(45, int(record.get("engine_condition", 100)) - 1)
			record.car_condition = maxi(40, int(record.get("car_condition", 100)) - 1)
			service_changed = true
	if service_changed:
		record.service_distance = driving_service_distance
		record.tire_wear_distance = driving_tire_wear_distance
		var updated_records := _city_car_records()
		if driving_car_index < updated_records.size():
			updated_records[driving_car_index] = record
			_save_city_car_records(updated_records)
	next_position.x = clampf(next_position.x, -CITY_LIMIT, CITY_LIMIT)
	next_position.z = clampf(next_position.z, -CITY_LIMIT, CITY_LIMIT)
	var blocked := false
	for rect in collision_rects:
		if (rect as Rect2).grow(1.0).has_point(Vector2(next_position.x, next_position.z)):
			blocked = true; break
	if not blocked:
		for traffic_data in moving_cars:
			var traffic_node := traffic_data.node as Node3D
			if is_instance_valid(traffic_node) and Vector2(next_position.x - traffic_node.position.x, next_position.z - traffic_node.position.z).length() < 4.0:
				blocked = true; break
	if not blocked:
		for parked_index in range(owned_city_car_nodes.size()):
			if not driving_rental and parked_index == driving_car_index: continue
			var parked_node := owned_city_car_nodes[parked_index]
			if is_instance_valid(parked_node) and Vector2(next_position.x - parked_node.position.x, next_position.z - parked_node.position.z).length() < 3.7:
				blocked = true; break
	if not blocked:
		for person_data in pedestrians:
			var person_node := person_data.node as Node3D
			if is_instance_valid(person_node) and Vector2(next_position.x - person_node.position.x, next_position.z - person_node.position.z).length() < 2.5:
				blocked = true
				if city_collision_notice_cooldown <= 0.0:
					_show_notice("Пешеход рядом — остановитесь и уступите дорогу.")
					city_collision_notice_cooldown = 2.0
				break
	if blocked:
		driving_speed = move_toward(driving_speed, 0.0, braking * 1.8 * delta)
	else:
		car_node.position = next_position
		player_position = next_position
	car_node.rotation.y = yaw + PI * 0.5
	_check_player_traffic_enforcement(previous_position, car_node.position, delta)
	_check_driving_traffic_cameras(car_node)
	var car_data: Dictionary = rental_car_data if driving_rental else owned_city_car_data[driving_car_index]
	for lamp in car_data.front_lamps: (lamp as MeshInstance3D).visible = true
	for lamp in car_data.brake_lamps: (lamp as MeshInstance3D).visible = drive_brake or absf(driving_speed) < 0.25
	for wheel in car_data.wheel_nodes:
		(wheel as MeshInstance3D).rotation.x += driving_speed * delta / 0.42
	if drive_hint_label != null:
		drive_hint_label.text = "Скорость: %d км/ч · левый джойстик — руль" % int(absf(driving_speed) * 3.6)
	_update_camera()


func _check_player_traffic_enforcement(previous_position: Vector3, next_position: Vector3, delta: float) -> void:
	if (driving_car_index < 0 and not driving_rental) or traffic_violation_cooldown > 0.0:
		return
	# STOP требует реальной короткой остановки; стояние в зоне накапливает время даже без движения.
	if _update_city_stop_sign_enforcement(previous_position, next_position, delta):
		report_player_traffic_violation("проезд без полной остановки перед знаком STOP", 1)
		return
	var travel := Vector2(next_position.x - previous_position.x, next_position.z - previous_position.z)
	if travel.length_squared() < 0.0001:
		return
	# Проверяем только уверенное движение вдоль одной из полос, чтобы поворот
	# через перекрёсток не считался пересечением стоп-линии боком.
	if maxf(absf(travel.x), absf(travel.y)) < minf(absf(travel.x), absf(travel.y)) * 1.25:
		return
	var axis := "x" if absf(travel.x) >= absf(travel.y) else "z"
	var direction := signf(travel.x) if axis == "x" else signf(travel.y)
	if is_zero_approx(direction):
		return
	var old_coordinate := previous_position.x if axis == "x" else previous_position.z
	var new_coordinate := next_position.x if axis == "x" else next_position.z
	var lane_coordinate := (previous_position.z + next_position.z) * 0.5 if axis == "x" else (previous_position.x + next_position.x) * 0.5
	for cross_x in [-80.0, 80.0]:
		for cross_z in [-80.0, 80.0]:
			var intersection_coordinate := float(cross_x) if axis == "x" else float(cross_z)
			var intersection_lane := float(cross_z) if axis == "x" else float(cross_x)
			if absf(lane_coordinate - intersection_lane) > 9.5:
				continue
			# Разметка стоп-линии расположена ровно в 8 м от центра перекрёстка.
			var stop_line := intersection_coordinate - direction * 8.0
			var crossed_line := (old_coordinate < stop_line and new_coordinate >= stop_line) if direction > 0.0 else (old_coordinate > stop_line and new_coordinate <= stop_line)
			if crossed_line and _traffic_signal_state(axis) == 0:
				report_player_traffic_violation("проезд на красный свет", 2)
				return
	# Двойная сплошная проходит между встречными потоками на центральных
	# проспектах. Пересечение проверяется поперёк полосы, а не по GPS-радиусу.
	var old_lateral := previous_position.z if axis == "x" else previous_position.x
	var new_lateral := next_position.z if axis == "x" else next_position.x
	var along_coordinate := (old_coordinate + new_coordinate) * 0.5
	for center_line in [-80.0, 80.0]:
		if absf(along_coordinate - center_line) < 14.0:
			continue
		for offset in [-0.42, 0.42]:
			var solid_coordinate: float = float(center_line) + float(offset)
			if absf((old_lateral + new_lateral) * 0.5 - solid_coordinate) > 4.0:
				continue
			var crossed_solid: bool = (old_lateral < solid_coordinate and new_lateral >= solid_coordinate) or (old_lateral > solid_coordinate and new_lateral <= solid_coordinate)
			if crossed_solid:
				report_player_traffic_violation("пересечение двойной сплошной линии", 2)
				return


func _update_city_stop_sign_enforcement(previous_position: Vector3, next_position: Vector3, delta: float) -> bool:
	var travel := Vector2(next_position.x - previous_position.x, next_position.z - previous_position.z)
	var aligned_motion := travel.length_squared() > 0.0001 and maxf(absf(travel.x), absf(travel.y)) >= minf(absf(travel.x), absf(travel.y)) * 1.25
	var travel_axis := "x" if absf(travel.x) >= absf(travel.y) else "z"
	var travel_direction := signf(travel.x) if travel_axis == "x" else signf(travel.y)
	for axis_value in ["x", "z"]:
		var axis := str(axis_value)
		for intersection_coordinate in [-250.0, 250.0]:
			for lane_value in [-80.0, 80.0]:
				for direction_value in [-1.0, 1.0]:
					var direction := float(direction_value)
					var key := "%s:%d:%d:%d" % [axis, int(intersection_coordinate), int(lane_value), int(direction)]
					var lane_coordinate := next_position.z if axis == "x" else next_position.x
					if absf(lane_coordinate - float(lane_value)) > 9.5:
						city_stop_sign_stopped_seconds.erase(key)
						continue
					var old_coordinate := previous_position.x if axis == "x" else previous_position.z
					var new_coordinate := next_position.x if axis == "x" else next_position.z
					var stop_line := float(intersection_coordinate) - direction * 8.0
					var distance_before := (stop_line - old_coordinate) * direction
					var distance_after := (stop_line - new_coordinate) * direction
					var crossed_line := distance_before > 0.0 and distance_after <= 0.0
					var has_progress := city_stop_sign_stopped_seconds.has(key)
					var stopped_seconds := float(city_stop_sign_stopped_seconds.get(key, 0.0))
					if crossed_line:
						city_stop_sign_stopped_seconds.erase(key)
						if stopped_seconds < 0.8:
							return true
						continue
					if has_progress:
						if distance_after >= 0.0 and distance_after <= 6.0:
							if absf(driving_speed) <= 0.8:
								city_stop_sign_stopped_seconds[key] = minf(stopped_seconds + delta, 5.0)
						elif distance_after > 6.5 or distance_after < -1.0:
							city_stop_sign_stopped_seconds.erase(key)
					elif aligned_motion and travel_axis == axis and travel_direction == direction and distance_after >= 0.0 and distance_after <= 6.0:
						city_stop_sign_stopped_seconds[key] = delta if absf(driving_speed) <= 0.8 else 0.0
	return false

func _move_player(delta: float) -> void:
	if driving_car_index >= 0:
		_update_driving(delta)
		return
	if police_arrest_timer > 0.0:
		_update_camera()
		return
	var input_vector := Vector2(
		Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
		Input.get_action_strength("ui_up") - Input.get_action_strength("ui_down")
	)
	if touch_move.length() > input_vector.length():
		input_vector = touch_move
	if input_vector.length() > 1.0:
		input_vector = input_vector.normalized()
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	# чуть отклонил — идёт, до конца — бежит
	var push := input_vector.length()
	var target := 0.0
	if push > 0.12:
		target = 6.8 if push > 0.93 else lerpf(1.3, 3.8, (push - 0.12) / 0.81)
	var direction := (right * input_vector.x + forward * input_vector.y).normalized()
	walk_velocity = walk_velocity.move_toward(direction * target, (16.0 if target > 0.0 else 24.0) * delta)
	var speed := walk_velocity.length()
	if speed > 0.01:
		var next_position := player_position + walk_velocity * delta
		next_position.x = clampf(next_position.x, -CITY_LIMIT, CITY_LIMIT)
		next_position.z = clampf(next_position.z, -CITY_LIMIT, CITY_LIMIT)
		# упёрся в стену — скользим вдоль неё, а не встаём колом
		if _walk_blocked(next_position):
			var only_x := Vector3(next_position.x, player_position.y, player_position.z)
			var only_z := Vector3(player_position.x, player_position.y, next_position.z)
			if not _walk_blocked(only_x):
				next_position = only_x; walk_velocity.z = 0.0
			elif not _walk_blocked(only_z):
				next_position = only_z; walk_velocity.x = 0.0
			else:
				next_position = player_position; walk_velocity = Vector3.ZERO
		for car_data in moving_cars:
			var traffic_car: Node3D = car_data.node
			if not is_instance_valid(traffic_car):
				continue
			var car_gap := Vector2(next_position.x - traffic_car.position.x, next_position.z - traffic_car.position.z).length()
			if car_gap < 3.0 and car_gap < Vector2(player_position.x - traffic_car.position.x, player_position.z - traffic_car.position.z).length():
				next_position = player_position
				walk_velocity = Vector3.ZERO
				if city_collision_notice_cooldown <= 0.0:
					if notice_label != null:
						_show_notice("Автомобиль остановился рядом. Не выходите на проезжую часть.")
					city_collision_notice_cooldown = 2.5
				break
		var moved := Vector2(next_position.x - player_position.x, next_position.z - player_position.z).length() / maxf(delta, 0.001)
		player_position = next_position
		if target > 0.0:
			player_heading = lerp_angle(player_heading, atan2(direction.x, direction.z), 1.0 - exp(-14.0 * delta))
			# камера мягко заходит за спину, пока идём вперёд и пальцем её не крутят
			if third_person and touch_look_id < 0 and input_vector.y > 0.35:
				yaw = lerp_angle(yaw, atan2(-direction.x, -direction.z), 1.0 - exp(-0.9 * delta))
		speed = moved
	if avatar != null:
		avatar.position = player_position
		avatar.rotation.y = player_heading if third_person else yaw + PI
		avatar.animate(speed, delta)
	_update_camera()

func _input(event: InputEvent) -> void:
	if in_hotel:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_leave_hotel()
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			var on_drive_control := (drive_gas_button != null and drive_gas_button.visible and drive_gas_button.get_global_rect().has_point(touch.position)) or (drive_brake_button != null and drive_brake_button.visible and drive_brake_button.get_global_rect().has_point(touch.position)) or (drive_exit_button != null and drive_exit_button.visible and drive_exit_button.get_global_rect().has_point(touch.position))
			if on_drive_control: return
			if touch.position.x < get_viewport().get_visible_rect().size.x * 0.48 and touch_move_id < 0:
				touch_move_id = touch.index
				touch_origin = touch.position
				touch_move = Vector2.ZERO
				_place_joystick(touch_origin, Vector2.ZERO)
			elif touch_look_id < 0:
				touch_look_id = touch.index
		else:
			if touch.index == touch_move_id:
				touch_move_id = -1
				touch_move = Vector2.ZERO
				_rest_joystick()
			if touch.index == touch_look_id:
				touch_look_id = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == touch_move_id:
			touch_move = (drag.position - touch_origin) / JOY_RADIUS
			if touch_move.length() > 1.0:
				touch_move = touch_move.normalized()
			_place_joystick(touch_origin, touch_move)
			touch_move.y = -touch_move.y   # палец вверх — вперёд
		elif drag.index == touch_look_id:
			if driving_car_index >= 0:
				drive_camera_orbit -= drag.relative.x * 0.0032
			else:
				yaw -= drag.relative.x * 0.0032
			pitch = clampf(pitch - drag.relative.y * 0.0028, -0.9 if third_person and driving_car_index < 0 else -0.65, 0.35 if third_person and driving_car_index < 0 else 0.60)
			_update_camera()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if driving_car_index >= 0: _exit_owned_car()
		else: exit_requested.emit()

func persist_city_state() -> void:
	if driving_car_index >= 0: _exit_owned_car()
	Sim.g("game_opt", "\"city_clock\",%s" % str(clock_hours))
	Sim.g("game_opt", "\"city_nights\",%d" % city_nights)
	Sim.g("game_opt", "\"city_seconds\",%s" % str(city_seconds))
	Sim.persist()

func _process(delta: float) -> void:
	if joy_base != null:
		joy_base.visible = not in_hotel
		joy_knob.visible = not in_hotel
		view_button.visible = not in_hotel and driving_car_index < 0
		if touch_move_id < 0: _rest_joystick()
		_hint_seconds -= delta
		hint_label.visible = _hint_seconds > 0.0
	if avatar != null and (in_hotel or driving_car_index >= 0):
		avatar.visible = false
	city_collision_notice_cooldown = maxf(0.0, city_collision_notice_cooldown - delta)
	_update_city_police(delta)
	if not in_hotel:
		_move_player(delta)
		_update_city_pedestrian_crossings(delta)
		_update_city_buses(delta)
		_update_city_traffic(delta)
		for person_data in pedestrians:
			var person: Node3D = person_data.node
			var route: Array = person_data.route
			var waypoint_index := int(person_data.waypoint) % route.size()
			var target: Vector3 = route[waypoint_index]
			var offset := target - person.position
			offset.y = 0.0
			var distance := offset.length()
			var travel := float(person_data.pace) * delta
			if distance <= travel + 0.04:
				person.position = target
				person_data.waypoint = (waypoint_index + 1) % route.size()
			else:
				var direction := offset / maxf(distance, 0.001)
				person.position += direction * travel
				person.rotation.y = atan2(direction.x, direction.z)
			_animate_city_pedestrian(person_data.rig, city_seconds * 7.0 + float(person_data.phase))
		var nearby_before := current_interaction
		_update_interaction()
		if nearby_before != current_interaction:
			pass
		clock_hours = fposmod(clock_hours + delta / 60.0, 24.0)
		var minute := int(floor(clock_hours * 60.0))
		if minute != _last_clock_minute:
			_last_clock_minute = minute
			_update_clock_label()
			_apply_clock()
	city_seconds += delta
	if float(career_data.get("rental_until", 0.0)) > 0.0 and city_seconds >= float(career_data.get("rental_until", 0.0)):
		_end_rental("Срок аренды истёк. Транспорт возвращён прокатной службе.")
	if notice_time > 0.0:
		notice_time -= delta
		if notice_time <= 0.0 and notice_label != null:
			notice_label.text = ""
