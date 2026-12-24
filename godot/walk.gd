extends CanvasLayer
# Внешний осмотр: ходим по небольшой площадке вокруг самолёта, осматриваем узлы, находим неисправности.
signal finished(found: Array)
var GS := -2.3
const EYE := 1.7
const SPEED := 4.5
# неисправность из game_preflight -> [узел, что видно снаружи]
const DEF_MAP := {
	"нестабильна работа автопилота": ["tail", "Люфт в приводе руля высоты — автопилот будет вести себя нестабильно."],
	"замечание по генератору №2": ["eng2", "Подтёки масла у генератора правого двигателя."],
	"след утечки гидравлики": ["lg", "Пятно гидрожидкости под левой основной стойкой."],
	"сомнительные датчики воздушных данных": ["nose", "Трубка Пито загрязнена — воздушные данные под сомнением."],
	"сбои индикации": ["rw", "Разбит аэронавигационный огонь на правом крыле — проблемы с электрикой."],
}
var world: Node3D
var spots: Array = []
var defects: Array = []
var reveal_all := false
var root3: Node3D
var pos := Vector2(-9.0, -26.0)
var yaw := 0.0
var inspection_yaw := 0.0
# [build] Проверка Android-сборки после исправления объявления угла осмотра.
var pitch := 0.0
var half := Vector2(26.0, 40.0)
var obst: Array = []
var st_id := -1
var st_org := Vector2.ZERO
var st_v := Vector2.ZERO
var look_id := -1
var ui: Control
var lb_top: Label
var lb_msg: Label
var b_insp: Button
var b_done: Button
var pad: Control
var msg_t := 0.0
var cur := -1
var turn_to := -999.0
var saved_cam := [1.0, 600000.0]
var hid: Array = []
var rects: Array = []   # прямоугольные препятствия (x, z, ширина, глубина)
var fus_r := 3.0
var t_walk := 0.0
var fx_spark: Array = []   # мигающие искры у повреждённого огня
# режим обучения: осмотр по порядку, с пояснениями и стрелкой к нужной точке
var tut := false
var order: Array = ["nose", "ng", "door", "eng1", "lg", "lw", "tail", "rw", "rg", "eng2"]
var step := 0
var lb_guide: Label
var hint: Label
const TUT_TXT := {
	"nose": "Идите к носу самолёта (стрелка вверху экрана показывает направление). Здесь проверяют обтекатель радара и трубки Пито: по ним приборы считают скорость. Подойдите к метке и нажмите «ОСМОТРЕТЬ» справа внизу.",
	"ng": "Теперь носовая стойка шасси — она поворачивает самолёт при рулении. Осмотрите шины, амортизатор и убедитесь, что стояночные чеки сняты.",
	"door": "Передняя дверь и грузовой люк с левой стороны. Проверьте, что люки закрыты и индикаторы зелёные — иначе нельзя ехать на взлёт.",
	"eng1": "Левый двигатель. Смотрим лопатки вентилятора, нет ли подтёков масла и топлива, закрыты ли створки капота.",
	"lg": "Левая основная стойка шасси: амортизатор, шины, нет ли пятен гидрожидкости под стойкой.",
	"lw": "Левое крыло: закрылки, аэронавигационные огни и обшивка без вмятин.",
	"tail": "Идём вдоль фюзеляжа к хвосту: руль направления и стабилизатор не должны иметь люфта.",
	"rw": "Правое крыло — всё то же, что и слева: закрылки, огни, обшивка.",
	"rg": "Правая основная стойка шасси: амортизатор, шины, течи.",
	"eng2": "Правый двигатель — последний узел. Осмотрите его так же, как левый, и осмотр окончен.",
}

func _lbl(size: int, p: Vector2) -> Label:
	var l := Label.new(); l.position = p; l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE); l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95)); l.add_theme_constant_override("outline_size", 7)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; ui.add_child(l); return l

