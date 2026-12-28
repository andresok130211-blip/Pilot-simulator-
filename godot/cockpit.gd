extends Node
const Batch = preload("res://batch.gd")
# Объёмная кабина (по фото 737): левое место капитана и правое — второго пилота, у каждого свои PFD/ND,
# по центру двигатели и системы, над головой потолочная панель, MCP на козырьке, пьедестал с CDU.
# Рисуется отдельным прозрачным SubViewport поверх мира; камера мира повторяет поворот головы.

class WindshieldWeatherOverlay:
	extends Control
	var rain_level := 0.0
	var airspeed := 0.0
	var elapsed := 0.0
	var seeds: Array[Vector4] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for i in range(38):
			seeds.append(Vector4(randf(), randf(), randf_range(0.45, 1.0), randf_range(-1.0, 1.0)))

	func feed(rain: float, speed: float, dt: float, forward_view: float) -> void:
		rain_level = clampf(rain, 0.0, 1.0) * clampf(forward_view, 0.0, 1.0)
		airspeed = clampf(speed, 0.0, 320.0)
		if rain_level > 0.025: elapsed += dt
		visible = rain_level > 0.025
		if visible: queue_redraw()

	func _draw() -> void:
		if rain_level <= 0.025: return
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 1.0: return
		var airflow := clampf(airspeed / 240.0, 0.0, 1.0)
		for i in range(seeds.size()):
			var seed := seeds[i]
			var x := fposmod(seed.x * w + seed.w * elapsed * (8.0 + airflow * 32.0), w)
			var y := fposmod(seed.y * h - elapsed * (5.0 + airflow * 16.0) * seed.z, h)
			var length := (3.0 + seed.z * 10.0) * (0.55 + airflow * 0.9)
			var slant := 1.5 + airflow * 12.0 + seed.w * 2.0
			var alpha := rain_level * (0.10 + seed.z * 0.20)
			var tint := Color(0.76, 0.88, 1.0, alpha)
			draw_line(Vector2(x, y), Vector2(x - slant, y + length), tint, 1.0 + seed.z * 0.8, true)
			if i % 3 == 0:
				draw_circle(Vector2(x, y), 0.7 + seed.z * 1.15, Color(0.84, 0.94, 1.0, alpha * 0.72))

var SEAT_X := 0.52
var glb := false
var gscale := 7.5
var geye := Vector3(1.05, 0.115, -0.075)   # глаза капитана в координатах модели
var is787 := false
var is_a320neo := false
var dome := false
var chrono_running := false
var chrono_elapsed := 0.0
var thr787: Array = []
var a320_throttles: Array = []
var a320_sidesticks: Array = []
var cockpit_lamps: Array = []
# Each aircraft family gets its own cockpit finish even when it shares the imported B787 cockpit mesh.
const BOEING_COCKPIT_PALETTES := {
	"b789": {"interior": Color(0.72, 0.77, 0.81), "panel": Color(0.20, 0.28, 0.37), "pedestal": Color(0.34, 0.43, 0.51), "overhead": Color(0.09, 0.14, 0.20), "trim": Color(0.55, 0.66, 0.73), "bezel": Color(0.035, 0.055, 0.075), "pedestal_dark": Color(0.16, 0.22, 0.29), "dark": Color(0.075, 0.10, 0.14), "stick": Color(0.045, 0.06, 0.08), "accent": Color(0.12, 0.49, 0.66), "seat": Color(0.30, 0.39, 0.48), "surface_tint": Color(0.93, 0.98, 1.04)},
	"b738": {"interior": Color(0.73, 0.75, 0.72), "panel": Color(0.29, 0.34, 0.38), "pedestal": Color(0.42, 0.47, 0.49), "overhead": Color(0.16, 0.20, 0.23), "trim": Color(0.61, 0.66, 0.65), "bezel": Color(0.055, 0.065, 0.07), "pedestal_dark": Color(0.23, 0.28, 0.31), "dark": Color(0.12, 0.15, 0.17), "stick": Color(0.06, 0.075, 0.08), "accent": Color(0.67, 0.47, 0.20), "seat": Color(0.43, 0.42, 0.34), "surface_tint": Color(1.02, 1.00, 0.94)},
	"b763": {"interior": Color(0.76, 0.70, 0.62), "panel": Color(0.36, 0.31, 0.28), "pedestal": Color(0.48, 0.40, 0.35), "overhead": Color(0.20, 0.17, 0.15), "trim": Color(0.66, 0.57, 0.47), "bezel": Color(0.065, 0.055, 0.05), "pedestal_dark": Color(0.27, 0.23, 0.20), "dark": Color(0.14, 0.12, 0.11), "stick": Color(0.07, 0.06, 0.055), "accent": Color(0.68, 0.39, 0.20), "seat": Color(0.48, 0.34, 0.25), "surface_tint": Color(1.04, 0.97, 0.88)},
	"b77w": {"interior": Color(0.68, 0.74, 0.79), "panel": Color(0.17, 0.24, 0.32), "pedestal": Color(0.30, 0.38, 0.46), "overhead": Color(0.085, 0.13, 0.19), "trim": Color(0.49, 0.62, 0.70), "bezel": Color(0.03, 0.05, 0.07), "pedestal_dark": Color(0.13, 0.19, 0.27), "dark": Color(0.055, 0.085, 0.12), "stick": Color(0.04, 0.055, 0.07), "accent": Color(0.16, 0.58, 0.63), "seat": Color(0.27, 0.37, 0.44), "surface_tint": Color(0.90, 0.98, 1.06)},
	"b748": {"interior": Color(0.75, 0.76, 0.72), "panel": Color(0.25, 0.31, 0.36), "pedestal": Color(0.39, 0.46, 0.49), "overhead": Color(0.12, 0.17, 0.21), "trim": Color(0.69, 0.67, 0.58), "bezel": Color(0.045, 0.06, 0.07), "pedestal_dark": Color(0.20, 0.25, 0.29), "dark": Color(0.09, 0.12, 0.14), "stick": Color(0.05, 0.065, 0.07), "accent": Color(0.63, 0.48, 0.24), "seat": Color(0.43, 0.40, 0.31), "surface_tint": Color(1.02, 1.01, 0.94)},
	"crj2": {"interior": Color(0.78, 0.81, 0.82), "panel": Color(0.26, 0.34, 0.43), "pedestal": Color(0.40, 0.49, 0.57), "overhead": Color(0.13, 0.19, 0.26), "trim": Color(0.63, 0.72, 0.77), "bezel": Color(0.045, 0.06, 0.085), "pedestal_dark": Color(0.20, 0.27, 0.34), "dark": Color(0.10, 0.14, 0.19), "stick": Color(0.05, 0.075, 0.10), "accent": Color(0.24, 0.55, 0.75), "seat": Color(0.34, 0.42, 0.50), "surface_tint": Color(0.94, 1.00, 1.05)},
	"e190": {"interior": Color(0.76, 0.80, 0.81), "panel": Color(0.24, 0.32, 0.39), "pedestal": Color(0.38, 0.47, 0.53), "overhead": Color(0.12, 0.19, 0.24), "trim": Color(0.59, 0.70, 0.73), "bezel": Color(0.04, 0.06, 0.075), "pedestal_dark": Color(0.19, 0.26, 0.31), "dark": Color(0.09, 0.13, 0.16), "stick": Color(0.045, 0.065, 0.08), "accent": Color(0.20, 0.58, 0.61), "seat": Color(0.35, 0.45, 0.47), "surface_tint": Color(0.92, 1.02, 1.02)},
	"e175": {"interior": Color(0.79, 0.81, 0.78), "panel": Color(0.31, 0.36, 0.36), "pedestal": Color(0.45, 0.51, 0.49), "overhead": Color(0.16, 0.21, 0.20), "trim": Color(0.68, 0.73, 0.68), "bezel": Color(0.055, 0.07, 0.065), "pedestal_dark": Color(0.23, 0.29, 0.27), "dark": Color(0.11, 0.15, 0.14), "stick": Color(0.055, 0.075, 0.07), "accent": Color(0.35, 0.60, 0.48), "seat": Color(0.42, 0.47, 0.38), "surface_tint": Color(1.02, 1.02, 0.93)},
	"ssj": {"interior": Color(0.77, 0.76, 0.72), "panel": Color(0.27, 0.32, 0.39), "pedestal": Color(0.41, 0.46, 0.51), "overhead": Color(0.13, 0.17, 0.23), "trim": Color(0.66, 0.65, 0.58), "bezel": Color(0.05, 0.06, 0.075), "pedestal_dark": Color(0.20, 0.24, 0.29), "dark": Color(0.095, 0.12, 0.16), "stick": Color(0.05, 0.06, 0.08), "accent": Color(0.23, 0.48, 0.59), "seat": Color(0.46, 0.40, 0.30), "surface_tint": Color(1.02, 0.99, 0.91)},
	"t204": {"interior": Color(0.75, 0.73, 0.66), "panel": Color(0.31, 0.34, 0.27), "pedestal": Color(0.45, 0.47, 0.38), "overhead": Color(0.16, 0.18, 0.14), "trim": Color(0.66, 0.63, 0.52), "bezel": Color(0.05, 0.06, 0.045), "pedestal_dark": Color(0.23, 0.25, 0.18), "dark": Color(0.11, 0.12, 0.085), "stick": Color(0.055, 0.06, 0.04), "accent": Color(0.55, 0.55, 0.28), "seat": Color(0.45, 0.39, 0.27), "surface_tint": Color(1.04, 1.00, 0.88)}
}
const AIRBUS_COCKPIT_PALETTES := {
	"mc21": {"interior": Color(0.73, 0.78, 0.75), "panel": Color(0.18, 0.29, 0.29), "pedestal": Color(0.31, 0.43, 0.41), "trim": Color(0.59, 0.70, 0.64), "controls": Color(0.16, 0.39, 0.35), "seat": Color(0.34, 0.42, 0.34), "surface_tint": Color(0.94, 1.02, 0.95)},
	"a320": {"interior": Color(0.76, 0.79, 0.82), "panel": Color(0.24, 0.30, 0.38), "pedestal": Color(0.37, 0.45, 0.54), "trim": Color(0.61, 0.70, 0.76), "controls": Color(0.16, 0.38, 0.55), "seat": Color(0.35, 0.43, 0.51), "surface_tint": Color(0.95, 1.00, 1.05)},
	"a321": {"interior": Color(0.73, 0.77, 0.80), "panel": Color(0.19, 0.26, 0.34), "pedestal": Color(0.33, 0.41, 0.49), "trim": Color(0.56, 0.66, 0.73), "controls": Color(0.12, 0.44, 0.58), "seat": Color(0.31, 0.40, 0.49), "surface_tint": Color(0.91, 0.98, 1.06)},
	"a223": {"interior": Color(0.74, 0.80, 0.79), "panel": Color(0.17, 0.30, 0.32), "pedestal": Color(0.30, 0.44, 0.45), "trim": Color(0.55, 0.71, 0.70), "controls": Color(0.12, 0.49, 0.54), "seat": Color(0.29, 0.43, 0.42), "surface_tint": Color(0.90, 1.04, 1.02)},
	"a333": {"interior": Color(0.79, 0.75, 0.68), "panel": Color(0.32, 0.29, 0.25), "pedestal": Color(0.45, 0.39, 0.33), "trim": Color(0.72, 0.62, 0.49), "controls": Color(0.55, 0.35, 0.19), "seat": Color(0.48, 0.39, 0.28), "surface_tint": Color(1.04, 0.97, 0.88)},
	"a359": {"interior": Color(0.70, 0.76, 0.82), "panel": Color(0.15, 0.23, 0.34), "pedestal": Color(0.27, 0.37, 0.49), "trim": Color(0.52, 0.66, 0.79), "controls": Color(0.10, 0.40, 0.67), "seat": Color(0.25, 0.36, 0.51), "surface_tint": Color(0.88, 0.97, 1.08)},
	"a388": {"interior": Color(0.78, 0.81, 0.81), "panel": Color(0.23, 0.31, 0.38), "pedestal": Color(0.36, 0.46, 0.54), "trim": Color(0.67, 0.76, 0.79), "controls": Color(0.20, 0.48, 0.58), "seat": Color(0.41, 0.50, 0.54), "surface_tint": Color(0.98, 1.02, 1.03)},
	"a3st": {"interior": Color(0.76, 0.78, 0.70), "panel": Color(0.28, 0.32, 0.24), "pedestal": Color(0.40, 0.45, 0.34), "trim": Color(0.66, 0.69, 0.53), "controls": Color(0.42, 0.49, 0.19), "seat": Color(0.43, 0.43, 0.31), "surface_tint": Color(1.02, 1.01, 0.88)}
}
# В модели B787 большинство поверхностей продублировано: два материала лежат в одном месте.
# Без явного порядка видимый цвет зависит от очерёдности отрисовки (и меняется при объединении деталей).
# Чем больше число, тем позже рисуется и тем «главнее» цвет; у остальных материалов 0.
const PRIO787 := {"Console_Glay": -4, "material_0": -3, "material": -2, "pedestal_lightglay": -1, "Stick_Black": 1, "Pedestal_Black": 1, "Pedestal_Red": 1}
var EYE_Y := 0.05    # базовая высота глаз; для общей кабины A320 опускается отдельно
const ORIGIN := Vector3(0.0, 1.35, -14.0)   # мировая камера опущена вместе с обзором из кабины
var world: Node3D
var vp: SubViewport
var cam: Camera3D
var root: Node3D
var layer: CanvasLayer
var rect: TextureRect
var weather_overlay: Control
var yaw := 0.0
var def_pitch := -0.24
var look_set := false
var pitch := -0.24
var tyaw := 0.0
var tpitch := -0.24
var seat := 0          # 0 — левое (капитан), 1 — правое
var zoom := false
var fov_now := 70.0
var pinch := 1.0
var view_offset := Vector3.ZERO
const VIEW_OFFSET_LIMIT := 0.45
var active := false
var items: Array = []
var radio_channel := 0
const RADIO_CHANNELS := ["118.100", "121.500", "123.450", "121.700", "122.800", "121.900", "113.000", "110.500"]
var _st := {}
var _mats := {}
var scr := {}
var display_brightness := {"pfd": 1.0, "nd": 1.0, "eng": 1.0, "ecam": 1.0, "sys": 1.0, "stby": 1.0, "mcdu": 1.0}
var ecam_page := "STS"
var mcdu_page := "F-PLN"
const MCDU_PAGES := ["F-PLN", "PROG", "PERF", "FUEL", "DATA"]
var nd_filter_state := {"cstr": true, "wpt": true, "ils": false, "vor": false}
# Поверхности экранов исходной GLB-кабины: не используем один и тот же полигон повторно.
var thr_lev: Array = []
var yokes: Array = []
var gear_lever: Node3D
var flap_lever: Node3D
var park_lever: Node3D
var spd_lever: Node3D
var mcp := {}
var pilots: Array = []
var light: DirectionalLight3D
var env: Environment
var amb_lamps: Array = []
var snd: Node
var hud: Node
var _lbl_cache := {}
var style := ""
var cur_pid := ""
var tint := Color(1, 1, 1)
var adash := Color(0.13, 0.19, 0.31)
const TINT := {"b738": Color(1.0, 0.92, 0.80), "b763": Color(0.88, 0.92, 0.76), "b77w": Color(1.25, 1.05, 0.78), "crj2": Color(0.95, 1.02, 1.18), "e190": Color(0.84, 0.92, 1.08), "e175": Color(0.8, 0.9, 1.1), "t204": Color(1.0, 0.78, 0.58), "ssj": Color(0.84, 0.93, 1.1)}
const ADASH := {"a223": Color(0.1, 0.25, 0.23), "a333": Color(0.22, 0.15, 0.1), "a359": Color(0.08, 0.1, 0.2), "ssj": Color(0.12, 0.15, 0.2), "mc21": Color(0.14, 0.24, 0.14)}
const SMALL_NAME := {"crj2": "CRJ-200", "e190": "E190", "e175": "E175", "ssj": "SSJ 100"}
const AIRBUS := ["mc21", "a320", "a321", "a223", "a333", "a359", "a388", "a3st"]
# Единственная кабина для обеих коротко-/среднемагистральных версий Airbus.
# У A321 остаётся только внешняя модель; отдельная кабина A321 в игре не используется.
const A320_SHARED_COCKPIT_IDS := ["a320", "a321", "a223", "a333", "a359", "a388", "a3st"]
const A320_SHARED_COCKPIT_SCENE := "res://assets/planes/A320neo_cockpit.glb"
# Камера капитана из исходной сцены A320 FlightGear (координаты GLB, метры).
# Прежняя точка (0.45, 0.95, 0.50) была на 33 см выше эталонной.
const A320NEO_EYE_ANCHOR := Vector3(0.24, 0.62, 0.52)

func setup(w: Node3D, h: Node, sn: Node) -> void:
	world = w; hud = h; snd = sn
	layer = CanvasLayer.new(); layer.layer = 0; layer.visible = false; add_child(layer)
	vp = SubViewport.new(); vp.own_world_3d = true; vp.transparent_bg = true; vp.size = Vector2i(1600, 800)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	rect = TextureRect.new(); rect.texture = vp.get_texture(); rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; rect.stretch_mode = TextureRect.STRETCH_SCALE; rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	weather_overlay = WindshieldWeatherOverlay.new()
	weather_overlay.name = "WindshieldWeather"
	layer.add_child(weather_overlay)
	root = Node3D.new(); vp.add_child(root)
	cam = Camera3D.new(); cam.near = 0.03; cam.far = 12.0; cam.fov = 70.0; cam.current = true; vp.add_child(cam)
	var we := WorldEnvironment.new(); env = Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.54, 0.59, 0.69)
	env.ambient_light_energy = 0.96
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.015
	env.adjustment_contrast = 1.055
	env.adjustment_saturation = 1.035
	we.environment = env; vp.add_child(we)
	light = DirectionalLight3D.new(); light.rotation_degrees = Vector3(-55, 25, 0)
	light.light_color = Color(1.0, 0.95, 0.88); light.light_energy = 0.78; vp.add_child(light)
	# Build the startup fallback cockpit; the selected aircraft reconfigures it when a flight begins.
	configure("b738")

# Перестраивает кабину под выбранный самолёт; A320neo заменяет только прежнюю кабину A321.
func configure(pid: String) -> void:
	var st := "airbus" if pid in AIRBUS else "boeing"
	if st == style and pid == cur_pid: return
	cur_pid = pid
	_load_view_offset(pid)
	tint = TINT.get(pid, Color(1, 1, 1)); adash = ADASH.get(pid, Color(0.13, 0.19, 0.31))
	style = st
	glb = true
	thr787.clear(); a320_throttles.clear(); a320_sidesticks.clear(); cockpit_lamps.clear(); mcpd.clear()
	# После смены самолёта старые процедурные рычаги уже не принадлежат новой кабине.
	# Сбрасываем ссылки, чтобы _sync не обращался к узлам предыдущей модели.
	gear_lever = null
	flap_lever = null
	park_lever = null
	spd_lever = null
	is787 = st != "airbus"
	is_a320neo = pid in A320_SHARED_COCKPIT_IDS
	EYE_Y = -0.10 if is_a320neo else 0.05
	SEAT_X = 0.55 if is787 or is_a320neo else 0.5625
	def_pitch = -0.4 if is787 else -0.42
	gscale = 1.0 if is787 or is_a320neo else 7.5
	geye = Vector3(-0.55, 1.18, -1.05) if is787 else (A320NEO_EYE_ANCHOR if is_a320neo else Vector3(1.05, 0.115, -0.075))
	if not look_set: tpitch = def_pitch; pitch = def_pitch
	for c in root.get_children(): c.queue_free()
	# Подсветка живёт в вьюпорте, а не в root: без этого каждая смена самолёта добавляла ещё три лампы.
	for o in amb_lamps: (o as Node).queue_free()
	amb_lamps.clear()
	items.clear(); thr_lev.clear(); yokes.clear(); mcp.clear(); pilots.clear(); _st.clear(); fcu_lbl.clear()
	_build(); _flush()
	var t0 := Time.get_ticks_msec()
	var merged: Vector2i = Batch.merge([root], [self])
	print("Кабина: объединено деталей %d в %d, %d мс" % [merged.x, merged.y, Time.get_ticks_msec() - t0])


# ---------- потолочная панель и боковые щитки: плотные ряды кнопок, тумблеров и ламп ----------
var _lamp_m := {}
func _lamp(c: Color, e: float) -> StandardMaterial3D:
	var k := c.to_html() + str(e)
	if not _lamp_m.has(k):
		var m := StandardMaterial3D.new(); m.albedo_color = c * 0.5; m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = e; m.roughness = 0.5
		_lamp_m[k] = m
	return _lamp_m[k]

func _deco_field(c: Vector3, nrm: Vector3, up: Vector3, size: Vector2, base: Color, cols: int, rows: int, seed_: int, airbus: bool) -> void:
	var n := _panel(c, nrm, up, size, base)
	var rng := RandomNumberGenerator.new(); rng.seed = seed_
	var px := size.x / float(cols); var py := size.y / float(rows)
	var pal := [Color(0.95, 0.62, 0.12), Color(0.3, 0.95, 0.45), Color(0.9, 0.95, 1.0), Color(0.35, 0.65, 1.0), Color(0.95, 0.25, 0.2)]
	for r in range(rows):
		for q in range(cols):
			var x := (float(q) + 0.5) * px - size.x * 0.5; var y := (float(r) + 0.5) * py - size.y * 0.5
			var t := rng.randf()
			var p3 := Vector3(x, y, 0.0)
			if t < 0.34:   # кнопка с лампой
				var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(px * 0.62, py * 0.52, 0.009); mi.mesh = bm
				var col: Color = pal[rng.randi() % pal.size()]
				mi.material_override = _lamp(col, 1.4 if rng.randf() < 0.55 else 0.35)
				mi.position = p3 + Vector3(0, 0, 0.004); n.add_child(mi)
			elif t < 0.58:   # тумблер
				_sc(n.transform * _xf(p3 + Vector3(0, 0, 0.003), Vector3(90, 0, 0)), 0.0065, 0.006, Color(0.03, 0.03, 0.035))
				_sb(n.transform * _xf(p3 + Vector3(0, 0.004, 0.011)), Vector3(0.006, 0.018, 0.006), Color(0.82, 0.84, 0.88))
			elif t < 0.72:   # ручка
				_sc(n.transform * _xf(p3 + Vector3(0, 0, 0.007), Vector3(90, 0, 0)), minf(px, py) * 0.3, 0.014, Color(0.1, 0.1, 0.12))
				_sb(n.transform * _xf(p3 + Vector3(0, minf(px, py) * 0.17, 0.0145)), Vector3(0.003, minf(px, py) * 0.3, 0.002), Color(0.95, 0.95, 0.95))
			elif t < 0.82:   # окошко-индикатор
				_sb(n.transform * _xf(p3 + Vector3(0, 0, 0.003)), Vector3(px * 0.7, py * 0.4, 0.004), Color(0.04, 0.12, 0.2) if airbus else Color(0.2, 0.17, 0.12))
			# остальное — пустое поле панели
	# Белые линии-разметки между функциональными блоками.
	for r in range(1, rows):
		_sb(n.transform * _xf(Vector3(0, float(r) * py - size.y * 0.5, 0.0015)), Vector3(size.x * 0.96, 0.0012, 0.002), Color(0.6, 0.62, 0.66))
	# Тонкая металлическая окантовка панели и крепёжные винты по углам.
	var edge := Color(0.38, 0.41, 0.46)
	var zf := 0.004
	_sb(n.transform * _xf(Vector3(0, size.y * 0.5, zf)), Vector3(size.x, 0.003, 0.003), edge)
	_sb(n.transform * _xf(Vector3(0, -size.y * 0.5, zf)), Vector3(size.x, 0.003, 0.003), edge)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := Vector3(sx * (size.x * 0.5 - 0.009), sy * (size.y * 0.5 - 0.009), zf + 0.002)
			_sc(n.transform * _xf(p, Vector3(90, 0, 0)), 0.0032, 0.0018, Color(0.68, 0.7, 0.74))
			_sb(n.transform * _xf(p + Vector3(0, 0, 0.0012)), Vector3(0.0038, 0.0008, 0.0008), Color(0.16, 0.17, 0.19))

func _overhead_deco() -> void:
	var ab := not is787
	var base := Color(0.1, 0.13, 0.2) if ab else Color(0.2, 0.2, 0.22)
	var nrm := Vector3(0, -0.5, 0.86).normalized(); var up := Vector3(0, 0.86, 0.5).normalized()
	_deco_field(Vector3(0.0, EYE_Y + 0.60, -0.62), nrm, up, Vector2(0.78, 0.40), base, 24, 9, 11, ab)
	_deco_field(Vector3(0.0, EYE_Y + 0.66, -0.34), nrm, up, Vector2(0.62, 0.12), base.darkened(0.2), 20, 3, 5, ab)
	_flush()

# ---------- материалы и статика ----------
func _mat(c: Color) -> StandardMaterial3D:
	var k := c.to_html()
	if not _mats.has(k):
		var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = 0.85; m.metallic_specular = 0.2
		_mats[k] = m
	return _mats[k]

func _sb(xf: Transform3D, size: Vector3, col: Color) -> void:
	var k := col.to_html()
	if not _st.has(k):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); _st[k] = st
	var bm := BoxMesh.new(); bm.size = size
	(_st[k] as SurfaceTool).append_from(bm, 0, xf)

