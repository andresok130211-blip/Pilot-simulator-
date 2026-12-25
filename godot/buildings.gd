extends Node3D
# Объёмные здания: реальные контуры OpenStreetMap (Overpass, кеш на устройстве) или, пока данных нет, процедурная застройка городов.
const STEP := 0.02
const MAX_ALT := 2600.0
var mat: ShaderMaterial
var cells := {}          # "x_y" -> {node, real}
var jobs: Array = []     # очередь сборки мешей
var procedural_q: Array = [] # генерация процедурных контуров — не в кадре запроса клетки
var net_q: Array = []
var net_n := 0               # запросов в полёте
var hdg := 0.0               # курс самолёта, для подгрузки вперёд по полёту
var fails := {}              # клетка -> число неудач
var ep := 0
const EPS := ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter", "https://overpass.private.coffee/api/interpreter"]
var net_t := 0.0
var cities: Array = []
var cur := Vector2.ZERO
var online := true
var apts: Array = []
var apts_key := ""

# новый рейс/другие аэродромы: застройка пересобирается с новыми запретными зонами
func reset_cells() -> void:
	for k in cells: if cells[k].node: cells[k].node.queue_free()
	cells.clear(); fails.clear(); jobs.clear(); procedural_q.clear(); growing.clear(); net_q.clear()
var procedural_on := false
var poi := Vector2(999, 999)
var poi_node: MeshInstance3D
var beam_mat: ShaderMaterial
var growing: Array = []      # клетки, которые плавно «вырастают» (без внезапного появления)
var boot_t := 0.0            # после старта рейса: строим быстро и без анимации, пока идёт посадка пассажиров

# перед рейсом: пока идёт загрузка, окрестности аэродрома собираются сразу
func fast_load(sec: float) -> void:
	boot_t = sec

func setup(terrain_mat: ShaderMaterial) -> void:
	mat = ShaderMaterial.new(); mat.shader = load("res://building.gdshader")
	beam_mat = ShaderMaterial.new(); beam_mat.shader = mat.shader; beam_mat.set_shader_parameter("glow", 1.0)
	for m in [mat, beam_mat]:
		m.set_shader_parameter("dem", terrain_mat.get_shader_parameter("dem")); m.set_shader_parameter("coast", terrain_mat.get_shader_parameter("coast"))
	DirAccess.make_dir_recursive_absolute("user://bld")

static func _hash(a: int, b: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFFFF) / 16777215.0

