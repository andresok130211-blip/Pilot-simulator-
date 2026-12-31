extends CanvasLayer
# New Year menu visual pass
# [build] Validate and package the corrected festive menu.
# Меню карьеры: главная, выбор рейса, ангар, тренажёр, рекорды, настройки, итоги рейса.
signal start_flight(to: String, drill: String)
signal walk_request
signal view_plane(id: String)
signal replay_request
signal prefetch_request
signal poi_request
signal city_request
signal tutorial_request
var pf_status: Callable
var profile: Array = []
var has_replay := false
var walk_found: Array = []
var walked := false
var root: Control
var body: VBoxContainer
var sel_to := ""
var scr := "hub"
var rep_lbl: Label
var shb_ref: Array = []
var pre = {}
var pf_i = {}
var services_back := "select"
var service_notice := ""
var sc: ScrollContainer
var t_id := -1
var t_org := Vector2.ZERO
var t_moved := false
var t_action_fired := false
var t_sc := 0
var hsc: ScrollContainer
var t_h0 := 0
var hg_i := -1
var hg_scroll := 0
var rec_mode := ""
var pause_settings_return := false
var external_screen_return := false
var external_screen_callback: Callable = Callable()
const UI := preload("res://ui.gd")

var menu_music_player: AudioStreamPlayer
var menu_music_playback: AudioStreamGeneratorPlayback
var menu_music_sample := 0
var menu_music_enabled := true
const MENU_MUSIC_RATE := 22050
const MENU_MUSIC_BAR_SECONDS := 3.2

var ui_locale := "ru"

func _tr(value: String) -> String:
	if ui_locale != "en": return value
	var words := {"Настройки":"Settings","Игра":"Game","Звук":"Sound","Среда":"Environment","Погода":"Weather","Графика":"Graphics","Данные":"Data","Камера и язык":"Camera & Language","Язык интерфейса":"Interface language","Русский":"Russian","Английский":"English","Настройки камеры":"Camera settings","Влево / вправо":"Left / Right","Вверх / вниз":"Up / Down","Ближе / дальше":"Forward / Back","Сбросить положение камеры":"Reset camera position","Изменения сохраняются на этом устройстве.":"Changes are saved on this device.","ПОЛЁТЫ":"FLIGHTS","АНГАР":"HANGAR","КАРЬЕРА":"CAREER","НАСТРОЙКИ":"SETTINGS","ВЫХОД":"EXIT","Начать полёт":"Start flight","Выбрать самолёт":"Select aircraft","Выбор рейса":"Flight selection","Аэропорт вылета":"Departure airport","Аэропорт назначения":"Destination airport","Продолжить":"Continue","Назад":"Back","Купить":"Buy","Свободный полёт":"Free flight","Обучение":"Training","Школа пилотов":"Pilot school","Рекорды":"Records","Отзывы":"Feedback","Сохранить":"Save","Сбросить":"Reset","Громкость":"Volume","Пилотирование":"Flight controls","Картинка":"Visuals","Полёт":"Flight","Сезон":"Season","Время суток":"Time of day","Сложность и помощь автоматики":"Difficulty and assists","Шаг перемещения — 5 см. Настройка сохраняется на устройстве.":"Movement step: 5 cm. Saved on this device.","Смещение: X %.2f м · Y %.2f м · Z %.2f м":"Offset: X %.2f m · Y %.2f m · Z %.2f m"}
	return str(words.get(value, value))

func _save_locale(code: String) -> void:
	ui_locale = code
	TranslationServer.set_locale(code)
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "locale", code)
	cfg.save("user://language.cfg")
	_render()

func _camera_nudge(axis: String, amount: float) -> void:
	if world_ref == null or not is_instance_valid(world_ref) or world_ref.ckp == null: return
	world_ref.ckp.adjust_view(axis, amount)
	var cfg := ConfigFile.new()
	cfg.set_value("camera", "offset", world_ref.ckp.view_offset)
	cfg.save("user://camera.cfg")

func _ready():
	layer = 5
	var lang_cfg := ConfigFile.new()
	if lang_cfg.load("user://language.cfg") == OK:
		ui_locale = str(lang_cfg.get_value("ui", "locale", "ru"))
	TranslationServer.set_locale(ui_locale)
	var audio_cfg := ConfigFile.new()
	if audio_cfg.load("user://menu_audio.cfg") == OK:
		menu_music_enabled = bool(audio_cfg.get_value("menu", "enabled", true))
	_create_menu_music()

func _create_menu_music() -> void:
	if menu_music_player != null and is_instance_valid(menu_music_player): return
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = MENU_MUSIC_RATE
	generator.buffer_length = 1.5
	menu_music_player = AudioStreamPlayer.new()
	menu_music_player.name = "MenuAmbientMusic"
	menu_music_player.stream = generator
	menu_music_player.volume_db = -23.0
	add_child(menu_music_player)

func _start_menu_music() -> void:
	_create_menu_music()
	if not menu_music_enabled: return
	if not menu_music_player.playing:
		menu_music_sample = 0
		menu_music_player.play()
		menu_music_playback = menu_music_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _stop_menu_music() -> void:
	if menu_music_player != null and is_instance_valid(menu_music_player):
		menu_music_player.stop()
	menu_music_playback = null

func _set_menu_music_enabled(enabled: bool) -> void:
	menu_music_enabled = enabled
	var cfg := ConfigFile.new()
	cfg.set_value("menu", "enabled", enabled)
	cfg.save("user://menu_audio.cfg")
	if enabled: _start_menu_music()
	else: _stop_menu_music()
	if scr == "hub": _render()

func _fill_menu_music() -> void:
	if not menu_music_enabled or menu_music_playback == null or not menu_music_player.playing: return
	var available := menu_music_playback.get_frames_available()
	if available <= 0: return
	var frames := mini(available, 1024)
	var buffer := PackedVector2Array()
	buffer.resize(frames)
	# Полностью оригинальная инструментальная тема: мягкий авиационный ambient,
	# без семплов и мелодических цитат существующих песен.
	var chord_roots: Array[float] = [130.81, 110.00, 174.61, 196.00]
	var fifths: Array[float] = [196.00, 164.81, 261.63, 293.66]
	for i in range(frames):
		var t := float(menu_music_sample) / float(MENU_MUSIC_RATE)
		var phrase := fposmod(t, 38.4)
		var chord := int(floor(phrase / 9.6)) % chord_roots.size()
		var root_hz: float = chord_roots[chord]
		var fifth_hz: float = fifths[chord]
		var slow_breath := 0.78 + 0.22 * sin(TAU * t / 11.5)
		var pad_a := sin(TAU * root_hz * t) * 0.38
		var pad_b := sin(TAU * root_hz * 2.003 * t) * 0.16
		var pad_c := sin(TAU * fifth_hz * t) * 0.20
		var air := sin(TAU * root_hz * 3.01 * t + sin(TAU * t / 7.0) * 0.18) * 0.045
		var bass := sin(TAU * (root_hz * 0.5) * t) * 0.16
		var fade_in := minf(1.0, float(menu_music_sample) / float(MENU_MUSIC_RATE * 2))
		var sample := clampf((pad_a + pad_b + pad_c + air + bass) * 0.105 * slow_breath * fade_in, -0.35, 0.35)
		buffer[i] = Vector2(sample, sample)
		menu_music_sample += 1
	menu_music_playback.push_buffer(buffer)

func _animate_menu_item(control: Control, delay := 0.0, rise := 18.0) -> void:
	if control == null or root == null: return
	var target := control.position
	control.position.y += rise
	control.modulate.a = 0.0
	var tween := root.create_tween()
	tween.set_parallel(true)
	tween.tween_property(control, "position", target, 0.42).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "modulate:a", 1.0, 0.34).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func open(screen := "hub"):
	_start_menu_music()
	scr = screen
	if ":" in screen:
		var pr := screen.split(":"); scr = pr[0]; story_id = int(pr[1])
	if scr == "resulttest":
		show_result({"title": "Миссия выполнена", "kind": "ok", "stars": 4, "sink": 1.8, "reason": "", "drill": false, "revenue": 0, "fuelCost": 0, "ops": 0, "fee": 0, "repair": 0, "net": 3200000, "xp": 64, "fuelUsed": 5000, "crewInc": 0, "evLog": [{"title": "Пожар в салоне", "outcome": "ok"}], "rankUp": "", "extra": "", "money": 3200000, "dmg": [],
			"story": {"id": 22, "title": "Дым в салоне", "ok": true, "first": true, "pay": 3200000, "xp": 64, "next": 23, "goals": [{"t": "Посадка на аэродроме назначения", "ok": true}, {"t": "Объявить аварийную ситуацию диспетчеру по радио", "ok": true, "bonus": true}, {"t": "Правильно отработать отказ по чек-листу", "ok": false, "bonus": true}], "text": "Огнеборцы залили очаг в багажнике за минуту после остановки. Никто не пострадал."}})
		return
	_render()

func open_pause_settings() -> void:
	pause_settings_return = true
	open("settings")

func open_external_screen(screen: String, return_callback: Callable) -> void:
	external_screen_return = true
	external_screen_callback = return_callback
	open(screen)

func close():
	_stop_menu_music()
	if root: root.queue_free(); root = null
	external_screen_return = false
	external_screen_callback = Callable()

func show_start_error(message: String) -> void:
	if root == null or not is_instance_valid(root):
		open("hub")
	var note := Label.new()
	note.text = message
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 22)
	note.add_theme_color_override("font_color", Color(1.0, 0.78, 0.68))
	note.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.02, 0.95))
	note.add_theme_constant_override("outline_size", 5)
	note.position = Vector2(40, _vs().y - 100)
	note.size = Vector2(_vs().x - 80, 76)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(note)

# ---------- каркас ----------
func _frame_back(back: String) -> void:
	if pause_settings_return:
		pause_settings_return = false
		close()
		var game = get_parent()
		if game != null and game.get("hud") != null: game.hud.set_pause(true)
	elif external_screen_return and back == "hub":
		var callback := external_screen_callback
		external_screen_return = false
		external_screen_callback = Callable()
		close()
		if callback.is_valid(): callback.call()
	else:
		rec_mode = ""
		scr = back
		_render()

func _frame(title: String, back := "", nav := "") -> VBoxContainer:
	if external_screen_return: nav = ""
	var h = Sim.g("game_hub")
	_scene(0.9)
	var vs := _vs()
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 14)
	if back != "":
		var bk := _btn("‹ Назад", func(): _frame_back(back), 22); bk.custom_minimum_size = Vector2(140, 54); top.add_child(bk)
	var t := Label.new(); t.text = _tr(title); t.add_theme_font_size_override("font_size", 36); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; top.add_child(t)
	_at(top, Vector2(24, 14), Vector2(vs.x - 500, 56))
	_topbar(h)
	sc = ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_at(sc, Vector2(24, 84), Vector2(vs.x - 48, vs.y - 84 - (116 if nav != "" else 16)))
	body = VBoxContainer.new(); body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation", 10); sc.add_child(body)
	if nav != "": _nav(nav)
	return body

var _th: Theme
func _theme() -> Theme:
	if _th: return _th
	_th = Theme.new()
	var mk := func(c: Color, br: Color) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new(); sb.bg_color = c; sb.set_corner_radius_all(14)
		sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 10; sb.content_margin_bottom = 10
		sb.border_color = br; sb.set_border_width_all(2); sb.shadow_color = Color(0, 0, 0, 0.3); sb.shadow_size = 6; return sb
	_th.set_stylebox("normal", "Button", mk.call(Color(0.07, 0.14, 0.27, 0.8), Color(0.5, 0.65, 0.9, 0.35)))
	_th.set_stylebox("hover", "Button", mk.call(Color(0.1, 0.2, 0.37, 0.88), Color(0.6, 0.75, 1.0, 0.5)))
	_th.set_stylebox("pressed", "Button", mk.call(Color(0.16, 0.34, 0.66, 0.92), Color(0.8, 0.9, 1.0, 0.7)))
	_th.set_stylebox("disabled", "Button", mk.call(Color(0.07, 0.12, 0.22, 0.55), Color(0.4, 0.5, 0.7, 0.2)))
	_th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	_th.set_stylebox("panel", "PanelContainer", UI.glass(Color(0.04, 0.09, 0.18, 0.66), 16))
	_th.set_stylebox("normal", "LineEdit", mk.call(Color(0.03, 0.07, 0.15, 0.85), Color(0.5, 0.65, 0.9, 0.5)))
	_th.set_color("font_color", "Button", Color(0.93, 0.96, 1.0))
	_th.set_color("font_pressed_color", "Button", Color.WHITE)
	_th.set_color("font_disabled_color", "Button", Color(0.7, 0.78, 0.9, 0.5))
	return _th

func _btn(text: String, cb: Callable, fs := 24) -> Button:
	var b := Button.new(); b.text = _tr(text); b.add_theme_font_size_override("font_size", fs); b.custom_minimum_size = Vector2(0, 58)
	b.mouse_filter = Control.MOUSE_FILTER_PASS; b.pressed.connect(cb); return b

func _lbl(text: String, fs := 22, col := Color(0.88, 0.93, 1.0)) -> Label:
	var l := Label.new(); l.text = _tr(text); l.add_theme_font_size_override("font_size", fs); l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return l

func _row() -> HBoxContainer:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); h.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return h

func _render():
	match scr:
		"hub": _hub()
		"select": _select()
		"hangar": _hangar()
		"routemap": _routemap()
		"more": _more()
		"drill": _drill()
		"school": _school()
		"story": _story()
		"story_m": _story_m()
		"pre": _pre()
		"services": _services()
		"records": _records()
		"settings": _settings()
		"feedback": _feedback()
		"credits": _credits()
		_: _hub()

# ---------- главная ----------
var upd_url := ""
var upd_num := 0
var festive_flakes: Array[Dictionary] = []
var upd_cb: Callable = func(): return "Не удалось"
func _vs() -> Vector2:
	return get_viewport().get_visible_rect().size

