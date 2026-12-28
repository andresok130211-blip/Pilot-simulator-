extends Node3D
## Компактный 3D-хаб аэропорта. Рейсы и услуги открывают существующие экраны симулятора.
signal flights_requested
signal services_requested
signal hangar_requested
signal settings_requested
signal main_menu_requested

var airport_code := "APT"
var airport_city := "Аэропорт"
var selected_plane := "a320"
var pause_layer: ColorRect
var main_layer: CanvasLayer
var interaction_panel: PanelContainer
var interaction_title: Label
var interaction_body: Label
var interaction_action_button: Button
var interaction_action := ""
var checkin_completed := false
var _paused := false
var hub_camera: Camera3D
var walk_axis := Vector2.ZERO
var planner_panel: PanelContainer
var planner_destination: LineEdit
var planner_date: LineEdit
var planner_time: LineEdit
var planner_notes: LineEdit

const PLANE_MODELS := {
	"ssj": "CRJ200", "crj2": "CRJ200", "e190": "A320", "e175": "CRJ200",
	"mc21": "A321", "t204": "TU204", "a320": "A320", "b738": "B737",
	"a321": "A321", "a330": "A330", "a350": "A350", "a380": "A380",
	"a388": "A388", "a3st": "A3ST", "b748": "B748", "b767": "B767",
	"b77w": "B77W", "b787": "B787", "crj200": "CRJ200", "drone": "drone",
	"evtol": "EVTOL"
}

func _ready() -> void:
	_read_airport()
	_build_environment()
	_build_terminal()
	_build_apron()
	_build_aircraft()
	_build_lights()
	_build_ui()
	_build_planning_office()

func _read_airport() -> void:
	var hub: Dictionary = Sim.g("game_hub")
	airport_code = str(hub.get("loc", "APT"))
	airport_city = str(hub.get("city", "Аэропорт"))
	selected_plane = str(hub.get("plane", "a320"))
	if airport_city.strip_edges() == "":
		airport_city = "Аэропорт " + airport_code

func _material(color: Color, roughness: float = 0.78, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	material.metallic_specular = 0.42
	return material

func _box(parent: Node3D, size: Vector3, position_: Vector3, material: Material, shadow: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position_
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

func _build_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.34, 0.66)
	sky_material.sky_horizon_color = Color(0.72, 0.78, 0.84)
	sky_material.ground_horizon_color = Color(0.58, 0.65, 0.72)
	sky_material.ground_bottom_color = Color(0.24, 0.30, 0.38)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.68, 0.73, 0.82)
	environment.ambient_light_energy = 0.82
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.08
	environment.adjustment_contrast = 1.08
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.56, 0.66, 0.77)
	environment.fog_density = 0.00065
	world_environment.environment = environment
	add_child(world_environment)

	hub_camera = Camera3D.new()
	hub_camera.name = "AirportHubCamera"
	hub_camera.position = Vector3(18.0, 15.5, 55.0)
	hub_camera.fov = 58.0
	add_child(hub_camera)
	hub_camera.look_at(Vector3(0.0, 7.0, -2.0), Vector3.UP)
	hub_camera.make_current()

	var sun := DirectionalLight3D.new()
	sun.name = "AirportHubSun"
	sun.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.91, 0.78)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 155.0
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.1
	sun.shadow_blur = 0.5
	add_child(sun)

