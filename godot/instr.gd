extends Control
# Приборы: PFD (горизонт, скорость, высота, курс) и панель двигателей/систем. Режим 0 — скрыто, 1 — PFD, 2 — всё.
var s := {}
var mode := 0
var cockpit := false
var kind := ""      # экран кабины: pfd / nd / eng / sys / stby / mcdu
var nd_mode := 0
var nd_filters := {"cstr": true, "wpt": true, "ils": false, "vor": false}
var ecam_page := "STS"
var mcdu_page := "F-PLN"
var airbus := false  # Airbus использует отдельную компоновку PFD/ECAM
var chrono_seconds := 0.0
var panel := false   # отрисовка приборной панели в текстуру 3D-кабины
var font: Font

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	font = ThemeDB.fallback_font

func put(st: Dictionary, m: int, ck: bool):
	s = st; mode = m; cockpit = ck; queue_redraw()

func _t(p: Vector2, txt: String, sz := 18, col := Color.WHITE):
	draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func _draw():
	if s.is_empty(): return
	if kind != "": _screen(); return
	if panel: draw_set_transform(Vector2(0, -300)); _panel(); return
	_topbar()
	_radar(radar_rect().get_center(), 112.0)

# Верхняя статус-панель: маршрут, оставшаяся дистанция и расчётное время.
# Компоновка компактнее в кабине, чтобы не перекрывать быстрые кнопки.
func _topbar():
	var r := Rect2(276, 10, 460, 62) if cockpit else Rect2(250, 10, 780, 68)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.018, 0.035, 0.058, 0.90)
	sb.border_color = Color(0.27, 0.48, 0.66, 0.72)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	sb.shadow_size = 9
	draw_style_box(sb, r)
	# Тонкий световой кант и нижняя линия придают панели глубину, не отвлекая от полёта.
	draw_line(r.position + Vector2(16, 2), Vector2(r.end.x - 16, r.position.y + 2), Color(0.68, 0.84, 1.0, 0.20), 1.0, true)
	draw_line(r.position + Vector2(14, r.size.y - 2), Vector2(r.end.x - 14, r.size.y - 2), Color(0.24, 0.62, 0.82, 0.32), 1.0, true)
	var compact := cockpit
	var route_w := r.size.x * (0.46 if compact else 0.45)
	var distance_w := r.size.x * (0.26 if compact else 0.27)
	var sep1 := r.position.x + route_w
	var sep2 := sep1 + distance_w
	draw_line(Vector2(sep1, r.position.y + 11), Vector2(sep1, r.end.y - 11), Color(0.48, 0.62, 0.76, 0.28), 1.0, true)
	draw_line(Vector2(sep2, r.position.y + 11), Vector2(sep2, r.end.y - 11), Color(0.48, 0.62, 0.76, 0.28), 1.0, true)
	var label_col := Color(0.62, 0.73, 0.84, 0.92)
	var route_col := Color(0.94, 0.97, 1.0)
	var value_col := Color(0.42, 0.92, 0.72)
	var label_size := 10 if compact else 11
	var route_size := 17 if compact else 21
	var metric_size := 20 if compact else 25
	_t(Vector2(r.position.x + 16, r.position.y + 20), "МАРШРУТ", label_size, label_col)
	_t(Vector2(r.position.x + 16, r.position.y + (46 if compact else 49)), "%s  →  %s" % [str(s.rw0.id), str(s.rw1.id)], route_size, route_col)
	var dist_km := maxi(0, roundi(float(s.dist) / 1000.0))
	var distance_x := sep1 + (11 if compact else 18)
	_t(Vector2(distance_x, r.position.y + 20), "ДИСТАНЦИЯ", label_size, label_col)
	_t(Vector2(distance_x, r.position.y + (46 if compact else 50)), "%d км" % dist_km, metric_size, value_col)
	var dk := maxf(float(s.dist), 0.0)
	var alt := float(s.alt)
	var speed := maxf(float(s.v), 120.0) if (alt > 4000.0 or dk < 120000.0) else maxf(float(s.v), 200.0)
	var eta_minutes := int(dk / speed / 60.0)
	var eta_text := "%02d:%02d" % [eta_minutes / 60, eta_minutes % 60]
	var eta_x := sep2 + (10 if compact else 18)
	_t(Vector2(eta_x, r.position.y + 20), "ОСТАЛОСЬ", label_size, label_col)
	# Маленький индикатор времени рядом с ETA.
	var clock_center := Vector2(eta_x + 5, r.position.y + (40 if compact else 43))
	draw_arc(clock_center, 5.0, 0.0, TAU, 20, Color(0.62, 0.82, 0.94, 0.9), 1.2, true)
	draw_line(clock_center, clock_center + Vector2(0, -3.0), Color(0.62, 0.82, 0.94, 0.9), 1.1, true)
	draw_line(clock_center, clock_center + Vector2(2.5, 1.5), Color(0.62, 0.82, 0.94, 0.9), 1.1, true)
	_t(Vector2(eta_x + 14, r.position.y + (46 if compact else 50)), eta_text, metric_size, route_col)

# ленты скорости и высоты по бокам от самолёта
func _tapes():
	var spd := float(s.ias) * 3.6; var alt := float(s.alt)
	_tape(Rect2(378, 117, 58, 200), spd, 20.0, 1.2, true)
	_tape(Rect2(806, 117, 66, 200), alt, 50.0, 0.8, false)

func _tape(r: Rect2, val: float, step: float, k: float, left: bool):
	draw_rect(r, Color(0.05, 0.08, 0.12, 0.7), true)
	var cy := r.get_center().y
	for i in range(-7, 8):
		var v := roundf(val / step) * step + i * step
		var y := cy - (v - val) * k
		if y < r.position.y + 12 or y > r.end.y - 12 or v < 0: continue
		var x := r.end.x if left else r.position.x
		draw_line(Vector2(x, y), Vector2(x + (-9 if left else 9), y), Color.WHITE, 2.0)
		_t(Vector2(r.position.x + 6, y + 6), "%d" % v, 17)
	draw_rect(Rect2(r.position.x, cy - 15, r.size.x, 30), Color(0, 0, 0, 0.92))
	_t(Vector2(r.position.x + 6, cy + 8), "%d" % val, 22, Color(0.45, 1, 0.55))

# кабина: подголовник, лобовое, MCP, приборная панель (по фото кабины 737)
func _cockpit():
	var dk := Color(0.09, 0.1, 0.12); var md := Color(0.16, 0.17, 0.2)
	draw_rect(Rect2(0, 0, 1280, 62), md); draw_rect(Rect2(0, 54, 1280, 10), dk)
	for i in range(64):   # верхняя панель: тумблеры и лампы
		var x := 10.0 + i * 19.8
		for j in range(2):
			var on: bool = (i * 7 + j * 3) % 5 == 0
			draw_rect(Rect2(x, 6 + j * 24, 12, 14), Color(0.95, 0.6, 0.15) if on else Color(0.3, 0.32, 0.36))
			draw_circle(Vector2(x + 6, 13 + j * 24), 3, Color(0.85, 0.87, 0.9))
	for x in [0.0, 330.0, 620.0, 930.0, 1276.0]: draw_rect(Rect2(x, 0, 4, 58), dk)
	draw_colored_polygon(PackedVector2Array([Vector2(0, 64), Vector2(95, 64), Vector2(40, 310), Vector2(0, 310)]), dk)
	draw_colored_polygon(PackedVector2Array([Vector2(1280, 64), Vector2(1185, 64), Vector2(1240, 310), Vector2(1280, 310)]), dk)
	draw_rect(Rect2(626, 64, 28, 250), dk)
	draw_rect(Rect2(0, 300, 1280, 340), Color(0.11, 0.12, 0.14)); draw_rect(Rect2(0, 300, 1280, 36), Color(0.05, 0.06, 0.07))
	draw_rect(Rect2(330, 305, 620, 26), Color(0.02, 0.02, 0.03))   # MCP
	var vals := [["СК", "%d" % (float(s.ias) * 3.6)], ["КУРС", "%03d" % float(s.hdg)], ["ВЫС", "%d" % float(s.c.apAlt)], ["В/С М/МИН", "%+d" % int(round(float(s.vs) * 60.0))], ["М", "%.2f" % float(s.mach)]]
	for i in range(5):
		_t(Vector2(346 + i * 120, 324), "%s %s" % [vals[i][0], vals[i][1]], 16, Color(0.4, 1, 0.5))
	_pfd(Vector2(200, 340), 70.0); _pfd(Vector2(950, 340), 70.0)
	_radar(Vector2(468, 408), 56.0); _radar(Vector2(812, 408), 56.0)
	_eicas(Vector2(560, 345))
	for sx in [26.0, 1254.0]:
		draw_rect(Rect2(sx - 14, 470, 28, 170), Color(0.05, 0.05, 0.06)); draw_circle(Vector2(sx, 470), 28, Color(0.07, 0.07, 0.08))

func _panel():
	draw_rect(Rect2(0, 300, 1280, 190), Color(0.03, 0.035, 0.04))
	draw_rect(Rect2(330, 305, 620, 26), Color(0.0, 0.0, 0.0))   # MCP
	var vals := [["СК", "%d" % (float(s.ias) * 3.6)], ["КУРС", "%03d" % float(s.hdg)], ["ВЫС", "%d" % float(s.c.apAlt)], ["В/С М/МИН", "%+d" % int(round(float(s.vs) * 60.0))], ["М", "%.2f" % float(s.mach)]]
	for i in range(5): _t(Vector2(346 + i * 120, 324), "%s %s" % [vals[i][0], vals[i][1]], 16, Color(0.4, 1, 0.5))
	for x in [160.0, 380.0, 560.0, 720.0, 900.0, 1120.0]: draw_rect(Rect2(x - 2, 336, 4, 150), Color(0.1, 0.11, 0.13))
	_pfd(Vector2(200, 340), 70.0); _pfd(Vector2(950, 340), 70.0)
	_radar(Vector2(468, 408), 56.0); _radar(Vector2(812, 408), 56.0)
	_eicas(Vector2(560, 345))

# отдельные дисплеи 3D-кабины (каждый рисуется в свою текстуру)
func _screen():
	var sz: Vector2i = (get_viewport() as Viewport).size if get_viewport() is SubViewport else Vector2i(256, 256)
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.01, 0.015, 0.02))
	cockpit = true
	var c: Dictionary = s.c
	var electrical: Dictionary = s.get("elec", {})
	if not bool(electrical.get("available", false)):
		draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.008, 0.012, 0.019))
		var message_size := clampi(int(sz.x / 18), 12, 20)
		_t(Vector2(8, int(sz.y * 0.48)), "NO ELECTRICAL POWER", message_size, Color(1.0, 0.68, 0.28))
		_t(Vector2(8, int(sz.y * 0.48) + message_size + 10), "CHECK BATTERY / GPU / APU GEN", maxi(10, message_size - 3), Color(0.72, 0.82, 0.92))
		return
	if not bool(electrical.get("avionics", false)):
		draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.008, 0.012, 0.019))
		var message_size := clampi(int(sz.x / 18), 12, 20)
		_t(Vector2(8, int(sz.y * 0.48)), "AVIONICS OFF", message_size, Color(1.0, 0.68, 0.28))
		_t(Vector2(8, int(sz.y * 0.48) + message_size + 10), "CHECK AVIONICS SWITCH", maxi(10, message_size - 3), Color(0.72, 0.82, 0.92))
		return
	match kind:
		"pfd":
			if airbus:
				_pfd_airbus(sz)
			else:
				_pfd_boeing_wide(sz)
		"nd":
			_radar(Vector2(sz.x * 0.5, sz.y * 0.5), minf(sz.x, sz.y) * 0.39)
			var nd_modes := ["ARC", "ROSE", "PLAN"]
			_t(Vector2(8, 18), nd_modes[nd_mode], 14, Color(0.4, 1, 0.5))
			_t(Vector2(sz.x - 90, 18), "HDG %03d" % float(s.hdg), 14, Color(1, 1, 1))
			_t(Vector2(8, sz.y - 8), "%s  %d км" % [str(s.rw1.id), int(float(s.get("dist", 0.0)) / 1000.0)], 13, Color(0.7, 0.9, 1))
		"stby": _standby(sz)
		"clock": _clock(sz)
		"mcdu": _mcdu(sz)
		"eng":
			if airbus:
				_ecam_engine(sz)
			else:
				_eicas_boeing(sz)
		"sys": _systems(sz, "ECAM STATUS" if airbus else "AIRCRAFT SYSTEMS")
		"ecam": _ecam_selected(sz)