func _sc(xf: Transform3D, r: float, h: float, col: Color) -> void:
	var k := col.to_html()
	if not _st.has(k):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); _st[k] = st
	var cm := CylinderMesh.new(); cm.top_radius = r; cm.bottom_radius = r; cm.height = h; cm.radial_segments = 10; cm.rings = 1
	(_st[k] as SurfaceTool).append_from(cm, 0, xf)

func _flush() -> void:
	for k in _st:
		var st: SurfaceTool = _st[k]
		var mesh := st.commit()
		var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = _mat(Color.html(str(k))); root.add_child(mi)
	_st.clear()

func _xf(p: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot * (PI / 180.0)), p)

# панель: плоская плита с локальными осями (x вправо, y вверх, z — наружу к пилоту)
func _panel(c: Vector3, nrm: Vector3, up: Vector3, size: Vector2, col: Color) -> Node3D:
	var n := Node3D.new(); root.add_child(n)
	var z := nrm.normalized(); var x := up.cross(z).normalized(); var y := z.cross(x).normalized()
	n.transform = Transform3D(Basis(x, y, z), c)
	_sb(n.transform * _xf(Vector3(0, 0, -0.006)), Vector3(size.x, size.y, 0.012), col)
	return n

func _lab(par: Node3D, txt: String, p: Vector3, h := 0.008, col := Color(0.88, 0.9, 0.92)) -> Label3D:
	var l := Label3D.new(); l.text = txt; l.font_size = 40; l.pixel_size = h / 30.0; l.modulate = col; l.position = p + Vector3(0, 0, 0.0008)
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD; l.shaded = false; l.double_sided = false; l.outline_size = 0; l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	par.add_child(l); return l

func _item(n: Node3D, kind: String, act: String, hit: Vector3, off: Vector3, mat: StandardMaterial3D = null, col := Color.BLACK) -> Dictionary:
	var it := {"n": n, "kind": kind, "act": act, "on": false, "mat": mat, "lcol": col, "hit": hit, "off": off, "t": 0.0, "rest": n.position, "ang": 0.0, "step": 0}
	items.append(it); return it

# кнопка с подсветкой
func _push(par: Node3D, p: Vector3, sz: Vector2, col: Color, act: String, label := "", lcol := Color(0.25, 1.0, 0.4), lit := false) -> Dictionary:
	var bm := BoxMesh.new(); bm.size = Vector3(sz.x, sz.y, 0.012)
	var mi := MeshInstance3D.new(); mi.mesh = bm; mi.position = p + Vector3(0, 0, 0.004)
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 0.6; mi.material_override = m; par.add_child(mi)
	_sb(par.transform * _xf(p + Vector3(0, 0, -0.001)), Vector3(sz.x + 0.006, sz.y + 0.006, 0.004), Color(0.02, 0.02, 0.025))
	var it := _item(mi, "push", act, Vector3(maxf(sz.x, 0.026) * 0.5, maxf(sz.y, 0.026) * 0.5, 0.012), Vector3.ZERO, m, lcol)
	it["col"] = col; it["on"] = lit; it["kk"] = "push"
	if label != "" and act != "":
		if _lab_on:
			var tl := _lab(par, label, p + Vector3(0, 0, 0.0115), minf(0.011, sz.x * 1.5 / maxf(float(label.length()), 4.0)), Color(1, 1, 1))
			tl.outline_size = 6; tl.outline_modulate = Color(0, 0, 0, 0.9)
		else: _lab(par, label, p + Vector3(0, -(sz.y * 0.5 + 0.0075), 0), 0.0058)
	return it

# тумблер
func _tog(par: Node3D, p: Vector3, label: String, act := "", on := false, col := Color(0.82, 0.83, 0.86), lab_up := false) -> Dictionary:
	_sc(par.transform * _xf(p + Vector3(0, 0, 0.002), Vector3(90, 0, 0)), 0.0075, 0.006, Color(0.03, 0.03, 0.035))
	var pv := Node3D.new(); pv.position = p + Vector3(0, 0, 0.004); par.add_child(pv)
	var cm := CapsuleMesh.new(); cm.radius = 0.0034; cm.height = 0.026; cm.radial_segments = 6; cm.rings = 2
	var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = _mat(col); mi.position = Vector3(0, 0, 0.011); mi.rotation_degrees = Vector3(90, 0, 0); pv.add_child(mi)
	var it := _item(pv, "tog", act, Vector3(0.0135, 0.0135, 0.02), Vector3(0, 0, 0.01)); it["on"] = on; it["ang"] = 0.5 if on else -0.5; pv.rotation.x = it["ang"]; it["kk"] = "tog"
	var lm := StandardMaterial3D.new(); lm.albedo_color = Color(0.05, 0.2, 0.08); lm.emission = Color(0.2, 1.0, 0.4); lm.emission_energy_multiplier = 1.8; lm.emission_enabled = on
	var lp := MeshInstance3D.new(); var lb := BoxMesh.new(); lb.size = Vector3(0.007, 0.004, 0.003); lp.mesh = lb; lp.material_override = lm; lp.position = p + Vector3(0.0, 0.0125, 0.002); par.add_child(lp)
	it["lamp"] = lm
	if label != "" and act != "": _lab(par, label, p + Vector3(0, (0.019 if lab_up else -0.019), 0), 0.0056)
	return it

# поворотная ручка
func _knob(par: Node3D, p: Vector3, label: String, steps := 3, act := "", r := 0.012, start := 0) -> Dictionary:
	var pv := Node3D.new(); pv.position = p + Vector3(0, 0, 0.004); par.add_child(pv)
	var cm := CylinderMesh.new(); cm.top_radius = r * 0.85; cm.bottom_radius = r; cm.height = 0.016; cm.radial_segments = 12; cm.rings = 1
	var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = _mat(Color(0.05, 0.05, 0.06)); mi.rotation_degrees = Vector3(90, 0, 0); mi.position = Vector3(0, 0, 0.008); pv.add_child(mi)
	var mk := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.003, r * 0.8, 0.002); mk.mesh = bm; mk.material_override = _mat(Color(0.95, 0.95, 0.95)); mk.position = Vector3(0, r * 0.45, 0.0165); pv.add_child(mk)
	var it := _item(pv, "knob", act, Vector3(maxf(r, 0.014), maxf(r, 0.014), 0.012), Vector3(0, 0, 0.008)); it["steps"] = steps; it["step"] = start; it["kk"] = "knob"
	pv.rotation.z = -(float(start) - float(steps - 1) * 0.5) * 0.7
	if label != "" and act != "": _lab(par, label, p + Vector3(0, -(r + 0.009), 0), 0.0056)
	_static_ring(par, p, r)
	return it

# крупная подсказка над рабочим органом (всегда повёрнута к пилоту, видна поверх панели)
func _hint(par: Node3D, txt: String, p: Vector3, col := Color(1.0, 0.93, 0.5)) -> void:
	var l := Label3D.new(); l.text = txt; l.font_size = 56; l.pixel_size = 0.00058; l.modulate = col; l.outline_size = 14; l.outline_modulate = Color(0, 0, 0, 0.95)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.shaded = false; l.position = p; l.fixed_size = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; l.render_priority = 5
	par.add_child(l)

func _static_ring(par: Node3D, p: Vector3, r: float) -> void:
	_sc(par.transform * _xf(p + Vector3(0, 0, 0.0005), Vector3(90, 0, 0)), r + 0.004, 0.002, Color(0.55, 0.57, 0.6))

# ---------- кабина A320 из модели (TonyWony, CC BY 4.0) ----------
var mcpd := {}
var _lab_on := false
# задняя переборка с дверью в салон (когда смотришь назад из кабины)
func _rear(z: float, w: float, ybot: float, ytop: float, zfront: float) -> void:
	var wall := Color(0.62, 0.64, 0.68) * tint; var dr := Color(0.3, 0.33, 0.42) * tint
	var dark := Color(0.08, 0.08, 0.1)
	var yc := (ybot + ytop) * 0.5; var hh := ytop - ybot
	_sb(_xf(Vector3(0, yc, z)), Vector3(w * 2.0, hh, 0.06), wall)                       # переборка
	_sb(_xf(Vector3(0, ybot - 0.01, (z + zfront) * 0.5)), Vector3(w * 2.0, 0.04, z - zfront), Color(0.28, 0.3, 0.34))   # пол
	_sb(_xf(Vector3(0, ytop, (z + zfront) * 0.5)), Vector3(w * 2.0, 0.04, z - zfront), wall)                            # потолок
	for sx in [-1.0, 1.0]:
		_sb(_xf(Vector3(sx * w, yc, (z + zfront) * 0.5)), Vector3(0.04, hh, z - zfront), wall)                         # борта
	var dz := z - 0.04
	_sb(_xf(Vector3(0, ybot + 0.98, dz - 0.0)), Vector3(0.9, 1.96, 0.03), dark)           # проём
	_sb(_xf(Vector3(0, ybot + 0.98, dz - 0.03)), Vector3(0.82, 1.9, 0.03), dr)            # дверь
	_sb(_xf(Vector3(0, ybot + 1.45, dz - 0.05)), Vector3(0.18, 0.28, 0.02), Color(0.12, 0.2, 0.28))   # иллюминатор
	_sb(_xf(Vector3(0.3, ybot + 0.95, dz - 0.06)), Vector3(0.05, 0.14, 0.03), Color(0.75, 0.76, 0.8))  # ручка
	_sb(_xf(Vector3(0.38, ybot + 1.1, dz - 0.05)), Vector3(0.1, 0.14, 0.02), Color(0.1, 0.1, 0.12))   # замок/клавиатура
	var tl := _lab(root, "ВХОД В КАБИНУ", Vector3(0, ybot + 1.93, dz - 0.07), 0.05, Color(0.9, 0.92, 0.95)); tl.rotation_degrees.y = 180.0

func self_rear_par() -> Node3D:
	return root

func _ctl_strip(par: Node3D, o: Vector3, rot_x := 0.0, sc := 1.55, extra := false) -> void:
	var st := Node3D.new(); st.position = o; st.rotation_degrees = Vector3(rot_x, 0, 0); st.scale = Vector3.ONE * sc; par.add_child(st)
	_sb(st.transform * _xf(Vector3(0, 0.0, -0.002)), Vector3(0.98, 0.135 if not extra else 0.19, 0.008), Color(0.05, 0.06, 0.08))
	var dk := Color(0.2, 0.22, 0.27); var gl := Color(0.3, 1.0, 0.45)
	_lab_on = true
	# три окна значений
	for g in [["СКОР", -0.27, "spd", "spd-", "spd+", "АВТО", "spda"], ["КУРС", 0.0, "hdg", "hdg-", "hdg+", "HDG", "hdgm"], ["ВЫС", 0.27, "alt", "altd", "altu", "", ""]]:
		var gx: float = float(g[1])
		_sb(st.transform * _xf(Vector3(gx, 0.03, 0.0)), Vector3(0.14, 0.04, 0.004), Color(0.0, 0.03, 0.02))
		var lt := _lab(st, str(g[0]), Vector3(gx - 0.048, 0.054, 0.0), 0.0055, Color(0.7, 0.75, 0.8)); lt.position.x = gx - 0.0
		var dl := _lab(st, "---", Vector3(gx, 0.03, 0.0035), 0.016, Color(0.4, 1.0, 0.55)); mcpd[str(g[2])] = dl
		_push(st, Vector3(gx - 0.032, -0.012, 0.0), Vector2(0.056, 0.032), dk, str(g[3]), "−", gl)
		_push(st, Vector3(gx + 0.032, -0.012, 0.0), Vector2(0.056, 0.032), dk, str(g[4]), "+", gl)
		if str(g[6]) != "": _push(st, Vector3(gx, 0.065, 0.0), Vector2(0.06, 0.02), Color(0.16, 0.2, 0.28), str(g[6]), str(g[5]), Color(1.0, 0.8, 0.3))
	# режимные кнопки слева и справа
	_push(st, Vector3(-0.43, 0.025, 0.0), Vector2(0.075, 0.034), dk, "at", "АВТОТЯГА", gl)
	_push(st, Vector3(-0.43, -0.018, 0.0), Vector2(0.075, 0.034), dk, "nav", "МАРШРУТ", gl)
	_push(st, Vector3(0.43, 0.025, 0.0), Vector2(0.075, 0.034), dk, "ap", "АВТОПИЛОТ", gl)
	_push(st, Vector3(0.43, -0.018, 0.0), Vector2(0.075, 0.034), dk, "appr", "ПОСАДКА", gl)
	if extra:
		_push(st, Vector3(-0.30, -0.07, 0.0), Vector2(0.09, 0.03), Color(0.34, 0.16, 0.14), "gear", "ШАССИ", Color(0.3, 1.0, 0.45))
		_push(st, Vector3(-0.10, -0.07, 0.0), Vector2(0.09, 0.03), Color(0.34, 0.16, 0.14), "brake", "СТОЯН. ТОРМОЗ", Color(1.0, 0.45, 0.2))
		_push(st, Vector3(0.10, -0.07, 0.0), Vector2(0.09, 0.03), dk, "fl-", "ЗАКРЫЛКИ −", gl)
		_push(st, Vector3(0.30, -0.07, 0.0), Vector2(0.09, 0.03), dk, "fl+", "ЗАКРЫЛКИ +", gl)

# запуск двигателей и пожарные кнопки рядом с рычагами тяги
func _eng_strip(par: Node3D, o: Vector3, rot_x := 0.0, sc := 1.0, roty := 0.0) -> void:
	var st := Node3D.new(); st.position = o; st.rotation_degrees = Vector3(rot_x, roty, 0); st.scale = Vector3.ONE * sc; par.add_child(st)
	_sb(st.transform * _xf(Vector3(0, 0.0, -0.002)), Vector3(0.40, 0.07, 0.008), Color(0.05, 0.06, 0.08))
	var keep := _lab_on; _lab_on = true
	_push(st, Vector3(-0.12, 0.0, 0.0), Vector2(0.11, 0.045), Color(0.14, 0.3, 0.16), "start", "ЗАПУСК ДВИГ.", Color(0.3, 1.0, 0.45))
	_push(st, Vector3(0.05, 0.0, 0.0), Vector2(0.07, 0.045), Color(0.9, 0.06, 0.04), "ext", "ПОЖАР 1", Color(1.0, 0.2, 0.1))
	_push(st, Vector3(0.14, 0.0, 0.0), Vector2(0.07, 0.045), Color(0.9, 0.06, 0.04), "ext", "ПОЖАР 2", Color(1.0, 0.2, 0.1))
	_lab_on = keep
func _ap_strip(par: Node3D, o: Vector3, sc: float) -> void:
	var st := Node3D.new(); st.position = o; st.basis = Basis.looking_at(o - Vector3(-0.56, 0.2, 0.0), Vector3.UP).scaled(Vector3.ONE * sc); par.add_child(st)
	var keep := _lab_on; _lab_on = true
	var dk := Color(0.12, 0.13, 0.16); var gl := Color(0.3, 1.0, 0.45)
	var names := [["at", "АВТОТЯГА"], ["nav", "МАРШРУТ"], ["ap", "АВТОПИЛОТ"], ["appr", "ПОСАДКА"]]
	for i in range(4):
		_push(st, Vector3((i - 1.5) * 0.095, 0.0, 0.0), Vector2(0.085, 0.05), dk, str(names[i][0]), str(names[i][1]), gl)
	_lab_on = keep

func _fire_pair(par: Node3D, o: Vector3, rot_x: float, sc: float) -> void:
	var st := Node3D.new(); st.position = o; st.basis = Basis.looking_at(o - Vector3(-0.56, 0.2, 0.0), Vector3.UP).scaled(Vector3.ONE * sc); par.add_child(st)
	var keep := _lab_on; _lab_on = true
	_push(st, Vector3(-0.06, 0.0, 0.0), Vector2(0.08, 0.08), Color(0.9, 0.06, 0.04), "ext", "ПОЖАР 1", Color(1.0, 0.9, 0.5))
	_push(st, Vector3(0.06, 0.0, 0.0), Vector2(0.08, 0.08), Color(0.9, 0.06, 0.04), "ext", "ПОЖАР 2", Color(1.0, 0.9, 0.5))
	_lab_on = keep

# (метки кнопок вне пульта снова под кнопкой)
# горизонтальная площадка с кнопками (пьедестал): локальный +z смотрит вверх
func _pad(par: Node3D, o: Vector3, rot_x: float) -> Node3D:
	var n := Node3D.new(); n.position = o; n.rotation_degrees = Vector3(rot_x, 0, 0); par.add_child(n); return n

# ---------- настоящие детали модели: кнопки нажимаются, ручки вращаются ----------
const MCP_TILT := -0.31
func _lt(n: Node, top: Node) -> Transform3D:
	var t := Transform3D.IDENTITY; var c: Node = n
	while c != null and c != top:
		if c is Node3D: t = (c as Node3D).transform * t
		c = c.get_parent()
	return t

func _bind(m: Node3D, x: float, y: float, kind: String, act: String, label := "", acts := [], tol := 0.006) -> Dictionary:
	var sel: Array = []; var cen := Vector3.ZERO; var maxz := -1e9; var big := 0.0
	for mi in _meshes(m):
		if (mi as Node).is_queued_for_deletion() or (mi as Node).has_meta("bound"): continue
		var b: AABB = _lt(mi, m) * (mi as MeshInstance3D).get_aabb()
		var c := b.get_center()
		if absf(c.x - x) < tol and absf(c.y - y) < tol and c.z < -1.99 and c.z > -2.05 and maxf(b.size.x, maxf(b.size.y, b.size.z)) < 0.03:
			sel.append(mi); cen += c; maxz = maxf(maxz, b.end.z); big = maxf(big, maxf(b.size.x, b.size.y))
	if sel.is_empty(): return {}
	cen /= float(sel.size())
	var pv := Node3D.new(); m.add_child(pv)
	pv.transform = Transform3D(Basis(Vector3.RIGHT, MCP_TILT), cen)
	var face: StandardMaterial3D = null
	for mi in sel:
		(mi as Node).set_meta("bound", true); (mi as Node).reparent(pv, true)
		var me := (mi as MeshInstance3D).mesh
		for i in range(me.get_surface_count()):
			var mt := me.surface_get_material(i)
			if mt != null and str(mt.resource_name) == "ModeControl_Panel1" and (mi as MeshInstance3D).get_surface_override_material(i) is StandardMaterial3D:
				face = (mi as MeshInstance3D).get_surface_override_material(i) as StandardMaterial3D
	var zf := maxz - cen.z + 0.0006
	var hs := maxf(big * 0.5 + 0.002, 0.0095 if kind == "push" else 0.013)
	var it := _item(pv, "m" + kind, act, Vector3(hs, hs, 0.02), Vector3(0, 0, zf * 0.5))
	it["acts"] = acts; it["b0"] = pv.transform.basis; it["tgt"] = 0.0; it["ang"] = 0.0; it["fm"] = face; it["fcol"] = face.albedo_color if face != null else Color.BLACK
	if kind == "push" and label != "":
		var tl := _lab(pv, label, Vector3(0, 0, zf), 0.0042, Color(1, 1, 1)); tl.outline_size = 5; tl.outline_modulate = Color(0, 0, 0, 0.95)
	return it

func _mcp_window(m: Node3D, id: String, key: String, cap: String) -> void:
	var mi := m.find_child("Object_" + id, true, false) as MeshInstance3D
	if mi == null: return
	var c: Vector3 = (_lt(mi, m) * mi.get_aabb()).get_center()
	var nrm := Vector3(0, sin(-MCP_TILT), cos(MCP_TILT))
	var wp := Node3D.new(); m.add_child(wp); wp.transform = Transform3D(Basis(Vector3.RIGHT, MCP_TILT), c + nrm * 0.0042)
	_lab(wp, cap, Vector3(0, 0.0065, 0), 0.0034, Color(0.7, 0.75, 0.8))
	mcpd[key] = _lab(wp, "---", Vector3(0, -0.0015, 0), 0.0085, Color(0.4, 1.0, 0.55))

func _mcp_real(m: Node3D) -> void:
	_mcp_window(m, "1743", "spd", "СКОРОСТЬ"); _mcp_window(m, "1746", "hdg", "КУРС")
	_mcp_window(m, "1749", "vs", "В/С М/МИН"); _mcp_window(m, "1752", "alt", "ВЫСОТА")
	# Ручка установки скорости на B787 находится левее окна IAS в оригинальной GLB.
	_bind(m, -0.2195, 0.8939, "knob", "spd", "", ["spd-", "spd+"])
	_bind(m, -0.01, 0.887, "knob", "hdg", "", ["hdg-", "hdg+"])
	_bind(m, 0.111, 0.888, "knob", "alt", "", ["altd", "altu"])
	# Физический селектор V/S между окном вертикальной скорости и ручкой высоты.
	_bind(m, 0.0504, 0.8740, "knob", "vs", "", ["vs-", "vs+"])
	_bind(m, -0.157, 0.882, "push", "at", "А/Т")
	_bind(m, -0.157, 0.86, "push", "spda", "АВТО")
	_bind(m, -0.083, 0.882, "push", "nav", "МАРШ")
	_bind(m, -0.083, 0.86, "push", "hdgm", "КУРС")
	_bind(m, 0.155, 0.883, "push", "ap", "АП")
	_bind(m, 0.155, 0.862, "push", "appr", "ПОС")

# рычаг из деталей модели по номерам Object_N: поворачивается вокруг оси X
func _bind_lever(m: Node3D, ids: Array, act: String, label: String, base := 0.25) -> Dictionary:
	var sel: Array = []; var bb := AABB(); var first := true
	for id in ids:
		var mi := m.find_child("Object_" + str(id), true, false) as MeshInstance3D
		if mi == null or mi.is_queued_for_deletion(): continue
		var b: AABB = _lt(mi, m) * mi.get_aabb()
		bb = b if first else bb.merge(b); first = false; sel.append(mi)
	if sel.is_empty(): return {}
	var cen := bb.get_center(); cen.y = bb.position.y + bb.size.y * base
	var pv := Node3D.new(); m.add_child(pv); pv.position = cen
	for mi in sel: (mi as Node).reparent(pv, true)
	var hs := Vector3(maxf(bb.size.x * 0.5 + 0.012, 0.03), maxf(bb.size.y * 0.5 + 0.012, 0.03), maxf(bb.size.z * 0.5 + 0.012, 0.03))
	var it := _item(pv, "mlever", act, hs, bb.get_center() - cen)
	it["b0"] = pv.transform.basis; it["ang"] = 0.0
	var l := Label3D.new(); l.text = label; l.font_size = 40; l.pixel_size = 0.0005; l.modulate = Color(1, 0.95, 0.6); l.outline_size = 10; l.outline_modulate = Color(0, 0, 0, 0.95)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.shaded = false; l.position = bb.get_center() + Vector3(0, bb.size.y * 0.5 + 0.02, 0.01); l.render_priority = 5
	m.add_child(l)
	return it

func _levers_real(m: Node3D) -> Dictionary:
	return {
		"gear": not _bind_lever(m, [2724, 2723], "gear", "ШАССИ", 0.5).is_empty(),
		"fl": not _bind_lever(m, [1320, 1319], "fl", "ЗАКРЫЛКИ").is_empty(),
		"brake": not _bind_lever(m, [1186, 1185], "brake", "СТОЯН.ТОРМ").is_empty()
	}

func _bind_787_display(m: Node3D, node_name: String, kind: String, px: Vector2i, clickable := false) -> bool:
	# LCD-поверхности B787 в исходной GLB ориентированы на 180° относительно отрисованного прибора.
	# Разворачиваем обе UV-оси только у текстуры, сохраняя геометрию самой кабины.
	# U already follows the screen's left-to-right axis in the source mesh; only V needs reversing.
	return _bind_model_display(m, node_name, kind, px, clickable, false, false, false, true, false)

