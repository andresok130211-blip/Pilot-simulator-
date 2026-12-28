extends CanvasLayer
# Интерфейс полёта: приборы, органы управления касанием, кнопки, сообщения.
signal exit_pressed
signal cabin_pressed
signal settings_pressed
var info: Label
var topbar: Label
var svcbar: VBoxContainer
var wipers: Control
var appanel: PanelContainer
var ground_service_panel: PanelContainer
var ground_service_button: Button
var cockpit_service_button: Button
var cockpit_power_button: Button
var power_panel: PanelContainer
var power_status_label: Label
var ap_lbl := {}
var hint: Label
var log_l: Label
var evbox: Label
var radio_caption: Label
var radio_caption_bg: Panel
var checklist_panel: PanelContainer
var cockpit_help_panel: PanelContainer
var checklist_progress_label: Label
var checklist_state := {}
var checklist_buttons := {}
var dmgbox: Label
var alert: Label
var knob_it := {}
var knob_acc := {}
var pads: Control
var thr := [0.0, 0.0]
var linked := true
var fingers := {}
var viewer := false
var look_mv := {}
var look_p0 := {}
var ckbar: HBoxContainer
var ctlbar: HBoxContainer
var lightp: Control
var lamp_btn := {}
var lamp_on := {}
var y_org := Vector2(1120, 470)
var yoke_knob := Vector2.ZERO
var stick := 0.0
var rud := 0.0   # ползунок: на земле — носовое колесо, в воздухе — руль направления
var roll := 0.0
var btn := {}
var rows: Control
var ev_row: HBoxContainer
var flash_rect: ColorRect
var toast: Label
var toast_t := 0.0
var last_ev_keys := ""
var instr: Control
var mode := 0
var cockpit := false
var altp: PanelContainer
var altp_v: VBoxContainer
var camera_adjust_panel: PanelContainer

const WARN := {"pullup": "ВЫТЯГИВАЙТЕ!", "gear": "ВЫПУСТИТЕ ШАССИ!", "sink": "СЛИШКОМ БЫСТРО СНИЖАЕМСЯ", "terrain": "ЗЕМЛЯ ВПЕРЕДИ! НАБЕРИТЕ ВЫСОТУ", "stall": "МАЛАЯ СКОРОСТЬ!",
	"over": "ПРЕВЫШЕНИЕ СКОРОСТИ", "flaps": "ЗАКРЫЛКИ!", "fuel0": "ТОПЛИВО ЗАКОНЧИЛОСЬ", "lowfuel": "МАЛО ТОПЛИВА", "elec": "НЕТ ЭЛЕКТРОПИТАНИЯ", "elec_dc": "ОТКАЗ ШИНЫ DC", "elec_ac": "ОТКАЗ ШИНЫ AC", "battery_low": "НИЗКИЙ ЗАРЯД АККУМУЛЯТОРА", "hydpress": "НИЗКОЕ ДАВЛЕНИЕ ГИДРАВЛИКИ", "bleed": "НЕТ ПОДАЧИ ВОЗДУХА В САЛОН", "cabin_alt": "ВЫСОТА В КАБИНЕ", "fuelpump": "НИЗКОЕ ДАВЛЕНИЕ ТОПЛИВА", "rat_low": "RAT: РАСКРУТКА АВАРИЙНОГО ГЕНЕРАТОРА", "rat_deployed": "RAT ВЫПУЩЕНА — АВАРИЙНОЕ ПИТАНИЕ", "hydreserve": "РАБОТАЕТ РЕЗЕРВ ГИДРОАККУМУЛЯТОРА", "oxy": "НЕМЕДЛЕННО ВКЛЮЧИТЕ КИСЛОРОД"}
func _lbl(size := 20) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(text: String, act: String, w := 128.0) -> Button:
	var b := Button.new()
	b.text = text; b.custom_minimum_size = Vector2(w, 56 if w > 100 else 48)
	b.add_theme_font_size_override("font_size", 17 if w > 100 else 12)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.09, 0.11, 0.2, 0.88); sb.set_corner_radius_all(11); sb.border_color = Color(0.45, 0.55, 0.8, 0.5); sb.set_border_width_all(1)
	sb.content_margin_left = 2; sb.content_margin_right = 2; sb.content_margin_top = 2; sb.content_margin_bottom = 2
	for st in ["normal", "hover", "pressed", "disabled"]: b.add_theme_stylebox_override(st, sb)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func(): _on_act(act))
	return b

var _ck_prev := false
var radio_p: PanelContainer
var ecam_page := "STATUS"
var last_s := {}
func _ecam_add_card(parent: Container, title_text: String, raw_value: Variant, max_value: float, unit: String, accent: Color) -> void:
	var numeric := float(raw_value) if raw_value is int or raw_value is float else -1.0
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.075, 0.10, 0.98)
	panel_style.border_color = accent
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(5)
	panel_style.content_margin_left = 8
	panel_style.content_margin_right = 8
	panel_style.content_margin_top = 5
	panel_style.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", panel_style)
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 3)
	panel.add_child(content)
	var heading := _lbl(12)
	heading.text = title_text
	heading.add_theme_color_override("font_color", accent)
	content.add_child(heading)
	var reading := _lbl(15)
	reading.text = str(roundi(numeric)) + unit if numeric >= 0.0 else "НЕТ ДАННЫХ"
	content.add_child(reading)
	if max_value > 0.0:
		var gauge := ProgressBar.new()
		gauge.min_value = 0.0
		gauge.max_value = max_value
		gauge.value = clampf(numeric, 0.0, max_value) if numeric >= 0.0 else 0.0
		gauge.show_percentage = false
		gauge.custom_minimum_size = Vector2(90, 9)
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0.12, 0.14, 0.17)
		var fill_style := StyleBoxFlat.new()
		fill_style.bg_color = accent if numeric >= 0.0 else Color(0.38, 0.40, 0.43)
		gauge.add_theme_stylebox_override("background", track)
		gauge.add_theme_stylebox_override("fill", fill_style)
		content.add_child(gauge)

func _ecam_add_flow_row(parent: VBoxContainer, source_text: String, destination_text: String, active: bool, detail: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var source := _lbl(12)
	source.text = source_text
	source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(source)
	var route := _lbl(14)
	route.text = "━━━━▶" if active else "┄┄┄○"
	route.add_theme_color_override("font_color", Color(0.20, 0.88, 0.48) if active else Color(0.48, 0.52, 0.58))
	row.add_child(route)
	var destination := _lbl(12)
	destination.text = destination_text
	destination.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	destination.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(destination)
	var state := _lbl(10)
	state.text = detail
	state.add_theme_color_override("font_color", Color(0.35, 0.88, 0.52) if active else Color(0.62, 0.65, 0.70))
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(state)

func _ecam_add_bar(parent: VBoxContainer, title_text: String, raw_value: Variant, max_value: float, unit: String, fill_color: Color) -> void:
	var numeric := float(raw_value) if raw_value is int or raw_value is float else -1.0
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	parent.add_child(row)
	var caption := _lbl(12)
	caption.text = title_text + ": " + (str(roundi(numeric)) + unit if numeric >= 0.0 else "НЕТ ДАННЫХ")
	row.add_child(caption)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = maxf(1.0, max_value)
	bar.value = clampf(numeric, 0.0, bar.max_value) if numeric >= 0.0 else 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(360, 12)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.10, 0.13, 0.17, 1.0)
	track.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color if numeric >= 0.0 else Color(0.38, 0.40, 0.43, 1.0)
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)

func _ecam_switch_text(data: Dictionary, key: String) -> String:
	if not data.has(key) or data[key] == null:
		return "НЕТ ДАННЫХ"
	return "ВКЛ" if bool(data[key]) else "ВЫКЛ"

