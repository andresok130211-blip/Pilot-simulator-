extends Node
# [build] Package the polished menu and original instrumental ambient soundtrack.
# [build] Package the updated airport loading screen and staged airport generation.
# Точка входа: меню рейса -> полёт.
var world: Node3D
var hud: CanvasLayer
var menu: CanvasLayer
var ultra: CanvasLayer
var _uh := 0.0
var playing := false
var acc := 0.0
var shot := ""
var shot_t := 3.0
var dbg := ""
var t_all := 0.0
var tod := -1
var sel := {"plane": "a320", "from": "SVO", "to": "LED"}

var ready_ok := false
var _user_args: PackedStringArray = []
var _flight_opts: Dictionary = {}
var _flight_starting := false
var _flight_stage := "idle"
var airport_hub: Node3D
var immersive_mode_on := false
func _ready():
	_user_args = OS.get_cmdline_user_args()
	# сначала рисуем экран загрузки и отдаём системе кадры между тяжёлыми шагами (слабые телефоны: иначе «приложение не отвечает»)
	var UI = load("res://ui.gd")
	var ld := CanvasLayer.new(); ld.layer = 100; add_child(ld)
	var bg := ColorRect.new(); bg.color = Color(0.03, 0.05, 0.1); bg.set_anchors_preset(Control.PRESET_FULL_RECT); ld.add_child(bg)
	var vs := get_viewport().get_visible_rect().size
	var vp := VideoStreamPlayer.new(); vp.stream = load("res://assets/ui/loading.ogv"); vp.loop = true; vp.expand = true; vp.volume_db = -80.0
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE; ld.add_child(vp); UI.cover(vp, vs, Vector2(960, 480)); vp.play()
	ld.add_child(UI.shade(vs.y, 0.35, 0.8))
	var t1 := Label.new(); t1.text = "PILOT"; t1.add_theme_font_override("font", UI.logo_font()); t1.add_theme_font_size_override("font_size", 92)
	var t2 := Label.new(); t2.text = "SIMULATOR"; t2.add_theme_font_override("font", UI.logo_font()); t2.add_theme_font_size_override("font_size", 92)
	for t in [t1, t2]:
		t.add_theme_color_override("font_outline_color", Color(0.1, 0.25, 0.6)); t.add_theme_constant_override("outline_size", 8); ld.add_child(t)
	t1.position = Vector2(60, 28); t2.position = Vector2(60, 118)
	var tg := Label.new(); tg.text = "FLY  •  EXPLORE  •  ENJOY"; tg.add_theme_font_size_override("font_size", 24); tg.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0, 0.9)); tg.position = Vector2(66, 226); ld.add_child(tg)
	var ll := Label.new(); ll.text = "Загрузка…"; ll.add_theme_font_size_override("font_size", 26)
	ll.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8)); ll.add_theme_constant_override("outline_size", 5)
	ll.position = Vector2(60, vs.y - 118); ld.add_child(ll)
	var pb := ProgressBar.new(); pb.min_value = 0.0; pb.max_value = 1.0; pb.value = 0.03; pb.show_percentage = false
	pb.position = Vector2(60, vs.y - 64); pb.size = Vector2(vs.x - 120, 16)
	var pbg := StyleBoxFlat.new(); pbg.bg_color = Color(1, 1, 1, 0.18); pbg.set_corner_radius_all(8); pb.add_theme_stylebox_override("background", pbg)
	var pfl := StyleBoxFlat.new(); pfl.bg_color = Color(1.0, 0.76, 0.15); pfl.set_corner_radius_all(8); pb.add_theme_stylebox_override("fill", pfl)
	ld.add_child(pb)
	var hint := Label.new(); hint.text = "Первый запуск на слабом телефоне может занять до минуты"; hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.8, 0.88, 1.0, 0.75)); hint.position = Vector2(60, vs.y - 40); ld.add_child(hint)
	await get_tree().process_frame
	await get_tree().process_frame
	if not Sim.boot():
		ll.text = "Ошибка запуска движка JS"; return
	ll.text = "Загрузка мира…"; pb.value = 0.25
	await get_tree().process_frame
	world = load("res://world.gd").new(); world.name = "World"; add_child(world)
	ultra = load("res://ultra.gd").new(); ultra.name = "Ultra"; add_child(ultra); ultra.visible = false
	ll.text = "Готовим кабину и приборы…"; pb.value = 0.7
	await get_tree().process_frame
	hud = load("res://hud.gd").new(); hud.name = "HUD"; add_child(hud); hud.visible = false
	hud.exit_pressed.connect(_to_menu)
	hud.settings_pressed.connect(_pause_settings)
	hud.cabin_pressed.connect(_cabin)
	snd = load("res://sound.gd").new(); add_child(snd)
	speko_voice = AudioStreamPlayer.new(); speko_voice.name = "SpekoRadioVoice"; add_child(speko_voice)
	world.ckp.setup(world, hud, snd)
	var rep := Node.new(); rep.set_script(load("res://report.gd")); rep.name = "Report"; add_child(rep)
	ll.text = "Почти готово…"; pb.value = 0.92
	await get_tree().process_frame
	menu = load("res://menu.gd").new(); menu.name = "Menu"; add_child(menu); menu.layer = 20
	menu.start_flight.connect(func(to, drill): _start(to, drill))
	menu.world_ref = world
	menu.walk_request.connect(_walk)
	menu.city_request.connect(_enter_city)
	menu.tutorial_request.connect(_tutorial)
	menu.view_plane.connect(_view)
	menu.replay_request.connect(_replay)
	_check_update()
	menu.upd_cb = _download_update
	menu.pf_status = func():
		return world.dem.pf_text() + "\n" + world.bld.offline_status() + "\nАэропорты: данные ВПП для 82 реальных аэропортов встроены в игру. Подробные схемы ACY, MHT, BOS, PGD и PHL также доступны без сети." + "\nСпутниковые снимки сохраняются по мере просмотра; оффлайн-загрузка целых областей зависит от лицензии источника."
	menu.prefetch_request.connect(func():
		var pts: Array = []
		var h = Sim.g("game_hub")
		var from_id := str(h.get("loc", ""))
		var to_id := str(menu.sel_to)
		for a in Sim.data.airports:
			if str(a.id) == from_id or (to_id != "" and str(a.id) == to_id):
				pts.append([float(a.lon), float(a.lat)])
				world.bld.prefetch(float(a.lon), float(a.lat))
				world.geo.prefetch(float(a.lon), float(a.lat))
		world.dem.start_prefetch(pts)
	)
	menu.poi_request.connect(func(): _apply_poi(true))
	ld.queue_free(); ready_ok = true
	if not _args():
		var boot_hub: Dictionary = Sim.g("game_hub")
		var boot_opts: Dictionary = boot_hub.get("opts", {})
		immersive_mode_on = bool(boot_opts.get("immersive", false))
		if immersive_mode_on: _show_airport_hub()
		else: _show_menu()
	if screen_arg == "walk":
		menu.sel_to = "LED"; menu.pre = Sim.g("game_preflight", "\"LED\""); menu.pf_i = {"f": 1, "c": 1, "flex": false, "deice": false, "ck": [false, false, false, false, false]}; _walk(); return
	if screen_arg == "pre":
		menu.sel_to = "LED"; menu.pre = Sim.g("game_preflight", "\"LED\""); menu.pf_i = {"f": 1, "c": 1, "flex": false, "deice": false, "ck": [true, true, false, false, false]}
	if screen_arg != "": menu.open(screen_arg)