func _build_787() -> void:
	var m: Node3D = (load("res://assets/planes/B787_cockpit.glb") as PackedScene).instantiate()
	root.add_child(m)
	m.position = Vector3(-SEAT_X, EYE_Y, 0.0) - geye
	# убираем лишние детали далеко от кабины
	var inv := m.global_transform.affine_inverse()
	for mi in _meshes(m):
		var c: Vector3 = (inv * (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()).get_center()
		# Не удаляем нижнюю часть модели: это пол кабины и основания кресел.
		if absf(c.x) > 1.7 or c.z < -3.2 or c.z > 0.3 or c.y > 2.3: mi.queue_free()
	# стекло
	for mi in _meshes(m):
		var me := (mi as MeshInstance3D).mesh
		if me == null: continue
		for i in range(me.get_surface_count()):
			var mt := me.surface_get_material(i)
			if mt != null and str(mt.resource_name) == "787_Glass":
				(mi as MeshInstance3D).set_surface_override_material(i, null); (mi as MeshInstance3D).visible = false
			elif mt is StandardMaterial3D:
				# Keep the original texture/albedo until the aircraft-specific palette is applied.
				var nm := (mt as StandardMaterial3D).duplicate() as StandardMaterial3D
				# Keep the source GLB back-face culling; forcing two-sided rendering on every panel
				# increases overdraw and can expose overlapping interior surfaces on mobile GPUs.
				nm.render_priority = int(PRIO787.get(str(mt.resource_name), 0))
				(mi as MeshInstance3D).set_surface_override_material(i, nm)
	# коричневые «подушки» с лямками (козырьки) закрывают обзор — убираем
	for mi in _meshes(m):
		var mm := mi as MeshInstance3D
		if mm.mesh == null: continue
		var bb: AABB = (root.global_transform.affine_inverse() * mm.global_transform) * mm.get_aabb()
		var hid := false
		for k in range(mm.mesh.get_surface_count()):
			if str(mm.mesh.surface_get_material(k).resource_name) == "material_21": hid = true
		if not hid and bb.get_center().y > 0.2 and bb.get_center().y < 0.5 and absf(absf(bb.get_center().x) - 0.46) < 0.2 and absf(bb.get_center().z + 0.545) < 0.06 and bb.size.length() < 0.6: hid = true
		if hid: mm.visible = false
	# Подключаем приборы к шести подтверждённым LCD-мешам исходной B787 GLB.
	_bind_787_display(m, "Object_2785", "pfd", Vector2i(576, 424))
	_bind_787_display(m, "Object_2774", "nd", Vector2i(576, 424), true)
	_bind_787_display(m, "Object_2777", "nd", Vector2i(576, 424), true)
	_bind_787_display(m, "Object_2788", "pfd", Vector2i(576, 424))
	_bind_787_display(m, "Object_2762", "eng", Vector2i(448, 432))
	_bind_787_display(m, "Object_2729", "sys", Vector2i(320, 520))
	if SMALL_NAME.has(cur_pid):   # табличка типа над экранами (малые самолёты)
		_sb(m.transform * _xf(Vector3(0.0, 0.832, -2.03)), Vector3(0.16, 0.026, 0.006), Color(0.05, 0.055, 0.065))
		_lab(m, SMALL_NAME[cur_pid], Vector3(0.0, 0.832, -2.025), 0.016, Color(0.85, 0.88, 0.92))
	# рычаги тяги двигаются вместе с тягой
	thr787.clear()
	for grp in [["1347", "1349", "1351", "1367"], ["1378", "1380", "1382", "1362"]]:
		var pv := Node3D.new(); m.add_child(pv); pv.position = Vector3(-0.03 if thr787.size() == 0 else 0.03, 0.36, -1.58)
		for nm in grp:
			var mi := m.find_child("Object_" + str(nm), true, false)
			if mi != null: mi.reparent(pv, true)
		thr787.append(pv)
	if OS.get_cmdline_user_args().has("--ckdbg"):
		for mi in _meshes(m):
			var me2 := (mi as MeshInstance3D).mesh
			if me2 == null or me2.get_surface_count() == 0: continue
			var rn2 := str(me2.surface_get_material(0).resource_name) if me2.surface_get_material(0) != null else ""
			if rn2 in ["Overhed_Panel", "Console_Glay", "SidePanel", "pedestal_main", "Display_Flame", "ModeControl_Panel1"]:
				var bb2: AABB = _lt(mi, m) * (mi as MeshInstance3D).get_aabb()
				print("CKDBG ", rn2, " ", bb2.position, " ", bb2.size)
	_mcp_real(m)
	# Не создаём дополнительную декоративную полосу запуска/пожара поверх штатного пьедестала.
	# Запуск и аварийные команды остаются доступны через функциональные элементы HUD.
	# Если в конкретной GLB нет собственного рычага, добавляем только отсутствующий орган управления.
	var lever_ok := _levers_real(m)
	if not bool(lever_ok.gear):
		var gp := _pad(m, Vector3(0.0, 0.64, -2.03), 0.0)
		_push(gp, Vector3(0, 0, 0), Vector2(0.085, 0.045), Color(0.34, 0.16, 0.14), "gear", "ШАССИ", Color(0.3, 1.0, 0.45))
	if not bool(lever_ok.brake) or not bool(lever_ok.fl):
		var pd := _pad(m, Vector3(0.0, 0.575, -1.32), -75.0)
		if not bool(lever_ok.brake):
			_push(pd, Vector3(-0.16, 0, 0), Vector2(0.085, 0.045), Color(0.34, 0.16, 0.14), "brake", "СТОЯН.", Color(1.0, 0.45, 0.2))
		if not bool(lever_ok.fl):
			_push(pd, Vector3(0.0, 0, 0), Vector2(0.085, 0.045), Color(0.2, 0.22, 0.27), "fl-", "ЗАКР. −", Color(0.3, 1.0, 0.45))
			_push(pd, Vector3(0.16, 0, 0), Vector2(0.085, 0.045), Color(0.2, 0.22, 0.27), "fl+", "ЗАКР. +", Color(0.3, 1.0, 0.45))
	_lab_on = false
	_lights_in()
	_pilots_glb()
	_rear(1.9, 1.3, -1.0, 0.95, 0.4)

# A320: детали панели FCU по именам узлов модели
func _bind_node(m: Node3D, pat: String, kind: String, act: String, acts := [], travel := 0.0008) -> Dictionary:
	var mi := m.find_child(pat, true, false) as MeshInstance3D
	if mi == null or mi.is_queued_for_deletion() or mi.has_meta("bound"): return {}
	var b: AABB = _lt(mi, m) * mi.get_aabb()
	var pv := Node3D.new(); m.add_child(pv)
	pv.transform = Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), b.get_center())
	mi.set_meta("bound", true); mi.reparent(pv, true)
	var hs := clampf(maxf(b.size.y, b.size.z) * 0.5 + 0.003, 0.014, 0.017)
	var it := _item(pv, "m" + kind, act, Vector3(hs, hs, 0.03), Vector3(0, 0, -0.01))
	it["acts"] = acts; it["b0"] = pv.transform.basis; it["tgt"] = 0.0; it["ang"] = 0.0; it["fm"] = null; it["trv"] = travel
	return it

var fcu_lbl := {}
func _fcu_lab(m: Node3D, key: String, z: float, head: String) -> void:
	# Отдельные подпись и цифровое значение: раньше цикл range(1) создавал
	# только пустое значение и никогда не выводил название параметра.
	var caption := Label3D.new()
	caption.text = head
	caption.font_size = 30
	caption.pixel_size = 0.00007
	caption.modulate = Color(0.85, 0.95, 1.0)
	caption.outline_size = 12
	caption.outline_modulate = Color(0, 0, 0, 1)
	caption.shaded = false
	caption.double_sided = true
	caption.render_priority = 4
	caption.position = Vector3(1.122, 0.083, z)
	caption.no_depth_test = true
	caption.rotation_degrees = Vector3(0, -90, 0)
	m.add_child(caption)
	var value := Label3D.new()
	value.text = "---"
	value.font_size = 64
	value.pixel_size = 0.0001
	value.modulate = Color(1.0, 0.72, 0.15)
	value.outline_size = 12
	value.outline_modulate = Color(0, 0, 0, 1)
	value.shaded = false
	value.double_sided = true
	value.render_priority = 4
	value.position = Vector3(1.122, 0.074, z)
	value.no_depth_test = true
	value.rotation_degrees = Vector3(0, -90, 0)
	m.add_child(value)
	fcu_lbl[key] = value

func _fcu_real(m: Node3D) -> void:
	fcu_lbl.clear()
	_fcu_lab(m, "spd", -0.028, "СКОР КМ/Ч"); _fcu_lab(m, "hdg", -0.001, "КУРС"); _fcu_lab(m, "alt", 0.027, "ВЫС М")
	# Четыре отдельные небольшие mesh-детали FCU найдены в исходной GLB.
	# Привязываем именно их, не трогая Cube.022/.032/.033 — это поверхности панели.
	_bind_node(m, "Cube.100_main panel_0", "knob", "spd", ["spd-", "spd+"])
	_bind_node(m, "Cube.099_main panel_0", "knob", "hdg", ["hdg-", "hdg+"])
	_bind_node(m, "Cube.101_main panel_0", "knob", "alt", ["altd", "altu"])
	_bind_node(m, "Cube.102_main panel_0", "knob", "vs", ["vs-", "vs+"])

# A320: в модели нет отдельных рычагов шасси/закрылков/тормоза — делаем объёмные рычаги, которые двигаются
func _lever3d(m: Node3D, p: Vector3, act: String, label: String, col: Color) -> void:
	var pv := Node3D.new(); m.add_child(pv); pv.position = p
	var sm := BoxMesh.new(); sm.size = Vector3(0.0035, 0.018, 0.0035)
	var st := MeshInstance3D.new(); st.mesh = sm; st.material_override = _mat(Color(0.55, 0.57, 0.6)); st.position = Vector3(0, 0.009, 0); pv.add_child(st)
	var kb := SphereMesh.new(); kb.radius = 0.0038; kb.height = 0.0076; kb.radial_segments = 10; kb.rings = 6
	var kn := MeshInstance3D.new(); kn.mesh = kb; kn.material_override = _mat(col); kn.position = Vector3(0, 0.0195, 0); pv.add_child(kn)
	var bm := BoxMesh.new(); bm.size = Vector3(0.012, 0.003, 0.012)
	var bs := MeshInstance3D.new(); bs.mesh = bm; bs.material_override = _mat(Color(0.05, 0.05, 0.06)); pv.add_child(bs)
	var it := _item(pv, "mlever", act, Vector3(0.013, 0.02, 0.013), Vector3(0, 0.012, 0))
	it["b0"] = pv.transform.basis; it["ang"] = 0.0; it["axis"] = Vector3(0, 0, 1)
	var l := Label3D.new(); l.text = label; l.font_size = 40; l.pixel_size = 0.00007; l.modulate = Color(1, 0.95, 0.6); l.outline_size = 10; l.outline_modulate = Color(0, 0, 0, 0.95)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.shaded = false; l.position = Vector3(0, 0.04, 0.012); l.render_priority = 5
	pv.add_child(l)

func _bind_lever_node(m: Node3D, pat: String, act: String, label: String, axis: Vector3) -> void:
	var mi := m.find_child(pat, true, false) as MeshInstance3D
	if mi == null or mi.is_queued_for_deletion() or mi.has_meta("bound"): return
	var b: AABB = _lt(mi, m) * mi.get_aabb()
	var pv := Node3D.new(); m.add_child(pv); pv.position = b.get_center()
	mi.set_meta("bound", true); mi.reparent(pv, true)
	var hs := clampf(maxf(b.size.x, maxf(b.size.y, b.size.z)) * 0.5 + 0.006, 0.012, 0.03)
	var it := _item(pv, "mlever", act, Vector3(hs, hs, hs), Vector3.ZERO)
	it["b0"] = pv.transform.basis; it["ang"] = 0.0; it["axis"] = axis
	var l := Label3D.new(); l.text = label; l.font_size = 40; l.pixel_size = 0.00007; l.modulate = Color(1, 0.95, 0.6); l.outline_size = 10; l.outline_modulate = Color(0, 0, 0, 0.95)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.shaded = false; l.position = b.get_center() + Vector3(0, 0.03, 0); l.render_priority = 5
	m.add_child(l)

# Bind a separate illuminated mesh from the source GLB to a simulator state.
func _bind_a320neo_lamp(m: Node3D, pattern: String, kind: String) -> void:
	var lamp := m.find_child(pattern, true, false) as MeshInstance3D
	if lamp == null:
		push_warning("A320neo cockpit indicator not found: " + pattern)
		return
	lamp.visible = false
	cockpit_lamps.append({"node": lamp, "kind": kind})
# Make a named original GLB button tappable; never replace it with a procedural button.
func _bind_a320neo_button(m: Node3D, pattern: String, act: String, led_pattern := "", latched := false) -> void:
	var mi := m.find_child(pattern, true, false) as MeshInstance3D
	if mi == null or mi.mesh == null or mi.has_meta("bound"):
		push_warning("A320neo cockpit button not found: " + pattern)
		return
	var bounds := mi.get_aabb()
	# Slightly enlarged invisible hitbox makes original GLB buttons easier to tap on phones.
	# The mesh and its visual size remain unchanged.
	var half := bounds.size * 0.5 + Vector3(0.004, 0.004, 0.003)
	var hit := Vector3(maxf(half.x, 0.010), maxf(half.y, 0.010), maxf(half.z, 0.008))
	mi.set_meta("bound", true)
	var item := _item(mi, "mpush", act, hit, bounds.get_center())
	item["latched"] = latched
	item["trv"] = clampf(minf(bounds.size.x, minf(bounds.size.y, bounds.size.z)) * 0.18, 0.0006, 0.0025)
	item["fm"] = null
	item["fcol"] = Color.BLACK
	if led_pattern != "":
		var led := m.find_child(led_pattern, true, false) as MeshInstance3D
		if led != null and led.mesh != null:
			for si in range(led.mesh.get_surface_count()):
				var source := led.get_active_material(si)
				if source is StandardMaterial3D:
					var led_material := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
					led.set_surface_override_material(si, led_material)
					item["fm"] = led_material
					item["fcol"] = led_material.albedo_color
					break

# Wrap a real control mesh in its own local pivot so its imported geometry stays intact.
func _pivot_model_node(m: Node3D, pattern: String) -> Node3D:
	var mi := m.find_child(pattern, true, false) as MeshInstance3D
	if mi == null or mi.get_parent() == null:
		push_warning("A320neo moving control not found: " + pattern)
		return null
	var parent := mi.get_parent() as Node3D
	if parent == null: return null
	var pivot := Node3D.new()
	pivot.name = pattern + "_motion_pivot"
	parent.add_child(pivot)
	pivot.transform = mi.transform
	mi.reparent(pivot, true)
	return pivot
# Group original mesh parts of one physical lever under a shared pivot.
func _bind_lever_group(m: Node3D, patterns: Array, act: String, label: String, axis: Vector3) -> void:
	var selected: Array[MeshInstance3D] = []
	var bounds := AABB()
	var first := true
	for pattern in patterns:
		var mi := m.find_child(str(pattern), true, false) as MeshInstance3D
		if mi == null or mi.is_queued_for_deletion() or mi.has_meta("bound"):
			continue
		var part_bounds: AABB = _lt(mi, m) * mi.get_aabb()
		bounds = part_bounds if first else bounds.merge(part_bounds)
		first = false
		selected.append(mi)
	if selected.is_empty():
		push_warning("A320neo cockpit control not found: " + str(patterns))
		return
	var pivot := Node3D.new()
	m.add_child(pivot)
	pivot.position = bounds.get_center()
	for mi in selected:
		mi.set_meta("bound", true)
		mi.reparent(pivot, true)
	var half := bounds.size * 0.5 + Vector3.ONE * 0.008
	var hit := Vector3(maxf(half.x, 0.018), maxf(half.y, 0.018), maxf(half.z, 0.018))
	var item := _item(pivot, "mlever", act, hit, Vector3.ZERO)
	item["b0"] = pivot.transform.basis
	item["ang"] = 0.0
	item["axis"] = axis.normalized()
	var caption := Label3D.new()
	caption.text = label
	caption.font_size = 34
	caption.pixel_size = 0.000065
	caption.modulate = Color(1.0, 0.95, 0.6)
	caption.outline_size = 9
	caption.outline_modulate = Color(0, 0, 0, 0.95)
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	caption.no_depth_test = true
	caption.shaded = false
	caption.position = Vector3(0, half.y + 0.012, 0)
	caption.render_priority = 5
	m.add_child(caption)