func _btn(text: String, r: Rect2, col: Color) -> Button:
	var b := Button.new(); b.text = text; b.position = r.position; b.size = r.size; b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_font_size_override("font_size", 24)
	var sb := StyleBoxFlat.new(); sb.bg_color = col; sb.set_corner_radius_all(14); sb.border_color = Color(1, 1, 1, 0.4); sb.set_border_width_all(2)
	for n in ["normal", "hover", "pressed", "disabled"]: b.add_theme_stylebox_override(n, sb)
	ui.add_child(b); return b

func start(w: Node3D, defs: Array, all := false, tutorial := false):
	world = w; defects = defs; reveal_all = all; tut = tutorial
	if OS.get_cmdline_user_args().has("--wkdef"): defects = DEF_MAP.keys()   # тест: показать все неисправности
	GS = w.gnd
	w.cam_mode = 0; w.ckp.set_active(false)
	w.cam.make_current()
	layer = 6
	var L: float = w.board_L
	# Размещаем площадку внешнего осмотра у ангара действующего аэропорта,
	# а не в мировом нуле вдали от аэродрома.
	var inspection_anchor := Vector3.ZERO
	inspection_yaw = 0.0
	if not world.airports.is_empty():
		var inspection_airport: Dictionary = world.airports[0]
		var airport_node: Node3D = inspection_airport.node
		var airport_len := float(inspection_airport.get("len", 2800.0))
		var terminal_offset := 73.0 if airport_len >= 3600.0 else -27.0
		inspection_anchor = airport_node.to_global(Vector3(airport_len * 0.26, 0.0, 330.0 + terminal_offset))
		inspection_yaw = airport_node.global_rotation.y
	world.terrain.visible = true
	for cn in world.cloud_nodes: cn.visible = true
	for a in world.airports: a.node.visible = true
	hid.clear()
	for n in [world.geo, world.bld]:   # дома и дороги от прошлых рейсов не должны висеть в небе
		if n is Node3D: hid.append(n)
		else:
			for ch in n.get_children(): if ch is Node3D: hid.append(ch)
	for n in hid: n.visible = false
	# Во время осмотра не запускаем посадку пассажиров и наземное обслуживание.
	# board_tick обновляет десятки объектов каждый кадр и вызывал сильный фриз
	# именно в момент перехода из меню на слабых Android-устройствах.
	world.board_tick(false, 0.0)
	world.plane.global_position = inspection_anchor
	world.plane.global_rotation = Vector3(0.0, inspection_yaw, 0.0)
	world.plane.visible = true
	if world.gear: world.gear.visible = true; world.gear.scale = Vector3.ONE
	saved_cam = [world.cam.near, world.cam.far]; world.cam.near = 0.15; world.cam.far = 3000.0
	half = Vector2(L * 0.48 + 9.0, minf(L * 0.5 + 16.0, 45.0))
	pos = Vector2(3.0, -L * 0.5 - 12.0); yaw = PI - 0.25
	for a in OS.get_cmdline_user_args():   # тест: --wkpos=x,z,yawград
		if a.begins_with("--wkpos="): var q := a.substr(8).split(","); pos = Vector2(float(q[0]), float(q[1])); yaw = deg_to_rad(float(q[2]))
	_build_site(L)
	root3.global_position = inspection_anchor
	# Площадка и камера должны совпадать с фактической ориентацией GLB,
	# включая MODEL_YAW конкретной модели, а не только с курсом аэропорта.
	var aircraft_model := world.plane.get_child(0) as Node3D
	root3.global_rotation = aircraft_model.global_rotation
	var ws := L * 0.46
	var defs_: Array = [
		["nose", "Носовая часть", 0.0, -L * 0.5 - 1.5, "Обтекатель целый, трубки Пито чистые."],
		["eng1", "Левый двигатель", -5.7, -L * 0.08, "Лопатки целы, течей нет, створки закрыты."],
		["eng2", "Правый двигатель", 5.7, -L * 0.08, "Лопатки целы, течей нет, генератор в порядке."],
		["lg", "Левая основная стойка", -L * 0.068, L * 0.04, "Амортизатор в норме, шины целы, течей нет."],
		["rg", "Правая основная стойка", L * 0.068, L * 0.04, "Амортизатор в норме, шины целы, течей нет."],
		["lw", "Левое крыло", -ws, L * 0.10, "Закрылки и огни целы, обшивка без повреждений."],
		["rw", "Правое крыло", ws, L * 0.10, "Закрылки и огни целы, обшивка без повреждений."],
		["ng", "Носовая стойка", 0.0, -L * 0.34, "Шины в норме, амортизатор не течёт, чека сняты."],
		["door", "Передняя дверь и грузовой люк", -2.8, -L * 0.28, "Уплотнители целы, люк закрыт, индикаторы зелёные."],
		["tail", "Хвостовое оперение", 0.0, L * 0.47, "Руль направления и стабилизатор без люфта."]]
	for d in defs_:
		var s := {"id": d[0], "name": d[1], "p": Vector2(float(d[2]), float(d[3])), "ok": d[4], "bad": "", "df": "", "st": 0}
		for t in defects:
			var m: Array = DEF_MAP.get(str(t), [])
			if m.size() > 0 and m[0] == s.id: s.bad = m[1]; s.df = str(t)
		var lb := Label3D.new(); lb.text = "?"; lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lb.fixed_size = true; lb.pixel_size = 0.0016; lb.font_size = 64
		lb.no_depth_test = true; lb.outline_size = 14; lb.modulate = Color(1, 0.85, 0.2); lb.position = Vector3(s.p.x, GS + 2.6, s.p.y); root3.add_child(lb)
		s["mk"] = lb; spots.append(s)
	# Не сканируем всю геометрию GLB, если в рейсе нет неисправностей.
	if not defects.is_empty(): _defect_fx(L)
	fus_r = clampf(L * 0.075, 2.2, 3.6) + 0.5
	var zd := -L * 0.30; var bdd := 50.0 + zd
	var wsg := L * 0.46
	rects = [Rect2(-10.2, -50.0, 3.4, bdd), Rect2(-8.6, zd - 1.4, 6.2, 2.8),            # телетрап: неподвижная часть и тоннель у двери
		Rect2(fus_r, -L * 0.06, wsg - fus_r, L * 0.19), Rect2(-wsg, -L * 0.06, wsg - fus_r, L * 0.19),   # крылья
		Rect2(-L * 0.17, L * 0.41, L * 0.34, L * 0.09), Rect2(-1.0, L * 0.3, 2.0, L * 0.2)]   # стабилизатор и киль
	obst = [[Vector2(-3.5, -L * 0.5 - 7.0), 0.6], [Vector2(9.5, -L * 0.06), 0.6], [Vector2(17.0, -L * 0.03), 3.4], [Vector2(10.5, L * 0.12), 2.3], [Vector2(5.2, L * 0.12), 1.4], [Vector2(-9.5, L * 0.30), 3.0], [Vector2(-16.0, -L * 0.5 - 16.0), 2.8],   # машины
		[Vector2(-5.7, -L * 0.08), 1.9], [Vector2(5.7, -L * 0.08), 1.9], [Vector2(-L * 0.068, L * 0.04), 1.4], [Vector2(L * 0.068, L * 0.04), 1.4], [Vector2(0, -L * 0.5 + 1.0), 2.4]]
	ui = Control.new(); ui.set_anchors_preset(Control.PRESET_FULL_RECT); ui.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(ui)
	pad = Control.new(); pad.set_anchors_preset(Control.PRESET_FULL_RECT); pad.mouse_filter = Control.MOUSE_FILTER_IGNORE; pad.draw.connect(_draw_pad); ui.add_child(pad)
	lb_top = _lbl(24, Vector2(24, 14))
	hint = _lbl(18, Vector2(24, 52)); hint.text = "Левый палец — идти, правый — смотреть. Подойдите к метке «?» и осмотрите узел."
	lb_msg = _lbl(24, Vector2(260, 130)); lb_msg.custom_minimum_size = Vector2(760, 0); lb_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; lb_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_insp = _btn("ОСМОТРЕТЬ", Rect2(880, 510, 380, 80), Color(0.13, 0.5, 0.9)); b_insp.visible = false
	b_insp.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_insp.offset_left = -400.0; b_insp.offset_top = -100.0; b_insp.offset_right = -20.0; b_insp.offset_bottom = -20.0
	b_insp.pressed.connect(_inspect)
	b_done = _btn("ЗАКОНЧИТЬ ОСМОТР ›", Rect2(960, 14, 300, 58), Color(0.12, 0.2, 0.34))
	b_done.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b_done.offset_left = -320.0; b_done.offset_top = 14.0; b_done.offset_right = -20.0; b_done.offset_bottom = 72.0
	b_done.pressed.connect(_finish)
	if tut:
		hint.text = "Левый палец — идти, правый — смотреть."
		lb_guide = _lbl(22, Vector2(24, 82)); lb_guide.custom_minimum_size = Vector2(880, 0); lb_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb_guide.add_theme_color_override("font_color", Color(1, 0.95, 0.6))
		b_done.text = "К ПОЛЁТУ ›"; b_done.visible = false; lb_msg.position = Vector2(260, 290)
	# Сразу выставляем камеру осмотра до первого кадра, чтобы не показать
	# старый ракурс из меню/предыдущего режима.
	world.cam.make_current()
	world.cam.rotation_order = EULER_ORDER_YXZ
	world.cam.global_position = root3.to_global(Vector3(pos.x, GS + EYE, pos.y))
	world.cam.global_rotation = Vector3(pitch, root3.global_rotation.y + yaw, 0.0)
	_refresh()