func _args() -> bool:
	var a: PackedStringArray = _user_args
	for s in a:
		if s.begins_with("--plane="): sel.plane = s.substr(8)
		elif s.begins_with("--from="): sel.from = s.substr(7)
		elif s.begins_with("--to="): sel.to = s.substr(5)
		elif s.begins_with("--shot="): shot = s.substr(7)
		elif s.begins_with("--wait="): shot_t = float(s.substr(7))
		elif s.begins_with("--debug="): dbg = s.substr(8)
		elif s.begins_with("--cam="): world.cam_mode = int(s.substr(6))
		elif s.begins_with("--look="):
			var lq := s.substr(7).split(","); world.ckp.tyaw = deg_to_rad(float(lq[0])); world.ckp.tpitch = deg_to_rad(float(lq[1])); world.ckp.yaw = world.ckp.tyaw; world.ckp.pitch = world.ckp.tpitch; world.ckp.look_set = true
		elif s.begins_with("--seat="): world.ckp.seat = int(s.substr(7))
		elif s.begins_with("--zoom="): world.ckp.zoom = true
		elif s.begins_with("--orbit="):
			var q := s.substr(8).split(","); world.orbit = float(q[0]); world.orbit_up = float(q[1]); world.orbit_d = float(q[2])
		elif s.begins_with("--mode="): Sim.g("game_opt", "\"mode\",%s" % s.substr(7))
		elif s.begins_with("--loc="): Sim.g("game_opt", "\"loc\",%s" % JSON.stringify(s.substr(6)))
		elif s.begins_with("--poi="): Sim.g("game_opt", "\"poi\",%s" % JSON.stringify(s.substr(6)))
		elif s.begins_with("--tap="): taps.append(s.substr(6).split(","))
		elif s.begins_with("--tod="): tod = int(s.substr(6))
		elif s.begins_with("--endat="): endat = float(s.substr(8))
		elif s.begins_with("--screen="): screen_arg = s.substr(9)
	for s in a:
		if s.begins_with("--storydone="):
			var dn := {}
			for k in range(1, int(s.substr(12)) + 1): dn[str(k)] = {"ok": true, "got": []}
			Sim.g("game_opt", "\"story\",%s" % JSON.stringify({"done": dn, "final": null}))
	for s in a:
		if s.begins_with("--story="): _start("", "S:" + s.substr(8)); return true
		if s.begins_with("--lesson="): _start("", "L:" + s.substr(9)); return true
		if s == "--daily": _start("", "D:"); return true
		if s == "--tutorial": _tutorial_flight(); return true
		if s == "--tutwalk": _tutorial.call_deferred(); return true
	for s in a:
		if s.begins_with("--view="): _view.call_deferred(s.substr(7)); return true
	if "--auto" in a:
		var cs = Sim.g("game_contracts")
		var to: String = sel.to
		var ok := false
		for it in cs.list: if it.to == sel.to: ok = true
		if not ok and not cs.list.is_empty(): to = cs.list[0].to
		_start(to, "")
		return true
	return false

