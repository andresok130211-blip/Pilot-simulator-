extends Control
# Карта маршрутов на актуальных тайлах OpenStreetMap; загружаются только видимые участки.
signal changed
var aps: Array = []
var plan: Array = []
var start_id := ""
var leg_ok: Callable
var msg := ""
var draw_mode := false
var zoom := 1.0
var pan := Vector2.ZERO
var P := {}
var ctr := Vector2.ZERO
var s0 := 1.0
var tp := {}
var moved := false
var org := Vector2.ZERO
var pdist := 0.0
const MAP_WORLD := 2048.0
const TILE_URL := "https://tile.openstreetmap.org/%d/%d/%d.png"
const TILE_CACHE_SECONDS := 604800
var tile_textures := {}
var tile_pending := {}
var tile_queue: Array = []
var tile_active := 0
var tile_refresh := 0.0

static func mp(lon: float, lat: float) -> Vector2:
	var x := fposmod(lon + 180.0, 360.0) / 360.0 * MAP_WORLD
	var la := deg_to_rad(clampf(lat, -85.05112878, 85.05112878))
	var y := (0.5 - log((1.0 + sin(la)) / (1.0 - sin(la))) / (4.0 * PI)) * MAP_WORLD
	return Vector2(x, clampf(y, 0.0, MAP_WORLD))

func setup(list: Array, start: String, ok: Callable, pl: Array) -> void:
	aps = list; start_id = start; leg_ok = ok; plan = pl.duplicate()
	for a in aps: P[str(a.id)] = mp(float(a.lon), float(a.lat))
	var lo: Vector2 = P[start]; var hi: Vector2 = P[start]
	for a in aps:
		var id := str(a.id)
		if id != start and bool(ok.call(start, id)): lo = lo.min(P[id]); hi = hi.max(P[id])
	ctr = (lo + hi) * 0.5
	var w := maxf(hi.x - lo.x, 110.0); var h := maxf(hi.y - lo.y, 70.0)
	s0 = minf((size.x - 80.0) / w, (size.y - 70.0) / h)
	clip_contents = true
	set_process(true)
	call_deferred("_queue_visible_tiles")

func scr(id: String) -> Vector2:
	return scr_px(P[id])

func scr_px(q: Vector2) -> Vector2:
	return (q - ctr) * s0 * zoom + size * 0.5 + pan

func _ap(id: String) -> Dictionary:
	for a in aps:
		if str(a.id) == id: return a
	return {}

func km(a: String, b: String) -> float:
	var A := _ap(a); var B := _ap(b)
	var la1 := deg_to_rad(float(A.lat)); var la2 := deg_to_rad(float(B.lat)); var dl := deg_to_rad(float(B.lon) - float(A.lon))
	return 6371.0 * acos(clampf(sin(la1) * sin(la2) + cos(la1) * cos(la2) * cos(dl), -1.0, 1.0))

func total_km() -> float:
	var t := 0.0; var prev := start_id
	for id in plan: t += km(prev, str(id)); prev = str(id)
	return t

func nearest(p: Vector2, r := 30.0) -> String:
	var best := ""; var bd := r
	for a in aps:
		var d := scr(str(a.id)).distance_to(p)
		if d < bd: bd = d; best = str(a.id)
	return best

func try_add(p: Vector2, tap: bool) -> void:
	var id := nearest(p)
	if id == "": return
	var last: String = str(plan.back()) if not plan.is_empty() else start_id
	if id == last:
		if tap and not plan.is_empty(): plan.pop_back(); msg = "Последняя точка убрана"; changed.emit(); queue_redraw()
		return
	if plan.size() >= 8: msg = "Не больше 8 перелётов"; queue_redraw(); return
	if bool(leg_ok.call(last, id)): plan.append(id); msg = ""; changed.emit()
	else: msg = "%s → %s: слишком далеко (или меньше 250 км), либо полоса коротка для самолёта" % [last, id]
	queue_redraw()

func clear_all() -> void:
	plan.clear(); msg = ""; changed.emit(); queue_redraw()

func undo() -> void:
	if not plan.is_empty(): plan.pop_back(); changed.emit(); queue_redraw()