func update(lon: float, lat: float, alt: float, terrain_mat: ShaderMaterial, night: float) -> void:
	cur = Vector2(lon, lat)
	var show := alt < MAX_ALT
	visible = true
	for k in cells: if cells[k].node: cells[k].node.visible = show
	if not show: return
	var ms: Array = [mat, beam_mat]
	for gr in growing: ms.append(gr.mat)
	for m in ms:
		m.set_shader_parameter("center_ll", cur); m.set_shader_parameter("night", night)
		m.set_shader_parameter("apt", terrain_mat.get_shader_parameter("apt")); m.set_shader_parameter("apt_n", terrain_mat.get_shader_parameter("apt_n"))
	if poi_node:
		poi_node.position = Vector3((poi.x - lon) * 111320.0 * cos(deg_to_rad(poi.y)), 0.0, (lat - poi.y) * 110574.0)
	var cx := int(floor(lon / STEP)); var cy := int(floor(lat / STEP))
	var ring := 2 if alt < 700.0 else 1
	var want := {}
	for dx in range(-ring, ring + 1):
		for dy in range(-ring, ring + 1): want["%d_%d" % [cx + dx, cy + dy]] = true
	# у земли видно дальше: внешнее кольцо — придуманная застройка, чтобы дома не выскакивали из пустоты
	if alt < 500.0:
		for dx in range(-4, 5):
			for dy in range(-4, 5):
				var ko := "%d_%d" % [cx + dx, cy + dy]
				if not want.has(ko): want[ko] = false
	# вперёд по курсу: города, над которыми пролетим, подгружаются заранее
	var mx := 111320.0 * cos(deg_to_rad(lat_c(cy))) * STEP; var my := 110574.0 * STEP
	var ux := sin(deg_to_rad(hdg)); var uy := cos(deg_to_rad(hdg))
	for kk in range(1, 7):
		var ax := int(floor(lon / STEP + ux * kk * 2000.0 / mx))
		var ay := int(floor(lat / STEP + uy * kk * 2000.0 / my))
		for dx in range(-1, 2):
			for dy in range(-1, 2): want["%d_%d" % [ax + dx, ay + dy]] = true
	# Дальний фоновый пояс включается только вблизи аэропорта: до этого момента
	# здания подгружаются по локальному кольцу и вдоль курса, без ранней массовой генерации.
	# 5x5 ячеек вместо 11x11 сохраняют детали рядом с полосой и снижают очередь CPU.
	for a in apts:
		var adx := (float(a[0]) - lon) * 111320.0 * cos(deg_to_rad(lat)); var ady := (float(a[1]) - lat) * 110574.0
		var apt_d2 := adx * adx + ady * ady
		if apt_d2 > 12000.0 * 12000.0: continue
		var ax0 := int(floor(float(a[0]) / STEP)); var ay0 := int(floor(float(a[1]) / STEP))
		var live_airport_ring: bool = apt_d2 <= 6000.0 * 6000.0
		var ring_cells := 1 if live_airport_ring else 2
		for dx in range(-ring_cells, ring_cells + 1):
			for dy in range(-ring_cells, ring_cells + 1):
				var kp := "%d_%d" % [ax0 + dx, ay0 + dy]
				if live_airport_ring:
					want[kp] = true
				elif not want.has(kp):
					want[kp] = false
	for k in want.keys():
		var q := (k as String).split("_")
		if not cells.has(k): _want(int(q[0]), int(q[1]), k, bool(want[k]))
		elif bool(want[k]) and not cells[k].get("net", false): _upgrade(int(q[0]), int(q[1]), k)
	for k in cells.keys():
		var p: PackedStringArray = (k as String).split("_")
		var keep := false
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if want.has("%d_%d" % [int(p[0]) + dx, int(p[1]) + dy]): keep = true
		if not keep:
			if cells[k].node: cells[k].node.queue_free()
			cells.erase(k); fails.erase(k)
	for k in cells.keys():
		var n: Node3D = cells[k].node
		if n:
			var p2: PackedStringArray = (k as String).split("_")
			var o_lon := float(p2[0]) * STEP; var o_lat := float(p2[1]) * STEP
			n.position = Vector3((o_lon - lon) * 111320.0 * cos(deg_to_rad(o_lat)), 0.0, (lat - o_lat) * 110574.0)

static func lat_c(cy: int) -> float:
	return (float(cy) + 0.5) * STEP

func _process(dt: float) -> void:
	# Ограничиваем и количество зданий, и время работы за кадр:
	# тяжёлая геометрия не должна надолго блокировать рендер на телефонах.
	var budget := 8
	var time_budget_usec := 1400
	if boot_t > 0.0:
		boot_t -= dt
		budget = 14
		time_budget_usec = 2000
	_grow(dt)
	# Процедурная геометрия раньше генерировалась прямо внутри update() при
	# пересечении границы клетки. Несколько новых клеток могли заблокировать кадр.
	# Теперь за кадр начинаем не более одной клетки; сборка мешей остаётся в своём time budget.
	if not procedural_q.is_empty():
		var pending_cell: Array = procedural_q.pop_front()
		var pending_key: String = str(pending_cell[0])
		if cells.has(pending_key) and not bool(cells[pending_key].get("real", false)) and cells[pending_key].node == null:
			var generated: Array = _procedural(pending_key)
			if not generated.is_empty(): _queue(pending_key, generated, false)
	var build_started := Time.get_ticks_usec()
	while budget > 0 and not jobs.is_empty() and Time.get_ticks_usec() - build_started < time_budget_usec:
		var j: Dictionary = jobs[0]
		var list: Array = j.list
		while j.i < list.size() and budget > 0 and Time.get_ticks_usec() - build_started < time_budget_usec:
			_add_building(j, list[j.i]); j.i += 1; budget -= 1
		if j.i >= list.size():
			jobs.pop_front(); _finish(j)
		else:
			break
	net_t += dt
	if online and net_n < 2 and not net_q.is_empty() and net_t > 0.4:
		net_t = 0.0
		var bi := 0; var bd := 1e9
		for qi in range(net_q.size()):
			var pp: PackedStringArray = (net_q[qi] as String).split("_")
			var dd := Vector2((float(pp[0]) + 0.5) * STEP - cur.x, (float(pp[1]) + 0.5) * STEP - cur.y).length()
			if dd < bd: bd = dd; bi = qi
		var kk: String = net_q[bi]; net_q.remove_at(bi); _fetch(kk)