func toggle_radio():
	if radio_p and radio_p.visible: radio_p.visible = false; return
	if radio_p: radio_p.queue_free()
	radio_p = PanelContainer.new()
	radio_p.position = Vector2(420, 72)
	radio_p.custom_minimum_size = Vector2(440, 0)
	add_child(radio_p)
	var scroll := ScrollContainer.new(); scroll.custom_minimum_size = Vector2(440, 600); scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; radio_p.add_child(scroll)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 5); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(v)
	var title := _lbl(21); title.text = "РАДИОСВЯЗЬ / ATC"; v.add_child(title)
	var gnd: bool = bool(last_s.get("onGround", true)) and not bool(last_s.get("air", false))
	var air: bool = bool(last_s.get("air", false)) and not bool(last_s.get("onGround", false))
	var phase := "ЗЕМЛЯ" if gnd else ("ПОЛЁТ" if air else "ПОСЛЕ ПОСАДКИ")
	var phase_label := _lbl(14); phase_label.text = "Фаза: " + phase + "   •   121.900 / игровая частота"; v.add_child(phase_label)
	var ils_data: Dictionary = last_s.get("ils", {}) if last_s.get("ils", {}) is Dictionary else {}
	var ils_title := _lbl(18); ils_title.text = "NAV1 / ILS — УЧЕБНЫЙ ПРИЁМНИК"; v.add_child(ils_title)
	var ils_freq := _lbl(15); ils_freq.text = "NAV1: %.2f MHz    СТАНЦИЯ: %.2f MHz" % [float(ils_data.get("nav1Freq", 110.30)), float(ils_data.get("stationFreq", 110.30))]; v.add_child(ils_freq)
	var ils_status := _lbl(13); ils_status.text = "СИГНАЛ: " + ("ЗАХВАЧЕН" if bool(ils_data.get("available", false)) else ("НЕВЕРНАЯ ЧАСТОТА" if bool(ils_data.get("inRange", false)) and not bool(ils_data.get("tuned", false)) else "НЕТ СИГНАЛА")); v.add_child(ils_status)
	var ils_controls := HBoxContainer.new(); ils_controls.add_theme_constant_override("separation", 6); v.add_child(ils_controls)
	var nav_down := _button("NAV1 − 0.05", "nav1-", 130); nav_down.custom_minimum_size = Vector2(130, 40); ils_controls.add_child(nav_down)
	var nav_up := _button("NAV1 + 0.05", "nav1+", 130); nav_up.custom_minimum_size = Vector2(130, 40); ils_controls.add_child(nav_up)
	var ils_note := _lbl(11); ils_note.text = "Частоты назначаются генератором игры и не соответствуют реальным аэродромным частотам."; ils_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(ils_note)
	var ecam_heading := _lbl(18); ecam_heading.text = "ECAM — СИСТЕМНАЯ ИНДИКАЦИЯ"; v.add_child(ecam_heading)
	var page_row := HBoxContainer.new(); page_row.add_theme_constant_override("separation", 3); v.add_child(page_row)
	for page in ["STATUS", "ENG", "ELEC", "HYD", "FUEL", "AIR", "ANTI-ICE"]:
		var page_button := _button(page, "radio_page:" + page, 54)
		page_button.custom_minimum_size = Vector2(54, 38)
		page_row.add_child(page_button)
	var page_title := _lbl(15); page_title.text = "СТРАНИЦА: " + ecam_page; v.add_child(page_title)
	var page_lines: Array = []
	var page_bars: Array = []
	var page_cards: Array = []
	var elec_data: Dictionary = last_s.get("elec", {}) if last_s.get("elec", {}) is Dictionary else {}
	var systems_data: Dictionary = last_s.get("systems", {}) if last_s.get("systems", {}) is Dictionary else {}
	var hyd_data: Dictionary = systems_data.get("hyd", {}) if systems_data.get("hyd", {}) is Dictionary else {}
	var fuel_data: Dictionary = systems_data.get("fuel", {}) if systems_data.get("fuel", {}) is Dictionary else {}
	var air_data: Dictionary = systems_data.get("air", {}) if systems_data.get("air", {}) is Dictionary else {}
	var anti_data: Dictionary = systems_data.get("anti", {}) if systems_data.get("anti", {}) is Dictionary else {}
	match ecam_page:
		"ENG":
			var engines: Array = last_s.get("eng", []) if last_s.get("eng", []) is Array else []
			page_lines.append("Двигатель №1: " + (str(engines[0]) if engines.size() > 0 else "НЕТ ДАННЫХ"))
			page_lines.append("Двигатель №2: " + (str(engines[1]) if engines.size() > 1 else "НЕТ ДАННЫХ"))
			page_lines.append("Расход топлива: " + str(last_s.get("fuelFlowKgH", "НЕТ ДАННЫХ")) + " кг/ч")
			page_lines.append("Топливо: " + str(last_s.get("fuel", "НЕТ ДАННЫХ")) + " кг")
		"ELEC":
			page_bars.append(["Заряд аккумулятора", elec_data.get("batteryCharge", null), 100.0, "%", Color(0.20, 0.78, 0.88)])
			page_bars.append(["Нагрузка электросистемы", elec_data.get("loadPct", null), 100.0, "%", Color(0.35, 0.68, 0.92)])
			page_bars.append(["Мощность RAT", elec_data.get("ratPowerPct", null), 100.0, "%", Color(0.72, 0.58, 0.92)])
			page_bars.append(["Запуск APU", elec_data.get("apuStartProgress", null), 100.0, "%", Color(0.30, 0.76, 0.62)])
			page_lines.append("Напряжение: " + str(elec_data.get("voltage", "НЕТ ДАННЫХ")) + " В")
			page_lines.append("Аккумулятор: " + str(elec_data.get("batteryCharge", "НЕТ ДАННЫХ")) + "%")
			for key in ["battery", "externalPower", "apuGen", "engineGen1", "engineGen2", "dcBus", "acBus", "essentialBus", "emergencyPower", "ratDeployed", "loadShed"]:
				page_lines.append(key + ": " + _ecam_switch_text(elec_data, key))
		"HYD":
			page_cards.append(["GREEN", hyd_data.get("green", null), 3000.0, " ед. модели", Color(0.20, 0.82, 0.48)])
			page_cards.append(["YELLOW", hyd_data.get("yellow", null), 3000.0, " ед. модели", Color(0.95, 0.72, 0.22)])
			page_cards.append(["BLUE", hyd_data.get("blue", null), 3000.0, " ед. модели", Color(0.28, 0.62, 0.98)])
			for key in ["green", "yellow", "blue", "accumulatorPressure"]:
				page_lines.append(key.to_upper() + ": " + str(hyd_data.get(key, "НЕТ ДАННЫХ")))
			for key in ["pumpGreen", "pumpYellow", "yellowElectricPump", "electricPump", "ptu", "accumulatorActive", "ratAvailable"]:
				page_lines.append(key + ": " + _ecam_switch_text(hyd_data, key))
		"FUEL":
			page_lines.append("ОБЩИЙ ОСТАТОК: " + str(last_s.get("fuel", "НЕТ ДАННЫХ")) + " кг")
			page_lines.append("СУММАРНЫЙ РАСХОД ДВИГАТЕЛЕЙ: " + str(last_s.get("fuelFlowKgH", "НЕТ ДАННЫХ")) + " кг/ч")
			var tanks: Array = last_s.get("fuelTanks", []) if last_s.get("fuelTanks", []) is Array else []
			for i in range(tanks.size()):
				var tank_name: String = ["ЛЕВЫЙ БАК", "ПРАВЫЙ БАК", "ЦЕНТРАЛЬНЫЙ БАК"][i] if i < 3 else "БАК " + str(i + 1)
				page_cards.append([tank_name, tanks[i], 0.0, " кг", [Color(0.25, 0.72, 0.95), Color(0.34, 0.82, 0.62), Color(0.92, 0.70, 0.30)][i % 3]])
			var pump_names := {"pumpLF": "Левый насос 1", "pumpLA": "Левый насос 2", "pumpRF": "Правый насос 1", "pumpRA": "Правый насос 2", "centerL": "Перекачка центр → левый", "centerR": "Перекачка центр → правый"}
			for key in ["pumpLF", "pumpLA", "pumpRF", "pumpRA", "centerL", "centerR"]:
				var pump_value: String = "ВКЛ" if bool(fuel_data.get(key, false)) else ("ВЫКЛ" if fuel_data.has(key) else "НЕТ ДАННЫХ")
				page_lines.append(str(pump_names[key]) + ": " + pump_value)
			page_lines.append("Давление подачи слева: " + str(fuel_data.get("pressureL", "НЕТ ДАННЫХ")) + " ед. модели")
			page_lines.append("Давление подачи справа: " + str(fuel_data.get("pressureR", "НЕТ ДАННЫХ")) + " ед. модели")
			page_lines.append("Перекачка из центра влево: " + ("АКТИВНА" if float(fuel_data.get("transferL", 0.0)) > 0.0 else ("НЕ АКТИВНА" if fuel_data.has("transferL") else "НЕТ ДАННЫХ")))
			page_lines.append("Перекачка из центра вправо: " + ("АКТИВНА" if float(fuel_data.get("transferR", 0.0)) > 0.0 else ("НЕ АКТИВНА" if fuel_data.has("transferR") else "НЕТ ДАННЫХ")))
			page_lines.append("CROSSFEED: " + ("ВКЛ — состояние переключателя" if bool(last_s.get("xfeed", false)) else "ВЫКЛ — состояние переключателя"))
			page_lines.append("Схема модели: БАК 1 питает двигатель 1; БАК 2 питает двигатель 2; БАК 3 — центральный, перекачка идёт в баки 1 и 2.")
			page_lines.append("Примечание: crossfeed показывается как состояние переключателя; отдельный фактический расход через него в модели не передаётся.")
		"ANTI-ICE":
			for key in ["engine1", "engine2", "wing", "probe", "window"]:
				page_lines.append(key.to_upper() + ": " + ("ВКЛ" if bool(anti_data.get(key, false)) else ("ВЫКЛ" if anti_data.has(key) else "НЕТ ДАННЫХ")))
		"AIR":
			for key in ["cabinAlt", "cabinTemp", "cabinDiff", "pressTarget", "landingAlt", "bleedPressure", "packFlow"]:
				page_lines.append(key + ": " + str(air_data.get(key, "НЕТ ДАННЫХ")))
			for key in ["bleed1", "bleed2", "apuBleed", "pack1", "pack2", "pressAuto", "outflowOpen", "oxygenOn", "oxygenDeployed"]:
				page_lines.append(key + ": " + _ecam_switch_text(air_data, key))
		_:
			var warning_list: Array = last_s.get("warnings", []) if last_s.get("warnings", []) is Array else []
			var alert_list: Array = last_s.get("alerts", []) if last_s.get("alerts", []) is Array else []
			if not warning_list.is_empty():
				var warn_banner := _lbl(14); warn_banner.text = "⚠ АКТИВНЫЕ ПРЕДУПРЕЖДЕНИЯ"; warn_banner.add_theme_color_override("font_color", Color(1.0, 0.28, 0.22)); v.add_child(warn_banner)
			page_lines.append("Активные WARN: " + (str(warning_list) if not warning_list.is_empty() else "нет"))
			page_lines.append("Активные ECAM: " + (str(alert_list) if not alert_list.is_empty() else "нет"))
			page_lines.append("Скорость: " + str(last_s.get("ias", "НЕТ ДАННЫХ")) + "   Высота: " + str(last_s.get("h", "НЕТ ДАННЫХ")) + " м")
	for line in page_lines:
		var page_line := _lbl(13); page_line.text = str(line); page_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(page_line)
	for bar_data in page_bars:
		if bar_data is Array and bar_data.size() >= 5:
			_ecam_add_bar(v, str(bar_data[0]), bar_data[1], float(bar_data[2]), str(bar_data[3]), bar_data[4])
	if not page_cards.is_empty():
		var diagram_title := _lbl(14)
		diagram_title.text = "СХЕМА СИСТЕМЫ / ТЕКУЩИЕ ПОКАЗАНИЯ"
		v.add_child(diagram_title)
		var card_row := HBoxContainer.new()
		card_row.add_theme_constant_override("separation", 5)
		card_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(card_row)
		for card_data in page_cards:
			if card_data is Array and card_data.size() >= 5:
				_ecam_add_card(card_row, str(card_data[0]), card_data[1], float(card_data[2]), str(card_data[3]), card_data[4])
	if ecam_page == "HYD":
		var hyd_flow_title := _lbl(14)
		hyd_flow_title.text = "ГИДРАВЛИЧЕСКИЕ МАРШРУТЫ / ПО ДАННЫМ МОДЕЛИ"
		v.add_child(hyd_flow_title)
		var engine_values: Array = last_s.get("eng", []) if last_s.get("eng", []) is Array else []
		var engine1_running := engine_values.size() > 0 and float(engine_values[0]) > 0.65
		var engine2_running := engine_values.size() > 1 and float(engine_values[1]) > 0.65
		var hydraulic_failure := bool(last_s.get("hyd", false))
		var green_route_known := hyd_data.has("pumpGreen") and engine_values.size() > 0 and last_s.has("hyd")
		var yellow_route_known := hyd_data.has("pumpYellow") and engine_values.size() > 1 and last_s.has("hyd")
		_ecam_add_flow_row(v, "ДВИГАТЕЛЬ 1 / PUMP GREEN", "GREEN", green_route_known and bool(hyd_data.get("pumpGreen", false)) and engine1_running and not hydraulic_failure, "Источник: двигатель 1; насос GREEN: " + _ecam_switch_text(hyd_data, "pumpGreen") + ("; двигатель работает" if engine1_running else "; двигатель не работает"))
		_ecam_add_flow_row(v, "ДВИГАТЕЛЬ 2 / PUMP YELLOW", "YELLOW", yellow_route_known and bool(hyd_data.get("pumpYellow", false)) and engine2_running and not hydraulic_failure, "Источник: двигатель 2; насос YELLOW: " + _ecam_switch_text(hyd_data, "pumpYellow") + ("; двигатель работает" if engine2_running else "; двигатель не работает"))
		var electrical_known := elec_data.has("available")
		var electrical_available := bool(elec_data.get("available", false))
		var yellow_electric_known := hyd_data.has("yellowElectricPump") and electrical_known
		_ecam_add_flow_row(v, "ЭЛЕКТРОПИТАНИЕ / YELLOW ELEC", "YELLOW", yellow_electric_known and bool(hyd_data.get("yellowElectricPump", false)) and electrical_available and not hydraulic_failure, "Электронасос YELLOW: " + _ecam_switch_text(hyd_data, "yellowElectricPump") + "; питание: " + ("ДОСТУПНО" if electrical_available else "НЕТ"))
		var blue_electric_known := hyd_data.has("electricPump") and electrical_known and elec_data.has("ratPowerPct")
		var rat_power := float(elec_data.get("ratPowerPct", 0.0)) if elec_data.has("ratPowerPct") else 0.0
		var rat_active := bool(hyd_data.get("ratAvailable", false)) and rat_power > 0.0
		var blue_electric_active := blue_electric_known and bool(hyd_data.get("electricPump", false)) and electrical_available and not rat_active and not hydraulic_failure
		_ecam_add_flow_row(v, "ЭЛЕКТРОПИТАНИЕ / BLUE ELEC", "BLUE", blue_electric_active, "Электронасос BLUE: " + _ecam_switch_text(hyd_data, "electricPump") + "; питание: " + ("ДОСТУПНО" if electrical_available else "НЕТ"))
		var rat_known := hyd_data.has("ratAvailable") and elec_data.has("ratPowerPct")
		_ecam_add_flow_row(v, "RAT / АВАРИЙНЫЙ ИСТОЧНИК", "BLUE", rat_known and rat_active and not hydraulic_failure, "RAT: " + _ecam_switch_text(hyd_data, "ratAvailable") + "; мощность: " + (str(roundi(rat_power)) + "%" if rat_known else "НЕТ ДАННЫХ"))
		var green_pressure := float(hyd_data.get("green", 0.0)) if hyd_data.has("green") else -1.0
		var yellow_pressure := float(hyd_data.get("yellow", 0.0)) if hyd_data.has("yellow") else -1.0
		var ptu_known := hyd_data.has("ptu") and green_pressure >= 0.0 and yellow_pressure >= 0.0 and last_s.has("hyd")
		var ptu_active := ptu_known and bool(hyd_data.get("ptu", false)) and not hydraulic_failure and absf(green_pressure - yellow_pressure) > 450.0
		var ptu_source := "GREEN" if green_pressure > yellow_pressure else "YELLOW"
		var ptu_target := "YELLOW" if green_pressure > yellow_pressure else "GREEN"
		_ecam_add_flow_row(v, "PTU: " + ptu_source, ptu_target, ptu_active, "PTU: " + _ecam_switch_text(hyd_data, "ptu") + "; направление выравнивания по разнице давления")
		var accumulator_known := hyd_data.has("accumulatorActive") and hyd_data.has("accumulatorPressure")
		_ecam_add_flow_row(v, "ГИДРОАККУМУЛЯТОР", "РЕЗЕРВ ДАВЛЕНИЯ", accumulator_known and bool(hyd_data.get("accumulatorActive", false)), "Состояние: " + _ecam_switch_text(hyd_data, "accumulatorActive") + "; давление: " + (str(roundi(float(hyd_data.get("accumulatorPressure", 0.0)))) + " ед. модели" if accumulator_known else "НЕТ ДАННЫХ"))
		var hyd_note := _lbl(11)
		hyd_note.text = "Стрелки показывают активные источники/направление выравнивания в упрощённой модели. Они не обозначают физическую прокладку труб или отдельные исполнительные механизмы."
		hyd_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(hyd_note)
	if ecam_page == "FUEL":
		var flow_title := _lbl(14)
		flow_title.text = "ТОПЛИВНЫЕ МАРШРУТЫ / ТЕКУЩЕЕ СОСТОЯНИЕ"
		v.add_child(flow_title)
		var left_pressure: float = float(fuel_data.get("pressureL", 0.0)) if fuel_data.has("pressureL") else -1.0
		var right_pressure: float = float(fuel_data.get("pressureR", 0.0)) if fuel_data.has("pressureR") else -1.0
		var left_transfer: float = float(fuel_data.get("transferL", 0.0)) if fuel_data.has("transferL") else -1.0
		var right_transfer: float = float(fuel_data.get("transferR", 0.0)) if fuel_data.has("transferR") else -1.0
		_ecam_add_flow_row(v, "ЛЕВЫЙ БАК", "ДВИГАТЕЛЬ 1", left_pressure > 0.0, "Давление: " + (str(left_pressure) + " ед. модели" if left_pressure >= 0.0 else "НЕТ ДАННЫХ"))
		_ecam_add_flow_row(v, "ПРАВЫЙ БАК", "ДВИГАТЕЛЬ 2", right_pressure > 0.0, "Давление: " + (str(right_pressure) + " ед. модели" if right_pressure >= 0.0 else "НЕТ ДАННЫХ"))
		_ecam_add_flow_row(v, "ЦЕНТРАЛЬНЫЙ БАК", "ЛЕВЫЙ БАК", left_transfer > 0.0, "Перекачка: " + (str(left_transfer) if left_transfer >= 0.0 else "НЕТ ДАННЫХ") + " / насос " + ("ВКЛ" if bool(fuel_data.get("centerL", false)) else ("ВЫКЛ" if fuel_data.has("centerL") else "НЕТ ДАННЫХ")))
		_ecam_add_flow_row(v, "ЦЕНТРАЛЬНЫЙ БАК", "ПРАВЫЙ БАК", right_transfer > 0.0, "Перекачка: " + (str(right_transfer) if right_transfer >= 0.0 else "НЕТ ДАННЫХ") + " / насос " + ("ВКЛ" if bool(fuel_data.get("centerR", false)) else ("ВЫКЛ" if fuel_data.has("centerR") else "НЕТ ДАННЫХ")))
		var xfeed_state := _lbl(12)
		xfeed_state.text = "CROSSFEED: " + ("ВКЛ — положение переключателя" if bool(last_s.get("xfeed", false)) else "ВЫКЛ — положение переключателя")
		xfeed_state.add_theme_color_override("font_color", Color(0.95, 0.72, 0.22) if bool(last_s.get("xfeed", false)) else Color(0.62, 0.65, 0.70))
		v.add_child(xfeed_state)
		var flow_note := _lbl(10)
		flow_note.text = "Стрелка к двигателю показывает ненулевое модельное давление подачи, а не измеренный расход топлива. Стрелка от бака 3 показывает активность модельной перекачки. Давление указано в условных единицах модели. CROSSFEED отображается только как положение переключателя: отдельный фактический поток через него модель не передаёт."
		flow_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(flow_note)
	if ecam_page == "HYD":
		var hyd_title := _lbl(14)
		hyd_title.text = "ГИДРАВЛИЧЕСКИЕ МАРШРУТЫ / ИСТОЧНИКИ ДАВЛЕНИЯ"
		v.add_child(hyd_title)
		var engine_values: Array = last_s.get("eng", []) if last_s.get("eng", []) is Array else []
		var engine_one_running := engine_values.size() > 0 and float(engine_values[0]) > 0.65
		var engine_two_running := engine_values.size() > 1 and float(engine_values[1]) > 0.65
		var green_pressure: float = float(hyd_data.get("green", 0.0)) if hyd_data.has("green") else -1.0
		var yellow_pressure: float = float(hyd_data.get("yellow", 0.0)) if hyd_data.has("yellow") else -1.0
		var blue_pressure: float = float(hyd_data.get("blue", 0.0)) if hyd_data.has("blue") else -1.0
		var accumulator_pressure: float = float(hyd_data.get("accumulatorPressure", 0.0)) if hyd_data.has("accumulatorPressure") else -1.0
		var green_pump := _ecam_switch_text(hyd_data, "pumpGreen")
		var yellow_pump := _ecam_switch_text(hyd_data, "pumpYellow")
		var yellow_electric := _ecam_switch_text(hyd_data, "yellowElectricPump")
		var blue_electric := _ecam_switch_text(hyd_data, "electricPump")
		var ptu_state := _ecam_switch_text(hyd_data, "ptu")
		_ecam_add_flow_row(v, "ДВИГАТЕЛЬ 1", "GREEN", green_pressure > 0.0, "Насос: " + green_pump + " · двигатель: " + ("РАБОТАЕТ" if engine_one_running else "НЕ РАБОТАЕТ"))
		_ecam_add_flow_row(v, "ДВИГАТЕЛЬ 2", "YELLOW", yellow_pressure > 0.0, "Насос: " + yellow_pump + " · двигатель: " + ("РАБОТАЕТ" if engine_two_running else "НЕ РАБОТАЕТ"))
		_ecam_add_flow_row(v, "ЭЛЕКТРОНАСОС YELLOW", "YELLOW", yellow_pressure > 0.0 and yellow_electric == "ВКЛ", "Состояние: " + yellow_electric)
		var rat_available = hyd_data.get("ratAvailable", null)
		var blue_source := "RAT" if rat_available == true else "ЭЛЕКТРОНАСОС BLUE"
		_ecam_add_flow_row(v, blue_source, "BLUE", blue_pressure > 0.0, "RAT: " + _ecam_switch_text(hyd_data, "ratAvailable") + " · насос BLUE: " + blue_electric)
		var ptu_active := ptu_state == "ВКЛ" and green_pressure >= 0.0 and yellow_pressure >= 0.0 and absf(green_pressure - yellow_pressure) > 450.0
		var ptu_source := "YELLOW" if green_pressure < yellow_pressure else "GREEN"
		var ptu_destination := "GREEN" if green_pressure < yellow_pressure else "YELLOW"
		_ecam_add_flow_row(v, ptu_source, ptu_destination + " / PTU", ptu_active, "PTU: " + ptu_state + " · контуры не смешиваются")
		_ecam_add_flow_row(v, "ГИДРОАККУМУЛЯТОР", "РЕЗЕРВ", hyd_data.get("accumulatorActive", false) == true, "Давление: " + (str(accumulator_pressure) + " ед. модели" if accumulator_pressure >= 0.0 else "НЕТ ДАННЫХ"))
		var hyd_note := _lbl(10)
		hyd_note.text = "Стрелки показывают состояние модельных источников и давление в контурах. Давление дано в условных единицах модели, не в PSI или bar. PTU передаёт давление между GREEN и YELLOW без смешивания жидкости. BLUE может получать давление от электронасоса или RAT."
		hyd_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(hyd_note)
	var page_note := _lbl(11); page_note.text = "Только чтение. НЕТ ДАННЫХ означает, что параметр не передан; это не норма."; page_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(page_note)
	var tut_radio: Dictionary = last_s.get("tut", {}) if last_s.get("tut", {}) is Dictionary else {}
	var options := [["ATIS / погода", "atis", true], ["Разрешение на вылет", "clearance", gnd and not bool(last_s.get("air", false))], ["Запрос выталкивания и запуска", "push", gnd and bool(tut_radio.get("cold", false)) and bool(tut_radio.get("gate", false))], ["Запрос руления", "taxi", gnd], ["Готовность к вылету", "ready", gnd and bool(tut_radio.get("lined", false))], ["Запрос взлёта", "to", gnd], ["Запрос эшелона выше", "climb", air], ["Запрос снижения", "descent", air], ["Запрос посадки", "land", air], ["Доклад об уходе на второй круг", "goaround", air], ["Доклад об освобождении ВПП", "vacated", gnd and bool(tut_radio.get("td", false))], ["Запрос руления к стоянке", "taxi_in", gnd and bool(tut_radio.get("td", false))], ["Запрос стоянки", "stand", gnd and bool(tut_radio.get("td", false))], ["PAN-PAN", "pan", true], ["MAYDAY", "may", true]]
	var crew: Dictionary = last_s.get("crewDialogue", {}) if last_s.get("crewDialogue", null) is Dictionary else {}
	if not crew.is_empty():
		var crew_title := _lbl(16); crew_title.text = "ВТОРОЙ ПИЛОТ / " + str(crew.get("title", "ПРОВЕРКА")).to_upper(); v.add_child(crew_title)
		var crew_question := _lbl(14); crew_question.text = str(crew.get("question", "")); crew_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(crew_question)
		var audit: Dictionary = crew.get("audit", {}) if crew.get("audit", null) is Dictionary else {}
		var audit_status := _lbl(14); audit_status.text = "СВЕРКА ПРИБОРОВ: " + str(audit.get("status", "НЕТ ДАННЫХ")); v.add_child(audit_status)
		var audit_checks: Array = audit.get("checks", []) if audit.get("checks", []) is Array else []
		for check in audit_checks:
			if check is Dictionary:
				var audit_line := _lbl(13)
				audit_line.text = ("✓ " if bool(check.get("ok", false)) else "⚠ ") + str(check.get("text", ""))
				audit_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				v.add_child(audit_line)
		var ecam_title := _lbl(15); ecam_title.text = "ECAM / WARN / ДАННЫЕ: " + str(audit.get("ecamStatus", "НЕТ ДАННЫХ")); v.add_child(ecam_title)
		var ecam_items: Array = audit.get("ecam", []) if audit.get("ecam", []) is Array else []
		if ecam_items.is_empty():
			var ecam_clear := _lbl(13); ecam_clear.text = "Активных сообщений ECAM и WARN нет."; v.add_child(ecam_clear)
		else:
			for item in ecam_items:
				if item is Dictionary:
					var ecam_line := _lbl(13)
					ecam_line.text = "⚠ " + str(item.get("source", "SYS")) + " / " + str(item.get("code", "СООБЩЕНИЕ")) + "\n" + str(item.get("text", "Требуется проверка.")) + "\nПАНЕЛЬ: " + str(item.get("page", "ECAM / STATUS")) + "\nПРИЧИНА: " + str(item.get("cause", "Требуется сверка показаний.")) + "\nПРОВЕРИТЬ: " + str(item.get("inspect", "Сверьте исходную индикацию.")) + "\n" + str(item.get("action", "Только проверка; управление не меняется."))
					ecam_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					v.add_child(ecam_line)
		var ecam_history: Array = audit.get("changes", []) if audit.get("changes", []) is Array else []
		if not ecam_history.is_empty():
			var history_title := _lbl(14); history_title.text = "ИСТОРИЯ ИЗМЕНЕНИЙ ECAM"; v.add_child(history_title)
			for change in ecam_history.slice(maxi(0, ecam_history.size() - 4)):
				if change is Dictionary:
					var change_line := _lbl(12)
					change_line.text = str(change.get("text", ""))
					change_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					v.add_child(change_line)
		options.append(["✓ Подтвердить проверку", "crew_confirm", true])
		options.append(["Пока не готово — проверить", "crew_unable", true])
	var pending: Dictionary = last_s.get("pendingReadback", {}) if last_s.get("pendingReadback", null) is Dictionary else {}
	if not pending.is_empty():
		var rb_title := _lbl(16); rb_title.text = "ТРЕБУЕТСЯ ПОДТВЕРЖДЕНИЕ"; v.add_child(rb_title)
		var rb_phrase := _lbl(14); rb_phrase.text = "Повторите: " + str(pending.get("phrase", "")); rb_phrase.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(rb_phrase)
		options.append(["✓ Повторить правильно", "readback", true])
		options.append(["Повторить с ошибкой (тренировка)", "readback_wrong", true])
	for d in options:
		if d[2]:
			var b := _button(d[0], "radio:" + d[1], 390)
			b.custom_minimum_size = Vector2(390, 42)
			b.pressed.connect(func(): radio_p.visible = false)
			v.add_child(b)
	var history_title := _lbl(16); history_title.text = "ПОСЛЕДНИЕ ПЕРЕГОВОРЫ"; v.add_child(history_title)
	var history := _lbl(13); history.custom_minimum_size = Vector2(390, 72); history.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var history_lines: Array = []
	for raw in last_s.get("radioMsgs", []):
		if raw is Dictionary:
			var line := str(raw.get("text", ""))
			if line.begins_with("📻") or line.begins_with("🧑‍✈️"):
				history_lines.append(line)
	history.text = "\n".join(history_lines.slice(maxi(0, history_lines.size() - 5)))
	if history.text.is_empty(): history.text = "Переговоров пока нет."
	v.add_child(history)
	var close := _button("ЗАКРЫТЬ", "radio_close", 390); close.custom_minimum_size = Vector2(390, 40); v.add_child(close)