func _scene(dim := 0.7, shift := 0.0) -> Control:
	festive_flakes.clear()
	# Внешние экраны открываются поверх 3D-хаба, не заменяя сцену отдельным фоном.
	if root: root.queue_free()
	sc = null; hsc = null; sliders = []; sl_cur = null; sl_id = -1
	root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(root); root.theme = _theme()
	var vs := _vs()
	var on_hub := scr == "hub"
	var base := ColorRect.new()
	base.color = Color(0.015, 0.035, 0.065, 0.52) if external_screen_return else Color(0.02, 0.05, 0.12)
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(base)
	if not external_screen_return:
		var pic := TextureRect.new()
		pic.texture = load("res://assets/ui/menu/bg.jpg" if on_hub else "res://assets/ui/menu_bg.jpg")
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		root.add_child(pic)
		UI.cover(pic, vs, Vector2(1280, 720))
		pic.position.x += shift
		if on_hub:
			pic.position.y = (vs.y - pic.size.y) * 0.45
		else:
			root.add_child(UI.side_shade(dim))
			root.add_child(UI.shade(vs.y, 0.0, 0.55))
	_fix.call_deferred()
	return root

func _at(c: Control, pos: Vector2, sz: Vector2) -> Control:
	c.position = pos; c.size = sz; c.custom_minimum_size = sz; root.add_child(c); return c

func _pill(parent: Control, text: String, col := Color(1, 0.82, 0.25)) -> void:
	var l := Label.new(); l.text = text; l.add_theme_font_size_override("font_size", 24); l.add_theme_color_override("font_color", col); parent.add_child(l)

func _topbar(h) -> void:
	var vs := _vs()
	var pn := PanelContainer.new(); pn.add_theme_stylebox_override("panel", UI.glass(Color(0.04, 0.09, 0.18, 0.7), 18))
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 18); pn.add_child(hb)
	_pill(hb, "★ %d" % int(h.xp)); _pill(hb, str(h.moneyText), Color(1, 0.9, 0.5))
	root.add_child(pn); pn.position = Vector2(vs.x - 470, 14); pn.size = Vector2(290, 52)

func _tile(glyph: String, text: String, cb: Callable, gfs := 38, lfs := 19) -> Button:
	var b := Button.new(); b.text = ""; b.mouse_filter = Control.MOUSE_FILTER_PASS; b.pressed.connect(cb)
	var st := UI.glass(Color(0.06, 0.12, 0.24, 0.72), 18); b.add_theme_stylebox_override("normal", st); b.add_theme_stylebox_override("hover", st); b.add_theme_stylebox_override("pressed", UI.glass(Color(0.2, 0.4, 0.75, 0.85), 18))
	var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_FULL_RECT); v.alignment = BoxContainer.ALIGNMENT_CENTER; v.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(v)
	var g := Label.new(); g.text = glyph; g.add_theme_font_size_override("font_size", gfs); g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; g.add_theme_color_override("font_color", Color(0.85, 0.93, 1.0)); g.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(g)
	var l := Label.new(); l.text = text; l.add_theme_font_size_override("font_size", lfs); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(l)
	return b

func _gold_btn(text: String, cb: Callable, fs := 32) -> Button:
	var b := Button.new(); b.text = text; b.add_theme_font_size_override("font_size", fs); b.mouse_filter = Control.MOUSE_FILTER_PASS; b.pressed.connect(cb)
	var g := UI.gold(); for n in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(n, g)
	b.add_theme_stylebox_override("disabled", UI.glass(Color(0.3, 0.32, 0.38, 0.85), 18))
	b.add_theme_color_override("font_color", Color(0.1, 0.07, 0.0)); b.add_theme_color_override("font_pressed_color", Color(0.1, 0.07, 0.0)); b.add_theme_color_override("font_disabled_color", Color(0.75, 0.78, 0.84))
	return b

# Главное меню по макету: координаты заданы в точках картинки 1344×756 и масштабируются целиком.
const HUB_ART := "res://assets/ui/menu/"
const HUB_DESIGN := Vector2(1344, 756)

func _art(parent: Control, file: String, r: Rect2, alpha := 1.0) -> TextureRect:
	var t := TextureRect.new(); t.texture = load(HUB_ART + file + ".png")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = r.position; t.size = r.size; t.modulate.a = alpha; t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t); return t

func _cap(parent: Control, file: String, r: Rect2) -> void:
	var t := _art(parent, file, r); t.stretch_mode = TextureRect.STRETCH_SCALE

func _txt(parent: Control, text: String, pos: Vector2, fs: int, col: Color, bold := 0.0) -> Label:
	var l := Label.new(); l.text = text; l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.08, 0.65))
	l.add_theme_constant_override("shadow_offset_x", 1); l.add_theme_constant_override("shadow_offset_y", 2)
	if bold > 0.0:
		var f := FontVariation.new(); f.base_font = ThemeDB.fallback_font; f.variation_embolden = bold
		l.add_theme_font_override("font", f)
	l.position = pos; l.mouse_filter = Control.MOUSE_FILTER_IGNORE; parent.add_child(l); return l