func _tile_zoom(k: float) -> int:
	return clampi(roundi(log(maxf(k * MAP_WORLD / 300.0, 0.001)) / log(2.0)), 1, 6)

func _tile_unit(z: int) -> float:
	return MAP_WORLD / float(1 << z)

func _tile_key(z: int, x: int, y: int) -> String:
	return "%d/%d/%d" % [z, x, y]

func _tile_path(z: int, x: int, y: int) -> String:
	return "user://map_tiles/%d/%d/%d.png" % [z, x, y]

func _queue_visible_tiles() -> void:
	var k := s0 * zoom
	if k <= 0.00001 or size.x <= 0.0 or size.y <= 0.0: return
	var z := _tile_zoom(k); var unit := _tile_unit(z); var n := 1 << z
	var tl := ctr + (Vector2.ZERO - size * 0.5 - pan) / k
	var br := ctr + (size - size * 0.5 - pan) / k
	var x0 := floori(minf(tl.x, br.x) / unit) - 1
	var x1 := floori(maxf(tl.x, br.x) / unit) + 1
	var y0 := maxi(0, floori(minf(tl.y, br.y) / unit) - 1)
	var y1 := mini(n - 1, floori(maxf(tl.y, br.y) / unit) + 1)
	var requested := 0
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			if requested >= 20: return
			var wx := posmod(tx, n); var key := _tile_key(z, wx, ty)
			if tile_textures.has(key) or tile_pending.has(key): continue
			var path := _tile_path(z, wx, ty)
			if FileAccess.file_exists(path):
				# Even an old cached map tile is useful offline. Show it immediately,
				# then refresh it in the background when a network connection exists.
				var cached := Image.load_from_file(path)
				if cached != null and not cached.is_empty():
					tile_textures[key] = ImageTexture.create_from_image(cached)
					var cache_age := Time.get_unix_time_from_system() - FileAccess.get_modified_time(path)
					if cache_age <= TILE_CACHE_SECONDS:
						continue
			tile_pending[key] = true
			tile_queue.append([z, wx, ty])
			requested += 1
	_pump_tiles()

func _pump_tiles() -> void:
	while tile_active < 2 and not tile_queue.is_empty():
		var q: Array = tile_queue.pop_front()
		var z: int = int(q[0]); var x: int = int(q[1]); var y: int = int(q[2])
		var key := _tile_key(z, x, y)
		var req := HTTPRequest.new(); req.timeout = 18.0; req.body_size_limit = 2 * 1024 * 1024
		add_child(req); tile_active += 1
		req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
			tile_active -= 1
			tile_pending.erase(key)
			if result == HTTPRequest.RESULT_SUCCESS and code == 200:
				var im := Image.new()
				if im.load_png_from_buffer(body) == OK and im.get_width() == 256 and im.get_height() == 256:
					tile_textures[key] = ImageTexture.create_from_image(im)
					var path := _tile_path(z, x, y)
					DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
					var f := FileAccess.open(path, FileAccess.WRITE)
					if f: f.store_buffer(body)
					queue_redraw()
			req.queue_free())
		var headers := PackedStringArray(["User-Agent: PilotSimulator/1.0 (Android route planner)", "Accept: image/png"])
		if req.request(TILE_URL % [z, x, y], headers) != OK:
			tile_active -= 1; tile_pending.erase(key); req.queue_free()