func _build_terminal() -> void:
	var concrete := _material(Color(0.48, 0.53, 0.58), 0.9)
	var dark_concrete := _material(Color(0.18, 0.23, 0.29), 0.88)
	var glass := _material(Color(0.20, 0.43, 0.58, 0.72), 0.16, 0.24)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := _material(Color(0.58, 0.66, 0.73), 0.32, 0.72)
	var warm := _material(Color(0.96, 0.72, 0.28), 0.5, 0.1)
	var screen := _material(Color(0.018, 0.08, 0.12), 0.35, 0.12)
	screen.emission_enabled = true
	screen.emission = Color(0.02, 0.18, 0.24)
	screen.emission_energy_multiplier = 0.8

	_box(self, Vector3(300.0, 0.8, 250.0), Vector3(0.0, -0.55, 0.0), concrete, false)
	_box(self, Vector3(132.0, 24.0, 28.0), Vector3(0.0, 12.0, -27.0), concrete)
	_box(self, Vector3(136.0, 1.6, 32.0), Vector3(0.0, 24.3, -27.0), dark_concrete)
	_box(self, Vector3(130.0, 17.5, 0.65), Vector3(0.0, 11.0, -12.6), glass, false)
	_box(self, Vector3(130.0, 1.0, 1.2), Vector3(0.0, 20.2, -11.9), metal)
	_box(self, Vector3(2.0, 18.0, 1.0), Vector3(-62.0, 11.0, -11.8), metal)
	_box(self, Vector3(2.0, 18.0, 1.0), Vector3(62.0, 11.0, -11.8), metal)
	_box(self, Vector3(130.0, 0.65, 12.0), Vector3(0.0, 22.8, -5.5), metal)
	_box(self, Vector3(130.0, 0.35, 11.0), Vector3(0.0, 21.8, -5.5), warm, false)

	for index in range(11):
		var x := -56.0 + float(index) * 11.2
		_box(self, Vector3(0.32, 15.8, 0.42), Vector3(x, 10.5, -12.0), metal, false)
		_box(self, Vector3(0.18, 14.5, 0.25), Vector3(x + 1.8, 10.5, -12.25), warm, false)

	# Внутренние стойки регистрации и светящееся табло вылета.
	for index in range(5):
		var x := -39.0 + float(index) * 19.5
		_box(self, Vector3(10.0, 1.25, 4.2), Vector3(x, 1.3, -20.0), dark_concrete)
		_box(self, Vector3(10.1, 0.16, 4.25), Vector3(x, 2.02, -20.0), metal, false)
		_box(self, Vector3(1.8, 1.1, 0.2), Vector3(x, 2.85, -21.8), screen, false)
		var label := Label3D.new()
		label.text = "CHECK-IN %02d" % (index + 1)
		label.font_size = 30
		label.pixel_size = 0.018
		label.modulate = Color(0.78, 0.93, 1.0)
		label.outline_size = 4
		label.position = Vector3(x - 4.5, 4.0, -22.0)
		add_child(label)
		_add_interaction_box("CheckIn_%02d" % (index + 1), Vector3(10.5, 3.4, 5.0), Vector3(x, 2.0, -20.0), "Регистрация · стойка %02d" % (index + 1), "Подтвердите регистрацию на рейс. После этого можно перейти к табло вылетов и выбрать маршрут.", "checkin")

	_box(self, Vector3(24.0, 5.0, 0.7), Vector3(0.0, 17.0, -11.9), screen, false)
	_add_interaction_box("DepartureBoardInteraction", Vector3(25.0, 6.0, 2.0), Vector3(0.0, 17.0, -11.5), "Табло вылетов", "Откройте список доступных рейсов из текущего аэропорта.", "flights")
	var board := Label3D.new()
	board.text = "DEPARTURES  /  ВЫЛЕТЫ\n%s  ·  %s\nGATE  04     BOARDING" % [airport_code, airport_city.to_upper()]
	board.font_size = 38
	board.pixel_size = 0.032
	board.modulate = Color(0.42, 0.95, 0.88)
	board.outline_size = 5
	board.position = Vector3(-10.6, 16.0, -11.45)
	add_child(board)

	# Телетрап с остеклённым переходом к месту стоянки.
	_box(self, Vector3(19.0, 5.0, 5.0), Vector3(19.0, 12.5, -8.0), glass, false)
	_box(self, Vector3(22.0, 0.45, 5.8), Vector3(19.0, 15.2, -8.0), metal)
	_box(self, Vector3(12.0, 5.8, 0.7), Vector3(19.0, 10.8, -5.0), glass, false)
	_box(self, Vector3(8.0, 0.7, 7.0), Vector3(19.0, 1.8, -2.5), metal)
	_box(self, Vector3(7.4, 0.4, 0.6), Vector3(19.0, 2.25, -5.7), warm, false)
	_add_interaction_box("BoardingGateInteraction", Vector3(10.0, 7.0, 8.0), Vector3(19.0, 6.0, -4.0), "Выход на посадку · Gate 04", "Переход к выбору рейса и предполётной подготовке.", "flights")

	# Подсветка входной группы и входные двери.
	_box(self, Vector3(15.0, 11.0, 0.45), Vector3(0.0, 7.0, -12.0), glass, false)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(0.7, 10.0, 1.0), Vector3(side * 8.0, 5.0, -10.8), metal)
		_box(self, Vector3(5.0, 0.28, 0.4), Vector3(side * 8.0, 10.4, -10.8), warm, false)