func _text_w(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x

# Кнопка с «морозной» подложкой; подложка нарисована вдвое крупнее и растягивается по краям.
func _frost(parent: Control, file: String, r: Rect2, cb: Callable = Callable()) -> Control:
	var b: Control
	if cb.is_valid():
		var btn := Button.new(); btn.pressed.connect(cb); btn.mouse_filter = Control.MOUSE_FILTER_PASS
		for n in ["normal", "hover", "pressed", "focus", "disabled"]: btn.add_theme_stylebox_override(n, StyleBoxEmpty.new())
		b = btn
	else:
		b = Control.new(); b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.position = r.position; b.size = r.size; parent.add_child(b)
	var n := NinePatchRect.new(); n.texture = load(HUB_ART + file + ".png")
	n.patch_margin_left = 56; n.patch_margin_right = 56; n.patch_margin_top = 56; n.patch_margin_bottom = 56
	n.position = Vector2(-8, -8); n.size = (r.size + Vector2(16, 16)) * 2.0; n.scale = Vector2(0.5, 0.5)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(n)
	return b

func _snowfall(vs: Vector2) -> void:
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var tex: Texture2D = load(HUB_ART + "dot.png")
	for i in range(34):
		var flake := TextureRect.new(); flake.texture = tex; flake.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flake.size = Vector2.ONE * rng.randf_range(3.0, 8.0); flake.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flake.modulate = Color(0.92, 0.96, 1.0, rng.randf_range(0.3, 0.75))
		flake.position = Vector2(rng.randf_range(0.0, vs.x), rng.randf_range(0.0, vs.y))
		root.add_child(flake)
		festive_flakes.append({"node": flake, "speed": rng.randf_range(16.0, 34.0), "drift": rng.randf_range(-8.0, 8.0)})

func _hub():
	var h = Sim.g("game_hub")
	_scene()
	var vs := _vs()
	_snowfall(vs)
	var k := minf(vs.x / HUB_DESIGN.x, vs.y / HUB_DESIGN.y)
	var st := Control.new(); st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st.scale = Vector2(k, k); st.size = vs / k; root.add_child(st)
	var W := st.size.x
	var H := st.size.y
	var white := Color(0.95, 0.97, 1.0)
	var gold := Color(1.0, 0.85, 0.46)

	# Приветствие и краткая статистика.
	var card := Control.new(); card.mouse_filter = Control.MOUSE_FILTER_IGNORE; st.add_child(card)
	var title_text := "HAPPY NEW YEAR, PILOT!" if ui_locale == "en" else "С НОВЫМ ГОДОМ, ПИЛОТ!"
	var stats := "%s · %s (%s) · Рейсов: %d · Посадок: %d" % [h.rank.name, h.city, h.loc, int(h.flights), int(h.landings)]
	var back := _frost(card, "btn_card", Rect2(44, 35, 406, 72))
	var t1 := _txt(card, title_text, Vector2(98, 42), 21, gold, 0.8)
	var t2 := _txt(card, stats, Vector2(65, 76), 16, white)
	var cw := maxf(406.0, _text_w(t2) + 44.0)
	back.size.x = cw; (back.get_child(0) as NinePatchRect).size.x = (cw + 16.0) * 2.0
	_art(card, "i_flake", Rect2(68, 47, 22, 22))
	_art(card, "i_flake", Rect2(106 + _text_w(t1), 47, 22, 22))
	_art(card, "hat", Rect2(22, 14, 62, 56))
	_animate_menu_item(card, 0.02, 10.0)

	# Логотип.
	var logo := _art(st, "logo", Rect2(W * 0.5 - 132.0, 14, 264, 118))
	_animate_menu_item(logo, 0.0, 8.0)

	# Правый верхний угол: музыка, очки, деньги, настройки, подарок.
	var gift := _frost(st, "btn_pill", Rect2(W - 86, 36, 44, 44), func(): scr = "more"; _render())
	_art(gift, "i_gift", Rect2(7, 6, 30, 30))
	var gear := _frost(st, "btn_pill", Rect2(W - 142, 36, 44, 44), func(): scr = "settings"; _render())
	_art(gear, "i_gear", Rect2(8, 8, 28, 28))
	var money := _txt(st, str(h.moneyText), Vector2.ZERO, 21, white, 0.6)
	var mw := maxf(120.0, _text_w(money) + 32.0)
	var money_x := W - 156.0 - mw
	_frost(st, "btn_pill", Rect2(money_x, 36, mw, 44))
	money.position = Vector2(money_x + (mw - _text_w(money)) * 0.5, 43); st.move_child(money, -1)
	var xp := _txt(st, "%d" % int(h.xp), Vector2.ZERO, 21, white, 0.6)
	var xw := maxf(88.0, _text_w(xp) + 58.0)
	var xp_x := money_x - 14.0 - xw
	_frost(st, "btn_pill", Rect2(xp_x, 36, xw, 44))
	_art(st, "i_star", Rect2(xp_x + 12, 45, 26, 26))
	xp.position = Vector2(xp_x + 44, 43); st.move_child(xp, -1)
	var music := _frost(st, "btn_pill", Rect2(xp_x - 58.0, 36, 44, 44), func(): _set_menu_music_enabled(not menu_music_enabled))
	_art(music, "i_music", Rect2(9, 8, 28, 28), 1.0 if menu_music_enabled else 0.35)

	# Две главные кнопки.
	var di = Sim.g("game_daily_info")
	var start := _frost(st, "btn_gold", Rect2(42, 173, 538, 107), func(): scr = "select"; _render())
	_cap(start, "cap_wide", Rect2(8, -8, 522, 24))
	_art(start, "i_flake", Rect2(8, 74, 30, 30), 0.55)
	_art(start, "i_flake", Rect2(496, 56, 36, 36), 0.7)
	_art(start, "i_plane", Rect2(22, 20, 66, 66))
	var head := _txt(start, "НАЧАТЬ ПОЛЁТ", Vector2(98, 16), 36, Color(1.0, 0.98, 0.92), 0.9)
	_art(start, "i_chevron", Rect2(108 + _text_w(head), 27, 26, 26))
	_txt(start, "Испытание дня · %s" % ("Лучшая посадка %.2f м/с" % float(di.best) if di.best != null else "Ещё не пройдено"), Vector2(99, 66), 17, Color(1.0, 0.93, 0.76))
	_animate_menu_item(start, 0.12, 22.0)
	# Доступ к городу текущего аэропорта — третья в левой колонке, самолёт не закрывает.
	var city_card := _frost(st, "btn_green", Rect2(42, 416, 538, 96), func(): city_request.emit())
	_cap(city_card, "cap_wide", Rect2(8, -8, 522, 24))
	_art(city_card, "i_people", Rect2(24, 18, 60, 60))
	_txt(city_card, "ГОРОД У АЭРОПОРТА", Vector2(100, 14), 28, Color(1.0, 0.98, 0.92), 0.8)
	_txt(city_card, "Прогулки · кафе · магазины · гостиница", Vector2(101, 55), 17, Color(0.9, 0.96, 1.0))
	_animate_menu_item(city_card, 0.22, 22.0)

	var sl = Sim.g("story_list")
	var story := _frost(st, "btn_red", Rect2(42, 300, 538, 96), func(): story_sc = -1; scr = "story"; _render())
	_cap(story, "cap_wide", Rect2(8, -8, 522, 24))
	_art(story, "i_star", Rect2(24, 18, 62, 62))
	_txt(story, "СЮЖЕТ · %d из %d" % [int(sl.done), int(sl.count)], Vector2(98, 14), 29, Color(1.0, 0.95, 0.88), 0.9)
	_txt(story, "Сюжетные миссии и испытания с наградами", Vector2(99, 56), 17, Color(1.0, 0.86, 0.78))
	_art(story, "bow", Rect2(486, -22, 80, 80))
	_animate_menu_item(story, 0.18, 22.0)

	if upd_url != "":
		var ub := _frost(st, "btn_blue", Rect2(42, 524, 538, 44), func(): pass) as Button
		var ul := _txt(ub, "Обновление · сборка %d — скачать" % upd_num, Vector2(20, 9), 18, white, 0.6)
		ub.pressed.connect(func(): ul.text = str(upd_cb.call()))

	# Нижние восемь кнопок: два ряда по четыре.
	var items := [["i_plane", "ВЫБОР САМОЛЁТА", "hangar"], ["i_map", "МАРШРУТЫ", "select"], ["i_fuel", "ОБСЛУЖИВАНИЕ", "services"], ["i_school", "ОБУЧЕНИЕ", "school"], ["i_clock", "ИСТОРИЯ ПОЛЁТОВ", "hist"], ["i_mail", "ОТЗЫВЫ", "feedback"], ["i_people", "АВТОРЫ", "credits"], ["i_dots", "ЕЩЁ", "more"]]
	var gap := 14.0
	var tw := (W - 84.0 - gap * 3.0) / 4.0
	for i in range(items.size()):
		var it: Array = items[i]
		var sc_to: String = it[2]
		var pos := Vector2(42.0 + float(i % 4) * (tw + gap), H - 173.0 + float(int(i / 4)) * 76.0)
		var tile := _frost(st, "btn_blue", Rect2(pos, Vector2(tw, 62)), func():
			if sc_to == "hist": rec_mode = sc_to; scr = "records"
			elif sc_to == "services": services_back = "hub"; service_notice = ""; scr = "services"
			else: scr = sc_to
			_render())
		_cap(tile, "cap_small", Rect2(6, -8, tw - 12.0, 22))
		_art(tile, "i_flake", Rect2(tw - 34.0, 6, 26, 26), 0.6)
		_art(tile, str(it[0]), Rect2(20, 12, 38, 38))
		_txt(tile, str(it[1]), Vector2(70, 17), 19, white, 0.7)
		_animate_menu_item(tile, 0.24 + float(i) * 0.04, 14.0)

	_txt(st, "Andresok Games", Vector2(43, H - 28.0), 15, Color(0.85, 0.92, 1.0))
	var ver := _txt(st, "Pilot Simulator v%s" % str(ProjectSettings.get_setting("application/config/version", "1.0")), Vector2.ZERO, 15, Color(0.85, 0.92, 1.0))
	ver.position = Vector2(W - 42.0 - _text_w(ver), H - 28.0)

func _more():
	var h = Sim.g("game_hub")
	var b := _frame("Ещё", "hub")
	var r := _row(); b.add_child(r)
	for it in [["Тренажёр ЧП", "drill"], ["Настройки", "settings"]]:
		var sc_to: String = it[1]
		var bb := _btn(str(it[0]), func(): scr = sc_to; _render(), 24); bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(bb)
	b.add_child(_lbl("Рейсов: %d · Посадок: %d · Пассажиров: %d · Репутация: %d · Усталость: %d%%" % [int(h.flights), int(h.landings), int(h.pax), int(h.rep), int(h.fatigue)], 22))
	if int(h.fatigue) >= 25:
		b.add_child(_btn("Отдых (−усталость) — 40 000 ₽", func(): Sim.g("game_rest"); Sim.persist(); _render()))

# ---------- выбор рейса ----------
func _card(title: String, sub: String, big: String, small: String, selected: bool, cb: Callable) -> Button:
	var b := Button.new(); b.mouse_filter = Control.MOUSE_FILTER_PASS; b.custom_minimum_size = Vector2(0, 84); b.pressed.connect(cb); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UI.glass(Color(0.07, 0.14, 0.27, 0.82) if not selected else Color(0.2, 0.2, 0.08, 0.86), 16, Color(1, 0.8, 0.2, 0.95) if selected else Color(0.6, 0.75, 1.0, 0.3))
	if selected: sb.set_border_width_all(3)
	for n in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(n, sb)
	var hb := HBoxContainer.new(); hb.set_anchors_preset(Control.PRESET_FULL_RECT); hb.offset_left = 18; hb.offset_right = -18; hb.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(hb)
	var l := VBoxContainer.new(); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.alignment = BoxContainer.ALIGNMENT_CENTER; l.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(l)
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", 28); t.mouse_filter = Control.MOUSE_FILTER_IGNORE; l.add_child(t)
	var s2 := Label.new(); s2.text = sub; s2.add_theme_font_size_override("font_size", 18); s2.add_theme_color_override("font_color", Color(0.7, 0.8, 0.95)); s2.mouse_filter = Control.MOUSE_FILTER_IGNORE; l.add_child(s2)
	var r := VBoxContainer.new(); r.alignment = BoxContainer.ALIGNMENT_CENTER; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(r)
	var b1 := Label.new(); b1.text = big; b1.add_theme_font_size_override("font_size", 28); b1.add_theme_color_override("font_color", Color(1, 0.88, 0.4)); b1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; b1.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.add_child(b1)
	var b2 := Label.new(); b2.text = small; b2.add_theme_font_size_override("font_size", 17); b2.add_theme_color_override("font_color", Color(0.7, 0.8, 0.95)); b2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; b2.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.add_child(b2)
	return b

var transfers := false
var route_plan: Array = []
var sel_chain: Array = []
func _hav(a: Dictionary, b: Dictionary) -> float:
	var la1 := deg_to_rad(float(a.lat)); var la2 := deg_to_rad(float(b.lat)); var dl := deg_to_rad(float(b.lon) - float(a.lon))
	return 6371.0 * acos(clampf(sin(la1) * sin(la2) + cos(la1) * cos(la2) * cos(dl), -1.0, 1.0))
func _apd(id: String) -> Dictionary:
	for a in Sim.data.airports: if str(a.id) == id: return a
	return {}
func _leg_ok(a: String, b: String) -> bool:
	return bool(Sim.g("game_leg_ok", "%s,%s" % [JSON.stringify(a), JSON.stringify(b)]))
func _save_plan() -> void:
	Sim.g("game_opt", "\"routePlan\",%s" % JSON.stringify(route_plan)); Sim.persist()

func apply_airport_plan(destination_id: String) -> bool:
	var hub: Dictionary = Sim.g("game_hub")
	var origin := str(hub.get("loc", ""))
	if destination_id == "" or origin == destination_id or not _leg_ok(origin, destination_id):
		return false
	route_plan = [destination_id]
	sel_chain = []
	sel_to = destination_id
	_save_plan()
	return true

func _select():
	var h = Sim.g("game_hub"); var c = Sim.g("game_contracts")
	route_plan = (h.opts.get("routePlan", []) as Array).duplicate()
	while not route_plan.is_empty() and str(route_plan[0]) == str(h.loc): route_plan.pop_front(); _save_plan()
	var b := _frame("Рейсы из %s" % h.city, "hub", "select")
	# Без выбранного рейса «ЛЕТЕТЬ» молча не работала: выбираем первый рейс из списка сами.
	if route_plan.is_empty() and sel_chain.is_empty() and not c.list.is_empty():
		var listed := false
		for it in c.list:
			if str(it.to) == sel_to: listed = true
		if not listed: sel_to = str(c.list[0].to)
	var target := ""
	if not route_plan.is_empty(): target = str(route_plan[0])
	elif not sel_chain.is_empty(): target = str(sel_chain[0])
	else: target = sel_to
	var top := _row(); b.add_child(top)
	var tb := _btn("Пересадки: " + ("с пересадками" if transfers else "без"), func(): transfers = not transfers; sel_chain = []; _render(), 21); tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(tb)
	var mb := _btn("Свой маршрут ✎", func(): scr = "routemap"; _render(), 21); mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(mb)
	var go := _gold_btn("ЛЕТЕТЬ ✈", func():
		if route_plan.is_empty() and not sel_chain.is_empty(): route_plan = sel_chain.duplicate(); _save_plan()
		sel_to = target; pre = Sim.g("game_preflight", JSON.stringify(target))
		if not (pre is Dictionary): pre = {}   # иначе кнопка «не нажимается»: экран восстановления покажет причину
		pf_i = {"f": 2, "fuel": int(pre.get("maxLoadFuel", pre.get("fuelCurrent", 0))), "c": 1, "flex": false, "deice": false, "ck": [false, false, false, false, false]}; walk_found = []; real_metar = ""; scr = "pre"; _render(), 28)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL; go.custom_minimum_size = Vector2(0, 62); go.disabled = target == ""; go.set_meta("touch_down_action", true); top.add_child(go)
	b.add_child(_btn("НАЗЕМНЫЕ СЛУЖБЫ И ЗАПРАВКА", func(): services_back = "select"; service_notice = ""; scr = "services"; _render(), 20))
	b.add_child(_lbl("%s: до %d пассажиров, дальность ≈ %d км, полоса от %d м. Топливо хранится в баках самолёта." % [c.plane, int(c.seats), int(c.range), int(c.minRwy)], 18, Color(0.7, 0.8, 0.95)))
	if not route_plan.is_empty():
		var chain := str(h.loc)
		for id in route_plan: chain += " → " + str(id)
		var rr := _row(); b.add_child(rr)
		var rl := _lbl("Ваш маршрут: %s" % chain, 22, Color(1, 0.88, 0.4)); rr.add_child(rl)
		rr.add_child(_btn("Сбросить", func(): route_plan = []; _save_plan(); _render(), 19))
	if c.list.is_empty() and route_plan.is_empty():
		b.add_child(_lbl("Для этого самолёта с аэродрома нет подходящих рейсов. Смените самолёт.", 22, Color(1, 0.7, 0.5)))
	if route_plan.is_empty():
		var direct := {}
		for it in c.list:
			var to_id: String = str(it.to); direct[to_id] = true
			b.add_child(_card("%s  (%s)" % [it.city, it.to], "%d км · ≈%d мин · %d пасс." % [int(it.km), int(it.eta), int(it.pax)], str(it.revenueText), "доход за рейс", it.to == sel_to and sel_chain.is_empty(), func(): sel_to = to_id; sel_chain = []; _render()))
		if transfers:
			var far: Array = []
			var here := _apd(str(h.loc))
			for a in Sim.data.airports:
				var xid := str(a.id)
				if xid == str(h.loc) or direct.has(xid): continue
				var best := ""; var bt := 1e9
				for it in c.list:
					var yid := str(it.to)
					var tot := float(it.km) + _hav(_apd(yid), a)
					if tot < bt and _leg_ok(yid, xid): bt = tot; best = yid
				if best != "": far.append([bt, xid, best, a])
			far.sort_custom(func(p, q): return p[0] < q[0])
			if far.size() > 0: b.add_child(_lbl("С пересадкой (перелёты по очереди, между ними можно отдохнуть):", 20, Color(0.75, 0.85, 1)))
			for fi in range(mini(far.size(), 16)):
				var fx: Array = far[fi]; var xid2: String = fx[1]; var yid2: String = fx[2]
				var sel: bool = sel_chain.size() == 2 and str(sel_chain[1]) == xid2
				b.add_child(_card("%s  (%s)" % [fx[3].city, xid2], "через %s · ≈%d км · 2 перелёта" % [yid2, int(fx[0])], "≈%d км" % int(fx[0]), "пересадка", sel, func(): sel_chain = [yid2, xid2]; sel_to = ""; _render()))

func _routemap():
	var h = Sim.g("game_hub")
	var vs := _vs()
	_scene(0.92)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 12)
	var bk := _btn("‹ Назад", func(): scr = "select"; _render(), 22); bk.custom_minimum_size = Vector2(140, 54); top.add_child(bk)
	var t := Label.new(); t.text = "Свой маршрут"; t.add_theme_font_size_override("font_size", 34); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; top.add_child(t)
	var osm := _btn("© OSM · ODbL", func(): OS.shell_open("https://www.openstreetmap.org/copyright"), 14)
	osm.custom_minimum_size = Vector2(128, 48); top.add_child(osm)
	_at(top, Vector2(24, 10), Vector2(vs.x - 48, 56))
	rmap = load("res://routemap.gd").new()
	var cur_plan: Array = (h.opts.get("routePlan", []) as Array).duplicate()
	rmap.position = Vector2(24, 72); rmap.size = Vector2(vs.x - 48, vs.y - 72 - 150)
	root.add_child(rmap)
	rmap.setup(Sim.data.airports, str(h.loc), _leg_ok, cur_plan)
	var info := _lbl("", 18, Color(1, 0.9, 0.5)); info.position = Vector2(30, vs.y - 150 + 2); info.size = Vector2(vs.x - 60, 36); root.add_child(info)
	var upd := func():
		var chain := str(h.loc)
		for id in rmap.plan: chain += " → " + str(id)
		info.text = ("%s  ·  %d км" % [chain, int(rmap.total_km())]) if not rmap.plan.is_empty() else "Коснитесь зелёного аэродрома или проведите по ним пальцем («Рисовать»). Дальность ≈ %d км" % int(Sim.g("game_contracts").range)
	rmap.changed.connect(upd); upd.call()
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8)
	var dm := _btn("Рисовать: " + ("вкл" if rmap.draw_mode else "выкл"), func(): pass, 19)
	dm.pressed.connect(func(): rmap.draw_mode = not rmap.draw_mode; dm.text = "Рисовать: " + ("вкл" if rmap.draw_mode else "выкл"))
	row.add_child(dm)
	row.add_child(_btn("＋", func(): rmap.zoom_by(1.4), 24)); row.add_child(_btn("－", func(): rmap.zoom_by(1.0 / 1.4), 24))
	row.add_child(_btn("Убрать последнюю", func(): rmap.undo(); upd.call(), 19)); row.add_child(_btn("Очистить", func(): rmap.clear_all(); upd.call(), 19))
	var ok := _gold_btn("ГОТОВО ✔", func():
		route_plan = rmap.plan.duplicate(); sel_chain = []; _save_plan(); scr = "select"; _render(), 24)
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(ok)
	for bb in row.get_children(): (bb as Button).custom_minimum_size = Vector2(60, 58)
	_at(row, Vector2(24, vs.y - 100), Vector2(vs.x - 48, 60))
	_fix.call_deferred()

var rmap: Control

# ---------- ангар ----------
func _nav(active: String) -> void:
	var vs := _vs()
	var bar := PanelContainer.new(); bar.add_theme_stylebox_override("panel", UI.glass(Color(0.03, 0.07, 0.14, 0.82), 20))
	_at(bar, Vector2(20, vs.y - 96), Vector2(vs.x - 40, 80))
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 6); hb.set_anchors_preset(Control.PRESET_FULL_RECT); bar.add_child(hb)
	for it in [["⌂", "Главная", "hub"], ["✈", "Ангар", "hangar"], ["➤", "Полёты", "select"], ["★", "Карьера", "records"], ["⚙", "Настройки", "settings"]]:
		var to: String = it[2]
		var t := _tile(str(it[0]), str(it[1]), func(): rec_mode = ""; scr = to; _render(), 24, 16)
		t.custom_minimum_size = Vector2(110, 68)
		var sel: bool = to == active
		var st := UI.glass(Color(0.99, 0.72, 0.1, 0.22) if sel else Color(0, 0, 0, 0), 14, Color(1, 0.8, 0.2, 0.9) if sel else Color(0, 0, 0, 0))
		t.add_theme_stylebox_override("normal", st); t.add_theme_stylebox_override("hover", st)
		hb.add_child(t)