func _link_look():
	var b: Button = get_node("link"); b.text = "СВЯЗАНЫ" if linked else "РАЗДЕЛЬНО"
	b.modulate = Color(0.45, 1, 0.55) if linked else Color(1, 0.8, 0.5)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.16, 0.55, 0.3, 0.95) if linked else Color(0.35, 0.3, 0.2, 0.95); sb.set_corner_radius_all(16)
	for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, sb)
	b.modulate = Color.WHITE

const LAMPS := [
	["Посадочные\nогни", "land"], ["Рулёжные\nогни", "taxi"], ["Стробы", "strobe"], ["Навигац.\nогни", "nav"], ["ЗАПУСК\nДВИГАТЕЛЕЙ", "!start"],
	["Табло\nремни", "!belt"], ["Маяк", "beacon"], ["Логотип", "logo"], ["Плафон", "!dome"], ["Дворники", "!wipers"],
	["АККУМУЛЯТОР", "battery"], ["ВСУ", "apu"], ["ГЕНЕРАТОР\nВСУ", "apu_gen"], ["ГЕНЕРАТОР\nДВИГАТЕЛЯ 1", "engine_gen_1"], ["ГЕНЕРАТОР\nДВИГАТЕЛЯ 2", "engine_gen_2"], ["RAT\nАВАРИЙНОЕ ПИТАНИЕ", "rat"], ["АВИОНИКА", "avionics"], ["GPU\nНАЗЕМНОЕ ПИТАНИЕ", "external_power"],
	["НАСОСЫ\nЛЕВОГО БАКА", "fuel_pump_left"], ["НАСОСЫ\nПРАВОГО БАКА", "fuel_pump_right"], ["ЦЕНТР. БАК L", "fuel_center_l"], ["ЦЕНТР. БАК R", "fuel_center_r"], ["ГИДР. GREEN", "hyd_green"],
	["ГИДР. YELLOW", "hyd_yellow"], ["YELLOW ELEC", "hyd_yellow_elec"], ["ЭЛЕКТРОНАСОС BLUE", "hyd_blue"], ["PTU", "hyd_ptu"], ["PACK 1", "pack_1"], ["PACK 2", "pack_2"],
	["BLEED 1", "bleed_1"], ["BLEED 2", "bleed_2"], ["APU BLEED", "apu_bleed"], ["АВТО НАДДУВА", "press_auto"], ["OUTFLOW", "outflow"],
	["КИСЛОРОД", "cabin_oxy"]
]
func _build_lightp() -> void:
	lightp = Control.new(); lightp.visible = false; lightp.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(lightp)
	var bg := Panel.new(); bg.position = Vector2(130, 30); bg.size = Vector2(1020, 660); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.03, 0.04, 0.06, 0.82); sb.set_corner_radius_all(150); sb.border_color = Color(0.96, 0.94, 0.88, 0.95); sb.set_border_width_all(6); bg.add_theme_stylebox_override("panel", sb); lightp.add_child(bg)
	var t := _lbl(22); t.text = "СИСТЕМЫ САМОЛЁТА — питание, топливо, гидравлика и кондиционирование"; t.position = Vector2(225, 82); lightp.add_child(t)
	for i in range(LAMPS.size()):
		var col := i % 6; var row := i / 6
		var b := _button(str(LAMPS[i][0]), "lamp:" + str(LAMPS[i][1]), 138)
		b.custom_minimum_size = Vector2(138, 68); b.size = Vector2(138, 68); b.position = Vector2(185 + col * 152, 135 + row * 78)
		b.add_theme_font_size_override("font_size", 13)
		var sbb := StyleBoxFlat.new(); sbb.bg_color = Color(0.08, 0.1, 0.16, 0.95); sbb.set_corner_radius_all(54); sbb.border_color = Color(0.96, 0.94, 0.88, 0.9); sbb.set_border_width_all(4)
		for st in ["normal", "hover", "pressed", "disabled"]: b.add_theme_stylebox_override(st, sbb)
		lightp.add_child(b); lamp_btn[str(LAMPS[i][1])] = b
	var press_actions := [["press_alt_down", "CAB ALT −"], ["press_alt_up", "CAB ALT +"], ["press_land_down", "LDG ALT −"], ["press_land_up", "LDG ALT +"]]
	for i in range(press_actions.size()):
		var action := str(press_actions[i][0])
		var press_button := _button(str(press_actions[i][1]), action, 150)
		press_button.custom_minimum_size = Vector2(150, 68); press_button.size = Vector2(150, 68)
		press_button.position = Vector2(185 + (i + 1) * 172, 603)
		press_button.add_theme_font_size_override("font_size", 13)
		lightp.add_child(press_button); lamp_btn[action] = press_button
	for k in ["land", "strobe", "nav", "beacon"]: lamp_on[k] = false; _lamp_look(k, false)

func _lamp_look(k: String, on: bool) -> void:
	if not lamp_btn.has(k): return
	var b: Button = lamp_btn[k]
	var sbb := StyleBoxFlat.new(); sbb.bg_color = Color(0.1, 0.45, 0.2, 0.95) if on else Color(0.08, 0.1, 0.16, 0.95); sbb.set_corner_radius_all(54); sbb.border_color = Color(0.5, 1, 0.6) if on else Color(0.96, 0.94, 0.88, 0.9); sbb.set_border_width_all(4)
	for st in ["normal", "hover", "pressed", "disabled"]: b.add_theme_stylebox_override(st, sbb)

func _sync_power_buttons() -> void:
	var state := Sim.state()
	if not state is Dictionary: return
	var elec: Dictionary = state.get("elec", {})
	var systems: Dictionary = state.get("systems", {})
	var fuel: Dictionary = systems.get("fuel", {})
	var hyd: Dictionary = systems.get("hyd", {})
	var air: Dictionary = systems.get("air", {})
	var engines: Array = state.get("eng", [])
	var both_engines_running := engines.size() >= 2 and float(engines[0]) > 0.5 and float(engines[1]) > 0.5
	var values := {
		"battery": bool(elec.get("battery", false)),
		"apu": bool(elec.get("apu", false)),
		"apu_gen": bool(elec.get("apuGen", false)),
		"engine_gen_1": bool(elec.get("engineGen1", false)),
		"engine_gen_2": bool(elec.get("engineGen2", false)),
		"rat": bool(elec.get("ratDeployed", false)),
		"avionics": bool(elec.get("avionics", false)),
		"!start": bool(state.get("startReq", false)) or both_engines_running,
		"external_power": bool(elec.get("externalPower", false)),
		"fuel_pump_left": bool(fuel.get("pumpLF", false)) or bool(fuel.get("pumpLA", false)),
		"fuel_pump_right": bool(fuel.get("pumpRF", false)) or bool(fuel.get("pumpRA", false)),
		"fuel_center_l": bool(fuel.get("centerL", false)),
		"fuel_center_r": bool(fuel.get("centerR", false)),
		"hyd_green": bool(hyd.get("pumpGreen", false)),
		"hyd_yellow": bool(hyd.get("pumpYellow", false)),
		"hyd_yellow_elec": bool(hyd.get("yellowElectricPump", false)),
		"hyd_blue": bool(hyd.get("electricPump", false)),
		"hyd_ptu": bool(hyd.get("ptu", false)),
		"pack_1": bool(air.get("pack1", false)),
		"pack_2": bool(air.get("pack2", false)),
		"bleed_1": bool(air.get("bleed1", false)),
		"bleed_2": bool(air.get("bleed2", false)),
		"apu_bleed": bool(air.get("apuBleed", false)),
		"press_auto": bool(air.get("pressAuto", false)),
		"outflow": bool(air.get("outflowOpen", false)),
		"cabin_oxy": bool(air.get("oxygenOn", false))
	}
	for key in values:
		lamp_on[key] = values[key]
		_lamp_look(key, values[key])
	if lamp_btn.has("rat"):
		var rat_button := lamp_btn["rat"] as Button
		if bool(elec.get("ratReady", false)):
			rat_button.text = "RAT\nГОТОВА %d%%" % int(elec.get("ratPowerPct", 0))
		elif bool(elec.get("ratDeployed", false)):
			rat_button.text = "RAT\nРАСКРУТКА %d%%" % int(elec.get("ratSpoolProgress", 0))
		else:
			rat_button.text = "RAT\nРЕЗЕРВ"
	if lamp_btn.has("press_alt_down"): (lamp_btn["press_alt_down"] as Button).text = "CAB ALT −\n%d M" % int(air.get("pressTarget", 2200))
	if lamp_btn.has("press_alt_up"): (lamp_btn["press_alt_up"] as Button).text = "CAB ALT +\n%d M" % int(air.get("pressTarget", 2200))
	if lamp_btn.has("press_land_down"): (lamp_btn["press_land_down"] as Button).text = "LDG ALT −\n%d M" % int(air.get("landingAlt", 0))
	if lamp_btn.has("press_land_up"): (lamp_btn["press_land_up"] as Button).text = "LDG ALT +\n%d M" % int(air.get("landingAlt", 0))

