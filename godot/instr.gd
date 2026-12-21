extends Control
# Приборы: PFD (горизонт, скорость, высота, курс) и панель двигателей/систем. Режим 0 — скрыто, 1 — PFD, 2 — всё.
var s := {}
var mode := 0
var cockpit := false
var kind := ""      # экран кабины: pfd / nd / eng / sys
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

# верхняя плашка: маршрут, остаток, время
func _topbar():
	var r := Rect2(293, 14, 694, 54)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.1, 0.13, 0.17, 0.82); sb.set_corner_radius_all(14); draw_style_box(sb, r)
	_t(r.position + Vector2(10, 37), "%s → %s" % [str(s.rw0.id), str(s.rw1.id)], 26)
	_t(r.position + Vector2(285, 40), "%d км" % (float(s.dist) / 1000.0), 34, Color(0.4, 1, 0.55))
	var dk := float(s.dist); var alt := float(s.alt)
	var v := maxf(float(s.v), 120.0) if (alt > 4000.0 or dk < 120000.0) else maxf(float(s.v), 200.0)
	var m := int(maxf(dk, 0.0) / v / 60.0)
	_t(r.position + Vector2(500, 38), "◷ %d ч %02d мин" % [m / 60, m % 60], 24, Color(0.9, 0.95, 1))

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
	var vals := [["СК", "%d" % (float(s.ias) * 3.6)], ["КУРС", "%03d" % float(s.hdg)], ["ВЫС", "%d" % float(s.c.apAlt)], ["В/С", "%+d" % float(s.vs)], ["М", "%.2f" % float(s.mach)]]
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
	var vals := [["СК", "%d" % (float(s.ias) * 3.6)], ["КУРС", "%03d" % float(s.hdg)], ["ВЫС", "%d" % float(s.c.apAlt)], ["В/С", "%+d" % float(s.vs)], ["М", "%.2f" % float(s.mach)]]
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
	match kind:
		"pfd":
			# Сохраняем круглый горизонт и пропорции шкал на широких LCD B787.
			# На квадратном экране A320 масштаб остаётся 1:1.
			var pfd_scale := minf(float(sz.x) / 256.0, float(sz.y) / 256.0)
			var pfd_offset := (Vector2(sz) - Vector2(256.0, 256.0) * pfd_scale) * 0.5
			draw_set_transform(pfd_offset, 0.0, Vector2.ONE * pfd_scale)
			var fg := Color(0.4, 1, 0.5)
			_t(Vector2(8, 20), "A/T" if c.get("atOn", false) else "", 14, fg); _t(Vector2(62, 20), ("LNAV" if c.get("nav", false) else "HDG") if c.get("apOn", false) else "FD", 14, fg)
			_t(Vector2(138, 20), ("APP" if c.get("appr", false) else "ALT") if c.get("apOn", false) else "", 14, fg); _t(Vector2(206, 20), "CMD" if c.get("apOn", false) else "FD", 14, Color(0.9, 0.9, 0.9))
			_pfd(Vector2(58, 58), 70.0)
			var hd := float(s.hdg)
			draw_rect(Rect2(88, 214, 80, 26), Color(0, 0, 0)); draw_rect(Rect2(88, 214, 80, 26), Color(1, 1, 1, 0.6), false, 1.0)
			_t(Vector2(100, 233), "%03d°" % hd, 20, Color(1, 1, 1))
			var target_spd: Variant = c.get("spdSel", null)
			_t(Vector2(8, 251), "SPD SEL %s" % (str(int(float(target_spd) * 3.6)) if target_spd != null else "---"), 12, Color(0.7, 0.9, 1))
			_t(Vector2(8, 239), "V/S %+d" % float(s.vs), 12, Color(0.7, 0.9, 1))
			_t(Vector2(112, 239), "ALT %d" % int(c.get("apAlt", 0)), 12, Color(0.7, 0.9, 1))
			_t(Vector2(196, 239), "M %.2f" % float(s.mach), 12, Color(0.7, 0.9, 1))
		"nd":
			_radar(Vector2(sz.x * 0.5, sz.y * 0.5), minf(sz.x, sz.y) * 0.39)
			_t(Vector2(8, 18), "GS %d" % (float(s.v) * 3.6), 14, Color(0.4, 1, 0.5)); _t(Vector2(sz.x - 90, 18), "HDG %03d" % float(s.hdg), 14, Color(1, 1, 1))
			_t(Vector2(8, sz.y - 8), "%s  %d км" % [str(s.rw1.id), int(float(s.get("dist", 0.0)) / 1000.0)], 13, Color(0.7, 0.9, 1))
		"eng": _eicas(Vector2(48, 24)); _t(Vector2(52, 12), "ENGINE / EICAS", 13, Color(0.7, 0.85, 1))
		"sys": _systems(sz)