func _hangar():
	var d = Sim.g("game_hangar")
	var h = Sim.g("game_hub")
	var vs := _vs()
	if hg_i < 0 or hg_i >= d.planes.size():
		hg_i = 0
		for i in range(d.planes.size()):
			if d.planes[i].cur: hg_i = i
	var p = d.planes[hg_i]
	if hsc: hg_scroll = hsc.scroll_horizontal
	_scene(0.8)
	var t := Label.new(); t.text = "Ангар"; t.add_theme_font_size_override("font_size", 46); t.position = Vector2(34, 8); root.add_child(t)
	var st := Label.new(); st.text = "Выберите самолёт для полёта"; st.add_theme_font_size_override("font_size", 20); st.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0)); st.position = Vector2(38, 66); root.add_child(st)
	_topbar(h)
	# крупно выбранный самолёт
	var nm := Label.new(); nm.text = str(p.name); nm.add_theme_font_override("font", UI.logo_font()); nm.add_theme_font_size_override("font_size", 50); nm.add_theme_color_override("font_outline_color", Color(0.05, 0.15, 0.4)); nm.add_theme_constant_override("outline_size", 6)
	nm.position = Vector2(vs.x - 660, 70); nm.size = Vector2(640, 48)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 38)
	root.add_child(nm)
	var ds := Label.new(); ds.text = str(p.desc); ds.add_theme_font_size_override("font_size", 19); ds.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0)); ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_at(ds, Vector2(38, 170), Vector2(700, 46))
	# три карточки
	var wear := float(p.wear) if (p.own or p.leased) else 0.0
	var cards := [["СОСТОЯНИЕ", "%d%%" % int(100.0 - wear), 1.0 - wear / 100.0, Color(0.3, 0.85, 0.4)], ["ДАЛЬНОСТЬ", "%s км" % _num(p.range), clampf(float(p.range) / 14000.0, 0.05, 1.0), Color(0.3, 0.6, 1.0)], ["ВМЕСТИМОСТЬ", "%d пасс." % int(p.seats), clampf(float(p.seats) / 400.0, 0.05, 1.0), Color(0.3, 0.6, 1.0)]]
	var cw := 196.0
	for i in range(3):
		var c: Array = cards[i]
		var pn := PanelContainer.new(); pn.add_theme_stylebox_override("panel", UI.glass(Color(0.04, 0.09, 0.18, 0.7), 16))
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 2); pn.add_child(v)
		var l1 := Label.new(); l1.text = str(c[0]); l1.add_theme_font_size_override("font_size", 16); l1.add_theme_color_override("font_color", Color(0.7, 0.8, 0.95)); v.add_child(l1)
		var l2 := Label.new(); l2.text = str(c[1]); l2.add_theme_font_size_override("font_size", 30); v.add_child(l2)
		var pb := ProgressBar.new(); pb.min_value = 0.0; pb.max_value = 1.0; pb.value = float(c[2]); pb.show_percentage = false; pb.custom_minimum_size = Vector2(0, 8)
		var fl := StyleBoxFlat.new(); fl.bg_color = c[3]; fl.set_corner_radius_all(4); pb.add_theme_stylebox_override("fill", fl)
		var bgs := StyleBoxFlat.new(); bgs.bg_color = Color(1, 1, 1, 0.15); bgs.set_corner_radius_all(4); pb.add_theme_stylebox_override("background", bgs); v.add_child(pb)
		_at(pn, Vector2(30.0 + i * (cw + 10.0), 222), Vector2(cw, 92))
	# действия
	var ar := HBoxContainer.new(); ar.add_theme_constant_override("separation", 8)
	var pid_v: String = str(p.id)
	if int(p.broken) > 0: ar.add_child(_btn("РЕМОНТ %s" % _rub(p.broken), func(): _repair(pid_v), 18))
	ar.add_child(_btn("◉ Осмотреть", func(): close(); view_plane.emit(pid_v), 18))
	if world_ref != null: ar.add_child(_btn("Ливрея: %s" % str(world_ref.LIVERIES[world_ref.liv_get(pid_v)][0]), func(): world_ref.liv_cycle(pid_v); _render(), 18))
	if (p.own or p.leased) and p.wear > 0: ar.add_child(_btn("ТО %s" % _rub(p.maint), func(): Sim.g("game_maint", JSON.stringify(pid_v)); Sim.persist(); _render(), 18))
	if not (p.own or p.leased):
		var ls := _btn("Аренда 5 рейсов %s" % _rub(p.lease), func(): Sim.g("game_lease", JSON.stringify(pid_v)); Sim.persist(); _render(), 18); ls.disabled = d.money < p.lease; ar.add_child(ls)
	ar.add_child(_btn("Экипажи %d/5 · %s" % [int(d.crews), _rub(d.crewCost)], func(): Sim.g("game_crew"); Sim.persist(); _render(), 18))
	ar.add_child(_btn("Второй пилот: %s" % ("вкл" if d.copilot else "выкл"), func(): Sim.g("game_copilot"); Sim.persist(); _render(), 18))
	for bb in ar.get_children(): (bb as Button).custom_minimum_size = Vector2(0, 46)
	_at(ar, Vector2(30, 324), Vector2(vs.x - 60, 46))
	_preview(p, vs)
	# карточки самолётов
	hsc = ScrollContainer.new(); hsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; hsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); hsc.add_child(row)
	for i in range(d.planes.size()):
		var q = d.planes[i]; var idx := i
		var cb := Button.new(); cb.mouse_filter = Control.MOUSE_FILTER_PASS; cb.custom_minimum_size = Vector2(206, 118); cb.pressed.connect(func(): hg_i = idx; _render())
		var sel := i == hg_i
		var sb := UI.glass(Color(0.06, 0.12, 0.24, 0.8), 16, Color(1, 0.8, 0.2, 0.95) if sel else Color(0.7, 0.8, 1.0, 0.25))
		if sel: sb.set_border_width_all(3)
		for n in ["normal", "hover", "pressed"]: cb.add_theme_stylebox_override(n, sb)
		var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_FULL_RECT); v.offset_left = 12; v.offset_top = 8; v.offset_right = -8; v.mouse_filter = Control.MOUSE_FILTER_IGNORE; cb.add_child(v)
		var a1 := Label.new(); a1.text = str(q.short); a1.add_theme_font_size_override("font_size", 26); a1.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(a1)
		var a2 := Label.new(); a2.add_theme_font_size_override("font_size", 17); a2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if q.own or q.leased:
			a2.text = ("● Готов" if q.wear < 60 else "● Нужно ТО") + ("  ✔" if q.cur else ""); a2.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5) if q.wear < 60 else Color(1, 0.8, 0.3))
			if int(q.broken) > 0: a2.text = "● ПОВРЕЖДЁН"; a2.add_theme_color_override("font_color", Color(1, 0.4, 0.3))
		else:
			a2.text = "🔒 " + _rub(q.price); a2.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
		v.add_child(a2)
		var a3 := Label.new(); a3.text = "%d мест · %s км" % [int(q.seats), _num(q.range)]; a3.add_theme_font_size_override("font_size", 16); a3.add_theme_color_override("font_color", Color(0.7, 0.8, 0.95)); a3.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(a3)
		row.add_child(cb)
	_at(hsc, Vector2(24, 380), Vector2(vs.x - 48, 124))
	var sv := hg_scroll; hsc.set_deferred("scroll_horizontal", sv)
	# нижняя панель: переходы и главная кнопка
	_nav("hangar")
	var act: Button
	if p.own or p.leased:
		act = _gold_btn("ВЫБРАН ✔" if p.cur else "ВЫБРАТЬ САМОЛЁТ", func(): Sim.g("game_set_plane", JSON.stringify(pid_v)); Sim.persist(); _render(), 26); act.disabled = p.cur
	else:
		act = _gold_btn("КУПИТЬ %s" % _rub(p.price), func(): Sim.g("game_buy", JSON.stringify(pid_v)); Sim.persist(); _render(), 24); act.disabled = d.money < p.price
	_at(act, Vector2(vs.x - 340, vs.y - 90), Vector2(310, 68))

var pv: Node3D
var world_ref: Node
func _preview(p, vs: Vector2) -> void:
	pv = null
	if world_ref == null: return
	var spc := SubViewportContainer.new(); spc.stretch = true; spc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var svp := SubViewport.new(); svp.own_world_3d = true; svp.transparent_bg = true; svp.size = Vector2i(640, 286); svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	spc.add_child(svp)
	_at(spc, Vector2(vs.x - 660, 124), Vector2(640, 286)); root.move_child(spc, 4)
	var env := Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR; env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.75, 0.8, 0.95); env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new(); we.environment = env; svp.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, -40, 0); sun.light_energy = 1.5; svp.add_child(sun)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-20, 140, 0); rim.light_energy = 0.7; svp.add_child(rim)
	pv = Node3D.new(); svp.add_child(pv)
	var m: String = world_ref.MODELS.get(str(p.id), "A320")
	var inst: Node3D = load("res://assets/planes/%s_nologo.glb" % m).instantiate()
	var L: float = world_ref.model_len(m, float(p.seats), str(p.id))
	var k: float = L / float(world_ref.MODEL_LEN[m])
	inst.scale = Vector3.ONE * k; inst.rotation_degrees = Vector3(0, world_ref.MODEL_YAW, 0)
	pv.add_child(inst)
	var lv_id: String = world_ref.liv_get(str(p.id))
	world_ref._polish_plane(inst, lv_id)
	if lv_id != "": world_ref._liv_text(pv, world_ref.liv_m, lv_id)
	# центрируем по габаритам модели
	var lo := Vector3(1e9, 1e9, 1e9); var hi := Vector3(-1e9, -1e9, -1e9)
	var stk: Array = [inst]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D; var ab := mi.get_aabb()
			for i in range(8):
				var q := inst.global_transform.affine_inverse() * mi.global_transform * (ab.position + Vector3(ab.size.x * (i & 1), ab.size.y * ((i >> 1) & 1), ab.size.z * ((i >> 2) & 1)))
				lo = lo.min(q); hi = hi.max(q)
	inst.position = -(inst.transform.basis * ((lo + hi) * 0.5))
	# Кадрируем самолёт по полной трёхмерной рамке: стойки шасси остаются в кадре.
	var half_x := (hi.x - lo.x) * k * 0.5
	var half_y := (hi.y - lo.y) * k * 0.5
	var half_z := (hi.z - lo.z) * k * 0.5
	var vfov := deg_to_rad(36.0)
	var aspect := 640.0 / 286.0
	var hfov := 2.0 * atan(tan(vfov * 0.5) * aspect)
	var dist := maxf(half_z / maxf(tan(hfov * 0.5), 0.01), half_y / maxf(tan(vfov * 0.5), 0.01)) * 1.22 + half_x * 0.35
	var cam := Camera3D.new(); cam.fov = 36.0
	cam.position = Vector3(half_x * 0.18, half_y * 0.16, dist)
	svp.add_child(cam); cam.look_at(Vector3.ZERO)
	if int(p.broken) > 0:   # показываем несделанный ремонт
		var info = Sim.g("game_broken", JSON.stringify(str(p.id)))
		if info is Dictionary: (load("res://breakup.gd") as GDScript).call("show_static", pv, svp, (info as Dictionary).parts, m == "CRJ200")

func _num(n) -> String:
	var s := str(int(n)); var out := ""; var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out; c += 1
		if c % 3 == 0 and i > 0: out = " " + out
	return out

func _rub(n) -> String:
	var s := str(int(n)); var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out; c += 1
		if c % 3 == 0 and i > 0 and s[i - 1] != "-": out = " " + out
	return out + " ₽"

# ---------- предполётная подготовка ----------
const CKL := ["Двери закрыты, трап убран", "Топливо и загрузка проверены", "Закрылки 2 (взлётная конфигурация)", "Штурвал и приборы проверены", "Аварийное оборудование, ремни"]
func _select_chip(key: String, index: int) -> void:
	pf_i[key] = index
	if key == "f" and pre is Dictionary:
		var fuel_options: Variant = pre.get("fuels", [])
		if fuel_options is Array and index >= 0 and index < fuel_options.size():
			pf_i["fuel"] = int(fuel_options[index])
	_render()

func _chips(b: VBoxContainer, title: String, names: Array, key: String, fs := 19):
	var r := _row(); b.add_child(r); r.add_child(_lbl(title, 20))
	for i in range(names.size()):
		var idx := i
		var bb := _btn(("● " if pf_i[key] == i else "○ ") + str(names[i]), func(): _select_chip(key, idx), fs); bb.custom_minimum_size = Vector2(0, 50); bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(bb)

func _preflight_recover(b: VBoxContainer, message: String) -> void:
	b.add_child(_lbl(message, 21, Color(1, 0.68, 0.48)))
	var hub: Dictionary = Sim.g("game_hub")
	var reachable := sel_to != "" and _leg_ok(str(hub.get("loc", "")), sel_to)
	if reachable:
		b.add_child(_btn("ПОВТОРИТЬ РАСЧЁТ", func():
			pre = Sim.g("game_preflight", JSON.stringify(sel_to))
			if not (pre is Dictionary): pre = {}
			scr = "pre"
			_render(), 22))
		b.add_child(_gold_btn("НАЧАТЬ РЕЙС БЕЗ БРИФИНГА", func():
			# Запасной запуск использует штатный расчёт рейса; физика полёта не меняется.
			Sim.pf = ""
			start_flight.emit(sel_to, ""), 24))
	else:
		b.add_child(_gold_btn("К ВЫБОРУ РЕЙСА", func():
			route_plan = []; _save_plan(); sel_chain = []; sel_to = ""
			scr = "select"; _render(), 26))