func _build_apron() -> void:
	var asphalt := _material(Color(0.075, 0.09, 0.11), 0.96)
	var paint := _material(Color(0.93, 0.89, 0.68), 0.82)
	var taxi := _material(Color(0.96, 0.76, 0.16), 0.72)
	var concrete := _material(Color(0.36, 0.39, 0.42), 0.92)
	_box(self, Vector3(300.0, 0.22, 250.0), Vector3(0.0, -0.2, 0.0), asphalt, false)
	# Площадка самолёта, рулёжная дорожка и дальняя полоса.
	_box(self, Vector3(155.0, 0.08, 95.0), Vector3(0.0, -0.045, 25.0), concrete, false)
	for x in [-58.0, -40.0, -22.0, -4.0, 14.0, 32.0, 50.0]:
		_box(self, Vector3(0.32, 0.025, 2.2), Vector3(x, 0.02, 74.0), paint, false)
	_box(self, Vector3(14.0, 0.08, 180.0), Vector3(-116.0, 0.02, 22.0), asphalt, false)
	_box(self, Vector3(0.7, 0.03, 160.0), Vector3(-116.0, 0.08, 22.0), paint, false)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(0.45, 0.03, 160.0), Vector3(-116.0 + side * 7.0, 0.08, 22.0), paint, false)
	# Ограниченное количество объектов для мобильного рендерера.
	for index in range(7):
		var x := -48.0 + float(index) * 16.0
		_box(self, Vector3(0.6, 0.04, 0.6), Vector3(x, 0.08, 47.0), taxi, false)
		_box(self, Vector3(0.6, 0.04, 0.6), Vector3(x, 0.08, 51.0), taxi, false)

func _build_aircraft() -> void:
	var model_id := str(PLANE_MODELS.get(selected_plane.to_lower(), "A320"))
	var asset_path := "res://assets/planes/%s_nologo.glb" % model_id
	if not ResourceLoader.exists(asset_path):
		asset_path = "res://assets/planes/A320_nologo.glb"
	if not ResourceLoader.exists(asset_path):
		return
	var packed := load(asset_path) as PackedScene
	if packed == null:
		return
	var aircraft := packed.instantiate() as Node3D
	if aircraft == null:
		return
	aircraft.name = "AirportHubAircraft"
	aircraft.scale = Vector3.ONE * 0.78
	aircraft.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	aircraft.position = Vector3(0.0, 0.0, 24.0)
	add_child(aircraft)

func _add_interaction_box(node_name: String, size: Vector3, position_: Vector3, title: String, description: String, action: String) -> void:
	var area := Area3D.new()
	area.name = node_name
	area.position = position_
	area.collision_layer = 1
	area.collision_mask = 0
	area.input_ray_pickable = true
	area.monitoring = false
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	area.add_child(collision)
	area.input_event.connect(_on_interaction_input.bind(title, description, action))
	add_child(area)

func _on_interaction_input(_camera: Node, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int, title: String, description: String, action: String) -> void:
	var pressed := false
	if event is InputEventMouseButton:
		pressed = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		pressed = event.pressed
	if not pressed or _paused:
		return
	if action == "flights":
		flights_requested.emit()
	elif action == "planner":
		_open_planner()
	else:
		_show_interaction(title, description, action)

func _show_interaction(title: String, description: String, action: String) -> void:
	interaction_action = action
	interaction_title.text = title
	interaction_body.text = description
	interaction_action_button.text = "ПОДТВЕРДИТЬ РЕГИСТРАЦИЮ" if action == "checkin" and not checkin_completed else "ПЕРЕЙТИ К РЕЙСАМ"
	interaction_panel.visible = true

func _interaction_action() -> void:
	if interaction_action == "checkin" and not checkin_completed:
		checkin_completed = true
		interaction_title.text = "Регистрация завершена"
		interaction_body.text = "Посадочный этап отмечен. Теперь откройте табло вылетов или нажмите кнопку ниже, чтобы выбрать рейс."
		interaction_action_button.text = "ПЕРЕЙТИ К РЕЙСАМ"
		return
	interaction_panel.visible = false
	flights_requested.emit()