func _build_glb() -> void:
	# Кабина A320 используется и для A320, и для A321; отдельную кабину A321 не загружаем.
	if is_a320neo:
		_build_a320neo()
		return
	if is787:
		_build_787(); return
	var m: Node3D = (load("res://assets/planes/A320_cockpit.glb") as PackedScene).instantiate()
	root.add_child(m)
	m.rotation_degrees = Vector3(0, 90, 0); m.scale = Vector3.ONE * gscale
	# глаза капитана -> (-SEAT_X, EYE_Y, 0)
	var e := Basis.from_euler(Vector3(0, deg_to_rad(90.0), 0)) * (geye * gscale)
	m.position = Vector3(-SEAT_X, EYE_Y, 0.0) - e
	_glb_trim(m, m)
	_glb_fix(m)
	# всё, что оказалось позади пилотов (обрывки обшивки), убираем — там будет задняя переборка
	var inv0 := root.global_transform.affine_inverse()
	for mi in _meshes(m):
		var cb: AABB = (inv0 * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		if cb.get_center().z > 0.3 and cb.position.z > 0.0: mi.queue_free()
	_fcu_real(m)
	# Управление FCU привязано к штатным ручкам и кнопкам модели.
	# Рычаг шасси добавлен только потому, что отдельного подвижного рычага в этой GLB нет.
	_lever3d(m, Vector3(1.0, 0.003, 0.02), "gear", "ШАССИ", Color(0.9, 0.15, 0.12))
	# Не вращаем узел a random.060_cockpit center_0: GLB показывает, что это крупная часть центральной консоли, а не отдельный рычаг закрылков.
	# Закрылки остаются доступны через штатные кнопки HUD; отдельный физический рычаг добавим после точной идентификации mesh-детали.
	_bind_lever_node(m, "Cube.030__0", "brake", "СТОЯН.ТОРМ", Vector3(1, 0, 0))
	_lab_on = true
	# Не перекрываем штатные органы управления дополнительными дублирующими панелями.
	# Запуск двигателей и остальные системные команды доступны через штатные элементы HUD.
	_lab_on = false
	_tone_down(m)
	for mi in _meshes(m):
		if String((mi as Node).name).begins_with("Cylinder_026") or String((mi as Node).name) == "Cylinder_fuselarge_0" or String((mi as Node).name).begins_with("Cylinder_002_white"): (mi as MeshInstance3D).visible = false
	# Шесть живых экранов привязаны непосредственно к шести LCD-мешам из исходной GLB.
	# Используем atlas UV острова модели, без QuadMesh-плоскостей поверх приборной доски.
	_bind_model_display(m, "Cube.026_main panel_0", "pfd", Vector2i(512, 416), false, true)
	_bind_model_display(m, "Cube.025_main panel_0", "nd", Vector2i(512, 416), true, true)
	_bind_model_display(m, "Cube.024_main panel_0", "eng", Vector2i(512, 416), false, true)
	_bind_model_display(m, "Cube.023_main panel_0", "sys", Vector2i(512, 416), false, true)
	_bind_model_display(m, "Cube.028_main panel_0", "nd", Vector2i(512, 416), true, true)
	_bind_model_display(m, "Cube.027_main panel_0", "pfd", Vector2i(512, 416), false, true)
	_lights_in()
	_pilots_glb()
	_rear(1.9, 1.3, -1.0, 0.95, 0.4)
	_glb_windows()
	_overhead()
	_hud_root_hint = true

func _build_a320neo() -> void:
	var packed := load(A320_SHARED_COCKPIT_SCENE) as PackedScene
	if packed == null:
		var reason := "source file is missing" if not FileAccess.file_exists(A320_SHARED_COCKPIT_SCENE) else "Godot could not import it as a PackedScene"
		push_error("A320neo cockpit load failed (%s): %s" % [reason, A320_SHARED_COCKPIT_SCENE])
		# Keep a usable fallback, but make the failure explicit in Android/Godot logs.
		is_a320neo = false
		_build_glb()
		return
	var m := packed.instantiate() as Node3D
	root.add_child(m)
	# Source cockpit faces -X; rotate it so the captain's seat is on the left in the game view.
	var orient := Basis.from_euler(Vector3(0.0, deg_to_rad(-90.0), 0.0))
	m.transform = Transform3D(orient, Vector3(-SEAT_X, EYE_Y, 0.0) - orient * geye)
	# Real overhead electrical pushbuttons from the imported A320neo model.
	# BAT also enables the Airbus display bus; the other aircraft systems remain manual on Pro.
	_bind_a320neo_button(m, "BatteryBtn2", "a320_battery", "", true)
	_bind_a320neo_button(m, "APUMasterBtn", "apu", "", true)
	_bind_a320neo_button(m, "APUGenBtn", "apu_gen", "", true)
	_bind_a320neo_button(m, "Gen1Btn", "engine_gen_1", "", true)
	_bind_a320neo_button(m, "Gen2Btn", "engine_gen_2", "", true)
	_bind_a320neo_button(m, "ExtPwrBtn", "external_power", "", true)
	# Actual original-model levers: gear, flaps, parking brake, speedbrake and reverser.
	_bind_lever_group(m, ["gear_lever"], "gear", "ШАССИ", Vector3(0, 0, 1))
	_bind_lever_group(m, ["FlapsLever", "FlapsLever_low"], "fl", "ЗАКРЫЛКИ", Vector3(0, 0, 1))
	_bind_lever_group(m, ["ParkBrk"], "brake", "СТОЯНОЧНЫЙ ТОРМОЗ", Vector3(0, 0, 1))
	_bind_lever_group(m, ["SpdBrk"], "spoiler", "ВОЗДУШНЫЙ ТОРМОЗ", Vector3(0, 0, 1))
	_bind_lever_group(m, ["rev_l"], "rev", "РЕВЕРС", Vector3(0, 0, 1))
	_bind_lever_group(m, ["rev_r"], "rev", "РЕВЕРС", Vector3(0, 0, 1))
	_bind_a320neo_button(m, "fd1", "fd", "fd1_led")
	_bind_a320neo_button(m, "fd2", "fd", "fd2_led")
	# FCU: AP1/AP2, auto-thrust, approach and physical speed/heading/altitude selectors.
	_bind_a320neo_button(m, "ap1", "ap", "ap1_led")
	_bind_a320neo_button(m, "ap2", "ap", "ap2_led")
	_bind_a320neo_button(m, "a-thr", "at", "a-thr_led")
	_bind_a320neo_button(m, "appr", "appr", "appr_led")
	var speed_knob := _bind_node(m, "spd-sel", "knob", "spd", ["spd-", "spd+"])
	if not speed_knob.is_empty(): speed_knob["center_act"] = "spda"
	_bind_node(m, "alt-sel", "knob", "alt", ["altd", "altu"])
	var heading_knob := _bind_node(m, "hdg-vs", "knob", "hdg", ["hdg-", "hdg+"])
	if not heading_knob.is_empty(): heading_knob["center_act"] = "hdgm"
	# EFIS buttons control the live navigation display.
	_bind_a320neo_button(m, "nd_mode", "ndmode")
	_bind_a320neo_button(m, "nd_range", "ndrange")
	_bind_a320neo_button(m, "nd_mode_fo", "ndmode")
	_bind_a320neo_button(m, "nd_range_fo", "ndrange")
	_bind_a320neo_button(m, "cstr", "ndfilter:cstr", "cstr_led")
	_bind_a320neo_button(m, "cstr.001", "ndfilter:cstr", "cstr_led.001")
	_bind_a320neo_button(m, "wpt", "ndfilter:wpt", "wpt_led")
	_bind_a320neo_button(m, "wpt.001", "ndfilter:wpt", "wpt_led.001")
	_bind_a320neo_button(m, "ils", "ndfilter:ils", "ils_led")
	_bind_a320neo_button(m, "ils2", "ndfilter:ils", "ils2_led")
	_bind_a320neo_button(m, "vord", "ndfilter:vor", "vord_led")
	_bind_a320neo_button(m, "vord.001", "ndfilter:vor", "vord_led.001")
	# ECAM lower-display page buttons select data pages supported by this sim.
	_bind_a320neo_button(m, "ecam_eng", "ecam:ENG", "ecam_eng_led")
	_bind_a320neo_button(m, "ecam_fuel", "ecam:FUEL", "ecam_fuel_led")
	_bind_a320neo_button(m, "FuelXFeedBtn", "xfeed")
	# Native annunciators: master warning/caution and the three gear indicators.
	_bind_a320neo_lamp(m, "master_caution_on", "caution")
	_bind_a320neo_lamp(m, "master_warning_on", "warning")
	_bind_a320neo_lamp(m, "engine_fire_1", "engine_fire_1")
	_bind_a320neo_lamp(m, "engine_fire_2", "engine_fire_2")
	_bind_a320neo_lamp(m, "engine_fault_1", "engine_fault_1")
	_bind_a320neo_lamp(m, "engine_fault_2", "engine_fault_2")
	for pattern in ["lgear_down", "ngear_down", "rgear_down"]:
		_bind_a320neo_lamp(m, pattern, "gear_down")
	for pattern in ["lgear_unlk", "ngear_unlk", "rgear_unlk"]:
		_bind_a320neo_lamp(m, pattern, "gear_unlk")
	_bind_a320neo_button(m, "ecam_wheel", "ecam:WHEEL", "ecam_wheel_led")
	_bind_a320neo_button(m, "ecam_fctl", "ecam:F/CTL", "ecam_fctl_led")
	_bind_a320neo_button(m, "ecam_sts", "ecam:STS", "ecam_sts_led")
	_bind_a320neo_button(m, "ecam_all", "ecam:ALL")
	# Unsupported subsystem pages explicitly display that their systems are not modelled.
	_bind_a320neo_button(m, "ecam_bleed", "ecam:BLEED", "ecam_bleed_led")
	_bind_a320neo_button(m, "ecam_press", "ecam:PRESS", "ecam_press_led")
	_bind_a320neo_button(m, "ecam_elec", "ecam:ELEC", "ecam_elec_led")
	_bind_a320neo_button(m, "ecam_hyd", "ecam:HYD", "ecam_hyd_led")
	_bind_a320neo_button(m, "ecam_apu", "ecam:APU", "ecam_apu_led")
	_bind_a320neo_button(m, "ecam_cond", "ecam:COND", "ecam_cond_led")
	_bind_a320neo_button(m, "ecam_door", "ecam:DOOR", "ecam_door_led")
	_bind_node(m, "vs-sel", "knob", "", ["vs-", "vs+"])
	# QNH selectors are shared with the standby altimeter setting in this simplified sim.
	_bind_node(m, "qnh_cpt_knb", "knob", "", ["qnh-", "qnh+"])
	_bind_node(m, "qnh_fo_knb", "knob", "", ["qnh-", "qnh+"])
	_bind_node(m, "iesi_baro_knb", "knob", "", ["qnh-", "qnh+"])
	_bind_a320neo_button(m, "qnh_cpt_sw", "qnhstd")
	_bind_a320neo_button(m, "qnh_fo_sw", "qnhstd")
	# Standby instrument pushbuttons adjust/reset the same barometric reference.
	_bind_a320neo_button(m, "iesi_btn_plus", "qnh+")
	_bind_a320neo_button(m, "iesi_btn_minus", "qnh-")
	_bind_a320neo_button(m, "iesi_btn_rst", "qnhstd")
	# The original chronograph pushbutton starts/stops the elapsed-time counter.
	_bind_a320neo_button(m, "chrono_btn", "chrono")
	_bind_a320neo_button(m, "chrono_reset", "chrono_reset")
	# Physical MCDU page keys drive the shared live page on both captain and first-officer displays.
	for suffix in [".cpt", ".fo"]:
		_bind_a320neo_button(m, "f-pln" + suffix, "mcdu:F-PLN")
		_bind_a320neo_button(m, "prog" + suffix, "mcdu:PROG")
		_bind_a320neo_button(m, "perf" + suffix, "mcdu:PERF")
		_bind_a320neo_button(m, "fuel-pred" + suffix, "mcdu:FUEL")
		_bind_a320neo_button(m, "data" + suffix, "mcdu:DATA")
	# Real brightness knobs dim the corresponding live displays.
	_bind_node(m, "pfd_brt_cpt", "knob", "", ["bright:pfd:down", "bright:pfd:up"])
	_bind_node(m, "pfd_brt_fo", "knob", "", ["bright:pfd:down", "bright:pfd:up"])
	_bind_node(m, "brightness_nd_1_cpt", "knob", "", ["bright:nd:down", "bright:nd:up"])
	_bind_node(m, "brightness_nd_1_fo", "knob", "", ["bright:nd:down", "bright:nd:up"])
	_bind_node(m, "brightness_nd_2_cpt", "knob", "", ["bright:nd:down", "bright:nd:up"])
	_bind_node(m, "brightness_nd_2_fo", "knob", "", ["bright:nd:down", "bright:nd:up"])
	_bind_node(m, "ecam_brt_upper", "knob", "", ["bright:eng:down", "bright:eng:up"])
	_bind_node(m, "ecam_brt_lower", "knob", "", ["bright:ecam:down", "bright:ecam:up"])
	# Flight deck external-light switches use the lights already simulated by world.gd.
	_bind_a320neo_button(m, "BeaconLtSwtch", "light:beacon")
	_bind_a320neo_button(m, "StrobeLtSwtch", "light:strobe")
	_bind_a320neo_button(m, "LandingLtSwtch", "light:land")
	_bind_a320neo_button(m, "LandingLtRSwtch", "light:land")
	_bind_a320neo_button(m, "NoseLtSwtch", "light:taxi")
	_bind_a320neo_button(m, "TurnoffLtSwtch", "light:taxi")
	_bind_a320neo_button(m, "NavLogoLtSwtch", "light:navlogo")
	_bind_a320neo_button(m, "DomeLtSwtch", "dome")
	_bind_a320neo_button(m, "Eng1AntiIceBtn", "anti_engine_1")
	_bind_a320neo_button(m, "Eng2AntiIceBtn", "anti_engine_2")
	_bind_a320neo_button(m, "WingAntiIceBtn", "anti_wing")
	_bind_a320neo_button(m, "ProbeHeatBtn", "anti_probe")
	_bind_a320neo_button(m, "WindowHeatBtn", "window_heat")
	# Optional aliases are ignored when the imported model has no matching mesh.
	_bind_a320neo_button(m, "HydGreenPumpBtn", "hyd_green")
	_bind_a320neo_button(m, "HydYellowPumpBtn", "hyd_yellow")
	_bind_a320neo_button(m, "HydBluePumpBtn", "hyd_blue")
	_bind_a320neo_button(m, "HydPTUBtn", "hyd_ptu")
	_bind_a320neo_button(m, "FuelPumpLeftBtn", "fuel_pump_left")
	_bind_a320neo_button(m, "FuelPumpRightBtn", "fuel_pump_right")
	_bind_a320neo_button(m, "Pack1Btn", "pack_1")
	_bind_a320neo_button(m, "Pack2Btn", "pack_2")
	_bind_a320neo_button(m, "Eng1BleedBtn", "bleed_1")
	_bind_a320neo_button(m, "Eng2BleedBtn", "bleed_2")
	_bind_a320neo_button(m, "ApuBleedBtn", "apu_bleed")
	_bind_a320neo_button(m, "PressAutoBtn", "press_auto")
	_bind_a320neo_button(m, "OutflowValveBtn", "outflow")
	_bind_a320neo_button(m, "PaxOxygenBtn", "cabin_oxy")
	_bind_a320neo_button(m, "SeatBeltSwtch", "seatbelt")
	_bind_a320neo_button(m, "LeftWiperKnb", "lamp:!wipers")
	_bind_a320neo_button(m, "RightWiperKnb", "lamp:!wipers")
	_bind_a320neo_button(m, "gravity_gear", "altgear")
	# Engine fire-agent pushbuttons call the simulator fire-extinguish action.
	_bind_a320neo_button(m, "Eng1FireAgt1Btn", "ext")
	_bind_a320neo_button(m, "Eng1FireAgt2Btn", "ext")
	_bind_a320neo_button(m, "Eng2FireAgt1Btn", "ext")
	_bind_a320neo_button(m, "Eng2FireAgt2Btn", "ext")
	_bind_a320neo_button(m, "PedestalFireBtn.cpt", "ext")
	_bind_a320neo_button(m, "PedestalFireBtn.fo", "ext")
	# Real thrust levers and both sidesticks retain their imported geometry.
	for i in range(2):
		var throttle_pattern := "thr_l_body" if i == 0 else "thr_r_body"
		var throttle_pivot := _pivot_model_node(m, throttle_pattern)
		if throttle_pivot != null:
			a320_throttles.append(throttle_pivot)
			var throttle_mesh := throttle_pivot.find_child(throttle_pattern, true, false) as MeshInstance3D
			if throttle_mesh != null:
				var throttle_bounds: AABB = _lt(throttle_mesh, throttle_pivot) * throttle_mesh.get_aabb()
				var throttle_half := throttle_bounds.size * 0.5 + Vector3.ONE * 0.012
				var throttle_hit := Vector3(maxf(throttle_half.x, 0.028), maxf(throttle_half.y, 0.04), maxf(throttle_half.z, 0.028))
				var throttle_item := _item(throttle_pivot, "mthrottle", "", throttle_hit, throttle_bounds.get_center())
				throttle_item["index"] = i
	for i in range(2):
		var stick_pattern := "sidestick_1" if i == 0 else "sidestick_2"
		var stick_pivot := _pivot_model_node(m, stick_pattern)
		if stick_pivot != null:
			a320_sidesticks.append(stick_pivot)
			var stick_mesh := stick_pivot.find_child(stick_pattern, true, false) as MeshInstance3D
			if stick_mesh != null:
				var stick_bounds: AABB = _lt(stick_mesh, stick_pivot) * stick_mesh.get_aabb()
				var stick_half := stick_bounds.size * 0.5 + Vector3.ONE * 0.012
				var stick_hit := Vector3(maxf(stick_half.x, 0.06), maxf(stick_half.y, 0.06), maxf(stick_half.z, 0.04))
				var stick_item := _item(stick_pivot, "mstick", "", stick_hit, stick_bounds.get_center())
				stick_item["index"] = i
	# Two PFDs, two navigation displays, ECAM engine/system pages, standby and dual MCDU.
	# Чуть более высокое разрешение делает мелкие подписи PFD/ND и ECAM чётче на телефонах.
	_bind_model_display(m, "pfd1.screen", "pfd", Vector2i(512, 416), false, false, true, true)
	_bind_model_display(m, "ND.screen", "nd", Vector2i(512, 416), false, false, true, true)
	_bind_model_display(m, "uecam.screen", "eng", Vector2i(448, 360), false, false, true, true)
	_bind_model_display(m, "lecam.screen", "ecam", Vector2i(448, 360), false, false, true, true)
	_bind_model_display(m, "pfd2.screen", "pfd", Vector2i(512, 416), false, false, true, true)
	_bind_model_display(m, "ND_R.screen", "nd", Vector2i(512, 416), false, false, true, true)
	_bind_model_display(m, "iesi_screen", "stby", Vector2i(256, 256), false, false, true, true)
	_bind_model_display(m, "clock_display", "clock", Vector2i(256, 160), false, false, true, true)
	_bind_model_display(m, "mcdu1.screen", "mcdu", Vector2i(320, 320), false, false, true, true)
	_bind_model_display(m, "mcdu2.screen", "mcdu", Vector2i(320, 320), false, false, true, true)
	# Initialize real EFIS filter annunciators from their default filter state.
	for item in items:
		var action := str(item.get("act", ""))
		if action.begins_with("ndfilter:"): item["on"] = bool(nd_filter_state.get(action.substr(9), false))
	_select_ecam_page(ecam_page)
	_lights_in()
	# A320neo GLB cabin has no crew meshes; add the seated crew models
	# used by the other imported cockpits so tick() never indexes an empty array.
	_pilots_glb()
	_hud_root_hint = true

var _hud_root_hint := false
# Рамы лобовых и боковых окон, козырёк и стёкла для GLB-кабины (в модели A320 нос срезан, окон нет)
func _glb_windows() -> void:
	var dk := Color(0.15, 0.16, 0.19); var md := Color(0.3, 0.31, 0.34)
	var rk := 15.0; var tk := tan(deg_to_rad(rk)); var yb := -0.08; var gh := 0.74
	var zr := func(y: float) -> float: return -1.2 + (y - yb) * tk
	_sb(_xf(Vector3(0, yb - 0.13, zr.call(yb - 0.13)), Vector3(rk, 0, 0)), Vector3(2.4, 0.26, 0.06), dk)
	_sb(_xf(Vector3(0, yb + gh + 0.06, zr.call(yb + gh + 0.06)), Vector3(rk, 0, 0)), Vector3(2.4, 0.12, 0.06), md)
	for px in [-1.0, -0.43, 0.0, 0.43, 1.0]:
		_sb(_xf(Vector3(px, yb + gh * 0.5, zr.call(yb + gh * 0.5)), Vector3(rk, 0, 0)), Vector3(0.05 if absf(px) < 0.9 else 0.1, gh, 0.06), dk)
	var gq := MeshInstance3D.new(); var gqm := QuadMesh.new(); gqm.size = Vector2(2.0, gh / cos(deg_to_rad(rk))); gq.mesh = gqm
	var gmt := StandardMaterial3D.new(); gmt.albedo_color = Color(0.6, 0.8, 1.0, 0.06); gmt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gmt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; gmt.cull_mode = BaseMaterial3D.CULL_DISABLED
	gq.material_override = gmt; gq.transform = _xf(Vector3(0, yb + gh * 0.5, zr.call(yb + gh * 0.5) + 0.032), Vector3(rk, 0, 0)); root.add_child(gq)
	for sx in [-1.0, 1.0]:
		for zz in [-0.85, -0.2, 0.35]:
			_sb(_xf(Vector3(sx * 1.16, 0.12, zz)), Vector3(0.07, 0.62, 0.05), dk)
		_sb(_xf(Vector3(sx * 1.16, 0.43, -0.2)), Vector3(0.07, 0.05, 1.3), dk)
		_sb(_xf(Vector3(sx * 1.16, -0.19, -0.2)), Vector3(0.07, 0.05, 1.3), dk)
		_sb(_xf(Vector3(sx * 1.1, -0.2, -0.3)), Vector3(0.1, 0.06, 1.3), md)
func _glb_trim(m: Node3D, top: Node3D) -> void:
	# оставляем только кабину (нос самолёта), салон и хвост убираем
	var inv := top.global_transform.affine_inverse()
	for mi in _meshes(m):
		var ab: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		var cx := ab.position.x + ab.size.x * 0.5
		var keep := false
		var mm := (mi as MeshInstance3D).mesh
		if mm != null and mm.get_surface_count() > 0 and mm.surface_get_material(0) != null and str(mm.surface_get_material(0).resource_name).contains("fuselarge"): keep = true
		if keep and (mi as MeshInstance3D).name.begins_with("Cylinder_007"): mi.queue_free()
		if cx < 0.55 and not keep: mi.queue_free()

func _glb_fix(m: Node) -> void:
	for mi in _meshes(m):
		var me := (mi as MeshInstance3D).mesh
		if me == null: continue
		for i in range(me.get_surface_count()):
			var mt := me.surface_get_material(i)
			if mt is StandardMaterial3D and (str(mt.resource_name).contains("dash") or str(mt.resource_name).contains("standed_2") or str(mt.resource_name).contains("black_leather")):
				var nm := (mt as StandardMaterial3D).duplicate() as StandardMaterial3D
				nm.albedo_texture = null
				var rn := str(mt.resource_name)
				nm.albedo_color = adash if rn.contains("dash") else ((Color(0.3, 0.34, 0.42) * (adash * 3.2 + Color(0.2, 0.2, 0.2)).lerp(Color.WHITE, 0.5)) if rn.contains("standed_2") else adash.lerp(Color(0.2, 0.22, 0.28), 0.5))
				(mi as MeshInstance3D).set_surface_override_material(i, nm)

# светлые материалы модели (белые рамы, обшивка) красим в тёмно-серо-синюю гамму кабины
func _tone_down(m: Node) -> void:
	var done := {}
	for mi in _meshes(m):
		var mm := mi as MeshInstance3D
		if mm.mesh == null: continue
		for i in range(mm.mesh.get_surface_count()):
			var mat := mm.get_active_material(i)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				var ac := sm.albedo_color
				if sm.albedo_texture == null and (ac.r + ac.g + ac.b) / 3.0 > 0.72:
					if not done.has(sm):
						var d := sm.duplicate() as StandardMaterial3D
						d.albedo_color = Color(0.30, 0.34, 0.40); done[sm] = d
					mm.set_surface_override_material(i, done[sm])
				elif sm.albedo_texture != null and mm.name.to_lower().contains("frame"):
					pass

# Финишная настройка материалов кабины: металл, резина и мягкая обивка.
# Работает поверх обеих GLB-моделей и не затрагивает живые экраны.
func _apply_cockpit_palette(top: Node, aircraft_id: String) -> void:
	var is_airbus_cockpit := style == "airbus"
	var palette_table: Dictionary = AIRBUS_COCKPIT_PALETTES if is_airbus_cockpit else BOEING_COCKPIT_PALETTES
	var palette: Dictionary = palette_table.get(aircraft_id, palette_table.get("a320" if is_airbus_cockpit else "b789", {}))
	if palette.is_empty(): return
	for node in _meshes(top):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var node_name := mi.name.to_lower()
		for surface_index in range(mi.mesh.get_surface_count()):
			var source := mi.get_active_material(surface_index)
			if not source is StandardMaterial3D: continue
			var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			var material_name := str(source.resource_name).to_lower()
			# LCDs and their display materials must retain their original, unmodified pixels.
			# Their MeshInstances are also pinned so Batch.merge cannot absorb them into cabin geometry.
			if mi.is_in_group("cockpit_display_surface") or node_name.contains("screen") or node_name.contains("display") or material_name.contains("display") or material_name.contains("screen") or material_name.contains("lcd") or material_name in ["main_display", "side_display", "main_panel", "787_glass"]:
				continue
			var color_key := ""
			if is_airbus_cockpit:
				var key := material_name + " " + node_name
				if key.contains("seat") or key.contains("cushion") or key.contains("fabric") or key.contains("leather"):
					color_key = "seat"
				elif key.contains("metal") or key.contains("aluminium") or key.contains("aluminum") or key.contains("steel") or key.contains("chrome"):
					color_key = "trim"
				elif key.contains("button") or key.contains("knob") or key.contains("switch") or key.contains("lever"):
					color_key = "controls"
				elif key.contains("panel") or key.contains("console") or key.contains("pedestal") or key.contains("dash") or key.contains("glareshield"):
					color_key = "panel"
				elif key.contains("interior") or key.contains("wall") or key.contains("floor") or key.contains("ceiling"):
					color_key = "interior"
			else:
				match material_name:
					"interior_white": color_key = "interior"
					"console_glay", "modecontrol_panel1", "sidepanel": color_key = "panel"
					"pedestal_white", "pedestal_lightglay": color_key = "pedestal"
					"overhed_panel": color_key = "overhead"
					"cockpit_alminium": color_key = "trim"
					"display_flame": color_key = "bezel"
					"pedestal_main", "pedestal_01": color_key = "pedestal_dark"
					"interior_black", "pedestal_black": color_key = "dark"
					"stick_black": color_key = "stick"
					"dreamliner_logo1": color_key = "accent"
					"material_21": color_key = "seat"
			# Unknown materials keep their original albedo, textures and colour. Only explicitly
			# classified cabin parts receive a palette colour; avoid guessing based on brightness.
			if color_key == "" or not palette.has(color_key):
				continue
			mat.albedo_color = palette[color_key]
			mi.set_surface_override_material(surface_index, mat)

func _cockpit_surface_finish(top: Node) -> void:
	# Улучшаем PBR-отклик материалов кабины, не заменяя исходные текстуры и normal maps.
	for node in _meshes(top):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		# A bound LCD is already configured for its SubViewport; do not alter its PBR material.
		if mi.is_in_group("cockpit_display_surface"): continue
		var node_name := mi.name.to_lower()
		for i in range(mi.mesh.get_surface_count()):
			var active_mat := mi.get_active_material(i)
			if not active_mat is StandardMaterial3D: continue
			var original := active_mat as StandardMaterial3D
			var mat_name := str(original.resource_name).to_lower()
			var key := mat_name + " " + node_name
			var metal := key.contains("metal") or key.contains("aluminium") or key.contains("aluminum") or key.contains("steel") or key.contains("chrome") or key.contains("silver")
			var controls := key.contains("knob") or key.contains("lever") or key.contains("switch") or key.contains("button")
			var rubber := key.contains("rubber") or key.contains("tyre") or key.contains("tire") or key.contains("seal") or key.contains("gasket")
			var soft := key.contains("leather") or key.contains("fabric") or key.contains("seat") or key.contains("cushion") or key.contains("carpet")
			if not metal and not controls and not rubber and not soft: continue
			var mat := original.duplicate() as StandardMaterial3D
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if metal:
				# Металлические кромки и фурнитура получают более читаемые блики,
				# но остаются матовыми — без прежнего мерцания на телефонах.
				mat.metallic = clampf(maxf(mat.metallic, 0.28), 0.28, 0.62)
				mat.roughness = clampf(mat.roughness, 0.38, 0.62)
				mat.metallic_specular = 0.48
			elif controls:
				# Клавиши и рукоятки — плотный матовый пластик с аккуратным бликом.
				mat.metallic = minf(mat.metallic, 0.10)
				mat.roughness = clampf(mat.roughness, 0.42, 0.68)
				mat.metallic_specular = 0.42
			elif rubber:
				mat.metallic = 0.0
				mat.roughness = maxf(mat.roughness, 0.84)
			elif soft:
				mat.metallic = 0.0
				mat.roughness = maxf(mat.roughness, 0.92)
			mi.set_surface_override_material(i, mat)

func _meshes(n: Node) -> Array:
	var out := []
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out

func _screen_view(kind: String, px: Vector2i, is_airbus := false) -> SubViewport:
	if not scr.has(kind):
		var sv := SubViewport.new()
		sv.size = px
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
		sv.transparent_bg = false
		add_child(sv)
		var ins := Control.new()
		ins.set_script(load("res://instr.gd"))
		ins.set("kind", kind)
		ins.set("airbus", is_airbus)
		ins.set("ecam_page", ecam_page)
		ins.set("mcdu_page", mcdu_page)
		ins.set("nd_filters", nd_filter_state.duplicate(true))
		ins.modulate = Color(float(display_brightness.get(kind, 1.0)), float(display_brightness.get(kind, 1.0)), float(display_brightness.get(kind, 1.0)), 1.0)
		sv.add_child(ins)
		scr[kind] = {"vp": sv, "ins": ins}
	else:
		var existing_vp := scr[kind].vp as SubViewport
		if existing_vp.size != px:
			existing_vp.size = px
		(scr[kind].ins as Control).set("airbus", is_airbus)
	return scr[kind].vp as SubViewport

# Привязывает показания к конкретной физической поверхности LCD внутри исходной GLB.
# UV-остров экрана нормализуется до 0..1, чтобы viewport занимал всю матрицу дисплея.
func _bind_model_display(m: Node3D, node_name: String, kind: String, px: Vector2i, clickable := false, allow_main_panel := false, allow_first_surface := false, is_airbus_screen := false, flip_v := false, flip_h := false) -> bool:
	# GLB display references use dotted NodePaths (for example pfd1.screen); keep this resolver
	# shared by the A320neo cockpit build and the mobile LCD binding path.
	# find_child() treats that string as one literal name, so resolve the path first.
	var display_node: Node = m.get_node_or_null(NodePath(node_name))
	if display_node == null:
		display_node = m.find_child(node_name, true, false)
	var mi := display_node as MeshInstance3D
	if mi == null or mi.mesh == null:
		push_warning("Cockpit display node not found: " + node_name)
		return false
	if not (mi.mesh is ArrayMesh):
		push_warning("Cockpit display is not an ArrayMesh: " + node_name)
		return false
	var surface_index := -1
	# Prefer the named LCD material, but only when that surface has real UVs.
	# Some GLB imports split one display into multiple surfaces; selecting surface 0 blindly
	# can bind the viewport to a non-UV trim surface and leave the LCD black.
	for si in range(mi.mesh.get_surface_count()):
		var source := mi.get_active_material(si)
		var material_name := str(source.resource_name).to_lower() if source != null else ""
		var candidate_arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(si)
		var candidate_uv: Variant = candidate_arrays[Mesh.ARRAY_TEX_UV] if candidate_arrays.size() > Mesh.ARRAY_TEX_UV else null
		var candidate_has_uv := candidate_uv is PackedVector2Array and not (candidate_uv as PackedVector2Array).is_empty()
		var named_display := material_name.contains("main_display") or material_name.contains("side_display") or (allow_main_panel and material_name == "main_panel")
		if named_display and candidate_has_uv:
			surface_index = si
			break
	# A320neo screen nodes already identify the LCD mesh; accept its first UV-bearing surface
	# even if the importer renamed the source material.
	if surface_index < 0 and allow_first_surface:
		for si in range(mi.mesh.get_surface_count()):
			var candidate_arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(si)
			var candidate_uv: Variant = candidate_arrays[Mesh.ARRAY_TEX_UV] if candidate_arrays.size() > Mesh.ARRAY_TEX_UV else null
			if candidate_uv is PackedVector2Array and not (candidate_uv as PackedVector2Array).is_empty():
				surface_index = si
				break
	if surface_index < 0:
		push_warning("Cockpit display has no UV-bearing LCD surface: " + node_name)
		return false
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(surface_index)
	var uv_data: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if uv_data.is_empty():
		push_warning("Cockpit display UV data missing: " + node_name)
		return false
	var uv_min := Vector2(INF, INF)
	var uv_max := Vector2(-INF, -INF)
	for uv in uv_data:
		uv_min.x = minf(uv_min.x, uv.x); uv_min.y = minf(uv_min.y, uv.y)
		uv_max.x = maxf(uv_max.x, uv.x); uv_max.y = maxf(uv_max.y, uv.y)
	var uv_size := uv_max - uv_min
	if uv_size.x < 0.0001 or uv_size.y < 0.0001:
		push_warning("Cockpit display UV range invalid: " + node_name)
		return false
	# LCD meshes must survive the later Batch.merge pass as independent display surfaces.
	# Group membership makes batch.gd treat this MeshInstance as a pinned anchor.
	if not mi.is_in_group("cockpit_display_surface"):
		mi.add_to_group("cockpit_display_surface")
	var screen := _screen_view(kind, px, allow_main_panel or is_airbus_screen)
	var source := mi.get_active_material(surface_index)
	var mat := source.duplicate() as StandardMaterial3D if source is StandardMaterial3D else StandardMaterial3D.new()
	mat.uv1_scale = Vector3((-1.0 if flip_h else 1.0) / uv_size.x, (-1.0 if flip_v else 1.0) / uv_size.y, 1.0)
	mat.uv1_offset = Vector3((uv_max.x if flip_h else -uv_min.x) / uv_size.x, (uv_max.y if flip_v else -uv_min.y) / uv_size.y, 0.0)
	mat.albedo_texture = screen.get_texture()
	mat.albedo_color = Color.WHITE
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.emission_enabled = true
	mat.emission = Color(0.72, 0.82, 1.0)
	mat.emission_texture = screen.get_texture()
	mat.emission_energy_multiplier = 0.42
	mi.set_surface_override_material(surface_index, mat)
	if clickable:
		var a := mi.mesh.get_aabb()
		_item(mi, "scr", "ndrange", a.size * 0.5, a.get_center())
	return true

func _pilots_glb() -> void:
	for i in range(2):
		var pm: Node3D = (load("res://assets/people/readyplayer.me.glb") as PackedScene).instantiate()
		var sc := 0.95
		pm.scale = Vector3(sc, sc, sc); pm.rotation.y = PI
		pm.position = Vector3((-1.0 if i == 0 else 1.0) * SEAT_X, EYE_Y - 0.92 - 0.55 + 0.09, 0.12)
		root.add_child(pm); _dress(pm, i); pilots.append(pm)

# ---------- сборка ----------
func _build() -> void:
	if glb:
		_build_glb()
		_apply_cockpit_palette(root, cur_pid)
		_cockpit_surface_finish(root)
		return
	var ab := style == "airbus"
	var dk := Color(0.17, 0.19, 0.23) if ab else Color(0.13, 0.14, 0.16); var md := Color(0.3, 0.32, 0.36) if ab else Color(0.24, 0.25, 0.28); var wall := Color(0.55, 0.56, 0.6) if ab else Color(0.46, 0.47, 0.5); var ceil_c := Color(0.55, 0.56, 0.58)
	var I := Transform3D.IDENTITY
	# оболочка кабины
	_sb(_xf(Vector3(0, -1.02, 0.0)), Vector3(2.4, 0.04, 2.6), Color(0.14, 0.14, 0.16))                # пол
	_sb(_xf(Vector3(0, 0.82, 0.0)), Vector3(2.4, 0.04, 2.6), ceil_c)                                   # потолок
	_sb(_xf(Vector3(0, -0.1, 1.1)), Vector3(2.4, 1.9, 0.06), wall)                                      # задняя стена
	_sb(_xf(Vector3(0.0, -0.25, 1.065)), Vector3(0.75, 1.5, 0.03), Color(0.32, 0.33, 0.36))           # дверь
	_sb(_xf(Vector3(0.28, -0.3, 1.045)), Vector3(0.04, 0.14, 0.03), Color(0.7, 0.7, 0.72))             # ручка двери
	# Дверная фурнитура: накладка замка, петли и табличка аварийного выхода.
	var door_metal := Color(0.48, 0.51, 0.56)
	var door_dark := Color(0.12, 0.13, 0.15)
	_sb(_xf(Vector3(0.28, -0.3, 1.025)), Vector3(0.095, 0.19, 0.012), door_dark)
	_sb(_xf(Vector3(0.28, -0.3, 1.016)), Vector3(0.075, 0.15, 0.008), door_metal)
	_sb(_xf(Vector3(0.28, -0.3, 1.009)), Vector3(0.012, 0.105, 0.012), door_dark)
	for hy in [-0.78, 0.28]:
		_sb(_xf(Vector3(-0.345, hy, 1.025)), Vector3(0.055, 0.16, 0.012), door_metal)
		_sb(_xf(Vector3(-0.345, hy, 1.015)), Vector3(0.018, 0.13, 0.01), door_dark)
		for sy in [-1.0, 1.0]:
			_sc(_xf(Vector3(-0.345 + sy * 0.014, hy + 0.052, 1.007), Vector3(90, 0, 0)), 0.004, 0.002, Color(0.72, 0.74, 0.78))
	_sb(_xf(Vector3(-0.12, 0.48, 1.024)), Vector3(0.3, 0.075, 0.012), door_dark)
	_sb(_xf(Vector3(-0.12, 0.48, 1.016)), Vector3(0.27, 0.052, 0.006), Color(0.72, 0.42, 0.12))
	_lab(root, "EMERGENCY EXIT", Vector3(-0.25, 0.465, 1.006), 0.009, Color(0.12, 0.08, 0.03))
	for sx in [-1.0, 1.0]:
		_sb(_xf(Vector3(sx * 1.17, -0.62, 0.1)), Vector3(0.06, 0.8, 2.2), wall)                         # боковая стена снизу
		_sb(_xf(Vector3(sx * 1.17, 0.55, 0.1)), Vector3(0.06, 0.55, 2.2), wall)                         # сверху
		_sb(_xf(Vector3(sx * 1.17, 0.0, 1.0)), Vector3(0.06, 0.4, 0.4), wall)                           # за окном
		for zz in [-0.85, -0.2, 0.35]:
			_sb(_xf(Vector3(sx * 1.16, 0.12, zz)), Vector3(0.07, 0.62, 0.05), dk)                       # стойки боковых окон
		_sb(_xf(Vector3(sx * 1.16, 0.43, -0.2)), Vector3(0.07, 0.05, 1.3), dk)
		_sb(_xf(Vector3(sx * 1.1, -0.2, -0.3)), Vector3(0.1, 0.06, 1.3), md)                            # подоконник
		# Внутренние поручни у боковых окон с металлическими опорами.
		var rail_x: float = sx * 1.075
		var rail_dark := Color(0.075, 0.08, 0.09)
		var rail_metal := Color(0.52, 0.55, 0.6)
		_sb(_xf(Vector3(rail_x, 0.12, -0.52)), Vector3(0.022, 0.19, 0.025), rail_dark)
		for ry in [-0.045, 0.275]:
			_sb(_xf(Vector3(rail_x, ry, -0.52)), Vector3(0.065, 0.025, 0.045), rail_metal)
		_sb(_xf(Vector3(rail_x - sx * 0.012, 0.12, -0.52)), Vector3(0.009, 0.145, 0.012), rail_metal)
		# Фиксатор бокового окна и его небольшая маркировочная площадка.
		_sb(_xf(Vector3(sx * 1.065, 0.31, -0.82)), Vector3(0.018, 0.055, 0.09), rail_dark)
		_sb(_xf(Vector3(sx * 1.052, 0.31, -0.82)), Vector3(0.012, 0.012, 0.035), Color(0.72, 0.74, 0.78))
		_sb(_xf(Vector3(sx * 1.045, 0.245, -0.82)), Vector3(0.008, 0.012, 0.065), Color(0.32, 0.34, 0.38))
	# лобовые: стёкла наклонены назад на 15°, нижняя кромка стекла — 1,1 м от пола кабины (пол y=-1.02, кромка y=0.08)
	var rk := 15.0; var tk := tan(deg_to_rad(rk)); var yb := 0.08; var gh := 0.62
	var zr := func(y: float) -> float: return -1.2 + (y - yb) * tk
	_sb(_xf(Vector3(0, yb - 0.13, zr.call(yb - 0.13)), Vector3(rk, 0, 0)), Vector3(2.4, 0.26, 0.06), dk)                 # нижний подоконник
	_sb(_xf(Vector3(0, yb + gh + 0.06, zr.call(yb + gh + 0.06)), Vector3(rk, 0, 0)), Vector3(2.4, 0.12, 0.06), Color(0.3, 0.31, 0.34))   # верхняя балка
	for px in [-1.0, -0.43, 0.0, 0.43, 1.0]:
		_sb(_xf(Vector3(px, yb + gh * 0.5, zr.call(yb + gh * 0.5)), Vector3(rk, 0, 0)), Vector3(0.05 if absf(px) < 0.9 else 0.1, gh, 0.06), dk)
	var gq := MeshInstance3D.new(); var gqm := QuadMesh.new(); gqm.size = Vector2(2.0, gh / cos(deg_to_rad(rk))); gq.mesh = gqm
	var gmt := StandardMaterial3D.new(); gmt.albedo_color = Color(0.6, 0.8, 1.0, 0.06); gmt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gmt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; gmt.cull_mode = BaseMaterial3D.CULL_DISABLED
	gq.material_override = gmt; gq.transform = _xf(Vector3(0, yb + gh * 0.5, zr.call(yb + gh * 0.5) + 0.032), Vector3(rk, 0, 0)); root.add_child(gq)
	# козырёк
	_sb(_xf(Vector3(0, -0.035, -0.98), Vector3(-6, 0, 0)), Vector3(2.3, 0.035, 0.42), Color(0.05, 0.055, 0.06))
	# основная приборная панель
	var pn := _panel(Vector3(0, -0.34, -0.82), Vector3(0, 0.15, 1.0), Vector3(0, 1, -0.15), Vector2(2.3, 0.62), dk)
	_main_panel(pn)
	_glareshield()
	_overhead()
	_pedestal()
	_yokes_seats()
	_side_consoles()
	_lights_in()
	_pilots()

func _display(pn: Node3D, p: Vector2, sz: Vector2, kind: String, px: Vector2i) -> void:
	_sb(pn.transform * _xf(Vector3(p.x, p.y, 0.0)), Vector3(sz.x + 0.016, sz.y + 0.016, 0.006), Color(0.03, 0.03, 0.035))
	if not scr.has(kind):
		var sv := SubViewport.new(); sv.size = px; sv.render_target_update_mode = SubViewport.UPDATE_DISABLED; sv.transparent_bg = false; add_child(sv)
		var ins := Control.new(); ins.set_script(load("res://instr.gd")); ins.set("kind", kind); sv.add_child(ins)
		scr[kind] = {"vp": sv, "ins": ins}
	var qm := QuadMesh.new(); qm.size = sz
	var mi := MeshInstance3D.new(); mi.mesh = qm; mi.position = Vector3(p.x, p.y, 0.0032)
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_texture = (scr[kind].vp as SubViewport).get_texture(); mi.material_override = m
	pn.add_child(mi)
	if kind == "nd": _item(mi, "scr", "ndrange", Vector3(sz.x * 0.5, sz.y * 0.5, 0.01), Vector3.ZERO)

func _main_panel(pn: Node3D) -> void:
	var dk := Color(0.085, 0.09, 0.1)
	_display(pn, Vector2(-0.7, 0.115), Vector2(0.22, 0.22), "pfd", Vector2i(256, 256))
	_display(pn, Vector2(-0.44, 0.115), Vector2(0.22, 0.22), "nd", Vector2i(256, 256))
	_display(pn, Vector2(0.0, 0.17), Vector2(0.19, 0.13), "eng", Vector2i(256, 176))
	_display(pn, Vector2(0.0, -0.025), Vector2(0.17, 0.2), "sys", Vector2i(280, 340))
	_display(pn, Vector2(0.44, 0.115), Vector2(0.22, 0.22), "nd", Vector2i(256, 256))
	_display(pn, Vector2(0.7, 0.115), Vector2(0.22, 0.22), "pfd", Vector2i(256, 256))
	# Защитные рамки основных экранов: металлическая окантовка и угловые винты.
	var display_frames := [
		[Vector2(-0.7, 0.115), Vector2(0.22, 0.22)],
		[Vector2(-0.44, 0.115), Vector2(0.22, 0.22)],
		[Vector2(0.0, 0.17), Vector2(0.19, 0.13)],
		[Vector2(0.0, -0.025), Vector2(0.17, 0.2)],
		[Vector2(0.44, 0.115), Vector2(0.22, 0.22)],
		[Vector2(0.7, 0.115), Vector2(0.22, 0.22)]
	]
	var frame_col := Color(0.38, 0.41, 0.46)
	for display in display_frames:
		var center: Vector2 = display[0]
		var dims: Vector2 = display[1]
		var hx := dims.x * 0.5 + 0.005
		var hy := dims.y * 0.5 + 0.005
		for side in [-1.0, 1.0]:
			_sb(pn.transform * _xf(Vector3(center.x + side * hx, center.y, 0.004)), Vector3(0.0035, dims.y + 0.014, 0.003), frame_col)
			_sb(pn.transform * _xf(Vector3(center.x, center.y + side * hy, 0.004)), Vector3(dims.x + 0.014, 0.0035, 0.003), frame_col)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				_sc(pn.transform * _xf(Vector3(center.x + sx * hx, center.y + sy * hy, 0.006), Vector3(90, 0, 0)), 0.0022, 0.0014, Color(0.7, 0.72, 0.76))
	# ряды кнопок под дисплеями (DSPL, MENU, CTR, TFC, WXR, STA, WPT, ARPT, DATA, POS)
	var nd_l := ["WXR", "STA", "WPT", "ARPT", "DATA", "POS", "TFC", "CTR"]
	for side in [-1.0, 1.0]:
		for i in range(8):
			var x: float = side * (0.31 + i * 0.0 ) + (-0.034 * 3.5 + i * 0.034) * 1.0 if false else side * 0.44 + (-0.119 + i * 0.034)
			_push(pn, Vector3(x, -0.0, 0.0), Vector2(0.024, 0.014), Color(0.3, 0.32, 0.36), "", nd_l[i])
		# автомат/сигнальные кнопки под PFD
		for i in range(6):
			var x2: float = side * 0.7 + (-0.085 + i * 0.034)
			_push(pn, Vector3(x2, -0.0, 0.0), Vector2(0.024, 0.014), Color(0.3, 0.32, 0.36), "", ["SPD", "ALT", "FPV", "MTRS", "BARO", "RST"][i])
	# шасси, автоторможение, закрылки-индикаторы
	var gl := _panel_sub(pn, Vector3(0.245, -0.075, 0.0))
	gear_lever = _gear_lever(pn, Vector3(0.245, -0.12, 0.0))
	for i in range(3):
		var lm := StandardMaterial3D.new(); lm.albedo_color = Color(0.1, 0.5, 0.15); lm.emission_enabled = true; lm.emission = Color(0.1, 1.0, 0.25); lm.emission_energy_multiplier = 1.4
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.016, 0.016, 0.006); mi.mesh = bm; mi.material_override = lm; mi.position = Vector3(0.214 + i * 0.03, -0.205, 0.003); pn.add_child(mi)
		(mcp as Dictionary).get_or_add("gl", []).append(lm)
	_lab(pn, "GEAR", Vector3(0.245, -0.052, 0), 0.007)
	_hint(pn, "ШАССИ", Vector3(0.245, 0.0, 0.07))
	_hint(pn, "АВТОТОРМОЗ", Vector3(-0.245, -0.04, 0.07))
	var ab := _knob(pn, Vector3(-0.245, -0.12, 0.0), "AUTO BRAKE", 6, "abrk", 0.018, 1)
	ab["lab"] = true; mcp["abrk"] = ab
	for i in range(6): _lab(pn, ["RTO", "OFF", "1", "2", "3", "MAX"][i], Vector3(-0.245 + (i - 2.5) * 0.017, -0.07, 0), 0.005, Color(0.7, 0.75, 0.8))
	# нижний ряд мелких кнопок и тумблеров по панели
	var bl := ["FUEL", "HYD", "ELEC", "DOOR", "ENG", "FLT", "AIR", "PRESS", "ADIRU", "FMC"]
	for side in [-1.0, 1.0]:
		for i in range(10): _push(pn, Vector3(side * 0.69 + (-0.153 + i * 0.034), -0.205, 0.0), Vector2(0.024, 0.014), Color(0.22, 0.24, 0.28), "", bl[i])
	for i in range(6): _tog(pn, Vector3(-0.1 + i * 0.04, -0.255, 0.0), ["L", "R", "ALT", "TEST", "RESET", "OVRD"][i])
	# резервные приборы (маленькие круглые)
	for i in range(3):
		_sc(pn.transform * _xf(Vector3(-0.1 + i * 0.1, -0.12, 0.003), Vector3(90, 0, 0)), 0.03, 0.005, Color(0.01, 0.015, 0.02))
		_sc(pn.transform * _xf(Vector3(-0.1 + i * 0.1, -0.12, 0.0055), Vector3(90, 0, 0)), 0.024, 0.004, [Color(0.15, 0.3, 0.55), Color(0.1, 0.2, 0.15), Color(0.2, 0.2, 0.22)][i])
	_lab(pn, "ISFD", Vector3(-0.1, -0.16, 0), 0.006)
	# часы
	_lab(pn, "UTC", Vector3(-0.97, 0.2, 0), 0.01, Color(1, 0.8, 0.3)); mcp["clk"] = _lab(pn, "12:00", Vector3(-0.97, 0.175, 0), 0.016, Color(1, 0.8, 0.3))
	# сигнальные лампы пожара/предупреждений слева и справа
	for side in [-1.0, 1.0]:
		var wn := _push(pn, Vector3(side * 1.0, 0.12, 0.0), Vector2(0.05, 0.05), Color(0.5, 0.05, 0.04), "", "FIRE", Color(1, 0.15, 0.1))
		var cn := _push(pn, Vector3(side * 1.0, 0.04, 0.0), Vector2(0.05, 0.05), Color(0.5, 0.35, 0.02), "", "CAUT", Color(1, 0.7, 0.1))
		wn["lit_on"] = false; cn["lit_on"] = false