var _power_ui_refresh := 0.0
func _process(delta: float) -> void:
	if lightp == null or not is_instance_valid(lightp) or not lightp.visible: return
	_power_ui_refresh += delta
	if _power_ui_refresh >= 0.2:
		_power_ui_refresh = 0.0
		_sync_power_buttons()

func _lamp(k: String) -> void:
	var system_actions := ["battery", "apu", "apu_gen", "engine_gen_1", "engine_gen_2", "rat", "avionics", "!start", "external_power", "fuel_pump_left", "fuel_pump_right", "fuel_center_l", "fuel_center_r", "hyd_green", "hyd_yellow", "hyd_yellow_elec", "hyd_blue", "hyd_ptu", "pack_1", "pack_2", "bleed_1", "bleed_2", "apu_bleed", "press_auto", "outflow", "cabin_oxy"]
	if k in system_actions:
		Sim.act("start" if k == "!start" else k)
		_sync_power_buttons()
		return
	if k != "!start":
		var state := Sim.state()
		var elec: Dictionary = state.get("elec", {}) if state is Dictionary else {}
		if not bool(elec.get("available", false)):
			_toast("Нет электропитания. Включите аккумулятор, GPU или генератор.")
			return
	var on: bool = not bool(lamp_on.get(k, false)); lamp_on[k] = on
	_lamp_look(k, on)
	var w: Node3D = get_parent().world
	match k:
		"!start": Sim.act("start")
		"!belt": get_parent()._seatbelt_sign(on)
		"!dome": w.ckp.dome = on
		"!wipers": wipers.visible = on
		"taxi", "logo": w.set_light(k, on)
		_: w.set_light(k, on)

func set_viewer(on: bool) -> void:
	viewer = on
	if on:
		if ground_service_panel != null: ground_service_panel.visible = false
		if power_panel != null: power_panel.visible = false
		if cockpit_service_button != null: cockpit_service_button.visible = false
		if cockpit_power_button != null: cockpit_power_button.visible = false
	if on and checklist_panel != null and is_instance_valid(checklist_panel): checklist_panel.visible = false
	pads.visible = not on
	for k2 in ["c_warp"]: btn[k2].visible = not on
	if lightp: lightp.visible = false
	(ckbar.get_child(ckbar.get_child_count() - 1) as Button).text = "ВЫХОД" if on else "ПАУЗА"
	for n in [info, hint, alert, log_l, evbox, get_node("link"), get_node("start")]: n.visible = not on
	if on:
		var t := _lbl(18)
		t.name = "view_t"
		t.position = Vector2(16, 10)
		t.custom_minimum_size = Vector2(900, 34)
		t.clip_text = true
		t.add_theme_font_size_override("font_size", 18)
		t.text = "ОСМОТР • двигайте пальцем для обзора; нажимайте элементы кабины"
		add_child(t)
		svcbar = VBoxContainer.new(); svcbar.add_theme_constant_override("separation", 4); svcbar.position = Vector2(14, 64); add_child(svcbar)
		var ht := _lbl(16); ht.text = "НАЗЕМНЫЕ СЛУЖБЫ"; svcbar.add_child(ht)
		for it in [["jet", "Телетрап"], ["stairs", "Лестничный трап"], ["fuel", "Топливозаправщик"], ["cat", "Кейтеринг"], ["gpu", "Наземное питание"], ["tug", "Буксировщик / пушбэк"], ["walk", "Обход самолёта"]]:
			var sb := _button(str(it[1]), "svc:" + str(it[0]), 210); sb.custom_minimum_size = Vector2(210, 40); sb.add_theme_font_size_override("font_size", 16); sb.name = "svc_" + str(it[0]); svcbar.add_child(sb)
	else:
		if get_node_or_null("view_t"): get_node("view_t").queue_free()
		if svcbar: svcbar.queue_free(); svcbar = null

func boarding(left: float):
	var on := left > 0.0
	if on and checklist_panel != null and is_instance_valid(checklist_panel): checklist_panel.visible = false
	var l = get_node_or_null("board_l")
	if l == null:
		l = _lbl(34); l.name = "board_l"; l.position = Vector2(200, 130); add_child(l)
		var sk := _button("ПРОПУСТИТЬ", "skipboard", 220); sk.name = "board_skip"; sk.position = Vector2(530, 200); add_child(sk)
	l.visible = on; get_node("board_skip").visible = on
	for n in [instr, pads, rows, get_node("link"), get_node("cabin"), info, hint, log_l]: n.visible = not on
	if cockpit and not viewer and not on:
		info.visible = false
	if (cockpit or viewer) and not on:
		rows.visible = false
	# Кнопка салона доступна из кабины и во время посадки пассажиров.
	# Скрываем её только при внешнем осмотре или на паузе.
	var cabin_button := get_node_or_null("cabin") as Control
	if cabin_button != null:
		cabin_button.visible = cockpit and not viewer and not paused
	if viewer:
		for n in [info, hint, log_l, get_node("link"), pads]: n.visible = false
		instr.visible = cockpit
	if ckbar: ckbar.visible = (cockpit or viewer) and not on
	if camera_adjust_panel and on: camera_adjust_panel.visible = false
	if camera_adjust_panel and not (cockpit or viewer): camera_adjust_panel.visible = false
	if svcbar: svcbar.visible = not cockpit and not on
	if ctlbar: ctlbar.visible = cockpit and not viewer and not on
	if on:
		var bt: float = get_parent().world.BOARD_T - left
		l.text = "%s… %d%%" % [get_parent().world.board_phase(bt), int(bt / get_parent().world.BOARD_T * 100.0)]
		l.add_theme_font_size_override("font_size", 26)

var paused := false
var pause_ui: Control
func set_pause(on: bool) -> void:
	paused = on; pause_ui.visible = on; fingers.clear()
	if on and camera_adjust_panel != null: camera_adjust_panel.visible = false
	if on and checklist_panel != null and is_instance_valid(checklist_panel): checklist_panel.visible = false

func _build_pause() -> void:
	pause_ui = Control.new(); pause_ui.set_anchors_preset(Control.PRESET_FULL_RECT); pause_ui.visible = false; pause_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(pause_ui)
	var bg := ColorRect.new(); bg.color = Color(0, 0.03, 0.08, 0.7); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; pause_ui.add_child(bg)
	var t := _lbl(48); t.text = "ПАУЗА"; t.position = Vector2(520, 130); pause_ui.add_child(t)
	var b1 := _button("ПРОДОЛЖИТЬ", "resume", 320); b1.position = Vector2(480, 250); b1.custom_minimum_size = Vector2(320, 80); b1.add_theme_font_size_override("font_size", 28); pause_ui.add_child(b1)
	var bs := _button("НАСТРОЙКИ", "settings", 320); bs.position = Vector2(480, 360); bs.custom_minimum_size = Vector2(320, 64); bs.add_theme_font_size_override("font_size", 24); pause_ui.add_child(bs)
	var b2 := _button("ЗАВЕРШИТЬ РЕЙС", "exit", 320); b2.position = Vector2(480, 450); b2.custom_minimum_size = Vector2(320, 64); b2.add_theme_font_size_override("font_size", 22); pause_ui.add_child(b2)

func _build_appanel() -> void:
	appanel = PanelContainer.new(); appanel.visible = false
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.03, 0.06, 0.1, 0.8); sb.set_corner_radius_all(10); sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 4; sb.content_margin_bottom = 5
	appanel.add_theme_stylebox_override("panel", sb); add_child(appanel)
	var hb := VBoxContainer.new(); hb.add_theme_constant_override("separation", 6); appanel.add_child(hb)
	for g in [["КУРС", "hdg", "hdgm", "РЕЖИМ"], ["СКОРОСТЬ", "spd", "spda", "АВТО"], ["ВЫСОТА", "alt", "", ""]]:
		var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 2); hb.add_child(col)
		var t := _lbl(15); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; col.add_child(t); ap_lbl[str(g[1])] = t
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 3); col.add_child(row)
		var kd: String = "altd" if g[1] == "alt" else str(g[1]) + "-"; var ku: String = "altu" if g[1] == "alt" else str(g[1]) + "+"
		var row2: HBoxContainer = row
		for it in [["−", kd], ["+", ku], [str(g[3]), str(g[2])]]:
			if str(it[1]) == "" or str(it[1]) == "-" : continue
			var wide: bool = str(it[0]).length() > 1
			if wide: row2 = HBoxContainer.new(); col.add_child(row2)
			var b := _button(str(it[0]), str(it[1]), 44 if not wide else 91); b.custom_minimum_size = Vector2(44 if not wide else 91, 36); b.add_theme_font_size_override("font_size", 14); row2.add_child(b); btn["ap_" + str(it[1])] = b

func _ap_update(s: Dictionary, c: Dictionary) -> void:
	if appanel == null: return
	appanel.visible = not viewer and not cockpit and not paused and float(get_parent().board_left) <= 0.0
	if not appanel.visible: return
	appanel.position = Vector2(get_viewport().get_visible_rect().size.x - appanel.size.x - 8.0, 56.0)
	var hd := int(float(c.hdgSel)) if c.get("hdgSel") != null else int(round(float(s.hdg)))
	var mode := "HDG" if c.get("hdgM", false) else ("NAV" if c.get("nav", true) else "—")
	ap_lbl["hdg"].text = "КУРС %03d° %s" % [hd, mode]
	ap_lbl["spd"].text = ("СКОР %d км/ч" % int(float(c.spdSel) * 3.6)) if c.get("spdSel") != null else "СКОР. авто"
	ap_lbl["alt"].text = "ВЫС %d м%s" % [int(c.apAlt), "" if c.apOn else " (выкл.)"]
	btn["ap_hdgm"].modulate = Color(0.55, 1, 0.65) if c.get("hdgM", false) else Color(1, 1, 1)
	btn["ap_spda"].modulate = Color(1, 0.85, 0.45) if c.get("spdSel") != null else Color(0.55, 1, 0.65)

func _svc(k: String) -> void:
	var w = get_parent().world
	if not bool(last_s.get("onGround", false)) or float(last_s.get("v", 0.0)) >= 0.7:
		_toast("Наземные службы доступны только на земле после полной остановки.")
		return
	if w.board == null:
		_toast("Наземные службы ещё не загружены.")
		return
	w.svc_manual = true
	w.board.visible = true
	w.svc_toggle(k)
	var active: bool = w.walk_on if k == "walk" else float(w.svc_goal.get(k, 0.0)) > 0.5
	var names := {"jet": "Телетрап", "stairs": "Пассажирский трап", "fuel": "Топливозаправщик", "cat": "Кейтеринг", "gpu": "Наземное питание", "tug": "Буксировщик", "walk": "Обход самолёта"}
	_toast(str(names.get(k, "Служба")) + (" вызвана." if active else " убрана."))
	if svcbar == null: return
	# При переключении телетрапа/автотрапа обновляем оба состояния кнопок.
	for key in ["jet", "stairs", "fuel", "cat", "gpu", "tug", "walk"]:
		var b := svcbar.get_node_or_null("svc_" + key) as Button
		if b == null: continue
		var on: bool = w.walk_on if key == "walk" else float(w.svc_goal.get(key, 0.0)) > 0.5
		var sb := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		sb.bg_color = Color(0.1, 0.45, 0.25, 0.92) if on else Color(0.09, 0.11, 0.2, 0.88)
		for st in ["normal", "hover", "pressed", "disabled"]: b.add_theme_stylebox_override(st, sb)

func _build_ground_service_panel() -> void:
	ground_service_panel = PanelContainer.new()
	ground_service_panel.name = "GroundServiceMenu"
	ground_service_panel.set_anchors_preset(Control.PRESET_CENTER)
	ground_service_panel.position = Vector2(-190, -245)
	ground_service_panel.custom_minimum_size = Vector2(380, 490)
	ground_service_panel.size = Vector2(380, 490)
	ground_service_panel.z_index = 40
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.075, 0.97)
	panel_style.border_color = Color(0.35, 0.57, 0.78, 0.9)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 9
	panel_style.content_margin_bottom = 9
	ground_service_panel.add_theme_stylebox_override("panel", panel_style)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 5)
	ground_service_panel.add_child(outer)
	var heading := _lbl(19)
	heading.text = "НАЗЕМНОЕ ОБСЛУЖИВАНИЕ"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color", Color(0.76, 0.9, 1.0))
	outer.add_child(heading)
	var note := _lbl(11)
	note.text = "Вызов служб доступен на земле при полной остановке."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for item in [
		["ТЕЛЕТРАП", "service_visual:jet"],
		["ПАССАЖИРСКИЙ ТРАП", "service_visual:stairs"],
		["ТОПЛИВОЗАПРАВЩИК", "service_visual:fuel"],
		["КЕЙТЕРИНГ", "service_visual:cat"],
		["НАЗЕМНОЕ ПИТАНИЕ GPU", "service_visual:gpu"],
		["БУКСИРОВЩИК У НОСОВОЙ СТОЙКИ", "service_visual:tug"],
		["ЗАПРАВКА  +1000 КГ", "service_refuel"],
		["ЗАПРАВИТЬ ДО ПОЛНОГО", "service_refuel_full"],
		["ПРОТИВООБЛЕДЕНИТЕЛЬНАЯ ОБРАБОТКА", "service_deice"],
		["ЗАПРОСИТЬ PUSHBACK", "service_pushback"],
		["В КАБИНУ", "service_return_cockpit"],
		["ЗАКРЫТЬ", "service_close"]
	]:
		var action_button := _button(str(item[0]), str(item[1]), 344)
		action_button.custom_minimum_size = Vector2(344, 39)
		action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_button.add_theme_font_size_override("font_size", 13 if str(item[1]).begins_with("service_visual:") else 14)
		list.add_child(action_button)
	ground_service_panel.visible = false
	add_child(ground_service_panel)