func _build_lights() -> void:
	# Только два прожектора; тени оставлены одному солнечному источнику.
	for side in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.name = "TerminalApronSpot"
		spot.position = Vector3(side * 46.0, 25.0, 9.0)
		spot.rotation_degrees = Vector3(62.0, 0.0, 0.0)
		spot.light_color = Color(1.0, 0.83, 0.61)
		spot.light_energy = 1.35
		spot.spot_range = 88.0
		spot.spot_angle = 68.0
		spot.spot_attenuation = 1.25
		spot.shadow_enabled = false
		spot.distance_fade_enabled = true
		spot.distance_fade_begin = 65.0
		spot.distance_fade_length = 36.0
		add_child(spot)
	var interior := OmniLight3D.new()
	interior.position = Vector3(0.0, 13.0, -18.0)
	interior.light_color = Color(0.72, 0.86, 1.0)
	interior.light_energy = 0.55
	interior.omni_range = 31.0
	interior.shadow_enabled = false
	add_child(interior)

	# Лёгкая геометрическая имитация лучей для Compatibility renderer.
	var beam_material := StandardMaterial3D.new()
	beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_material.albedo_color = Color(1.0, 0.78, 0.55, 0.025)
	beam_material.no_depth_test = false
	for side in [-1.0, 1.0]:
		var beam_mesh := CylinderMesh.new()
		beam_mesh.top_radius = 0.5
		beam_mesh.bottom_radius = 8.5
		beam_mesh.height = 24.0
		beam_mesh.radial_segments = 10
		var beam := MeshInstance3D.new()
		beam.mesh = beam_mesh
		beam.position = Vector3(side * 46.0, 13.0, 9.0)
		beam.material_override = beam_material
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam)

