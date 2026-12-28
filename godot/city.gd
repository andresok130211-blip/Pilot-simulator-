extends Node3D
## Локальный город у выбранного аэропорта. Геометрия детерминирована кодом аэропорта.
signal exit_requested

const CITY_LIMIT := 325.0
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
var pitch := -0.04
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
var window_nodes: Array[MeshInstance3D] = []
var street_lights: Array[Light3D] = []
var moving_cars: Array[Dictionary] = []
var pedestrians: Array[Dictionary] = []
var notice_time := 0.0
var _last_clock_minute := -1
var _base_city_hue := 0.55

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
	world_root = Node3D.new()
	world_root.name = "CityWorld"
	add_child(world_root)
	_build_environment()
	_build_city()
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
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.76, 0.82)
	environment.ambient_light_energy = 0.85
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.62, 0.70, 0.78)
	environment.fog_density = 0.0012
	world_environment.environment = environment
	add_child(world_environment)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 28.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)

func _build_city() -> void:
	var ground := _material(Color(0.22, 0.30, 0.24))
	var asphalt := _material(Color(0.075, 0.085, 0.10), 0.96)
	var sidewalk := _material(Color(0.48, 0.49, 0.47), 0.92)
	var plaza_mat := _material(Color(0.57, 0.56, 0.50))
	var water := _material(Color(0.07, 0.31, 0.43), 0.22)
	_box(world_root, Vector3(700.0, 0.6, 700.0), Vector3(0.0, -0.42, 0.0), ground)
	# Главные проспекты и поперечные улицы формируют понятный каркас города.
	for x in [-250.0, -80.0, 80.0, 250.0]:
		_box(world_root, Vector3(18.0, 0.12, 650.0), Vector3(x, 0.0, 0.0), asphalt)
		_box(world_root, Vector3(28.0, 0.16, 650.0), Vector3(x - 14.0, -0.02, 0.0), sidewalk)
		_box(world_root, Vector3(28.0, 0.16, 650.0), Vector3(x + 14.0, -0.02, 0.0), sidewalk)
	for z in [-250.0, -80.0, 80.0, 250.0]:
		_box(world_root, Vector3(650.0, 0.12, 18.0), Vector3(0.0, 0.0, z), asphalt)
		_box(world_root, Vector3(650.0, 0.16, 28.0), Vector3(0.0, -0.02, z - 14.0), sidewalk)
		_box(world_root, Vector3(650.0, 0.16, 28.0), Vector3(0.0, -0.02, z + 14.0), sidewalk)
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
	_add_street_lights()
	_add_special_building("ГОСТИНИЦА", Vector3(-44.0, 0.0, -62.0), Vector2(30.0, 23.0), 22.0, Color(0.48, 0.36, 0.25))
	_add_special_building("КАФЕ", Vector3(47.0, 0.0, -62.0), Vector2(24.0, 20.0), 10.0, Color(0.65, 0.36, 0.19))
	_add_special_building("МАГАЗИНЫ", Vector3(155.0, 0.0, 60.0), Vector2(34.0, 22.0), 13.0, Color(0.30, 0.46, 0.60))
	_add_city_sign()
	_add_traffic_and_people()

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
	var body := _box(root, Vector3(footprint.x, height, footprint.y), Vector3(0.0, height * 0.5, 0.0), _material(facade), true)
	var roof_color := facade.darkened(0.28)
	_box(root, Vector3(footprint.x + 1.0, 0.65, footprint.y + 1.0), Vector3(0.0, height + 0.30, 0.0), _material(roof_color))
	var glass := _material(Color(0.15, 0.28, 0.38), 0.22, true)
	var glass_height := clampf(height * 0.52, 2.2, 14.0)
	var glass_width := footprint.x * 0.70
	var win := _box(root, Vector3(glass_width, glass_height, 0.15), Vector3(0.0, height * 0.57, -footprint.y * 0.5 - 0.09), glass)
	window_nodes.append(win)
	return root

func _add_special_building(label: String, pos: Vector3, footprint: Vector2, height: float, color: Color) -> void:
	var root := _add_building(pos, 1, footprint, height)
	var sign_label := Label3D.new()
	sign_label.text = label
	sign_label.font_size = 48
	sign_label.pixel_size = 0.012
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.position = Vector3(0.0, height + 2.0, -footprint.y * 0.5 - 0.6)
	sign_label.modulate = Color(1.0, 0.92, 0.68)
	root.add_child(sign_label)
	# Контрастная входная группа рядом с фасадом.
	_box(root, Vector3(5.0, 3.2, 0.5), Vector3(0.0, 1.6, -footprint.y * 0.5 - 0.35), _material(color, 0.35))
	var kind := "hotel" if label == "ГОСТИНИЦА" else ("cafe" if label == "КАФЕ" else "shop")
	interactions.append({"name": label, "kind": kind, "position": Vector3(pos.x, 0.0, pos.z - footprint.y * 0.5 - 10.0)})
	