func _panel_sub(pn: Node3D, p: Vector3) -> Node3D:
	_sb(pn.transform * _xf(p), Vector3(0.12, 0.02, 0.004), Color(0.04, 0.04, 0.045)); return pn

func _gear_lever(pn: Node3D, p: Vector3) -> Node3D:
	_sb(pn.transform * _xf(p + Vector3(0, 0, 0.001)), Vector3(0.05, 0.1, 0.004), Color(0.03, 0.03, 0.035))   # направляющая
	var pv := Node3D.new(); pv.position = p + Vector3(0, 0, 0.004); pn.add_child(pv)
	var cm := CylinderMesh.new(); cm.top_radius = 0.0035; cm.bottom_radius = 0.0035; cm.height = 0.05; cm.radial_segments = 6
	var st := MeshInstance3D.new(); st.mesh = cm; st.material_override = _mat(Color(0.75, 0.76, 0.8)); st.rotation_degrees = Vector3(90, 0, 0); st.position = Vector3(0, 0, 0.026); pv.add_child(st)
	var wm := CylinderMesh.new(); wm.top_radius = 0.017; wm.bottom_radius = 0.017; wm.height = 0.016; wm.radial_segments = 14
	var kn := MeshInstance3D.new(); kn.mesh = wm; kn.material_override = _mat(Color(0.05, 0.05, 0.06)); kn.rotation_degrees = Vector3(90, 0, 0); kn.position = Vector3(0, 0, 0.056); pv.add_child(kn)
	var it := _item(pv, "lever", "gear", Vector3(0.028, 0.03, 0.03), Vector3(0, 0, 0.04)); it["kk"] = "gear"
	return pv

func _glareshield() -> void:
	var gs := _panel(Vector3(0, -0.03, -0.92), Vector3(0, 0.88, 0.48), Vector3(0, 0.48, -0.88), Vector2(0.9, 0.125), Color(0.06, 0.065, 0.07))
	_lab(gs, "FCU" if style == "airbus" else "MCP", Vector3(-0.44, 0.052, 0), 0.008, Color(0.9, 0.9, 0.95))
	# дисплеи MCP
	var vals := [["SPD", -0.30], ["HDG", -0.1], ["ALT", 0.12], ["V/S", 0.31]]
	for v in vals:
		var screen_x := float(v[1])
		_sb(gs.transform * _xf(Vector3(screen_x, 0.036, 0.0)), Vector3(0.1, 0.026, 0.004), Color(0.0, 0.0, 0.0))
		# Тонкая металлическая окантовка каждого окна FCU/MCP.
		var screen_edge := Color(0.48, 0.51, 0.56)
		for side in [-1.0, 1.0]:
			_sb(gs.transform * _xf(Vector3(screen_x + side * 0.052, 0.036, 0.003)), Vector3(0.003, 0.03, 0.003), screen_edge)
			_sb(gs.transform * _xf(Vector3(screen_x, 0.036 + side * 0.015, 0.003)), Vector3(0.106, 0.003, 0.003), screen_edge)
		for side in [-1.0, 1.0]:
			_sc(gs.transform * _xf(Vector3(screen_x + side * 0.048, 0.036 + side * 0.011, 0.005), Vector3(90, 0, 0)), 0.0018, 0.0012, Color(0.72, 0.74, 0.78))
		mcp[str(v[0])] = _lab(gs, "---", Vector3(screen_x - 0.04, 0.036 + 0.0105, 0.0), 0.017, Color(1.0, 0.6, 0.15))
		_lab(gs, str(v[0]), Vector3(screen_x - 0.045, 0.057, 0), 0.0055, Color(0.8, 0.8, 0.85))
	_hint(gs, "АВТОПИЛОТ", Vector3(0.42, 0.1, 0.05)); _hint(gs, "АВТОТЯГА", Vector3(-0.43, 0.1, 0.05)); _hint(gs, "ВЫСОТА ▲▼", Vector3(0.135, -0.075, 0.05)); _hint(gs, "ПОСАДКА", Vector3(-0.046, -0.06, 0.05)); _hint(gs, "НАВИГАЦИЯ", Vector3(0.328, -0.06, 0.05))
	# ручки
	_knob(gs, Vector3(-0.30, 0.0, 0), "", 8, "", 0.016); _knob(gs, Vector3(-0.1, 0.0, 0), "", 8, "", 0.016); _knob(gs, Vector3(0.12, 0.0, 0), "", 8, "", 0.016); _knob(gs, Vector3(0.31, 0.0, 0), "", 8, "", 0.016)
	_push(gs, Vector3(0.12, -0.036, 0), Vector2(0.024, 0.014), Color(0.3, 0.32, 0.36), "altu", "▲")
	_push(gs, Vector3(0.15, -0.036, 0), Vector2(0.024, 0.014), Color(0.3, 0.32, 0.36), "altd", "▼")
	# кнопки режимов
	var mode_l := [["N1", ""], ["SPD", ""], ["LVL CHG", ""], ["HDG SEL", ""], ["APP", "appr"], ["ALT HLD", ""], ["V/S", ""], ["VNAV", ""], ["LNAV", "nav"], ["VOR LOC", ""]]
	for i in range(mode_l.size()):
		var x: float = -0.42 + i * 0.0935
		var it := _push(gs, Vector3(x, 0.0, 0), Vector2(0.034, 0.016), Color(0.22, 0.23, 0.26), str(mode_l[i][1]), str(mode_l[i][0]), Color(0.3, 1.0, 0.4))
		it["hot"] = i
	_tog(gs, Vector3(-0.43, 0.036, 0), "A/T", "at", true, Color(0.85, 0.85, 0.88), true)
	_tog(gs, Vector3(-0.395, 0.036, 0), "F/D", "fd", true, Color(0.85, 0.85, 0.88), true)
	_push(gs, Vector3(0.40, 0.034, 0), Vector2(0.036, 0.02), Color(0.2, 0.25, 0.3), "ap", "CMD A", Color(0.3, 1, 0.4))
	_push(gs, Vector3(0.40, -0.012, 0), Vector2(0.036, 0.02), Color(0.2, 0.25, 0.3), "ap", "CMD B", Color(0.3, 1, 0.4))
	_push(gs, Vector3(0.44, 0.034, 0), Vector2(0.036, 0.02), Color(0.25, 0.25, 0.28), "", "CWS A")
	_push(gs, Vector3(0.44, -0.012, 0), Vector2(0.036, 0.02), Color(0.25, 0.25, 0.28), "", "CWS B")
	_push(gs, Vector3(-0.43, -0.032, 0), Vector2(0.04, 0.014), Color(0.3, 0.1, 0.1), "ap", "DISENGAGE")
	# мастер-лампы по краям козырька
	for side in [-1.0, 1.0]:
		var g2 := _panel(Vector3(side * 0.68, -0.03, -0.92), Vector3(0, 0.88, 0.48), Vector3(0, 0.48, -0.88), Vector2(0.34, 0.125), Color(0.06, 0.065, 0.07))
		var mw := _push(g2, Vector3(-0.1 * side, 0.02, 0), Vector2(0.05, 0.04), Color(0.45, 0.04, 0.03), "", "WARNING", Color(1, 0.15, 0.1))
		var mc := _push(g2, Vector3(0.0, 0.02, 0), Vector2(0.05, 0.04), Color(0.45, 0.33, 0.02), "", "CAUTION", Color(1, 0.7, 0.1))
		mw["flash"] = true; mc["flash"] = true
		for i in range(6):
			_push(g2, Vector3(-0.12 + i * 0.045, -0.04, 0), Vector2(0.032, 0.016), Color(0.18, 0.2, 0.23), "", ["FLT", "FUEL", "ELEC", "APU", "OVHT", "ANTI"][i], Color(1, 0.7, 0.1))
	for i in range(6): _lab(gs, "", Vector3.ZERO, 0.001)