func _grow(dt: float) -> void:
	var i := growing.size() - 1
	while i >= 0:
		var gr: Dictionary = growing[i]
		var mi: MeshInstance3D = gr.mi
		if not is_instance_valid(mi): growing.remove_at(i); i -= 1; continue
		gr.t = float(gr.t) + dt / 1.1
		var tt := clampf(float(gr.t), 0.0, 1.0)
		(gr.mat as ShaderMaterial).set_shader_parameter("grow", tt * tt * (3.0 - 2.0 * tt))
		if tt >= 1.0:
			mi.material_override = mat
			var old = gr.old
			if is_instance_valid(old):
				# новая сетка заменяет старую в клетке: переносим её на место старой
				var k: String = gr.key
				var pos: Vector3 = (old as Node3D).position
				(old as Node3D).remove_child(mi); add_child(mi); mi.position = pos
				mi.visible = (old as Node3D).visible
				(old as Node3D).queue_free()
				if cells.has(k): cells[k].node = mi
			growing.remove_at(i)
		i -= 1

func _bounds(k: String) -> Array:
	var p := k.split("_"); var x := int(p[0]); var y := int(p[1])
	return [y * STEP, x * STEP, (y + 1) * STEP, (x + 1) * STEP]   # s, w, n, e

func _upgrade(x: int, y: int, k: String) -> void:
	# клетка была только придуманной, а теперь рядом самолёт — запрашиваем настоящие здания
	cells[k].net = true
	if FileAccess.file_exists("user://bld/%d_%d_airport_v2.json" % [x, y]):
		var f := FileAccess.open("user://bld/%d_%d_airport_v2.json" % [x, y], FileAccess.READ)
		var data = JSON.parse_string(f.get_as_text())
		if data is Array and data.size() > 0: _queue(k, _from_real(k, data), true)
		return
	if online and not net_q.has(k): net_q.append(k)

func _want(x: int, y: int, k: String, net := true) -> void:
	cells[k] = {"node": null, "real": false, "net": net}
	var path := "user://bld/%d_%d_airport_v2.json" % [x, y]
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		var data = JSON.parse_string(f.get_as_text())
		if data is Array and data.size() > 0: _queue(k, _from_real(k, data), true); return
		if data is Array: return   # кеш: в клетке зданий нет
	if procedural_on: procedural_q.append([k, x, y])
	if online and net: net_q.append(k)