# FMA shows only modes supported by the current simulator state; no capture/arming is invented.
func _fma_lateral(c: Dictionary) -> String:
	if bool(c.get("apOn", false)):
		return "NAV" if bool(c.get("nav", false)) else ("HDG" if bool(c.get("hdgM", false)) else "ROL")
	return "FD NAV" if bool(c.get("fdOn", false)) and bool(c.get("nav", false)) else ("FD HDG" if bool(c.get("fdOn", false)) else "—")

func _fma_vertical(c: Dictionary) -> String:
	if bool(c.get("apOn", false)):
		if bool(c.get("appr", false)): return "APP"
		if bool(c.get("vsHold", false)): return "V/S"
		return "ALT"
	return "FD" if bool(c.get("fdOn", false)) else "PITCH"

func _fma_control(c: Dictionary) -> String:
	if bool(c.get("apOn", false)): return "AP"
	return "FD" if bool(c.get("fdOn", false)) else "OFF"


# Boeing 787-style wide PFD: rectangular attitude display, tapes and flight-mode annunciator.
func _pfd_boeing_wide(sz: Vector2i) -> void:
	var w := maxf(float(sz.x), 1.0)
	var h := maxf(float(sz.y), 1.0)
	var c: Dictionary = s.get("c", {})
	var fg := Color(0.45, 1.0, 0.62)
	var muted := Color(0.72, 0.82, 0.9)
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.008, 0.018, 0.028))

	# Flight-mode annunciator across the top.
	draw_rect(Rect2(4, 4, w - 8, 29), Color(0.025, 0.04, 0.05))
	draw_line(Vector2(4, 33), Vector2(w - 4, 33), Color(0.32, 0.42, 0.48), 1.0)
	var mode_a := "A/THR" if bool(c.get("atOn", false)) else "THR"
	var mode_b := _fma_lateral(c)
	var mode_c := _fma_vertical(c)
	_t(Vector2(12, 23), mode_a, 10, fg)
	_t(Vector2(w * 0.31, 23), mode_b, 10, fg)
	_t(Vector2(w * 0.59, 23), mode_c, 10, fg)
	_t(Vector2(w - 54, 23), _fma_control(c), 9, Color(0.88, 0.92, 0.96))

	var tape_top := 39.0
	var tape_height := h - 88.0
	var tape_width := w * 0.155
	var frame := Rect2(w * 0.205, tape_top, w * 0.59, tape_height)
	var center := frame.get_center()
	var pitch_deg := clampf(rad_to_deg(float(s.get("theta", 0.0))), -30.0, 30.0)
	var roll := float(s.get("phi", 0.0))
	var horizon_offset := pitch_deg * 3.2
	var horizon_radius := minf(frame.size.y * 0.43, frame.size.x * 0.47)

	# Классический круглый авиагоризонт: движущаяся граница неба/земли
	# обрезается круглой маской, а не прямоугольной рамкой.
	var horizon_circle := PackedVector2Array()
	for i in range(64):
		horizon_circle.append(center + Vector2(horizon_radius, 0.0).rotated(TAU * float(i) / 64.0))
	draw_colored_polygon(horizon_circle, Color(0.25, 0.5, 0.85))
	var ground_local := PackedVector2Array([
		Vector2(-horizon_radius * 3.0, horizon_offset),
		Vector2(horizon_radius * 3.0, horizon_offset),
		Vector2(horizon_radius * 3.0, horizon_radius * 3.0),
		Vector2(-horizon_radius * 3.0, horizon_radius * 3.0)
	])
	var ground_world := PackedVector2Array()
	for point in ground_local:
		ground_world.append(center + point.rotated(-roll))
	for polygon in Geometry2D.intersect_polygons(horizon_circle, ground_world):
		draw_colored_polygon(polygon, Color(0.45, 0.32, 0.18))
	# Лестница тангажа остаётся внутри окружности при любом крене.
	for degrees in [-10, -5, 5, 10]:
		var y := horizon_offset - float(degrees) * 3.2
		if absf(y) >= horizon_radius: continue
		var half_limit := sqrt(maxf(horizon_radius * horizon_radius - y * y, 0.0))
		var half_width := minf(half_limit, 18.0 if abs(degrees) == 5 else 30.0)
		var p1 := center + Vector2(-half_width, y).rotated(-roll)
		var p2 := center + Vector2(half_width, y).rotated(-roll)
		draw_line(p1, p2, Color(1, 1, 1, 0.8), 2.0)
	# Неподвижный жёлтый символ самолёта.
	draw_line(center + Vector2(-34, 0), center + Vector2(-10, 0), Color(1, 0.85, 0.1), 4.0)
	draw_line(center + Vector2(10, 0), center + Vector2(34, 0), Color(1.0, 0.82, 0.12), 3.0)
	draw_circle(center, 3.0, Color(1, 0.85, 0.1))
	draw_arc(center, horizon_radius, 0.0, TAU, 64, Color(0.9, 0.95, 1.0), 2.0)

	# Speed tape (left) and altitude tape (right).
	# Boeing flight instruments use knots and feet; the simulator core stores SI units.
	var speed := float(s.get("ias", 0.0)) * 1.943844
	var wx: Dictionary = s.get("wx", {})
	var actual_qnh := float(wx.get("qnh", 1013.25))
	var selected_qnh := actual_qnh if c.get("qnh", null) == null else float(c.get("qnh"))
	var altitude := (float(s.get("alt", 0.0)) + (selected_qnh - actual_qnh) * 8.3) * 3.28084
	var tape_y := tape_top
	var tape_bottom := tape_top + tape_height
	draw_rect(Rect2(4, tape_y, tape_width, tape_height), Color(0.015, 0.025, 0.035, 0.96))
	draw_rect(Rect2(w - tape_width - 4, tape_y, tape_width, tape_height), Color(0.015, 0.025, 0.035, 0.96))
	_t(Vector2(8, tape_y + 10), "KTS", 8, muted)
	_t(Vector2(w - tape_width + 1, tape_y + 10), "ALT FT", 8, muted)
	for k in range(-4, 5):
		var speed_mark := roundf(speed / 20.0) * 20.0 + float(k) * 20.0
		var speed_y := center.y - (speed_mark - speed) * 0.48
		if speed_y > tape_y + 13 and speed_y < tape_bottom - 4 and speed_mark >= 0:
			draw_line(Vector2(tape_width - 5, speed_y), Vector2(tape_width + 1, speed_y), Color.WHITE, 1.0)
			_t(Vector2(8, speed_y + 3), "%d" % int(speed_mark), 9, muted)
		var alt_mark := roundf(altitude / 100.0) * 100.0 + float(k) * 100.0
		var alt_y := center.y - (alt_mark - altitude) * 0.17
		if alt_y > tape_y + 13 and alt_y < tape_bottom - 4 and alt_mark >= 0:
			draw_line(Vector2(w - tape_width - 5, alt_y), Vector2(w - tape_width + 1, alt_y), Color.WHITE, 1.0)
			_t(Vector2(w - tape_width + 4, alt_y + 3), "%d" % int(alt_mark), 9, muted)
	# Altitude trend cue: six-second projection from current vertical speed.
	# Instrument-only indication; aircraft motion and physics are untouched.
	var vertical_speed_fpm := float(s.get("vs", 0.0)) * 196.8504
	var trend_delta_ft := vertical_speed_fpm * 0.1
	var trend_y := clampf(center.y - trend_delta_ft * 0.17, tape_y + 15.0, tape_bottom - 5.0)
	var trend_x := w - 7.0
	if absf(trend_y - center.y) > 2.0:
		var trend_color := Color(0.35, 0.9, 1.0)
		draw_line(Vector2(trend_x, center.y), Vector2(trend_x, trend_y), trend_color, 2.0)
		var trend_sign := -1.0 if trend_y < center.y else 1.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(trend_x - 3.0, trend_y - trend_sign * 4.0),
			Vector2(trend_x + 3.0, trend_y - trend_sign * 4.0),
			Vector2(trend_x, trend_y + trend_sign * 1.0)
		]), trend_color)
	draw_rect(Rect2(3, center.y - 11, tape_width + 3, 22), Color(0.005, 0.008, 0.012))
	draw_rect(Rect2(3, center.y - 11, tape_width + 3, 22), Color(0.88, 0.94, 0.98), false, 1.0)
	_t(Vector2(8, center.y + 4), "%d" % int(round(speed)), 11, fg)
	draw_rect(Rect2(w - tape_width - 4, center.y - 11, tape_width + 1, 22), Color(0.005, 0.008, 0.012))
	draw_rect(Rect2(w - tape_width - 4, center.y - 11, tape_width + 1, 22), Color(0.88, 0.94, 0.98), false, 1.0)
	_t(Vector2(w - tape_width + 1, center.y + 4), "%d" % int(round(altitude)), 10, fg)

	# Selected targets and heading/vertical-speed footer.
	var target_speed: Variant = c.get("spdSel", null)
	var target_speed_text := "---" if target_speed == null else str(int(round(float(target_speed) * 1.943844)))
	var target_altitude := int(round(float(c.get("apAlt", 0.0)) * 3.28084))
	# Null heading selector means LNAV/current heading, not a zero-degree target.
	var selected_heading := int(round(float(s.get("hdg", 0.0))))
	if bool(c.get("hdgM", false)) and c.get("hdgSel", null) != null:
		selected_heading = int(round(float(c.get("hdgSel"))))
	selected_heading = (selected_heading % 360 + 360) % 360
	_t(Vector2(8, h - 34), "SEL " + target_speed_text, 9, Color(1.0, 0.78, 0.24))
	_t(Vector2(w - tape_width - 4, h - 34), "SEL %05d" % target_altitude, 9, Color(1.0, 0.78, 0.24))
	draw_rect(Rect2(frame.position.x, h - 27, frame.size.x, 22), Color(0.01, 0.025, 0.035))
	_t(Vector2(frame.position.x + 5, h - 11), "HDG %03d°" % selected_heading, 9, fg)
	_t(Vector2(frame.position.x + frame.size.x * 0.43, h - 11), "V/S %+d" % int(round(float(s.get("vs", 0.0)) * 196.8504)), 9, muted)
	_t(Vector2(frame.position.x + frame.size.x * 0.75, h - 11), "M %.2f" % float(s.get("mach", 0.0)), 9, muted)
	_t(Vector2(8, h - 8), "QNH %d" % int(round(selected_qnh)), 8, muted)
	_draw_ils_receiver_status(Vector2(8, h - 47), w, 9)
	_draw_runway_wind(Vector2(8, h - 60), 8)


# Boeing engine-indication screen. Only values actually present in sim_state are shown.
func _eicas_boeing(sz: Vector2i) -> void:
	var w := maxf(float(sz.x), 1.0)
	var h := maxf(float(sz.y), 1.0)
	var throttle := clampf(float(s.get("thr", 0.0)), 0.0, 1.0)
	var engines: Array = s.get("eng", [])
	var muted := Color(0.72, 0.82, 0.9)
	var green := Color(0.42, 1.0, 0.62)
	var amber := Color(1.0, 0.72, 0.25)
	var panel_w := (w - 36.0) * 0.5
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.005, 0.012, 0.018))
	_t(Vector2(10, 19), "ENGINE / THRUST STATUS", 13, Color(0.75, 0.88, 1.0))
	draw_line(Vector2(8, 27), Vector2(w - 8, 27), Color(0.25, 0.34, 0.4), 1.0)
	for i in range(2):
		var x := 12.0 + float(i) * (panel_w + 12.0)
		var factor := clampf(float(engines[i]), 0.0, 1.0) if i < engines.size() else 0.0
		var running := factor > 0.01
		var factor_color := green if factor > 0.9 else amber if running else Color(0.45, 0.48, 0.52)
		_t(Vector2(x, 50), "ENGINE %d" % (i + 1), 11, muted)
		_t(Vector2(x, 72), "RUNNING" if running else "SHUTDOWN", 12, factor_color)
		_t(Vector2(x, 100), "THRUST FACTOR", 9, muted)
		draw_rect(Rect2(x, 108, panel_w - 4.0, 13), Color(0.10, 0.14, 0.16))
		draw_rect(Rect2(x, 108, (panel_w - 4.0) * factor, 13), factor_color)
		_t(Vector2(x, 141), "%d%%" % int(round(factor * 100.0)), 15, factor_color)
	draw_line(Vector2(w * 0.5, 38), Vector2(w * 0.5, 154), Color(0.25, 0.34, 0.4), 1.0)
	draw_line(Vector2(8, 166), Vector2(w - 8, 166), Color(0.25, 0.34, 0.4), 1.0)
	_t(Vector2(12, 190), "THRUST LEVER  %d%%" % int(round(throttle * 100.0)), 12, green)
	draw_rect(Rect2(12, 202, w - 24.0, 10), Color(0.10, 0.14, 0.16))
	draw_rect(Rect2(12, 202, (w - 24.0) * throttle, 10), green)
	_t(Vector2(12, 238), "FUEL  %d KG" % int(round(float(s.get("fuel", 0.0)))), 11, green)
	_t(Vector2(w * 0.53, 238), "FLAPS  %s" % str(s.get("flapName", "0")), 10, muted)
	_t(Vector2(12, 262), "GEAR  " + ("DOWN" if float(s.get("gear", 0.0)) > 0.98 else ("MOVING" if float(s.get("gear", 0.0)) > 0.02 else "UP")), 10, muted)
	var alerts: Array = s.get("alerts", [])
	var warnings: Array = s.get("warnings", [])
	if not alerts.is_empty():
		_t(Vector2(10, h - 8), "WARNING  " + str(alerts[0]).substr(0, 25), 9, Color(1.0, 0.3, 0.22))
	elif not warnings.is_empty():
		_t(Vector2(10, h - 8), "CAUTION  " + str(warnings[0]).substr(0, 25), 9, amber)