func _panel_style(color: Color, border_color: Color = Color(0.35, 0.55, 0.75, 0.65)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border_color
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style

func _make_button(parent: Control, text: String, callback: Callable, gold: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 58.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 19)
	var normal := _panel_style(Color(0.045, 0.09, 0.16, 0.92), Color(0.30, 0.52, 0.68, 0.72))
	if gold:
		normal.bg_color = Color(0.91, 0.67, 0.22, 0.98)
		normal.border_color = Color(1.0, 0.86, 0.46)
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, normal)
	button.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0) if not gold else Color(0.10, 0.10, 0.12))
	button.add_theme_color_override("font_hover_color", Color.WHITE if not gold else Color(0.10, 0.10, 0.12))
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _build_ui() -> void:
	main_layer = CanvasLayer.new()
	main_layer.layer = 10
	add_child(main_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_layer.add_child(root)

	var header := PanelContainer.new()
	header.position = Vector2(20.0, 18.0)
	header.size = Vector2(480.0, 86.0)
	header.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.055, 0.10, 0.82)))
	root.add_child(header)
	var header_content := VBoxContainer.new()
	header.add_child(header_content)
	var title := Label.new()
	title.text = "PILOT SIMULATOR  ·  " + airport_code
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	header_content.add_child(title)
	var subtitle := Label.new()
	subtitle.text = airport_city + "  ·  ТЕРМИНАЛ ВЫЛЕТА"
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.78, 0.87, 0.96))
	header_content.add_child(subtitle)

	var pause_button := Button.new()
	pause_button.text = "Ⅱ  ПАУЗА"
	pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left = -190.0
	pause_button.offset_top = 18.0
	pause_button.offset_right = -20.0
	pause_button.offset_bottom = 78.0
	pause_button.add_theme_font_size_override("font_size", 19)
	pause_button.add_theme_stylebox_override("normal", _panel_style(Color(0.04, 0.09, 0.16, 0.92)))
	pause_button.add_theme_stylebox_override("hover", _panel_style(Color(0.10, 0.18, 0.28, 0.98)))
	pause_button.pressed.connect(_set_paused.bind(true))
	root.add_child(pause_button)

	var actions := HBoxContainer.new()
	actions.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	actions.offset_left = 20.0
	actions.offset_top = -94.0
	actions.offset_right = -20.0
	actions.offset_bottom = -16.0
	actions.add_theme_constant_override("separation", 12)
	root.add_child(actions)
	_make_button(actions, "✈  ВЫБОР РЕЙСА", func(): flights_requested.emit(), true)
	_make_button(actions, "НАЗЕМНЫЕ СЛУЖБЫ", func(): services_requested.emit())
	_make_button(actions, "АНГАР / САМОЛЁТЫ", func(): hangar_requested.emit())

	var movement := GridContainer.new()
	movement.columns = 3
	movement.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	movement.position = Vector2(24.0, -224.0)
	movement.size = Vector2(198.0, 190.0)
	root.add_child(movement)
	_make_walk_button(movement, "↑", Vector2(0.0, -1.0))
	_make_walk_button(movement, "←", Vector2(-1.0, 0.0))
	_make_walk_button(movement, "↓", Vector2(0.0, 1.0))
	_make_walk_button(movement, "→", Vector2(1.0, 0.0))

	pause_layer = ColorRect.new()
	pause_layer.color = Color(0.008, 0.018, 0.035, 0.76)
	pause_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.visible = false
	root.add_child(pause_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -210.0
	panel.offset_top = -170.0
	panel.offset_right = 210.0
	panel.offset_bottom = 170.0
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.055, 0.10, 0.98), Color(0.75, 0.62, 0.31, 0.9)))
	pause_layer.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var pause_title := Label.new()
	pause_title.text = "ПАУЗА"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.add_theme_font_size_override("font_size", 30)
	pause_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	content.add_child(pause_title)
	_make_button(content, "ПРОДОЛЖИТЬ", func(): _set_paused(false), true)
	_make_button(content, "НАСТРОЙКИ", func(): settings_requested.emit())
	_make_button(content, "ГЛАВНОЕ МЕНЮ", func(): main_menu_requested.emit())

	interaction_panel = PanelContainer.new()
	interaction_panel.set_anchors_preset(Control.PRESET_CENTER)
	interaction_panel.offset_left = -250.0
	interaction_panel.offset_top = -135.0
	interaction_panel.offset_right = 250.0
	interaction_panel.offset_bottom = 135.0
	interaction_panel.visible = false
	interaction_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.055, 0.10, 0.98), Color(0.95, 0.74, 0.30, 0.95)))
	root.add_child(interaction_panel)
	var interaction_content := VBoxContainer.new()
	interaction_content.add_theme_constant_override("separation", 12)
	interaction_panel.add_child(interaction_content)
	interaction_title = Label.new()
	interaction_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interaction_title.add_theme_font_size_override("font_size", 25)
	interaction_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	interaction_content.add_child(interaction_title)
	interaction_body = Label.new()
	interaction_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	interaction_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interaction_body.add_theme_font_size_override("font_size", 18)
	interaction_body.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
	interaction_content.add_child(interaction_body)
	interaction_action_button = _make_button(interaction_content, "ПЕРЕЙТИ К РЕЙСАМ", _interaction_action, true)
	_make_button(interaction_content, "ЗАКРЫТЬ", func(): interaction_panel.visible = false)

func _set_paused(value: bool) -> void:
	_paused = value
	pause_layer.visible = value
	if value and interaction_panel != null:
		interaction_panel.visible = false

func is_paused() -> bool:
	return _paused

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_set_paused(not _paused)
func _build_planning_office() -> void:
	var wall := _material(Color(0.20, 0.27, 0.34), 0.88)
	var desk := _material(Color(0.12, 0.16, 0.20), 0.42, 0.18)
	var display := _material(Color(0.02, 0.22, 0.27), 0.28, 0.12)
	display.emission_enabled = true
	display.emission = Color(0.02, 0.35, 0.42)
	display.emission_energy_multiplier = 1.1
	_box(self, Vector3(24.0, 10.0, 18.0), Vector3(48.0, 5.0, -42.0), wall)
	_box(self, Vector3(24.5, 0.45, 18.5), Vector3(48.0, 10.2, -42.0), desk)
	_box(self, Vector3(8.0, 0.25, 4.0), Vector3(48.0, 1.0, -37.0), desk)
	_box(self, Vector3(3.8, 2.5, 0.18), Vector3(48.0, 3.0, -39.0), display, false)
	var pc_label := Label3D.new()
	pc_label.text = "FLIGHT OPERATIONS\nПЛАНИРОВАНИЕ РЕЙСА"
	pc_label.font_size = 34
	pc_label.pixel_size = 0.026
	pc_label.modulate = Color(0.46, 0.96, 0.91)
	pc_label.position = Vector3(41.0, 5.2, -39.0)
	add_child(pc_label)
	_add_interaction_box("FlightPlanningComputer", Vector3(8.0, 5.0, 5.0), Vector3(48.0, 3.0, -38.0), "Компьютер планирования рейса", "Здесь можно задать маршрут, дату, время вылета и дополнительные пожелания.", "planner")
	var sign := Label3D.new()
	sign.text = "FLIGHT OPS  →"
	sign.font_size = 42
	sign.pixel_size = 0.035
	sign.modulate = Color(1.0, 0.78, 0.32)
	sign.position = Vector3(34.0, 8.0, -32.0)
	add_child(sign)