func _pre():
	var b := _frame("Предполётная подготовка", "select")
	# Не допускаем пустой экран, если маршрут устарел или симулятор не вернул брифинг.
	if not (pre is Dictionary) or pre.is_empty():
		var report = get_parent().get_node_or_null("Report") if get_parent() != null else null
		if report != null: report.note("Предполётная подготовка: нет данных для маршрута %s" % str(sel_to))
		_preflight_recover(b, "Не удалось получить брифинг выбранного рейса. Можно повторить расчёт или начать доступный участок без брифинга.")
		return
	if not (pf_i is Dictionary) or not (pf_i.get("ck", []) is Array) or pf_i.get("ck", []).size() != CKL.size():
		pf_i = {"f": 2, "fuel": int(pre.get("maxLoadFuel", pre.get("fuelCurrent", 0))), "c": 1, "flex": false, "deice": false, "ck": [false, false, false, false, false]}
	var raw_loads: Variant = pre.get("loads", null)
	var raw_fuels: Variant = pre.get("fuels", null)
	var raw_cgs: Variant = pre.get("cgs", null)
	if not (raw_loads is Array) or raw_loads.is_empty() or not (raw_fuels is Array) or raw_fuels.is_empty() or not (raw_cgs is Array) or raw_cgs.is_empty():
		_preflight_recover(b, "Расчёт топлива и загрузки неполный. Повторите расчёт или используйте обычный запуск рейса.")
		return
	var fi: int = clampi(int(pf_i.get("f", 1)), 0, mini(raw_loads.size(), raw_fuels.size()) - 1)
	var row_loads: Variant = raw_loads[fi]
	if not (row_loads is Array) or row_loads.is_empty():
		_preflight_recover(b, "Не удалось рассчитать загрузку самолёта для этого рейса.")
		return
	var ci: int = clampi(int(pf_i.get("c", 1)), 0, mini(row_loads.size(), raw_cgs.size()) - 1)
	pf_i.c = ci
	if not (row_loads[ci] is Dictionary):
		_preflight_recover(b, "Не удалось прочитать расчёт загрузки рейса.")
		return
	var max_load_fuel: int = int(pre.get("maxLoadFuel", pre.fuelCurrent))
	var chosen_fuel: int = clampi(int(pf_i.get("fuel", int(raw_fuels[fi]))), 0, max_load_fuel)
	pf_i.fuel = chosen_fuel
	var load_result: Variant = Sim.g("game_preflight_load", "%d,%.4f" % [chosen_fuel, float(pre.cgs[ci])])
	var selected_li: Dictionary = load_result if load_result is Dictionary else row_loads[ci]
	if int(pre.broken) > 0:
		b.add_child(_lbl("Самолёт повреждён после прошлого рейса. Без ремонта вылет запрещён. Если денег не хватит, остаток покроет страховка.", 21, Color(1, 0.55, 0.4)))
		var rp := _gold_btn("РЕМОНТ %s" % _rub(pre.broken), func(): _repair(str(pre.plane)), 26); rp.custom_minimum_size = Vector2(0, 70); b.add_child(rp)
	if bool(pre.get("frost", false)):   # зима: на крыле иней, обработку заказывает пилот
		b.add_child(_lbl("❄ На крыле иней и лёд. Без обработки самолёт будет хуже взлетать и держаться в воздухе, за такой взлёт штраф.", 20, Color(0.6, 0.85, 1)))
		var ice := CheckBox.new(); ice.text = "Заказать противообледенительную обработку (%s)" % _rub(pre.deiceCost); ice.button_pressed = bool(pf_i.get("deice", false)); ice.add_theme_font_size_override("font_size", 20); ice.custom_minimum_size = Vector2(0, 52)
		ice.toggled.connect(func(v): pf_i.deice = v); b.add_child(ice)
	b.add_child(_lbl("Чек-лист можно отмечать для себя — он не блокирует начало рейса.", 16, Color(0.65, 0.85, 1.0)))
	if pre.metarDep != "": b.add_child(_lbl("Вылет: %s\nНазначение: %s" % [pre.metarDep, pre.metarDst], 17, Color(0.7, 0.8, 0.95)))
	b.add_child(_lbl("Ветер по маршруту: %s %d м/с, боковой %d м/с. Видимость %d м." % ["встречный" if int(pre.head) >= 0 else "попутный", absi(int(pre.head)), int(pre.cross), int(pre.vis)], 19))
	if pre.icao[0] != "":
		if real_metar != "": b.add_child(_lbl("Реальный METAR (справочно, на игру не влияет):\n" + real_metar, 16, Color(0.6, 1, 0.75)))
		else: b.add_child(_btn("Показать реальный METAR (нужен интернет)", func(): _fetch_metar(), 18))
	b.add_child(_lbl("Топливо в баке: %s / %s кг. Для маршрута с резервом требуется %s кг." % [_num(pre.fuelCurrent), _num(pre.fuelCap), _num(pre.fuelRequired)], 20, Color(0.85, 0.93, 1)))
	_chips(b, "Быстрый выбор:", [
		"По маршруту · %s кг" % _num(pre.fuels[0]),
		"Запас +30 мин · %s кг" % _num(pre.fuels[1]),
		"Максимум · %s кг" % _num(pre.fuels[2])
	], "f", 16)
	var fuel_value_label := _lbl("Количество топлива: %s кг" % _num(chosen_fuel), 20, Color(0.85, 0.93, 1))
	b.add_child(fuel_value_label)
	var fuel_slider := HSlider.new()
	fuel_slider.min_value = 0.0
	fuel_slider.max_value = float(max_load_fuel)
	fuel_slider.step = 1.0
	fuel_slider.value = float(chosen_fuel)
	fuel_slider.custom_minimum_size = Vector2(0, 56)
	fuel_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuel_slider.focus_mode = Control.FOCUS_ALL
	b.add_child(fuel_slider)
	var fuel_help := _lbl("Можно выбрать от 0 кг до максимума. Точность ползунка — 1 кг.", 16, Color(0.65, 0.78, 0.92))
	b.add_child(fuel_help)
	var mass_label := _lbl("Взлётная масса %.1f т из %.1f т.   V1 / VR / V2: %d / %d / %d км/ч" % [float(selected_li.mass) / 1000.0, float(pre.mtow) / 1000.0, int(selected_li.v1), int(selected_li.vr), int(selected_li.v2)], 19, Color(1, 0.5, 0.4) if bool(selected_li.over) else Color(0.88, 0.93, 1))
	b.add_child(mass_label)
	var fuel_status := _lbl("", 17, Color(0.65, 0.9, 0.75))
	b.add_child(fuel_status)
	var go := _gold_btn("К ЗАПУСКУ ✈", func():
		var launch_fuel := clampi(int(pf_i.get("fuel", chosen_fuel)), 0, max_load_fuel)
		Sim.pf = JSON.stringify({"fuel": launch_fuel, "cg": pre.cgs[ci], "flex": pf_i.flex, "deice": pf_i.get("deice", false)}); start_flight.emit(sel_to, ""), 30)
	go.custom_minimum_size = Vector2(0, 72); go.set_meta("touch_down_action", true); b.add_child(go)
	var why := _lbl("", 18, Color(1, 0.62, 0.4)); b.add_child(why)   # серая кнопка должна объяснять причину
	if int(pre.get("offload", 0)) > 0: b.add_child(_lbl("Дальний рейс: чтобы взять нужное топливо, летим с %d пассажирами (на %d меньше)." % [int(pre.pax), int(pre.offload)], 18, Color(0.65, 0.85, 1)))
	var update_fuel := func(value: float) -> void:
		var amount := clampi(int(round(value)), 0, max_load_fuel)
		pf_i.fuel = amount
		pf_i.f = -1
		for preset_index in range(pre.fuels.size()):
			if int(pre.fuels[preset_index]) == amount:
				pf_i.f = preset_index
		fuel_value_label.text = "Количество топлива: %s кг" % _num(amount)
		var next_load: Variant = Sim.g("game_preflight_load", "%d,%.4f" % [amount, float(pre.cgs[ci])])
		if next_load is Dictionary:
			selected_li.clear()
			selected_li.merge(next_load, true)
		mass_label.text = "Взлётная масса %.1f т из %.1f т.   V1 / VR / V2: %d / %d / %d км/ч" % [float(selected_li.get("mass", 0.0)) / 1000.0, float(pre.mtow) / 1000.0, int(selected_li.get("v1", 0)), int(selected_li.get("vr", 0)), int(selected_li.get("v2", 0))]
		mass_label.add_theme_color_override("font_color", Color(1, 0.5, 0.4) if bool(selected_li.get("over", true)) else Color(0.88, 0.93, 1))
		var not_loaded := maxi(0, int(pre.fuelCurrent) - amount)
		fuel_status.text = "На рейс: %s кг · останется в баке: %s кг" % [_num(amount), _num(not_loaded)]
		if amount < int(pre.fuelRequired):
			fuel_status.text += " · НЕ ХВАТИТ ДЛЯ МАРШРУТА"
			fuel_status.add_theme_color_override("font_color", Color(1, 0.55, 0.35))
		else:
			fuel_status.add_theme_color_override("font_color", Color(0.65, 0.9, 0.75))
		go.disabled = bool(selected_li.get("over", true)) or amount < int(pre.fuelRequired) or int(pre.broken) > 0
		why.text = ""
		if int(pre.broken) > 0: why.text = "Сначала отремонтируйте самолёт (кнопка выше)."
		elif int(pre.fuelCurrent) < int(pre.fuelRequired): why.text = "В баке не хватает топлива: нажмите «ЗАПРАВКА И НАЗЕМНЫЕ СЛУЖБЫ» ниже."
		elif amount < int(pre.fuelRequired): why.text = "Добавьте топливо ползунком: нужно не меньше %s кг." % _num(pre.fuelRequired)
		elif bool(selected_li.get("over", true)): why.text = "Перегруз: уменьшите топливо."
		why.visible = why.text != ""
	fuel_slider.value_changed.connect(update_fuel)
	fuel_slider.drag_ended.connect(func(changed: bool): if changed: _render())
	update_fuel.call(float(chosen_fuel))
	b.add_child(_btn("ЗАПРАВКА И НАЗЕМНЫЕ СЛУЖБЫ", func(): services_back = "pre"; service_notice = ""; scr = "services"; _render(), 20))
	_chips(b, "Центровка:", ["багаж вперёд %d%%" % int(float(pre.cgs[0]) * 100), "авто %d%%" % int(float(pre.cgs[1]) * 100), "багаж назад %d%%" % int(float(pre.cgs[2]) * 100)], "c")

	if pre.flexOk:
		var cb := CheckBox.new(); cb.text = "FLEX — пониженная тяга (−14%, меньше износ)"; cb.button_pressed = pf_i.flex; cb.add_theme_font_size_override("font_size", 20)
		cb.toggled.connect(func(v): pf_i.flex = v); b.add_child(cb)
	var raw_defects: Variant = pre.get("defects", [])
	var seen: Array = raw_defects if raw_defects is Array else []
	if seen.size() > 0:
		b.add_child(_lbl("Замечания по технике (износ %d%%): %s. В полёте это может отказать." % [int(pre.wear), "; ".join(seen)], 18, Color(1, 0.7, 0.4)))
		b.add_child(_btn("Вызвать ТО (%d ₽, −30%% износа)" % int(pre.mtCost), func(): if Sim.g("game_maint"): Sim.persist(); pre.defects = []; walk_found = []; _render(), 20))
	b.add_child(_lbl("Чек-лист:", 20))
	for i in range(CKL.size()):
		var cc := CheckBox.new(); cc.text = CKL[i]; cc.button_pressed = pf_i.ck[i]; cc.add_theme_font_size_override("font_size", 20); cc.custom_minimum_size = Vector2(0, 44)
		cc.toggled.connect(func(v): pf_i.ck[i] = v); b.add_child(cc)


func _service_action(action: String) -> void:
	var result: Variant = Sim.g("game_service", JSON.stringify(action))
	if not (result is Dictionary):
		service_notice = "Не удалось получить ответ от службы. Попробуйте ещё раз."
		_render()
		return
	service_notice = str(result.get("message", ""))
	if bool(result.get("ok", false)):
		Sim.persist()
		if services_back == "pre" and sel_to != "":
			pre = Sim.g("game_preflight", JSON.stringify(sel_to))
	_render()

func _services() -> void:
	var info: Dictionary = Sim.g("game_service_info")
	var b := _frame("Наземные службы и заправка", services_back)
	b.add_child(_lbl("Топливо: %s / %s кг (%d%%)" % [str(info.fuel), str(info.capacity), int(info.fuelPercent)], 24, Color(0.75, 0.9, 1)))
	b.add_child(_lbl("Баланс: %s ₽. Оплата списывается сразу при заказе." % _rub(int(info.money)), 18, Color(1, 0.88, 0.45)))
	b.add_child(_lbl("Каждая услуга оплачивается отдельно при заказе и действует для ближайшего вылета.", 17, Color(0.65, 0.85, 1.0)))
	if service_notice != "":
		var good := service_notice.contains("выполн") or service_notice.contains("Заказано")
		b.add_child(_lbl(service_notice, 18, Color(0.65, 1, 0.75) if good else Color(1, 0.7, 0.5)))
	b.add_child(_lbl("Заправка", 22))
	var rf := _row(); b.add_child(rf)
	var half_cost := int(info.halfCost); var full_cost := int(info.fullCost)
	var half_btn := _btn("До 50% · %s ₽" % _rub(half_cost), func(): _service_action("fuel_half"), 20)
	half_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; half_btn.disabled = half_cost <= 0 or int(info.money) < half_cost; rf.add_child(half_btn)
	var full_btn := _gold_btn("Полный бак · %s ₽" % _rub(full_cost), func(): _service_action("fuel_full"), 20)
	full_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; full_btn.disabled = full_cost <= 0 or int(info.money) < full_cost; rf.add_child(full_btn)
	b.add_child(_lbl("Топливо: 10 ₽/кг + 750 ₽ за обслуживание. Остаток сохраняется после каждого рейса.", 16, Color(0.65, 0.78, 0.92)))
	b.add_child(_lbl("Заказать службы на следующий вылет", 22))
	var pending: Dictionary = info.get("pending", {})
	var costs: Dictionary = info.get("costs", {})
	var labels: Dictionary = info.get("labels", {})
	for action in ["jet", "stairs", "boarding", "baggage", "cat", "gpu", "tug"]:
		var cost := int(costs.get(action, 0))
		var ordered := bool(pending.get(action, false))
		var title := str(labels.get(action, action))
		var conflict: bool = (action == "jet" and bool(pending.get("stairs", false))) or (action == "stairs" and bool(pending.get("jet", false)))
		var missing_prerequisite: bool = (action == "boarding" and not bool(pending.get("jet", false)) and not bool(pending.get("stairs", false))) or ((action == "baggage" or action == "cat") and not bool(pending.get("boarding", false)))
		var suffix := " · ЗАКАЗАНО" if ordered else (" · сначала трап" if action == "boarding" and missing_prerequisite else (" · сначала посадка" if (action == "baggage" or action == "cat") and missing_prerequisite else " · %s ₽" % _rub(cost)))
		var action_id: String = str(action)
		var button := _btn(("✓ " if ordered else "+ ") + title + suffix, func(): _service_action(action_id), 20)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = ordered or conflict or int(info.money) < cost
		b.add_child(button)
	b.add_child(_lbl("Порядок: сначала телетрап ИЛИ автотрап, затем посадка пассажиров, после неё багаж и питание. Наземное питание, GPU и буксировщик можно заказывать отдельно.", 16, Color(0.65, 0.78, 0.92)))
	b.add_child(_lbl("Телетрап и автотрап взаимоисключающие. Без посадки пассажиров и загрузки багажа самолёт вылетит с уменьшенной загрузкой и выручкой. Без заправки расходуется только остаток топлива.", 16, Color(0.65, 0.78, 0.92)))
	var mt_cost := int(info.maintCost)
	var mt := _btn("Техническое обслуживание −30% износа · %s ₽" % _rub(mt_cost), func(): _service_action("maintenance"), 19)
	mt.disabled = int(info.wear) <= 0 or int(info.money) < mt_cost
	b.add_child(mt)