# Airbus PFD: раздельные шкалы скорости/высоты, FMA и прямоугольное окно горизонта.
func _pfd_airbus(sz: Vector2i) -> void:
	var w := float(sz.x)
	var h := float(sz.y)
	var c: Dictionary = s.get("c", {})
	var fg := Color(0.42, 1.0, 0.62)
	draw_rect(Rect2(4, 4, w - 8, 25), Color(0.03, 0.05, 0.07))
	for i in range(4):
		var x := 6.0 + float(i) * (w - 12.0) / 4.0
		draw_line(Vector2(x, 5), Vector2(x, 28), Color(0.28, 0.34, 0.38), 1.0)
	_t(Vector2(10, 21), "A/THR" if bool(c.get("atOn", false)) else "MAN THR", 10, fg)
	_t(Vector2(w * 0.25 + 3, 21), _fma_lateral(c), 10, fg)
	_t(Vector2(w * 0.50 + 3, 21), _fma_vertical(c), 10, fg)
	var weather: Dictionary = s.get("wx", {})
	var actual_qnh := float(weather.get("qnh", 1013.25))
	var selected_qnh := actual_qnh if c.get("qnh", null) == null else float(c.qnh)
	var qnh_text := "STD" if absf(selected_qnh - 1013.25) < 0.1 else "QNH %d" % int(round(selected_qnh))
	_t(Vector2(w * 0.75 + 3, 21), _fma_control(c) + " " + qnh_text, 8, fg)

	var frame := Rect2(54, 38, w - 108, h - 83)
	draw_rect(frame, Color(0.03, 0.04, 0.06))
	draw_rect(frame, Color(0.65, 0.72, 0.78), false, 1.0)
	var center := frame.get_center()
	var pitch := clampf(rad_to_deg(float(s.get("theta", 0.0))), -30.0, 30.0)
	var roll := float(s.get("phi", 0.0))
	var offset := pitch * 2.2
	draw_rect(frame, Color(0.20, 0.43, 0.70))
	var half_w := frame.size.x * 2.0
	var ground := PackedVector2Array([
		Vector2(-half_w, offset), Vector2(half_w, offset),
		Vector2(half_w, frame.size.y * 3.0), Vector2(-half_w, frame.size.y * 3.0)
	])
	var rotated_ground := PackedVector2Array()
	for p in ground:
		rotated_ground.append(center + p.rotated(-roll))
	var frame_poly := PackedVector2Array([
		frame.position, Vector2(frame.end.x, frame.position.y),
		frame.end, Vector2(frame.position.x, frame.end.y)
	])
	for poly in Geometry2D.intersect_polygons(frame_poly, rotated_ground):
		draw_colored_polygon(poly, Color(0.43, 0.30, 0.18))
	draw_line(center + Vector2(-frame.size.x, offset).rotated(-roll), center + Vector2(frame.size.x, offset).rotated(-roll), Color(0.94, 0.91, 0.82), 1.4)
	for d in [-20, -10, -5, 5, 10, 20]:
		var yy := offset - float(d) * 2.2
		var half := 18.0 if abs(d) == 5 else 13.0
		draw_line(center + Vector2(-half, yy).rotated(-roll), center + Vector2(half, yy).rotated(-roll), Color.WHITE, 1.2)
	draw_line(center + Vector2(-29, 0), center + Vector2(-9, 0), Color(1.0, 0.84, 0.12), 3.0)
	draw_line(center + Vector2(9, 0), center + Vector2(29, 0), Color(1.0, 0.84, 0.12), 3.0)
	draw_circle(center, 2.8, Color(1.0, 0.84, 0.12))
	draw_arc(center + Vector2(0, -frame.size.y * 0.37), 13, PI, TAU, 20, Color(1, 0.8, 0.2), 1.2)

	# Airbus PFD: скорость в км/ч, высота в метрах.
	var speed := float(s.get("ias", 0.0)) * 3.6
	var altitude := float(s.get("alt", 0.0)) + (selected_qnh - actual_qnh) * 8.3
	var tape_y := frame.position.y
	var tape_h := frame.size.y
	draw_rect(Rect2(5, tape_y, 43, tape_h), Color(0.01, 0.02, 0.03))
	draw_rect(Rect2(w - 48, tape_y, 43, tape_h), Color(0.01, 0.02, 0.03))
	_t(Vector2(10, tape_y + 10), "КМ/Ч", 9, Color(0.55, 0.8, 0.9))
	_t(Vector2(w - 41, tape_y + 10), "М", 9, Color(0.55, 0.8, 0.9))
	for k in range(-4, 5):
		var sv := roundf(speed / 10.0) * 10.0 + float(k) * 10.0
		var sy := center.y - (sv - speed) * 1.55
		if sy > tape_y + 4 and sy < tape_y + tape_h - 4 and sv >= 0:
			draw_line(Vector2(39, sy), Vector2(45, sy), Color.WHITE, 1.0)
			_t(Vector2(7, sy + 4), "%d" % int(sv), 10, Color(0.9, 0.95, 1))
		var av := roundf(altitude / 100.0) * 100.0 + float(k) * 100.0
		var ay := center.y - (av - altitude) * 0.15
		if ay > tape_y + 4 and ay < tape_y + tape_h - 4:
			draw_line(Vector2(w - 47, ay), Vector2(w - 41, ay), Color.WHITE, 1.0)
			_t(Vector2(w - 39, ay + 4), "%d" % int(av), 10, Color(0.9, 0.95, 1))
	# Airbus altitude trend marker: projected ten-second vertical movement.
	var trend_vs := float(s.get("vs", 0.0))
	var trend_y := clampf(center.y - trend_vs * 10.0 * 0.15, tape_y + 5.0, tape_y + tape_h - 5.0)
	if absf(trend_y - center.y) > 2.0:
		var trend_color := Color(0.35, 0.9, 1.0)
		draw_line(Vector2(w - 4.0, center.y), Vector2(w - 4.0, trend_y), trend_color, 2.0)
		var trend_sign := -1.0 if trend_y < center.y else 1.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(w - 7.0, trend_y - trend_sign * 4.0),
			Vector2(w - 1.0, trend_y - trend_sign * 4.0),
			Vector2(w - 4.0, trend_y + trend_sign * 1.0)
		]), trend_color)
	draw_rect(Rect2(4, center.y - 10, 44, 20), Color(0.0, 0.0, 0.0, 0.95))
	draw_rect(Rect2(w - 48, center.y - 10, 44, 20), Color(0.0, 0.0, 0.0, 0.95))
	_t(Vector2(8, center.y + 4), "%d" % int(speed), 11, fg)
	_t(Vector2(w - 45, center.y + 4), "%d" % int(altitude), 11, fg)
	var vertical_speed_mpm := float(s.get("vs", 0.0)) * 60.0
	if bool(c.get("vsHold", false)):
		vertical_speed_mpm = float(c.get("vsSel", 0.0)) * 0.3048
	var displayed_heading := int(round(float(s.get("hdg", 0.0))))
	var heading_caption := "КУРС"
	if bool(c.get("hdgM", false)) and c.get("hdgSel", null) != null:
		displayed_heading = int(round(float(c.get("hdgSel"))))
		heading_caption = "ЗАД. КУРС"
	var footer := "%s %03d°   В/С %+d М/МИН" % [heading_caption, displayed_heading, int(round(vertical_speed_mpm))]
	_t(Vector2(8, h - 8), footer, 10, Color(0.75, 0.9, 1.0))
	var selected_speed: Variant = c.get("spdSel", null)
	if selected_speed != null:
		_t(Vector2(8, h - 22), "СКОР. %d КМ/Ч" % int(float(selected_speed) * 3.6), 10, fg)
	_t(Vector2(w - 108, h - 8), "M %.2f" % float(s.get("mach", 0.0)), 10, Color(0.75, 0.9, 1.0))
	_t(Vector2(w - 106, 44), "ВЫС %05d М" % int(float(c.get("apAlt", 0.0))), 10, fg)
	_draw_ils_receiver_status(Vector2(8, h - 36), w, 9)
	_draw_runway_wind(Vector2(8, h - 50), 8)

func _ecam_selected(sz: Vector2i) -> void:
	match ecam_page:
		"ENG": _ecam_engine(sz)
		"STS", "ALL": _systems(sz, "ECAM STATUS" if ecam_page == "STS" else "ECAM ALL / AVAILABLE DATA")
		"FUEL": _ecam_fuel(sz)
		"WHEEL": _ecam_wheel(sz)
		"F/CTL": _ecam_fctl(sz)
		"HYD": _ecam_hyd(sz)
		"ELEC": _ecam_elec(sz)
		"APU": _ecam_apu(sz)
		"BLEED": _ecam_bleed(sz)
		"PRESS": _ecam_press(sz)
		"COND": _ecam_cond(sz)
		_: _ecam_unavailable(sz, ecam_page)

func _ecam_hyd(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var systems: Dictionary = s.get("systems", {})
	var hyd: Dictionary = systems.get("hyd", {})
	_t(Vector2(10, 20), "HYD  /  PRESSURE PSI", 15, Color(0.55, 1.0, 0.65))
	var main_pressure := maxf(float(hyd.get("green", 0.0)), maxf(float(hyd.get("yellow", 0.0)), float(hyd.get("blue", 0.0))))
	var accumulator_pressure := float(hyd.get("accumulatorPressure", 0.0))
	var backup_available := bool(hyd.get("ratAvailable", false)) or accumulator_pressure > 700.0
	var failed := bool(s.get("hyd", false)) or main_pressure < 700.0
	var status_text := "MAIN FAIL / BACKUP AVAILABLE" if failed and backup_available else ("SYSTEM FAILURE" if failed else "HYDRAULIC PRESSURE AVAILABLE")
	_t(Vector2(12, 50), "GREEN   %04d PSI   %s" % [int(hyd.get("green", 0.0)), "ON" if hyd.get("pumpGreen", false) else "OFF"], 13, Color(0.45, 1.0, 0.62) if float(hyd.get("green", 0.0)) > 700.0 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 82), "YELLOW %04d  ENG:%s ELEC:%s" % [int(hyd.get("yellow", 0.0)), "ON" if hyd.get("pumpYellow", false) else "OFF", "ON" if hyd.get("yellowElectricPump", false) else "OFF"], 12, Color(0.45, 1.0, 0.62) if float(hyd.get("yellow", 0.0)) > 700.0 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 114), "BLUE    %04d PSI   %s" % [int(hyd.get("blue", 0.0)), "ON" if hyd.get("electricPump", false) else "OFF"], 13, Color(0.45, 1.0, 0.62) if float(hyd.get("blue", 0.0)) > 700.0 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 150), "PTU  " + ("ACTIVE" if hyd.get("ptu", false) and absf(float(hyd.get("green", 0.0)) - float(hyd.get("yellow", 0.0))) > 450.0 else "STANDBY"), 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 176), status_text, 11, Color(1.0, 0.72, 0.25) if failed and backup_available else (Color(1.0, 0.35, 0.25) if failed else Color(0.45, 1.0, 0.62)))
	_t(Vector2(12, 202), "ACCUMULATOR  %04d PSI  %s" % [int(hyd.get("accumulatorPressure", 0.0)), "RESERVE" if hyd.get("accumulatorActive", false) else "CHARGING / STBY"], 11, Color(0.45, 1.0, 0.62) if float(hyd.get("accumulatorPressure", 0.0)) > 700.0 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 228), "RAT BLUE PUMP  " + ("AVAILABLE" if hyd.get("ratAvailable", false) else "OFF"), 10, Color(0.45, 1.0, 0.62) if hyd.get("ratAvailable", false) else Color(0.7, 0.78, 0.84))