func _open_planner() -> void:
	if planner_panel != null:
		planner_panel.visible = true
		return
	planner_panel = PanelContainer.new()
	planner_panel.set_anchors_preset(Control.PRESET_CENTER)
	planner_panel.offset_left = -300.0
	planner_panel.offset_top = -245.0
	planner_panel.offset_right = 300.0
	planner_panel.offset_bottom = 245.0
	planner_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.055, 0.10, 0.99), Color(0.95, 0.74, 0.30, 0.95)))
	main_layer.add_child(planner_panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 9)
	planner_panel.add_child(layout)
	var heading := Label.new()
	heading.text = "FLIGHT OPERATIONS · ПЛАН РЕЙСА"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 23)
	heading.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	layout.add_child(heading)
	planner_destination = LineEdit.new()
	planner_destination.placeholder_text = "Пункт назначения / ICAO"
	layout.add_child(planner_destination)
	planner_date = LineEdit.new()
	planner_date.placeholder_text = "Дата вылета (ГГГГ-ММ-ДД)"
	planner_date.text = Time.get_date_string_from_system()
	layout.add_child(planner_date)
	planner_time = LineEdit.new()
	planner_time.placeholder_text = "Время вылета (ЧЧ:ММ)"
	planner_time.text = "12:00"
	layout.add_child(planner_time)
	planner_notes = LineEdit.new()
	planner_notes.placeholder_text = "Погода, тип рейса и другие пожелания"
	layout.add_child(planner_notes)
	_make_button(layout, "СОХРАНИТЬ ПЛАН И ОТКРЫТЬ ВЫБОР РЕЙСА", _save_flight_plan, true)
	_make_button(layout, "ЗАКРЫТЬ КАБИНЕТ", func(): planner_panel.visible = false)

func _save_flight_plan() -> void:
	var destination := planner_destination.text.strip_edges()
	if destination == "":
		planner_destination.placeholder_text = "Сначала укажите пункт назначения"
		return
	var plan := {"origin": airport_code, "destination": destination, "date": planner_date.text.strip_edges(), "time": planner_time.text.strip_edges(), "notes": planner_notes.text.strip_edges()}
	var config := ConfigFile.new()
	config.set_value("flight_plan", "current", plan)
	if config.save("user://airport_flight_plan.cfg") != OK:
		planner_destination.placeholder_text = "Не удалось сохранить план — попробуйте ещё раз"
		return
	planner_panel.visible = false
	flights_requested.emit()

func _process(delta: float) -> void:
	if _paused or (planner_panel != null and planner_panel.visible) or hub_camera == null:
		return
	var axis := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): axis.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): axis.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): axis.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): axis.x += 1.0
	axis += walk_axis
	if axis.length() > 1.0: axis = axis.normalized()
	var forward := -hub_camera.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := hub_camera.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	hub_camera.position += (right * axis.x + forward * -axis.y) * 15.0 * delta
	hub_camera.position.x = clampf(hub_camera.position.x, -68.0, 68.0)
	hub_camera.position.z = clampf(hub_camera.position.z, -55.0, 100.0)
	hub_camera.position.y = 15.5

func _make_walk_button(parent: GridContainer, caption: String, axis: Vector2) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(58.0, 58.0)
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_stylebox_override("normal", _panel_style(Color(0.025, 0.055, 0.10, 0.82)))
	button.button_down.connect(func(): walk_axis = axis)
	button.button_up.connect(func(): walk_axis = Vector2.ZERO)
	parent.add_child(button)