func _overhead() -> void:
	var up := Vector3(0, -0.664, -0.748)
	# Тёмная многосекционная потолочная панель: матовый графит, холодная окантовка
	# и аккуратные светлые названия функциональных групп.
	var ov := _panel(Vector3(0, 0.66, -0.56), Vector3(0, -0.748, 0.664), up, Vector2(1.5, 0.86), Color(0.065, 0.078, 0.10))
	var trim := Color(0.38, 0.47, 0.58)
	for edge_y in [-0.425, 0.425]:
		_sb(ov.transform * _xf(Vector3(0, edge_y, 0.006)), Vector3(1.47, 0.006, 0.004), trim)
	for edge_x in [-0.745, 0.745]:
		_sb(ov.transform * _xf(Vector3(edge_x, 0, 0.006)), Vector3(0.006, 0.84, 0.004), trim)
	# Тонкая голубая линия подчёркивает границу между панелью и потолком.
	_sb(ov.transform * _xf(Vector3(0, 0.414, 0.008)), Vector3(1.43, 0.0025, 0.002), Color(0.22, 0.48, 0.68))
	# x в локали панели зеркален: мировой +x = локальный -x. Секции раскладываем как видит пилот.
	var sec := func(title: String, c: Vector2, sz: Vector2) -> void:
		var cx := -c.x
		var section_color := Color(0.105, 0.125, 0.16)
		var section_trim := Color(0.32, 0.40, 0.50)
		_sb(ov.transform * _xf(Vector3(cx, c.y, 0.001)), Vector3(sz.x, sz.y, 0.004), section_color)
		# Тонкие металлические края каждой группы — визуально отделяют системы друг от друга.
		for edge_y in [-1.0, 1.0]:
			_sb(ov.transform * _xf(Vector3(cx, c.y + edge_y * (sz.y * 0.5 - 0.002), 0.004)), Vector3(sz.x - 0.006, 0.002, 0.002), section_trim)
		for edge_x in [-1.0, 1.0]:
			_sb(ov.transform * _xf(Vector3(cx + edge_x * (sz.x * 0.5 - 0.002), c.y, 0.004)), Vector3(0.002, sz.y - 0.006, 0.002), section_trim)
		# Заголовок — на отдельной тёмной полосе, как на настоящем overhead-пульте.
		var title_y := c.y + sz.y * 0.5 - 0.014
		_sb(ov.transform * _xf(Vector3(cx, title_y, 0.005)), Vector3(sz.x - 0.012, 0.018, 0.002), Color(0.045, 0.07, 0.10))
		_lab(ov, title, Vector3(cx - sz.x * 0.5 + 0.01, title_y - 0.004, 0.006), 0.0075, Color(0.58, 0.82, 0.98))
	# --- левый блок: FLT CONTROL, FUEL, ELEC, HYD (x от -0.72 до -0.3)
	sec.call("FLIGHT CONTROL", Vector2(-0.6, 0.35), Vector2(0.28, 0.12))
	for i in range(4): _push(ov, Vector3(-(-0.7 + i * 0.07), 0.345, 0), Vector2(0.04, 0.024), Color(0.22, 0.24, 0.27), "", ["FLT A", "FLT B", "SPLR A", "SPLR B"][i], Color(0.3, 0.9, 1))
	_tog(ov, Vector3(0.62, 0.3, 0), "YAW DAMP", "", true)
	sec.call("FUEL", Vector2(-0.58, 0.18), Vector2(0.34, 0.16))
	var fuel_actions := ["fuel_pump_l_fwd", "fuel_pump_l_aft", "fuel_pump_r_fwd", "fuel_pump_r_aft", "fuel_center_l", "fuel_center_r"]
	for i in range(6):
		_tog(ov, Vector3(-(-0.7 + i * 0.05), 0.2, 0), ["L FWD", "L AFT", "R FWD", "R AFT", "CTR L", "CTR R"][i], fuel_actions[i], true)
	_tog(ov, Vector3(0.52, 0.14, 0), "X-FEED", "xfeed", false)
	_tog(ov, Vector3(0.58, 0.14, 0), "FUEL TEST", "", false)
	sec.call("ELECTRICAL", Vector2(-0.6, 0.0), Vector2(0.32, 0.2))
	_tog(ov, Vector3(0.72, -0.04, 0), "BAT", "battery", true)
	_tog(ov, Vector3(0.664, -0.04, 0), "GEN 1", "engine_gen_1", false)
	_tog(ov, Vector3(0.608, -0.04, 0), "GEN 2", "engine_gen_2", false)
	_tog(ov, Vector3(0.552, -0.04, 0), "APU GEN", "apu_gen", false)
	_tog(ov, Vector3(0.496, -0.04, 0), "AVIONICS", "avionics", true)
	_knob(ov, Vector3(0.72, 0.03, 0), "AC", 5, "", 0.012, 2); _knob(ov, Vector3(0.64, 0.03, 0), "DC", 5, "", 0.012, 2); _knob(ov, Vector3(0.56, 0.03, 0), "STBY", 3, "", 0.012, 1)
	for i in range(4): _push(ov, Vector3(0.72 - i * 0.056, -0.09, 0), Vector2(0.034, 0.02), Color(0.22, 0.24, 0.27), "", ["BUS 1", "BUS 2", "TR1", "TR2"][i], Color(1, 0.7, 0.1))
	sec.call("HYDRAULICS", Vector2(-0.6, -0.2), Vector2(0.32, 0.16))
	_tog(ov, Vector3(0.72, -0.19, 0), "GREEN PUMP", "hyd_green", true)
	_tog(ov, Vector3(0.62, -0.19, 0), "YELLOW PUMP", "hyd_yellow", true)
	_tog(ov, Vector3(0.52, -0.19, 0), "BLUE ELEC", "hyd_blue", false)
	_tog(ov, Vector3(0.42, -0.19, 0), "PTU", "hyd_ptu", true)
	sec.call("AIR COND / BLEED", Vector2(-0.6, -0.36), Vector2(0.34, 0.14))
	var air_actions := ["pack_1", "pack_2", "bleed_1", "bleed_2", "apu_bleed"]
	for i in range(5):
		_tog(ov, Vector3(0.74 - i * 0.065, -0.35, 0), ["L PACK", "R PACK", "BLD 1", "BLD 2", "APU BLD"][i], air_actions[i], i < 4)
	# --- центральный блок: двигатели, APU, IRS, ANTI-ICE
	sec.call("ENGINE START", Vector2(0.0, 0.33), Vector2(0.4, 0.15))
	_knob(ov, Vector3(0.1, 0.34, 0), "START 1", 4, "start", 0.016, 1); _knob(ov, Vector3(-0.1, 0.34, 0), "START 2", 4, "start", 0.016, 1)
	_knob(ov, Vector3(0.0, 0.34, 0), "IGN", 3, "", 0.012, 1)
	_push(ov, Vector3(0.27, 0.33, 0), Vector2(0.06, 0.06), Color(0.9, 0.06, 0.04), "ext", "ENG 1 FIRE", Color(1.0, 0.2, 0.1)); _push(ov, Vector3(-0.27, 0.33, 0), Vector2(0.06, 0.06), Color(0.9, 0.06, 0.04), "ext", "ENG 2 FIRE", Color(1.0, 0.2, 0.1))
	_tog(ov, Vector3(0.16, 0.32, 0), "L EEC", "", true); _tog(ov, Vector3(-0.16, 0.32, 0), "R EEC", "", true)
	sec.call("ANTI-ICE", Vector2(0.0, 0.17), Vector2(0.4, 0.12))
	var anti_actions := ["anti_engine_1", "anti_engine_2", "anti_wing", "anti_probe", "anti_probe", "window_heat"]
	for i in range(6):
		_tog(ov, Vector3(0.16 - i * 0.064, 0.15, 0), ["ENG 1", "ENG 2", "WING", "PROBE A", "PROBE B", "WSHLD"][i], anti_actions[i], false)
	sec.call("APU", Vector2(0.0, 0.02), Vector2(0.4, 0.12))
	_tog(ov, Vector3(0.08, 0.02, 0), "APU", "apu", false); _tog(ov, Vector3(-0.02, 0.02, 0), "MAINT", "", false)
	_push(ov, Vector3(-0.1, 0.02, 0), Vector2(0.044, 0.026), Color(0.3, 0.1, 0.1), "", "APU FIRE", Color(1, 0.15, 0.1)); _push(ov, Vector3(0.16, 0.02, 0), Vector2(0.036, 0.026), Color(0.22, 0.24, 0.27), "", "LOW OIL", Color(1, 0.7, 0.1))
	sec.call("IRS / NAV", Vector2(0.0, -0.13), Vector2(0.4, 0.14))
	_knob(ov, Vector3(0.12, -0.13, 0), "IRS L", 4, "", 0.014, 2); _knob(ov, Vector3(-0.12, -0.13, 0), "IRS R", 4, "", 0.014, 2)
	for i in range(4): _push(ov, Vector3(0.04 - i * 0.027, -0.12, 0), Vector2(0.022, 0.018), Color(0.22, 0.24, 0.27), "", ["ALIGN", "ON DC", "FAULT", "DC FAIL"][i], Color(1, 0.7, 0.1))
	_knob(ov, Vector3(0.16, -0.17, 0), "DSPL", 3, "", 0.01, 1); _knob(ov, Vector3(-0.16, -0.17, 0), "SRC", 3, "", 0.01, 1)
	sec.call("FIRE PROTECTION", Vector2(0.0, -0.3), Vector2(0.4, 0.16))
	for i in range(3):
		var fp := _push(ov, Vector3(0.12 - i * 0.12, -0.29, 0), Vector2(0.05, 0.05), Color(0.5, 0.06, 0.05), "", ["ENG 1", "APU", "ENG 2"][i], Color(1, 0.12, 0.08))
		fp["lit_on"] = false
	for i in range(4): _push(ov, Vector3(0.14 - i * 0.09, -0.36, 0), Vector2(0.034, 0.016), Color(0.22, 0.24, 0.27), "", ["TEST", "LOOP A", "LOOP B", "EXT"][i], Color(0.3, 1, 0.5))
	# --- правый блок: LIGHTS, SIGNS, WINDOW HEAT, WIPERS
	sec.call("EXTERIOR LIGHTS", Vector2(0.6, 0.3), Vector2(0.36, 0.22))
	var ex := [["LAND L", "land", true], ["LAND R", "land", true], ["RWY L", "", false], ["RWY R", "", false], ["TAXI", "", false], ["STROBE", "strobe", true], ["POSITION", "nav", true], ["BEACON", "beacon", true], ["LOGO", "", false], ["WING", "", false]]
	for i in range(ex.size()):
		var col := i % 5; var row := i / 5
		var tg := _tog(ov, Vector3(-(0.43 + col * 0.07), 0.34 - row * 0.09, 0), str(ex[i][0]), "light:" + str(ex[i][1]) if str(ex[i][1]) != "" else "", bool(ex[i][2]), Color(0.82, 0.83, 0.86), false)
		tg["lkind"] = str(ex[i][1])
	sec.call("PASSENGER SIGNS", Vector2(0.6, 0.12), Vector2(0.36, 0.1))
	_knob(ov, Vector3(-0.46, 0.12, 0), "SEAT BELTS", 3, "seatbelt", 0.014, 1); _knob(ov, Vector3(-0.58, 0.12, 0), "NO SMOKING", 3, "", 0.014, 1); _tog(ov, Vector3(-0.7, 0.12, 0), "EMER EXIT", "", false)
	sec.call("PANEL LIGHTS", Vector2(0.6, -0.02), Vector2(0.36, 0.14))
	for i in range(6): _knob(ov, Vector3(-(0.46 + i * 0.06), -0.02, 0), ["PANEL", "FLOOD", "DOME", "MAP", "STORM", "DIM"][i], 5, "", 0.012, 3)
	sec.call("WINDOW HEAT / WIPERS", Vector2(0.6, -0.18), Vector2(0.36, 0.14))
	for i in range(4): _push(ov, Vector3(-(0.45 + i * 0.05), -0.17, 0), Vector2(0.034, 0.024), Color(0.22, 0.24, 0.27), "", ["L SIDE", "L FWD", "R FWD", "R SIDE"][i], Color(0.3, 1, 0.5), true)
	_knob(ov, Vector3(-0.7, -0.17, 0), "WIPER L", 4, "", 0.014, 0); _knob(ov, Vector3(-0.76, -0.17, 0), "WIPER R", 4, "", 0.014, 0)
	sec.call("PRESSURIZATION", Vector2(0.6, -0.34), Vector2(0.36, 0.14))
	_push(ov, Vector3(-0.46, -0.34, 0), Vector2(0.034, 0.022), Color(0.22, 0.24, 0.27), "press_alt_down", "CAB −")
	_push(ov, Vector3(-0.54, -0.34, 0), Vector2(0.034, 0.022), Color(0.22, 0.24, 0.27), "press_alt_up", "CAB +")
	_push(ov, Vector3(-0.62, -0.34, 0), Vector2(0.034, 0.022), Color(0.22, 0.24, 0.27), "press_land_down", "LDG −")
	_push(ov, Vector3(-0.68, -0.34, 0), Vector2(0.034, 0.022), Color(0.22, 0.24, 0.27), "press_land_up", "LDG +")
	_tog(ov, Vector3(-0.74, -0.34, 0), "AUTO", "press_auto", true)
	_tog(ov, Vector3(-0.8, -0.34, 0), "OUTFLOW", "outflow", false)
	_tog(ov, Vector3(-0.86, -0.34, 0), "PAX OXY", "cabin_oxy", true)
	_lab(ov, "OVERHEAD", Vector3(-0.0, -0.405, 0), 0.01, Color(0.6, 0.62, 0.66))
func _pedestal() -> void:
	var dk := Color(0.1, 0.105, 0.115); var md := Color(0.2, 0.21, 0.23)
	_sb(_xf(Vector3(0, -0.8, 0.0)), Vector3(0.36, 0.5, 1.4), dk)
	var top := _panel(Vector3(0, -0.545, 0.1), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector2(0.34, 0.7), md)   # верхняя плоскость
	# рычаги тяги
	for i in range(2):
		var pv := Node3D.new(); pv.position = Vector3(-0.04 + i * 0.08, 0.0, 0.0); top.add_child(pv)
		var piv := Node3D.new(); piv.position = Vector3(0, -0.0, 0.16); pv.add_child(piv)
		var cm := BoxMesh.new(); cm.size = Vector3(0.016, 0.012, 0.13)
		var arm := MeshInstance3D.new(); arm.mesh = cm; arm.material_override = _mat(Color(0.12, 0.12, 0.13)); arm.position = Vector3(0, 0.0, 0.0); piv.add_child(arm)
		var kn := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.02; sm.height = 0.04; kn.mesh = sm; kn.material_override = _mat(Color(0.06, 0.06, 0.07)); kn.position = Vector3(0, 0.0, -0.07); piv.add_child(kn)
		# Металлическая втулка у основания и фактурные насечки на рукоятке тяги.
		var collar := MeshInstance3D.new(); var collar_mesh := CylinderMesh.new()
		collar_mesh.top_radius = 0.012; collar_mesh.bottom_radius = 0.012; collar_mesh.height = 0.018; collar_mesh.radial_segments = 12
		collar.mesh = collar_mesh; collar.material_override = _mat(Color(0.48, 0.5, 0.54)); collar.position = Vector3(0, 0.0, -0.025); collar.rotation_degrees = Vector3(90, 0, 0); piv.add_child(collar)
		for groove in range(3):
			var grip_line := MeshInstance3D.new(); var line_mesh := BoxMesh.new()
			line_mesh.size = Vector3(0.022, 0.003, 0.003); grip_line.mesh = line_mesh
			grip_line.material_override = _mat(Color(0.28, 0.29, 0.32))
			grip_line.position = Vector3(0, -0.012 + groove * 0.012, -0.07); piv.add_child(grip_line)
		thr_lev.append(piv)
		_item(piv, "lever", "", Vector3(0.03, 0.04, 0.09), Vector3(0, 0, -0.04))
	_push(top, Vector3(-0.04, 0.005, 0.07), Vector2(0.03, 0.02), Color(0.7, 0.7, 0.72), "ga", "TO/GA")
	_push(top, Vector3(0.04, 0.005, 0.07), Vector2(0.03, 0.02), Color(0.7, 0.7, 0.72), "ga", "TO/GA")
	_push(top, Vector3(0.0, 0.005, 0.04), Vector2(0.034, 0.02), Color(0.3, 0.1, 0.1), "rev", "REVERSE")
	_eng_strip(top, Vector3(0.0, 0.004, 0.33), 0.0, 0.8)
	_push(top, Vector3(-0.0, 0.005, 0.01), Vector2(0.034, 0.02), Color(0.3, 0.3, 0.34), "at", "A/T DISC")
	# спойлеры и закрылки (рычаги по бокам)
	spd_lever = _side_lever(top, Vector3(-0.105, 0.0, 0.03), "SPEED BRAKE", Color(0.85, 0.7, 0.1), "")
	flap_lever = _side_lever(top, Vector3(0.105, 0.0, 0.03), "FLAPS", Color(0.1, 0.1, 0.11), "fl")
	# стояночный тормоз
	park_lever = _side_lever(top, Vector3(0.105, 0.0, 0.22), "PARK BRAKE", Color(0.8, 0.12, 0.1), "brake")
	_hint(top, "СТОЯНОЧНЫЙ ТОРМОЗ", Vector3(0.105, 0.12, 0.25)); _hint(top, "ЗАКРЫЛКИ", Vector3(0.105, 0.11, 0.0)); _hint(top, "ТЯГА", Vector3(0.0, 0.1, 0.3)); _hint(top, "РЕВЕРС", Vector3(0.0, 0.07, -0.02))
	# колёса триммера
	for sx in [-1.0, 1.0]:
		var tw := Node3D.new(); tw.position = Vector3(sx * 0.19, 0.0, 0.02); top.add_child(tw)
		var tm := CylinderMesh.new(); tm.top_radius = 0.07; tm.bottom_radius = 0.07; tm.height = 0.02; tm.radial_segments = 20
		var wmi := MeshInstance3D.new(); wmi.mesh = tm; wmi.material_override = _mat(Color(0.08, 0.08, 0.09)); wmi.rotation_degrees = Vector3(0, 0, 90); wmi.position = Vector3(0, -0.01, 0.0); tw.add_child(wmi)
		for k in range(8):
			var ang := TAU * k / 8.0
			_sb(top.transform * _xf(Vector3(sx * 0.19, -0.01 + sin(ang) * 0.07, 0.02 + cos(ang) * 0.07)), Vector3(0.024, 0.006, 0.006), Color(0.9, 0.9, 0.92))
		var ti := _item(tw, "knob", "", Vector3(0.03, 0.07, 0.07), Vector3.ZERO); ti["steps"] = 8; ti["spin"] = true
	# CDU: два блока по 50 клавиш
	var cdu := _panel(Vector3(0, -0.56, -0.36), Vector3(0, 0.55, 0.83), Vector3(0, 0.83, -0.55), Vector2(0.32, 0.26), Color(0.08, 0.08, 0.09))
	for ci in range(2):
		var ox := -0.08 + ci * 0.16 if false else (-0.08 if ci == 0 else 0.08)
		_sb(cdu.transform * _xf(Vector3(ox, 0.07, 0.0)), Vector3(0.12, 0.08, 0.004), Color(0.0, 0.03, 0.0))
		# Тонкая рамка дисплея CDU с угловыми креплениями.
		var bezel := Color(0.43, 0.46, 0.51)
		for edge in [-1.0, 1.0]:
			_sb(cdu.transform * _xf(Vector3(ox + edge * 0.062, 0.07, 0.003)), Vector3(0.004, 0.086, 0.004), bezel)
			_sb(cdu.transform * _xf(Vector3(ox, 0.07 + edge * 0.042, 0.003)), Vector3(0.128, 0.004, 0.004), bezel)
		for fx in [-1.0, 1.0]:
			for fy in [-1.0, 1.0]:
				_sc(cdu.transform * _xf(Vector3(ox + fx * 0.057, 0.07 + fy * 0.036, 0.006), Vector3(90, 0, 0)), 0.0028, 0.0015, Color(0.72, 0.74, 0.78))
		var lt := _lab(cdu, "FMC  %s\nIDENT\nACTIVE NAV DATA" % ["CDU-L", "CDU-R"][ci], Vector3(ox - 0.055, 0.1, 0.0), 0.0075, Color(0.35, 1, 0.5)); mcp["cdu%d" % ci] = lt
		for r in range(6):
			for c in range(5):
				var kk := _push(cdu, Vector3(ox - 0.05 + c * 0.025, 0.0 - r * 0.0215, 0.0), Vector2(0.018, 0.015), Color(0.25, 0.26, 0.29) if (r * 5 + c) % 3 else Color(0.33, 0.34, 0.37), "", "")
				kk["cdu"] = true
		for c in range(4): _push(cdu, Vector3(ox - 0.04 + c * 0.027, -0.13, 0.0), Vector2(0.022, 0.012), Color(0.35, 0.2, 0.1), "", ["EXEC", "DEL", "CLR", "NEXT"][c])
	# радио и связь
	var rp := _panel(Vector3(0, -0.545, 0.55), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector2(0.34, 0.3), md)
	_sb(rp.transform * _xf(Vector3(0, 0.1, 0.0)), Vector3(0.28, 0.04, 0.004), Color(0, 0, 0))
	# Металлическая рамка дисплея радиостанции и винты крепления.
	var radio_edge := Color(0.48, 0.51, 0.56)
	for side in [-1.0, 1.0]:
		_sb(rp.transform * _xf(Vector3(side * 0.143, 0.1, 0.003)), Vector3(0.004, 0.046, 0.004), radio_edge)
		_sb(rp.transform * _xf(Vector3(0, 0.122 * side + 0.1, 0.003)), Vector3(0.29, 0.004, 0.004), radio_edge)
	for side in [-1.0, 1.0]:
		for yy in [0.085, 0.115]:
			_sc(rp.transform * _xf(Vector3(side * 0.136, yy, 0.006), Vector3(90, 0, 0)), 0.0025, 0.0015, Color(0.72, 0.74, 0.78))
	mcp["com"] = _lab(rp, "118.100    121.500", Vector3(-0.065, 0.113, 0), 0.015, Color(1.0, 0.55, 0.15))
	mcp["nav1"] = _lab(rp, "NAV1 108.30 MHz", Vector3(-0.09, 0.087, 0), 0.011, Color(0.35, 1.0, 0.55))
	var ra := _push(rp, Vector3(-0.1, 0.06, 0), Vector2(0.044, 0.022), Color(0.25, 0.3, 0.35), "radio", "RADIO"); ra["lit_on"] = false
	_push(rp, Vector3(0.0, 0.06, 0), Vector2(0.044, 0.022), Color(0.25, 0.3, 0.35), "", "XFER"); _push(rp, Vector3(0.1, 0.06, 0), Vector2(0.044, 0.022), Color(0.25, 0.3, 0.35), "", "TEST")
	_knob(rp, Vector3(-0.1, 0.0, 0), "COM", 4, "", 0.016, 1); _knob(rp, Vector3(0.1, 0.0, 0), "NAV", 4, "", 0.016, 1); _knob(rp, Vector3(0.0, 0.0, 0), "VOL", 5, "", 0.014, 3)
	_push(rp, Vector3(-0.12, -0.105, 0), Vector2(0.048, 0.020), Color(0.25, 0.3, 0.35), "nav1-", "NAV1 −", Color(0.35, 1.0, 0.55))
	_push(rp, Vector3(-0.055, -0.105, 0), Vector2(0.048, 0.020), Color(0.25, 0.3, 0.35), "nav1+", "NAV1 +", Color(0.35, 1.0, 0.55))
	for i in range(8):
		var key_x := -0.115 + i * 0.033
		var ch := _push(rp, Vector3(key_x, -0.06, 0), Vector2(0.024, 0.016), Color(0.25, 0.26, 0.3), "radioch:%d" % i, ["VHF1", "VHF2", "HF", "INT", "CAB", "PA", "NAV", "ADF"][i], Color(0.3, 1, 0.5), i == radio_channel)
		ch["lit_on"] = true
	var xp := _panel(Vector3(0, -0.545, 0.88), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector2(0.34, 0.2), md)
	_sb(xp.transform * _xf(Vector3(0, 0.05, 0.0)), Vector3(0.14, 0.036, 0.004), Color(0, 0, 0))
	# Окантовка окна транспондера и контрастная маркировка блока.
	var xp_edge := Color(0.48, 0.51, 0.56)
	for side in [-1.0, 1.0]:
		_sb(xp.transform * _xf(Vector3(side * 0.073, 0.05, 0.003)), Vector3(0.004, 0.041, 0.004), xp_edge)
		_sb(xp.transform * _xf(Vector3(0, 0.05 + side * 0.02, 0.003)), Vector3(0.15, 0.004, 0.004), xp_edge)
	for side in [-1.0, 1.0]:
		_sc(xp.transform * _xf(Vector3(side * 0.066, 0.05 + side * 0.014, 0.006), Vector3(90, 0, 0)), 0.0024, 0.0015, Color(0.72, 0.74, 0.78))
	_lab(xp, "XPNDR 2000", Vector3(-0.06, 0.06, 0), 0.015, Color(1, 0.55, 0.15))
	for i in range(8): _push(xp, Vector3(-0.115 + i * 0.033, -0.02, 0), Vector2(0.024, 0.016), Color(0.25, 0.26, 0.3), "", str(i))
	_knob(xp, Vector3(-0.12, -0.07, 0), "MODE", 5, "", 0.013, 2); _tog(xp, Vector3(0.0, -0.07, 0), "IDENT", "", false); _tog(xp, Vector3(0.1, -0.07, 0), "TCAS", "", true)

func _side_lever(top: Node3D, p: Vector3, label: String, col: Color, act: String) -> Node3D:
	_sb(top.transform * _xf(p + Vector3(0, 0.0, 0.0)), Vector3(0.03, 0.004, 0.17), Color(0.02, 0.02, 0.025))
	var pv := Node3D.new(); pv.position = p + Vector3(0, 0.0, 0.0); top.add_child(pv)
	var st := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.008, 0.045, 0.008); st.mesh = bm; st.material_override = _mat(Color(0.7, 0.72, 0.76)); st.position = Vector3(0, 0.0225, 0); pv.add_child(st)
	var kn := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(0.026, 0.02, 0.02); kn.mesh = cm; kn.material_override = _mat(col); kn.position = Vector3(0, 0.05, 0); pv.add_child(kn)
	var it := _item(pv, "lever", act, Vector3(0.026, 0.035, 0.02), Vector3(0, 0.04, 0)); it["kk"] = "lev"
	_lab(top, label, p + Vector3(0, 0.0, 0.1), 0.006)
	top.rotation = top.rotation
	return pv