func _ecam_elec(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var elec: Dictionary = s.get("elec", {})
	_t(Vector2(10, 20), "ELEC  /  DC AND AC", 15, Color(0.55, 1.0, 0.65))
	var voltage := int(elec.get("voltage", 0))
	_t(Vector2(12, 52), "DC BUS  %d V    %s" % [voltage, "ON" if elec.get("dcBus", false) else "OFF"], 13, Color(0.45, 1.0, 0.62) if elec.get("dcBus", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 84), "AC BUS  " + ("ON" if elec.get("acBus", false) else "OFF"), 13, Color(0.45, 1.0, 0.62) if elec.get("acBus", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 116), "BATTERY  %d%%  %s" % [int(elec.get("batteryCharge", 0)), "ON" if elec.get("battery", false) else "OFF"], 13, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 148), "GEN 1  %s     GEN 2  %s" % ["ON" if elec.get("engineGen1", false) else "OFF", "ON" if elec.get("engineGen2", false) else "OFF"], 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 178), "APU GEN  %s" % ("ON" if elec.get("apuGen", false) else "OFF"), 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 205), "EXT PWR  %s" % ("ON" if elec.get("externalPower", false) else "OFF"), 11, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 232), "NETWORK LOAD  %d%%  (%.2f units)" % [int(elec.get("loadPct", 0)), float(elec.get("loadUnits", 0.0))], 11, Color(0.45, 1.0, 0.62) if int(elec.get("loadPct", 0)) < 85 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 258), "RAT  " + ("DEPLOYED" if elec.get("ratDeployed", false) else "STOWED") + "  OUT %d%%" % int(elec.get("ratPowerPct", 0)), 11, Color(0.45, 1.0, 0.62) if elec.get("ratReady", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 282), "ESS DC " + ("ON" if elec.get("essentialBus", false) else "OFF") + "  RAT GEN " + ("READY" if elec.get("emergencyAcBus", false) else "STBY") + "  SHED " + ("ON" if elec.get("loadShed", false) else "OFF"), 10, Color(0.45, 1.0, 0.62) if elec.get("essentialBus", false) else Color(1.0, 0.72, 0.25))

func _ecam_bleed(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var systems: Dictionary = s.get("systems", {})
	var air: Dictionary = systems.get("air", {})
	_t(Vector2(10, 20), "BLEED / AIR CONDITIONING", 14, Color(0.55, 1.0, 0.65))
	_t(Vector2(12, 52), "ENG 1 BLEED  " + ("ON" if air.get("bleed1", false) else "OFF"), 12, Color(0.45, 1.0, 0.62) if air.get("bleed1", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 80), "ENG 2 BLEED  " + ("ON" if air.get("bleed2", false) else "OFF"), 12, Color(0.45, 1.0, 0.62) if air.get("bleed2", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 108), "APU BLEED    " + ("ON" if air.get("apuBleed", false) else "OFF"), 12, Color(0.45, 1.0, 0.62) if air.get("apuBleed", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 139), "PACK 1  " + ("ON" if air.get("pack1", false) else "OFF") + "    PACK 2  " + ("ON" if air.get("pack2", false) else "OFF"), 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 170), "BLEED PRESSURE  %.0f PSI" % float(air.get("bleedPressure", 0.0)), 12, Color(0.45, 1.0, 0.62) if float(air.get("bleedPressure", 0.0)) > 0 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 199), "PACK FLOW  %.0f%%" % (float(air.get("packFlow", 0.0)) * 100.0), 12, Color(0.8, 0.9, 0.95))
	var anti: Dictionary = air.get("antiStatus", {})
	var anti_bleed := "ENG1 %s  ENG2 %s  WING %s" % [
		"ACTIVE" if anti.get("engine1", false) else "OFF",
		"ACTIVE" if anti.get("engine2", false) else "OFF",
		"ACTIVE" if anti.get("wing", false) else "OFF"
	]
	var anti_electric := "PROBE %s  WINDOW %s" % [
		"ACTIVE" if anti.get("probe", false) else "OFF",
		"ACTIVE" if anti.get("window", false) else "OFF"
	]
	_t(Vector2(12, 226), anti_bleed, 10, Color(0.45, 1.0, 0.62) if air.get("antiActive", false) else Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 245), anti_electric, 10, Color(0.45, 1.0, 0.62) if anti.get("probe", false) or anti.get("window", false) else Color(0.8, 0.9, 0.95))

func _ecam_press(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var systems: Dictionary = s.get("systems", {})
	var air: Dictionary = systems.get("air", {})
	var cabin_alt := float(air.get("cabinAlt", 0.0))
	var cabin_diff := float(air.get("cabinDiff", 0.0))
	var auto_mode := bool(air.get("pressAuto", false))
	var outflow_open := bool(air.get("outflowOpen", false))
	var alt_color := Color(1.0, 0.35, 0.25) if cabin_alt > 3000.0 else (Color(1.0, 0.72, 0.25) if cabin_alt > 2400.0 else Color(0.45, 1.0, 0.62))
	var diff_color := Color(1.0, 0.35, 0.25) if cabin_diff > 0.65 else (Color(1.0, 0.72, 0.25) if cabin_diff > 0.5 else Color(0.45, 1.0, 0.62))
	_t(Vector2(10, 20), "CABIN PRESSURIZATION", 14, Color(0.55, 1.0, 0.65))
	_t(Vector2(12, 54), "CABIN ALT  %04d M" % int(round(cabin_alt)), 16, alt_color)
	_t(Vector2(12, 88), "DIFF PRESS  %.2f BAR" % cabin_diff, 13, diff_color)
	_t(Vector2(12, 119), "CABIN TEMP  %.1f C" % float(air.get("cabinTemp", 22.0)), 13, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 150), "AUTO MODE  " + ("ON" if auto_mode else "OFF / MANUAL"), 12, Color(0.45, 1.0, 0.62) if auto_mode else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 180), "OUTFLOW  " + ("OPEN" if outflow_open else "AUTO / CLOSED"), 12, Color(1.0, 0.72, 0.25) if outflow_open else Color(0.45, 1.0, 0.62))
	_t(Vector2(12, 201), "TARGET CABIN ALT  %d M" % int(air.get("pressTarget", 2200)), 10, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 220), "PAX OXY  " + ("DEPLOYED" if air.get("oxygenDeployed", false) else ("ARMED" if air.get("oxygenOn", false) else "OFF")), 10, Color(0.45, 1.0, 0.62) if air.get("oxygenOn", false) else Color(1.0, 0.35, 0.25))
	_t(Vector2(12, 246), "LANDING FIELD ALT  %d M" % int(air.get("landingAlt", 0)), 10, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 268), "PRESS CTRL  " + ("AUTO" if auto_mode else "MANUAL") + ("  /  OUTFLOW OPEN" if outflow_open else "  /  OUTFLOW CLOSED"), 9, Color(0.7, 0.82, 0.9))

func _ecam_cond(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var systems: Dictionary = s.get("systems", {})
	var air: Dictionary = systems.get("air", {})
	_t(Vector2(10, 20), "AIR CONDITIONING", 14, Color(0.55, 1.0, 0.65))
	var pack1_flow := float(air.get("pack1Flow", 0.0))
	var pack2_flow := float(air.get("pack2Flow", 0.0))
	var pack1_ok := bool(air.get("pack1Available", false))
	var pack2_ok := bool(air.get("pack2Available", false))
	_t(Vector2(12, 54), "PACK 1  " + ("FLOW %.0f%%" % (pack1_flow * 100.0) if pack1_ok else ("SELECTED / NO AIR" if air.get("pack1", false) else "OFF")), 12, Color(0.45, 1.0, 0.62) if pack1_ok else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 85), "PACK 2  " + ("FLOW %.0f%%" % (pack2_flow * 100.0) if pack2_ok else ("SELECTED / NO AIR" if air.get("pack2", false) else "OFF")), 12, Color(0.45, 1.0, 0.62) if pack2_ok else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 119), "TOTAL FLOW  %.0f%%" % (float(air.get("packFlow", 0.0)) * 100.0), 13, Color(0.45, 1.0, 0.62) if float(air.get("packFlow", 0.0)) > 0.0 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 151), "CABIN TEMP  %.1f C" % float(air.get("cabinTemp", 22.0)), 13, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 184), "BLEED SOURCE  " + str(air.get("bleedSource", "NONE")), 12, Color(0.8, 0.9, 0.95))
	var bleed1_ok := bool(air.get("bleed1", false)) and float(air.get("bleedPressure", 0.0)) > 0.0
	var bleed2_ok := bool(air.get("bleed2", false)) and float(air.get("bleedPressure", 0.0)) > 0.0
	_t(Vector2(12, 207), "ENG BLEED 1 / 2  %s / %s" % ["OK" if bleed1_ok else "OFF", "OK" if bleed2_ok else "OFF"], 10, Color(0.45, 1.0, 0.62) if bleed1_ok or bleed2_ok else Color(1.0, 0.72, 0.25))
	var cabin_altitude := float(air.get("cabinAlt", 0.0))
	var cabin_diff := float(air.get("cabinDiff", 0.0))
	var cabin_color := Color(1.0, 0.35, 0.25) if cabin_altitude > 3000.0 else (Color(1.0, 0.72, 0.25) if cabin_altitude > 2400.0 else Color(0.45, 1.0, 0.62))
	_t(Vector2(12, 232), "CABIN ALT  %.0f M" % cabin_altitude, 11, cabin_color)
	_t(Vector2(12, 254), "CABIN DIFF  %.2f BAR" % cabin_diff, 10, Color(0.8, 0.9, 0.95))

func _ecam_apu(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var elec: Dictionary = s.get("elec", {})
	var systems: Dictionary = s.get("systems", {})
	var air: Dictionary = systems.get("air", {})
	_t(Vector2(10, 20), "APU", 15, Color(0.55, 1.0, 0.65))
	var running := bool(s.get("apu", false))
	var starting := bool(elec.get("apuStarting", false))
	var title := "STARTING %d%%" % int(elec.get("apuStartProgress", 0)) if starting else ("APU AVAILABLE" if running else "APU OFF")
	_t(Vector2(12, 60), title, 18, Color(0.45, 1.0, 0.62) if running else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 96), "GENERATOR  " + ("ON" if elec.get("apuGen", false) else "OFF"), 13, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 128), "BLEED AIR  " + ("ON" if air.get("apuBleed", false) else "OFF"), 13, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 160), "BLEED PRESSURE  %.0f PSI" % float(air.get("bleedPressure", 0.0)), 12, Color(0.45, 1.0, 0.62) if float(air.get("bleedPressure", 0.0)) > 0 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 194), "FUEL FLOW  %d KG/H" % int(elec.get("apuFuelFlowKgH", 0)), 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 222), "FUEL USED  %.1f KG" % float(elec.get("apuFuelUsedKg", 0.0)), 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 254), "Fuel flow reduces the aircraft tank quantity", 10, Color(0.7, 0.78, 0.84))
func _ecam_unavailable(sz: Vector2i, page: String) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	_t(Vector2(10, 20), "ECAM " + page, 15, Color(0.7, 0.85, 1.0))
	draw_line(Vector2(8, 28), Vector2(sz.x - 8, 28), Color(0.25, 0.32, 0.36), 1.0)
	_t(Vector2(12, 72), "SYSTEM NOT SIMULATED", 16, Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 101), "Эта система пока не реализована", 12, Color(0.82, 0.86, 0.9))
	_t(Vector2(12, 129), "Показания не подменяются условными значениями", 10, Color(0.6, 0.68, 0.74))