# ---------- школа ----------
func _school():
	var l = Sim.g("game_lessons"); var tdone: bool = bool(Sim.g("game_tut").done)
	var b := _frame("Обучение", "hub")
	b.add_child(_lbl("Первый полёт проведёт вас за руку: от предполётной подготовки до посадки. Что нажать и куда идти — подсказывает стрелка и подсвеченная кнопка. Деньги не начисляются, за первое прохождение +100 XP.", 20, Color(0.7, 0.8, 0.95)))
	var go := _gold_btn(("✔ " if tdone else "") + "1 ПОЛЁТ — С САМОГО НАЧАЛА  ›", func(): close(); tutorial_request.emit(), 30); go.custom_minimum_size = Vector2(0, 90); b.add_child(go)
	b.add_child(_lbl("Что будет: 1) предполётная подготовка · 2) посадка пассажиров и запуск двигателей · 3) выталкивание со стоянки (pushback) · 4) руление на полосу · 5) взлёт · 6) набор высоты, автопилот · 7) заход и посадка · 8) руление к гейту.", 18, Color(0.6, 0.7, 0.85)))
	b.add_child(_lbl("Отдельные упражнения", 26, Color(1, 1, 1)))
	for e in l:
		if str(e.id) == "l1": continue
		var bb := _btn(("✔ " if e.done else "") + str(e.title), func(): start_flight.emit("", "L:" + str(e.id)), 24)
		bb.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_child(bb)
		b.add_child(_lbl(str(e.desc), 17, Color(0.6, 0.7, 0.85)))

# ---------- сюжет ----------
func _repair(pid: String) -> void:
	Sim.g("game_repair", JSON.stringify(pid)); Sim.persist()
	if pre != null and pre is Dictionary and str((pre as Dictionary).get("plane", "")) == pid: pre.broken = 0
	_render()

var story_id := 1
var story_sc := 0
var story_confirm := false
func _story():
	var L = Sim.g("story_list")
	var b := _frame("Сюжет: «Аэро-Норд»", "hub")
	b.add_child(_lbl("Необязательная кампания ради заработка: 40 миссий, на каждую вам дают свой самолёт (бесплатно, только на время миссии). Миссии открываются по порядку. Первое прохождение — полная награда, повтор — 25%% и новые бонусы. Пройдено %d из %d." % [int(L.done), int(L.count)], 19, Color(0.7, 0.8, 0.95)))
	var first := true; var target: Control = null
	for ch in L.chapters:
		b.add_child(_lbl("Глава %d. %s" % [int(ch.n), str(ch.t)], 30, Color(1, 0.88, 0.4)))
		b.add_child(_lbl(str(ch.d), 17, Color(0.6, 0.7, 0.85)))
		for m in ch.missions:
			var mid := int(m.id); var cur: bool = first and bool(m.open) and not bool(m.done)
			var sub := "%s → %s  ·  %s  ·  %d км" % [str(m.a), str(m.b), str(m.plName), int(m.km)]
			if not bool(m.open): sub = "закрыто — пройдите предыдущую миссию"
			var bonus := "" if not bool(m.done) else "бонусы %d/%d" % [int(m.bonus), int(m.bonusMax)]
			var c := _card(("✔ " if bool(m.done) else "") + "%d. %s" % [mid, str(m.t)], sub, _rub(m.pay) if bool(m.open) else "—", bonus, cur, func():
				story_sc = sc.scroll_vertical; story_id = mid; story_confirm = false; scr = "story_m"; _render())
			c.disabled = not bool(m.open)
			b.add_child(c)
			if cur: target = c; first = false
	if story_sc < 0 and target != null: (func(): if sc and target and is_instance_valid(target): sc.ensure_control_visible(target)).call_deferred()
	elif story_sc > 0: (func(): if sc: sc.scroll_vertical = story_sc).call_deferred()

func _story_m():
	var I = Sim.g("story_info", str(story_id))
	if I == null: scr = "story"; _render(); return
	var b := _frame("Миссия %d. %s" % [int(I.id), str(I.t)], "story")
	b.add_child(_lbl("Глава %d · %s" % [int(I.ch), str(I.chName)], 19, Color(1, 0.88, 0.4)))
	b.add_child(_lbl(str(I.story), 22, Color(0.92, 0.96, 1.0)))
	var facts := "Самолёт: %s (%d мест) — выдают на время миссии\nМаршрут: %s → %s, %d км, ≈ %d мин\nПогода: %s%s · время суток: %s · загрузка %d%%" % [str(I.planeName), int(I.seats), str(I.fromName), str(I.toName), int(I.km), int(I.eta), str(I.wx), ", зима" if bool(I.winter) else "", str(I.tod), int(I.load)]
	if not (I.events as Array).is_empty(): facts += "\nВозможны ЧП: " + ", ".join(I.events)
	if bool(I.manual): facts += "\nАвтопилот отключён — только ручное пилотирование"
	if bool(I.noCfg): facts += "\nАвтоматика механизации отключена"
	b.add_child(_lbl(facts, 20, Color(0.75, 0.88, 1.0)))
	b.add_child(_lbl("Условия", 26, Color(1, 1, 1)))
	b.add_child(_lbl("• Долететь и сесть на аэродроме назначения", 20))
	for t in I.must: b.add_child(_lbl("• " + str(t), 20))
	if not (I.bonus as Array).is_empty():
		b.add_child(_lbl("Бонусы (каждый +%s)" % _rub(I.bonusPay), 24, Color(1, 0.88, 0.4)))
		for g in I.bonus: b.add_child(_lbl(("✔ " if bool(g.got) else "◦ ") + str(g.t), 20, Color(0.5, 1, 0.6) if bool(g.got) else Color(0.85, 0.9, 1)))
	b.add_child(_lbl("Награда: %s%s" % [_rub(I.pay), ("   (повторно: %s)" % _rub(I.replay)) if bool(I.done) else ""], 28, Color(1, 0.9, 0.4)))
	b.add_child(_lbl("Совет: " + str(I.hint), 19, Color(0.6, 0.75, 0.9)))
	if not bool(I.final):
		var go := _gold_btn("ЛЕТЕТЬ ✈", func(): start_flight.emit("", "S:" + str(int(I.id))), 32); go.custom_minimum_size = Vector2(0, 76); b.add_child(go)
		return
	var st = I.finalState
	if st == null or str(st) == "safe":
		if str(st) == "safe": b.add_child(_lbl("Вы уже сделали выбор в финале. Рейс можно повторять (награда 25%).", 20, Color(0.8, 0.9, 1)))
		var go2 := _gold_btn("ЛЕТЕТЬ ✈", func(): start_flight.emit("", "S:" + str(int(I.id))), 32); go2.custom_minimum_size = Vector2(0, 76); b.add_child(go2)
	else:
		b.add_child(_lbl("Финал пройден: вы сделали свой выбор, и он необратим.", 22, Color(0.8, 0.9, 1)))

# ---------- тренажёр ЧП ----------
func _drill():
	var h = Sim.g("game_hub"); var l = Sim.g("game_drills")
	var b := _frame("Тренажёр ЧП", "hub")
	b.add_child(_lbl("Выберите аварию — она случится в нужный момент короткого рейса. Деньги и опыт не начисляются. Самолёт: %s." % h.short, 20, Color(0.7, 0.8, 0.95)))
	for e in l:
		var bb := _btn("%s" % e.short, func(): var c = Sim.g("game_contracts"); start_flight.emit("", e.id), 22)
		bb.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_child(bb)
		b.add_child(_lbl(str(e.desc), 17, Color(0.6, 0.7, 0.85)))

# ---------- рекорды ----------
func _records():
	var h = Sim.g("game_hub")
	var b := _frame("История полётов" if rec_mode == "hist" else "Рекорды", "hub", "records")
	var st = h.stat
	b.add_child(_lbl("Рейсов: %d · Налёт, ч: %.1f · Серия 4★+: %d (лучшая %d) · Дальше всего: %d км" % [int(h.flights), float(st.min) / 60.0, int(st.streak), int(st.best), int(st.maxKm)], 22))
	if rec_mode != "hist":
		b.add_child(_lbl("Лучшие посадки", 26, Color(1, 1, 1)))
		if h.top.is_empty(): b.add_child(_lbl("Пока нет посадок."))
		var i := 1
		for t in h.top:
			b.add_child(_lbl("%d. %s · %s — %.2f м/с" % [i, t.pl, t.ap, float(t.sink)], 22)); i += 1
	if rec_mode != "ach":
		b.add_child(_lbl("Журнал полётов", 26, Color(1, 1, 1)))
		if h.journal.is_empty(): b.add_child(_lbl("Пока пусто."))
	for j in (h.journal if rec_mode != "ach" else []):
		var sk := "" if j.sink == null else " · %.2f м/с" % float(j.sink)
		b.add_child(_lbl("%s → %s · %s · %s%s · %d км · %d мин · %s" % [j.a, j.b, j.pl, str(j.t), sk, int(j.km), int(j.min), str(j.net)], 18, Color(0.75, 0.85, 1)))

# ---------- настройки ----------
func _credits():
	var b := _frame("Авторы и благодарности", "hub")
	for t in ["Общая кабина Airbus A320neo (A320/A321/A220/A330/A350/A380/Beluga): модель и текстуры основаны на FlightGear A320 family; Josh Davidson, Jonathan Redpath, merspieler, Matthew Maring, Thorsten Herrmann и другие авторы FlightGear. GPL-2.0. Источник: https://github.com/radebit/flight-simulator",
			"Резервная кабина A320-200 для остальных типов самолётов — «A320-200 with cockpit» by TonyWony (CC BY 4.0).",
			"Кабина Boeing 787 — «Boeing 787 Dreamliner Cockpit» by ElijahPD7000 (CC BY 4.0).",
			"Модели самолётов — amvlab/aircraft-models (CC BY 4.0).",
			"12 моделей наземной техники (лестницы, топливозаправщик, багажный тягач, ленточный погрузчик, кейтеринг, буксировщики, пожарная машина, GPU, автобус, de-icing и Follow-Me) — Polyfork, CC BY 4.0: https://polyfork.dev/licensing",
			"Снимки Земли — Sentinel-2 cloudless 2020 by EOX (CC BY-NC 4.0), содержит изменённые данные Copernicus Sentinel.",
			"Рельеф, здания и водоёмы — данные OpenStreetMap contributors (ODbL).",
			"Текстуры травы — «grasslight-big» (three.js / OpenGameArt «dark-grass», CC BY 3.0); текстуры камня и шерсти — godot-demo-projects (MIT).",
			"Персонажи — Mixamo и Ready Player Me (по условиям использования сервисов).",
			"Рельеф — Terrain Tiles (AWS Open Data: SRTM, GMTED, ETOPO1 и др.); метеоданные METAR — aviationweather.gov (NOAA); игра на движке Godot (MIT) и QuickJS (MIT).",
			"GPL-2.0: https://www.gnu.org/licenses/old-licenses/gpl-2.0.html · CC BY 4.0: https://creativecommons.org/licenses/by/4.0/"]:
		var l := _lbl(t, 20, Color(0.85, 0.92, 1)); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; b.add_child(l)