func _systems(sz: Vector2i) -> void:
	var c: Dictionary = s.get("c", {})
	draw_rect(Rect2(Vector2.ZERO, Vector2(sz)), Color(0.015, 0.025, 0.035))
	_t(Vector2(10, 20), "AIRCRAFT SYSTEMS", 15, Color(0.55, 0.85, 1.0))
	var rows := [
		["LANDING GEAR", "DOWN" if float(s.get("gear", 0.0)) > 0.98 else ("MOVING" if float(s.get("gear", 0.0)) > 0.02 else "UP"), Color(0.35, 1, 0.55) if float(s.get("gear", 0.0)) > 0.98 else Color(1, 0.78, 0.25)],
		["FLAPS", str(s.get("flapName", "0")) , Color(0.8, 0.9, 1)],
		["PARK BRAKE", "SET" if c.get("brake", false) else "RELEASED", Color(1, 0.78, 0.25) if c.get("brake", false) else Color(0.35, 1, 0.55)],
		["AUTOPILOT", "ON" if c.get("apOn", false) else "OFF", Color(0.35, 1, 0.55) if c.get("apOn", false) else Color(0.7, 0.75, 0.8)],
		["AUTO THROTTLE", "ON" if c.get("atOn", false) else "OFF", Color(0.35, 1, 0.55) if c.get("atOn", false) else Color(0.7, 0.75, 0.8)],
		["APPROACH", "ARMED" if c.get("appr", false) else "OFF", Color(0.35, 1, 0.55) if c.get("appr", false) else Color(0.7, 0.75, 0.8)],
		["FUEL", "%d kg" % int(float(s.get("fuel", 0.0))), Color(0.4, 1, 0.6)]
	]
	var y := 46.0
	for row in rows:
		draw_line(Vector2(8, y + 7), Vector2(sz.x - 8, y + 7), Color(0.18, 0.25, 0.3), 1.0)
		_t(Vector2(10, y), str(row[0]), 12, Color(0.7, 0.78, 0.85))
		_t(Vector2(142, y), str(row[1]), 12, row[2])
		y += 27.0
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
	if cockpit: return
	_t(Vector2(c.x - 110, bot + 24), "КУРС %03d°   В/С %+d" % [float(s.hdg), float(s.vs)], 20)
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
	_t(o + Vector2(0, 262), "Ветер %d°/%d м/с  QNH %d" % [float(s.wx.dir), float(s.wx.spd), float(s.wx.qnh)], 16)
	_t(o + Vector2(0, 286), "Темп. %d°C  Число М %.2f" % [float(s.wx.temp), float(s.mach)], 16)
	_t(o + Vector2(0, 310), "Тормоз %s  Реверс %s" % ["ДА" if s.c.brake else "нет", "ДА" if s.c.rev else "нет"], 16)

var rng := 40000.0
var sweep := 0.0
func radar_rect() -> Rect2: return Rect2(42, 45, 224, 224)