func _ecam_fuel(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var total := float(s.get("fuel", 0.0))
	var w := float(sz.x)
	var tanks: Array = s.get("fuelTanks", [total * 0.35, total * 0.35, total * 0.30])
	var systems: Dictionary = s.get("systems", {})
	var fuel: Dictionary = systems.get("fuel", {})
	_t(Vector2(10, 20), "FUEL  /  QUANTITY KG", 15, Color(0.55, 1.0, 0.65))
	_t(Vector2(12, 48), "TOTAL  %d KG" % int(round(total)), 17, Color(0.45, 1.0, 0.62))
	_t(Vector2(12, 80), "LEFT   %d" % int(tanks[0]) if tanks.size() > 0 else "LEFT   N/A", 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(w * 0.53, 80), "RIGHT  %d" % int(tanks[1]) if tanks.size() > 1 else "RIGHT  N/A", 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 108), "CENTER %d" % int(tanks[2]) if tanks.size() > 2 else "CENTER N/A", 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(w * 0.53, 108), "FLOW  %d KG/H" % int(s.get("fuelFlowKgH", 0)), 12, Color(0.8, 0.9, 0.95))
	_t(Vector2(12, 137), "L PUMPS  " + ("ON" if fuel.get("pumpLF", false) or fuel.get("pumpLA", false) else "OFF"), 11, Color(0.45, 1.0, 0.62) if fuel.get("pumpLF", false) or fuel.get("pumpLA", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(w * 0.53, 137), "R PUMPS  " + ("ON" if fuel.get("pumpRF", false) or fuel.get("pumpRA", false) else "OFF"), 11, Color(0.45, 1.0, 0.62) if fuel.get("pumpRF", false) or fuel.get("pumpRA", false) else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 164), "X-FEED  " + ("ON" if bool(s.get("xfeed", false)) else "OFF"), 11, Color(0.45, 1.0, 0.62) if bool(s.get("xfeed", false)) else Color(0.8, 0.85, 0.9))
	_t(Vector2(12, 190), "ENG 1  " + ("RUN" if s.eng.size() > 0 and float(s.eng[0]) > 0.5 else "OFF"), 11, Color(0.8, 0.9, 0.95))
	_t(Vector2(w * 0.53, 190), "ENG 2  " + ("RUN" if s.eng.size() > 1 and float(s.eng[1]) > 0.5 else "OFF"), 11, Color(0.8, 0.9, 0.95))

func _ecam_wheel(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var c: Dictionary = s.get("c", {})
	_t(Vector2(10, 20), "WHEEL", 15, Color(0.55, 1.0, 0.65))
	var gear_pos := float(s.get("gear", 0.0))
	_t(Vector2(12, 61), "LANDING GEAR", 12, Color(0.75, 0.85, 0.9))
	_t(Vector2(12, 92), "DOWN" if gear_pos > 0.98 else ("MOVING" if gear_pos > 0.02 else "UP"), 22, Color(0.45, 1.0, 0.62) if gear_pos > 0.98 else Color(1.0, 0.72, 0.25))
	_t(Vector2(12, 131), "SPEED  %d KM/H" % int(round(float(s.get("v", 0.0)) * 3.6)), 13, Color(0.8, 0.9, 1.0))
	_t(Vector2(12, 161), "BRAKE  " + ("SET" if bool(c.get("brake", false)) else "RELEASED"), 13, Color(1.0, 0.78, 0.25) if bool(c.get("brake", false)) else Color(0.45, 1.0, 0.62))
	_t(Vector2(12, 190), "SPEEDBRAKE  %s" % ("EXTENDED" if float(c.get("spoiler", 0.0)) > 0.5 else "RETRACTED"), 12, Color(0.8, 0.9, 1.0))

func _ecam_fctl(sz: Vector2i) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	var c: Dictionary = s.get("c", {})
	_t(Vector2(10, 20), "F/CTL", 15, Color(0.55, 1.0, 0.65))
	_t(Vector2(12, 57), "PITCH  %+.1f°" % rad_to_deg(float(s.get("theta", 0.0))), 13, Color(0.8, 0.9, 1.0))
	_t(Vector2(12, 85), "ROLL   %+.1f°" % rad_to_deg(float(s.get("phi", 0.0))), 13, Color(0.8, 0.9, 1.0))
	_t(Vector2(12, 113), "RUDDER %+.2f" % float(c.get("rud", 0.0)), 13, Color(0.8, 0.9, 1.0))
	_t(Vector2(12, 146), "FLAPS  " + str(s.get("flapName", "0")), 13, Color(0.8, 0.9, 1.0))
	_t(Vector2(12, 174), "GEAR   " + ("DOWN" if float(s.get("gear", 0.0)) > 0.98 else "UP / MOVING"), 13, Color(0.8, 0.9, 1.0))
	_t(Vector2(12, 202), "SPEEDBRAKE  %s" % ("EXTENDED" if float(c.get("spoiler", 0.0)) > 0.5 else "RETRACTED"), 11, Color(0.8, 0.9, 1.0))
# Airbus ECAM engine page: twin engine columns and compact fuel/flap/gear status.
func _ecam_engine(sz: Vector2i) -> void:
	var w := float(sz.x)
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.012, 0.015))
	_t(Vector2(10, 18), "ENG", 14, Color(0.5, 1.0, 0.65))
	var throttle := clampf(float(s.get("thr", 0.0)), 0.0, 1.0)
	for i in range(2):
		var x := 14.0 + float(i) * (w * 0.5)
		var running := float(s.eng[i]) > 0.5
		var bar := Rect2(x + 5, 38, 18, 112)
		draw_rect(bar, Color(0.12, 0.16, 0.16))
		if running:
			draw_rect(Rect2(bar.position, Vector2(bar.size.x, bar.size.y * throttle)), Color(0.24, 0.85, 0.48))
		_t(Vector2(x + 30, 50), "ENGINE %d" % (i + 1), 11, Color(0.72, 0.86, 0.9))
		_t(Vector2(x + 30, 76), "THR %d%%" % int(round(throttle * 100.0)), 14, Color(0.45, 1.0, 0.6) if running else Color(0.8, 0.8, 0.8))
		_t(Vector2(x + 30, 105), "RUN" if running else "OFF", 12, Color(0.45, 1.0, 0.6) if running else Color(1.0, 0.35, 0.28))
		draw_rect(Rect2(x + 30, 125, 64, 5), Color(0.1, 0.14, 0.14))
		if running: draw_rect(Rect2(x + 30, 125, 64.0 * throttle, 5), Color(0.24, 0.85, 0.48))
	draw_line(Vector2(w * 0.5, 34), Vector2(w * 0.5, 158), Color(0.25, 0.32, 0.34), 1.0)
	draw_line(Vector2(8, 166), Vector2(w - 8, 166), Color(0.28, 0.36, 0.36), 1.0)
	_t(Vector2(10, 185), "FUEL %d KG" % int(float(s.get("fuel", 0.0))), 12, Color(0.45, 1, 0.6))
	_t(Vector2(10, 205), "FLAPS %s" % str(s.get("flapName", "0")), 11, Color(0.8, 0.9, 0.95))
	_t(Vector2(10, 224), "GEAR %s" % ("DOWN" if float(s.get("gear", 0.0)) > 0.98 else "UP / MOVING"), 11, Color(0.8, 0.9, 0.95))
	var alerts: Array = s.get("alerts", [])
	var warnings: Array = s.get("warnings", [])
	if not alerts.is_empty():
		_t(Vector2(w * 0.52, 185), str(alerts[0]).substr(0, 22), 10, Color(1.0, 0.28, 0.18))
	elif not warnings.is_empty():
		_t(Vector2(w * 0.52, 185), str(warnings[0]).substr(0, 22), 10, Color(1.0, 0.72, 0.25))
func _systems(sz: Vector2i, heading := "AIRCRAFT SYSTEMS") -> void:
	var c: Dictionary = s.get("c", {})
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.015, 0.025, 0.035))
	_t(Vector2(10, 20), heading, 15, Color(0.55, 0.85, 1.0))
	var rows := [
		["LANDING GEAR", "DOWN" if float(s.get("gear", 0.0)) > 0.98 else ("MOVING" if float(s.get("gear", 0.0)) > 0.02 else "UP"), Color(0.35, 1, 0.55) if float(s.get("gear", 0.0)) > 0.98 else Color(1, 0.78, 0.25)],
		["FLAPS", str(s.get("flapName", "0")) , Color(0.8, 0.9, 1)],
		["PARK BRAKE", "SET" if c.get("brake", false) else "RELEASED", Color(1, 0.78, 0.25) if c.get("brake", false) else Color(0.35, 1, 0.55)],
		["AUTOPILOT", "ON" if c.get("apOn", false) else "OFF", Color(0.35, 1, 0.55) if c.get("apOn", false) else Color(0.7, 0.75, 0.8)],
		["AUTO THRUST" if heading == "ECAM STATUS" else "AUTO THROTTLE", "ON" if c.get("atOn", false) else "OFF", Color(0.35, 1, 0.55) if c.get("atOn", false) else Color(0.7, 0.75, 0.8)],
		["APPROACH", "ARMED" if c.get("appr", false) else "OFF", Color(0.35, 1, 0.55) if c.get("appr", false) else Color(0.7, 0.75, 0.8)],
		["FUEL", "%d kg" % int(float(s.get("fuel", 0.0))), Color(0.4, 1, 0.6)],
		["ELECTRICAL", "RAT EMERGENCY" if s.get("elec", {}).get("emergencyPower", false) else ("NORMAL" if s.get("elec", {}).get("available", false) else "NO POWER"), Color(1, 0.78, 0.25) if s.get("elec", {}).get("emergencyPower", false) else (Color(0.35, 1, 0.55) if s.get("elec", {}).get("available", false) else Color(1, 0.35, 0.25))],
		["RAT", "DEPLOYED" if s.get("elec", {}).get("ratDeployed", false) else "STOWED", Color(1, 0.78, 0.25) if s.get("elec", {}).get("ratDeployed", false) else Color(0.7, 0.75, 0.8)],
		["HYD ACCUMULATOR", "%d PSI" % int(s.get("systems", {}).get("hyd", {}).get("accumulatorPressure", 0.0)), Color(0.35, 1, 0.55) if float(s.get("systems", {}).get("hyd", {}).get("accumulatorPressure", 0.0)) > 700.0 else Color(1, 0.78, 0.25)]
	]
	var y := 42.0
	for row in rows:
		draw_line(Vector2(8, y + 6), Vector2(sz.x - 8, y + 6), Color(0.18, 0.25, 0.3), 1.0)
		_t(Vector2(10, y), str(row[0]), 11, Color(0.7, 0.78, 0.85))
		_t(Vector2(142, y), str(row[1]), 11, row[2])
		y += 23.0
	var alerts: Array = s.get("alerts", [])
	var warnings: Array = s.get("warnings", [])
	if not alerts.is_empty():
		_t(Vector2(10, sz.y - 22), "ALERT: " + str(alerts[0]).substr(0, 22), 11, Color(1, 0.25, 0.2))
	elif not warnings.is_empty():
		_t(Vector2(10, sz.y - 22), "WARN: " + str(warnings[0]).substr(0, 22), 11, Color(1, 0.78, 0.2))

func _eicas(o: Vector2):
	draw_rect(Rect2(o, Vector2(160, 130)), Color(0, 0, 0, 0.85))
	var thr := float(s.thr)
	for i in range(2):
		var on: bool = int(s.eng[i]) == 1
		var n1 := (22.0 + 78.0 * thr) if on else 0.0
		var c := o + Vector2(42 + i * 76, 48)
		draw_arc(c, 28, deg_to_rad(150), deg_to_rad(390), 24, Color(0.35, 0.35, 0.4), 4.0)
		draw_arc(c, 28, deg_to_rad(150), deg_to_rad(150 + 240 * n1 / 100.0), 24, Color(0.3, 1, 0.45) if on else Color(0.8, 0.2, 0.2), 4.0)
		_t(c + Vector2(-17, 6), "%d" % n1, 16); _t(c + Vector2(-14, 44), "EGT %d" % ((350.0 + 480.0 * thr) if on else 30.0), 11, Color(0.8, 0.9, 1))
	_t(o + Vector2(8, 100), "ТОПЛ %d" % float(s.fuel), 14, Color(0.4, 1, 0.5)); _t(o + Vector2(8, 120), "ЗАКР %s  ШАСС %s" % [str(s.flapName), "▼" if float(s.gear) > 0.98 else "▲"], 13)
	# Краткое приоритетное сообщение симулятора в нижней строке EICAS.
	var alerts: Array = s.get("alerts", [])
	var warnings: Array = s.get("warnings", [])
	if not alerts.is_empty():
		_t(o + Vector2(8, 142), str(alerts[0]).substr(0, 22), 11, Color(1.0, 0.28, 0.18))
	elif not warnings.is_empty():
		_t(o + Vector2(8, 142), str(warnings[0]).substr(0, 22), 11, Color(1.0, 0.78, 0.25))