func _yokes_seats() -> void:
	var dk := Color(0.07, 0.07, 0.08); var seatc := Color(0.18, 0.2, 0.26)
	for sgn in [-1.0, 1.0]:
		var x: float = sgn * SEAT_X
		# сиденье
		_sb(_xf(Vector3(x, -0.78, 0.18)), Vector3(0.5, 0.1, 0.5), seatc)
		_sb(_xf(Vector3(x, -0.33, 0.42), Vector3(-6, 0, 0)), Vector3(0.48, 0.75, 0.1), seatc)
		_sb(_xf(Vector3(x, 0.1, 0.45)), Vector3(0.22, 0.2, 0.08), seatc)
		_sb(_xf(Vector3(x + sgn * 0.3, -0.55, 0.15)), Vector3(0.07, 0.04, 0.38), dk)
		_sb(_xf(Vector3(x - sgn * 0.3, -0.55, 0.15)), Vector3(0.07, 0.04, 0.38), dk)
		_sb(_xf(Vector3(x, -0.9, 0.2)), Vector3(0.1, 0.25, 0.1), dk)
		_seat_finish(x, sgn)
		# Педали руля направления: отдельная пара под каждым креслом.
		var pedal_dark := Color(0.075, 0.08, 0.09)
		var pedal_metal := Color(0.34, 0.37, 0.42)
		_sb(_xf(Vector3(x, -0.91, -0.48), Vector3(-12, 0, 0)), Vector3(0.34, 0.035, 0.16), pedal_dark)
		for ps in [-1.0, 1.0]:
			var pc := Vector3(x + ps * 0.105, -0.82, -0.57)
			_sb(_xf(pc, Vector3(-18, 0, 0)), Vector3(0.085, 0.045, 0.19), pedal_metal)
			_sb(_xf(pc + Vector3(0, 0.026, 0.008), Vector3(-18, 0, 0)), Vector3(0.073, 0.012, 0.16), pedal_dark)
			# Рельефные поперечные накладки для сцепления обуви с педалью.
			for groove in range(4):
				_sb(_xf(pc + Vector3(0, 0.034, -0.052 + groove * 0.036), Vector3(-18, 0, 0)), Vector3(0.062, 0.004, 0.006), pedal_metal.lightened(0.12))
			_sb(_xf(pc + Vector3(0, -0.055, 0.055), Vector3(-18, 0, 0)), Vector3(0.018, 0.11, 0.018), pedal_dark)
		if style == "airbus":
			# боковая ручка снаружи от каждого пилота
			var sx: float = sgn * 0.88
			_sb(_xf(Vector3(sx, -0.55, -0.02)), Vector3(0.1, 0.06, 0.2), Color(0.2, 0.21, 0.24))   # подлокотник-площадка
			var y := Node3D.new(); y.position = Vector3(sx, -0.5, -0.02); root.add_child(y)
			var bm := MeshInstance3D.new(); var bb := BoxMesh.new(); bb.size = Vector3(0.05, 0.03, 0.06); bm.mesh = bb; bm.material_override = _mat(dk); y.add_child(bm)
			var hm := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.radius = 0.022; cm.height = 0.16; hm.mesh = cm; hm.material_override = _mat(Color(0.06, 0.06, 0.07)); hm.position = Vector3(0, 0.08, -0.01); hm.rotation_degrees = Vector3(-12, 0, 0); y.add_child(hm)
			var rb := MeshInstance3D.new(); var rbb := BoxMesh.new(); rbb.size = Vector3(0.012, 0.008, 0.012); rb.mesh = rbb; rb.material_override = _mat(Color(0.9, 0.15, 0.1)); rb.position = Vector3(-sgn * 0.02, 0.14, -0.03); y.add_child(rb)
			y.set_meta("ss", true); yokes.append(y)
			continue
		# колонка
		_sb(_xf(Vector3(x, -0.6, -0.55)), Vector3(0.05, 0.38, 0.05), Color(0.12, 0.12, 0.13))
		var y := Node3D.new(); y.position = Vector3(x, -0.38, -0.5); root.add_child(y)
		var tm := TorusMesh.new(); tm.inner_radius = 0.1; tm.outer_radius = 0.118; tm.rings = 18; tm.ring_segments = 8
		var ti := MeshInstance3D.new(); ti.mesh = tm; ti.material_override = _mat(Color(0.06, 0.06, 0.07)); ti.rotation_degrees = Vector3(90, 0, 0); y.add_child(ti)
		var hub := MeshInstance3D.new(); var hm2 := CylinderMesh.new(); hm2.top_radius = 0.035; hm2.bottom_radius = 0.035; hm2.height = 0.06; hub.mesh = hm2; hub.material_override = _mat(dk); hub.rotation_degrees = Vector3(90, 0, 0); y.add_child(hub)
		# Центральная накладка ступицы и металлический обод.
		var badge := MeshInstance3D.new(); var badge_mesh := CylinderMesh.new(); badge_mesh.top_radius = 0.022; badge_mesh.bottom_radius = 0.022; badge_mesh.height = 0.008
		badge.mesh = badge_mesh; badge.material_override = _mat(Color(0.28, 0.31, 0.36)); badge.rotation_degrees = Vector3(90, 0, 0); badge.position = Vector3(0, -0.034, 0); y.add_child(badge)
		for sx2 in [-1.0, 1.0]:
			var gp := MeshInstance3D.new(); var gm := BoxMesh.new(); gm.size = Vector3(0.025, 0.07, 0.03); gp.mesh = gm; gp.material_override = _mat(Color(0.05, 0.05, 0.06)); gp.position = Vector3(sx2 * 0.118, 0.0, 0.0); y.add_child(gp)
			# Небольшие рифлёные накладки на рукоятках для хвата.
			for grip_line in range(3):
				var rib := MeshInstance3D.new(); var rib_mesh := BoxMesh.new(); rib_mesh.size = Vector3(0.027, 0.008, 0.032)
				rib.mesh = rib_mesh; rib.material_override = _mat(Color(0.16, 0.17, 0.19)); rib.position = Vector3(sx2 * 0.118, -0.018 + grip_line * 0.018, 0.017); y.add_child(rib)
			var bt := MeshInstance3D.new(); var bb2 := BoxMesh.new(); bb2.size = Vector3(0.012, 0.012, 0.012); bt.mesh = bb2; bt.material_override = _mat(Color(0.9, 0.9, 0.2)); bt.position = Vector3(sx2 * 0.118, 0.025, 0.02); y.add_child(bt)
		yokes.append(y)

# Небольшие конструктивные детали кресла: окантовка, направляющие и замки ремней.
func _seat_finish(x: float, sgn: float) -> void:
	var seam := Color(0.29, 0.32, 0.39)
	var frame := Color(0.34, 0.37, 0.42)
	var belt := Color(0.11, 0.13, 0.16)
	var buckle := Color(0.72, 0.65, 0.43)
	# Тонкая окантовка подушки и швы по бокам спинки.
	for side in [-1.0, 1.0]:
		_sb(_xf(Vector3(x + side * 0.225, -0.724, 0.18)), Vector3(0.012, 0.008, 0.43), seam)
		_sb(_xf(Vector3(x + side * 0.218, -0.34, 0.363)), Vector3(0.012, 0.52, 0.008), seam)
		# Направляющие и короткие металлические опоры подлокотников.
		_sb(_xf(Vector3(x + side * 0.235, -0.83, 0.18)), Vector3(0.018, 0.025, 0.42), frame)
		_sb(_xf(Vector3(x + side * 0.235, -0.55, 0.18)), Vector3(0.018, 0.018, 0.32), frame)
		# Торцевые заглушки и фиксаторы продольной регулировки кресла.
		for rail_z in [-0.025, 0.385]:
			_sb(_xf(Vector3(x + side * 0.235, -0.812, rail_z)), Vector3(0.026, 0.032, 0.018), Color(0.2, 0.22, 0.25))
			_sc(_xf(Vector3(x + side * 0.235, -0.791, rail_z), Vector3(90, 0, 0)), 0.006, 0.003, Color(0.68, 0.7, 0.73))
		# Короткая шкала положения на полу рядом с направляющей.
		for mark in range(5):
			_sb(_xf(Vector3(x + side * 0.27, -0.846, -0.015 + mark * 0.09)), Vector3(0.003, 0.002, 0.025), Color(0.42, 0.44, 0.48))
	# Две застёжки ремней у передних краёв подушки — не перекрывают фигуру пилота.
	for side in [-1.0, 1.0]:
		var bx: float = x + side * 0.17
		_sb(_xf(Vector3(bx, -0.69, -0.035)), Vector3(0.018, 0.012, 0.16), belt)
		_sb(_xf(Vector3(bx, -0.682, -0.105)), Vector3(0.034, 0.026, 0.012), buckle)
		_sb(_xf(Vector3(bx, -0.682, -0.097)), Vector3(0.012, 0.012, 0.004), Color(0.12, 0.13, 0.15))
	# Регулировочная рукоятка на внешней стороне основания.
	var hx := x + sgn * 0.27
	_sb(_xf(Vector3(hx, -0.79, 0.31)), Vector3(0.035, 0.018, 0.12), frame)
	_sb(_xf(Vector3(hx, -0.765, 0.31)), Vector3(0.012, 0.035, 0.018), Color(0.12, 0.13, 0.15))

func _side_consoles() -> void:
	var dk := Color(0.1, 0.105, 0.115); var md := Color(0.2, 0.21, 0.23)
	for sgn in [-1.0, 1.0]:
		var x: float = sgn * 1.08
		# боковая панель с тиллером и ручками окна
		var sp := _panel(Vector3(x - sgn * 0.01, -0.35, 0.0), Vector3(-sgn, 0.25, 0.1), Vector3(0, 1, 0), Vector2(0.7, 0.3), dk)
		_knob(sp, Vector3(-0.2 * sgn, 0.06, 0), "WINDOW", 3, "", 0.018, 1)
		for i in range(6): _push(sp, Vector3(0.02 + i * 0.045 * sgn, 0.06, 0), Vector2(0.03, 0.02), Color(0.25, 0.26, 0.3), "", ["VENT", "HEAT", "SHADE", "SLIDE", "OXY", "TEST"][i])
		# Подписи к рядам органов управления: отдельные таблички, не перекрывающие кнопки.
		for i in range(6):
			_lab(sp, ["VENT", "HEAT", "SHADE", "SLIDE", "OXY", "TEST"][i], Vector3(0.02 + i * 0.045 * sgn, 0.039, 0.003), 0.0038, Color(0.78, 0.82, 0.88))
		for i in range(5):
			_tog(sp, Vector3(-0.1 + i * 0.05, -0.04, 0), ["MAP", "PA", "INT", "CALL", "ACP"][i], "", i % 2 == 0)
			_lab(sp, ["MAP", "PA", "INT", "CALL", "ACP"][i], Vector3(-0.1 + i * 0.05, -0.073, 0.003), 0.0038, Color(0.78, 0.82, 0.88))
		# Защитная окантовка бокового пульта и утопленные крепёжные винты.
		var trim := Color(0.38, 0.41, 0.46)
		for yy in [-0.145, 0.145]:
			_sb(sp.transform * _xf(Vector3(0, yy, 0.006)), Vector3(0.68, 0.004, 0.004), trim)
		for xx in [-0.345, 0.345]:
			_sb(sp.transform * _xf(Vector3(xx, 0, 0.006)), Vector3(0.004, 0.29, 0.004), trim)
		for xx in [-0.325, 0.325]:
			for yy in [-0.125, 0.125]:
				_sc(sp.transform * _xf(Vector3(xx, yy, 0.009), Vector3(90, 0, 0)), 0.004, 0.0018, Color(0.66, 0.68, 0.72))
				_sb(sp.transform * _xf(Vector3(xx, yy, 0.010)), Vector3(0.0045, 0.0008, 0.0008), Color(0.13, 0.14, 0.16))
		# тиллер
		var tl := _panel(Vector3(x - sgn * 0.12, -0.55, -0.25), Vector3(-sgn * 0.5, 0.7, 0.5), Vector3(0, 1, -0.5), Vector2(0.12, 0.12), md)
		var tk := _knob(tl, Vector3(0, 0.0, 0), "TILLER", 3, "", 0.03, 1)
		# Тактильная шкала вокруг ручки управления носовым колесом.
		var tick_col := Color(0.68, 0.72, 0.78)
		for side in [-1.0, 1.0]:
			_sb(tl.transform * _xf(Vector3(side * 0.047, 0, 0.008)), Vector3(0.0025, 0.018, 0.002), tick_col)
			_sb(tl.transform * _xf(Vector3(0, side * 0.047, 0.008)), Vector3(0.018, 0.0025, 0.002), tick_col)
		_lab(tl, "L", Vector3(-0.047, -0.014, 0.009), 0.004, Color(0.9, 0.82, 0.48))
		_lab(tl, "R", Vector3(0.039, -0.014, 0.009), 0.004, Color(0.9, 0.82, 0.48))
		_item(tl, "scr", "", Vector3(0.001, 0.001, 0.001), Vector3(100, 0, 0))
		# карманы, кружка, наушники
		_sb(_xf(Vector3(x - sgn * 0.06, -0.15, 0.62)), Vector3(0.1, 0.12, 0.3), md)
		_sb(_xf(Vector3(x - sgn * 0.05, -0.4, 0.6), Vector3(0, 0, 0)), Vector3(0.2, 0.3, 0.06), Color(0.14, 0.14, 0.16))
		_sb(_xf(Vector3(sgn * 0.8, -0.65, 0.75)), Vector3(0.28, 0.06, 0.24), Color(0.12, 0.1, 0.08))   # лётная сумка
	# подсветка кнопок разных зон — центральный столб
	_sb(_xf(Vector3(0, -0.62, -1.0)), Vector3(0.2, 0.12, 0.2), Color(0.05, 0.05, 0.055))

func _lights_in() -> void:
	# Три мягких источника: общий тёплый свет сверху и более нейтральная подсветка боковых пультов.
	var positions := [
		[Vector3(0, 0.74, 0.1), Color(1.0, 0.93, 0.82), 3.2],
		[Vector3(-0.5, 0.6, 0.5), Color(0.88, 0.93, 1.0), 2.9],
		[Vector3(0.5, 0.6, 0.5), Color(0.88, 0.93, 1.0), 2.9]
	]
	for data in positions:
		var o := OmniLight3D.new()
		o.position = data[0]
		o.light_color = data[1]
		o.omni_range = float(data[2])
		o.light_energy = 0.5
		o.light_specular = 0.42
		vp.add_child(o)
		amb_lamps.append(o)

func _pilots() -> void:
	for i in range(2):
		var m: Node3D = (load("res://assets/people/readyplayer.me.glb") as PackedScene).instantiate()
		var sc := 0.95
		m.scale = Vector3(sc, sc, sc); m.rotation.y = PI
		m.position = Vector3((-1.0 if i == 0 else 1.0) * SEAT_X, -0.73 - 0.97 * sc + 0.09, 0.12)
		root.add_child(m); _dress(m, i); pilots.append(m)

func _skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n
	for c in n.get_children():
		var r := _skel(c)
		if r != null: return r
	return null

func _g(sk: Skeleton3D, bone: String, rot: Basis, from_rest: bool) -> void:
	var i := sk.find_bone(bone); if i < 0: return
	var par := sk.get_bone_parent(i)
	var pg: Basis = sk.get_bone_global_pose(par).basis if par >= 0 else Basis.IDENTITY
	var want: Basis = rot * sk.get_bone_global_rest(i).basis if from_rest else sk.get_bone_global_rest(i).basis * rot
	if from_rest and bone.ends_with("Leg") and not bone.ends_with("UpLeg"): want = sk.get_bone_global_rest(i).basis
	sk.set_bone_pose_rotation(i, (pg.inverse() * want).get_rotation_quaternion())

func _dress(n: Node, idx: int) -> void:
	# белая рубашка, тёмные брюки, фуражка скрыта; руки вперёд к штурвалу, сидя
	var sk := _skel(n)
	if sk != null:
		for a in [["LeftArm", -1.0], ["RightArm", 1.0]]: _g(sk, str(a[0]), Basis(Vector3(0, 0, 1), float(a[1])), true)
		for l in ["Left", "Right"]:
			_g(sk, l + "UpLeg", Basis(Vector3(1, 0, 0), -PI * 0.5), true)
			_g(sk, l + "Leg", Basis.IDENTITY, true)
		for l in ["Left", "Right"]: _g(sk, l + "ForeArm", Basis(Vector3(1, 0, 0), -0.9), false)
	for mi in _meshes(n):
		var nm := String((mi as Node).name).to_lower()
		# Не скрываем лицо целиком: пилот должен выглядеть как человек, а не как пустая форма.
		for k in ["hair", "cap", "hat"]:
			if nm.contains(k): (mi as MeshInstance3D).visible = false
	_tint(n, idx)

func _tint(n: Node, idx: int) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		match mi.name:
			"Wolf3D_Headwear": mi.visible = false
			"Wolf3D_Beard": mi.visible = idx == 1
			"Wolf3D_Outfit_Top":
				var mt := mi.get_active_material(0).duplicate() as StandardMaterial3D
				mt.albedo_texture = null; mt.albedo_color = Color(0.93, 0.94, 0.96); mi.material_override = mt
			"Wolf3D_Outfit_Bottom":
				var mb := mi.get_active_material(0).duplicate() as StandardMaterial3D
				mb.albedo_texture = null; mb.albedo_color = Color(0.07, 0.08, 0.14); mi.material_override = mb
			"Wolf3D_Outfit_Footwear":
				var mf := mi.get_active_material(0).duplicate() as StandardMaterial3D
				mf.albedo_texture = null; mf.albedo_color = Color(0.04, 0.04, 0.05); mi.material_override = mf
	for c in n.get_children(): _tint(c, idx)

# ---------- управление ----------
func set_active(on: bool) -> void:
	if on == active: return
	active = on; layer.visible = on
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	for k in scr: (scr[k].vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE if on else SubViewport.UPDATE_DISABLED
	if on: _resize()

const COCKPIT_RENDER_SCALE := 1.15
const COCKPIT_RENDER_MAX_WIDTH := 1920.0
var quality := 1
var _screen_clock := 1.0

# Разрешение и сглаживание кабины по уровню графики.
func set_quality(q: int) -> void:
	quality = clampi(q, 0, 3)
	# Без сглаживания щели между деталями кабины рябят точками, поэтому на среднем качестве 2x остаётся.
	vp.msaa_3d = Viewport.MSAA_4X if quality >= 3 else (Viewport.MSAA_2X if quality >= 1 else Viewport.MSAA_DISABLED)
	if active: _resize()

func _resize() -> void:
	var ws := Vector2(DisplayServer.window_get_size())
	if ws.x < 100.0: ws = Vector2(1280, 640)
	# Небольшой supersampling делает мелкие кромки, переключатели и стекло чётче.
	# Верхний предел не даёт разрешению бесконтрольно расти на планшетах.
	var max_w: float = [1152.0, 1440.0, COCKPIT_RENDER_MAX_WIDTH, COCKPIT_RENDER_MAX_WIDTH][quality]
	var k := minf(COCKPIT_RENDER_SCALE if quality >= 3 else 1.0, max_w / ws.x)
	vp.size = Vector2i(maxi(1, roundi(ws.x * k)), maxi(1, roundi(ws.y * k)))

func look_drag(d: Vector2) -> void:
	var s := 0.0042 if not zoom else 0.0022
	tyaw = clampf(tyaw - d.x * s, -2.5, 2.5); tpitch = clampf(tpitch - d.y * s, -1.25, 1.0)
	yaw = tyaw; pitch = tpitch

func look_to(name: String) -> void:
	match name:
		"fwd": tyaw = 0.0; tpitch = def_pitch
		"left": tyaw = 1.45 if seat == 0 else 0.5; tpitch = -0.1
		"right": tyaw = -0.5 if seat == 0 else -1.45; tpitch = -0.1
		"up": tyaw = 0.0; tpitch = 0.85
		"down": tyaw = 0.0; tpitch = -0.75
		"other": tyaw = -1.15 if seat == 0 else 1.15; tpitch = -0.1
	if name == "fwd": zoom = false

func toggle_zoom() -> void: zoom = not zoom

func swap_seat() -> void:
	seat = 1 - seat; tyaw = 0.0; tpitch = def_pitch

func eye_local() -> Vector3:
	return ORIGIN + Vector3((SEAT_X if seat == 1 else -SEAT_X), EYE_Y, 0.0) + head_off() + view_offset

func _load_view_offset(pid: String) -> void:
	# Не переносим смещение камеры с предыдущего самолёта, даже если файл повреждён.
	view_offset = Vector3.ZERO
	var camera_cfg := ConfigFile.new()
	if camera_cfg.load("user://camera.cfg") != OK:
		return
	var key := "offset_" + pid
	var saved_offset: Variant = camera_cfg.get_value("camera", key, Vector3.ZERO)
	if saved_offset is Vector3:
		view_offset = Vector3(clampf(saved_offset.x, -VIEW_OFFSET_LIMIT, VIEW_OFFSET_LIMIT), clampf(saved_offset.y, -VIEW_OFFSET_LIMIT, VIEW_OFFSET_LIMIT), clampf(saved_offset.z, -VIEW_OFFSET_LIMIT, VIEW_OFFSET_LIMIT))

func _save_view_offset() -> void:
	var camera_cfg := ConfigFile.new()
	camera_cfg.load("user://camera.cfg")
	camera_cfg.set_value("camera", "offset_" + cur_pid, view_offset)
	var save_error := camera_cfg.save("user://camera.cfg")
	if save_error != OK: push_warning("Could not save cockpit camera position: %s" % error_string(save_error))

func adjust_view(axis: String, amount: float) -> void:
	match axis:
		"x": view_offset.x = clampf(view_offset.x + amount, -VIEW_OFFSET_LIMIT, VIEW_OFFSET_LIMIT)
		"y": view_offset.y = clampf(view_offset.y + amount, -VIEW_OFFSET_LIMIT, VIEW_OFFSET_LIMIT)
		"z": view_offset.z = clampf(view_offset.z + amount, -VIEW_OFFSET_LIMIT, VIEW_OFFSET_LIMIT)
	_save_view_offset()

func reset_view() -> void:
	view_offset = Vector3.ZERO
	_save_view_offset()

# голова вращается вокруг шеи: глаза смещаются, появляется объём
func head_off() -> Vector3:
	var hb := Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ)
	var v := Vector3(0.0, 0.07, -0.11)
	return hb * v - Basis.from_euler(Vector3(-0.24, 0.0, 0.0), EULER_ORDER_YXZ) * v

# камера мира повторяет голову пилота
func apply(wcam: Camera3D, plane: Node3D) -> void:
	var hb := Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ)
	var gt := plane.global_transform
	wcam.global_transform = Transform3D(gt.basis.orthonormalized() * hb, gt * eye_local())
	wcam.fov = fov_now

