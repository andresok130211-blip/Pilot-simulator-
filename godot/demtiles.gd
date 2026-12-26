extends Node
# Настоящий рельеф: плитки высот Terrarium (AWS Open Data, SRTM и др.), 3x3 вокруг самолёта, кеш на устройстве.
# Шейдер (terrain_h.gdshaderinc) берёт высоты из этой текстуры, где она есть, а иначе из вшитой грубой карты.
const URL := "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png"
const Z := 12
const GRID := 3
var enabled := true
var mats: Array = []
var imgs := {}
var pending := {}
var queue := []
var active := 0
var cen := Vector2i(-1, -1)
var dirty := false
var comp: Image
var tex: ImageTexture
var retry_t := 0.0
var fails := 0
var hi_ok := false
var pf_q: Array = []
var pf_total := 0
var pf_done := 0
var pf_active := 0
var pf_fail := 0

func setup(ms: Array) -> void:
	mats = ms
	DirAccess.make_dir_recursive_absolute("user://dem")
	comp = Image.create(256 * GRID, 256 * GRID, false, Image.FORMAT_RGBA8); comp.fill(Color(0, 0, 0, 0))
	tex = ImageTexture.create_from_image(comp)
	_sp("hi_dem", tex); _sp("hi_size", 0.0); _sp("hi_ready", 0.0)

func _sp(k: String, v) -> void:
	for m in mats: (m as ShaderMaterial).set_shader_parameter(k, v)

func _process(dt: float) -> void:
	_pf_pump()
	if not enabled: return
	_pump()
	if dirty: dirty = false; _compose()
	retry_t += dt
	if retry_t > 20.0:
		retry_t = 0.0
		if cen.x >= 0 and fails > 0 and queue.is_empty() and active == 0:
			fails = 0; _want_all()

func update_pos(lon: float, lat: float) -> void:
	if not enabled or mats.is_empty(): return
	var m := Vector2((lon + 180.0) / 360.0, 0.5 - log(tan(PI / 4.0 + deg_to_rad(clampf(lat, -85.0, 85.0)) / 2.0)) / (2.0 * PI))
	var n := 1 << Z
	var c := Vector2i(int(floor(m.x * n)), clampi(int(floor(m.y * n)), 0, n - 1))
	if c != cen:
		cen = c; dirty = true; _want_all()

func _want_all() -> void:
	for dx in range(-1, 2):
		for dy in range(-1, 2): _want(cen.x + dx, cen.y + dy)

func _want(x: int, y: int) -> void:
	var n := 1 << Z
	if y < 0 or y >= n: return
	x = posmod(x, n)
	var k := "%d_%d" % [x, y]
	if imgs.has(k) or pending.has(k): return
	var path := "user://dem/%d_%d_%d.png" % [Z, x, y]
	if FileAccess.file_exists(path):
		var im := Image.load_from_file(path)
		if im and im.get_width() == 256: _store(k, im); return
	pending[k] = true
	queue.push_front([x, y])

func _store(k: String, im: Image) -> void:
	im.convert(Image.FORMAT_RGBA8)
	imgs[k] = im; dirty = true

func _pump() -> void:
	while active < 3 and not queue.is_empty():
		var q = queue.pop_front()
		var k := "%d_%d" % [q[0], q[1]]
		if absi(q[0] - cen.x) > 1 or absi(q[1] - cen.y) > 1:
			pending.erase(k); continue
		var h := HTTPRequest.new(); add_child(h); active += 1
		h.timeout = 20.0
		h.request_completed.connect(func(res, code, _hd, body):
			active -= 1; pending.erase(k)
			if res == HTTPRequest.RESULT_SUCCESS and code == 200:
				var im := Image.new()
				if im.load_png_from_buffer(body) == OK and im.get_width() == 256:
					var f := FileAccess.open("user://dem/%d_%d_%d.png" % [Z, q[0], q[1]], FileAccess.WRITE)
					if f: f.store_buffer(body)
					_store(k, im)
			else: fails += 1
			h.queue_free())
		if h.request(URL % [Z, q[0], q[1]]) != OK:
			active -= 1; pending.erase(k); fails += 1; h.queue_free()