func _build_power_panel() -> void:
	power_panel = PanelContainer.new()
	power_panel.name = "CockpitPowerMenu"
	power_panel.set_anchors_preset(Control.PRESET_CENTER)
	power_panel.position = Vector2(-180, -210)
	power_panel.custom_minimum_size = Vector2(360, 420)
	power_panel.size = Vector2(360, 420)
	power_panel.z_index = 42
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.075, 0.97)
	panel_style.border_color = Color(0.38, 0.68, 0.86, 0.9)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 10
	power_panel.add_theme_stylebox_override("panel", panel_style)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	power_panel.add_child(list)
	var heading := _lbl(19)
	heading.text = "ЭЛЕКТРОПИТАНИЕ КАБИНЫ"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(heading)
	power_status_label = _lbl(13)
	power_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(power_status_label)
	for item in [
		["АККУМУЛЯТОР", "battery"],
		["АВИОНИКА / ЭКРАНЫ", "avionics"],
		["ЗАПУСК / ОСТАНОВКА ВСУ", "apu"],
		["ГЕНЕРАТОР ВСУ", "apu_gen"],
		["ГЕНЕРАТОР ДВИГАТЕЛЯ 1", "engine_gen_1"],
		["ГЕНЕРАТОР ДВИГАТЕЛЯ 2", "engine_gen_2"],
		["ЗАКРЫТЬ", "power_close"]
	]:
		var action_button := _button(str(item[0]), str(item[1]), 330)
		action_button.custom_minimum_size = Vector2(330, 37)
		action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_button.add_theme_font_size_override("font_size", 14)
		list.add_child(action_button)
	power_panel.visible = false
	add_child(power_panel)

func toggle_cockpit_help() -> void:
	if cockpit_help_panel != null and is_instance_valid(cockpit_help_panel):
		cockpit_help_panel.visible = not cockpit_help_panel.visible
		return
	if checklist_panel != null and is_instance_valid(checklist_panel): checklist_panel.visible = false
	if power_panel != null and is_instance_valid(power_panel): power_panel.visible = false
	cockpit_help_panel = PanelContainer.new()
	cockpit_help_panel.name = "CockpitReference"
	cockpit_help_panel.set_anchors_preset(Control.PRESET_CENTER)
	cockpit_help_panel.position = Vector2(-320, -285)
	cockpit_help_panel.custom_minimum_size = Vector2(640, 570)
	cockpit_help_panel.size = Vector2(640, 570)
	cockpit_help_panel.z_index = 60
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.075, 0.98)
	panel_style.border_color = Color(0.36, 0.58, 0.78, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 16
	panel_style.content_margin_right = 16
	panel_style.content_margin_top = 12
	panel_style.content_margin_bottom = 12
	cockpit_help_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(cockpit_help_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	cockpit_help_panel.add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var title := _lbl(22)
	title.text = "СПРАВКА ПО КАБИНЕ"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_button("ЗАКРЫТЬ", "cockpit_help", 105))
	var intro := _lbl(14)
	intro.text = "Выбери орган управления и смотри на соответствующий экран/индикатор. На нажатие некоторых физических кнопок также выводится сообщение симулятора."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(0, 40)
	outer.add_child(intro)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var help_rows := [
		["PFD — основные пилотажные экраны", "Показывают положение самолёта, скорость, высоту и режимы полёта. Проверка: смотри, как меняются ленты и индикация при изменении состояния самолёта."],
		["ND — навигационные экраны", "Показывают маршрут и навигационную картину. Кнопки MODE переключают ARC / ROSE / PLAN, RANGE меняет масштаб. Проверка: режим и масштаб должны меняться на экране."],
		["A320neo — ECAM", "Кнопки ENG, FUEL, WHEEL, F/CTL и STS выбирают страницы нижнего ECAM. Верхний экран показывает параметры двигателей. Некоторые страницы систем пока упрощены."],
		["B787 — EICAS и SYS", "EICAS показывает доступные параметры двигателей; SYS — доступные системы. Если параметр ещё не моделируется, симулятор не должен подставлять выдуманное значение."],
		["FCU / MCP — панель автопилота", "Ручки скорости, курса, высоты и вертикальной скорости меняют выбранные значения. AP, FD, A/THR и APPR включают соответствующие режимы. Проверка: смотри выбранные значения и FMA на PFD."],
		["MCDU", "Кнопки F-PLN, PROG, PERF, FUEL и DATA переключают доступные страницы MCDU. Проверка: заголовок/содержимое экрана должно измениться. Часть функций пока только отображает данные."],
		["Питание и экраны", "A320neo: нажми BATTERY — в этой модели она включает доступное питание авионики. Другие самолёты: используй ПИТАНИЕ, затем при необходимости GPU или ВСУ и генератор. На тёмном экране появится подсказка о причине."],
		["ВСУ и генераторы", "ВСУ запускается отдельной кнопкой; после готовности включается её генератор. Генераторы двигателей подключаются после запуска двигателей. Проверка: статус в панели ПИТАНИЕ и сообщения симулятора."],
		["Шасси, закрылки, тормоз и спойлеры", "Перемещай физические рычаги или используй соответствующие органы управления HUD. Проверка: следи за положением рычага и индикаторами шасси/закрылков/спойлеров."],
		["Освещение и противообледенение", "Переключатели огней меняют внешнее освещение. Anti-Ice управляет доступными системами обогрева. Проверка: смотри на самолёт с внешней камеры и состояние соответствующих систем."],
		["Упрощённые функции", "Это игровой учебный симулятор: некоторые системы, страницы и органы управления пока реализованы частично. Пустое/недоступное поле не означает, что надо угадывать его значение."]
	]
	for entry in help_rows:
		var row := _lbl(15)
		row.text = str(entry[0]) + "\n" + str(entry[1])
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size = Vector2(0, 62)
		row.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		content.add_child(row)
	var foot := _lbl(12)
	foot.text = "Справка относится только к функциям текущей версии игры и не заменяет реальные авиационные инструкции."
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(foot)

func toggle_checklist() -> void:
	if checklist_panel != null and is_instance_valid(checklist_panel):
		checklist_panel.visible = not checklist_panel.visible
		return
	checklist_panel = PanelContainer.new()
	checklist_panel.name = "FlightChecklist"
	checklist_panel.position = Vector2(310, 58)
	checklist_panel.custom_minimum_size = Vector2(660, 590)
	checklist_panel.size = Vector2(660, 590)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.075, 0.97)
	panel_style.border_color = Color(0.36, 0.52, 0.72, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 16
	panel_style.content_margin_right = 16
	panel_style.content_margin_top = 12
	panel_style.content_margin_bottom = 12
	checklist_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(checklist_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 7)
	checklist_panel.add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var title := _lbl(24)
	title.text = "КОНТРОЛЬНЫЕ КАРТЫ"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := _button("ЗАКРЫТЬ", "checklist", 105)
	head.add_child(close)
	checklist_progress_label = _lbl(15)
	checklist_progress_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.68))
	outer.add_child(checklist_progress_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var groups := [
		["1 • DISPATCH & BRIEFING", [
			["dispatch_weather", "Погода и NOTAM: вылет / назначение / запасной"],
			["dispatch_fuel", "План полёта и топливо: резерв не менее 30 минут"],
			["dispatch_roles", "Роли PF / PM и брифинг прерванного взлёта"]
		]],
		["2 • COCKPIT PREPARATION", [
			["prep_walkaround", "Внешний осмотр, заглушки и фиксаторы сняты"],
			["prep_fuel_cg", "Топливо, ZFW и центровка проверены"],
			["prep_fms", "Маршрут, SID и скорости V1 / VR / V2 введены и сверены"],
			["prep_baro", "QNH и пилотажные приборы установлены"],
			["prep_brief", "Предвзлётный брифинг завершён"]
		]],
		["3 • BEFORE START / PUSHBACK", [
			["start_doors", "Двери, аварийные трапы и телетрап закрыты / готовы"],
			["start_beacon", "Маяк BEACON включён"],
			["start_thrust", "Оба двигателя работают, тяга установлена на малый газ"],
			["start_brake", "Стояночный тормоз: состояние проверено для пушбэка"],
			["start_clearance", "Разрешение ATC и код ответчика получены / установлены"]
		]],
		["4 • TAXI", [
			["taxi_pin", "Фиксатор руления и наземная команда: зона свободна"],
			["taxi_controls", "Рули высоты, крена и направления проверены"],
			["taxi_flaps", "Закрылки выпущены: положение не нулевое"],
			["taxi_autobrake", "Autobrake RTO и спойлеры ARM проверены"],
			["taxi_lights", "Рулевые огни включены, тормоза проверены"]
		]],
		["5 • BEFORE / AFTER TAKEOFF", [
			["takeoff_cabin", "Готовность салона и маршрут вылета подтверждены"],
			["takeoff_lights", "Посадочные огни и стробоскопы включены"],
			["takeoff_tcas", "Ответчик / TCAS установлен в TA/RA"],
			["takeoff_gear", "После набора: шасси убрано"],
			["takeoff_altimeter", "На эшелоне перехода установлен STD 1013 hPa"]
		]],
		["6 • CRUISE / APPROACH PREP", [
			["cruise_fuel", "Расход топлива сверяется с планом"],
			["cruise_systems", "PACK 1/2 и автомат наддува включены"],
			["cruise_atis", "ATIS, STAR и минимумы захода введены и сверены"],
			["cruise_brief", "Брифинг захода и ухода на второй круг завершён"]
		]],
		["7 • LANDING", [
			["landing_cabin", "Экипаж салона уведомлён, табло ремней включено"],
			["landing_autobrake", "Autobrake выбран, спойлеры ARM"],
			["landing_gear", "Шасси выпущено, три зелёных подтверждения"],
			["landing_flaps", "Посадочные закрылки и огни установлены"],
			["landing_stable", "Стабилизированный заход на 1000 ft или уход на второй круг"]
		]],
		["8 • AFTER LANDING / PARKING", [
			["after_config", "Спойлеры и закрылки убраны, посадочные огни выключены"],
			["after_apu", "ВСУ работает"],
			["after_brake", "Стояночный тормоз установлен, колодки поставлены"],
			["after_engines", "Двигатели остановлены на земле"],
			["after_log", "Табло ремней выключено, технический журнал заполнен"]
		]]
	]
	for group in groups:
		var heading := _lbl(17)
		heading.text = str(group[0])
		heading.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0))
		content.add_child(heading)
		for item in group[1]:
			var key := str(item[0])
			var caption := str(item[1])
			var checked := bool(checklist_state.get(key, false))
			var check_tag := " [АВТО]" if key in CHECKLIST_AUTO_KEYS else " [РУЧН]"
			var row := _button(("✓  " if checked else "□  ") + caption + check_tag, "cl:" + key, 610)
			row.custom_minimum_size = Vector2(610, 42)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_theme_font_size_override("font_size", 15)
			row.tooltip_text = _checklist_hint(key)
			row.set_meta("check_label", caption)
			checklist_buttons[key] = row
			content.add_child(row)
	var foot := _lbl(13)
	foot.text = "[АВТО] — состояние берётся из симулятора. [РУЧН] — отмечайте только после визуальной проверки. Это учебная карта игры, а не реальный контрольный лист воздушного судна."
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size = Vector2(0, 42)
	foot.add_theme_color_override("font_color", Color(0.72, 0.79, 0.88))
	outer.add_child(foot)
	_refresh_checklist_progress()

const CHECKLIST_AUTO_KEYS := ["start_thrust", "taxi_flaps", "takeoff_gear", "cruise_systems", "landing_gear", "after_apu", "after_engines"]

const CHECKLIST_HINTS := {
	"dispatch_weather": "Проверка: открой сводку погоды и просмотри условия вылета и прибытия. В текущей версии пункт отмечается вручную.",
	"dispatch_fuel": "Проверка: сверь остаток топлива на HUD с планом маршрута. Расчёт резерва автоматически не подтверждается.",
	"dispatch_roles": "Проверка: перед стартом определи, кто пилотирует и кто контролирует. Распределение ролей симулятор не отслеживает.",
	"prep_walkaround": "Проверка: используй внешний обзор самолёта и осмотри модель. Заглушки и фиксаторы в игре полностью не моделируются.",
	"prep_fuel_cg": "Проверка: сверь отображаемое топливо и доступные данные загрузки. Полный расчёт ZFW/центровки пока не реализован.",
	"prep_fms": "Проверка: открой MCDU и сверь доступные данные маршрута. SID и скорости V1/VR/V2 могут быть не полностью смоделированы.",
	"prep_baro": "Проверка: измени QNH на органе управления и убедись, что значение на приборе обновилось.",
	"prep_brief": "Проверка: вручную просмотри маршрут и план действий. Симулятор не распознаёт устный брифинг.",
	"start_doors": "Проверка: проверь готовность салона и наземного обслуживания на экране служб. Не все дверные механизмы доступны.",
	"start_beacon": "Проверка: включи BEACON и посмотри на красные маяки с внешнего вида самолёта.",
	"start_brake": "Проверка: убедись, что стояночный тормоз включён перед соответствующим этапом обслуживания.",
	"start_clearance": "Проверка: прочитай последние сообщения ATC и убедись, что получил нужное разрешение в рамках сценария.",
	"taxi_pin": "Проверка: осмотри рулёжную зону и убедись, что рядом нет наземной техники или другого самолёта.",
	"taxi_controls": "Проверка: слегка перемести органы управления и проверь реакцию индикаторов управления. Полная наземная проверка рулей не смоделирована.",
	"taxi_autobrake": "Проверка: выбери режим автоторможения и убедись, что положение органов управления отображается на панели.",
	"taxi_lights": "Проверка: включи рулёжные огни и проверь их с внешнего вида самолёта.",
	"takeoff_cabin": "Проверка: дождись завершения посадки пассажиров и проверь состояние салона в интерфейсе.",
	"takeoff_lights": "Проверка: включи необходимые для сценария огни и проверь их с внешнего вида.",
	"takeoff_tcas": "Проверка: открой доступные настройки ответчика/TCAS. Часть функций TCAS в игре упрощена.",
	"takeoff_altimeter": "Проверка: установи стандартное давление на высоте перехода и проверь показание прибора.",
	"cruise_fuel": "Проверка: периодически сверяй остаток топлива на HUD с оставшейся дистанцией.",
	"cruise_atis": "Проверка: просмотри доступные сведения о погоде и прибытии. Полный ввод ATIS/STAR пока ограничен.",
	"cruise_brief": "Проверка: заранее просмотри заход и доступные настройки APPR/автопилота. Это ручная учебная отметка.",
	"landing_cabin": "Проверка: включи табло ремней и дождись готовности салона по интерфейсу.",
	"landing_autobrake": "Проверка: выбери доступный режим автоторможения и проверь положение спойлеров.",
	"landing_flaps": "Проверка: проверь положение закрылков и посадочных огней по органам управления и внешнему виду.",
	"landing_stable": "Проверка: следи за скоростью, вертикальной скоростью и положением самолёта; при нестабильном заходе используй уход на второй круг в симуляторе.",
	"after_config": "Проверка: после освобождения полосы убери закрылки/спойлеры и выключи посадочные огни.",
	"after_brake": "Проверка: останови самолёт на стоянке и проверь индикатор стояночного тормоза.",
	"after_log": "Проверка: заверши сценарий и просмотри доступную сводку полёта. Полный технический журнал не реализован."
}