func _add_tree(pos: Vector3) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.35
	trunk.bottom_radius = 0.48
	trunk.height = 3.0
	var trunk_node := MeshInstance3D.new()
	trunk_node.mesh = trunk
	trunk_node.material_override = _material(Color(0.28, 0.18, 0.11))
	trunk_node.position = pos + Vector3(0.0, 1.5, 0.0)
	world_root.add_child(trunk_node)
	var crown := SphereMesh.new()
	crown.radius = rng.randf_range(2.0, 3.2)
	crown.height = crown.radius * 2.0
	var crown_node := MeshInstance3D.new()
	crown_node.mesh = crown
	crown_node.material_override = _material(Color.from_hsv(rng.randf_range(0.23, 0.36), 0.46, rng.randf_range(0.35, 0.56)))
	crown_node.position = pos + Vector3(0.0, 4.1, 0.0)
	world_root.add_child(crown_node)

func _add_street_lights() -> void:
	var pole_material := _material(Color(0.18, 0.20, 0.23), 0.45)
	for x in [-80.0, 80.0]:
		for z in [-210.0, -35.0, 140.0, 245.0]:
			var pole := CylinderMesh.new()
			pole.top_radius = 0.10
			pole.bottom_radius = 0.16
			pole.height = 6.5
			var node := MeshInstance3D.new()
			node.mesh = pole
			node.material_override = pole_material
			node.position = Vector3(x + 12.0, 3.25, z + 12.0)
			world_root.add_child(node)
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x + 12.0, 6.2, z + 12.0)
			lamp.light_color = Color(1.0, 0.78, 0.52)
			lamp.light_energy = 0.8
			lamp.omni_range = 18.0
			lamp.visible = false
			world_root.add_child(lamp)
			street_lights.append(lamp)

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

func _add_traffic_and_people() -> void:
	var car_colors := [Color(0.72, 0.16, 0.13), Color(0.15, 0.28, 0.64), Color(0.76, 0.72, 0.60), Color(0.15, 0.42, 0.30)]
	for i in range(4):
		var car := Node3D.new()
		world_root.add_child(car)
		_box(car, Vector3(4.2, 1.35, 2.0), Vector3(0.0, 1.05, 0.0), _material(car_colors[i]))
		_box(car, Vector3(2.1, 0.85, 1.7), Vector3(-0.2, 2.0, 0.0), _material(Color(0.17, 0.27, 0.34), 0.22))
		moving_cars.append({"node": car, "phase": float(i) * 155.0, "direction": 1.0 if i % 2 == 0 else -1.0})
	for i in range(6):
		var person := Node3D.new()
		world_root.add_child(person)
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.42
		capsule.height = 1.75
		var figure := MeshInstance3D.new()
		figure.mesh = capsule
		figure.material_override = _material(Color.from_hsv(rng.randf_range(0.0, 1.0), 0.48, 0.82))
		figure.position.y = 0.95
		person.add_child(figure)
		pedestrians.append({"node": person, "phase": float(i) * TAU / 6.0, "radius": rng.randf_range(16.0, 30.0)})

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
	add_child(camera)
	camera.make_current()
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
	hint_label = _make_label(root, "Левая половина экрана — движение · правая — обзор", 17, Vector2(22.0, 104.0))
	notice_label = _make_label(root, "", 21, Vector2(250.0, 110.0))
	notice_label.custom_minimum_size = Vector2(780.0, 70.0)
	action_button = _make_button(root, "ВЗАИМОДЕЙСТВОВАТЬ", Vector2.ZERO, Vector2(300.0, 68.0), _interact)
	action_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	action_button.offset_left = -320.0
	action_button.offset_top = -92.0
	action_button.offset_right = -18.0
	action_button.offset_bottom = -18.0
	action_button.visible = false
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