func _pfd(o: Vector2, r: float):
	var c := o + Vector2(r, r)
	var pitch := rad_to_deg(float(s.theta)); var roll := float(s.phi)
	var circ := PackedVector2Array()
	for i in range(48): circ.append(c + Vector2(r * 0.72, 0).rotated(TAU * i / 48))
	draw_colored_polygon(circ, Color(0.25, 0.5, 0.85))
	var off := pitch * 3.2
	var g := PackedVector2Array([Vector2(-3 * r, off), Vector2(3 * r, off), Vector2(3 * r, off + 3 * r), Vector2(-3 * r, off + 3 * r)])
	var gp := PackedVector2Array(); for p in g: gp.append(c + p.rotated(-roll))
	for poly in Geometry2D.intersect_polygons(circ, gp): draw_colored_polygon(poly, Color(0.45, 0.32, 0.18))
	for d in [-10, -5, 5, 10]:
		var y: float = off - d * 3.2; var hw := 18.0 if abs(d) == 5 else 30.0
		draw_line(c + Vector2(-hw, y).rotated(-roll), c + Vector2(hw, y).rotated(-roll), Color(1, 1, 1, 0.8), 2.0)
	draw_line(c + Vector2(-34, 0), c + Vector2(-10, 0), Color(1, 0.85, 0.1), 4.0); draw_line(c + Vector2(10, 0), c + Vector2(34, 0), Color(1, 0.85, 0.1), 4.0); draw_circle(c, 3, Color(1, 0.85, 0.1))
	draw_arc(c, r * 0.72, 0, TAU, 48, Color(0.9, 0.95, 1), 2.0)
	# лента скорости (км/ч) слева
	var spd := float(s.ias) * 3.6
	var rc := r * 0.72; var top := c.y - rc - 10.0; var bot := c.y + rc + 10.0
	var bx := c.x - rc - 8.0
	draw_rect(Rect2(bx - 52, top, 60, bot - top), Color(0, 0, 0, 0.5))
	for k in range(-6, 7):
		var v := roundf(spd / 20.0) * 20.0 + k * 20.0
		var y := c.y - (v - spd) * 1.3
		if y > top + 8 and y < bot - 8 and v >= 0: draw_line(Vector2(bx, y), Vector2(bx + 8, y), Color.WHITE, 2.0); _t(Vector2(bx - 46, y + 6), "%d" % v, 15)
	draw_rect(Rect2(bx - 52, c.y - 12, 60, 24), Color(0, 0, 0, 0.9)); _t(Vector2(bx - 46, c.y + 7), "%d" % spd, 20, Color(0.5, 1, 0.6))
	# лента высоты (м) справа
	var alt := float(s.alt); var ax := c.x + rc + 8.0
	draw_rect(Rect2(ax, top, 66, bot - top), Color(0, 0, 0, 0.5))
	for k in range(-6, 7):
		var v := roundf(alt / 50.0) * 50.0 + k * 50.0
		var y := c.y - (v - alt) * 0.8
		if y > top + 8 and y < bot - 8: draw_line(Vector2(ax, y), Vector2(ax - 8, y), Color.WHITE, 2.0); _t(Vector2(ax + 4, y + 6), "%d" % v, 15)
	draw_rect(Rect2(ax, c.y - 12, 66, 24), Color(0, 0, 0, 0.9)); _t(Vector2(ax + 4, c.y + 7), "%d" % alt, 20, Color(0.5, 1, 0.6))
	if s.c.apOn: _t(Vector2(ax, top - 4), "ЦЕЛЬ %d" % float(s.c.apAlt), 15, Color(1, 0.4, 1))
	var ils: Dictionary = s.get("ils", {})
	if bool(ils.get("available", false)):
		var loc_dev: float = float(ils.get("locDevM", 0.0))
		var gs_dev: float = float(ils.get("gsDevM", 0.0))
		var loc_state: String = "LOC*" if bool(ils.get("locCaptured", false)) else "LOC"
		var gs_state: String = "GS*" if bool(ils.get("gsCaptured", false)) else "GS"
		var ils_color: Color = Color(0.35, 1.0, 0.55) if bool(ils.get("captured", false)) else Color(1.0, 0.78, 0.3)
		_draw_ils_deviation(c + Vector2(0, rc * 0.48), ils)
		_t(Vector2(c.x - 92, bot + 70), "%s %+.0fM   %s %+.0fM" % [loc_state, loc_dev, gs_state, gs_dev], 13, ils_color)
		_t(Vector2(c.x - 55, bot + 88), "SIM GUIDANCE  %.1f KM" % float(ils.get("rangeKm", 0.0)), 10, Color(0.65, 0.78, 0.9))
	else:
		_t(Vector2(c.x - 40, bot + 70), "APP — НЕТ ДАННЫХ", 13, Color(0.65, 0.7, 0.75))
	if cockpit: return
	_t(Vector2(c.x - 110, bot + 24), "КУРС %03d°   В/С %+d М/МИН" % [float(s.hdg), int(round(float(s.vs) * 60.0))], 20)
	_t(Vector2(c.x - 110, bot + 48), "V1 %d  Vr %d  V2 %d" % [float(s.v1) * 3.6, float(s.vr) * 3.6, float(s.v2) * 3.6], 15, Color(0.7, 0.85, 1))

func _eng(o: Vector2):
	draw_rect(Rect2(o - Vector2(10, 10), Vector2(260, 330)), Color(0, 0, 0, 0.55), true)
	var thr := float(s.thr)
	for i in range(2):
		var on: bool = int(s.eng[i]) == 1
		var n1 := (22.0 + 78.0 * thr) if on else 0.0
		var x := o.x + i * 125.0
		_t(Vector2(x, o.y + 16), "ДВ %d" % (i + 1), 18, Color(0.7, 0.85, 1))
		draw_rect(Rect2(x, o.y + 26, 100, 14), Color(0.2, 0.2, 0.25)); draw_rect(Rect2(x, o.y + 26, n1, 14), Color(0.3, 0.9, 0.4) if on else Color(0.8, 0.2, 0.2))
		_t(Vector2(x, o.y + 62), "N1 %d%%" % n1, 17)
		_t(Vector2(x, o.y + 84), "EGT %d°" % ((350.0 + 480.0 * thr) if on else 30.0), 17)
		_t(Vector2(x, o.y + 106), "N2 %d%%" % ((55.0 + 45.0 * thr) if on else 0.0), 17)
	var fl := float(s.fuel)
	_t(o + Vector2(0, 140), "ТОПЛИВО %d кг" % fl, 18); _t(o + Vector2(0, 164), "МАССА %d кг" % float(s.mass), 17)
	_t(o + Vector2(0, 190), "ЗАКРЫЛКИ %s" % str(s.flapName), 17)
	var gr := float(s.gear)
	_t(o + Vector2(0, 214), "ШАССИ " + ("ВЫПУЩЕНО" if gr > 0.98 else ("УБРАНО" if gr < 0.02 else "в движении")), 17, Color(0.4, 1, 0.5) if gr > 0.98 else Color.WHITE)
	_t(o + Vector2(0, 238), "А/П %s   А/Т %s   ЗАХОД %s" % ["ВКЛ" if s.c.apOn else "—", "ВКЛ" if s.c.atOn else "—", "ВКЛ" if s.c.appr else "—"], 16)
	var wind_gust_display := int(round(float(s.wx.get("gust", 0.0))))
	var wind_display := "Ветер %d°/%d м/с" % [int(round(float(s.wx.dir))), int(round(float(s.wx.spd)))]
	if wind_gust_display > int(round(float(s.wx.spd))):
		wind_display += " порывы %d" % wind_gust_display
	_t(o + Vector2(0, 262), "%s  QNH %d" % [wind_display, int(round(float(s.wx.qnh)))], 16)
	_t(o + Vector2(0, 286), "Темп. %d°C  Число М %.2f" % [float(s.wx.temp), float(s.mach)], 16)
	_t(o + Vector2(0, 310), "Тормоз %s  Реверс %s" % ["ДА" if s.c.brake else "нет", "ДА" if s.c.rev else "нет"], 16)

var rng := 40000.0
var sweep := 0.0
func radar_rect() -> Rect2: return Rect2(42, 45, 224, 224)

