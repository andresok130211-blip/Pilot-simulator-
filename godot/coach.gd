extends CanvasLayer
# Подсказчик обучающего полёта: пошагово говорит, что делать и куда нажать (пульсирующее кольцо вокруг нужной кнопки).
var hud: Node
var main: Node
var panel: PanelContainer
var title: Label
var body: Label
var ring: Control
var key := ""
var target := ""
var tt := 0.0
const ORDER := ["board", "start", "push", "brake1", "taxi", "taxi2", "hold", "brake2", "thr", "roll", "rot", "gear", "climb", "ap", "cruise", "appr", "appr2", "final", "flare", "brk", "taxi3", "done"]

func setup(m: Node, h: Node) -> void:
	main = m; hud = h; layer = 8
	panel = PanelContainer.new(); panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.03, 0.07, 0.14, 0.86); sb.set_corner_radius_all(14); sb.border_color = Color(1, 0.8, 0.2, 0.9); sb.set_border_width_all(2)
	sb.content_margin_left = 16; sb.content_margin_right = 16; sb.content_margin_top = 8; sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new(); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; panel.add_child(v)
	title = Label.new(); title.add_theme_font_size_override("font_size", 16); title.add_theme_color_override("font_color", Color(1, 0.82, 0.3)); v.add_child(title)
	body = Label.new(); body.add_theme_font_size_override("font_size", 21); body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; body.custom_minimum_size = Vector2(760, 0); v.add_child(body)
	panel.position = Vector2(266, 74); add_child(panel)
	ring = Control.new(); ring.set_anchors_preset(Control.PRESET_FULL_RECT); ring.mouse_filter = Control.MOUSE_FILTER_IGNORE; ring.draw.connect(_draw_ring); add_child(ring)

func _phase(s: Dictionary, board: float) -> Array:
	var c: Dictionary = s.c; var t: Dictionary = s.tut
	var eng_on: bool = float(s.eng[0]) > 0.5 or float(s.eng[1]) > 0.5
	var v := float(s.v); var gnd: bool = bool(s.onGround); var air: bool = bool(s.air)
	if board > 0.0: return ["board", "Идёт посадка пассажиров, загрузка багажа и заправка. Подождите или нажмите ПРОПУСТИТЬ.", "skipboard"]
	if bool(s.done): return ["done", "Полёт завершён. Дальше — экран с итогами.", ""]
	if gnd and not air and not bool(t.td):
		if not eng_on: return ["start", "Самолёт стоит у гейта с выключенными двигателями. Нажмите «ЗАПУСК ДВИГАТЕЛЕЙ» — оба двигателя запустятся и выйдут на малый газ.", "start"]
		if int(s.push) == 1: return ["push", "Буксировщик выталкивает самолёт со стоянки (pushback). Ничего не трогайте — ждите, пока он отъедет.", ""]
		if not bool(t.lined):
			if bool(c.brake) and v < 1.0: return ["brake1", "Двигатели работают, самолёт на стояночном тормозе. Отпустите тормоз: кнопка «ТОРМОЗ» (зелёная — тормоз включён).", "brake"]
			if not bool(c.taxiAuto) and v < 2.0: return ["taxi", "Выруливаем на полосу. Проще всего нажать «АВТО РУЛ» — самолёт сам поедет по рулёжным дорожкам. Вручную: газ 15–30% и поворот ползунком внизу или штурвалом.", "taxi"]
			return ["taxi2", "Руление к полосе по жёлтой линии. Остановитесь перед полосой и дождитесь разрешения диспетчера на взлёт.", ""]
		if not bool(t.clr): return ["hold", "Вы на полосе. Ждите разрешения диспетчера на взлёт (оно придёт в окне радио).", ""]
		if bool(c.brake): return ["brake2", "Разрешение получено. Отпустите «ТОРМОЗ» — и сразу полный газ.", "brake"]
		if float(c.thr) < 0.9: return ["thr", "Полный газ: потяните оба рычага ДВ1 и ДВ2 вверх до упора (если «СВЯЗАНЫ» — они двигаются вместе).", ""]
		if float(s.ias) < float(s.vr) - 3.0: return ["roll", "Разгон по полосе. Держите курс. Скорость отрыва VR = %d км/ч — следите по прибору скорости." % int(float(s.vr) * 3.6), ""]
		return ["rot", "Скорость VR! Плавно потяните штурвал на себя — тангаж 10–12°, самолёт оторвётся.", ""]
	if bool(t.td) or (gnd and air):
		if v > 24.0: return ["brk", "Касание! Уберите газ, нажмите «ТОРМОЗ»; можно включить «РЕВЕРС» — он тормозит двигателями.", "brake"]
		if not bool(c.taxiAuto): return ["taxi3", "Съезжаем с полосы. Нажмите «АВТО РУЛ» — самолёт сам доедет до гейта. Когда встанем, полёт закончится.", "taxi"]
		return ["taxi3", "Автоматическое руление к гейту. Ждите остановки.", ""]
	var dist := float(s.dist); var h := float(s.h)
	if bool(c.gear) and h > 25.0 and float(s.vs) > 0.0 and dist > 50000.0: return ["gear", "Взлетели! Шасси больше не нужны — нажмите «ШАССИ» (помощник сделает это и сам). Закрылки тоже уберутся.", "gear"]
	var far: bool = dist > float(t.tod) + 20000.0
	if far:
		if not bool(c.apOn): return ["ap", "Включите автопилот: кнопки «+/−» у надписи ВЫС справа задают высоту, автопилот держит её и ведёт по маршруту.", "ap_altu"]
		return ["cruise", "Крейсерский полёт на автопилоте. Чтобы не ждать, нажимайте «×1» — ускорение времени (до ×120). Перед посадкой оно само ограничится.", "warp"]
	if dist > 12000.0:
		if not bool(c.appr): return ["appr", "Подходим к аэродрому назначения. Нажмите «ПОСАДКА» — автопилот снизится и выведет самолёт на глиссаду.", "appr"]
		return ["appr2", "Заход на посадку. Шасси и закрылки выпускает помощник. На заходе можно ×2/×4, на последней прямой — только ×1.", ""]
	return ["final", "Прямая перед полосой. На высоте ≈12 м уберите газ и слегка потяните штурвал на себя — выравнивание, затем касание.", ""]