func _checklist_hint(key: String) -> String:
	return str(CHECKLIST_HINTS.get(key, "Пункт проверяется вручную: сначала подтверди условие по доступным приборам и интерфейсу, затем отмечай его."))

func _sync_checklist_from_state(state: Dictionary) -> void:
	# Автоматически отмечаем только пункты, для которых симулятор публикует фактическое состояние.
	var c: Dictionary = state.get("c", {})
	var elec: Dictionary = state.get("elec", {})
	var systems: Dictionary = state.get("systems", {})
	var air: Dictionary = systems.get("air", {})
	var engines: Array = state.get("eng", [])
	var engines_running := engines.size() >= 2 and float(engines[0]) > 0.5 and float(engines[1]) > 0.5
	var engines_stopped := true
	for value in engines:
		if float(value) > 0.05: engines_stopped = false
	var values := {
		"start_thrust": engines_running and absf(float(c.get("thr", 0.0))) < 0.05,
		"taxi_flaps": int(c.get("flaps", 0)) > 0,
		"takeoff_gear": not bool(c.get("gear", true)) and float(state.get("gear", 0.0)) < 0.1,
		"cruise_systems": bool(air.get("pressAuto", false)) and bool(air.get("pack1", false)) and bool(air.get("pack2", false)),
		"landing_gear": bool(c.get("gear", false)) and float(state.get("gear", 0.0)) > 0.9,
		"after_apu": bool(elec.get("apu", false)),
		"after_engines": bool(state.get("onGround", false)) and engines.size() >= 2 and engines_stopped
	}
	for key in CHECKLIST_AUTO_KEYS:
		var checked := bool(values.get(key, false))
		checklist_state[key] = checked
		if checklist_buttons.has(key) and is_instance_valid(checklist_buttons[key]):
			var button := checklist_buttons[key] as Button
			button.text = ("✓  " if checked else "○  ") + str(button.get_meta("check_label", key)) + " [АВТО]"
	_refresh_checklist_progress()

func _refresh_checklist_progress() -> void:
	if checklist_progress_label == null or not is_instance_valid(checklist_progress_label): return
	var completed := 0
	for value in checklist_state.values():
		if bool(value): completed += 1
	checklist_progress_label.text = "Выполнено: %d из %d" % [completed, checklist_buttons.size()]

func reset_checklist() -> void:
	if checklist_panel != null and is_instance_valid(checklist_panel): checklist_panel.visible = false
	checklist_state.clear()
	for key in checklist_buttons:
		var button := checklist_buttons[key] as Button
		if is_instance_valid(button):
			button.text = "□  " + str(button.get_meta("check_label", key)) + (" [АВТО]" if key in CHECKLIST_AUTO_KEYS else " [РУЧН]")
	_refresh_checklist_progress()

func _layout_quickbar() -> void:
	if ckbar == null or not is_instance_valid(ckbar): return
	var total := 0.0
	var count := 0
	for child in ckbar.get_children():
		var control := child as Control
		if control.visible:
			total += control.custom_minimum_size.x
			count += 1
	if count > 1: total += float(count - 1) * 4.0
	ckbar.position.x = maxf(8.0, get_viewport().get_visible_rect().size.x - total - 8.0)

func _toast(t: String) -> void:
	toast.text = t; toast_t = 3.5

func _show_last_sim_message() -> void:
	var state: Dictionary = Sim.state()
	var messages: Array = state.get("msgs", [])
	if not messages.is_empty():
		_toast(str(messages[messages.size() - 1]))

func _on_act(a: String):
	if a.begins_with("service_visual:"):
		var key := a.get_slice(":", 1)
		var service_world = get_parent().world
		if not bool(last_s.get("onGround", false)) or float(last_s.get("v", 0.0)) >= 0.7:
			_toast("Наземные службы можно вызвать только на земле после полной остановки.")
			return
		if service_world.board == null:
			_toast("Модель наземных служб ещё не загружена.")
			return
		service_world.svc_manual = true
		service_world.svc_toggle(key)
		service_world.cam_mode = 0
		service_world.board.visible = true
		var service_enabled := float(service_world.svc_goal.get(key, 0.0)) > 0.5
		var service_names := {"jet": "Телетрап", "stairs": "Пассажирский трап", "fuel": "Топливозаправщик", "cat": "Кейтеринг", "gpu": "Наземное питание GPU", "tug": "Буксировщик"}
		_toast(str(service_names.get(key, "Служба")) + (" вызвана." if service_enabled else " убрана."))
		return
	if a.begins_with("cl:"):
		var key := a.substr(3)
		if key in CHECKLIST_AUTO_KEYS:
			_toast("Этот пункт обновляется автоматически по состоянию самолёта")
			return
		var checked := not bool(checklist_state.get(key, false))
		checklist_state[key] = checked
		if checklist_buttons.has(key) and is_instance_valid(checklist_buttons[key]):
			(checklist_buttons[key] as Button).text = ("✓  " if checked else "□  ") + str(checklist_buttons[key].get_meta("check_label", key)) + " [РУЧН]"
		_refresh_checklist_progress()
		_toast(_checklist_hint(key))
		return
	if a.begins_with("radio_page:"):
		ecam_page = a.substr(11)
		if radio_p != null:
			radio_p.queue_free()
			radio_p = null
		toggle_radio()
		return
	if a.begins_with("ev:"):
		var tx := {"avoid": "Обходим грозу — отклонение ≈ 25 км", "belts": "Пассажиры пристёгнуты"}
		_toast(str(tx.get(a.substr(3), "Выполнено")))
	match a:
		"view":
			if viewer: get_parent().world.cam_mode = 1 - get_parent().world.cam_mode
			else: get_parent().world.cycle_cam()
		"ck:fwd", "ck:left", "ck:right", "ck:up", "ck:down", "ck:other": get_parent().world.ckp.look_to(a.substr(3))
		"ck:zoom": get_parent().world.ckp.toggle_zoom()
		"ck:adjust":
			if camera_adjust_panel != null and not paused:
				camera_adjust_panel.visible = not camera_adjust_panel.visible
				if camera_adjust_panel.visible: call_deferred("_position_camera_adjust_panel")
		"ck:offset_left": _camera_nudge("x", -0.025)
		"ck:offset_right": _camera_nudge("x", 0.025)
		"ck:offset_up": _camera_nudge("y", 0.025)
		"ck:offset_down": _camera_nudge("y", -0.025)
		"ck:offset_forward": _camera_nudge("z", -0.025)
		"ck:offset_back": _camera_nudge("z", 0.025)
		"ck:offset_reset":
			get_parent().world.ckp.reset_view()
			_toast("Положение камеры сброшено")
		"svc:jet", "svc:stairs", "svc:fuel", "svc:cat", "svc:tug", "svc:walk": _svc(a.substr(4))
		"ck:seat": get_parent().world.ckp.swap_seat()
		"pause":
			if viewer: exit_pressed.emit()
			else: set_pause(true)
		"cabin": cabin_pressed.emit()
		"resume": set_pause(false)
		"settings": settings_pressed.emit()
		"exit": set_pause(false); exit_pressed.emit()
		"skipboard": get_parent().board_left = 0.0
		"services":
			if ground_service_panel != null and not viewer and not paused:
				ground_service_panel.visible = not ground_service_panel.visible
				if power_panel != null: power_panel.visible = false
		"power":
			if power_panel != null and not viewer and not paused:
				power_panel.visible = not power_panel.visible
				if ground_service_panel != null: ground_service_panel.visible = false
		"power_close":
			if power_panel != null: power_panel.visible = false
		"service_close":
			if ground_service_panel != null: ground_service_panel.visible = false
		"service_return_cockpit":
			var return_world = get_parent().world
			return_world.cam_mode = 1
			if ground_service_panel != null: ground_service_panel.visible = false
		"service_refuel":
			Sim.act("refuel")
			_show_last_sim_message()
		"service_refuel_full":
			Sim.act("refuel_full")
			_show_last_sim_message()
		"service_deice":
			Sim.act("deice")
			_show_last_sim_message()
		"service_pushback":
			var push_world = get_parent().world
			push_world.board_services["tug"] = true
			Sim.act("pushback")
			_show_last_sim_message()
		"altp": toggle_alts()
		"link": linked = not linked; _link_look()
		"radio": toggle_radio()
		"radio_close":
			if radio_p != null: radio_p.visible = false
		"mcdu": get_parent().world.ckp.cycle_mcdu()
		"cockpit_help": toggle_cockpit_help()
		"checklist": toggle_checklist()
		_:
			if a.begins_with("lamp:"): _lamp(a.substr(5))
			else:
				Sim.act(a)
				if a in ["battery", "avionics", "apu", "apu_gen", "engine_gen_1", "engine_gen_2"]:
					_show_last_sim_message()

func _ready():
	instr = Control.new(); instr.set_script(load("res://instr.gd")); add_child(instr)
	info = _lbl(22); info.position = Vector2(420, 322); info.modulate = Color(1, 1, 1, 0); add_child(info)
	wipers = WiperDraw.new(); wipers.visible = false; wipers.mouse_filter = Control.MOUSE_FILTER_IGNORE; wipers.size = Vector2(1280, 238); wipers.clip_contents = true; add_child(wipers); move_child(wipers, 0)
	topbar = _lbl(17); topbar.set_anchors_preset(Control.PRESET_CENTER_TOP); topbar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; topbar.size = Vector2(560, 30); topbar.position = Vector2(-280, 6)
	var tsb := StyleBoxFlat.new(); tsb.bg_color = Color(0.04, 0.07, 0.12, 0.72); tsb.set_corner_radius_all(14); tsb.content_margin_left = 16; tsb.content_margin_right = 16; tsb.content_margin_top = 3; tsb.content_margin_bottom = 3
	topbar.add_theme_stylebox_override("normal", tsb); topbar.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(topbar)
	hint = _lbl(24); hint.position = Vector2(300, 352); hint.add_theme_color_override("font_color", Color(0.6, 1, 0.75)); add_child(hint)
	alert = _lbl(34); alert.add_theme_color_override("font_color", Color(1, 0.35, 0.3)); alert.set_anchors_preset(Control.PRESET_CENTER_TOP); alert.position = Vector2(-220, 100); add_child(alert)
	log_l = _lbl(18); log_l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT); log_l.position = Vector2(230, -330); add_child(log_l)
	dmgbox = _lbl(18); dmgbox.position = Vector2(10, 250); dmgbox.add_theme_color_override("font_color", Color(1, 0.35, 0.3)); add_child(dmgbox)
	evbox = _lbl(20); evbox.set_anchors_preset(Control.PRESET_TOP_RIGHT); evbox.position = Vector2(-740, 74); evbox.size = Vector2(540, 200); evbox.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; add_child(evbox)
	radio_caption_bg = Panel.new()
	radio_caption_bg.position = Vector2(516, 560)   # по центру внизу, между кнопками и ползунком руля
	radio_caption_bg.size = Vector2(464, 72)
	radio_caption_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var caption_style := StyleBoxFlat.new()
	caption_style.bg_color = Color(0.015, 0.025, 0.045, 0.82)
	caption_style.border_color = Color(0.28, 0.43, 0.62, 0.65)
	caption_style.set_border_width_all(1)
	caption_style.set_corner_radius_all(10)
	radio_caption_bg.add_theme_stylebox_override("panel", caption_style)
	add_child(radio_caption_bg)
	radio_caption = _lbl(15); radio_caption.position = Vector2(526, 565); radio_caption.size = Vector2(444, 62); radio_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; radio_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; add_child(radio_caption)
	radio_caption_bg.visible = false
	# рычаги газа и штурвал рисуются одним слоем, касания обрабатываются в _input (мультитач)
	pads = Control.new(); pads.set_anchors_preset(Control.PRESET_FULL_RECT); pads.mouse_filter = Control.MOUSE_FILTER_IGNORE; pads.draw.connect(_draw_pads); add_child(pads)
	var lk := _button("СВЯЗАНЫ", "link", 118); lk.position = Vector2(33, 536); lk.add_theme_font_size_override("font_size", 14); lk.name = "link"; add_child(lk); _link_look()
	var cb := _button("САЛОН", "cabin", 114); cb.position = Vector2(157, 536); cb.add_theme_font_size_override("font_size", 16); cb.name = "cabin"; add_child(cb)
	# кнопки (ряды)
	rows = Control.new(); rows.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(rows)
	# Левый блок сдвинут от зоны касания РУДов, чтобы кнопки не перехватывали изменение тяги.
	var blocks := [
		[Vector2(302, 452), [[["ШАССИ", "gear"], ["ЗАКР −", "fl-"], ["ЗАКР +", "fl+"]], [["ТОРМОЗ", "brake"], ["РЕВЕРС", "rev"], ["АВТОТОРМ", "abrk"]], [["ПОСАДКА", "appr"], ["СЛУЖБЫ", "services"], ["×1", "warp"]]]],
		[Vector2(745, 452), [[["ВИД", "view"], ["РАДИО", "radio"], ["MCDU", "mcdu"]], [["ЧЕК", "checklist"], ["ЗАПАСН.", "altp"], ["ПАУЗА", "pause"]]]]]   # не шире 977 px: дальше штурвал
	for bl in blocks:
		var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 5); vb.position = bl[0]; rows.add_child(vb)
		for rw in bl[1]:
			var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 5); vb.add_child(hb)
			for d in rw:
				var bt := _button(d[0], d[1], 74)
				btn[d[1]] = bt
				if d[1] == "services": ground_service_button = bt
				hb.add_child(bt)
	_build_ground_service_panel()
	_build_power_panel()
	ckbar = HBoxContainer.new(); ckbar.add_theme_constant_override("separation", 4); ckbar.position = Vector2(1000, 4); ckbar.visible = false; add_child(ckbar)
	for d in [["СБРОС\nГОЛОВЫ", "ck:fwd"], ["ДРУГОЙ\nПИЛОТ", "ck:other"], ["МЕСТО\nКАП/2П", "ck:seat"], ["ЗУМ", "ck:zoom"], ["MCDU", "mcdu"], ["СПРАВКА", "cockpit_help"], ["ЧЕК", "checklist"], ["×1", "warp"], ["ЗАПАСН.", "altp"], ["ПИТАНИЕ", "power"], ["ВИД", "view"], ["ПАУЗА", "pause"]]:
		var kb := _button(d[0], d[1], 86); kb.add_theme_font_size_override("font_size", 13)
		if d[1] in ["warp", "altp", "mcdu", "checklist"]: btn["c_" + d[1]] = kb
		if d[1] == "power": cockpit_power_button = kb; cockpit_power_button.visible = false
		if d[1] in ["ck:other", "ck:seat", "ck:zoom", "altp", "ck:fwd"]: kb.visible = false
		ckbar.add_child(kb)
	var camera_btn := _button("КАМЕРА", "ck:adjust", 86)
	camera_btn.add_theme_font_size_override("font_size", 13)
	ckbar.add_child(camera_btn)
	# Быстрая панель кабины прижимается к правому краю с учётом только видимых кнопок.
	var quickbar_width := 0.0
	var quickbar_visible_count := 0
	for child in ckbar.get_children():
		var quick_button := child as Control
		if quick_button.visible:
			quickbar_width += quick_button.custom_minimum_size.x
			quickbar_visible_count += 1
	if quickbar_visible_count > 1:
		quickbar_width += float(quickbar_visible_count - 1) * 4.0
	ckbar.position = Vector2(maxf(8.0, get_viewport().get_visible_rect().size.x - quickbar_width - 8.0), 4.0)
	# Отдельная кнопка наземных служб в кабине: сверху слева, не рядом с РУДами.
	cockpit_service_button = _button("СЛУЖБЫ", "services", 116)
	cockpit_service_button.name = "CockpitServicesButton"
	cockpit_service_button.custom_minimum_size = Vector2(116, 46)
	cockpit_service_button.add_theme_font_size_override("font_size", 14)
	cockpit_service_button.position = Vector2(14, 54)
	cockpit_service_button.z_index = 30
	cockpit_service_button.visible = false
	add_child(cockpit_service_button)
	_build_camera_adjust_panel()
	_build_lightp()
	# Дублирующая HUD-панель AP/gear/flaps/brake убрана из зоны рядом с РУДами.
	# Эти органы управления остаются доступны на физических элементах 3D-кабины.
	_build_appanel()
	flash_rect = ColorRect.new(); flash_rect.color = Color(0.92, 0.95, 1.0, 0.0); flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT); flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(flash_rect)
	toast = _lbl(30); toast.add_theme_color_override("font_color", Color(0.5, 1, 0.65)); toast.set_anchors_preset(Control.PRESET_CENTER_TOP); toast.position = Vector2(-300, 150); toast.modulate = Color(1, 1, 1, 0); add_child(toast)
	ev_row = HBoxContainer.new(); ev_row.set_anchors_preset(Control.PRESET_TOP_RIGHT); ev_row.position = Vector2(-640, 210); add_child(ev_row)
	var start := _button("ЗАПУСК ДВИГАТЕЛЕЙ", "start", 240); start.position = Vector2(450, 215); start.name = "start"; add_child(start)
	# запасные
	altp = PanelContainer.new(); altp.visible = false; altp.position = Vector2(300, 90); add_child(altp)
	altp_v = VBoxContainer.new(); altp.add_child(altp_v)
	_build_pause()