func _update_camera() -> void:
	if not is_instance_valid(camera):
		return
	if in_hotel:
		camera.position = HOTEL_ROOM_POS + Vector3(0.0, 1.7, 4.0)
		camera.rotation = Vector3(-0.08, 0.22, 0.0)
	else:
		camera.position = player_position + Vector3(0.0, 1.68, 0.0)
		camera.rotation = Vector3(pitch, yaw, 0.0)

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
	var top := Color(0.08, 0.14, 0.27)
	var horizon := Color(0.45, 0.54, 0.66)
	var energy := 1.0
	if sunset:
		top = Color(0.19, 0.16, 0.30)
		horizon = Color(0.88, 0.43, 0.25)
		energy = 0.55
	elif night:
		top = Color(0.015, 0.025, 0.075)
		horizon = Color(0.07, 0.11, 0.20)
		energy = 0.12
	elif dawn:
		top = Color(0.28, 0.34, 0.50)
		horizon = Color(0.82, 0.57, 0.39)
		energy = 0.72
	sky_material.sky_top_color = top
	sky_material.sky_horizon_color = horizon
	sky_material.ground_horizon_color = horizon
	sky_material.ground_bottom_color = horizon.darkened(0.12)
	environment.fog_light_color = horizon
	environment.ambient_light_color = horizon.lightened(0.2)
	environment.ambient_light_energy = 0.65 if night else 0.95
	sun.light_energy = energy
	sun.light_color = Color(0.52, 0.62, 0.92) if night else (Color(1.0, 0.72, 0.52) if sunset or dawn else Color(1.0, 0.96, 0.84))
	sun.rotation_degrees = Vector3(-18.0 if night else (-8.0 if sunset or dawn else -52.0), 28.0, 0.0)
	for lamp in street_lights:
		lamp.visible = night or sunset
	for window in window_nodes:
		var material := window.material_override as StandardMaterial3D
		if material != null:
			material.emission_energy_multiplier = 1.1 if night or sunset else 0.15

func _update_interaction() -> void:
	if in_hotel:
		action_button.visible = false
		return
	current_interaction = -1
	var best := 19.0
	for i in range(interactions.size()):
		var distance := Vector2(player_position.x - float(interactions[i].position.x), player_position.z - float(interactions[i].position.z)).length()
		if distance < best:
			best = distance
			current_interaction = i
	action_button.visible = current_interaction >= 0
	if current_interaction >= 0:
		action_button.text = "ВОЙТИ: " + str(interactions[current_interaction].name)

func _interact() -> void:
	if current_interaction < 0 or current_interaction >= interactions.size():
		return
	var kind := str(interactions[current_interaction].kind)
	match kind:
		"hotel":
			_enter_hotel()
		"cafe":
			_show_notice("Кафе %s: здесь можно сделать остановку во время прогулки." % city_name)
		"shop":
			_show_notice("Торговый квартал %s. Магазины и сервисы будут расширяться." % city_name)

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
	Sim.persist()
	clock_hours = 7.0
	_apply_clock()
	_update_clock_label()
	_leave_hotel()
	_show_notice("Доброе утро! Вы выспались, усталость восстановлена.")

func _show_notice(message: String) -> void:
	notice_label.text = message
	notice_time = 4.0

func _move_player(delta: float) -> void:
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
	var direction := (right * input_vector.x + forward * input_vector.y)
	if direction.length_squared() > 0.001:
		direction = direction.normalized()
		var next_position := player_position + direction * WALK_SPEED * delta
		next_position.x = clampf(next_position.x, -CITY_LIMIT, CITY_LIMIT)
		next_position.z = clampf(next_position.z, -CITY_LIMIT, CITY_LIMIT)
		var blocked := false
		for rect in collision_rects:
			if rect.has_point(Vector2(next_position.x, next_position.z)):
				blocked = true
				break
		if not blocked:
			player_position = next_position
	_update_camera()

func _input(event: InputEvent) -> void:
	if in_hotel:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_leave_hotel()
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if touch.position.x < get_viewport().get_visible_rect().size.x * 0.48 and touch_move_id < 0:
				touch_move_id = touch.index
				touch_origin = touch.position
				touch_move = Vector2.ZERO
			elif touch_look_id < 0:
				touch_look_id = touch.index
		else:
			if touch.index == touch_move_id:
				touch_move_id = -1
				touch_move = Vector2.ZERO
			if touch.index == touch_look_id:
				touch_look_id = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == touch_move_id:
			touch_move = (drag.position - touch_origin) / 64.0
			if touch_move.length() > 1.0:
				touch_move = touch_move.normalized()
		elif drag.index == touch_look_id:
			yaw -= drag.relative.x * 0.0032
			pitch = clampf(pitch - drag.relative.y * 0.0028, -0.65, 0.60)
			_update_camera()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		exit_requested.emit()

func persist_city_state() -> void:
	Sim.g("game_opt", "\"city_clock\",%s" % str(clock_hours))
	Sim.g("game_opt", "\"city_nights\",%d" % city_nights)
	Sim.persist()

func _process(delta: float) -> void:
	if not in_hotel:
		_move_player(delta)
		for car_data in moving_cars:
			var car: Node3D = car_data.node
			var direction := float(car_data.direction)
			var x := fposmod(float(car_data.phase) + city_seconds * 6.0 * direction + 325.0, 650.0) - 325.0
			car.position = Vector3(x, 0.0, 80.0 if direction > 0.0 else -80.0)
		for person_data in pedestrians:
			var person: Node3D = person_data.node
			var angle := city_seconds * 0.22 + float(person_data.phase)
			var radius := float(person_data.radius)
			person.position = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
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
	if notice_time > 0.0:
		notice_time -= delta
		if notice_time <= 0.0 and notice_label != null:
			notice_label.text = ""