func _pause_settings() -> void:
	if hud != null and hud.paused and menu != null and is_instance_valid(menu):
		menu.open_pause_settings()

func _walk():
	# Старый запрос осмотра самолёта остаётся совместимым с меню.
	_start(menu.sel_to, "")

var city_mode: Node3D = null

func _enter_city() -> void:
	if city_mode != null and is_instance_valid(city_mode):
		return
	var hub: Dictionary = Sim.g("game_hub")
	var airport_id := str(hub.get("loc", ""))
	var airport: Dictionary = {}
	for item in Sim.data.get("airports", []):
		if str(item.get("id", "")) == airport_id:
			airport = item
			break
	if airport.is_empty():
		menu.show_start_error("Не удалось найти данные текущего аэропорта.")
		return
	if menu != null and is_instance_valid(menu):
		menu.close()
	world.ckp.set_active(false)
	world.visible = false
	hud.visible = false
	playing = false
	city_mode = load("res://city.gd").new()
	city_mode.name = "AirportCity"
	add_child(city_mode)
	city_mode.connect("exit_requested", _exit_city)
	city_mode.set("world_ref", world)
	city_mode.start(airport, hub)

func _exit_city() -> void:
	if city_mode != null and is_instance_valid(city_mode):
		city_mode.call("persist_city_state")
		city_mode.queue_free()
	city_mode = null
	world.visible = false
	hud.visible = false
	menu.open("hub")

var coach: Node
func _tutorial() -> void:
	# Обучение начинается сразу с подготовки и полёта, без обхода самолёта.
	_tutorial_flight()

func _tutorial_flight() -> void:
	_start("", "T:")
	if not playing: return
	if is_instance_valid(coach): coach.queue_free()
	coach = load("res://coach.gd").new(); add_child(coach); coach.setup(self, hud)

func _replay() -> void:
	menu.close(); world.visible = true; hud.visible = false; replaying = true; rp_i = 0.0; rp_speed = 1.0; world.cam_mode = 0; world.orbit = 30.0
	if rp_lb == null:
		var cl := CanvasLayer.new(); cl.layer = 7; add_child(cl)
		rp_lb = Label.new(); rp_lb.position = Vector2(30, 20); rp_lb.add_theme_font_size_override("font_size", 24); rp_lb.add_theme_color_override("font_outline_color", Color.BLACK); rp_lb.add_theme_constant_override("outline_size", 7); cl.add_child(rp_lb)
	rp_lb.visible = true

func _replay_stop() -> void:
	replaying = false; rp_lb.visible = false; world.visible = false; menu.show_result(last_r)

func _replay_tick(delta: float) -> void:
	rp_i += delta * 5.0 * rp_speed
	if rp_i >= rec.size() - 1: _replay_stop(); return
	var i := int(rp_i)
	var a: Dictionary = rec[i]; var b: Dictionary = rec[i + 1]; var f := rp_i - float(i)
	var s := {}
	for k in a.keys(): s[k] = lerpf(float(a[k]), float(b[k]), f)
	s["hdg"] = rad_to_deg(lerp_angle(deg_to_rad(float(a.hdg)), deg_to_rad(float(b.hdg)), f))
	world.orbit += delta * 8.0
	world.update_state(s, delta)
	rp_lb.text = "ПОВТОР  ×%d   (коснитесь: быстрее; два касания подряд — выход)   %d%%" % [int(rp_speed), int(100.0 * rp_i / float(rec.size()))]

var _rp_tap := -10.0
func _input(e: InputEvent) -> void:
	if replaying and e is InputEventScreenTouch and e.pressed:
		if t_all - _rp_tap < 0.6: _replay_stop()
		else: rp_speed = 1.0 if rp_speed >= 8.0 else rp_speed * 2.0
		_rp_tap = t_all

func _show_menu():
	world.ckp.set_active(false)
	if is_instance_valid(coach): coach.queue_free(); coach = null
	playing = false; hud.visible = false; world.visible = false
	if airport_hub != null and is_instance_valid(airport_hub): airport_hub.visible = false
	menu.open("hub")

func _show_airport_hub() -> void:
	world.ckp.set_active(false)
	playing = false
	hud.visible = false
	world.visible = false
	if airport_hub == null or not is_instance_valid(airport_hub):
		airport_hub = load("res://airport_hub.gd").new()
		airport_hub.name = "AirportHub"
		add_child(airport_hub)
		airport_hub.connect("flights_requested", func(): _open_airport_hub_screen("select"))
		airport_hub.connect("plan_submitted", _apply_airport_flight_plan)
		airport_hub.connect("services_requested", func():
			menu.services_back = "select"
			_open_airport_hub_screen("services")
		)
		airport_hub.connect("hangar_requested", func(): _open_airport_hub_screen("hangar"))
		airport_hub.connect("settings_requested", func(): _open_airport_hub_screen("settings"))
		airport_hub.connect("main_menu_requested", _show_menu)
	airport_hub.visible = true
	if menu != null and is_instance_valid(menu): menu.close()