const LV_X := [38.0, 155.0]
var lefty := false
func _lv_rect(i: int) -> Rect2: return Rect2(LV_X[i] if not lefty else 1280.0 - LV_X[1 - i] - 104.0, 304.0, 104, 222)
func yoke_home() -> Vector2:
	if cockpit: return Vector2(130, 545) if lefty else Vector2(1150, 545)
	return Vector2(185, 468) if lefty else Vector2(1095, 468)
func rud_rect() -> Rect2:
	var h := yoke_home()
	if cockpit: return Rect2(h.x - 105.0, h.y - 148.0, 210.0, 40.0)
	return Rect2(h.x - 105.0, h.y + 112.0, 210.0, 40.0)
func set_lefty(on: bool) -> void:
	lefty = on; y_org = Vector2(160, 470) if on else Vector2(1120, 470)
	get_node("link").position = Vector2(1009, 536) if on else Vector2(33, 536)
	get_node("cabin").position = Vector2(1133, 536) if on else Vector2(157, 536)
	pads.queue_redraw()

func _draw_pads():
	var fnt := ThemeDB.fallback_font
	for i in range(2):
		var r := _lv_rect(i); var v: float = thr[i]
		var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.34, 0.35, 0.4, 0.92); sb.set_corner_radius_all(20); sb.border_color = Color(0.62, 0.68, 0.8, 0.9); sb.set_border_width_all(3)
		pads.draw_style_box(sb, r)
		pads.draw_colored_polygon(PackedVector2Array([r.position + Vector2(8, 30), r.position + Vector2(r.size.x - 8, 30), r.position + Vector2(8, 118)]), Color(0.45, 0.55, 0.3, 0.9))
		pads.draw_line(r.position + Vector2(2, 138), r.position + Vector2(r.size.x - 2, 60), Color(1, 1, 1, 0.95), 5.0)
		var lvl := r.end.y - 34.0 - (r.size.y - 70.0) * v
		pads.draw_rect(Rect2(r.position.x + 4, lvl, r.size.x - 8, r.end.y - 34.0 - lvl), Color(0.3, 0.75, 1.0, 0.28))
		pads.draw_rect(Rect2(r.position.x - 3, lvl - 5, r.size.x + 6, 10), Color(1, 1, 1, 0.97))
		var dy := r.end.y - 34.0 - (r.size.y - 70.0) * 0.18
		for dx in range(0, int(r.size.x) - 8, 12): pads.draw_line(Vector2(r.position.x + 4 + dx, dy), Vector2(r.position.x + 12 + dx, dy), Color(1, 1, 1, 0.85), 2.0)
		pads.draw_string(fnt, r.position + Vector2(12, 24), "ВЗЛЁТ ▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.95))
		pads.draw_string(fnt, Vector2(r.position.x + 8, dy + 22), "▼ РУЛЕНИЕ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.95))
		pads.draw_string(fnt, Vector2(r.position.x + 30, r.end.y - 8), "%d%%" % int(v * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		pads.draw_string(fnt, r.position + Vector2(36, -6), "ДВ%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	var rr := rud_rect()
	var rsb := StyleBoxFlat.new(); rsb.bg_color = Color(0.1, 0.12, 0.16, 0.7); rsb.set_corner_radius_all(20); rsb.border_color = Color(0.9, 0.95, 1, 0.85); rsb.set_border_width_all(3)
	pads.draw_style_box(rsb, rr)
	var rc := rr.get_center()
	pads.draw_line(Vector2(rr.position.x + 26, rc.y), Vector2(rr.end.x - 26, rc.y), Color(1, 1, 1, 0.35), 2.0)
	pads.draw_line(Vector2(rc.x, rc.y - 9), Vector2(rc.x, rc.y + 9), Color(1, 1, 1, 0.5), 2.0)
	pads.draw_string(fnt, Vector2(rr.position.x + 8, rc.y + 6), "◀", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.8)); pads.draw_string(fnt, Vector2(rr.end.x - 24, rc.y + 6), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.8))
	var rk := Vector2(rc.x + rud * (rr.size.x * 0.5 - 24.0), rc.y)
	pads.draw_circle(rk, 17, Color(0.95, 0.96, 1, 0.95)); pads.draw_circle(rk, 6, Color(0.2, 0.22, 0.28))
	pads.draw_string(fnt, Vector2(rc.x - 52, rr.position.y - 5 if cockpit else rr.end.y + 14), "ПОВОРОТ / РУЛЬ", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.75))
	if cockpit and not fingers.values().has("yoke"):
		var h0 := yoke_home()
		pads.draw_arc(h0, 90, 0, TAU, 48, Color(0.9, 0.95, 1, 0.3), 3.0)
		pads.draw_string(fnt, h0 + Vector2(-30, -10), "ШТУРВАЛ", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.5))
		return
	var o := y_org if fingers.values().has("yoke") else yoke_home()
	var k := o + yoke_knob * 95.0
	pads.draw_circle(o, 100, Color(0.45, 0.48, 0.5, 0.55)); pads.draw_arc(o, 100, 0, TAU, 48, Color(0.9, 0.95, 1, 0.8), 3.0)
	# штурвал U-образный: поворот по крену, смещение по тангажу
	var ang := yoke_knob.x * 1.1
	var pts := PackedVector2Array()
	for t in range(0, 17):
		var u := float(t) / 16.0 * PI
		pts.append(k + Vector2(-62.0 * cos(u), 22.0 + 46.0 * sin(u) - 22.0).rotated(ang))
	var gl := k + Vector2(-62, -26).rotated(ang); var gr := k + Vector2(62, -26).rotated(ang)
	pads.draw_line(gl, pts[0], Color(0.18, 0.2, 0.26, 0.95), 14.0); pads.draw_line(gr, pts[16], Color(0.18, 0.2, 0.26, 0.95), 14.0)
	pads.draw_polyline(pts, Color(0.18, 0.2, 0.26, 0.95), 14.0)
	pads.draw_circle(gl, 9, Color(1, 0.7, 0.2)); pads.draw_circle(gr, 9, Color(1, 0.7, 0.2))
	pads.draw_line(k + Vector2(0, 24).rotated(ang), k + Vector2(0, 90), Color(0.15, 0.17, 0.22, 0.9), 14.0)
	pads.draw_string(fnt, o + Vector2(-30, -78), "ШТУРВАЛ", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.8))

func _build_camera_adjust_panel() -> void:
	camera_adjust_panel = PanelContainer.new()
	camera_adjust_panel.name = "CockpitCameraAdjust"
	camera_adjust_panel.visible = false
	camera_adjust_panel.custom_minimum_size = Vector2(370, 228)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.075, 0.96)
	panel_style.border_color = Color(0.38, 0.58, 0.82, 0.9)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 10
	camera_adjust_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(camera_adjust_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	camera_adjust_panel.add_child(outer)
	var heading := _lbl(16)
	heading.text = "ПОЛОЖЕНИЕ КАМЕРЫ  ·  ШАГ 2,5 СМ"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(heading)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 4)
	outer.add_child(grid)
	for data in [["", ""], ["▲", "ck:offset_up"], ["", ""], ["◀", "ck:offset_left"], ["СБРОС", "ck:offset_reset"], ["▶", "ck:offset_right"], ["", ""], ["▼", "ck:offset_down"], ["", ""]]:
		if str(data[1]) == "":
			var spacer := Control.new()
			spacer.custom_minimum_size = Vector2(92, 42)
			grid.add_child(spacer)
		else:
			var move_button := _button(str(data[0]), str(data[1]), 92)
			move_button.custom_minimum_size = Vector2(92, 42)
			move_button.add_theme_font_size_override("font_size", 15)
			grid.add_child(move_button)
	var depth := HBoxContainer.new()
	depth.add_theme_constant_override("separation", 6)
	outer.add_child(depth)
	var closer := _button("БЛИЖЕ", "ck:offset_forward", 120)
	closer.custom_minimum_size = Vector2(120, 42)
	var farther := _button("ДАЛЬШЕ", "ck:offset_back", 120)
	farther.custom_minimum_size = Vector2(120, 42)
	var done := _button("ГОТОВО", "ck:adjust", 90)
	done.custom_minimum_size = Vector2(90, 42)
	depth.add_child(closer)
	depth.add_child(farther)
	depth.add_child(done)
	camera_adjust_panel.resized.connect(_position_camera_adjust_panel)
	get_viewport().size_changed.connect(_position_camera_adjust_panel)
	call_deferred("_position_camera_adjust_panel")

# Keep camera controls fully visible on different phone aspect ratios and viewport sizes.
func _position_camera_adjust_panel() -> void:
	if camera_adjust_panel == null or not is_instance_valid(camera_adjust_panel): return
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_size := camera_adjust_panel.size
	if panel_size.x < 1.0 or panel_size.y < 1.0:
		panel_size = camera_adjust_panel.custom_minimum_size
	var fit_x := (viewport_size.x - 24.0) / maxf(panel_size.x, 1.0)
	var fit_y := (viewport_size.y - 24.0) / maxf(panel_size.y, 1.0)
	var fit_scale := clampf(minf(1.0, minf(fit_x, fit_y)), 0.5, 1.0)
	camera_adjust_panel.scale = Vector2.ONE * fit_scale
	var rendered_size := panel_size * fit_scale
	camera_adjust_panel.position = Vector2(
		maxf(8.0, (viewport_size.x - rendered_size.x) * 0.5),
		maxf(8.0, (viewport_size.y - rendered_size.y) * 0.5)
	)

func _camera_nudge(axis: String, amount: float) -> void:
	if get_parent() == null or get_parent().world == null or get_parent().world.ckp == null: return
	get_parent().world.ckp.adjust_view(axis, amount)

func _all_buttons(n: Node, out: Array):
	for c in n.get_children():
		if c is Button and c.is_visible_in_tree() and not c.disabled: out.append(c)
		_all_buttons(c, out)