func tick(s: Dictionary, thr: Array, roll: float, stick: float, dt: float) -> void:
	if not active: return
	yaw = lerpf(yaw, tyaw, minf(1.0, dt * 9.0)); pitch = lerpf(pitch, tpitch, minf(1.0, dt * 9.0))
	fov_now = lerpf(fov_now, (38.0 if zoom else 72.0) * pinch, minf(1.0, dt * 8.0))
	cam.fov = fov_now
	var wx: Dictionary = s.get("wx", {})
	var forward_view := clampf(1.0 - absf(yaw) / 1.0, 0.0, 1.0)
	weather_overlay.call("feed", float(wx.get("rain", 0.0)), float(s.get("ias", 0.0)), dt, forward_view)
	var ex := -SEAT_X if seat == 0 else SEAT_X
	cam.transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ), Vector3(ex, EYE_Y, 0) + head_off() + view_offset)
	for pilot_index in range(mini(pilots.size(), 2)):
		var pilot_node := pilots[pilot_index] as Node3D
		if is_instance_valid(pilot_node): pilot_node.visible = (seat == 1) if pilot_index == 0 else (seat == 0)
	# освещение по времени суток
	var nk := clampf((world.light_k - 0.3) / 0.7, 0.0, 1.0)
	env.ambient_light_energy = lerpf(0.95, 0.32, nk); light.light_energy = lerpf(0.7, 0.05, nk)
	for o in amb_lamps: (o as OmniLight3D).light_energy = lerpf(0.24, 1.1, nk) * (3.0 if dome else 1.0)
	if dome: env.ambient_light_energy = maxf(env.ambient_light_energy, 0.85)
	# экраны
	# Приборы перерисовываются 15–30 раз в секунду, а не каждый кадр.
	_screen_clock += dt
	if _screen_clock >= (1.0 / 30.0 if quality >= 2 else 1.0 / 15.0):
		_screen_clock = 0.0
		for k in scr:
			(scr[k].ins as Control).call("put", s, 2, true)
			(scr[k].vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	var c: Dictionary = s.c
	if glb:
		for i in range(mini(thr787.size(), 2)):
			if is_instance_valid(thr787[i]): (thr787[i] as Node3D).rotation.x = -float(thr[i]) * 0.5
		for i in range(mini(a320_throttles.size(), 2)):
			var throttle_pivot := a320_throttles[i] as Node3D
			throttle_pivot.rotation.z = lerpf(throttle_pivot.rotation.z, -float(thr[i]) * 0.58, minf(1.0, dt * 10.0))
		for stick_pivot in a320_sidesticks:
			var stick_node := stick_pivot as Node3D
			stick_node.rotation.z = lerpf(stick_node.rotation.z, -roll * 0.45, minf(1.0, dt * 12.0))
			stick_node.rotation.x = lerpf(stick_node.rotation.x, -stick * 0.45, minf(1.0, dt * 12.0))
		_sync(s, c, dt); return
	_mcp(s, c)
	for i in range(2): (thr_lev[i] as Node3D).rotation.x = (float(thr[i]) * 0.9) - 0.0
	for y in yokes:
		if (y as Node3D).has_meta("ss"):
			(y as Node3D).rotation.z = -roll * 0.5; (y as Node3D).rotation.x = -stick * 0.5
		else:
			(y as Node3D).rotation.z = -roll * 0.9; (y as Node3D).position.z = -0.5 + stick * 0.06
	var gr := float(s.gear)
	# Процедурные кабины используют отдельные ссылки на рычаги.
	# В исходных GLB-кабинах органы управления привязаны к узлам модели,
	# поэтому эти ссылки могут отсутствовать.
	if is_instance_valid(gear_lever):
		var gy := -0.1 if c.gear else -0.14
		gear_lever.position.y = lerpf(gear_lever.position.y, gy, minf(1.0, dt * 8.0))
	if is_instance_valid(flap_lever):
		flap_lever.position.z = lerpf(flap_lever.position.z, 0.03 + float(c.flaps) * 0.022, minf(1.0, dt * 6.0))
	if is_instance_valid(park_lever):
		park_lever.rotation.x = lerpf(park_lever.rotation.x, -0.9 if c.brake else 0.0, minf(1.0, dt * 8.0))
	for lm in mcp.get("gl", []): (lm as StandardMaterial3D).emission_enabled = gr > 0.98
	_sync(s, c, dt)

func _mcp(s: Dictionary, c: Dictionary) -> void:
	# Единицы кабины: скорость — км/ч, высота — метры, вертикальная скорость — м/мин.
	# Выбранная скорость остаётся видимой независимо от включения автотяги.
	(mcp["SPD"] as Label3D).text = "%03d" % int(round(float(c.spdSel) * 3.6)) if c.get("spdSel") != null else "---"
	(mcp["HDG"] as Label3D).text = "%03d" % int(round(float(c.hdgSel))) if c.get("hdgSel") != null else "%03d" % int(round(float(s.hdg)))
	(mcp["ALT"] as Label3D).text = "%05d" % int(round(float(c.apAlt)))
	# Если выбран режим V/S, показываем заданную вертикальную скорость в м/мин.
	# В симуляторе уставка хранится в ft/min, поэтому переводим её в метры.
	var vs_display := float(c.get("vsSel", 0.0)) * 0.3048 if c.get("vsHold", false) else float(s.vs) * 60.0
	(mcp["V/S"] as Label3D).text = "%+04d" % int(round(vs_display)) if c.apOn else "----"
	var tm := Time.get_ticks_msec() / 1000
	(mcp["clk"] as Label3D).text = "%02d:%02d:%02d" % [(tm / 3600) % 24, (tm / 60) % 60, tm % 60]

func _toggle_nd_filter(filter_name: String) -> void:
	if not nd_filter_state.has(filter_name): return
	nd_filter_state[filter_name] = not bool(nd_filter_state[filter_name])
	for item in items:
		if str(item.get("act", "")) == "ndfilter:" + filter_name:
			item["on"] = bool(nd_filter_state[filter_name])
	if scr.has("nd"):
		var nd_instrument := scr["nd"].ins as Control
		if is_instance_valid(nd_instrument):
			nd_instrument.set("nd_filters", nd_filter_state.duplicate(true))
			nd_instrument.queue_redraw()

func _select_mcdu_page(page: String) -> void:
	if not MCDU_PAGES.has(page): return
	mcdu_page = page
	for item in items:
		var action := str(item.get("act", ""))
		if action.begins_with("mcdu:"): item["on"] = action.substr(5) == page
	if scr.has("mcdu"):
		var display := scr["mcdu"].ins as Control
		if is_instance_valid(display):
			display.set("mcdu_page", mcdu_page)
			display.queue_redraw()

func cycle_mcdu() -> void:
	var current := MCDU_PAGES.find(mcdu_page)
	_select_mcdu_page(MCDU_PAGES[(current + 1) % MCDU_PAGES.size()])
	if snd: snd.call("click", 900.0)

func _select_ecam_page(page: String) -> void:
	ecam_page = page
	for item in items:
		var action := str(item.get("act", ""))
		if action.begins_with("ecam:"):
			item["on"] = action == "ecam:" + page
	if scr.has("ecam"):
		var lower := scr["ecam"].ins as Control
		if is_instance_valid(lower):
			lower.set("ecam_page", page)
			lower.queue_redraw()

func _set_display_brightness(kind: String, delta: int) -> void:
	if not display_brightness.has(kind): return
	var level := clampf(float(display_brightness[kind]) + 0.08 * float(delta), 0.25, 1.0)
	display_brightness[kind] = level
	if scr.has(kind):
		var instrument := scr[kind].ins as Control
		if is_instance_valid(instrument): instrument.modulate = Color(level, level, level, 1.0)

func _brightness_action(act: String) -> void:
	var args := act.split(":")
	if args.size() != 3: return
	_set_display_brightness(args[1], 1 if args[2] == "up" else -1)
func _world_light_state(kind: String) -> bool:
	var state_value: Variant = world.get("lg")
	if not (state_value is Dictionary): return false
	var state: Dictionary = state_value
	if kind == "navlogo":
		return bool(state.get("nav", false)) and bool(state.get("logo", false))
	return bool(state.get(kind, false))
func _needs_electrical_power(act: String) -> bool:
	return act.begins_with("light:") or act.begins_with("mcdu:") or act.begins_with("ecam:") or act.begins_with("bright:") or act.begins_with("ndfilter:") or act.begins_with("radioch:") or act in [
		"radio", "mcdu", "ap", "fd", "at", "appr", "nav", "nav1+", "nav1-", "hdgm", "hdg+", "hdg-", "spd+", "spd-", "spda", "altu", "altd", "vs+", "vs-",
		"dome", "chrono", "chrono_reset", "seatbelt", "anti", "anti_engine_1", "anti_engine_2", "anti_wing", "anti_probe", "window_heat",
		"xfeed", "fuel_pump_left", "fuel_pump_right", "fuel_pump_l_fwd", "fuel_pump_l_aft", "fuel_pump_r_fwd", "fuel_pump_r_aft", "fuel_center_l", "fuel_center_r",
		"hyd_green", "hyd_yellow", "hyd_yellow_elec", "hyd_blue", "hyd_ptu", "bleed_1", "bleed_2", "apu_bleed", "pack_1", "pack_2", "press_auto", "outflow", "press_alt_up", "press_alt_down", "press_land_up", "press_land_down", "cabin_oxy",
		"ndrange", "ndmode", "qnh+", "qnh-", "qnhstd"
	]

# Avionics are a stricter dependency than the electrical bus.
# Lighting, anti-ice, pumps and cabin systems need electrical power, but
# must remain operable when the AVIONICS switch itself is off.
func _needs_avionics_power(act: String) -> bool:
	return act.begins_with("mcdu:") or act.begins_with("ecam:") or act.begins_with("bright:") or act.begins_with("ndfilter:") or act.begins_with("radioch:") or act in [
		"radio", "mcdu", "ap", "fd", "at", "appr", "nav", "nav1+", "nav1-", "hdgm", "hdg+", "hdg-", "spd+", "spd-", "spda", "altu", "altd", "vs+", "vs-",
		"ndrange", "ndmode"
	]

func _can_operate_action(act: String) -> bool:
	if not _needs_electrical_power(act):
		return true
	var live_state: Dictionary = Sim.state()
	var live_elec: Dictionary = live_state.get("elec", {})
	if not bool(live_elec.get("available", false)):
		if hud != null and is_instance_valid(hud):
			hud.call("_toast", "Нет электропитания. Включите аккумулятор, GPU или генератор.")
		return false
	if _needs_avionics_power(act) and not bool(live_elec.get("avionics", false)):
		if hud != null and is_instance_valid(hud):
			hud.call("_toast", "Авионика отключена. Включите AVIONICS на верхней панели.")
		return false
	return true

func _sync(s: Dictionary, c: Dictionary, dt: float) -> void:
	var elec: Dictionary = s.get("elec", {})
	# Do not hide the instrument UI when power is missing. The LCD should show a clear
	# NO POWER / AVIONICS OFF status instead of silently disappearing into a black panel.
	for display_data in scr.values():
		if display_data is Dictionary and display_data.has("ins"):
			var display_control := display_data["ins"] as Control
			if is_instance_valid(display_control): display_control.visible = true
	var tt := Time.get_ticks_msec() * 0.001
	var warn: bool = s.alerts.size() > 0 or s.warnings.size() > 0
	if chrono_running: chrono_elapsed += maxf(0.0, dt)
	if scr.has("clock"):
		var clock_instrument := scr["clock"].ins as Control
		if is_instance_valid(clock_instrument):
			clock_instrument.set("chrono_seconds", chrono_elapsed)
			clock_instrument.queue_redraw()
	var gear_position := float(s.get("gear", 0.0))
	var system_state: Dictionary = s.get("systems", {})
	var fuel_state: Dictionary = system_state.get("fuel", {})
	var hyd_state: Dictionary = system_state.get("hyd", {})
	var air_state: Dictionary = system_state.get("air", {})
	var anti_state: Dictionary = system_state.get("anti", {})
	for lamp_data in cockpit_lamps:
		var lamp_node := lamp_data.node as MeshInstance3D
		if not is_instance_valid(lamp_node): continue
		match str(lamp_data.kind):
			"caution": lamp_node.visible = s.warnings.size() > 0
			"warning": lamp_node.visible = s.alerts.size() > 0
			"gear_down": lamp_node.visible = gear_position > 0.98
			"gear_unlk": lamp_node.visible = gear_position > 0.02 and gear_position < 0.98
			"engine_fire_1", "engine_fire_2":
				var fire_state: Variant = s.get("fire")
				var fire_engine_index := 0 if str(lamp_data.kind).ends_with("_1") else 1
				lamp_node.visible = fire_state is Dictionary and int(fire_state.get("side", -1)) == fire_engine_index and not bool(fire_state.get("ext", false))
			"engine_fault_1", "engine_fault_2":
				var fault_engine_index := 0 if str(lamp_data.kind).ends_with("_1") else 1
				var engine_fault := false
				for message in s.get("alerts", []):
					var alert_text := str(message)
					if alert_text.contains("ДВИГАТЕЛЬ " + str(fault_engine_index + 1)) or alert_text.contains("ОБА ДВИГАТЕЛЯ"):
						engine_fault = true
				lamp_node.visible = engine_fault
	if mcp.has("nav1") and is_instance_valid(mcp["nav1"]):
		(mcp["nav1"] as Label3D).text = "NAV1 %.2f MHz" % float(c.get("nav1Freq", 110.30))
	if not fcu_lbl.is_empty():
		# На Airbus FCU скорость выводится в км/ч, высота — в метрах.
		(fcu_lbl["spd"] as Label3D).text = str(int(round(float(c.spdSel) * 3.6))) if c.get("spdSel") != null else "АВТО"
		(fcu_lbl["hdg"] as Label3D).text = "%03d" % (int(float(c.hdgSel)) if c.get("hdgSel") != null else int(round(float(s.hdg))))
		(fcu_lbl["alt"] as Label3D).text = "%05d" % int(round(float(c.apAlt)))
	for it in items:
		var n: Node3D = it.n
		var kind: String = it.kind
		var act: String = it.act
		var label_on := false
		# состояние из симулятора
		match act:
			"gear": it["on"] = bool(c.gear)
			"battery", "a320_battery": it["on"] = bool(elec.get("battery", false))
			"apu": it["on"] = bool(elec.get("apu", false)) or bool(elec.get("apuStarting", false))
			"apu_gen": it["on"] = bool(elec.get("apuGen", false))
			"external_power": it["on"] = bool(elec.get("externalPower", false))
			"engine_gen_1": it["on"] = bool(s.get("elec", {}).get("engineGen1", false))
			"engine_gen_2": it["on"] = bool(s.get("elec", {}).get("engineGen2", false))
			"avionics": it["on"] = bool(s.get("elec", {}).get("avionics", false))
			"ap": it["on"] = bool(c.apOn)
			"fd": it["on"] = bool(c.get("fdOn", false))
			"at": it["on"] = bool(c.atOn)
			"appr": it["on"] = bool(c.appr)
			"nav": it["on"] = bool(c.get("nav", true))
			"brake": it["on"] = bool(c.brake)
			"spoiler": it["on"] = float(c.get("spoiler", 0.0)) > 0.5
			"rev": it["on"] = bool(c.rev)
			"dome": it["on"] = dome
			"chrono": it["on"] = chrono_running
			"anti": it["on"] = bool(air_state.get("antiActive", false))
			"anti_engine_1": it["on"] = bool(anti_state.get("engine1", false))
			"anti_engine_2": it["on"] = bool(anti_state.get("engine2", false))
			"anti_wing": it["on"] = bool(anti_state.get("wing", false))
			"anti_probe": it["on"] = bool(anti_state.get("probe", false))
			"window_heat": it["on"] = bool(anti_state.get("window", false))
			"fuel_pump_left": it["on"] = bool(fuel_state.get("pumpLF", false)) or bool(fuel_state.get("pumpLA", false))
			"fuel_pump_right": it["on"] = bool(fuel_state.get("pumpRF", false)) or bool(fuel_state.get("pumpRA", false))
			"fuel_pump_l_fwd": it["on"] = bool(fuel_state.get("pumpLF", false))
			"fuel_pump_l_aft": it["on"] = bool(fuel_state.get("pumpLA", false))
			"fuel_pump_r_fwd": it["on"] = bool(fuel_state.get("pumpRF", false))
			"fuel_pump_r_aft": it["on"] = bool(fuel_state.get("pumpRA", false))
			"fuel_center_l": it["on"] = bool(fuel_state.get("centerL", false))
			"fuel_center_r": it["on"] = bool(fuel_state.get("centerR", false))
			"hyd_green": it["on"] = bool(hyd_state.get("pumpGreen", false))
			"hyd_yellow": it["on"] = bool(hyd_state.get("pumpYellow", false))
			"hyd_blue": it["on"] = bool(hyd_state.get("electricPump", false))
			"hyd_ptu": it["on"] = bool(hyd_state.get("ptu", false))
			"bleed_1": it["on"] = bool(air_state.get("bleed1", false))
			"bleed_2": it["on"] = bool(air_state.get("bleed2", false))
			"apu_bleed": it["on"] = bool(air_state.get("apuBleed", false))
			"pack_1": it["on"] = bool(air_state.get("pack1", false))
			"pack_2": it["on"] = bool(air_state.get("pack2", false))
			"press_auto": it["on"] = bool(air_state.get("pressAuto", false))
			"outflow": it["on"] = bool(air_state.get("outflowOpen", false))
			"cabin_oxy": it["on"] = bool(air_state.get("oxygenOn", false))
			"xfeed": it["on"] = bool(s.get("xfeed", false))
			"hdgm": it["on"] = bool(c.get("hdgM", false))
			"spda": it["on"] = c.get("spdSel") != null
			"start": it["on"] = float(s.eng[0]) > 0.5 and float(s.eng[1]) > 0.5
			"ext":
				var fire_alert := false
				for al in s.get("alerts", []):
					if str(al).begins_with("ПОЖАР"):
						fire_alert = true
				it["on"] = fire_alert and fmod(tt, 0.6) < 0.3
		if act.begins_with("light:"):
			it["on"] = _world_light_state(act.substr(6))
		if it.has("hot") and not act in ["appr", "nav"]: pass
		if it.has("flash"): it["on"] = warn and fmod(tt, 0.8) < 0.4
		if kind == "push":
			var m: StandardMaterial3D = it.mat
			if it.get("lit_on", true) != false or it.has("flash"):
				var on: bool = it["on"]
				m.emission_enabled = on; m.emission = it.lcol; m.emission_energy_multiplier = 1.6
				m.albedo_color = (it.col as Color).lerp(it.lcol, 0.55) if on else it.col
			else:
				m.emission_enabled = false
			if it.t > 0.0:
				it["t"] = maxf(0.0, float(it.t) - dt * 5.0)
				n.position = (it.rest as Vector3) + Vector3(0, 0, -0.005 * sin(clampf(float(it.t), 0.0, 1.0) * PI))
		elif kind == "mpush":
			var fm = it.get("fm")
			if fm != null:
				var on: bool = it["on"]; var f := fm as StandardMaterial3D
				f.emission_enabled = on; f.emission = Color(0.3, 1.0, 0.45); f.emission_energy_multiplier = 1.4
				f.albedo_color = (it.fcol as Color).lerp(Color(0.3, 1.0, 0.45), 0.5) if on else it.fcol
			if bool(it.get("latched", false)):
				var pressed_offset := -float(it.get("trv", 0.0025)) if bool(it.get("on", false)) else 0.0
				n.position = (it.rest as Vector3) + n.transform.basis.z * pressed_offset
			elif it.t > 0.0:
				it["t"] = maxf(0.0, float(it.t) - dt * 5.0)
				n.position = (it.rest as Vector3) + n.transform.basis.z * (-float(it.get("trv", 0.0025)) * sin(clampf(float(it.t), 0.0, 1.0) * PI))
		elif kind == "mlever":
			var tg := 0.0
			match act:
				"gear": tg = 0.0 if c.gear else 0.7
				"brake": tg = -0.6 if c.brake else 0.0
				"spoiler": tg = -0.65 * float(c.get("spoiler", 0.0))
				"rev": tg = -0.45 if c.rev else 0.0
				"fl": tg = float(c.flaps) * -0.12
			it["ang"] = lerpf(float(it.ang), tg, minf(1.0, dt * 8.0))
			n.transform.basis = (it.b0 as Basis) * Basis(it.get("axis", Vector3.RIGHT) as Vector3, float(it.ang))
		elif kind == "mknob":
			it["ang"] = lerpf(float(it.ang), float(it.tgt), minf(1.0, dt * 12.0))
			n.transform.basis = (it.b0 as Basis) * Basis(Vector3(0, 0, 1), float(it.ang))
		elif kind == "tog":
			if it.has("lamp"): (it.lamp as StandardMaterial3D).emission_enabled = bool(it.on)
			var target: float = 0.5 if it.on else -0.5
			it["ang"] = lerpf(float(it.ang), target, minf(1.0, dt * 14.0)); n.rotation.x = float(it.ang)
		elif kind == "knob":
			if it.has("rt"):
				it["rt"] = float(it.rt) - dt
				if float(it.rt) <= 0.0: it["step"] = 1; it.erase("rt")
			if it.has("spin"): n.rotation.x = lerpf(n.rotation.x, float(it.step) * 0.8, minf(1.0, dt * 8.0))
			else:
				var tz: float = -(float(it.step) - float(int(it.steps) - 1) * 0.5) * 0.7
				n.rotation.z = lerpf(n.rotation.z, tz, minf(1.0, dt * 14.0))
	if mcpd.has("hdg"):
		(mcpd["hdg"] as Label3D).text = "%03d" % (int(float(c.hdgSel)) if c.get("hdgSel") != null else int(round(float(s.hdg))))
		# Boeing MCP uses knots, feet and feet per minute; convert only the displayed values.
		(mcpd["spd"] as Label3D).text = ("%d" % int(round(float(c.spdSel) * 1.943844))) if c.get("spdSel") != null else "АВТО"
		(mcpd["alt"] as Label3D).text = "%d" % int(round(float(c.apAlt) * 3.28084))
		var vs_display := float(c.get("vsSel", 0.0)) if bool(c.get("vsHold", false)) else float(s.vs) * 196.8504
		if mcpd.has("vs"): (mcpd["vs"] as Label3D).text = "%+d" % int(round(vs_display)) if bool(c.apOn) else "----"
	# автоторможение — ручка показывает режим
	if mcp.has("abrk"):
		var ab: Dictionary = mcp["abrk"]
		ab["step"] = clampi(int(c.get("abrk", 0)) + 1, 0, 5)

# ---------- касания ----------
func knob_at(pos: Vector2) -> Dictionary:
	var it := _hit(pos)
	return it if (not it.is_empty() and it.kind in ["mknob", "mthrottle", "mstick"]) else {}

func knob_step(it: Dictionary, dir: int) -> void:
	if str(it.get("kind", "")) == "mthrottle":
		hud.call("_step_3d_throttle", int(it.get("index", 0)), dir)
		if snd: snd.call("click", 900.0)
		return
	var command := str((it.acts as Array)[1 if dir > 0 else 0])
	if not _can_operate_action(command):
		return
	it["tgt"] = float(it.tgt) + 0.3 * float(dir)
	it["t"] = 1.0
	if snd: snd.call("click", 900.0)
	if command.begins_with("bright:"): _brightness_action(command)
	else: hud.call("_on_act", command)

func stick_drag(it: Dictionary, delta: Vector2) -> void:
	hud.call("_nudge_yoke", delta)

func pick(pos: Vector2) -> void:
	var best := _hit(pos)
	if not best.is_empty(): _activate(best, pos)

func _hit(pos: Vector2) -> Dictionary:
	if not active: return {}
	var vs := get_viewport().get_visible_rect().size
	var p := Vector2(pos.x / vs.x * float(vp.size.x), pos.y / vs.y * float(vp.size.y))
	var o := cam.project_ray_origin(p); var d := cam.project_ray_normal(p)
	var best: Dictionary = {}; var bt := 1e9
	for it in items:
		var n: Node3D = it.n
		if not n.is_inside_tree(): continue
		var inv := n.global_transform.affine_inverse()
		var lo := inv * o; var ld := inv.basis * d
		var c: Vector3 = it.off; var h: Vector3 = it.hit
		var t0 := -1e9; var t1 := 1e9; var ok := true
		for ax in range(3):
			var a := lo[ax] - c[ax]; var b := ld[ax]
			if absf(b) < 1e-9:
				if absf(a) > h[ax]: ok = false; break
			else:
				var ta := (-h[ax] - a) / b; var tb := (h[ax] - a) / b
				if ta > tb: var sw := ta; ta = tb; tb = sw
				t0 = maxf(t0, ta); t1 = minf(t1, tb)
				if t0 > t1: ok = false; break
		if ok and t1 > 0.0:
			var tt := maxf(t0, 0.0)
			if tt < bt: bt = tt; best = it
	return best

func _activate(it: Dictionary, pos: Vector2) -> void:
	var act: String = it.act
	var kind: String = it.kind
	if kind == "mthrottle":
		hud.call("_step_3d_throttle", int(it.get("index", 0)), 1)
	if kind == "mlever" and act == "fl":
		var ly := ((it.n as Node3D).global_transform.affine_inverse() * _ray_pt(pos, it)).y
		act = "fl-" if ly > 0.0 else "fl+"
	if kind == "mknob":
		var lx := ((it.n as Node3D).global_transform.affine_inverse() * _ray_pt(pos, it)).x
		if it.has("center_act") and absf(lx) < 0.003:
			act = str(it["center_act"])
		else:
			var dir := 1 if lx > 0.0 else -1
			it["tgt"] = float(it.tgt) + 0.55 * float(dir)
			act = str((it.acts as Array)[1 if dir > 0 else 0])
	if not _can_operate_action(act):
		return
	it["t"] = 0.0 if kind == "mpush" and bool(it.get("latched", false)) else 1.0
	if snd: snd.call("click", 1500.0 if kind == "push" else (2400.0 if kind == "tog" else 900.0))
	if kind == "tog": it["on"] = not bool(it["on"])
	elif kind == "mpush" and (act.begins_with("light:") or act in ["dome", "seatbelt", "ndmode", "chrono"]): it["on"] = not bool(it["on"])
	elif kind == "knob":
		it["step"] = (int(it["step"]) + 1) % maxi(int(it["steps"]), 2)
	elif kind == "push" and not act in ["gear", "ap", "at", "appr", "nav", "brake", "rev"]:
		if it.get("lit_on", true) != false: it["on"] = not bool(it["on"])
	if act.begins_with("radioch:"):
		radio_channel = clampi(int(act.get_slice(":", 1)), 0, RADIO_CHANNELS.size() - 1)
		if mcp.has("com"):
			(mcp["com"] as Label3D).text = "%s  %s" % [RADIO_CHANNELS[radio_channel], RADIO_CHANNELS[(radio_channel + 1) % RADIO_CHANNELS.size()]]
		for rit in items:
			if str(rit.act).begins_with("radioch:"):
				rit["on"] = int(str(rit.act).get_slice(":", 1)) == radio_channel
	match act:
		"": pass
		"ndrange": (scr["nd"].ins as Control).call("cycle_range") if scr.has("nd") else null
		"ndmode": (scr["nd"].ins as Control).call("cycle_mode") if scr.has("nd") else null
		"dome": dome = bool(it["on"])
		"chrono": chrono_running = not chrono_running
		"chrono_reset": chrono_elapsed = 0.0
		"seatbelt": world.get_parent().call("_seatbelt_sign", bool(it["on"])) if world.get_parent().has_method("_seatbelt_sign") else null
		"fl":
			var up: bool = true
			var inv := (it.n as Node3D).global_transform.affine_inverse()
			up = (inv * _ray_pt(pos, it)).y > 0.0
			hud.call("_on_act", "fl-" if up else "fl+")
		_:
			if act.begins_with("radioch:"):
				pass
			elif act.begins_with("mcdu:"):
				_select_mcdu_page(act.substr(5))
			elif act.begins_with("bright:"):
				_brightness_action(act)
			elif act.begins_with("ndfilter:"):
				_toggle_nd_filter(act.substr(9))
			elif act.begins_with("ecam:"):
				_select_ecam_page(act.substr(5))
			elif act.begins_with("light:"):
				if act == "light:navlogo":
					world.call("set_light", "nav", bool(it["on"]))
					world.call("set_light", "logo", bool(it["on"]))
				else:
					world.call("set_light", act.substr(6), bool(it["on"]))
			else: hud.call("_on_act", act)
	if it.has("lkind") and str(it.lkind) != "" and not act.begins_with("light:"): pass

func _ray_pt(pos: Vector2, it: Dictionary) -> Vector3:
	var vs := get_viewport().get_visible_rect().size
	var p := Vector2(pos.x / vs.x * float(vp.size.x), pos.y / vs.y * float(vp.size.y))
	var o := cam.project_ray_origin(p); var d := cam.project_ray_normal(p)
	var n: Node3D = it.n
	var target := n.global_transform * (it.get("off", Vector3.ZERO) as Vector3)
	var normal := n.global_transform.basis.z.normalized()
	var denom := d.dot(normal)
	if absf(denom) < 0.000001:
		return target
	var distance := (target - o).dot(normal) / denom
	return o + d * distance