func _apply_airport_flight_plan(plan: Dictionary) -> void:
	var destination := str(plan.get("destination", ""))
	if destination == "" or menu == null or not is_instance_valid(menu):
		return
	if not bool(menu.call("apply_airport_plan", destination)):
		airport_hub.visible = true
		airport_hub.call("_open_planner")
		return
	# План сохраняется в профиле; час вылета управляет освещением сцены полёта.
	Sim.g("game_opt", "\"airportFlightPlan\",%s" % JSON.stringify(plan))
	Sim.persist()
	var clock := str(plan.get("time", "12:00")).split(":")
	if clock.size() == 2:
		var hour := int(clock[0])
		if hour >= 7 and hour < 17:
			tod = 0
		elif (hour >= 5 and hour < 7) or (hour >= 17 and hour < 21):
			tod = 1
		else:
			tod = 2
	_open_airport_hub_screen("select")

func _open_airport_hub_screen(screen: String) -> void:
	if airport_hub != null and is_instance_valid(airport_hub): airport_hub.visible = true
	if menu != null and is_instance_valid(menu):
		menu.open_external_screen(screen, Callable(self, "_return_to_airport_hub"))

func _return_to_airport_hub() -> void:
	if airport_hub != null and is_instance_valid(airport_hub):
		airport_hub.visible = true

var flight_load_layer: CanvasLayer
var flight_load_label: Label
var flight_load_bar: ProgressBar

func _flight_load_show(message: String, value: float) -> void:
	if flight_load_layer == null or not is_instance_valid(flight_load_layer):
		flight_load_layer = CanvasLayer.new()
		flight_load_layer.layer = 90
		add_child(flight_load_layer)
		var bg := ColorRect.new()
		bg.color = Color(0.015, 0.035, 0.075, 1.0)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		flight_load_layer.add_child(bg)
		var video := VideoStreamPlayer.new()
		video.name = "AirportLoadingBackground"
		video.stream = load("res://assets/ui/loading.ogv")
		video.loop = true
		video.expand = true
		video.volume_db = -80.0
		video.set_anchors_preset(Control.PRESET_FULL_RECT)
		video.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flight_load_layer.add_child(video)
		video.play()
		var shade := ColorRect.new()
		shade.color = Color(0.015, 0.025, 0.055, 0.68)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flight_load_layer.add_child(shade)
		var title := Label.new()
		title.text = "PILOT SIMULATOR"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.anchor_left = 0.05
		title.anchor_right = 0.95
		title.anchor_top = 0.22
		title.anchor_bottom = 0.30
		title.add_theme_font_size_override("font_size", 30)
		title.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
		flight_load_layer.add_child(title)
		var panel := PanelContainer.new()
		panel.anchor_left = 0.045
		panel.anchor_right = 0.955
		panel.anchor_top = 0.36
		panel.anchor_bottom = 0.66
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.035, 0.065, 0.11, 0.88)
		style.border_color = Color(0.28, 0.48, 0.68, 0.75)
		style.set_border_width_all(1)
		style.set_corner_radius_all(18)
		style.content_margin_left = 24.0
		style.content_margin_right = 24.0
		style.content_margin_top = 20.0
		style.content_margin_bottom = 20.0
		panel.add_theme_stylebox_override("panel", style)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 18)
		panel.add_child(box)
		flight_load_label = Label.new()
		flight_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		flight_load_label.add_theme_font_size_override("font_size", 25)
		flight_load_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
		box.add_child(flight_load_label)
		flight_load_bar = ProgressBar.new()
		flight_load_bar.custom_minimum_size = Vector2(0, 22)
		flight_load_bar.max_value = 100.0
		flight_load_bar.show_percentage = true
		box.add_child(flight_load_bar)
		var hint := Label.new()
		hint.text = "Подождите, подготавливаем аэропорт и мир полёта"
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size", 15)
		hint.add_theme_color_override("font_color", Color(0.68, 0.79, 0.91))
		box.add_child(hint)
		flight_load_layer.add_child(panel)
	flight_load_label.text = message
	flight_load_bar.value = value
func _flight_load_hide() -> void:
	if flight_load_layer != null and is_instance_valid(flight_load_layer):
		flight_load_layer.queue_free()
	flight_load_layer = null
	flight_load_label = null
	flight_load_bar = null

