extends RefCounted
# Общие мелочи оформления: логотип, фон «как покрытие», стеклянные панели.
static func logo_font() -> FontVariation:
	var f := FontVariation.new(); f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 0.9
	f.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.22, 1), Vector2.ZERO)   # наклон, как у логотипа
	return f

static func cover(c: Control, vs: Vector2, content: Vector2) -> void:
	# растянуть содержимое на весь экран без искажений (лишнее обрезается)
	var k := maxf(vs.x / content.x, vs.y / content.y)
	var sz := content * k
	c.size = sz; c.position = (vs - sz) * 0.5

static func glass(col := Color(0.05, 0.1, 0.2, 0.62), radius := 18, border := Color(0.7, 0.8, 1.0, 0.28)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = col; s.set_corner_radius_all(radius)
	s.border_color = border; s.set_border_width_all(2)
	s.content_margin_left = 16; s.content_margin_right = 16; s.content_margin_top = 10; s.content_margin_bottom = 10
	s.shadow_color = Color(0, 0, 0, 0.35); s.shadow_size = 8
	return s

static func gold(radius := 22) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = Color(0.99, 0.72, 0.1); s.set_corner_radius_all(radius)
	s.border_color = Color(1.0, 0.9, 0.5); s.set_border_width_all(2)
	s.shadow_color = Color(1.0, 0.65, 0.0, 0.45); s.shadow_size = 14
	s.content_margin_left = 20; s.content_margin_right = 20
	return s

static func shade(h := 640.0, top := 0.0, bottom := 0.78) -> TextureRect:
	# вертикальный градиент для читаемости текста поверх картинки
	var g := Gradient.new(); g.set_color(0, Color(0.02, 0.05, 0.12, top)); g.set_color(1, Color(0.02, 0.05, 0.12, bottom))
	var t := GradientTexture2D.new(); t.gradient = g; t.fill_from = Vector2(0, 0); t.fill_to = Vector2(0, 1); t.width = 4; t.height = 256
	var r := TextureRect.new(); r.texture = t; r.stretch_mode = TextureRect.STRETCH_SCALE; r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func side_shade(strength := 0.78) -> TextureRect:
	var g := Gradient.new(); g.set_color(0, Color(0.02, 0.05, 0.12, strength)); g.set_color(1, Color(0.02, 0.05, 0.12, 0.0))
	var t := GradientTexture2D.new(); t.gradient = g; t.fill_from = Vector2(0, 0); t.fill_to = Vector2(1, 0); t.width = 256; t.height = 4
	var r := TextureRect.new(); r.texture = t; r.stretch_mode = TextureRect.STRETCH_SCALE; r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