func _build_site(L: float) -> void:
	root3 = Node3D.new(); world.add_child(root3)
	var gr: MeshInstance3D = world._box(root3, Vector3(600, 0.1, 600), Color(1, 1, 1), Vector3(0, GS - 0.25, 0))
	gr.material_override = _tex_mat(world.mip_tex("res://assets/tex/grass.jpg"), Color(1, 1, 1), 0.12)
	world._box(root3, Vector3(half.x * 2.0 + 60.0, 0.1, half.y * 2.0 + 60.0), Color(0.3, 0.31, 0.33), Vector3(0, GS - 0.2, 0))   # бетонный перрон
	world._box(root3, Vector3(0.3, 0.02, half.y * 2.0), Color(0.95, 0.8, 0.1), Vector3(0, GS + 0.02, 0))
	for sx in [-1.0, 1.0]:   # ограждение площадки
		world._box(root3, Vector3(0.15, 1.0, half.y * 2.0 + 4.0), Color(0.9, 0.35, 0.1), Vector3(sx * (half.x + 2.0), GS + 0.5, 0))
	for sz in [-1.0, 1.0]:
		if sz < 0.0:   # у терминала ограждение с проходом под телетрап
			world._box(root3, Vector3(half.x - 8.0, 1.0, 0.15), Color(0.9, 0.35, 0.1), Vector3(-half.x * 0.5 - 4.0 - 4.0, GS + 0.5, -half.y - 2.0))
			world._box(root3, Vector3(half.x - 6.0, 1.0, 0.15), Color(0.9, 0.35, 0.1), Vector3(half.x * 0.5 + 3.0, GS + 0.5, -half.y - 2.0))
		else: world._box(root3, Vector3(half.x * 2.0 + 4.0, 1.0, 0.15), Color(0.9, 0.35, 0.1), Vector3(0, GS + 0.5, half.y + 2.0))
	for p in [Vector3(-3, 0, -L * 0.5 - 4), Vector3(3, 0, -L * 0.5 - 4), Vector3(-9, 0, -L * 0.5 - 1), Vector3(9, 0, -L * 0.5 - 1)]:   # конусы
		world._cyl(root3, 0.25, 0.7, Color(1, 0.45, 0.1), Vector3(p.x, GS + 0.35, p.z))
	for sx in [-1.0, 1.0]:   # колодки
		world._box(root3, Vector3(0.3, 0.25, 0.8), Color(0.9, 0.8, 0.1), Vector3(sx * L * 0.068, GS + 0.12, L * 0.04 - 1.3))
	world._box(root3, Vector3(2.2, 2.4, 5.0), Color(0.9, 0.9, 0.92), Vector3(-half.x + 4.0, GS + 1.2, L * 0.3))   # топливозаправщик
	world._box(root3, Vector3(1.6, 1.2, 1.2), Color(0.95, 0.75, 0.1), Vector3(-9.0, GS + 0.6, -L * 0.3))        # наземное питание