func _start(to := "", drill := ""):
	if _flight_starting:
		push_warning("Flight start ignored: another start is already running.")
		return
	if airport_hub != null and is_instance_valid(airport_hub): airport_hub.visible = false
	_flight_starting = true
	_flight_stage = "sim_begin"
	var report_node := get_node_or_null("Report")
	if report_node != null: report_node.note("Запуск рейса: начало; пункт назначения=%s, режим=%s" % [str(to), str(drill)])
	_flight_load_show("Подготавливаем рейс…", 3.0)
	await get_tree().process_frame
	var r := Sim.begin(to, drill)
	if r.is_empty():
		_flight_stage = "sim_begin_failed"
		if report_node != null: report_node.note("ОШИБКА запуска: Sim.begin вернул пустой результат; маршрут=%s, режим=%s" % [str(to), str(drill)])
		_flight_starting = false
		_flight_load_hide()
		_show_menu()
		if menu != null and is_instance_valid(menu):
			menu.show_start_error("Не удалось начать рейс. Проверьте выбранный самолёт и аэропорт.")
		push_warning("Flight start aborted: Sim.begin returned an empty result.")
		return
	_flight_stage = "world_setup"
	if report_node != null: report_node.note("Симулятор создал рейс; аэропортов=%d" % int(r.get("aps", []).size()))
	# Меню закрываем только после успешного ответа симулятора.
	if menu != null and is_instance_valid(menu):
		menu.close()
	var hub_state: Dictionary = Sim.g("game_hub")
	_flight_opts = (hub_state.get("opts", {}) as Dictionary).duplicate()
	hud.reset_checklist()
	world.visible = false
	world.cam_mode = 1
	for ua in _user_args:
		if ua.begins_with("--cam="):
			world.cam_mode = clampi(int(ua.substr(6)), 0, 7)
	var pid: String = str(hub_state.get("plane", "a320"))
	for ua in _user_args:
		if ua.begins_with("--plane="): pid = ua.substr(8)
	var col := Color.WHITE
	for p in Sim.data.planes:
		if p.id == pid: col = Color(str(p.color))
	_flight_load_show("Загружаем самолёт и кабину…", 18.0)
	await get_tree().process_frame
	_flight_stage = "build_plane"
	if report_node != null: report_node.note("Загрузка модели самолёта: %s" % pid)
	world.build_plane(pid, col)
	await get_tree().process_frame
	world.ckp.configure(pid)
	world.cam.make_current()
	world.ckp.set_active(true)
	_flight_load_show("Подготавливаем аэропорт…", 38.0)
	await get_tree().process_frame
	_flight_stage = "build_airports"
	if report_node != null: report_node.note("Построение аэропортов: %d" % int(r.aps.size()))
	await world.set_airports(r.aps, float(r.brg), func(message: String, value: float) -> void:
		_flight_load_show(message, value)
	)
	_flight_load_show("Настраиваем стоянку и маршрут руления…", 53.0)
	await get_tree().process_frame
	# настоящая схема: стоянка, маршрут руления, асфальт и здания уходят в симулятор
	var real_ground := false
	_arr_ground_key = ""
	_route_t = 0.0
	if r.aps.size() >= 2:
		var dep_data: Dictionary = world.ground_data(str(r.aps[0].id), float(r.aps[0].hd), "dep")
		if not dep_data.is_empty():
			real_ground = Sim.g("sim_set_ground", JSON.stringify(dep_data)) == true
		_send_arrival_ground(str(r.aps[1].id), float(r.aps[1].hd))
	var departure_stand: Dictionary = {} if real_ground else world.departure_spawn_data()
	_flight_load_show("Настраиваем освещение аэропорта…", 54.0)
	await get_tree().process_frame
	if not departure_stand.is_empty():
		var stand_applied: bool = Sim.g("sim_set_airport_spawn", JSON.stringify(departure_stand)) == true
		if report_node != null:
			report_node.note("Точка старта: %s; стоянка %s; OSM snap=%s" % [str(departure_stand.get("airport", "")), str(departure_stand.get("stand_ref", "")), str(stand_applied)])
	await get_tree().process_frame
	_flight_load_show("Настраиваем погоду и время суток…", 55.0)
	await get_tree().process_frame
	world.set_tod(int(r.tod) if tod < 0 else tod)
	snd_opt = bool(_flight_opts.get("sound", true)); snd.on = snd_opt; snd.eng_vol = float(_flight_opts.get("engVol", 0.8)) / 0.8; snd.emg_vol = float(_flight_opts.get("emgVol", 0.8)) / 0.8; snd.amb_vol = float(_flight_opts.get("ambVol", 0.8)) / 0.8; snd.sys_vol = float(_flight_opts.get("sysVol", 0.8)) / 0.8; hud.set_pause(false); hud.set_lefty(bool(_flight_opts.get("lefty", false)))
	hud.mode = int(_flight_opts.get("mode", 0))
	var qual: int = int(_flight_opts.get("quality", 1)) if not "--low" in _user_args else 0
	if "--high" in _user_args: qual = 2
	if "--ultra" in _user_args: qual = 3
	if OS.has_feature("arm32"): qual = 0
	world.set_quality(qual)
	world.geo.trees_on = qual >= 1
	world.bld.procedural_on = bool(_flight_opts.get("fakebld", true))
	_flight_load_show("Загружаем окружение…", 56.0)
	await get_tree().process_frame
	_flight_stage = "load_environment"
	if report_node != null: report_node.note("Загрузка окружения и зданий")
	if not "--noboot" in _user_args: world.bld.fast_load(7.0)
	_apply_poi(false)
	world.tiles.set_enabled(bool(_flight_opts.get("sat", true)) and qual >= 1)
	await get_tree().process_frame
	var lo0 := 999.0; var lo1 := -999.0; var la0 := 999.0; var la1 := -999.0
	for a in r.aps:
		lo0 = minf(lo0, float(a.lon)); lo1 = maxf(lo1, float(a.lon)); la0 = minf(la0, float(a.lat)); la1 = maxf(la1, float(a.lat))
	world.set_cities(Sim.g("sim_cities", JSON.stringify({"lo0": lo0 - 4.0, "lo1": lo1 + 4.0, "la0": la0 - 3.0, "la1": la1 + 3.0})))
	var air_start: bool = bool(r.get("air", false))
	var selected_services: Dictionary = r.get("services", {})
	world.configure_board_services(selected_services)
	var has_selected_services := false
	for service_enabled in selected_services.values():
		if bool(service_enabled): has_selected_services = true; break
	board_left = world.BOARD_T if has_selected_services and dbg == "" and not air_start else 0.0
	rec.clear(); prof.clear(); rec_t = 0.0; prof_t = 0.0; replaying = false
	if not air_start: Sim.ctl({"thr": 0.0, "brake": true})
	if dbg != "": Sim.vm.eval("sim_debug(%s)" % dbg, "dbg")
	var thr0: float = float(r.get("thr", 0.0)) if air_start else 0.0
	hud.thr = [thr0, thr0]
	hud.visible = true
	playing = true; acc = 0.0; end_t = 0.0
	_flight_stage = "ready"
	_flight_starting = false
	if report_node != null: report_node.note("Рейс запущен успешно; камера=%d" % world.cam_mode)
	world.visible = true
	hud.pads.queue_redraw()
	_flight_load_show("Рейс готов. Приятного полёта!", 100.0)
	await get_tree().process_frame
	_flight_load_hide()
	if "--cabin" in _user_args: _cabin.call_deferred()