func _queue(k: String, list: Array, real: bool) -> void:
	if list.is_empty(): return
	jobs.append({"key": k, "list": list, "i": 0, "v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "idx": PackedInt32Array(), "real": real})

# место клетки относительно самолёта — задаём сразу при создании, иначе новая клетка один кадр рисуется в (0,0,0), прямо у самолёта
func _cell_pos(k: String) -> Vector3:
	var p2: PackedStringArray = k.split("_")
	var o_lon := float(p2[0]) * STEP; var o_lat := float(p2[1]) * STEP
	return Vector3((o_lon - cur.x) * 111320.0 * cos(deg_to_rad(o_lat)), 0.0, (cur.y - o_lat) * 110574.0)

func _finish(j: Dictionary) -> void:
	var k: String = j.key
	if not cells.has(k) or (j.v as PackedVector3Array).is_empty(): return
	if cells[k].real and not j.real: return
	var old_node: Node3D = cells[k].node
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = j.v; arr[Mesh.ARRAY_NORMAL] = j.n; arr[Mesh.ARRAY_COLOR] = j.c; arr[Mesh.ARRAY_INDEX] = j.idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat; mi.extra_cull_margin = 400.0; mi.custom_aabb = AABB(Vector3(-100, -200, -100), Vector3(3000, 600, 3000))
	cells[k].real = j.real
	if boot_t > 0.0:
		if old_node: old_node.queue_free()
		mi.position = _cell_pos(k); add_child(mi); cells[k].node = mi
	else:
		var gm: ShaderMaterial = mat.duplicate(); gm.set_shader_parameter("grow", 0.0)
		mi.material_override = gm
		if old_node:
			old_node.add_child(mi)   # новая застройка вырастает внутри старой, старая убирается после
			for g in growing:
				if g.key == k and is_instance_valid(g.mi): (g.mi as MeshInstance3D).material_override = mat; g.mi = null   # прежняя анимация клетки обрывается
		else:
			mi.position = _cell_pos(k); add_child(mi); cells[k].node = mi
		growing.append({"mi": mi, "mat": gm, "t": 0.0, "old": old_node, "key": k})
	var rects: Array[Rect2] = []; var hs := PackedFloat32Array()
	for e in j.list:
		var pl: PackedVector2Array = e[1]
		var mn := pl[0]; var mx := pl[0]
		for q in pl: mn = mn.min(q); mx = mx.max(q)
		rects.append(Rect2(mn, mx - mn)); hs.append(float(e[0]))
	cells[k].rects = rects; cells[k].hs = hs; cells[k].polys = j.list

# ---- данные ----
# зона аэродрома: полоса с запасом 1.5 км вдоль и 1.4 км в стороны — домов там нет
func _in_apt_zone(lon: float, lat: float) -> bool:
	for a in apts:
		if a.size() < 4: continue
		var dx := (lon - float(a[0])) * 111320.0 * cos(deg_to_rad(lat)); var dn := (lat - float(a[1])) * 110574.0
		var hd := deg_to_rad(float(a[2]))
		var along := dx * sin(hd) + dn * cos(hd); var across := dx * cos(hd) - dn * sin(hd)
		var lo := -1400.0; var hi := 1400.0
		if a.size() > 5: lo = float(a[4]); hi = float(a[5])
		if along > -1500.0 and along < float(a[3]) + 1500.0 and across > lo and across < hi: return true
	return false

func _from_real(k: String, data: Array) -> Array:
	# data: [[высота, [lat, lon, lat, lon, ...]], ...] -> [высота, контур в метрах, цвет]
	var b := _bounds(k); var o_lat: float = b[0]; var o_lon: float = b[1]; var cl := cos(deg_to_rad(o_lat))
	var out := []
	for e in data:
		var pts: Array = e[1]; var poly := PackedVector2Array()
		for i in range(0, pts.size() - 1, 2): poly.append(Vector2((float(pts[i + 1]) - o_lon) * 111320.0 * cl, (o_lat - float(pts[i])) * 110574.0))
		if poly.size() > 3 and poly[0].distance_to(poly[poly.size() - 1]) < 0.5: poly.remove_at(poly.size() - 1)
		if poly.size() < 3: continue
		var style: Dictionary = e[2] if e.size() > 2 and e[2] is Dictionary else {}
		var aeroway_kind := str(style.get("aeroway", ""))
		var building_kind := str(style.get("type", ""))
		var airport_structure: bool = aeroway_kind in ["terminal", "hangar", "tower", "fire_station", "maintenance", "fuel"] or building_kind in ["terminal", "hangar", "control_tower", "fire_station"] or str(style.get("man_made", "")) == "tower"
		if _in_apt_zone(float(pts[1]), float(pts[0])) and not airport_structure: continue
		out.append([float(e[0]), poly, style])
	return out

func prefetch(lon: float, lat: float) -> void:
	# Подготавливаем квадрат 5x5 клеток вокруг точки (примерно 10x10 км).
	# Данные OSM сохраняются в user://bld и затем доступны без сети.
	var cx := int(floor(lon / STEP)); var cy := int(floor(lat / STEP))
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var x := cx + dx; var y := cy + dy
			var k := "%d_%d" % [x, y]
			if FileAccess.file_exists("user://bld/%d_%d_airport_v2.json" % [x, y]) or net_q.has(k) or (cells.has(k) and cells[k].get("net", false)):
				continue
			cells[k] = {"node": null, "real": false, "net": true}
			net_q.append(k)

func offline_status() -> String:
	var count := 0
	var dir := DirAccess.open("user://bld")
	if dir:
		for file in dir.get_files():
			if file.ends_with(".json"): count += 1
	return "Реальные здания OSM: %d участков сохранено · %d в очереди." % [count, net_q.size() + net_n]

func _procedural(k: String) -> Array:
	var b := _bounds(k); var o_lat: float = b[0]; var o_lon: float = b[1]; var cl := cos(deg_to_rad(o_lat))
	var w := STEP * 111320.0 * cl; var h := STEP * 110574.0
	var cen := Vector2(o_lon + STEP * 0.5, o_lat + STEP * 0.5)
	var best := 0.0; var pop := 0.0; var cc := Vector2.ZERO
	for c in cities:
		var dx := (float(c[0]) - cen.x) * 111320.0 * cl; var dy := (float(c[1]) - cen.y) * 110574.0
		var rr := 1100.0 + 8200.0 * sqrt(float(c[2]) / 1.0e6)
		var dens := 1.0 - sqrt(dx * dx + dy * dy) / (rr * 1.15)
		if dens > best: best = dens; pop = float(c[2]); cc = Vector2(dx, dy)
	if best <= 0.02: return []

	var out := []
	var kx := int(b[1] / STEP); var ky := int(b[0] / STEP)
	var blk := 64.0
	var tall := clampf(sqrt(pop / 1.0e6), 0.0, 3.0)
	for i in range(int(w / blk)):
		for j in range(int(h / blk)):
			var r := _hash(kx * 131 + i, ky * 197 + j)
			if r > best * 1.25: continue
			var near_apt := false
			for a in apts:
				if Vector2((float(a[0]) - (o_lon + (float(i) + 0.5) * blk / (111320.0 * cl))) * 111320.0 * cl, (float(a[1]) - (o_lat + (float(j) + 0.5) * blk / 110574.0)) * 110574.0).length() < 1700.0: near_apt = true
			if near_apt: continue
			if _in_apt_zone(o_lon + (float(i) + 0.5) * blk / (111320.0 * cl), o_lat + (float(j) + 0.5) * blk / 110574.0): continue
			var px := (float(i) + 0.5) * blk + (r - 0.5) * 12.0; var py := (float(j) + 0.5) * blk
			var cdist := Vector2(px - w * 0.5 + cen.x * 0.0, py - h * 0.5).distance_to(cc)
			var core := clampf(1.0 - cdist / (1500.0 + 2500.0 * tall), 0.0, 1.0)
			var hh := 7.0 + 9.0 * _hash(i, j + 5) + core * core * (30.0 + 55.0 * tall) * (0.4 + 0.6 * _hash(j, i + 9))
			var sx := 24.0 + 26.0 * _hash(i + 3, j); var sy := 20.0 + 24.0 * _hash(i, j + 7)
			var poly := PackedVector2Array([Vector2(px - sx * 0.5, -(py - sy * 0.5)), Vector2(px + sx * 0.5, -(py - sy * 0.5)), Vector2(px + sx * 0.5, -(py + sy * 0.5)), Vector2(px - sx * 0.5, -(py + sy * 0.5))])
			out.append([hh, poly])
	return out

# ---- меш ----
func _color(h: float, r: float, style: Dictionary = {}) -> Color:
	var tagged := Color.from_string(str(style.get("colour", "")), Color(0.0, 0.0, 0.0, 0.0))
	if tagged.a > 0.0: return tagged
	var material := str(style.get("material", ""))
	if material in ["brick", "bricks"]: return Color(0.57, 0.31, 0.23).lerp(Color(0.72, 0.43, 0.31), r)
	if material in ["concrete", "plaster", "stucco"]: return Color(0.72, 0.70, 0.65).lerp(Color(0.86, 0.84, 0.78), r)
	if material in ["glass", "metal"]: return Color(0.34, 0.45, 0.54).lerp(Color(0.58, 0.66, 0.72), r)
	var kind := str(style.get("type", "yes"))
	if kind in ["industrial", "warehouse", "factory", "hangar"]: return Color(0.48, 0.52, 0.54).lerp(Color(0.66, 0.68, 0.67), r)
	if kind in ["church", "cathedral", "chapel"]: return Color(0.72, 0.68, 0.57).lerp(Color(0.86, 0.82, 0.72), r)
	if h > 40.0: return Color(0.55, 0.65, 0.75).lerp(Color(0.7, 0.72, 0.75), r)
	if h > 20.0: return Color(0.72, 0.7, 0.66).lerp(Color(0.6, 0.62, 0.68), r)
	var pal := [Color(0.82, 0.75, 0.62), Color(0.78, 0.5, 0.4), Color(0.85, 0.84, 0.8), Color(0.7, 0.68, 0.62), Color(0.88, 0.8, 0.55)]
	return pal[int(r * 4.99)]

func _add_building(j: Dictionary, e: Array) -> void:
	var h: float = clampf(float(e[0]), 3.0, 420.0); var poly: PackedVector2Array = e[1]
	var style: Dictionary = e[2] if e.size() > 2 and e[2] is Dictionary else {}
	var v: PackedVector3Array = j.v; var n: PackedVector3Array = j.n; var c: PackedColorArray = j.c; var idx: PackedInt32Array = j.idx
	var r := _hash(int(poly[0].x * 7.0), int(poly[0].y * 5.0))
	var airport_kind := str(style.get("aeroway", ""))
	var col := _color(h, r, style)
	if airport_kind == "terminal":
		col = Color(0.48, 0.59, 0.66).lerp(col, 0.22)
	elif airport_kind == "hangar":
		col = Color(0.58, 0.62, 0.64).lerp(col, 0.28)
	elif airport_kind == "tower":
		col = Color(0.66, 0.72, 0.76).lerp(col, 0.35)
	var roof := Color.from_string(str(style.get("roof_colour", "")), Color(0.25, 0.28, 0.31).lerp(col, 0.58))
	if airport_kind == "terminal":
		roof = Color(0.30, 0.37, 0.42).lerp(col, 0.25)
	elif airport_kind == "hangar":
		roof = Color(0.34, 0.39, 0.42).lerp(col, 0.30)
	var roof_mat := str(style.get("roof_material", ""))
	if roof_mat in ["metal", "tin", "zinc"]: roof = Color(0.36, 0.40, 0.43).lerp(col, 0.3)
	elif roof_mat in ["tiles", "tile", "terracotta"]: roof = Color(0.48, 0.25, 0.18).lerp(col, 0.35)
	elif roof_mat in ["slate", "concrete"]: roof = Color(0.35, 0.37, 0.39).lerp(col, 0.35)
	var area := 0.0
	for i in range(poly.size()):
		var p := poly[i]; var q := poly[(i + 1) % poly.size()]
		area += p.x * q.y - q.x * p.y
	var sg := 1.0 if area > 0.0 else -1.0
	if absf(area) < 10.0: return
	var floors := clampi(int(style.get("levels", roundi(h / 3.1))), 1, 40)
	var base_h := clampf(float(style.get("min_height", 0.0)), 0.0, h - 2.0)
	var roof_shape := str(style.get("roof_shape", "flat"))
	var roof_h := clampf(float(style.get("roof_height", 0.0)), 0.0, minf(18.0, h * 0.35))
	if roof_h <= 0.1 and roof_shape in ["gabled", "hipped", "pyramidal", "dome"]: roof_h = clampf(minf(4.0, h * 0.18), 1.0, 4.0)
	var wall_top := maxf(base_h + 2.0, h - roof_h)
	for i in range(poly.size()):
		var p := poly[i]; var q := poly[(i + 1) % poly.size()]
		var d := q - p; var ln := d.length()
		if ln < 0.01: continue
		var nm := Vector3(d.y, 0.0, -d.x) / ln * sg
		var base := v.size()
		v.append(Vector3(p.x, base_h, p.y)); v.append(Vector3(q.x, base_h, q.y)); v.append(Vector3(q.x, wall_top, q.y)); v.append(Vector3(p.x, wall_top, p.y))
		for t in range(4): n.append(nm); c.append(col)
		idx.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
		# Терминалы получают более широкое панорамное остекление, остальные здания — обычные окна.
		if h > 5.0 and ln > 4.0:
			var terminal_glass := airport_kind == "terminal"
			var tower_glass := airport_kind == "tower"
			var panoramic := terminal_glass or tower_glass
			var count := clampi(int(ln / (2.8 if tower_glass else (3.6 if terminal_glass else 5.5))), 1, 20 if tower_glass else (18 if terminal_glass else 12))
			var glass := Color(0.08, 0.22, 0.31).lerp(Color(0.28, 0.50, 0.62), r * 0.18) if tower_glass else (Color(0.10, 0.24, 0.32).lerp(Color(0.30, 0.48, 0.57), r * 0.22) if terminal_glass else Color(0.13, 0.22, 0.29).lerp(Color(0.42, 0.37, 0.28), r * 0.16))
			var floor_step := 3.8 if terminal_glass else 3.0
			var window_height := 2.45 if terminal_glass else (2.1 if tower_glass else 1.45)
			var first_window := 0.65 if terminal_glass else (0.45 if tower_glass else 1.0)
			for fl in range(mini(floors, int(h / floor_step))):
				# Кабина диспетчерской башни остеклена по периметру на верхнем уровне.
				if tower_glass and fl < mini(floors, int(h / floor_step)) - 1: continue
				var y0 := base_h + first_window + float(fl) * floor_step
				if y0 + window_height >= wall_top: continue
				for wi in range(count):
					var center := (float(wi) + 0.5) / float(count)
					var halfw := minf(0.78 if terminal_glass else 0.62, ln / float(count) * (0.38 if terminal_glass else 0.22))
					var a := p.lerp(q, center - halfw / ln)
					var b := p.lerp(q, center + halfw / ln)
					var off := Vector3(nm.x * 0.045, 0.0, nm.z * 0.045)
					var wb := v.size()
					v.append(Vector3(a.x, y0, a.y) + off); v.append(Vector3(b.x, y0, b.y) + off)
					v.append(Vector3(b.x, y0 + window_height, b.y) + off); v.append(Vector3(a.x, y0 + window_height, a.y) + off)
					for z in range(4): n.append(nm); c.append(glass)
					idx.append_array(PackedInt32Array([wb, wb + 2, wb + 1, wb, wb + 3, wb + 2]))
		# У ангаров — крупные секционные ворота вместо окон на главном фасаде.
		if airport_kind == "hangar" and ln > 12.0 and i == 0:
			var door_half := minf(ln * 0.34, 15.0)
			var da := p.lerp(q, 0.5 - door_half / ln)
			var db := p.lerp(q, 0.5 + door_half / ln)
			var door_off := Vector3(nm.x * 0.07, 0.0, nm.z * 0.07)
			var door_base := v.size()
			var door_col := Color(0.17, 0.22, 0.26)
			v.append(Vector3(da.x, base_h + 0.15, da.y) + door_off)
			v.append(Vector3(db.x, base_h + 0.15, db.y) + door_off)
			v.append(Vector3(db.x, minf(base_h + 7.0, wall_top - 0.25), db.y) + door_off)
			v.append(Vector3(da.x, minf(base_h + 7.0, wall_top - 0.25), da.y) + door_off)
			for z in range(4): n.append(nm); c.append(door_col)
			idx.append_array(PackedInt32Array([door_base, door_base + 2, door_base + 1, door_base, door_base + 3, door_base + 2]))
	var tri := Geometry2D.triangulate_polygon(poly)
	if tri.size() >= 3:
		var rb := v.size()
		for p in poly:
			v.append(Vector3(p.x, wall_top, p.y)); n.append(Vector3.UP); c.append(roof)
		for t in range(0, tri.size(), 3): idx.append_array(PackedInt32Array([rb + tri[t], rb + tri[t + 2], rb + tri[t + 1]]))
		# Для зданий с отмеченной скатной крышей добавляем приподнятый конёк/центр.
		if roof_h > 0.1:
			var center := Vector2.ZERO
			for p in poly: center += p
			center /= float(poly.size())
			var apex := v.size(); v.append(Vector3(center.x, h, center.y)); n.append(Vector3.UP); c.append(roof)
			for i in range(poly.size()):
				var a := rb + i; var b := rb + ((i + 1) % poly.size())
				idx.append_array(PackedInt32Array([a, apex, b]))

# ---- сеть ----
func _height(tg: Dictionary, id: int) -> float:
	# настоящая высота из карты; если её нет — по этажам, а если и их нет — по типу здания (как «этажность» в 2ГИС)
	var hh := 0.0
	if tg.has("height"): hh = float(str(tg.height).replace(",", ".").replace("m", "").strip_edges())
	elif tg.has("building:levels"): hh = float(str(tg["building:levels"]).replace(",", ".")) * 3.1 + 1.5 + (float(str(tg["roof:levels"])) * 2.5 if tg.has("roof:levels") else 0.0)
	if hh > 0.0: return hh
	if tg.has("man_made"): return 40.0
	var r := _hash(id % 9973, 7)
	match str(tg.get("aeroway", "")):
		"tower": return 38.0 + 18.0 * r
		"terminal": return 14.0 + 12.0 * r
		"hangar": return 8.0 + 5.0 * r
		"fire_station", "maintenance": return 7.0 + 5.0 * r
	match str(tg.get("building", "yes")):
		"house", "detached", "semidetached_house", "bungalow", "cabin", "hut", "shed", "garage", "garages", "carport", "static_caravan": return 4.0 + 3.0 * r
		"residential", "apartments", "dormitory": return 15.0 + 30.0 * r * r
		"commercial", "office", "hotel", "hospital": return 14.0 + 30.0 * r
		"industrial", "warehouse", "retail", "supermarket", "factory", "hangar": return 7.0 + 6.0 * r
		"church", "cathedral", "chapel": return 18.0 + 12.0 * r
		"school", "kindergarten", "university", "public", "civic", "train_station", "transportation": return 10.0 + 8.0 * r
	return 6.0 + 8.0 * r

func _fetch(k: String) -> void:
	if not cells.has(k): return
	net_n += 1
	var b := _bounds(k)
	var bb := "(%f,%f,%f,%f)" % [b[0], b[1], b[2], b[3]]
	var q := "[out:json][timeout:25];(way[\"building\"]%s;way[\"building:part\"]%s;way[\"aeroway\"~\"^(terminal|hangar|tower|fire_station|maintenance|fuel)$\"]%s;way[\"man_made\"~\"^(tower|chimney|mast)$\"]%s;);out tags geom;" % [bb, bb, bb, bb]
	var rq := HTTPRequest.new(); rq.timeout = 30.0; rq.body_size_limit = 24 * 1024 * 1024; add_child(rq)
	var fail := func() -> void:
		var n: int = fails.get(k, 0) + 1; fails[k] = n
		ep = (ep + 1) % EPS.size(); net_t = -1.5
		if n < 5 and cells.has(k) and not net_q.has(k): net_q.append(k)
	rq.request_completed.connect(func(res: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		rq.queue_free(); net_n -= 1
		if res != 0 or code != 200: fail.call(); return
		var js = JSON.parse_string(body.get_string_from_utf8())
		if not (js is Dictionary) or not js.has("elements"): fail.call(); return
		var data := []
		for el in js.elements:
			if el.get("type", "") != "way" or not el.has("geometry"): continue
			var tg: Dictionary = el.get("tags", {})
			var hh := _height(tg, int(el.get("id", 0)))
			var pts := []
			for g in el.geometry: pts.append(snappedf(float(g.lat), 0.000001)); pts.append(snappedf(float(g.lon), 0.000001))
			var style := {
				"type": str(tg.get("building", tg.get("aeroway", "yes"))),
				"aeroway": str(tg.get("aeroway", "")),
				"man_made": str(tg.get("man_made", "")),
				"name": str(tg.get("name", "")),
				"operator": str(tg.get("operator", "")),
				"material": str(tg.get("building:material", "")),
				"roof_material": str(tg.get("roof:material", "")),
				"roof_shape": str(tg.get("roof:shape", "flat")),
				"roof_height": float(str(tg.get("roof:height", "0")).replace("m", "")) if str(tg.get("roof:height", "0")).replace("m", "").strip_edges().is_valid_float() else 0.0,
				"min_height": float(str(tg.get("min_height", "0")).replace("m", "")) if str(tg.get("min_height", "0")).replace("m", "").strip_edges().is_valid_float() else 0.0,
				"colour": str(tg.get("building:colour", tg.get("colour", ""))),
				"roof_colour": str(tg.get("roof:colour", "")),
				"levels": int(str(tg.get("building:levels", "0"))) if str(tg.get("building:levels", "0")).is_valid_int() else 0
			}
			data.append([snappedf(hh, 0.1), pts, style])
		var p := k.split("_")
		var f := FileAccess.open("user://bld/%d_%d_airport_v2.json" % [int(p[0]), int(p[1])], FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(data))
		fails.erase(k)
		if cells.has(k): _queue(k, _from_real(k, data), true)
	)
	if rq.request(EPS[ep] + "?data=" + q.uri_encode()) != OK:
		rq.queue_free(); net_n -= 1; fail.call()

# ---- моя точка: световой столб над заданным местом ----
func set_poi(lon: float, lat: float) -> void:
	poi = Vector2(lon, lat)
	if poi_node: poi_node.queue_free(); poi_node = null
	if lon > 180.0: return
	var j := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "idx": PackedInt32Array()}
	_add_building(j, [420.0, PackedVector2Array([Vector2(-20, -20), Vector2(20, -20), Vector2(20, 20), Vector2(-20, 20)])])
	var cc: PackedColorArray = j.c
	for i in range(cc.size()): cc[i] = Color(0.3, 0.9, 1.0)
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = j.v; arr[Mesh.ARRAY_NORMAL] = j.n; arr[Mesh.ARRAY_COLOR] = cc; arr[Mesh.ARRAY_INDEX] = j.idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	poi_node = MeshInstance3D.new(); poi_node.mesh = m; poi_node.material_override = beam_mat; poi_node.extra_cull_margin = 2000.0; poi_node.custom_aabb = AABB(Vector3(-50, -200, -50), Vector3(100, 1200, 100))
	add_child(poi_node)

# высота крыши здания над землёй в точке (0, если здания нет) — для столкновений
func roof_at(lon: float, lat: float) -> float:
	var cx := int(floor(lon / STEP)); var cy := int(floor(lat / STEP))
	var k := "%d_%d" % [cx, cy]
	if not cells.has(k) or not cells[k].has("rects"): return 0.0
	var o_lon := cx * STEP; var o_lat := cy * STEP
	var p := Vector2((lon - o_lon) * 111320.0 * cos(deg_to_rad(o_lat)), (o_lat - lat) * 110574.0)
	var rects: Array = cells[k].rects; var hs: PackedFloat32Array = cells[k].hs; var polys: Array = cells[k].polys
	var best := 0.0
	for i in range(rects.size()):
		if (rects[i] as Rect2).grow(6.0).has_point(p) and hs[i] > best and Geometry2D.is_point_in_polygon(p, (polys[i] as Array)[1]): best = hs[i]
	return best