func handle(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position - global_position
		if e.pressed:
			tp[e.index] = p
			if tp.size() == 1: org = p; moved = false; if draw_mode: try_add(p, false)
			elif tp.size() == 2: pdist = (tp.values()[0] as Vector2).distance_to(tp.values()[1]); moved = true
		else:
			if tp.size() == 1 and not moved and not draw_mode: try_add(p, true)
			tp.erase(e.index)
	elif e is InputEventScreenDrag:
		var p2: Vector2 = e.position - global_position
		if not tp.has(e.index): return
		tp[e.index] = p2
		if tp.size() >= 2:
			var d := (tp.values()[0] as Vector2).distance_to(tp.values()[1])
			if pdist > 10.0:
				var k := clampf(d / pdist, 0.8, 1.25); var mid: Vector2 = ((tp.values()[0] as Vector2) + (tp.values()[1] as Vector2)) * 0.5
				var nz := clampf(zoom * k, 0.6, 12.0); var r := nz / zoom
				pan = (pan + size * 0.5 - mid) * r + mid - size * 0.5; zoom = nz
			pdist = d; queue_redraw()
		elif draw_mode: try_add(p2, false)
		else:
			if (p2 - org).length() > 14.0: moved = true
			if moved: pan += e.relative
			queue_redraw()

func zoom_by(k: float) -> void:
	var nz := clampf(zoom * k, 0.6, 12.0); var r := nz / zoom
	pan *= r; zoom = nz; queue_redraw()

func _process(dt: float) -> void:
	tile_refresh += dt
	if tile_refresh >= 0.35:
		tile_refresh = 0.0
		_queue_visible_tiles()

func _draw() -> void:
	var f := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.075, 0.12, 1.0))
	var k := s0 * zoom
	var z := _tile_zoom(k); var unit := _tile_unit(z); var n := 1 << z
	var tl := ctr + (Vector2.ZERO - size * 0.5 - pan) / maxf(k, 0.00001)
	var br := ctr + (size - size * 0.5 - pan) / maxf(k, 0.00001)
	var x0 := floori(minf(tl.x, br.x) / unit) - 1
	var x1 := floori(maxf(tl.x, br.x) / unit) + 1
	var y0 := maxi(0, floori(minf(tl.y, br.y) / unit) - 1)
	var y1 := mini(n - 1, floori(maxf(tl.y, br.y) / unit) + 1)
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			var wx := posmod(tx, n); var key := _tile_key(z, wx, ty)
			if tile_textures.has(key):
				var origin := scr_px(Vector2(float(tx) * unit, float(ty) * unit))
				draw_texture_rect(tile_textures[key], Rect2(origin, Vector2(unit * k, unit * k)), false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.04, 0.08, 0.12))
	var last: String = str(plan.back()) if not plan.is_empty() else start_id
	var prev := start_id
	for id in plan:
		var a := scr(prev); var b := scr(str(id))
		draw_line(a, b, Color(1, 0.82, 0.25, 0.98), 5.0)
		var dir := (b - a).normalized(); var mid := (a + b) * 0.5
		draw_colored_polygon(PackedVector2Array([mid + dir * 14.0, mid - dir * 8.0 + Vector2(-dir.y, dir.x) * 9.0, mid - dir * 8.0 - Vector2(-dir.y, dir.x) * 9.0]), Color(1, 0.82, 0.25))
		draw_string(f, mid + Vector2(10, -10), "%d км" % int(km(prev, str(id))), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 0.95, 0.7))
		prev = str(id)
	for a in aps:
		var id := str(a.id); var p := scr(id)
		if p.x < -40 or p.y < -40 or p.x > size.x + 40 or p.y > size.y + 40: continue
		var inp: bool = id == start_id or plan.has(id)
		var ok: bool = id != last and bool(leg_ok.call(last, id))
		var col := Color(1, 0.85, 0.2) if inp else (Color(0.4, 1, 0.55) if ok else Color(0.55, 0.65, 0.8, 0.7))
		draw_circle(p, 9.0 if inp else 6.0, col)
		if id == last: draw_arc(p, 16.0, 0, TAU, 28, Color(1, 1, 1, 0.9), 3.0)
		if inp or ok or zoom > 1.6:
			draw_string(f, p + Vector2(12, 6), id, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.95 if (inp or ok) else 0.6))
	draw_string(f, scr(start_id) + Vector2(-20, -16), "СТАРТ", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 0.9, 0.5))
	# Источник карты и лицензия всегда видны на экране.
	draw_string(f, Vector2(size.x - 250, size.y - 10), "© OpenStreetMap contributors · ODbL", HORIZONTAL_ALIGNMENT_RIGHT, 240, 13, Color(0.08, 0.12, 0.16, 0.95))
	if msg != "": draw_string(f, Vector2(14, size.y - 34), msg, HORIZONTAL_ALIGNMENT_LEFT, size.x - 28, 18, Color(1, 0.6, 0.5))