func _radar(c: Vector2, R: float):
	var r := Rect2(c - Vector2(R, R), Vector2(R, R) * 2.0)
	sweep = fmod(sweep + 0.06, TAU)
	draw_circle(c, R + 6, Color(0.55, 0.9, 0.85, 0.9)); draw_circle(c, R, Color(0.03, 0.14, 0.12, 0.92))
	for q in [0.33, 0.66]: draw_arc(c, R * q, 0, TAU, 48, Color(0.35, 0.65, 0.4, 0.7), 1.5)
	var gcol := Color(0.3, 0.55, 0.35, 0.45)
	for g in range(-3, 4):
		var gx := g * R / 3.2; var hl := sqrt(maxf(R * R - gx * gx, 0.0)) - 1.0
		draw_line(c + Vector2(gx, -hl), c + Vector2(gx, hl), gcol, 1.0); draw_line(c + Vector2(-hl, gx), c + Vector2(hl, gx), gcol, 1.0)
	draw_line(c, c + Vector2(0, -R).rotated(sweep), Color(0.5, 1, 0.6, 0.5), 2.0)
	var k := R / rng; var psi := float(s.psi); var cs := cos(psi); var sn := sin(psi)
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
	# маршрут пунктиром, точки IAF (25 км) и FAF (12 км) до ВПП назначения
	var dd := b - a
	if dd.length() > 1.0:
		var u := dd.normalized(); var n := int(minf(dd.length(), 3000.0) / 14.0)
		for i in range(n):
			var p0 := a + u * (i * 14.0); var p1 := p0 + u * 8.0
			if p0.distance_to(c) < R - 3.0 and p1.distance_to(c) < R - 3.0: draw_line(p0, p1, Color(0.55, 0.9, 1, 0.95), 2.5)
		for fx in [[25000.0, "IAF", Color(0.75, 0.5, 1)], [12000.0, "FAF", Color(0.45, 1, 0.9)]]:
			var fp := b - u * (float(fx[0]) * k)
			if fp.distance_to(c) < R - 12.0:
				draw_rect(Rect2(fp - Vector2(7, 7), Vector2(14, 14)), Color(0.4, 1, 0.5, 0.35)); draw_rect(Rect2(fp - Vector2(7, 7), Vector2(14, 14)), Color(0.4, 1, 0.5), false, 2.0)
				_t(fp + Vector2(10, 2), str(fx[1]), 14, fx[2])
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
	# запасные аэродромы: значок, код и расстояние (серые — недоступны)
	for al in s.get("alts", []):
		var ap_ := _rp(c, k, float(al[0]), float(al[1]), px, pz, cs, sn)
		var oc := Color(0.4, 0.9, 1) if int(al[3]) == 1 else Color(0.55, 0.6, 0.65)
		var cl := ap_
		var inside := (ap_ - c).length() < R - 10.0
		if not inside: cl = c + (ap_ - c).normalized() * (R - 10.0)
		draw_arc(cl, 6, 0, TAU, 14, oc, 2.0); draw_line(cl - Vector2(4, 0), cl + Vector2(4, 0), oc, 1.5); draw_line(cl - Vector2(0, 4), cl + Vector2(0, 4), oc, 1.5)
		_t(cl + Vector2(9, 4), str(al[2]) + ("" if inside else " ▸"), 12, oc)
	# север: метка «С» на кольце
	var na := -deg_to_rad(float(s.hdg))
	_t(c + Vector2(0, -(R - 14)).rotated(na) + Vector2(-5, 5), "С", 15, Color(1, 0.5, 0.3))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -17), c + Vector2(11, 14), c + Vector2(0, 8), c + Vector2(-11, 14)]), Color.WHITE)
	_t(c + Vector2(-R * 0.12, R * 0.8), "%d км" % (rng / 1000.0), 14 if R > 80 else 11, Color(0.7, 1, 0.8))
	var tb := _rp(c, 1.0, float(s.D), 0.0, px, pz, cs, sn)
	var ang := rad_to_deg(atan2(tb.x - c.x, -(tb.y - c.y)))
	if absf(ang) > 2.0: _t(r.position + Vector2(R * 0.5, 26), "%s %d°" % ["ВПРАВО" if ang > 0 else "ВЛЕВО", int(absf(ang))], 20 if R > 80 else 11, Color(1, 0.75, 0.3))

func _rp(c: Vector2, k: float, tx: float, tz: float, px: float, pz: float, cs: float, sn: float) -> Vector2:
	var dx := tx - px; var dz := tz - pz
	return c + Vector2(-dx * sn + dz * cs, -(dx * cs + dz * sn)) * k

func cycle_range():
	var rs := [10000.0, 20000.0, 40000.0, 80000.0, 160000.0]
	rng = rs[(rs.find(rng) + 1) % 5]