var cabin: Node
func _cabin() -> void:
	if cabin != null or not playing or hud.paused: return
	cabin = load("res://cabin.gd").new(); add_child(cabin); hud.visible = false
	cabin.closed.connect(func(): cabin = null; hud.visible = playing)
	cabin.start(world, hud)

var viewer := false
var belt_ov := -1
func _seatbelt_sign(on: bool) -> void:
	belt_ov = 1 if on else 0
func _view(id: String) -> void:
	Sim.g("game_view_plane", JSON.stringify(id))
	viewer = true
	_start("", "none")
	if not playing: viewer = false; Sim.g("game_view_end"); menu.open("hub"); return
	world.show_broken(id, Sim.g("game_broken", JSON.stringify(id)))
	board_left = 0.0; world.inspection_mode = true; world.cam_mode = 0; hud.viewer = true; hud.set_viewer(true); world.orbit = 35.0
	world.svc_reset(); world.svc_manual = true; world.board_tick(true, 0.0)
	for a in _user_args:
		if a.begins_with("--oview="):
			var q := a.substr(8).split(","); world.orbit = float(q[0]); world.orbit_up = float(q[1]); world.orbit_d = float(q[2])
		if a.begins_with("--lamps="):
			for k in a.substr(8).split(","): hud._lamp(k)
		if a.begins_with("--svc="): for k in a.substr(6).split(","): hud._svc(k); if k != "walk": world.svc[k] = 1.0

func _viewer_exit() -> void:
	if is_instance_valid(coach): coach.queue_free(); coach = null
	viewer = false; world.inspection_mode = false; world.svc_manual = false; playing = false; hud.set_viewer(false); hud.visible = false; world.visible = false; world.cam_mode = 1
	Sim.g("game_view_end"); menu.open("hub")

func _to_menu():
	if viewer: _viewer_exit(); return
	if playing:
		_end_flight()
	else:
		_show_menu()

func _end_flight():
	world.ckp.set_active(false)
	if is_instance_valid(coach): coach.queue_free(); coach = null
	if cabin != null: cabin._close()
	playing = false; hud.visible = false
	var rp = get_node_or_null("Report"); if rp: rp.where = "меню"; rp.note("конец полёта")
	var r := Sim.finish()
	last_r = r; menu.profile = prof.duplicate(); menu.has_replay = rec.size() > 20
	world.visible = false
	menu.show_result(r)

var end_t := 0.0
var screen_arg := ""
var last_atc := ""
func _download_update() -> String:
	var tag: String = menu.upd_url.get_file()
	var bc := ConfigFile.new(); bc.load("res://build.cfg")
	var url := "https://github.com/andresok130211-blip/Pilot-simulator-/releases/download/%s/%s" % [tag, str(bc.get_value("b", "apk", "pilot-sim-3d.apk"))]
	if OS.get_name() == "Android" and Engine.has_singleton("AndroidRuntime"):
		var act = Engine.get_singleton("AndroidRuntime").getActivity()
		var uri_c = JavaClassWrapper.wrap("android.net.Uri")
		var req_c = JavaClassWrapper.wrap("android.app.DownloadManager$Request")
		if act != null and uri_c != null and req_c != null:
			var req = req_c.Request(uri_c.parse(url))
			req.setTitle("Pilot Sim 3D — обновление")
			req.setNotificationVisibility(1)
			req.setMimeType("application/vnd.android.package-archive")
			req.setDestinationInExternalPublicDir("Download", "PilotSim.apk")
			var dm = act.getSystemService("download")
			if dm != null:
				dm.enqueue(req)
				return "Скачивание началось. Когда загрузится — нажмите на уведомление «Pilot Sim 3D — обновление» и выберите «Установить»"
	OS.shell_open(url)
	return "Открыл загрузку в браузере. После скачивания откройте файл и установите"