func _compose() -> void:
	if cen.x < 0: return
	var n := 1 << Z
	comp.fill(Color(0, 0, 0, 0))
	var got := 0
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var k := "%d_%d" % [posmod(cen.x + dx, n), cen.y + dy]
			if imgs.has(k):
				comp.blit_rect(imgs[k], Rect2i(0, 0, 256, 256), Vector2i((dx + 1) * 256, (dy + 1) * 256)); got += 1
	tex.update(comp)
	_sp("hi_org", Vector2(float(cen.x - 1) / n, float(cen.y - 1) / n)); _sp("hi_size", float(GRID) / n)
	hi_ok = got >= 5 and imgs.has("%d_%d" % [cen.x, cen.y])
	_sp("hi_ready", 1.0 if hi_ok else 0.0)
	# старые плитки вне окна выгружаем
	for k in imgs.keys():
		var p: PackedStringArray = (k as String).split("_")
		if absi(int(p[0]) - cen.x) > 2 or absi(int(p[1]) - cen.y) > 2: imgs.erase(k)

# Загрузка рельефа вокруг выбранных аэропортов для работы без сети.
func start_prefetch(points: Array) -> void:
	pf_q.clear(); pf_done = 0; pf_fail = 0
	var unique := {}
	for pt in points:
		var m := Vector2((float(pt[0]) + 180.0) / 360.0, 0.5 - log(tan(PI / 4.0 + deg_to_rad(clampf(float(pt[1]), -85.0, 85.0)) / 2.0)) / (2.0 * PI))
		var n := 1 << Z
		var cx := int(floor(m.x * n)); var cy := int(floor(m.y * n))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var x := posmod(cx + dx, n); var y := cy + dy
				if y < 0 or y >= n: continue
				var k := "%d_%d" % [x, y]
				var path := "user://dem/%d_%d_%d.png" % [Z, x, y]
				if not FileAccess.file_exists(path) and not unique.has(k): unique[k] = [x, y]
	for k in unique: pf_q.append(unique[k])
	pf_total = pf_q.size()
func pf_text() -> String:
	if pf_total == 0: return "Рельеф: уже есть в кеше или район не выбран."
	if pf_done >= pf_total and pf_q.is_empty() and pf_active == 0:
		return "Рельеф офлайн: %d из %d плиток%s" % [pf_done - pf_fail, pf_total, (" · ошибок: %d" % pf_fail) if pf_fail > 0 else ""]
	return "Загрузка рельефа: %d из %d · в очереди %d" % [pf_done, pf_total, pf_q.size()]
func _pf_pump() -> void:
	while pf_active < 2 and not pf_q.is_empty():
		var q = pf_q.pop_front(); pf_active += 1
		var h := HTTPRequest.new(); add_child(h); h.timeout = 20.0
		h.request_completed.connect(func(res, code, _hd, body):
			pf_active -= 1; pf_done += 1
			if res == HTTPRequest.RESULT_SUCCESS and code == 200:
				var im := Image.new()
				if im.load_png_from_buffer(body) == OK and im.get_width() == 256:
					var fp := FileAccess.open("user://dem/%d_%d_%d.png" % [Z, q[0], q[1]], FileAccess.WRITE)
					if fp: fp.store_buffer(body)
					else: pf_fail += 1
				else: pf_fail += 1
			else: pf_fail += 1
			h.queue_free())
		if h.request(URL % [Z, q[0], q[1]]) != OK:
			pf_active -= 1; pf_done += 1; pf_fail += 1; h.queue_free()

# высота в точке из подгруженных плиток: x — метры, y — вес (0 если плитки нет)
func sample(lon: float, lat: float) -> Vector2:
	if cen.x < 0 or comp == null: return Vector2.ZERO
	var n := 1 << Z
	var la := deg_to_rad(clampf(lat, -85.0, 85.0))
	var mx := (lon + 180.0) / 360.0; var my := 0.5 - log(tan(PI / 4.0 + la / 2.0)) / (2.0 * PI)
	var ux := (mx - float(cen.x - 1) / n) / (float(GRID) / n); var uy := (my - float(cen.y - 1) / n) / (float(GRID) / n)
	var edge := minf(minf(ux, uy), minf(1.0 - ux, 1.0 - uy))
	if edge <= 0.003: return Vector2.ZERO
	var qx := ux * 768.0 - 0.5; var qy := uy * 768.0 - 0.5
	var ix := floori(qx); var iy := floori(qy); var fx := qx - ix; var fy := qy - iy
	var v: Array[float] = []
	for o in [[0, 0], [1, 0], [0, 1], [1, 1]]:
		var c := comp.get_pixel(clampi(ix + o[0], 0, 767), clampi(iy + o[1], 0, 767))
		if c.a < 0.5: return Vector2.ZERO
		v.append(c.r * 65280.0 + c.g * 255.0 + c.b * 0.99609375 - 32768.0)
	var hv := maxf(0.0, lerpf(lerpf(v[0], v[1], fx), lerpf(v[2], v[3], fx), fy))
	return Vector2(hv, smoothstep(0.003, 0.05, edge))