func _feedback():
	var b := _frame("Отзыв и ошибки", "hub")
	b.add_child(_lbl("Нашли ошибку или есть идея? Опишите ниже — отчёт о работе добавится сам. Отзыв уходит разработчику через Telegram-бота @Sim_Pilot_bot.", 18, Color(0.85, 0.9, 1)))
	b.add_child(_lbl("В отчёт входят: модель устройства, видеодрайвер, FPS, память, события полёта и ошибки движка. Имя, почта и другие личные данные не собираются. Подробнее — в PRIVACY.md в репозитории игры.", 15, Color(0.5, 0.6, 0.75)))
	var fb := TextEdit.new(); fb.placeholder_text = "Что не так / что улучшить? (например: «во 2 кабине не работает кнопка …»)"
	fb.custom_minimum_size = Vector2(0, 260); fb.add_theme_font_size_override("font_size", 19); fb.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	b.add_child(fb)
	var fb_l := _lbl("", 16, Color(0.6, 1, 0.75))
	b.add_child(_btn("ОТПРАВИТЬ", func():
		var r = get_parent().get_node_or_null("Report")
		var txt: String = "ОТЗЫВ ТЕСТЕРА:\n" + fb.text.strip_edges() + "\n\n" + (r.build() if r else "")
		var f := FileAccess.open("user://feedback.txt", FileAccess.WRITE)
		if f: f.store_string(txt)
		var tg := ConfigFile.new()
		var has_key := tg.load("res://tg.cfg") == OK and str(tg.get_value("tg", "token", "")) != ""
		if has_key:
			var hr := HTTPRequest.new(); add_child(hr)
			hr.request_completed.connect(func(_r, code, _h, rb):
				if code != 200: DisplayServer.clipboard_set(txt)
				fb_l.text = "Отзыв отправлен разработчику. Спасибо!" if code == 200 else "Не удалось отправить (код %d): %s. Текст скопирован — перешлите вручную." % [code, rb.get_string_from_utf8().left(160)]
				hr.queue_free())
			var body := JSON.stringify({"chat_id": str(tg.get_value("tg", "chat", "")), "text": txt.left(4000)})
			var er := hr.request("https://api.telegram.org/bot%s/sendMessage" % str(tg.get_value("tg", "token", "")), ["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
			if er == OK:
				fb_l.text = "Отправляю…"; return
		DisplayServer.clipboard_set(txt)
		var title := fb.text.strip_edges().split("\n")[0].left(70) if fb.text.strip_edges() != "" else "Отзыв тестера"
		OS.shell_open("https://github.com/andresok130211-blip/Pilot-simulator-/issues/new?title=%s&body=%s" % [title.uri_encode(), txt.left(3000).uri_encode()])
		fb_l.text = "Текст отзыва скопирован. Открыта страница GitHub: нажмите «Submit new issue» или вставьте текст разработчику.", 19))
	b.add_child(fb_l)

var set_tab := 0
var sliders: Array = []
var sl_id := -1
var sl_cur = null
const SET_TABS := ["Игра", "Звук", "Погода", "Графика", "Данные", "Камера и язык"]
func _sec(b: VBoxContainer, title: String, sub := "") -> void:
	var t := _lbl(title, 26, Color(1, 0.88, 0.45)); b.add_child(t)
	if sub != "": b.add_child(_lbl(sub, 16, Color(0.6, 0.7, 0.85)))

func _settings():
	var h = Sim.g("game_hub")
	var b := _frame("Настройки", "hub", "" if pause_settings_return or external_screen_return else "settings")
	var o = h.opts
	var tr := _row(); b.add_child(tr)
	for i in range(SET_TABS.size()):
		var ti := i
		var tb := _btn(str(SET_TABS[i]), func(): set_tab = ti; _render(), 22); tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == set_tab:
			var st := UI.glass(Color(0.25, 0.2, 0.05, 0.9), 14, Color(1, 0.8, 0.2, 0.95)); for n in ["normal", "hover", "pressed"]: tb.add_theme_stylebox_override(n, st)
		tr.add_child(tb)
	match set_tab:
		0:
			_sec(b, "Пилотирование", "Сложность и помощь автоматики")
			_toggle(b, "Режим без главного меню: открывать выбор рейса сразу в аэропорту", "immersive", bool(o.get("immersive", false)))
			_choice(b, "Режим пилотирования", "mode", ["лёгкий (помощники)", "нормальный (PFD, ручной заход)", "профи (все приборы, без помощи)"], int(o.get("mode", 0)))
			_choice(b, "Сложность кабины и запуска", "cockpitLevel", ["Легко", "Средне", "Про"], int(o.get("cockpitLevel", 1)))
			_lbl("Легко: питание и генераторы готовятся автоматически. Средне: вручную аккумулятор и ВСУ, генераторы подключаются сами. Про: вручную аккумулятор, ВСУ, генератор ВСУ и авионику; после запуска — GEN 1 и GEN 2. Двигатели на всех уровнях запускаются отдельной кнопкой.", 16, Color(0.65, 0.78, 0.92))
			_toggle(b, "Помощник: автопилот набирает высоту, снижается и ведёт по глиссаде", "assistAuto", o.assistAuto)
			_toggle(b, "Помощник: сам выпускает и убирает шасси и закрылки", "assistCfg", o.assistCfg)
			_toggle(b, "Помощник: автоматическое руление к полосе и к гейту", "assistTaxi", bool(o.get("assistTaxi", true)))
			_toggle(b, "Наземные операции: руление, ожидание разрешения диспетчера", "taxiOps", bool(o.get("taxiOps", true)))
			_toggle(b, "Подсказки на экране", "hints", o.hints)
			_sec(b, "Управление", "Поведение самолёта и расположение рычагов")
			_toggle(b, "Самолёт сам держит курс, пока вы не трогаете штурвал", "trackHold", bool(o.get("trackHold", true)))
			_choice(b, "Снос ветром", "driftIdx", ["полный", "ослаблен", "минимальный", "нет"], int(o.get("driftIdx", 1)))
			_toggle(b, "Для левши: газ справа, штурвал слева", "lefty", bool(o.get("lefty", false)))
		1:
			_sec(b, "Громкость", "Тяните ползунок пальцем: вправо — громче, влево — тише")
			_toggle(b, "Звук включён", "sound", o.get("sound", true))
			_slider(b, "Двигатели и турбины", "engVol", float(o.get("engVol", 0.8)))
			_slider(b, "Ветер, дождь и шум аэропорта", "ambVol", float(o.get("ambVol", 0.8)))
			_slider(b, "Шасси, закрылки и наземные звуки", "sysVol", float(o.get("sysVol", 0.8)))
			_slider(b, "Диспетчер (радио)", "atcVol", float(o.get("atcVol", 0.8)))
			_slider(b, "ЧП: сигналы тревоги и удары", "emgVol", float(o.get("emgVol", 0.8)))
			_sec(b, "Голос", "")
			_toggle(b, "Голос диспетчера (озвучка радио системным синтезатором речи)", "atcVoice", bool(o.get("atcVoice", true)))
		2:
			_sec(b, "Погода и условия рейса", "Выберите готовый сценарий или настройте атмосферу вручную. Применяется к обычным рейсам.")
			_choice(b, "Погодный сценарий", "wxMode", ["автоматически", "ясно", "облачно", "дождь", "гроза", "снег", "туман", "ручная настройка"], int(o.get("wxMode", 0)))
			_sec(b, "Параметры ручной погоды", "Ползунки используются, когда выбран режим «ручная настройка».")
			_slider(b, "Облачность", "wxCloud", float(o.get("wxCloud", 0.48)))
			_slider(b, "Интенсивность осадков", "wxRain", float(o.get("wxRain", 0.25)))
			_slider(b, "Скорость ветра", "wxWind", float(o.get("wxWind", 0.32)), 25.0, "m/s")
			_slider(b, "Порывы ветра", "wxGust", float(o.get("wxGust", 0.2)), 15.0, "m/s")
			_slider(b, "Видимость", "wxVis", float(o.get("wxVis", 0.88)), 9.7, "km", 0.3)
			_slider(b, "Температура", "wxTemp", float(o.get("wxTemp", 0.52)), 55.0, "°C", -20.0)
			_sec(b, "Автоматическая погода", "Сложность и сезон влияют только на автоматический сценарий.")
			_choice(b, "Сложность", "wxLvl", ["штиль", "обычная", "сложная", "случайно"], int(o.wxLvl))
			_choice(b, "Время суток", "tod", ["случайно", "день", "закат", "ночь"], 0 if str(o.tod) == "rnd" else int(o.tod) + 1, true)
			_choice(b, "Сезон", "season", ["лето", "осень", "зима", "весна", "случайно"], int(o.season))
			_sec(b, "События", "")
			_choice(b, "Аварийные ситуации", "emerg", ["выкл", "редко", "иногда", "часто"], int(o.emerg))
		3:
			_sec(b, "Картинка", "Если игра тормозит — снизьте качество и выключите тени")
			_choice(b, "Качество графики", "quality", ["низкое (для слабых)", "среднее", "высокое", "ультра (только мощные)"], int(o.get("quality", 1)))
			var gcf := ConfigFile.new(); gcf.load("user://gfx.cfg")
			var sh_on: bool = bool(gcf.get_value("gfx", "shadows_user", int(o.get("quality", 1)) >= 2 and not OS.has_feature("arm32")))
			var shb := _btn("Тени: " + ("включены" if sh_on else "выключены") + " (нажмите, чтобы переключить)", func():
				sh_on = not sh_on
				gcf.set_value("gfx", "shadows_user", sh_on); gcf.save("user://gfx.cfg")
				var w = get_parent().get("world")
				if w != null: w.set_shadows(sh_on)
				shb_ref[shb_ref.size() - 1].text = "Тени: " + ("включены" if sh_on else "выключены") + " (нажмите, чтобы переключить)", 19)
			shb_ref.clear(); shb_ref.append(shb); b.add_child(shb)
			_sec(b, "Земля", "")
			_toggle(b, "Спутниковые снимки земли (без интернета — из загруженной карты)", "sat", o.get("sat", true))
			_toggle(b, "Придуманные дома в городах (если нет данных карты). Выкл — только настоящие здания", "fakebld", bool(o.get("fakebld", true)))
		5:
			_sec(b, "Язык интерфейса", "Выберите язык меню и настроек")
			var lr := _row(); b.add_child(lr)
			var ru := _btn("Русский", func(): _save_locale("ru"), 21); ru.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ru.disabled = ui_locale == "ru"; lr.add_child(ru)
			var en := _btn("Английский", func(): _save_locale("en"), 21); en.size_flags_horizontal = Control.SIZE_EXPAND_FILL; en.disabled = ui_locale == "en"; lr.add_child(en)
			_sec(b, "Настройки камеры", "Шаг перемещения — 5 см. Настройка сохраняется на устройстве.")
			var ckp = world_ref.ckp if world_ref != null and is_instance_valid(world_ref) else null
			var pos: Vector3 = ckp.view_offset if ckp != null else Vector3.ZERO
			b.add_child(_lbl("Смещение: X %.2f м · Y %.2f м · Z %.2f м" % [pos.x, pos.y, pos.z], 18, Color(0.65, 0.85, 1)))
			var row_x := _row(); b.add_child(row_x); row_x.add_child(_lbl("Влево / вправо", 20))
			row_x.add_child(_btn("←", func(): _camera_nudge("x", -0.05); _render(), 24))
			row_x.add_child(_btn("→", func(): _camera_nudge("x", 0.05); _render(), 24))
			var row_y := _row(); b.add_child(row_y); row_y.add_child(_lbl("Вверх / вниз", 20))
			row_y.add_child(_btn("↑", func(): _camera_nudge("y", 0.05); _render(), 24))
			row_y.add_child(_btn("↓", func(): _camera_nudge("y", -0.05); _render(), 24))
			var row_z := _row(); b.add_child(row_z); row_z.add_child(_lbl("Ближе / дальше", 20))
			row_z.add_child(_btn("+", func(): _camera_nudge("z", 0.05); _render(), 24))
			row_z.add_child(_btn("−", func(): _camera_nudge("z", -0.05); _render(), 24))
			b.add_child(_btn("Сбросить положение камеры", func():
				if ckp != null: ckp.reset_view()
				var cfg := ConfigFile.new(); cfg.set_value("camera", "offset", Vector3.ZERO); cfg.save("user://camera.cfg"); _render(), 20))
		4:
			_sec(b, "Сохранение прогресса", "Автокопирование Android + ручной файл на случай переустановки")
			b.add_child(_lbl("Автоматическая резервная копия Android включена. Она выполняется системой при подходящих условиях и может восстановиться при установке игры с тем же Google-аккаунтом. Для надёжности периодически экспортируйте файл вручную.", 17, Color(0.7, 0.82, 1)))
			b.add_child(_btn("Экспортировать сохранение (.json)", func(): _save_file_dialog(true), 20))
			b.add_child(_btn("Импортировать сохранение (.json)", func(): _save_file_dialog(false), 20))
			b.add_child(_lbl("Импорт заменит текущий прогресс данными из выбранного файла. Перед импортом игра создаст локальную копию текущего сохранения.", 15, Color(0.55, 0.68, 0.82)))
			_sec(b, "Офлайн-карты", "Выберите маршрут и загрузите район вокруг аэропортов заранее")
			b.add_child(_lbl("В пакет входят настоящий рельеф, реальные контуры зданий, дороги, леса и водоёмы. Снимки Земли, уже просмотренные онлайн, сохраняются в кеше и могут быть доступны без сети. Объём зависит от района.", 16, Color(0.66, 0.78, 0.92)))
			b.add_child(_btn("Загрузить районы маршрута для офлайна", func(): prefetch_request.emit(), 19))
			pf_lbl = _lbl("", 18, Color(0.6, 1, 0.75)); b.add_child(pf_lbl)
			_sec(b, "Моя точка", "Дом или достопримечательность: столб света и настоящие здания вокруг")
			poi_ed = LineEdit.new(); poi_ed.text = str(o.get("poi", "")); poi_ed.placeholder_text = "широта, долгота — например 59.9343, 30.3351"
			poi_ed.custom_minimum_size = Vector2(0, 52); poi_ed.add_theme_font_size_override("font_size", 22); b.add_child(poi_ed)
			b.add_child(_btn("Поставить точку и скачать здания вокруг (нужен интернет)", func():
				Sim.g("game_opt", "\"poi\",%s" % JSON.stringify(poi_ed.text.strip_edges())); Sim.persist(); poi_request.emit(), 19))
			_sec(b, "Отчёты")
			rep_lbl = _lbl("", 16, Color(0.6, 1, 0.75))
			b.add_child(_btn("Скопировать отчёт о работе игры (FPS, ошибки) — вставьте в чат разработчику", func():
				var r = get_parent().get_node_or_null("Report")
				if r: r.copy(); rep_lbl.text = "Скопировано в буфер обмена. Откройте чат и вставьте.", 19))
			b.add_child(rep_lbl)
			b.add_child(_lbl("Модели самолётов: amvlab/aircraft-models (CC BY 4.0). Снимки Земли: Sentinel-2 cloudless 2020 by EOX IT Services GmbH (CC BY-NC-SA 4.0), содержит изменённые данные Copernicus Sentinel.", 15, Color(0.5, 0.6, 0.75)))
			b.add_child(_lbl("Версия: Godot-предпросмотр. Сохранение хранится на устройстве.", 16, Color(0.5, 0.6, 0.75)))

func _toggle(b: VBoxContainer, text: String, key: String, val: bool):
	var c := CheckBox.new(); c.text = text; c.button_pressed = val; c.add_theme_font_size_override("font_size", 21); c.custom_minimum_size = Vector2(0, 54)
	c.toggled.connect(func(v): Sim.g("game_opt", "%s,%s" % [JSON.stringify(key), "true" if v else "false"]); Sim.persist())
	b.add_child(c)

# переключатель со стрелками: правая — вперёд по списку («больше»), левая — назад («меньше»)
func _choice(b: VBoxContainer, text: String, key: String, names: Array, cur: int, tod := false):
	var r := _row(); b.add_child(r)
	r.add_child(_lbl(text, 21))
	var st := [cur]
	var vl := Label.new(); vl.add_theme_font_size_override("font_size", 21); vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; vl.custom_minimum_size = Vector2(290, 54)
	var lf := _btn("‹", func(): pass, 30); lf.custom_minimum_size = Vector2(70, 54)
	var rg := _btn("›", func(): pass, 30); rg.custom_minimum_size = Vector2(70, 54)
	var upd := func():
		vl.text = str(names[int(st[0])]); lf.disabled = int(st[0]) <= 0; rg.disabled = int(st[0]) >= names.size() - 1
	var apply := func(i: int):
		st[0] = i; upd.call()
		var v = (("\"rnd\"" if i == 0 else str(i - 1)) if tod else str(i))
		Sim.g("game_opt", "%s,%s" % [JSON.stringify(key), v]); Sim.persist()
	lf.pressed.connect(func(): apply.call(maxi(0, int(st[0]) - 1)))
	rg.pressed.connect(func(): apply.call(mini(names.size() - 1, int(st[0]) + 1)))
	upd.call()
	r.add_child(lf); r.add_child(vl); r.add_child(rg)

func _slider(b: VBoxContainer, text: String, key: String, val: float, scale := 100.0, unit := "%", offset := 0.0):
	var r := _row(); b.add_child(r)
	r.add_child(_lbl(text, 21))
	var c := Control.new(); c.custom_minimum_size = Vector2(380, 54); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pl := Label.new(); pl.add_theme_font_size_override("font_size", 21); pl.custom_minimum_size = Vector2(92, 54); pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var d := {"c": c, "key": key, "v": clampf(val, 0.0, 1.0), "pl": pl, "scale": float(scale), "unit": str(unit), "offset": float(offset)}
	pl.text = _slider_text(d)
	c.draw.connect(func():
		var w := c.size.x; var v := float(d.v)
		c.draw_rect(Rect2(14, 22, w - 28, 10), Color(1, 1, 1, 0.2))
		c.draw_rect(Rect2(14, 22, (w - 28) * v, 10), Color(0.3, 0.65, 1.0))
		c.draw_circle(Vector2(14 + (w - 28) * v, 27), 17.0, Color(1, 0.85, 0.3)))
	sliders.append(d)
	r.add_child(c); r.add_child(pl)

func _slider_text(d: Dictionary) -> String:
	var value := float(d.get("offset", 0.0)) + float(d.v) * float(d.get("scale", 100.0))
	match str(d.get("unit", "%")):
		"m/s": return "%.1f м/с" % value
		"km": return "%.1f км" % value
		"°C": return "%.0f °C" % value
		_: return "%d%%" % int(round(value))

func _sl_set(d: Dictionary, x: float) -> void:
	var c: Control = d.c
	d.v = clampf((x - c.global_position.x - 14.0) / maxf(c.size.x - 28.0, 1.0), 0.0, 1.0)
	(d.pl as Label).text = _slider_text(d); c.queue_redraw()

func _sl_hit(p: Vector2):
	for d in sliders:
		var c: Control = d.c
		if is_instance_valid(c) and c.is_visible_in_tree() and Rect2(c.global_position - Vector2(10, 12), c.size + Vector2(20, 24)).has_point(p): return d
	return null

# ---------- итоги рейса ----------
func show_result(r: Dictionary):
	var b := _frame(str(r.title))
	scr = "result"
	if r.get("dmg", []).size() > 0: b.add_child(_lbl("Повреждения: " + "; ".join(r.dmg), 20, Color(1, 0.4, 0.35)))
	if r.kind == "ok": b.add_child(_lbl("★".repeat(int(r.stars)) + "☆".repeat(5 - int(r.stars)) + ("   Скорость снижения: %.2f м/с" % float(r.sink) if r.sink != null else ""), 28, Color(1, 0.85, 0.3)))
	if str(r.reason) != "": b.add_child(_lbl(str(r.reason), 22, Color(1, 0.7, 0.6)))
	var sty = r.get("story")
	if sty != null:
		b.add_child(_lbl("Миссия %d. %s" % [int(sty.id), str(sty.title)], 26, Color(1, 0.88, 0.4)))
		for g in sty.goals:
			var good: bool = bool(g.ok)
			b.add_child(_lbl("%s %s%s" % ["✔" if good else "✖", "бонус: " if g.get("bonus", false) else "", str(g.t)], 20, Color(0.5, 1, 0.6) if good else (Color(0.75, 0.8, 0.9) if g.get("bonus", false) else Color(1, 0.6, 0.6))))
		b.add_child(_lbl(str(sty.text), 22, Color(0.9, 0.95, 1.0)))
		if bool(sty.ok):
			b.add_child(_lbl("Награда: +%s%s    (баланс %s)" % [_rub(sty.pay), "" if bool(sty.first) else " (повторное прохождение)", _rub(r.money)], 28, Color(1, 0.9, 0.4)))
	if sty == null and not r.drill and r.kind != "abort":
		var rows := [["Выручка", r.revenue, 1], ["Топливо (%d кг)" % int(r.fuelUsed), -r.fuelCost, 1], ["Обслуживание", -r.ops, 1], ["Аэропортовые сборы", -r.fee, 1]]
		if r.repair: rows.append(["Ремонт", -r.repair, 1])
		if r.crewInc: rows.append(["Доход ваших экипажей", r.crewInc, 1])
		for it in rows:
			if int(it[1]) == 0: continue
			b.add_child(_lbl("%s: %s%s" % [it[0], "+" if int(it[1]) > 0 else "", _rub(it[1])], 22, Color(0.5, 1, 0.6) if int(it[1]) > 0 else Color(1, 0.6, 0.6)))
		b.add_child(_lbl("ИТОГО: %s%s    (баланс %s)" % ["+" if int(r.net) >= 0 else "", _rub(r.net), _rub(r.money)], 28, Color(1, 1, 1)))
	if int(r.xp) > 0: b.add_child(_lbl("Опыт: +%d XP" % int(r.xp), 22))
	for e in r.evLog: b.add_child(_lbl("ЧП «%s»: %s" % [e.title, {"ok": "решено ✔", "late": "с опозданием", "fail": "провалено ✖"}.get(str(e.outcome), str(e.outcome))], 20, Color(0.8, 0.9, 1)))
	if str(r.get("extra", "")) != "": b.add_child(_lbl(str(r.extra), 24, Color(0.5, 1, 0.7)))
	if str(r.rankUp) != "": b.add_child(_lbl("Новое звание: %s" % r.rankUp, 28, Color(1, 0.85, 0.3)))
	if profile.size() > 3:
		var ch := Control.new(); ch.custom_minimum_size = Vector2(0, 150); b.add_child(ch)
		ch.draw.connect(func():
			var w := 1100.0; var h := 130.0; var mx := 100.0
			for v in profile: mx = maxf(mx, float(v))
			ch.draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.1, 0.18))
			var pts := PackedVector2Array()
			for i in range(profile.size()): pts.append(Vector2(w * i / float(profile.size() - 1), h - h * float(profile[i]) / mx))
			ch.draw_polyline(pts, Color(0.35, 0.8, 1.0), 3.0)
			ch.draw_string(ThemeDB.fallback_font, Vector2(8, 22), "Профиль высоты: максимум %d м, длительность %d мин" % [int(mx), int(profile.size() * 5 / 60)], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.8, 0.9, 1)))
	var r2 := _row(); b.add_child(r2)
	if sty != null:
		var sid := int(sty.id)
		var bs := _btn("К сюжету", func(): story_sc = -1; scr = "story"; _render()); bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r2.add_child(bs)
		if bool(sty.ok) and int(sty.next) > 0:
			var nx := int(sty.next)
			var bn := _gold_btn("Следующая миссия ›", func(): story_id = nx; story_confirm = false; scr = "story_m"; _render(), 24); bn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bn.custom_minimum_size = Vector2(0, 58); r2.add_child(bn)
		else:
			var bq := _btn("Ещё раз", func(): story_id = sid; story_confirm = false; scr = "story_m"; _render()); bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r2.add_child(bq)
		return
	if has_replay:
		var bp := _btn("▶ Повтор полёта", func(): close(); replay_request.emit()); bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r2.add_child(bp)
	var bm := _btn("В меню", func():
		var game = get_parent()
		if game != null and bool(game.get("immersive_mode_on")):
			close()
			game.call("_show_airport_hub")
		else:
			scr = "hub"; _render()
	); bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r2.add_child(bm)
	var ba := _btn("Ещё рейс", func(): scr = "select"; _render()); ba.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r2.add_child(ba)