func _tex_mat(t: Texture2D, c: Color, k: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_texture = t; m.albedo_color = c; m.uv1_triplanar = true; m.uv1_scale = Vector3(k, k, k); m.roughness = 0.95
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; return m

func _draw_pad() -> void:
	if tut and step < order.size():
		var tp := Vector2.ZERO
		for q in spots: if q.id == order[step]: tp = q.p
		var d: Vector2 = tp - pos
		var rel := wrapf(atan2(-d.x, -d.y) - yaw, -PI, PI)
		var ctr := Vector2(1120, 190)
		var dir := Vector2(-sin(rel), -cos(rel))
		var tip := ctr + dir * 46.0; var base := ctr - dir * 30.0; var sd := Vector2(-dir.y, dir.x) * 26.0
		pad.draw_colored_polygon(PackedVector2Array([tip, base + sd, base - sd]), Color(1, 0.85, 0.2, 0.92))
		pad.draw_string(ThemeDB.fallback_font, ctr + Vector2(-50, 84), "%d м" % int(d.length()), HORIZONTAL_ALIGNMENT_CENTER, 100, 22, Color(1, 1, 1))
	var c := Vector2(150, 500)
	pad.draw_arc(c, 70.0, 0.0, TAU, 40, Color(1, 1, 1, 0.35), 3.0)
	pad.draw_circle(c + st_v * 55.0, 28.0, Color(1, 1, 1, 0.5))

func _refresh() -> void:
	var n := 0
	for s in spots: if s.st > 0: n += 1
	lb_top.text = "Внешний осмотр — осмотрено %d из %d" % [n, spots.size()]
	for s in spots:
		var lb: Label3D = s.mk
		lb.text = "?" if s.st == 0 else ("OK" if s.st == 1 else "!")
		lb.modulate = Color(1, 0.85, 0.2) if s.st == 0 else (Color(0.4, 1, 0.5) if s.st == 1 else Color(1, 0.3, 0.25))
	if tut and lb_guide:
		if step < order.size():
			lb_guide.text = "Шаг %d из %d. %s" % [step + 1, order.size(), TUT_TXT[order[step]]]
		else:
			lb_guide.text = "Осмотр окончен — самолёт исправен. Нажмите «К ПОЛЁТУ» справа вверху: дальше посадка пассажиров, запуск двигателей и руление."
		b_done.visible = step >= order.size()

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var idx: int = e.index
		if e.pressed:
			if e.position.x < 520.0 and e.position.y > 230.0 and st_id < 0: st_id = idx; st_org = e.position; pad.queue_redraw()
			elif look_id < 0: look_id = idx
		else:
			if idx == st_id: st_id = -1; st_v = Vector2.ZERO; pad.queue_redraw()
			if idx == look_id: look_id = -1
	elif e is InputEventScreenDrag:
		var idx2: int = e.index
		if idx2 == st_id: st_v = ((e.position - st_org) / 70.0).limit_length(1.0); pad.queue_redraw()
		elif idx2 == look_id:
			yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.005, -1.0, 1.0); turn_to = -999.0