func _radar(c: Vector2, R: float):
	var r := Rect2(c - Vector2(R, R), Vector2(R, R) * 2.0)
	sweep = fmod(sweep + 0.06, TAU)
	draw_circle(c, R + 6, Color(0.55, 0.9, 0.85, 0.9)); draw_circle(c, R, Color(0.03, 0.14, 0.12, 0.92))
	for q in [0.33, 0.66]:
		draw_arc(c, R * q, 0, TAU, 48, Color(0.35, 0.65, 0.4, 0.7), 1.5)
		if kind == "nd":
			_t(c + Vector2(5, -R * q + 12), "%d KM" % int(round(rng * q / 1000.0)), 9, Color(0.55, 0.78, 0.62))
	var gcol := Color(0.3, 0.55, 0.35, 0.45)
	for g in range(-3, 4):
		var gx := g * R / 3.2; var hl := sqrt(maxf(R * R - gx * gx, 0.0)) - 1.0
		draw_line(c + Vector2(gx, -hl), c + Vector2(gx, hl), gcol, 1.0); draw_line(c + Vector2(-hl, gx), c + Vector2(hl, gx), gcol, 1.0)
	draw_line(c, c + Vector2(0, -R).rotated(sweep), Color(0.5, 1, 0.6, 0.5), 2.0)
	var k := R / rng; var psi := float(s.psi) if not (kind == "nd" and nd_mode == 2) else 0.0
	var cs := cos(psi); var sn := sin(psi)
	var px := float(s.x); var pz := float(s.y)
	var a := _rp(c, k, 0.0, 0.0, px, pz, cs, sn); var b := _rp(c, k, float(s.D), 0.0, px, pz, cs, sn)
	# осадки: эхо у аэропортов вылета и назначения (по метео рейса)
	for wp in [[0.0, float(s.wx.get("rain", 0.0))], [float(s.D), float(s.wx.get("rainD", 0.0))]]:
		if float(wp[1]) <= 0.0: continue
		for q in range(9):
			var ang := q * 2.39996; var dist := (2500.0 + float((q * 37) % 11) * 1100.0) * (0.6 + float(wp[1]))
			var cp := _rp(c, k, float(wp[0]) + cos(ang) * dist, sin(ang) * dist, px, pz, cs, sn)
			if (cp - c).length() > R - 4.0: continue
			var rr := (4500.0 + float((q * 53) % 7) * 900.0) * k
			var ec := Color(0.2, 0.85, 0.3, 0.45) if q % 3 != 0 else (Color(1.0, 0.85, 0.2, 0.5) if float(wp[1]) < 0.7 else Color(1.0, 0.25, 0.2, 0.55))
			draw_circle(cp, rr, ec); draw_circle(cp, rr * 0.5, Color(ec.r, ec.g, ec.b, ec.a * 0.9))
	# WPT filter controls the route and airport labels; no synthetic procedure fixes are drawn.
	var show_wpts := kind != "nd" or bool(nd_filters.get("wpt", true))
	var dd := b - a
	if dd.length() > 1.0:
		var u := dd.normalized()
		if show_wpts:
			var n := int(minf(dd.length(), 3000.0) / 14.0)
			for i in range(n):
				var p0 := a + u * (i * 14.0); var p1 := p0 + u * 8.0
				if p0.distance_to(c) < R - 3.0 and p1.distance_to(c) < R - 3.0: draw_line(p0, p1, Color(0.55, 0.9, 1, 0.95), 2.5)
		# Процедурные IAF/FAF не рисуем: в текущем плане нет координат этих точек.
	if show_wpts:
		if b.distance_to(c) < R: _t(b + Vector2(8, -8), str(s.rw1.id), 17, Color.WHITE)
		if a.distance_to(c) < R: draw_circle(a, 4, Color(0.5, 1, 0.6)); _t(a + Vector2(6, -6), str(s.rw0.id), 13, Color(0.5, 1, 0.6))
	var tc: Variant = s.get("tcas", null)
	if tc != null:
		var tp := c + Vector2(0, -float((tc as Dictionary).d) * k)
		if tp.distance_to(c) < R - 6.0:
			var tcol := Color(1, 0.25, 0.2)
			draw_rect(Rect2(tp - Vector2(6, 6), Vector2(12, 12)), tcol); _t(tp + Vector2(9, 4), "%+d" % (float((tc as Dictionary).dh) / 100.0), 14, tcol)
	for t in s.get("trf", []):
		var p := _rp(c, k, float(t[0]), float(t[1]), px, pz, cs, sn)
		if p.distance_to(c) < R:
			var dh := float(t[2]) - float(s.alt)
			var col := Color(1, 0.3, 0.3) if absf(dh) < 600.0 else Color(0.4, 0.8, 1)
			draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), col); _t(p + Vector2(7, 4), "%+d" % (dh / 100.0), 13, col)
	# манёвр выхода на посадочную прямую: путь к точке захода
	if s.get("vec", null) != null:
		var vp := _rp(c, k, float((s.vec as Array)[0]), float((s.vec as Array)[1]), px, pz, cs, sn)
		var vd := vp - c
		var vend := vp if vd.length() < R - 8.0 else c + vd.normalized() * (R - 8.0)
		draw_dashed_line(c, vend, Color(1, 0.4, 1), 2.5, 8.0)
		draw_rect(Rect2(vend - Vector2(6, 6), Vector2(12, 12)), Color(1, 0.4, 1), false, 2.5)
		if kind == "nd":
			_t(vend + Vector2(9, -8), "VECT", 10, Color(1, 0.55, 1))
	# запасные аэродромы: значок, код и расстояние (серые — недоступны)
	if show_wpts:
		for al in s.get("alts", []):
			var ap_ := _rp(c, k, float(al[0]), float(al[1]), px, pz, cs, sn)
			var oc := Color(0.4, 0.9, 1) if int(al[3]) == 1 else Color(0.55, 0.6, 0.65)
			var cl := ap_
			var inside := (ap_ - c).length() < R - 10.0
			if not inside: cl = c + (ap_ - c).normalized() * (R - 10.0)
			draw_arc(cl, 6, 0, TAU, 14, oc, 2.0); draw_line(cl - Vector2(4, 0), cl + Vector2(4, 0), oc, 1.5); draw_line(cl - Vector2(0, 4), cl + Vector2(0, 4), oc, 1.5)
			_t(cl + Vector2(9, 4), str(al[2]) + ("" if inside else " ▸"), 12, oc)
		# север: метка «С» на кольце
	# Heading-up modes keep ownship pointing up; PLAN is north-up and rotates the symbol by aircraft heading.
	var heading_rad := deg_to_rad(float(s.hdg)) if kind == "nd" and nd_mode == 2 else 0.0
	var ownship := PackedVector2Array([
		c + Vector2(0, -13).rotated(heading_rad),
		c + Vector2(-8, 9).rotated(heading_rad),
		c + Vector2(0, 5).rotated(heading_rad),
		c + Vector2(8, 9).rotated(heading_rad)
	])
	draw_colored_polygon(ownship, Color(1.0, 0.9, 0.25))
	if kind == "nd":
		_t(Vector2(c.x - 12, r.position.y + 13), "N" if nd_mode == 2 else "HDG %03d" % int(round(float(s.hdg))) , 10, Color(1, 0.72, 0.3))
		_t(Vector2(r.position.x + 5, r.end.y - 5), "RNG %d KM" % int(round(rng / 1000.0)), 10, Color(0.7, 1, 0.8))
		# Ветер отображается относительно ориентации ND: в PLAN — относительно севера.
		var wind_data: Dictionary = s.get("wx", {})
		var wind_dir: float = float(wind_data.get("dir", 0.0))
		var wind_speed: int = int(round(float(wind_data.get("spd", 0.0))))
		var wind_gust: int = int(round(float(wind_data.get("gust", 0.0))))
		var wind_label: String = "W %03d/%02d" % [int(round(wind_dir)) % 360, wind_speed]
		if wind_gust > wind_speed:
			wind_label += "G%d" % wind_gust
		var wind_ref: float = 0.0 if nd_mode == 2 else float(s.get("hdg", 0.0))
		var wind_angle: float = deg_to_rad(wind_dir - wind_ref)
		var wind_pos := Vector2(r.end.x - 28.0, r.position.y + 42.0)
		var wind_tip: Vector2 = wind_pos + Vector2(0.0, -13.0).rotated(wind_angle)
		var wind_color := Color(0.45, 0.9, 1.0)
		draw_line(wind_pos, wind_tip, wind_color, 2.0)
		var wind_side: Vector2 = Vector2(0.0, -5.0).rotated(wind_angle)
		draw_line(wind_tip, wind_tip - wind_side.rotated(0.55), wind_color, 1.5)
		draw_line(wind_tip, wind_tip - wind_side.rotated(-0.55), wind_color, 1.5)
		_t(Vector2(r.end.x - 82.0, r.position.y + 63.0), wind_label, 9, wind_color)
		var cross_track_km := float(s.get("y", 0.0)) / 1000.0
		var crosstrack_text := "XTK %+.1f KM" % cross_track_km
		_t(Vector2(r.position.x + 5, r.position.y + 27), crosstrack_text, 10, Color(1.0, 0.78, 0.35) if absf(cross_track_km) > 1.0 else Color(0.55, 1.0, 0.7))
		var remaining_km := maxf(0.0, float(s.get("D", 0.0)) - float(s.get("x", 0.0))) / 1000.0
		_t(Vector2(r.position.x + 5, r.end.y - 19), "%s  %.1f KM" % [str(s.rw1.id), remaining_km], 10, Color(0.75, 0.9, 1.0))
	else:
		_t(c + Vector2(-R * 0.12, R * 0.8), "%d км" % (rng / 1000.0), 14 if R > 80 else 11, Color(0.7, 1, 0.8))
	if kind == "nd" and bool(nd_filters.get("ils", false)):
		var ils: Dictionary = s.get("ils", {})
		var nav_freq := float(ils.get("nav1Freq", 110.30))
		var station_freq := float(ils.get("stationFreq", 110.30))
		var receiver_state := "NO SIGNAL"
		if bool(ils.get("inRange", false)):
			receiver_state = "TUNED" if bool(ils.get("tuned", false)) else "WRONG FREQ"
		var loc_state := "LOC CAP" if bool(ils.get("locCaptured", false)) else "LOC ---"
		var gs_state := "GS CAP" if bool(ils.get("gsCaptured", false)) else "GS ---"
		_t(Vector2(8, 34), "NAV1 %.2f / %.2f  %s" % [nav_freq, station_freq, receiver_state], 9, Color(0.35, 1.0, 0.55) if bool(ils.get("tuned", false)) and bool(ils.get("inRange", false)) else Color(1.0, 0.72, 0.25))
		_t(Vector2(8, 46), "%s   %s   LOC %+.0fM GS %+.0fM" % [loc_state, gs_state, float(ils.get("locDevM", 0.0)), float(ils.get("gsDevM", 0.0))], 9, Color(0.35, 1.0, 0.55) if bool(ils.get("captured", false)) else Color(1.0, 0.72, 0.25))
		if bool(ils.get("inRange", false)):
			var wx_data: Dictionary = s.get("wx", {})
			var wind_from: float = float(wx_data.get("dir", 0.0))
			var wind_speed_now: float = float(wx_data.get("spd", 0.0))
			var wind_gust_now: float = maxf(wind_speed_now, float(wx_data.get("gust", 0.0)))
			var runway_course: float = float(ils.get("runwayCourse", 0.0))
			var wind_relative: float = deg_to_rad(wind_from - runway_course)
			var head_component: int = int(round(wind_speed_now * cos(wind_relative)))
			var cross_component: int = int(round(absf(wind_speed_now * sin(wind_relative))))
			var head_gust: int = int(round(wind_gust_now * cos(wind_relative)))
			var cross_gust: int = int(round(absf(wind_gust_now * sin(wind_relative))))
			var head_label: String = "HW" if head_component >= 0 else "TW"
			var cross_side: String = "R" if sin(wind_relative) >= 0.0 else "L"
			var wind_runway_text: String = "%s %d  XW %s%d" % [head_label, abs(head_component), cross_side, cross_component]
			if wind_gust_now > wind_speed_now:
				wind_runway_text += "  G %d/%d" % [abs(head_gust), cross_gust]
			_t(Vector2(8, 58), wind_runway_text, 9, Color(0.45, 0.9, 1.0))
	if kind == "nd" and bool(nd_filters.get("vor", false)): _t(Vector2(8, 46), "VOR: NO LIVE DATA", 9, Color(1.0, 0.72, 0.25))
	var tb := _rp(c, 1.0, float(s.D), 0.0, px, pz, cs, sn)
	var ang := rad_to_deg(atan2(tb.x - c.x, -(tb.y - c.y)))
	if absf(ang) > 2.0: _t(r.position + Vector2(R * 0.5, 26), "%s %d°" % ["ВПРАВО" if ang > 0 else "ВЛЕВО", int(absf(ang))], 20 if R > 80 else 11, Color(1, 0.75, 0.3))


# NAV1 receiver state is shared by the PFD and ND; values come from the simulated receiver.

func _draw_ils_deviation(center: Vector2, ils: Dictionary) -> void:
	# Учебный индикатор отклонения: LOC по горизонтали, GS по вертикали.
	# Без действительного приёма не рисуем фиктивные указатели.
	var loc_dev: float = float(ils.get("locDevM", 0.0))
	var gs_dev: float = float(ils.get("gsDevM", 0.0))
	var half_w: float = 43.0
	var half_h: float = 22.0
	var box := Rect2(center - Vector2(half_w + 10.0, half_h + 9.0), Vector2((half_w + 10.0) * 2.0, (half_h + 9.0) * 2.0))
	draw_rect(box, Color(0.0, 0.0, 0.0, 0.72), true)
	draw_line(center + Vector2(-half_w, 0), center + Vector2(half_w, 0), Color(0.75, 0.82, 0.88), 1.5)
	draw_line(center + Vector2(0, -half_h), center + Vector2(0, half_h), Color(0.75, 0.82, 0.88), 1.5)
	for step in range(-2, 3):
		var mark_x: float = center.x + float(step) * half_w / 2.0
		var mark_y: float = center.y + float(step) * half_h / 2.0
		draw_line(Vector2(mark_x, center.y - 3.0), Vector2(mark_x, center.y + 3.0), Color(0.7, 0.78, 0.85), 1.0)
		draw_line(Vector2(center.x - 3.0, mark_y), Vector2(center.x + 3.0, mark_y), Color(0.7, 0.78, 0.85), 1.0)
	var loc_offset: float = clampf(loc_dev / 300.0, -1.0, 1.0) * half_w
	var gs_offset: float = clampf(gs_dev / 120.0, -1.0, 1.0) * half_h
	var loc_diamond := PackedVector2Array([
		center + Vector2(loc_offset, -5.0), center + Vector2(loc_offset + 5.0, 0.0),
		center + Vector2(loc_offset, 5.0), center + Vector2(loc_offset - 5.0, 0.0)
	])
	var gs_diamond := PackedVector2Array([
		center + Vector2(-5.0, gs_offset), center + Vector2(0.0, gs_offset + 5.0),
		center + Vector2(5.0, gs_offset), center + Vector2(0.0, gs_offset - 5.0)
	])
	draw_colored_polygon(loc_diamond, Color(1.0, 0.82, 0.2))
	draw_colored_polygon(gs_diamond, Color(0.3, 0.95, 1.0))

# Runway-relative wind components are advisory display data only.
func _draw_runway_wind(pos: Vector2, font_size: int) -> void:
	var ils: Dictionary = s.get("ils", {})
	if not bool(ils.get("inRange", false)):
		return
	var wx: Dictionary = s.get("wx", {})
	var speed: float = maxf(0.0, float(wx.get("spd", 0.0)))
	var gust: float = maxf(speed, float(wx.get("gust", speed)))
	var direction: float = float(wx.get("dir", 0.0))
	var runway_course: float = float(ils.get("runwayCourse", 0.0))
	var relative: float = deg_to_rad(direction - runway_course)
	var head: int = int(round(speed * cos(relative)))
	var cross: int = int(round(absf(speed * sin(relative))))
	var side: String = "R" if sin(relative) >= 0.0 else "L"
	var head_name: String = "HW" if head >= 0 else "TW"
	var line: String = "RWY WIND  %s %d  XW %s%d" % [head_name, abs(head), side, cross]
	if gust > speed:
		line += "  G%d/%d" % [int(round(absf(gust * cos(relative)))), int(round(absf(gust * sin(relative))))]
	_t(pos, line, font_size, Color(0.45, 0.9, 1.0))