var tpos := {}
var pinch_prev := 0.0
var pinching := false
func _pinch_track(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: tpos[e.index] = e.position
		else: tpos.erase(e.index); pinch_prev = 0.0; pinching = false
	elif e is InputEventScreenDrag:
		tpos[e.index] = e.position
		var ids := []
		for i in tpos.keys():
			if fingers.get(i, "") in ["orb", "look"]: ids.append(i)
		if ids.size() >= 2:
			var d: float = (tpos[ids[0]] as Vector2).distance_to(tpos[ids[1]])
			if pinch_prev > 0.0 and d > 4.0:
				var k := clampf(pinch_prev / d, 0.9, 1.1)
				var w: Node3D = get_parent().world
				if cockpit: w.ckp.pinch = clampf(w.ckp.pinch * k, 0.4, 1.25)
				else: w.orbit_d = clampf(w.orbit_d * k, 0.35, 5.0)
			pinch_prev = d; pinching = true
		else:
			pinch_prev = 0.0; pinching = false

func _input(e: InputEvent):
	if not visible: return
	_pinch_track(e)
	if e is InputEventScreenTouch:
		var idx: int = e.index
		if e.pressed:
			var bs := []; _all_buttons(pause_ui if paused else self, bs)
			for b in bs:
				if b.get_global_rect().has_point(e.position): b.pressed.emit(); return
			if paused: return
			if cockpit and e.position.y < 40.0: get_parent().world.toggle_lights(); return
			if instr.mode > 0 and instr.radar_rect().has_point(e.position): instr.cycle_range(); return
			if viewer:
				if cockpit: fingers[idx] = "look"; look_mv[idx] = 0.0; look_p0[idx] = e.position
				else: fingers[idx] = "orb"
				return
			for i in range(2):
				if _lv_rect(i).grow(18).has_point(e.position): fingers[idx] = "t%d" % i; _set_thr(i, e.position); return
			if rud_rect().grow(14).has_point(e.position): fingers[idx] = "rud"; _set_rud(e.position); return
			if cockpit:
				if yoke_home().distance_to(e.position) < 92.0: fingers[idx] = "yoke"; y_org = e.position; _set_yoke(Vector2.ZERO)
				else:
					var kn: Dictionary = get_parent().world.ckp.knob_at(e.position)
					if not kn.is_empty():
						fingers[idx] = "stick" if str(kn.get("kind", "")) == "mstick" else "knob"
						knob_it[idx] = kn; look_mv[idx] = 0.0; look_p0[idx] = e.position; knob_acc[idx] = 0.0
					else: fingers[idx] = "look"; look_mv[idx] = 0.0; look_p0[idx] = e.position
				return
			if (e.position.x < 580 if lefty else e.position.x > 700) and e.position.y > 230: fingers[idx] = "yoke"; y_org = e.position; _set_yoke(Vector2.ZERO)
		else:
			if fingers.get(idx, "") == "yoke" or fingers.get(idx, "") == "stick": _set_yoke(Vector2.ZERO)
			if fingers.get(idx, "") == "rud": rud = 0.0; Sim.ctl({"rud": 0.0}); pads.queue_redraw()
			if fingers.get(idx, "") == "look" and float(look_mv.get(idx, 99.0)) < 14.0: get_parent().world.ckp.pick(look_p0[idx])
			if fingers.get(idx, "") == "knob" and float(look_mv.get(idx, 99.0)) < 14.0: get_parent().world.ckp.pick(look_p0[idx])
			fingers.erase(idx)
	elif e is InputEventScreenDrag:
		var f: String = fingers.get(e.index, "")
		if pinching and f in ["orb", "look"]: return
		if f == "orb":
			var w3: Node3D = get_parent().world
			w3.orbit -= e.relative.x * 0.35; w3.orbit_up = clampf(w3.orbit_up + e.relative.y * 0.004, -0.2, 1.4)
		elif f == "look":
			look_mv[e.index] = float(look_mv.get(e.index, 0.0)) + e.relative.length()
			if float(look_mv[e.index]) >= 14.0: get_parent().world.ckp.look_drag(e.relative)
		elif f == "knob":
			look_mv[e.index] = float(look_mv.get(e.index, 0.0)) + e.relative.length()
			if float(look_mv[e.index]) >= 14.0:
				var knob_axis: float = -e.relative.y if str(knob_it[e.index].get("kind", "")) == "mthrottle" else e.relative.x
				knob_acc[e.index] = float(knob_acc.get(e.index, 0.0)) + knob_axis
				while absf(float(knob_acc[e.index])) >= 16.0:
					var dr := 1 if float(knob_acc[e.index]) > 0.0 else -1
					knob_acc[e.index] = float(knob_acc[e.index]) - 16.0 * dr
					get_parent().world.ckp.knob_step(knob_it[e.index], dr)
		elif f == "stick":
			look_mv[e.index] = float(look_mv.get(e.index, 0.0)) + e.relative.length()
			if float(look_mv[e.index]) >= 14.0: get_parent().world.ckp.stick_drag(knob_it[e.index], e.relative)
		elif f == "yoke": _set_yoke(e.position - y_org)
		elif f == "rud": _set_rud(e.position)
		elif f.begins_with("t"): _set_thr(int(f.substr(1)), e.position)

func _step_3d_throttle(i: int, direction: int) -> void:
	if i < 0 or i > 1: return
	var value := clampf(float(thr[i]) + 0.05 * float(direction), 0.0, 1.0)
	if linked:
		thr = [value, value]
		Sim.ctl({"thr": value, "split": false})
	else:
		thr[i] = value
		Sim.ctl({"split": true, "t1": thr[0], "t2": thr[1], "thr": maxf(thr[0], thr[1])})
	pads.queue_redraw()

func _nudge_yoke(delta: Vector2) -> void:
	_set_yoke(yoke_knob * 95.0 + delta)
func _set_thr(i: int, p: Vector2):
	var r := _lv_rect(i); var v := clampf((r.end.y - p.y) / r.size.y, 0.0, 1.0)
	if linked: thr = [v, v]; Sim.ctl({"thr": v, "split": false})
	else: thr[i] = v; Sim.ctl({"split": true, "t1": thr[0], "t2": thr[1], "thr": maxf(thr[0], thr[1])})
	pads.queue_redraw()

func _set_rud(p: Vector2) -> void:
	var rr := rud_rect()
	rud = clampf((p.x - rr.get_center().x) / (rr.size.x * 0.5 - 24.0), -1.0, 1.0)
	Sim.ctl({"rud": rud}); pads.queue_redraw()

func _set_yoke(d: Vector2):
	d = d / 95.0
	if d.length() > 1.0: d = d.normalized()
	d = d * (0.45 + 0.55 * d.length())   # мягче у центра
	yoke_knob = d; roll = d.x; stick = -d.y
	Sim.ctl({"stick": stick, "roll": roll}); pads.queue_redraw()

func _unhandled_key_input(e: InputEvent):
	pass

func toggle_alts():
	altp.visible = not altp.visible
	if altp.visible: refresh_alts()

func refresh_alts():
	for ch in altp_v.get_children(): ch.queue_free()
	var h := _lbl(20); h.text = "Запасные аэродромы"; altp_v.add_child(h)
	var list := Sim.alts()
	for a in list:
		var b := Button.new(); b.text = "%s — %d км%s" % [a.label, int(a.d / 1000.0), "" if a.ok else "  (не подходит)"]
		b.disabled = not a.ok; b.focus_mode = Control.FOCUS_NONE; b.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.custom_minimum_size = Vector2(520, 50)
		var i: int = a.i
		b.pressed.connect(func(): if Sim.divert(i): altp.visible = false)
		altp_v.add_child(b)
	var x := Button.new(); x.mouse_filter = Control.MOUSE_FILTER_IGNORE; x.text = "Закрыть"; x.pressed.connect(func(): altp.visible = false); altp_v.add_child(x)

const CARD := ["С", "СВ", "В", "ЮВ", "Ю", "ЮЗ", "З", "СЗ"]
func _topbar(s: Dictionary) -> void:
	topbar.visible = not viewer and not paused
	if not topbar.visible: return
	var hd := fposmod(float(s.hdg), 360.0)
	var tm := int(float(s.t))
	var w: Dictionary = s.wx
	topbar.text = "ВЕТЕР %03d°/%d   %02d:%02d   КУРС %03d° %s" % [
		int(round(float(w.dir) / 10.0) * 10.0) % 360, int(round(float(w.spd))), tm / 60, tm % 60, int(hd), CARD[int(round(hd / 45.0)) % 8]]
	topbar.position.y = 80.0

func update_state(s: Dictionary):
	if s.is_empty(): return
	var c: Dictionary = s.c
	last_s = s
	_sync_checklist_from_state(s)
	if ground_service_button != null:
		var services_allowed := bool(s.get("onGround", false)) and float(s.get("v", 0.0)) < 0.7 and not viewer and not paused
		ground_service_button.visible = services_allowed
		if not services_allowed and ground_service_panel != null: ground_service_panel.visible = false
		if cockpit_service_button != null:
			cockpit_service_button.visible = cockpit and not viewer and not paused and services_allowed
		if cockpit_power_button != null:
			cockpit_power_button.visible = cockpit and not viewer and not paused
		var electrical_state: Dictionary = s.get("elec", {})
		if cockpit_power_button != null:
			cockpit_power_button.text = "ПИТАНИЕ ✓" if bool(electrical_state.get("available", false)) and bool(electrical_state.get("avionics", false)) else "ПИТАНИЕ !"
		if power_status_label != null:
			var has_power := bool(electrical_state.get("available", false))
			var avionics_on := bool(electrical_state.get("avionics", false))
			power_status_label.text = ("ШИНА ПИТАНИЯ: ЕСТЬ" if has_power else "ШИНА ПИТАНИЯ: НЕТ") + "\nАВИОНИКА: " + ("ВКЛЮЧЕНА" if avionics_on else "ВЫКЛЮЧЕНА") + "\nЕсли экраны тёмные: включите аккумулятор, затем авионику; при необходимости запустите ВСУ."
		_layout_quickbar()
	if cockpit != _ck_prev: _ck_prev = cockpit; pads.queue_redraw()
	instr.put(s, mode, cockpit)
	info.visible = false
	topbar.visible = false
	if lightp: lightp.visible = cockpit and not paused and not viewer and get_parent().world.ckp.pitch > 0.42
	if viewer:
		for n in [hint, alert, log_l, evbox, radio_caption, radio_caption_bg]: n.visible = false
	log_l.position = Vector2(130, -540) if cockpit else Vector2(300, -300)
	evbox.position.y = 70.0   # ниже верхней плашки маршрута
	info.text = "В/С %+d м/с   М %.2f   топливо %d кг" % [float(s.vs), float(s.mach), float(s.fuel)]
	hint.text = str(s.hint)
	var wt := []
	for k in ["pullup", "gear", "sink", "terrain", "stall", "over", "flaps", "fuel0", "lowfuel", "elec_dc", "elec_ac", "battery_low"]:
		if s.warnings.has(k) and not (k == "flaps" and s.warnings.has("gear")) and not (k == "lowfuel" and s.warnings.has("fuel0")): wt.append(WARN[k])
	alert.text = "  ".join(s.alerts) if s.alerts.size() > 0 else "  ".join(wt.slice(0, 2))
	log_l.text = "\n".join(s.msgs)
	var captions: Array = []
	var sim_time := float(s.get("t", 0.0))
	for raw in s.get("radioMsgs", []):
		# JS передаёт отдельный журнал с временем каждой реплики; лог истории
		# msgs остаётся простым списком строк и не используется как таймер.
		if not raw is Dictionary: continue
		var age := sim_time - float(raw.get("t", sim_time))
		if age < 0.0 or age > 8.0: continue
		var line := str(raw.get("text", ""))
		if line.begins_with("📻"): captions.append("ДИСПЕТЧЕР: " + line.substr(2).strip_edges())
		elif line.begins_with("🎧"): captions.append("ВТОРОЙ ПИЛОТ: " + line.substr(2).strip_edges())
		elif line.begins_with("🧑‍✈️"): captions.append("ПИЛОТ: " + line.substr(2).strip_edges())
	radio_caption.text = "\n".join(captions.slice(maxi(0, captions.size() - 2)))
	radio_caption_bg.position.y = 508.0 if cockpit else 560.0   # в кабине внизу ещё ряд кнопок
	radio_caption.position.y = radio_caption_bg.position.y + 5.0
	radio_caption.visible = not viewer and not paused and not captions.is_empty()
	radio_caption_bg.visible = radio_caption.visible
	var dl: Array = s.get("dmg", [])
	dmgbox.visible = dl.size() > 0 and not cockpit
	dmgbox.text = "ПОВРЕЖДЕНИЯ:\n• " + "\n• ".join(dl) if dl.size() > 0 else ""
	flash_rect.color.a = clampf(float(s.get("fx", {}).get("flash", 0.0)) * 0.55, 0.0, 0.55)
	toast_t = maxf(0.0, toast_t - get_process_delta_time()); toast.modulate.a = clampf(toast_t, 0.0, 1.0)
	if s.ev:
		var t := "⚠ " + str(s.ev.title) + "\n"
		for st in s.ev.steps: t += ("✓ " if st.done else "• ") + str(st.t) + "\n"
		evbox.text = t
	else: evbox.text = ""
	var key := ""
	for b in s.evBtns: key += b.k + "|"
	if key != last_ev_keys:
		last_ev_keys = key
		for ch in ev_row.get_children(): ch.queue_free()
		for b in s.evBtns:
			var bb := _button(str(b.t), "ev:" + str(b.k), 200); ev_row.add_child(bb)
	_labels(s, c)
	_mark("gear", c.gear); _mark("brake", c.brake); _mark("ap", c.apOn); _mark("at", c.atOn); _mark("appr", c.appr); _mark("rev", c.rev)
	var st = get_node_or_null("start"); var bl = get_node_or_null("board_l")
	if st:
		var run: bool = float(s.eng[0]) > 0.5 or float(s.eng[1]) > 0.5
		var stopped: bool = bool(s.onGround) and float(s.v) < 2.5 and float(s.thr) < 0.02
		var free: bool = not viewer and not (bl != null and bl.visible) and not cockpit
		st.visible = free and int((s.get("fx", {}) as Dictionary).get("evac", 0)) == 0 and (stopped if run else (not s.air and float(s.thr) < 0.01))
		(st as Button).text = "ВЫКЛЮЧИТЬ ДВИГАТЕЛИ" if run else "ЗАПУСК ДВИГАТЕЛЕЙ"
	if c.atOn and not fingers.values().has("t0") and not fingers.values().has("t1"): thr = [float(c.thr), float(c.thr)]; pads.queue_redraw()

func _labels(s: Dictionary, c: Dictionary):
	var gr := float(s.gear)
	btn["gear"].text = "ШАССИ\n" + ("▼" if gr > 0.98 else ("▲" if gr < 0.02 else "…"))
	btn["fl-"].text = "ЗАКР −\n(%s)" % str(s.flapName)
	if btn.has("k_gear"): btn["k_gear"].text = "ШАССИ\n" + ("▼" if gr > 0.98 else ("▲" if gr < 0.02 else "…"))
	if btn.has("k_fl-"): btn["k_fl-"].text = "ЗАКР −\n(%s)" % str(s.flapName)
	btn["warp"].text = "×%d" % int(c.warp); btn["c_warp"].text = "×%d" % int(c.warp)
	if btn.has("mcdu"): btn["mcdu"].text = "MCDU\n" + str(get_parent().world.ckp.mcdu_page)
	if btn.has("c_mcdu"): btn["c_mcdu"].text = "MCDU\n" + str(get_parent().world.ckp.mcdu_page)
	var checklist_done := 0
	for state in checklist_state.values():
		if bool(state): checklist_done += 1
	if btn.has("checklist"): btn["checklist"].text = "ЧЕК %d/%d" % [checklist_done, checklist_buttons.size()]
	if btn.has("c_checklist"): btn["c_checklist"].text = "ЧЕК\n%d/%d" % [checklist_done, checklist_buttons.size()]
	btn["abrk"].text = "АВТОТОРМ\n" + ["—", "1", "2", "MAX"][clampi(int(c.get("abrk", 0)), 0, 3)]
	btn["view"].text = "ВИД:\n" + ["СНАРУЖИ", "КАБИНА", "БАШНЯ", "КРЫЛО", "ХВОСТ", "ШАССИ", "СЗАДИ", "СПЕРЕДИ"][get_parent().world.cam_mode]
	_mark("nav", c.get("nav", true)); _mark("taxi", c.get("taxiAuto", false)); _ap_update(s, c)

func _mark(k: String, on) -> void:
	if btn.has("k_" + k): btn["k_" + k].modulate = Color(0.55, 1, 0.65) if on else Color(1, 1, 1)
	if btn.has(k): btn[k].modulate = Color(0.55, 1, 0.65) if on else Color(1, 1, 1)


class WiperDraw extends Control:
	var t := 0.0
	func _process(d: float) -> void:
		t += d; queue_redraw()
	func _draw() -> void:
		if not get_parent().get("cockpit"): return
		var a := 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 3.2))
		for px in [420.0, 760.0]:
			var piv := Vector2(px, 236.0)
			var ang := deg_to_rad(-10.0 - 62.0 * a)
			var tip := piv + Vector2(cos(ang), sin(ang)) * 250.0
			draw_line(piv, tip, Color(0.04, 0.04, 0.05, 0.9), 7.0)
			draw_line(piv.lerp(tip, 0.18), tip, Color(0.12, 0.12, 0.14, 0.95), 4.0)