func _check_update() -> void:
	var bc := ConfigFile.new()
	if bc.load("res://build.cfg") != OK:
		push_warning("Update check: res://build.cfg is missing")
		return
	if int(bc.get_value("b", "store", 0)) == 1: return
	var mine := int(bc.get_value("b", "num", 0))
	var tag := str(bc.get_value("b", "tag", "godot-preview"))
	var hr := HTTPRequest.new()
	hr.timeout = 20.0
	hr.max_redirects = 5
	add_child(hr)
	hr.request_completed.connect(func(result, code, _headers, rb):
		hr.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			push_warning("Update check failed: result=%s HTTP=%s" % [result, code])
			return
		var parsed = JSON.parse_string(rb.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			push_warning("Update check: invalid GitHub release response")
			return
		var release_text := str(parsed.get("body", "")) + " " + str(parsed.get("name", ""))
		var m := RegEx.create_from_string("(?i)build\\s*(\\d+)").search(release_text)
		if m == null:
			push_warning("Update check: release build number not found")
			return
		var latest := int(m.get_string(1))
		if latest > mine and is_instance_valid(menu):
			menu.upd_num = latest
			menu.upd_url = "https://github.com/andresok130211-blip/Pilot-simulator-/releases/tag/" + tag
			if menu.scr == "hub":
				menu._render()
	)
	var err := hr.request(
		"https://api.github.com/repos/andresok130211-blip/Pilot-simulator-/releases/tags/" + tag,
		["User-Agent: PilotSim", "Accept: application/vnd.github+json"]
	)
	if err != OK:
		hr.queue_free()
		push_warning("Update check could not start: %s" % error_string(err))
var atc_voice_id := ""
func _atc_voice(s: Dictionary) -> void:
	var ms: Array = s.get("msgs", [])
	var cur := ""
	var speaker := ""
	for m in ms:
		var line := str(m)
		if line.begins_with("📻"):
			cur = line.substr(2).strip_edges(); speaker = "atc"
		elif line.begins_with("🧑‍✈️"):
			cur = line.substr(2).strip_edges(); speaker = "pilot"
		elif line.begins_with("🎧"):
			cur = line.substr(2).strip_edges(); speaker = "copilot"
	if cur == "" or cur == last_atc: return
	last_atc = cur
	if snd != null and is_instance_valid(snd) and speaker != "copilot":
		snd.radio_chirp(speaker == "pilot")
	if not bool(_flight_opts.get("atcVoice", true)) or "--auto" in _user_args: return
	# Второй пилот остаётся в субтитрах, чтобы не перегружать радиоэфир.
	if speaker == "copilot": return
	var clip := ""
	var lower := cur.to_lower()
	if speaker == "pilot":
		if lower.contains("руление"): clip = "res://assets/audio/pilot_taxi.wav"
		elif lower.contains("взлёт"): clip = "res://assets/audio/pilot_takeoff.wav"
		elif lower.contains("посадку"): clip = "res://assets/audio/pilot_landing.wav"
	elif speaker == "atc":
		if lower.contains("остановитесь. впереди другой самолёт"): clip = "res://assets/audio/atc_stop.wav"
		elif lower.contains("полоса занята") or lower.contains("ожидайте"): clip = "res://assets/audio/atc_wait_runway.wav"
		elif lower.contains("взлёт разреш"): clip = "res://assets/audio/atc_takeoff.wav"
		elif lower.contains("посадку разрешаю"): clip = "res://assets/audio/atc_landing.wav"
		elif lower.contains("руление разрешаю"): clip = "res://assets/audio/atc_taxi.wav"
		elif lower.contains("снижайтесь") or lower.contains("посадочную прямую"): clip = "res://assets/audio/atc_approach.wav"
		elif lower.contains("уход на второй круг"): clip = "res://assets/audio/atc_go_around.wav"
	if clip != "" and speko_voice:
		var stream := load(clip) as AudioStream
		if stream:
			speko_voice.stop(); speko_voice.stream = stream
			speko_voice.volume_db = linear_to_db(clampf(float(_flight_opts.get("atcVol", 0.8)), 0.0, 1.0))
			speko_voice.play()
			return
	if atc_voice_id == "":
		var vs := DisplayServer.tts_get_voices_for_language("ru")
		atc_voice_id = str(vs[0]) if vs.size() > 0 else "-"
	if atc_voice_id != "-":
		DisplayServer.tts_stop()
		DisplayServer.tts_speak(cur, atc_voice_id, int(clampf(float(_flight_opts.get("atcVol", 0.8)), 0.0, 1.0) * 100.0), 1.0, 1.0)
var board_left := 0.0
var snd
var speko_voice: AudioStreamPlayer
var endat := 2.0
var rec: Array = []        # кадры для повтора
var prof: Array = []       # высота по времени для графика
var rec_t := 0.0
var prof_t := 0.0
var last_r := {}
var replaying := false
var rp_i := 0.0
var rp_lb: Label
var rp_speed := 1.0
var snd_opt := true
var airport_audio_clock := 0.0
var airport_audio_mix := 0.0
var taps := []   # отладка: --tap=x,y,t (касание), --drag=x,y,x2,y2,t

func _update_airport_ambience(s: Dictionary, delta: float) -> void:
	airport_audio_clock += maxf(delta, 0.0)
	if airport_audio_clock >= 0.6:
		airport_audio_clock = 0.0
		var lat := float(s.get("lat", 0.0))
		var lon := float(s.get("lon", 0.0))
		var nearest_sq := 1.0e20
		for ap in Sim.data.airports:
			if not (ap is Dictionary): continue
			var dx := (float(ap.lon) - lon) * 111320.0 * cos(deg_to_rad(lat))
			var dz := (float(ap.lat) - lat) * 110574.0
			nearest_sq = minf(nearest_sq, dx * dx + dz * dz)
		var proximity := clampf(1.0 - sqrt(nearest_sq) / 7200.0, 0.0, 1.0)
		var ground_factor := 1.0 if bool(s.get("onGround", false)) else 0.16 * clampf(1.0 - float(s.get("alt", 0.0)) / 2200.0, 0.0, 1.0)
		airport_audio_mix = proximity * ground_factor
	if snd != null and is_instance_valid(snd):
		snd.airport_mix = airport_audio_mix

func _process(delta: float) -> void:
	if not ready_ok: return
	t_all += delta
	if t_all > 6.0 and "--report" in _user_args:
		print(get_node("Report").copy()); get_tree().quit()
	if shot != "" and t_all > shot_t and (playing or screen_arg != ""):
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()
	if "--endtest" in _user_args and playing and t_all > endat: _end_flight(); screen_arg = "x"
	for tp in taps:
		if t_all > float(tp[2]) and tp.size() == 3:
			tp.append("x")
			for pr in [true, false]:
				var ev := InputEventScreenTouch.new(); ev.index = 0; ev.pressed = pr; ev.position = Vector2(float(tp[0]), float(tp[1])); Input.parse_input_event(ev)
	if replaying: _replay_tick(delta)
	if not playing:
		snd.eng = 0.0; snd.warn = false; return
	var dt: float = minf(delta, 0.1)
	var w: float = 0.0
	if hud.paused: pass
	elif viewer: pass
	elif board_left > 0.0: board_left -= delta
	else: w = Sim.step(dt)
	var s := Sim.state()
	_atc_voice(s)
	if is_instance_valid(world.push_tug): world.push_tug.visible = int(s.get("push", 0)) == 1 and bool(world.board_services.get("tug", false))
	if s.is_empty(): return
	if is_instance_valid(coach): coach.tick(s, board_left)
	world.update_state(s, dt)
	world.ai_paused = hud.paused
	# Передаём JS-ATC состояние тех же аэропортных ботов, которых видит игрок.
	var dep_rwy: Dictionary = s.get("rw0", {})
	var arr_rwy: Dictionary = s.get("rw1", {})
	Sim.g("sim_bot_runway", JSON.stringify(world.runway_ai_state(str(dep_rwy.get("id", "")), str(arr_rwy.get("id", "")))))
	# уход на запасной или смена направления полосы — пересчитываем схему прилёта
	if arr_rwy.has("hd"): _send_arrival_ground(str(arr_rwy.get("id", "")), float(arr_rwy.hd))
	_route_t -= dt
	if _route_t <= 0.0:
		_route_t = 0.35
		var route_info = Sim.g("sim_route")
		if route_info is Dictionary: world.show_taxi_route(route_info)
	if is_instance_valid(ultra):
		ultra.visible = bool(_flight_opts.get("ultra", true)) and hud.visible
		var hh := float(s.get("hdg", 0.0)); var dh := wrapf(hh - _uh, -180.0, 180.0); _uh = hh
		ultra.tick(world.cam_mode, dh / maxf(dt, 0.001), dt)
	hud.cockpit = world.cam_mode == 1
	snd.on = snd_opt and not hud.paused
	if world.crash_boom: world.crash_boom = false; snd.boom_now()
	_update_airport_ambience(s, delta)
	snd.put(s)
	hud.update_state(s)
	world.cockpit_tick(s, hud.thr, hud.roll, hud.stick, dt)
	if board_left <= 0.0 and not hud.paused:
		rec_t += delta; prof_t += delta
		if rec_t >= 0.2:
			rec_t = 0.0
			var keep := {}
			for k in ["lat", "lon", "alt", "hdg", "theta", "phi", "gear", "v", "ref"]: keep[k] = s.get(k, 0.0)
			rec.append(keep)
			if rec.size() > 6000: rec = rec.slice(1000)
		if prof_t >= 5.0: prof_t = 0.0; prof.append(float(s.get("alt", 0.0)))
	if s.get("done", false) and world.cam_mode == 0: world.orbit += delta * 16.0
	if world.svc_manual: world.svc_tick(delta)
	else: world.board_tick(board_left > 0.0, world.BOARD_T - board_left)
	hud.boarding(board_left)
	if s.get("done", false):
		end_t += delta
		var cr: bool = s.get("res", null) is Dictionary and str((s.res as Dictionary).get("kind", "")) == "crash"
		if end_t > (7.0 if cr else 3.0): _end_flight()

func _apply_poi(fetch: bool) -> void:
	var t := str(Sim.g("game_hub").opts.get("poi", "")).replace(";", ",")
	var p := t.split(",")
	if p.size() != 2 or not p[0].strip_edges().is_valid_float() or not p[1].strip_edges().is_valid_float():
		world.bld.set_poi(999.0, 0.0); return
	var la := p[0].strip_edges().to_float(); var lo := p[1].strip_edges().to_float()
	world.bld.set_poi(lo, la)
	if fetch: world.bld.prefetch(lo, la)

# [build] Build after removing aircraft inspection

# [build] APK release requested by user after fixing the obsolete validation gate.

var _arr_ground_key := ""
var _route_t := 0.0
func _send_arrival_ground(id: String, hd: float) -> void:
	var key := id + "|" + str(roundi(hd / 90.0) % 4)
	if key == _arr_ground_key: return
	_arr_ground_key = key
	var data: Dictionary = world.ground_data(id, hd, "arr")
	if not data.is_empty(): Sim.g("sim_set_ground", JSON.stringify(data))