func tick(s: Dictionary, board: float) -> void:
	if s.is_empty() or not s.has("tut"): return
	var ph := _phase(s, board)
	if str(ph[0]) != key: key = str(ph[0]); tt = 0.0
	target = str(ph[2])
	body.text = str(ph[1])
	title.text = "ОБУЧЕНИЕ · этап %d из %d" % [ORDER.find(key) + 1, ORDER.size()]
	if hud.hint: hud.hint.visible = false
	panel.visible = not hud.paused

func _target_rect() -> Rect2:
	if target == "": return Rect2()
	var b: Control = null
	if target == "start": b = hud.get_node_or_null("start")
	elif target == "skipboard": b = hud.get_node_or_null("board_skip")
	else:
		if hud.cockpit and hud.btn.has("k_" + target) and (hud.btn["k_" + target] as Control).is_visible_in_tree(): b = hud.btn["k_" + target]
		elif hud.btn.has(target): b = hud.btn[target]
	if b == null or not b.is_visible_in_tree(): return Rect2()
	return b.get_global_rect()

func _process(dt: float) -> void:
	tt += dt; ring.queue_redraw()

func _draw_ring() -> void:
	var r := _target_rect()
	if r.size.x <= 0.0 or hud.paused: return
	var ctr := r.get_center(); var k := 0.5 + 0.5 * sin(tt * 6.0)
	var rad := maxf(r.size.x, r.size.y) * 0.5 + 8.0 + 6.0 * k
	ring.draw_arc(ctr, rad, 0.0, TAU, 48, Color(1, 0.85, 0.2, 0.9), 4.0)
	ring.draw_arc(ctr, rad + 9.0, 0.0, TAU, 48, Color(1, 0.85, 0.2, 0.35 * (1.0 - k)), 3.0)