# ---------- ввод: свой маршрутизатор касаний (кнопки внутри прокрутки иначе «глотают» нажатия) ----------
func _fix() -> void:
	if root: _ign(root)

func _ign(n: Node) -> void:
	if n is BaseButton or n is ScrollContainer: (n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children(): _ign(c)

func _btns(n: Node, out: Array) -> void:
	if n is BaseButton and (n as Control).is_visible_in_tree() and not (n as BaseButton).disabled: out.append(n)
	for c in n.get_children(): _btns(c, out)

func _edits(n: Node, out: Array) -> void:
	if n is LineEdit and (n as Control).is_visible_in_tree(): out.append(n)
	for c in n.get_children(): _edits(c, out)

func _tap(p: Vector2) -> void:
	var es := []; _edits(root, es)
	for e in es:
		if (e as LineEdit).get_global_rect().has_point(p) and (not sc or sc.get_global_rect().has_point(p)):
			(e as LineEdit).grab_focus(); DisplayServer.virtual_keyboard_show((e as LineEdit).text); return
	var bs := []; _btns(root, bs)
	for i in range(bs.size() - 1, -1, -1):
		var b: BaseButton = bs[i]
		if not b.get_global_rect().has_point(p): continue
		if sc and sc.is_ancestor_of(b) and not sc.get_global_rect().has_point(p): continue
		if hsc and is_instance_valid(hsc) and hsc.is_ancestor_of(b) and not hsc.get_global_rect().has_point(p): continue
		if b is OptionButton: (b as OptionButton).show_popup()
		elif b.toggle_mode: b.button_pressed = not b.button_pressed
		else: b.pressed.emit()
		return

func _tap_fast(p: Vector2) -> bool:
	var bs := []; _btns(root, bs)
	for i in range(bs.size() - 1, -1, -1):
		var b: BaseButton = bs[i]
		if not b.get_global_rect().has_point(p): continue
		# Controls inside scroll views activate on release so a swipe never becomes an accidental click.
		var touch_down_action := bool(b.get_meta("touch_down_action", false))
		if sc and is_instance_valid(sc) and sc.is_ancestor_of(b) and not touch_down_action: continue
		if hsc and is_instance_valid(hsc) and hsc.is_ancestor_of(b) and not touch_down_action: continue
		if b is OptionButton: (b as OptionButton).show_popup()
		elif b.toggle_mode: b.button_pressed = not b.button_pressed
		else: b.pressed.emit()
		get_viewport().set_input_as_handled()
		return true
	return false

func _input(e: InputEvent) -> void:
	if root == null or not is_instance_valid(root):
		if e is InputEventScreenTouch and not e.pressed and e.index == t_id:
			t_id = -1; t_moved = false; t_action_fired = false
		return
	if scr == "routemap" and rmap != null and is_instance_valid(rmap):
		var pe := Vector2(-1, -1)
		if e is InputEventScreenTouch or e is InputEventScreenDrag: pe = e.position
		if rmap.get_global_rect().has_point(pe) or (e is InputEventScreenTouch and not e.pressed and rmap.tp.has(e.index)) or (e is InputEventScreenDrag and rmap.tp.has(e.index)):
			rmap.handle(e); return
	if scr == "settings":
		if e is InputEventScreenTouch and e.pressed and sl_id < 0:
			var hd = _sl_hit(e.position)
			if hd != null: sl_id = e.index; sl_cur = hd; _sl_set(hd, e.position.x); return
		elif e is InputEventScreenDrag and e.index == sl_id and sl_cur != null:
			_sl_set(sl_cur, e.position.x); return
		elif e is InputEventScreenTouch and not e.pressed and e.index == sl_id:
			sl_id = -1
			if sl_cur != null:
				Sim.g("game_opt", "%s,%s" % [JSON.stringify(str(sl_cur.key)), "%.3f" % float(sl_cur.v)]); Sim.persist()
			sl_cur = null; return
	if e is InputEventScreenTouch:
		if e.pressed and t_id < 0:
			t_id = e.index; t_org = e.position; t_moved = false; t_action_fired = false; t_sc = sc.scroll_vertical if sc else 0; t_h0 = hsc.scroll_horizontal if hsc and is_instance_valid(hsc) else 0
			# Non-scrolling menu buttons respond on finger-down instead of waiting for finger-up.
			t_action_fired = _tap_fast(e.position)
		elif not e.pressed and e.index == t_id:
			t_id = -1
			if not t_moved and not t_action_fired: _tap(e.position)
			t_action_fired = false
	elif e is InputEventScreenDrag and e.index == t_id:
		if not t_action_fired:
			if (e.position - t_org).length() > 16.0: t_moved = true
			if t_moved and sc: sc.scroll_vertical = t_sc - int(e.position.y - t_org.y)
			if t_moved and hsc and is_instance_valid(hsc) and hsc.get_global_rect().has_point(t_org): hsc.scroll_horizontal = t_h0 - int(e.position.x - t_org.x)

var real_metar := ""
func _fetch_metar() -> void:
	var rq := HTTPRequest.new(); rq.timeout = 8.0; add_child(rq)
	rq.request_completed.connect(func(res: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		rq.queue_free()
		var t := body.get_string_from_utf8().strip_edges()
		real_metar = t if (res == 0 and code == 200 and t != "") else "Нет данных (нет интернета или нет METAR для этих аэродромов)."
		if scr == "pre": _render())
	var ids := "%s,%s" % [pre.icao[0], pre.icao[1]]
	rq.request("https://aviationweather.gov/api/data/metar?ids=%s&format=raw" % ids)

var pf_lbl: Label
var poi_ed: LineEdit
func _process(dt: float) -> void:
	_fill_menu_music()
	if scr == "hub" and root != null and is_instance_valid(root):
		var height := _vs().y
		var width := _vs().x
		for flake_data in festive_flakes:
			var flake: Control = flake_data.node
			if not is_instance_valid(flake): continue
			flake.position.y += float(flake_data.speed) * dt
			flake.position.x += float(flake_data.drift) * dt
			if flake.position.y > height + 24.0:
				flake.position.y = -24.0
				flake.position.x = randf_range(0.0, width)
			if flake.position.x < -20.0: flake.position.x = width + 10.0
			elif flake.position.x > width + 20.0: flake.position.x = -10.0
	if scr == "hangar" and pv != null and is_instance_valid(pv): pv.rotation.y += dt * 0.16
	if scr == "settings" and pf_lbl and is_instance_valid(pf_lbl) and pf_status.is_valid(): pf_lbl.text = str(pf_status.call())


func _save_file_dialog(exporting: bool) -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if exporting else FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "Экспорт сохранения Pilot Simulator" if exporting else "Импорт сохранения Pilot Simulator"
	dialog.current_file = "PilotSimulator-save.json"
	dialog.add_filter("*.json ; Сохранение Pilot Simulator")
	get_tree().root.add_child(dialog)
	dialog.file_selected.connect(func(path: String):
		var success := Sim.export_save(path) if exporting else Sim.import_save(path)
		var note := AcceptDialog.new()
		note.title = "Сохранение"
		note.dialog_text = ("Файл сохранения успешно создан." if exporting else "Прогресс восстановлен из файла.") if success else "Не удалось обработать файл. Проверьте, что это корректное сохранение Pilot Simulator."
		get_tree().root.add_child(note)
		note.confirmed.connect(func(): note.queue_free())
		note.popup_centered()
		dialog.queue_free()
	)
	dialog.canceled.connect(func(): dialog.queue_free())
	dialog.popup_centered(Vector2i(760, 560))

# [build] APK release requested by user after fixing menu type errors.