func _draw_ils_receiver_status(pos: Vector2, width: float, font_size: int) -> void:
	var ils: Dictionary = s.get("ils", {})
	var nav_freq := float(ils.get("nav1Freq", 110.30))
	var station_freq := float(ils.get("stationFreq", 110.30))
	var state := "NO SIGNAL"
	if bool(ils.get("inRange", false)):
		state = "TUNED" if bool(ils.get("tuned", false)) else "WRONG FREQ"
	var loc := "LOC CAP" if bool(ils.get("locCaptured", false)) else "LOC ---"
	var gs := "GS CAP" if bool(ils.get("gsCaptured", false)) else "GS ---"
	var colour := Color(0.35, 1.0, 0.55) if bool(ils.get("tuned", false)) and bool(ils.get("inRange", false)) else Color(1.0, 0.72, 0.25)
	_t(pos, "NAV1 %.2f / %.2f  %s  %s  %s" % [nav_freq, station_freq, state, loc, gs], font_size, colour)

func _rp(c: Vector2, k: float, tx: float, tz: float, px: float, pz: float, cs: float, sn: float) -> Vector2:
	var dx := tx - px; var dz := tz - pz
	return c + Vector2(-dx * sn + dz * cs, -(dx * cs + dz * sn)) * k

func cycle_range():
	var rs := [10000.0, 20000.0, 40000.0, 80000.0, 160000.0]
	rng = rs[(rs.find(rng) + 1) % 5]

func cycle_mode() -> void:
	nd_mode = (nd_mode + 1) % 3
	queue_redraw()

# Compact integrated standby instrument. Units match the cockpit: km/h, metres and m/min.
func _standby(sz: Vector2i) -> void:
	var w := float(sz.x)
	var h := float(sz.y)
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.015, 0.025, 0.035))
	_t(Vector2(8, 16), "STANDBY", 12, Color(0.55, 0.9, 1.0))
	var cx := w * 0.5
	var cy := h * 0.48
	var radius := minf(w, h) * 0.235
	var pitch_px := clampf(rad_to_deg(float(s.get("theta", 0.0))), -25.0, 25.0) * radius / 45.0
	var c: Dictionary = s.get("c", {})
	var wx: Dictionary = s.get("wx", {})
	var actual_qnh := float(wx.get("qnh", 1013.25))
	var selected_qnh := actual_qnh if c.get("qnh", null) == null else float(c.qnh)
	var indicated_altitude := float(s.get("alt", 0.0)) + (selected_qnh - actual_qnh) * 8.3
	var roll := float(s.get("phi", 0.0))
	draw_circle(Vector2(cx, cy), radius, Color(0.08, 0.12, 0.16))
	draw_arc(Vector2(cx, cy), radius, 0.0, TAU, 48, Color(0.82, 0.9, 0.95), 2.0)
	var horizon_center := Vector2(cx, cy + pitch_px)
	var horizon_span := Vector2(radius, 0).rotated(-roll)
	var horizon_a := horizon_center - horizon_span
	var horizon_b := horizon_center + horizon_span
	draw_line(horizon_a, horizon_b, Color(0.95, 0.86, 0.55), 2.0)
	draw_line(Vector2(cx - 16, cy), Vector2(cx - 5, cy), Color(1.0, 0.82, 0.2), 3.0)
	draw_line(Vector2(cx + 5, cy), Vector2(cx + 16, cy), Color(1.0, 0.82, 0.2), 3.0)
	draw_circle(Vector2(cx, cy), 2.5, Color(1.0, 0.82, 0.2))
	_t(Vector2(8, 42), "СК %d" % int(round(float(s.get("ias", 0.0)) * 3.6)), 13, Color(0.45, 1.0, 0.65))
	_t(Vector2(w - 76, 42), "ВЫС", 11, Color(0.75, 0.85, 0.95))
	_t(Vector2(w - 78, 57), "%d" % int(round(indicated_altitude)), 13, Color(0.45, 1.0, 0.65))
	_t(Vector2(w - 78, 73), "STD" if absf(selected_qnh - 1013.25) < 0.1 else "QNH %d" % int(round(selected_qnh)), 9, Color(0.7, 0.85, 1.0))
	_t(Vector2(8, h - 24), "КУРС %03d" % int(round(float(s.get("hdg", 0.0)))), 12, Color(0.8, 0.9, 1.0))
	_t(Vector2(8, h - 8), "В/С %+d М/МИН" % int(round(float(s.get("vs", 0.0)) * 60.0)), 10, Color(0.7, 0.85, 1.0))

# Live route/FCU summary. This is intentionally a read-only page, not an editable FMGS.
func _clock(sz: Vector2i) -> void:
	var seconds_total := maxi(0, int(float(s.get("t", 0.0))))
	var hours := int(seconds_total / 3600) % 100
	var minutes := int(seconds_total / 60) % 60
	var seconds := seconds_total % 60
	var w := float(sz.x)
	var h := float(sz.y)
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.008, 0.015, 0.025))
	draw_rect(Rect2(3, 3, w - 6, h - 6), Color(0.12, 0.16, 0.2), false, 1.0)
	_t(Vector2(8, 18), "FLIGHT TIME", 12, Color(0.65, 0.78, 0.9))
	_t(Vector2(18, h * 0.62), "%02d:%02d:%02d" % [hours, minutes, seconds], 22, Color(0.5, 1.0, 0.72))
	var chrono_total := maxi(0, int(chrono_seconds))
	_t(Vector2(8, h * 0.82), "CHRONO  %02d:%02d" % [int(chrono_total / 60) % 100, chrono_total % 60], 13, Color(1.0, 0.82, 0.42))
	_t(Vector2(8, h - 8), "ELAPSED SIM TIME  |  TAP CHRONO TO START/STOP", 8, Color(0.65, 0.75, 0.82))
func _mcdu(sz: Vector2i) -> void:
	var w := float(sz.x)
	var h := float(sz.y)
	var from_ap: Dictionary = s.get("rw0", {})
	var to_ap: Dictionary = s.get("rw1", {})
	var c: Dictionary = s.get("c", {})
	var wx: Dictionary = s.get("wx", {})
	var engines: Array = s.get("eng", [0.0, 0.0])
	var tanks: Array = s.get("fuelTanks", [0, 0, 0])
	var warnings: Array = s.get("warnings", [])
	var systems: Dictionary = s.get("systems", {})
	var fuel_system: Dictionary = systems.get("fuel", {})
	var metar_qnh := float(wx.get("qnh", 1013.25))
	var selected_qnh: Variant = c.get("qnh", null)
	var qnh := metar_qnh if selected_qnh == null else float(selected_qnh)
	var wind_dir := int(round(float(wx.get("dir", 0.0))) % 360)
	var visibility_km := maxf(0.0, float(wx.get("vis", 0.0)) / 1000.0)
	var wind_speed := int(round(float(wx.get("spd", 0.0))))
	var distance_m := maxf(0.0, float(s.get("dist", 0.0)))
	var ground_speed := maxf(0.0, float(s.get("v", 0.0)))
	var ete_seconds := distance_m / ground_speed if ground_speed > 1.0 else -1.0
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.005, 0.025, 0.018))
	draw_rect(Rect2(3, 3, w - 6, h - 6), Color(0.08, 0.16, 0.12), false, 1.0)
	_t(Vector2(10, 17), "MCDU     " + mcdu_page, 13, Color(0.55, 1.0, 0.65))
	draw_line(Vector2(8, 23), Vector2(w - 8, 23), Color(0.25, 0.5, 0.35), 1.0)
	var rows: Array[String] = []
	match mcdu_page:
		"F-PLN":
			rows = [
				"FROM     " + str(from_ap.get("id", "----")),
				"TO       " + str(to_ap.get("id", "----")),
				"DIST     %d KM" % int(distance_m / 1000.0),
				"ROUTE    DIRECT TO DEST",
				"HDG      %03d" % int(round(float(s.get("hdg", 0.0)))),
				"GS       %d KM/H" % int(round(ground_speed * 3.6)),
				"ALT      %d M" % int(round(float(s.get("alt", 0.0)))),
				"V/S      %+d M/MIN" % int(round(float(s.get("vs", 0.0)) * 60.0))
			]
		"PROG":
			rows = [
				"DEST     " + str(to_ap.get("id", "----")),
				"DIST REM %d KM" % int(distance_m / 1000.0),
				"GS       %d KM/H" % int(round(ground_speed * 3.6)),
				"ETE      " + ("--:--" if ete_seconds < 0.0 else "%02d:%02d" % [int(ete_seconds / 3600.0), int(fposmod(ete_seconds, 3600.0) / 60.0)]),
				"TRACK    %03d" % int(round(float(s.get("hdg", 0.0)))),
				"ALT      %d M" % int(round(float(s.get("alt", 0.0)))),
				"V/S      %+d M/MIN" % int(round(float(s.get("vs", 0.0)) * 60.0))
			]
		"PERF":
			rows = [
				"PHASE    " + ("GROUND" if bool(s.get("onGround", false)) else ("AIRBORNE" if bool(s.get("air", false)) else "INACTIVE")),
				"IAS      %d KM/H" % int(round(float(s.get("ias", 0.0)) * 3.6)),
				"MACH     %.2f" % float(s.get("mach", 0.0)),
				"ALT      %d M" % int(round(float(s.get("alt", 0.0)))),
				"V/S      %+d M/MIN" % int(round(float(s.get("vs", 0.0)) * 60.0)),
				"V1       " + ("--" if float(s.get("v1", 0.0)) <= 0.0 else "%d KM/H" % int(round(float(s.get("v1", 0.0)) * 3.6))),
				"VR       " + ("--" if float(s.get("vr", 0.0)) <= 0.0 else "%d KM/H" % int(round(float(s.get("vr", 0.0)) * 3.6))),
				"V2       " + ("--" if float(s.get("v2", 0.0)) <= 0.0 else "%d KM/H" % int(round(float(s.get("v2", 0.0)) * 3.6))),
				"FLAPS    " + str(s.get("flapName", "0")),
				"GEAR     " + ("DOWN" if float(s.get("gear", 0.0)) > 0.98 else ("TRANSIT" if float(s.get("gear", 0.0)) > 0.02 else "UP")),
				"AP       " + ("ON" if bool(c.get("apOn", false)) else "OFF")
			]
		"FUEL":
			rows = [
				"TOTAL    %d KG" % int(maxf(0.0, float(s.get("fuel", 0.0)))),
				"LEFT     %d KG" % int(tanks[0]) if tanks.size() > 0 else "LEFT     N/A",
				"RIGHT    %d KG" % int(tanks[1]) if tanks.size() > 1 else "RIGHT    N/A",
				"CENTER   %d KG" % int(tanks[2]) if tanks.size() > 2 else "CENTER   N/A",
				"L PUMPS  " + ("ON" if fuel_system.get("pumpLF", false) or fuel_system.get("pumpLA", false) else "OFF"),
				"R PUMPS  " + ("ON" if fuel_system.get("pumpRF", false) or fuel_system.get("pumpRA", false) else "OFF"),
				"X-FEED   " + ("ON" if bool(s.get("xfeed", false)) else "OFF"),
				"FLOW     %d KG/H" % int(s.get("fuelFlowKgH", 0))
			]
		"DATA":
			rows = [
				"BARO QNH %.0f HPA" % qnh,
				"DEP WX QNH %.0f HPA" % metar_qnh,
				"DEP WIND %03d DEG" % wind_dir,
				"WIND SPD %d" % wind_speed,
				"DEP VIS  %.1f KM" % visibility_km,
				"ORIGIN   " + str(from_ap.get("id", "----")),
				"DEST     " + str(to_ap.get("id", "----")),
				"SIM TIME %02d:%02d" % [int(float(s.get("t", 0.0)) / 3600.0), int(fposmod(float(s.get("t", 0.0)), 3600.0) / 60.0)]
			]
		_:
			mcdu_page = "F-PLN"
			rows = ["FROM     " + str(from_ap.get("id", "----")), "TO       " + str(to_ap.get("id", "----"))]
	var row_gap := minf(22.0, (h - 82.0) / float(maxi(rows.size() - 1, 1)))
	var row_font := 11 if rows.size() <= 8 else 10
	for row_index in range(rows.size()):
		_t(Vector2(10, 39 + float(row_index) * row_gap), rows[row_index], row_font, Color(0.55, 1.0, 0.68))
	var alerts: Array = s.get("alerts", [])
	if not alerts.is_empty():
		_t(Vector2(10, h - 10), "ALERT " + str(alerts[0]).substr(0, 22), 10, Color(1.0, 0.3, 0.2))
	elif not warnings.is_empty():
		_t(Vector2(10, h - 10), "WARN  " + str(warnings[0]).substr(0, 22), 10, Color(1.0, 0.75, 0.25))