func _inspect() -> void:
	if cur < 0: return
	var s: Dictionary = spots[cur]
	if tut and step < order.size() and s.id != order[step]:
		var nm := ""
		for q in spots: if q.id == order[step]: nm = q.name
		lb_msg.text = "По плану сейчас: %s" % nm; lb_msg.add_theme_color_override("font_color", Color(1, 0.9, 0.5)); msg_t = 3.0; return
	if tut and step < order.size(): step += 1
	s.st = 2 if s.bad != "" else 1
	lb_msg.text = "%s\n%s" % [s.name, s.bad if s.bad != "" else s.ok]
	lb_msg.add_theme_color_override("font_color", Color(1, 0.5, 0.4) if s.bad != "" else Color(0.6, 1, 0.65)); msg_t = 5.0
	var d: Vector2 = s.p - pos; turn_to = atan2(-d.x, -d.y)
	_refresh()

# неисправности видны прямо на самолёте: лужи под стойкой и двигателем, красные бирки, сломанный огонь с искрами
func _fmat(col: Color, glossy := false, emit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 0.12 if glossy else 0.85
	if glossy: m.metallic_specular = 1.0
	if emit: m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = 3.0; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _puddle(p: Vector3, r: float, col: Color) -> void:
	for q in [[Vector2.ZERO, 1.0], [Vector2(0.9, 0.5), 0.45], [Vector2(-0.7, 0.8), 0.35], [Vector2(0.3, -0.9), 0.3]]:
		var c := CylinderMesh.new(); c.top_radius = r * float(q[1]); c.bottom_radius = c.top_radius; c.height = 0.015; c.radial_segments = 20
		var mi := MeshInstance3D.new(); mi.mesh = c; mi.material_override = _fmat(col, true)
		mi.position = p + Vector3((q[0] as Vector2).x * r, 0.0, (q[0] as Vector2).y * r); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root3.add_child(mi)

func _tag(p: Vector3, col: Color, w := 0.28, h := 0.7) -> void:
	var b := BoxMesh.new(); b.size = Vector3(w, h, 0.03)
	var mi := MeshInstance3D.new(); mi.mesh = b; mi.material_override = _fmat(col, false, true); mi.position = p; mi.rotation_degrees.z = 8.0; root3.add_child(mi)
	var st := MeshInstance3D.new(); var bs := BoxMesh.new(); bs.size = Vector3(w * 0.55, 0.1, 0.035); st.mesh = bs; st.material_override = _fmat(Color(1, 1, 1)); st.position = Vector3(0, h * 0.18, 0); mi.add_child(st)

func _cone(p: Vector3) -> void:
	var c := CylinderMesh.new(); c.top_radius = 0.04; c.bottom_radius = 0.22; c.height = 0.6
	var mi := MeshInstance3D.new(); mi.mesh = c; mi.material_override = _fmat(Color(1, 0.4, 0.05)); mi.position = p + Vector3(0, 0.3, 0); root3.add_child(mi)

func _defect_fx(L: float) -> void:
	var inst := world.plane.get_child(0) as Node3D
	var vs: PackedVector3Array = world._model_pts(inst)
	var sp: Dictionary = world._light_spots(inst, L)
	var z0 := 1e9; var z1 := -1e9
	for v in vs: z0 = minf(z0, v.z); z1 = maxf(z1, v.z)
	for s in spots:
		if s.df == "": continue
		var p: Vector2 = s.p
		match str(s.id):
			"eng2", "eng1":
				_puddle(Vector3(p.x, GS + 0.02, p.y + 0.6), 1.2, Color(0.03, 0.025, 0.02))   # масло
				_cone(Vector3(p.x + 1.9, GS, p.y + 0.6))
			"lg", "rg":
				_puddle(Vector3(p.x, GS + 0.02, p.y), 1.1, Color(0.75, 0.12, 0.15))   # гидрожидкость
				_cone(Vector3(p.x - 1.2, GS, p.y + 1.3))
			"nose":
				var nz := 1e9; var ny := 0.0
				for v in vs: if absf(v.x) < 0.6 and v.z < nz: nz = v.z; ny = v.y
				_tag(Vector3(0.0, ny - 0.45, nz - 0.1), Color(1, 0.1, 0.08))   # красная бирка на трубке Пито
				_cone(Vector3(1.0, GS, nz - 1.2))
			"tail":
				for sd in [-1.0, 1.0]:
					var mx := 0.0; var my := 0.0; var mz := 0.0
					for v in vs: if v.z > z0 + L * 0.8 and sd * v.x > mx: mx = sd * v.x; my = v.y; mz = v.z
					_tag(Vector3(sd * (mx + 0.05), my - 0.4, mz), Color(1, 0.1, 0.08), 0.3, 0.9)
				_cone(Vector3(-2.2, GS, z1 + 1.3)); _cone(Vector3(2.2, GS, z1 + 1.3))
			"rw", "lw":
				var tp: Vector3 = sp.tipR if str(s.id) == "rw" else sp.tipL
				var dm := SphereMesh.new(); dm.radius = 0.16; dm.height = 0.32
				var bk := MeshInstance3D.new(); bk.mesh = dm; bk.material_override = _fmat(Color(0.05, 0.05, 0.05)); bk.position = tp; root3.add_child(bk)
				var sk := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.09; sm.height = 0.18
				sk.mesh = sm; sk.material_override = _fmat(Color(1, 0.65, 0.1), false, true); sk.position = tp + Vector3(0, 0.12, 0.05); root3.add_child(sk); fx_spark.append(sk)
				_cone(Vector3(tp.x + (1.4 if tp.x > 0 else -1.4), GS, tp.z))

func _finish() -> void:
	var found: Array = []
	for s in spots:
		if s.df != "" and (s.st == 2 or reveal_all): found.append(s.df)
	world.terrain.visible = true
	for cn in world.cloud_nodes: cn.visible = true
	for n in hid: if is_instance_valid(n): n.visible = true
	world.board_tick(false, 0.0)
	world.cam.near = saved_cam[0]; world.cam.far = saved_cam[1]
	root3.queue_free(); queue_free()
	finished.emit(found)

func _process(dt: float) -> void:
	var f := Vector2(-sin(yaw), -cos(yaw)); var r := Vector2(cos(yaw), -sin(yaw))
	var kd := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_down", "ui_up"))
	var v := st_v + Vector2(kd.x, -kd.y)
	pos += (r * v.x + f * -v.y) * SPEED * dt
	pos.x = clampf(pos.x, -half.x, half.x); pos.y = clampf(pos.y, -half.y, half.y)
	var L: float = world.board_L
	t_walk += dt
	for sk in fx_spark: (sk as Node3D).visible = int(t_walk * 9.0) % 3 != 0
	if absf(pos.y) < L * 0.5 - 0.5 and absf(pos.x) < fus_r: pos.x = fus_r * signf(pos.x if pos.x != 0.0 else -1.0)
	for o in obst:
		var d: Vector2 = pos - o[0]
		var rr: float = float(o[1]) + 0.5
		if d.length() < rr: pos = o[0] + (d.normalized() if d.length() > 0.01 else Vector2(1, 0)) * rr
	for rc in rects:   # сквозь крыло, хвост и телетрап не пройти
		var rr2 := (rc as Rect2).grow(0.5)
		if rr2.has_point(pos):
			var dl: float = pos.x - rr2.position.x; var dr: float = rr2.end.x - pos.x; var dt_: float = pos.y - rr2.position.y; var db: float = rr2.end.y - pos.y
			var m := minf(minf(dl, dr), minf(dt_, db))
			if m == dl: pos.x = rr2.position.x
			elif m == dr: pos.x = rr2.end.x
			elif m == dt_: pos.y = rr2.position.y
			else: pos.y = rr2.end.y
	if turn_to > -900.0:
		yaw = lerp_angle(yaw, turn_to, minf(1.0, dt * 4.0)); pitch = lerpf(pitch, 0.0, minf(1.0, dt * 4.0))
	var cam: Camera3D = world.cam
	cam.rotation_order = EULER_ORDER_YXZ
	cam.global_position = root3.to_global(Vector3(pos.x, GS + EYE + sin(Time.get_ticks_msec() * 0.009) * 0.03 * st_v.length(), pos.y))
	cam.global_rotation = Vector3(pitch, root3.global_rotation.y + yaw, 0.0)
	cur = -1; var best := 9.0
	for i in range(spots.size()):
		var dd: float = (spots[i].p - pos).length()
		if dd < best: best = dd; cur = i
		spots[i].mk.visible = dd < 26.0 and (not tut or (step < order.size() and spots[i].id == order[step]) or spots[i].st > 0)
	b_insp.visible = cur >= 0
	if tut: pad.queue_redraw()
	if cur >= 0: b_insp.text = "ОСМОТРЕТЬ: " + str(spots[cur].name)
	msg_t -= dt
	world._blink_tick()
	lb_msg.visible = msg_t > 0.0
